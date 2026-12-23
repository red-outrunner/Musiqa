#include "waveform.h"
#include <QDateTime>
#include <QFileInfo>
#include <QProcess>
#include <QStandardPaths>
#include <cmath>
#include <cstring>

Waveform::Waveform(QObject *parent) : QObject(parent)
{
    m_refresh.setSingleShot(true);
    m_refresh.setInterval(300);
    connect(&m_refresh, &QTimer::timeout, this, &Waveform::levelsChanged);
}

Waveform::~Waveform()
{
    // Cancellation during playback is asynchronous. On shutdown, also reap
    // any process killed just before the event loop stopped.
    for (auto *process : findChildren<QProcess *>(QString(), Qt::FindDirectChildrenOnly)) {
        process->disconnect(this);
        if (process->state() != QProcess::NotRunning) {
            process->kill();
            process->waitForFinished(1000);
        }
    }
}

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
    return m_source.isLocalFile() && m_duration > 0 && !QStandardPaths::findExecutable("ffmpeg").isEmpty();
}

void Waveform::generate()
{
    if (scanning() || complete() || !available()) return;
    m_process = new QProcess(this);
    m_process->setStandardErrorFile(QProcess::nullDevice());
    connect(m_process, &QProcess::readyReadStandardOutput, this, &Waveform::consume);
    connect(m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) { cancel(); emit failed(); }
    });
    connect(m_process, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        consume();
        const bool success = !code && status == QProcess::NormalExit && !m_scan.isEmpty();
        if (success) {
            m_full = m_scan;
            m_cache.insert(m_key, new QByteArray(m_full));
        }
        cancel();
        if (!success) emit failed();
    });
    // Only an explicit request starts this bounded-rate, mono analysis pass.
    m_process->start(QStandardPaths::findExecutable("ffmpeg"),
        {"-nostdin", "-v", "error", "-threads", "1", "-filter_threads", "1", "-readrate", "40",
         "-i", m_source.toLocalFile(), "-vn", "-ac", "1", "-ar", "8000", "-f",
         QSysInfo::ByteOrder == QSysInfo::LittleEndian ? "f32le" : "f32be", "pipe:1"}, QIODevice::ReadOnly);
    emit statusChanged();
}

void Waveform::consume()
{
    m_pending += m_process->readAllStandardOutput();
    const int count = int(m_pending.size() / sizeof(float));
    if (!count) return;
    measure(m_scan, m_pending.constData(), count, 1, m_read, m_duration * 8);
    m_read += count;
    m_pending.remove(0, count * sizeof(float));
    publish();
}

void Waveform::cancel()
{
    if (!m_process) return;
    m_process->disconnect(this);
    if (m_process->state() != QProcess::NotRunning) {
        connect(m_process, &QProcess::finished, m_process, &QObject::deleteLater);
        m_process->kill();
    } else m_process->deleteLater();
    m_process = nullptr;
    m_read = 0;
    m_scan.clear();
    m_pending.clear();
    emit statusChanged();
    emit levelsChanged();
}
