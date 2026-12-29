#include "listeningtools.h"
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include "integrateddecoder.h"
#include <QRegularExpression>
#include <QtConcurrentRun>
#include <algorithm>
#include <cmath>

QVariantList ListeningTools::parseCue(const QByteArray &data, const QString &track)
{
    const auto text = QString::fromUtf8(data);
    const auto lines = (text.contains(QChar::ReplacementCharacter) ? QString::fromLatin1(data) : text).split('\n');
    const QRegularExpression file(R"cue(^FILE\s+(?:"([^"]+)"|(\S+)))cue", QRegularExpression::CaseInsensitiveOption);
    const QRegularExpression number(R"(^TRACK\s+(\d+)\s+AUDIO\b)", QRegularExpression::CaseInsensitiveOption);
    const QRegularExpression index(R"(^INDEX\s+01\s+(\d{1,6}):([0-5]\d):(\d\d)$)", QRegularExpression::CaseInsensitiveOption);
    const int files = std::count_if(lines.begin(), lines.end(), [&](const QString &line) { return file.match(line.trimmed()).hasMatch(); });
    QString label, artist, id;
    bool selected = true;
    QVariantList rows;
    for (const auto &line : lines) {
        const auto s = line.trimmed();
        const auto source = file.match(s);
        if (source.hasMatch()) {
            auto name = source.captured(1).isEmpty() ? source.captured(2) : source.captured(1);
            name.replace('\\', '/');
            selected = files == 1 || QFileInfo(name).fileName().compare(QFileInfo(track).fileName(), Qt::CaseInsensitive) == 0;
            id.clear();
            continue;
        }
        if (!selected) continue;
        if (s.startsWith("TRACK ", Qt::CaseInsensitive) || s.startsWith("TRACK\t", Qt::CaseInsensitive)) {
            id = number.match(s).captured(1); label.clear(); artist.clear();
        } else if (!id.isEmpty()) {
            const auto field = s.section(QRegularExpression("\\s+"), 0, 0).toUpper();
            if (field == "TITLE" || field == "PERFORMER") {
                auto value = s.mid(field.size()).trimmed();
                if (value.size() >= 2 && value.front() == '"' && value.back() == '"') value = value.mid(1, value.size() - 2);
                (field == "TITLE" ? label : artist) = value;
            }
            const auto stamp = index.match(s);
            if (!stamp.hasMatch() || stamp.captured(3).toInt() >= 75) continue;
            const qint64 ms = (stamp.captured(1).toLongLong() * 60 + stamp.captured(2).toInt()) * 1000
                + qRound(stamp.captured(3).toInt() * 1000.0 / 75);
            if (label.isEmpty()) label = tr("Track %1").arg(id);
            rows.append(QVariantMap{{"position", ms}, {"name", artist.isEmpty() ? label : artist + " — " + label}});
            id.clear();
        }
    }
    return rows;
}

void ListeningTools::readChapters(const QUrl &track, const QUrl &cue)
{
    if (m_chapterReader) m_chapterReader->cancel();
    m_chapters.clear();
    m_chapterStatus = tr("Reading chapters…");
    emit chaptersChanged();
    auto *reader = new QFutureWatcher<QVariantMap>(this);
    m_chapterReader = reader;
    connect(reader, &QFutureWatcher<QVariantMap>::finished, this, [this, reader, track, cue] {
        reader->deleteLater();
        if (reader != m_chapterReader) return;
        m_chapterReader = nullptr;
        const auto result = reader->result();
        m_chapters = result.value("rows").toList();
        m_chapterStatus = result.value("status").toString();
        if (!cue.isEmpty() && !m_chapters.isEmpty()) {
            auto saved = m_settings.value("mix/cueFiles").toMap();
            saved[track.toString()] = cue;
            m_settings.setValue("mix/cueFiles", saved);
        }
        emit chaptersChanged();
    });
    const auto linked = m_settings.value("mix/cueFiles").toMap().value(track.toString()).toUrl();
    reader->setFuture(QtConcurrent::run([track, cue, linked](QPromise<QVariantMap> &job) {
        const QFileInfo song(track.toLocalFile());
        QString path = cue.isEmpty() ? linked.toLocalFile() : cue.toLocalFile();
        if (cue.isEmpty() && !QFileInfo::exists(path)) {
            const auto base = song.dir().filePath(song.completeBaseName());
            path = QFileInfo::exists(base + ".cue") ? base + ".cue" : base + ".CUE";
        }
        QVariantList rows;
        QFile sheet(path);
        if (QFileInfo(path).isFile() && sheet.open(QIODevice::ReadOnly) && sheet.size() <= 4194304)
            rows = parseCue(sheet.readAll(), song.fileName());
        QString status;
        if (!rows.isEmpty()) status = tr("%1 chapters from %2").arg(rows.size()).arg(QFileInfo(path).fileName());
        else if (!cue.isEmpty()) status = tr("No matching audio chapters in this cue sheet.");
        else if (track.isLocalFile() && song.isFile()) {
            rows = IntegratedDecoder::chapters(song.absoluteFilePath(), [&job] { return job.isCanceled(); });
            if (!rows.isEmpty()) status = tr("%1 embedded chapters").arg(rows.size());
        }
        if (status.isEmpty()) status = tr("Open a cue sheet or add named timestamps below.");
        job.addResult(QVariantMap{{"rows", rows}, {"status", status}});
    }));
}
