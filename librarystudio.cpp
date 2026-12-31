#include "storagepaths.h"
#include "librarystudio.h"
#include "tracklibrary.h"
#include "librarymaintenance.h"
#include <QGuiApplication>
#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QRegularExpression>
#include <QUuid>

namespace {
QString uniqueId() { return QUuid::createUuid().toString(QUuid::WithoutBraces); }
QString registryPath(const QSettings &settings)
{
    const auto path = qApp->property("profileRegistry").toString();
    return path.isEmpty() ? StoragePaths::fileBase(settings) + ".profiles.ini" : path;
}
}

QObject *TrackListModel::studio()
{
    if (!m_studio) m_studio = new LibraryStudio(this);
    return m_studio;
}

LibraryStudio::LibraryStudio(TrackListModel *library)
    : QObject(library), m_library(library), m_settings(library->m_settings),
      m_registry(registryPath(m_settings), QSettings::IniFormat),
      m_local(StoragePaths::fileBase(m_settings) + ".local.ini", QSettings::IniFormat)
{
    connect(static_cast<LibraryMaintenance *>(library->maintenance()), &LibraryMaintenance::restored, this, &LibraryStudio::changed);
}

bool LibraryStudio::report(const QString &text, bool success)
{
    m_message = text;
    emit changed();
    return success;
}

void LibraryStudio::selectStartupProfile()
{
    const auto path = StoragePaths::fileBase(StoragePaths::preferences()) + ".profiles.ini";
    qApp->setProperty("profileRegistry", path);
    QSettings registry(path, QSettings::IniFormat);
    const auto id = registry.value("active").toString();
    if (QUuid(id).isNull() || !registry.value("names").toMap().contains(id)) return;
    qApp->setProperty("libraryProfile", id);
    StoragePaths::selectLibrary(id);
    QGuiApplication::setApplicationDisplayName("Musica");
    auto settings = StoragePaths::preferences();
    if (!settings.contains("library/folders")) settings.setValue("library/folders", QStringList{});
}

QString LibraryStudio::profile() const
{
    return qApp->property("libraryProfile").toString();
}

QVariantList LibraryStudio::profiles() const
{
    QVariantList result{QVariantMap{{"name", tr("Main library")}, {"id", QString()}}};
    const auto names = m_registry.value("names").toMap();
    for (auto i = names.cbegin(); i != names.cend(); ++i)
        result.append(QVariantMap{{"name", i.value()}, {"id", i.key()}});
    return result;
}

bool LibraryStudio::createProfile(const QString &name)
{
    const auto label = name.simplified();
    if (label.isEmpty() || label.size() > 80) return report(tr("Enter a library name of up to 80 characters."));
    for (const auto &entry : profiles())
        if (entry.toMap()["name"].toString().compare(label, Qt::CaseInsensitive) == 0) return report(tr("This library already exists."));
    auto names = m_registry.value("names").toMap();
    names[uniqueId()] = label;
    m_registry.setValue("names", names);
    m_registry.sync();
    if (m_registry.status() != QSettings::NoError) return report(tr("Couldn't save the library."));
    return report(tr("Library created. Select it to switch."), true);
}

bool LibraryStudio::switchProfile(const QString &id)
{
    if (id == profile() || (!id.isEmpty() && !m_registry.value("names").toMap().contains(id))) return false;
    if (m_library->metadataBusy() || m_library->scanning() || m_library->openingFiles()
        || static_cast<LibraryMaintenance *>(m_library->maintenance())->busy())
        return report(tr("Finish the active library operation before switching."));
    m_registry.setValue("active", id);
    m_registry.sync();
    if (m_registry.status() != QSettings::NoError) return report(tr("Couldn't change libraries."));
    emit restartRequested();
    return true;
}

