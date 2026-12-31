#include "storagepaths.h"
#include "listeningtools.h"
#include "playbackengine.h"
#include "playbackworker.h"
#include "replaygain.h"
#include <QCryptographicHash>
#include <QFileInfo>
#include "integrateddecoder.h"
#include "backgroundwork.h"
#include <QtConcurrentRun>
#include <cmath>

namespace {
QString gainKey(const QUrl &url)
{
    return "analysis/" + QString::fromLatin1(QCryptographicHash::hash(url.toEncoded(), QCryptographicHash::Sha256).toHex());
}
bool current(const QFileInfo &file, const QVariantMap &entry)
{
    return entry.contains("trackGain") && entry.value("size").toLongLong() == file.size()
        && entry.value("modified").toLongLong() == file.lastModified().toMSecsSinceEpoch();
}
}

QVariantMap ListeningTools::gainFor(const QUrl &url) const
{
    if (!url.isLocalFile()) return {};
    const auto gain = m_settings.value(gainKey(url)).toMap();
    return !gain.isEmpty() && current(QFileInfo(url.toLocalFile()), gain) ? gain : QVariantMap{};
}

bool ListeningTools::canAnalyze() const { return !m_onBattery && IntegratedDecoder::hasGain(); }

void ListeningTools::setOnBattery(bool battery)
{
    m_onBattery = battery;
    if (battery) cancelAnalysis();
    emit analysisChanged();
}

void ListeningTools::cancelAnalysis()
{
    if (m_analyzing) m_analysis.cancel();
}

void ListeningTools::analyze(const QStringList &urls)
{
    if (!canAnalyze() || m_analyzing || urls.isEmpty()) return;
    auto tracks = urls;
    tracks.removeDuplicates();
    m_total = tracks.size();
    m_done = m_measured = m_failed = 0;
    m_analyzing = true;
    m_analysisStatus = tr("Checking %1 tracks…").arg(m_total);
    emit analysisChanged();
    m_analysis.disconnect(this);
    connect(&m_analysis, &QFutureWatcher<QVariantMap>::resultReadyAt, this, [this](int index) {
        const auto result = m_analysis.resultAt(index);
        const auto url = result.value("url").toUrl();
        const auto gain = result.value("gain").toMap();
        if (!gain.isEmpty()) {
            ++m_measured;
            m_settings.setValue(gainKey(url), gain);
            m_player->dispatch([this, url, gain] { m_player->m_worker->applyAnalysis(url, gain); });
        }
        if (result.value("failed").toBool()) ++m_failed;
        m_analysisStatus = tr("Checked %1 of %2 · %3 measured").arg(++m_done).arg(m_total).arg(m_measured);
        emit analysisChanged();
    });
    connect(&m_analysis, &QFutureWatcher<QVariantMap>::finished, this, [this] {
        m_analyzing = false;
        m_analysisStatus = (m_analysis.isCanceled() ? tr("Canceled. ") : QString())
            + tr("%1 measured · %2 tagged or cached · %3 failed").arg(m_measured).arg(m_done - m_measured - m_failed).arg(m_failed);
        emit analysisChanged();
    });
    m_analysis.setFuture(QtConcurrent::run(BackgroundWork::pool(), [tracks](QPromise<QVariantMap> &job) {
        auto cache = StoragePaths::preferences();
        for (const auto &item : tracks) {
            if (job.isCanceled()) return;
            const QUrl url(item);
            const QFileInfo file(url.toLocalFile());
            QVariantMap result{{"url", url}};
            if (!url.isLocalFile() || !file.isFile()) {
                result["failed"] = true;
            } else if (!current(file, cache.value(gainKey(url)).toMap())) {
                const auto tags = ReplayGain::read(file.absoluteFilePath());
                if (!tags.contains("trackGain") && !tags.contains("albumGain")) {
                    const auto measurement = IntegratedDecoder::run(
                        {file.absoluteFilePath(), 0, 0, IntegratedDecoder::Task::Gain}, [&job] { return job.isCanceled(); });
                    if (job.isCanceled()) return;
                    const auto gain = measurement.gain, peak = measurement.peak;
                    if (measurement.error.isEmpty() && std::isfinite(gain) && std::isfinite(peak) && peak > 0) {
                        result["gain"] = QVariantMap{{"trackGain", qBound(-60., gain, 18.)}, {"trackPeak", peak},
                            {"size", file.size()}, {"modified", file.lastModified().toMSecsSinceEpoch()}};
                    } else result["failed"] = true;
                }
            }
            job.addResult(result);
        }
    }));
}
