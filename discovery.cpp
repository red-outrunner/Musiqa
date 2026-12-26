#include "librarystudio.h"
#include "tracklibrary.h"
#include <QCryptographicHash>
#include <QFileInfo>
#include <QSet>
#include <algorithm>
#include <cmath>

namespace {
QString text(const QVariantMap &track, const QString &key)
{
    return track.value(key).toString().simplified().toCaseFolded();
}

double shuffleWeight(const QString &url, const QDate &date)
{
    const auto digest = QCryptographicHash::hash((url + date.toString(Qt::ISODate)).toUtf8(), QCryptographicHash::Sha256);
    return double(quint8(digest[0])) / 255;
}

QVariantList ranked(const QMap<QString, qint64> &times)
{
    auto names = times.keys();
    std::stable_sort(names.begin(), names.end(), [&](const auto &a, const auto &b) { return times[a] > times[b]; });
    QVariantList result;
    for (const auto &name : names.mid(0, 5)) result.append(QVariantMap{{"name", name}, {"ms", times[name]}});
    return result;
}
}

QVariantList LibraryStudio::discover(const QString &kind, const QString &seed, const QStringList &exclude, int days) const
{
    const auto today = QDate::currentDate();
    const auto reference = m_library->trackForUrl(seed);
    const auto labels = m_settings.value("library/customTags").toMap();
    const auto seedTags = labels.value(seed).toStringList();
    const bool radio = kind == "radio", smart = kind == "queue", daily = kind == "daily";
    const QSet<QString> skip(exclude.cbegin(), exclude.cend());
    QHash<QString, QDate> last;
    QHash<QString, qint64> anniversary;
    const auto &history = m_library->m_dailyListening;
    if (kind != "missing" && kind != "tag") {
        for (auto day = history.cbegin(); day != history.cend(); ++day) {
            const auto date = QDate::fromString(day.key(), Qt::ISODate);
            if (!date.isValid() || date > today) continue;
            const auto entries = day.value().toMap();
            for (auto i = entries.cbegin(); i != entries.cend(); ++i) {
                const auto ms = i.value().toMap().value("ms").toLongLong();
                if (ms <= 0 && !i.value().toMap().value("plays").toInt()) continue;
                last[i.key()] = date;
                if (date == today.addYears(-1) && date.day() == today.day()) anniversary[i.key()] = ms;
            }
        }
    }
    const auto tracks = m_library->tracks();
    QHash<QString, double> artists, genres;
    if (daily || smart) {
        for (const auto &v : tracks) {
            const auto t = v.toMap();
            const double weight = std::log1p(m_library->m_listeningTotals.value(t["fileUrl"].toString()).toLongLong() / 60000.0)
                + t["playCount"].toInt() + (t["favorite"].toBool() ? 3 : 0);
            artists[text(t, "artist")] += weight;
            genres[text(t, "genre")] += weight;
        }
    }
    struct Candidate { double score; QVariantMap track; };
    QList<Candidate> candidates;
    for (const auto &v : tracks) {
        auto track = v.toMap();
        const auto url = track["fileUrl"].toString();
        if (skip.contains(url) || ((radio || smart) && seed == url)) continue;
        const bool favorite = track["favorite"].toBool();
        const auto age = last.contains(url) ? last[url].daysTo(today) : -1;
        const auto plays = track.value("playCount").toInt();
        const auto artist = text(track, "artist"), genre = text(track, "genre");
        const auto tags = labels.value(url).toStringList();
        double score = 0;
        if (kind == "missing") {
            const auto art = QUrl(track["artwork"].toString());
            if (!art.isEmpty() && (!art.isLocalFile() || QFileInfo::exists(art.toLocalFile()))) continue;
        } else if (kind == "tag") {
            if (!tags.contains(seed, Qt::CaseInsensitive)) continue;
        } else if (kind == "forgotten") {
            if (!favorite || (age >= 0 && age < qBound(30, days, 90))) continue;
            score = age < 0 ? 10000 : age;
        } else if (kind == "rediscover") {
            if ((plays < 2 && !(favorite && (age >= 0 || plays > 0))) || (age >= 0 && age < 30)) continue;
            score = plays + std::log1p(age < 0 ? 365 : age);
        } else if (kind == "anniversary") {
            if (!anniversary.contains(url)) continue;
            score = anniversary[url];
        } else if (daily || radio || smart) {
            const bool sameArtist = !artist.isEmpty() && artist != "unknown artist" && artist == text(reference, "artist");
            const bool sameGenre = !genre.isEmpty() && genre != "unknown genre" && genre == text(reference, "genre");
            int shared = 0;
            for (const auto &label : seedTags) shared += tags.contains(label, Qt::CaseInsensitive);
            if (radio && !(sameArtist || sameGenre || shared)) continue;
            score = shuffleWeight(url, today) * 7 + (favorite ? 2 : 0) + std::log1p(plays);
            if (radio || smart) score += shared * 6 + sameArtist * 4 + sameGenre * 5;
            if (daily || smart) score += std::log1p(artists.value(artist)) + std::log1p(genres.value(genre));
            if (age >= 0 && age < 7) score -= 7 - age;
        } else continue;
        if (age >= 0) track["lastListened"] = last[url].toString(Qt::ISODate);
        candidates.append({score, track});
    }
    std::stable_sort(candidates.begin(), candidates.end(), [](const Candidate &a, const Candidate &b) { return a.score > b.score; });
    QVariantList result;
    const int limit = smart ? 6 : (daily || radio) ? 30 : int(candidates.size());
    QString previous;
    for (int i = 0; i < candidates.size() && i < limit; ++i) {
        if ((daily || smart || radio) && !previous.isEmpty()) {
            for (int j = i; j < qMin(int(candidates.size()), i + 8); ++j) {
                if (text(candidates[j].track, "artist") != previous) { candidates.swapItemsAt(i, j); break; }
            }
        }
        previous = text(candidates[i].track, "artist");
        result.append(candidates[i].track);
    }
    return result;
}