bool LibraryStudio::smartQueue() const { return m_settings.value("library/smartQueue", false).toBool(); }
void LibraryStudio::setSmartQueue(bool enabled) { m_settings.setValue("library/smartQueue", enabled); emit changed(); }
bool LibraryStudio::automaticBackup() const { return m_local.value("auto", false).toBool(); }
void LibraryStudio::setAutomaticBackup(bool enabled) { m_local.setValue("auto", enabled); emit changed(); }
QString LibraryStudio::lastBackup() const { return m_local.value("last").toString(); }
QString LibraryStudio::backupFolder() const
{
    return m_local.value("folder", QFileInfo(StoragePaths::fileBase(m_settings)).dir().filePath("Backups/" + (profile().isEmpty() ? "Main" : profile()))).toString();
}
bool LibraryStudio::chooseBackupFolder(const QUrl &url)
{
    if (!url.isLocalFile() || !QFileInfo(url.toLocalFile()).isDir()) return report(tr("Choose a local directory."));
    m_local.setValue("folder", url.toLocalFile());
    m_local.remove("last");
    emit changed();
    return true;
}
bool LibraryStudio::backupDue() const
{
    return automaticBackup() && m_library->libraryReady() && !m_library->scanning() && !m_library->openingFiles()
        && !m_library->metadataBusy() && lastBackup() != QDate::currentDate().toString(Qt::ISODate);
}
void LibraryStudio::showBackups() const { QDesktopServices::openUrl(QUrl::fromLocalFile(backupFolder())); }

bool LibraryStudio::backup(const QVariantMap &extra)
{
    QDir dir(backupFolder());
    if (!dir.mkpath(".")) return report(tr("Cannot create the backup directory."));
    const auto prefix = "Musica-" + (profile().isEmpty() ? "Main" : profile()) + "-";
    const auto path = dir.filePath(prefix + QDateTime::currentDateTime().toString("yyyyMMdd-hhmmss-zzz") + ".musica-backup");
    if (!static_cast<LibraryMaintenance *>(m_library->maintenance())->createBackup(QUrl::fromLocalFile(path), extra))
        return report(tr("Backup failed. Check the destination and try again."));
    auto created = m_local.value("backups").toStringList();
    created.prepend(path);
    while (created.size() > 7) {
        const QFileInfo old(created.takeLast());
        if (old.dir() == dir && old.fileName().startsWith(prefix) && old.suffix() == "musica-backup" && !old.isSymLink())
            QFile::remove(old.filePath());
    }
    m_local.setValue("backups", created);
    m_local.setValue("last", QDate::currentDate().toString(Qt::ISODate));
    return report(tr("Backup saved to %1").arg(path), true);
}

QStringList LibraryStudio::tags(const QString &url) const
{
    return m_settings.value("library/customTags").toMap().value(url).toStringList();
}
QStringList LibraryStudio::allTags() const
{
    QStringList result;
    const auto saved = m_settings.value("library/customTags").toMap();
    for (const auto &v : saved) for (const auto &tag : v.toStringList())
        if (!result.contains(tag, Qt::CaseInsensitive)) result.append(tag);
    result.sort(Qt::CaseInsensitive);
    return result;
}

bool LibraryStudio::editTags(const QStringList &urls, const QString &names, const QString &operation)
{
    if (operation != "add" && operation != "remove" && operation != "replace") return false;
    auto data = m_settings.value("library/customTags").toMap();
    QStringList incoming;
    for (const auto &raw : names.split(',')) {
        const auto tag = raw.simplified();
        if (tag.size() > 64) return report(tr("Tag names can be up to 64 characters."));
        if (!tag.isEmpty() && !incoming.contains(tag, Qt::CaseInsensitive)) incoming.append(tag);
    }
    if (incoming.isEmpty() && operation != "replace") return report(tr("Enter a tag first."));
    int count = 0;
    for (const auto &url : urls) {
        if (m_library->trackForUrl(url).isEmpty()) continue;
        auto values = operation == "replace" ? QStringList{} : data.value(url).toStringList();
        for (const auto &tag : incoming) {
            if (operation == "remove") values.removeIf([&](const auto &v) { return !v.compare(tag, Qt::CaseInsensitive); });
            else if (!values.contains(tag, Qt::CaseInsensitive)) values.append(tag);
        }
        if (values.isEmpty()) data.remove(url); else data[url] = values;
        ++count;
    }
    if (!count) return report(tr("Choose at least one song."));
    m_settings.setValue("library/customTags", data);
    return report(tr("Updated tags on %1 songs.").arg(count), true);
}

