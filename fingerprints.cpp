#include "librarymaintenance.h"
#include "tracklibrary.h"
#include <QFileInfo>
#include <QProcess>
#include <QStandardPaths>
#include <QtConcurrentRun>
#include <algorithm>
#include <cstring>

namespace {
using Signature = QList<quint32>;
bool similar(const Signature &left, const Signature &right)
{
    // Chromaprint produces 32-bit acoustic descriptors about 8 times a second.
    // Align small differences in encoder padding before counting changed bits.
    for (int shift = -12; shift <= 12; ++shift) {
        const int a = qMax(0, shift), b = qMax(0, -shift);
        const int n = int(qMin(left.size() - a, right.size() - b));
        if (n < 24 || n * 4 < 3 * qMax(left.size(), right.size())) continue;
        int errors = 0;
        for (int i = 0; i < n && errors <= n * 4; ++i)
            errors += qPopulationCount(left[i + a] ^ right[i + b]);
        if (errors <= n * 4) return true;
    }
    return false;
}
}

void LibraryMaintenance::cancelFingerprints()
{
    if (m_operation == "fingerprints") m_cancel->store(true);
}

bool LibraryMaintenance::findFingerprints()
{
    if (!available()) return false;
    const auto binary = QStandardPaths::findExecutable("ffmpeg");
    if (binary.isEmpty()) { emit error(tr("Install FFmpeg with Chromaprint support.")); return false; }
    const auto tracks = m_library->tracks();
    m_cancel = std::make_shared<std::atomic_bool>(false);
    const auto cancel = m_cancel;
    m_operation = "fingerprints";
    m_duplicates.clear();
    emit duplicateGroupsChanged();
    setStatus(tr("Comparing audio fingerprints locally…"));
    m_worker.setFuture(QtConcurrent::run([tracks, cancel, binary] {
        struct Group { Signature key; QVariantList tracks; };
        QMultiMap<qint64, Group> clusters;
        int skipped = 0;
        for (const auto &value : tracks) {
            if (cancel->load()) return QVariantMap{{"canceled", true}};
            const auto t = value.toMap();
            const auto path = QUrl(t["fileUrl"].toString()).toLocalFile();
            if (path.isEmpty() || !QFileInfo(path).isFile()) { ++skipped; continue; }
            QProcess proc;
            proc.start(binary, {"-nostdin", "-loglevel", "error", "-threads", "1", "-i", path,
                "-map", "0:a:0", "-t", "120", "-ac", "1", "-ar", "11025", "-f", "chromaprint",
                "-fp_format", "raw", "pipe:1"});
            for (int i = 0; i < 600 && !cancel->load() && proc.state() != QProcess::NotRunning; ++i)
                proc.waitForFinished(100);
            if (proc.state() != QProcess::NotRunning) { proc.kill(); proc.waitForFinished(1500); }
            if (cancel->load()) return QVariantMap{{"canceled", true}};
            const auto data = proc.readAllStandardOutput();
            if (proc.exitCode() || data.size() < 96 || data.size() % 4) {
                if (proc.readAllStandardError().contains("chromaprint"))
                    return QVariantMap{{"error", QStringLiteral("This FFmpeg build needs the Chromaprint muxer.")}};
                ++skipped;
                continue;
            }
            Signature key(data.size() / 4);
            std::memcpy(key.data(), data.constData(), data.size());
            if (QSet<quint32>(key.cbegin(), key.cend()).size() < 8) { ++skipped; continue; }
            const qint64 duration = t.value("duration").toLongLong();
            bool found = false;
            for (auto i = clusters.lowerBound(duration - 3000); i != clusters.end() && i.key() <= duration + 3000; ++i) {
                if (!similar(i->key, key)) continue;
                i->tracks.append(t);
                found = true;
                break;
            }
            if (!found) clusters.insert(duration, Group{key, {t}});
        }
        QVariantList groups;
        for (const auto &group : clusters) if (group.tracks.size() > 1)
            groups.append(QVariantMap{{"tracks", group.tracks}, {"fingerprint", true}});
        return QVariantMap{{"groups", groups}, {"skipped", skipped}};
    }));
    emit busyChanged();
    return true;
}