QVariantMap LibraryStudio::summary(const QString &period, int offset) const
{
    const auto today = QDate::currentDate();
    const bool year = period == "year";
    const auto start = year ? QDate(today.year() - qBound(0, offset, 2), 1, 1)
                            : QDate(today.year(), today.month(), 1).addMonths(-qBound(0, offset, 24));
    const auto end = year ? start.addYears(1) : start.addMonths(1);
    QMap<QString, qint64> durations, artists, genres, songs, weekdays;
    int active = 0, plays = 0;
    qint64 total = 0;
    const auto &history = m_library->m_dailyListening;
    for (auto i = history.cbegin(); i != history.cend(); ++i) {
        const auto date = QDate::fromString(i.key(), Qt::ISODate);
        if (!date.isValid() || (period != "personality" && (date < start || date >= end))) continue;
        const auto entries = i.value().toMap();
        qint64 day = 0;
        for (auto e = entries.cbegin(); e != entries.cend(); ++e) {
            const auto metrics = e.value().toMap();
            const auto ms = metrics["ms"].toLongLong();
            if (ms <= 0) continue;
            plays += metrics["plays"].toInt();
            durations[e.key()] += ms;
            day += ms;
        }
        if (day) { ++active; total += day; weekdays[date.toString("dddd")] += day; }
    }
    for (auto it = durations.cbegin(); it != durations.cend(); ++it) {
        const auto track = m_library->trackForUrl(it.key());
        if (track.isEmpty()) continue;
        const auto artist = track["artist"].toString(), genre = track["genre"].toString();
        if (!artist.isEmpty() && artist != "Unknown artist") artists[artist] += it.value();
        if (!genre.isEmpty() && genre != "Unknown genre") genres[genre] += it.value();
        songs[track["title"].toString() + " · " + artist] += it.value();
    }
    return {{"period", period == "personality" ? tr("Listening personality") : start.toString(year ? "yyyy" : "MMMM yyyy")},
        {"ms", total}, {"plays", plays}, {"days", active}, {"tracks", durations.size()}, {"artists", ranked(artists)},
        {"genres", ranked(genres)}, {"songs", ranked(songs)}, {"weekdays", ranked(weekdays)}, {"artistCount", artists.size()}};
}