QVariantList LibraryStudio::tree() const
{
    QVariantMap nodes = m_settings.value("library/playlistFolders").toMap();
    const auto parents = m_settings.value("library/playlistParents").toMap();
    for (const auto &v : m_library->m_playlistData) {
        const auto p = v.toMap();
        nodes[p["id"].toString()] = QVariantMap{{"name", p["name"]}, {"folder", false}};
    }
    QVariantList rows;
    for (auto i = nodes.cbegin(); i != nodes.cend(); ++i) {
        auto item = i.value().toMap();
        item["id"] = i.key();
        auto current = parents.value(i.key()).toString();
        item["parentId"] = nodes.contains(current) ? current : QString();
        QStringList path{item["name"].toString()};
        QSet<QString> ancestors{i.key()};
        while (nodes.contains(current) && !ancestors.contains(current)) {
            ancestors.insert(current);
            path.prepend(nodes[current].toMap()["name"].toString());
            current = parents.value(current).toString();
        }
        item["path"] = path.join("  /  ");
        rows.append(item);
    }
    std::sort(rows.begin(), rows.end(), [](const auto &a, const auto &b) {
        return a.toMap()["path"].toString().localeAwareCompare(b.toMap()["path"].toString()) < 0;
    });
    return rows;
}

bool LibraryStudio::createFolder(const QString &name, const QString &parent)
{
    if (name.simplified().isEmpty()) return report(tr("Enter a folder name."));
    auto folders = m_settings.value("library/playlistFolders").toMap();
    const auto id = uniqueId();
    folders[id] = QVariantMap{{"name", name.simplified()}, {"folder", true}};
    m_settings.setValue("library/playlistFolders", folders);
    if (moveNode(id, parent)) return report(tr("Folder created."), true);
    folders.remove(id); m_settings.setValue("library/playlistFolders", folders); emit changed();
    return false;
}

bool LibraryStudio::moveNode(const QString &id, const QString &parent)
{
    auto links = m_settings.value("library/playlistParents").toMap();
    QSet<QString> ids;
    for (const auto &item : tree()) ids.insert(item.toMap()["id"].toString());
    if (!ids.contains(id) || (!parent.isEmpty() && !ids.contains(parent))) return report(tr("Choose a valid destination."));
    QSet<QString> visited{id};
    for (QString p = parent; !p.isEmpty(); p = links.value(p).toString()) {
        if (visited.contains(p)) return report(tr("A playlist or folder cannot contain itself."));
        visited.insert(p);
    }
    if (parent.isEmpty()) links.remove(id); else links[id] = parent;
    m_settings.setValue("library/playlistParents", links);
    return report(tr("Playlist organization updated."), true);
}

bool LibraryStudio::removeFolder(const QString &id)
{
    auto folders = m_settings.value("library/playlistFolders").toMap();
    if (!folders.remove(id)) return false;
    auto links = m_settings.value("library/playlistParents").toMap();
    const auto parent = links.take(id);
    for (auto &value : links) if (value.toString() == id) value = parent;
    m_settings.setValue("library/playlistFolders", folders);
    m_settings.setValue("library/playlistParents", links);
    return report(tr("Folder removed. Its contents moved up one level."), true);
}

