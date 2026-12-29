#include "waveform.h"
#include <QDateTime>
#include <QFileInfo>
#include "integrateddecoder.h"
#include "backgroundwork.h"
#include <QtConcurrentRun>
#include <QElapsedTimer>
#include <cmath>
#include <cstring>

Waveform::Waveform(QObject *parent) : QObject(parent)
{
    m_refresh.setSingleShot(true);
    m_refresh.setInterval(300);
    connect(&m_refresh, &QTimer::timeout, this, &Waveform::levelsChanged);
}

Waveform::~Waveform() { if (m_job) m_job->cancel(); }

void Waveform::measure(QByteArray &levels, const char *pcm, int frames, int channels, qint64 start, qint64 length)
{
    if (length <= 0 || start < 0 || channels <= 0 || frames <= 0) return;
    if (levels.isEmpty()) levels = QByteArray(bins, 0);
    for (int i = 0; i < frames && start + i < length;) {
        const int bin = int((start + i) * bins / length);
        const qint64 boundary = ((bin + 1) * length + bins - 1) / bins;
        const int end = int(qMin<qint64>(frames, boundary - start));
        double energy = 0;
        for (int n = i * channels; n < end * channels; ++n) {
            float sample;
            std::memcpy(&sample, pcm + n * sizeof(float), sizeof(sample));
            energy += double(sample) * sample;
        }
        // Compress RMS for display without changing the playback samples.
        const double rms = std::sqrt(energy / ((end - i) * channels));
        const int level = std::isfinite(rms) ? 1 + qRound(254 * std::sqrt(qMin(1.0, rms))) : 1;
        if (level > quint8(levels.at(bin))) levels[bin] = char(level);
        i = end;
    }
}

void Waveform::publish()
{
    if (!m_refresh.isActive()) m_refresh.start();
}

void Waveform::update(const QUrl &source, qint64 duration, const QByteArray &levels)
{
    if (source != m_source) {
        cancel();
        m_refresh.stop();
        m_source = source;
        m_duration = duration;
        m_live = levels;
        m_full.clear();
        m_key.clear();
        if (source.isLocalFile()) {
            const QFileInfo file(source.toLocalFile());
            m_key = source.toString() + '|' + QString::number(file.size()) + '|' + QString::number(file.lastModified().toMSecsSinceEpoch());
            if (auto cached = m_cache.object(m_key)) m_full = *cached;
        }
        emit levelsChanged();
        emit statusChanged();
    } else {
        if (m_duration != duration) { m_duration = duration; emit statusChanged(); }
        if (!complete() && m_live != levels) { m_live = levels; publish(); }
    }
}

QVariantList Waveform::levels() const
{
    QVariantList result;
    if (m_full.isEmpty() && m_scan.isEmpty() && m_live.isEmpty()) return result;
    result.reserve(bins);
    for (int i = 0; i < bins; ++i) {
        const int level = !m_full.isEmpty() ? quint8(m_full.at(i))
            : !m_scan.isEmpty() && m_scan.at(i) ? quint8(m_scan.at(i))
            : m_live.isEmpty() ? 0 : quint8(m_live.at(i));
        result.append(level);
    }
    return result;
}

bool Waveform::available() const
{
    return !m_onBattery && m_source.isLocalFile() && m_duration > 0;
}

void Waveform::generate()
{
    if (scanning() || complete() || !available()) return;
    auto *watcher = m_job = new QFutureWatcher<QByteArray>(this);
    connect(watcher, &QFutureWatcher<QByteArray>::resultReadyAt, this, [this, watcher](int i) {
        if (m_job != watcher) return;
        m_scan = watcher->resultAt(i);
        publish();
    });
    connect(watcher, &QFutureWatcher<QByteArray>::finished, this, [this, watcher] {
        watcher->deleteLater();
        if (m_job != watcher) return;
        m_job = nullptr;
        m_scan.clear();
        const auto count = watcher->future().resultCount();
        if (count) m_full = watcher->resultAt(count - 1);
        if (m_full.isEmpty()) emit failed();
        else m_cache.insert(m_key, new QByteArray(m_full));
        emit statusChanged();
        emit levelsChanged();
    });
    watcher->setFuture(QtConcurrent::run(BackgroundWork::pool(),
        [path = m_source.toLocalFile(), length = m_duration * 8](QPromise<QByteArray> &job) {
            QByteArray levels;
            qint64 read = 0;
            QElapsedTimer clock;
            clock.start();
            const auto result = IntegratedDecoder::run({path, 8000, 1, IntegratedDecoder::Task::Waveform},
                [&job] { return job.isCanceled(); }, [&](const char *data, int count, qint64) {
                    measure(levels, data, count, 1, read, length);
                    read += count;
                    if (clock.elapsed() >= 300) { job.addResult(levels); clock.restart(); }
                    return !job.isCanceled();
                });
            job.addResult(result.error.isEmpty() ? levels : QByteArray());
        }));
    emit statusChanged();
}

void Waveform::cancel()
{
    if (!m_job) return;
    m_job->cancel();
    m_job = nullptr;
    m_scan.clear();
    emit statusChanged();
    emit levelsChanged();
}
