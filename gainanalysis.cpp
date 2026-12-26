#include "listeningtools.h"
#include "playbackengine.h"
#include "playbackworker.h"
#include "replaygain.h"
#include <QCryptographicHash>
#include <QFileInfo>
#include <QProcess>
#include <QRegularExpression>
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

void ListeningTools::cancelAnalysis()
{
    if (m_analyzing) m_analysis.cancel();
}

void ListeningTools::analyze(const QStringList &urls)
{
    if (!hasFfmpeg() || m_analyzing || urls.isEmpty()) return;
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
    m_analysis.setFuture(QtConcurrent::run([tracks, program = m_ffmpeg](QPromise<QVariantMap> &job) {
        QSettings cache;
        const QRegularExpression gainPattern(R"(track_gain\s*=\s*([+-]?[\d.]+))");
        const QRegularExpression peakPattern(R"(track_peak\s*=\s*([\d.]+))");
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
                    QProcess process;
                    process.setStandardOutputFile(QProcess::nullDevice());
                    process.start(program, {"-nostdin", "-nostats", "-hide_banner", "-threads", "1",
                        "-filter_threads", "1", "-readrate", "30", "-i", file.absoluteFilePath(),
                        "-map", "0:a:0", "-af", "replaygain", "-f", "null", "-"}, QIODevice::ReadOnly);
                    QByteArray log;
                    while (process.state() != QProcess::NotRunning) {
                        if (job.isCanceled()) { process.kill(); process.waitForFinished(1000); return; }
                        process.waitForFinished(100);
                        log = (log + process.readAllStandardError()).right(8192);
                    }
                    const auto text = QString::fromUtf8(log);
                    bool validGain = false, validPeak = false;
                    const double gain = gainPattern.match(text).captured(1).toDouble(&validGain);
                    const double peak = peakPattern.match(text).captured(1).toDouble(&validPeak);
                    if (process.exitCode() == 0 && process.exitStatus() == QProcess::NormalExit && validGain && validPeak
                        && std::isfinite(gain) && std::isfinite(peak) && peak > 0) {
                        result["gain"] = QVariantMap{{"trackGain", qBound(-60., gain, 18.)}, {"trackPeak", peak},
                            {"size", file.size()}, {"modified", file.lastModified().toMSecsSinceEpoch()}};
                    } else result["failed"] = true;
                }
            }
            job.addResult(result);
        }
    }));
}