QVariantList LibraryStudio::nestedSongs(const QString &id) const
{
    const auto rows = tree();
    QSet<QString> descendants{id}, seen;
    QVariantList result;
    QStringList pending{id};
    while (!pending.isEmpty()) {
        const auto key = pending.takeFirst();
        for (const auto &row : rows) {
            const auto item = row.toMap();
            const auto child = item["id"].toString();
            if (item["parentId"].toString() == key && !descendants.contains(child)) {
                descendants.insert(child);
                pending.append(child);
            }
            if (key != child || item["folder"].toBool()) continue;
            for (const auto &song : m_library->tracksForGroup("playlist", key)) {
                const auto url = song.toMap()["fileUrl"].toString();
                if (!seen.contains(url)) result.append(song);
                seen.insert(url);
            }
        }
    }
    return result;
}

QVariantList LibraryStudio::deleted() const
{
    QVariantList result;
    for (const auto &v : m_local.value("deleted").toList()) {
        const auto item = v.toMap();
        if (!item.contains("playlist") || !std::any_of(m_library->m_playlistData.cbegin(), m_library->m_playlistData.cend(),
                [&](const auto &entry) { return entry.toMap()["id"] == item["playlist"].toMap()["id"]; }))
            result.append(item);
    }
    return result;
}

void LibraryStudio::recordPlaylist(const QVariantMap &playlist)
{
    auto rows = deleted();
    rows.prepend(QVariantMap{{"id", uniqueId()}, {"playlist", playlist}, {"name", playlist["name"]},
        {"when", QDateTime::currentDateTime().toString("yyyy-MM-dd hh:mm")}});
    m_local.setValue("deleted", rows.mid(0, 500));
    emit changed();
}

void LibraryStudio::recordDeleted(const QString &url, const QString &path)
{
    const auto track = m_library->trackForUrl(url);
    QVariantMap members;
    for (const auto &v : m_library->m_playlistData) {
        const auto playlist = v.toMap();
        const int index = playlist["urls"].toStringList().indexOf(url);
        if (index >= 0) members[playlist["id"].toString()] = index;
    }
    auto rows = m_local.value("deleted").toList();
    const QFileInfo info(path);
    auto tagsByUrl = m_settings.value("library/customTags").toMap();
    const auto savedTags = tagsByUrl.take(url);
    if (savedTags.isValid()) m_settings.setValue("library/customTags", tagsByUrl);
    rows.prepend(QVariantMap{{"id", uniqueId()}, {"track", track}, {"name", track["title"]}, {"trash", path},
        {"size", info.isFile() ? info.size() : track.value("size").toLongLong()},
        {"modified", info.isFile() ? info.lastModified().toMSecsSinceEpoch() : track.value("modified").toLongLong()},
        {"tags", savedTags}, {"members", members}, {"favorite", m_library->m_favorites.contains(url)}, {"override", m_library->m_albumOverrides.value(url)},
        {"when", QDateTime::currentDateTime().toString("yyyy-MM-dd hh:mm")}});
    m_local.setValue("deleted", rows.mid(0, 500));
    emit changed();
}

bool LibraryStudio::recover(const QString &id)
{
    if (m_library->scanning() || m_library->metadataBusy() || m_library->openingFiles()) return report(tr("Wait for library changes to finish."));
    auto rows = deleted();
    for (int i = 0; i < rows.size(); ++i) {
        const auto item = rows[i].toMap();
        if (item["id"] != id) continue;
        QString restoredName = item["name"].toString();
        if (item.contains("playlist")) {
            auto playlist = item["playlist"].toMap();
            QSet<QString> names;
            for (const auto &entry : m_library->m_playlistData)
                names.insert(entry.toMap()["name"].toString().toCaseFolded());
            const auto originalName = restoredName;
            for (int number = 2; names.contains(restoredName.toCaseFolded()); ++number) {
                const auto suffix = QStringLiteral(" (%1)").arg(number);
                restoredName = originalName.left(80 - suffix.size()).trimmed() + suffix;
            }
            playlist["name"] = restoredName;
            m_library->m_playlistData.append(playlist);
        } else {
            const auto track = item["track"].toMap();
            const auto url = track["fileUrl"].toString(), original = QUrl(url).toLocalFile(), trash = item["trash"].toString();
            const QFileInfo source(trash), target(original);
            const bool moved = !trash.isEmpty() && source.isFile();
            if (moved && (target.exists() || target.isSymLink())) return report(tr("The original path is occupied. No file was overwritten."));
            const auto file = moved ? source : target;
            if (file.isSymLink() || !file.isFile() || file.size() != item["size"].toLongLong()
                || file.lastModified().toMSecsSinceEpoch() != item["modified"].toLongLong())
                return report(tr("Restore the original file from system Trash first, then try again. The file is missing or changed."));
            if (moved && (!QDir().mkpath(target.absolutePath()) || !QFile::rename(trash, original)))
                return report(tr("Could not restore the file to its original folder."));
            if (moved && source.dir().dirName() == "files")
                QFile::remove(source.dir().filePath("../info/" + source.fileName() + ".trashinfo"));
            m_library->ensureTracksLoaded();
            if (!m_library->m_trackRows.contains(url)) {
                m_library->m_trackRows[url] = m_library->m_tracks.size();
                m_library->m_tracks.append(track);
            }
            if (!m_library->m_files.contains(original)) m_library->m_files.append(original);
            if (item["favorite"].toBool() && !m_library->m_favorites.contains(url)) m_library->m_favorites.append(url);
            if (item["override"].isValid()) m_library->m_albumOverrides[url] = item["override"];
            if (item["tags"].isValid()) {
                auto tagsByUrl = m_settings.value("library/customTags").toMap();
                tagsByUrl[url] = item["tags"];
                m_settings.setValue("library/customTags", tagsByUrl);
            }
            m_library->m_playCounts[url] = track["playCount"];
            m_library->m_addedAt[url] = track["addedAt"];
            const auto members = item["members"].toMap();
            for (auto &v : m_library->m_playlistData) {
                auto playlist = v.toMap();
                const auto key = playlist["id"].toString();
                auto urls = playlist["urls"].toStringList();
                if (members.contains(key) && !urls.contains(url)) {
                    urls.insert(qBound(0, members[key].toInt(), int(urls.size())), url);
                    playlist["urls"] = urls;
                    v = playlist;
                }
            }
        }
        rows.removeAt(i);
        m_local.setValue("deleted", rows);
        m_library->publishUpdates();
        m_library->saveListeningState();
        m_library->saveSettings();
        return report(tr("Restored %1").arg(restoredName), true);
    }
    return report(tr("This item was already restored."));
}

QVariantMap LibraryStudio::corrections(const QString &url, const QVariantMap &fields) const
{
    const auto track = m_library->trackForUrl(url);
    if (track.isEmpty()) return {};
    const QFileInfo file(QUrl(url).toLocalFile());
    QString title = file.completeBaseName().replace('_', ' ').simplified();
    static const QRegularExpression prefix(R"(^(\d{1,3})[. -]+\s*)");
    auto number = prefix.match(title);
    if (number.hasMatch()) title.remove(0, number.capturedLength());
    const int split = title.indexOf(" - ");
    const auto artist = split > 0 ? title.left(split).simplified() : track["artist"].toString();
    if (split > 0) title = title.mid(split + 3).trimmed();
    QVariantMap suggested;
    const QVariantMap guesses{{"title", title}, {"artist", artist}, {"albumArtist", artist},
        {"album", track["album"]}, {"genre", track["genre"]}, {"date", track["year"]},
        {"trackNumber", number.hasMatch() ? QString::number(number.captured(1).toInt()) : QString()}};
    for (auto i = guesses.cbegin(); i != guesses.cend(); ++i) {
        const auto before = fields.value(i.key()).toString();
        auto value = before.simplified().replace('_', ' ').simplified();
        if (value.isEmpty() || value.startsWith("Unknown ", Qt::CaseInsensitive)
            || (i.key() == "title" && before == file.completeBaseName())) value = i.value().toString().simplified();
        if (!value.isEmpty() && !value.startsWith("Unknown ", Qt::CaseInsensitive) && value != before
            && value != "Singles" && value != "0") suggested[i.key()] = value;
    }
    return suggested;
}
