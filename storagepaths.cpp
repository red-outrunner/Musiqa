#include "storagepaths.h"
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QUrl>
#include <QSqlDatabase>
#include <QSqlQuery>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QUuid>
#ifdef Q_OS_WIN
#include <qt_windows.h>
#endif

namespace {
QString registryName;

bool validName(const QString &name)
{
    return name == "Musica" || (name.startsWith("Musica-") && !QUuid(name.mid(7)).isNull()
        && name.mid(7) == QUuid(name.mid(7)).toString(QUuid::WithoutBraces));
}

#ifdef Q_OS_WIN
QString userDirectory()
{
    auto root = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    if (!QDir::isAbsolutePath(root)) root = QDir::home().absoluteFilePath("AppData/Local");
    return StoragePaths::windowsDirectory(root);
}
#endif

// Only bring over generated covers referenced by this library. Thumbnails
// and Qt's render caches are disposable and will be regenerated on demand.
bool importCovers(QSqlDatabase &db, const QDir &target, const QString &name)
{
    const QDir old(target.filePath(name + "/cache/artwork"));
    if (!old.exists()) return true;
    const QDir covers(target.filePath("cache/artwork"));
    const QRegularExpression generated("^[a-f0-9]{64}[.]jpg$");
    QSqlQuery rows(db);
    if (!rows.exec("SELECT rowid, payload FROM entries")) return false;
    QMap<qint64, QByteArray> updates;
    while (rows.next()) {
        auto row = QJsonDocument::fromJson(rows.value(1).toByteArray()).object();
        const auto path = QUrl(row.value("artwork").toString()).toLocalFile();
        if (path.isEmpty()) continue;
        const QFileInfo image(path);
        if (image.absoluteDir() != old || !generated.match(image.fileName()).hasMatch()
            || image.isSymLink() || !image.isFile()) continue;
        const auto file = covers.filePath(image.fileName());
        if (!covers.exists(image.fileName()) && (!covers.mkpath(".") || !QFile::copy(path, file))) continue;
        row["artwork"] = QUrl::fromLocalFile(file).toString();
        updates.insert(rows.value(0).toLongLong(), QJsonDocument(row).toJson(QJsonDocument::Compact));
    }
    rows.finish();
    QSqlQuery update(db);
    if (!update.prepare("UPDATE entries SET payload=? WHERE rowid=?")) return false;
    for (auto it = updates.cbegin(); it != updates.cend(); ++it) {
        update.bindValue(0, it.value());
        update.bindValue(1, it.key());
        if (!update.exec()) return false;
    }
    return true;
}

// Open only the private copy. SQLite rebuilds the shared-memory index and
// incorporates committed WAL pages before we publish the database as one file.
bool consolidateDatabase(const QString &path, const QDir &target, const QString &name)
{
    const auto connection = QUuid::createUuid().toString();
    const bool ok = [&] {
        auto db = QSqlDatabase::addDatabase("QSQLITE", connection);
        db.setDatabaseName(path);
        if (!db.open()) return false;
        QSqlQuery query(db);
        if (!query.exec("PRAGMA quick_check") || !query.next() || query.value(0).toString() != "ok") return false;
        if (!query.exec("SELECT kind, id, payload FROM entries LIMIT 0")) return false;
        query.finish();
        if (!db.transaction() || !importCovers(db, target, name) || !db.commit()) return false;
        return query.exec("PRAGMA wal_checkpoint(TRUNCATE)") && query.next() && query.value(0).toInt() == 0;
    }();
    QSqlDatabase::removeDatabase(connection);
    return ok;
}
}

namespace StoragePaths {
QString windowsDirectory(const QString &localAppData)
{
    if (!QDir::isAbsolutePath(localAppData)) return {};
    return QDir(localAppData).filePath("Musica");
}

void configureWindows()
{
#ifdef Q_OS_WIN
    // Qt appends both organization and application to its own cache paths.
    // Keep one stable application name and address the old registry keys explicitly.
    QCoreApplication::setOrganizationName({});
    registryName = QStringLiteral("Musica");
#endif
}

void selectLibrary(const QString &id)
{
    const auto name = "Musica-" + id;
    if (!registryName.isEmpty()) registryName = name;
    else QCoreApplication::setApplicationName(name);
}

QSettings preferences()
{
    if (!registryName.isEmpty())
        return QSettings(QSettings::NativeFormat, QSettings::UserScope, "Musica", registryName);
    return QSettings();
}

QString fileBase(const QSettings &settings)
{
#ifdef Q_OS_WIN
    // Native settings.fileName() is a registry key, never a filesystem path.
    if (settings.format() == QSettings::NativeFormat) {
        const auto name = settings.applicationName();
        return QDir(userDirectory()).filePath(validName(name) ? name : QStringLiteral("Musica"));
    }
#endif
    return settings.fileName();
}

QString cacheDirectory()
{
#ifdef Q_OS_WIN
    if (!registryName.isEmpty()) return QDir(userDirectory()).filePath("cache");
#endif
    return QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
}

bool importLibrary(const QString &source, const QString &destination, const QString &name)
{
    if (!validName(name) || !QDir::isAbsolutePath(source) || !QDir::isAbsolutePath(destination)) return false;
    const QDir old(source), target(destination);
    if (!old.exists() || !target.mkpath(".")) return false;
    const auto database = name + ".library.sqlite";
    if (target.exists(database) || target.exists(database + "-wal") || target.exists(database + "-shm")) return false;
    QTemporaryDir staging(target.filePath(".import-XXXXXX"));
    if (!staging.isValid()) return false;
    QStringList files{name + ".queues.json", name + ".local.ini"};
    if (name == "Musica") files << "display.ini" << "cache.ini" << "Musica.profiles.ini";
    files << database;
    QStringList pending;
    for (const auto &file : files) {
        const QFileInfo info(old.filePath(file));
        if (!info.exists() || target.exists(file)) continue;
        if (!info.isFile() || info.isSymLink() || !QFile::copy(info.filePath(), staging.filePath(file))) return false;
        pending << file;
    }
    if (pending.contains(database)) {
        const auto wal = database + "-wal";
        if (old.exists(wal) && (QFileInfo(old.filePath(wal)).isSymLink()
            || !QFile::copy(old.filePath(wal), staging.filePath(wal)))) return false;
        if (!consolidateDatabase(staging.filePath(database), target, name)) return false;
    }
    // Publish the database last. A retry after interruption keeps files already copied.
    for (const auto &file : pending)
        if (!QFile::rename(staging.filePath(file), target.filePath(file))) return false;
    return !pending.isEmpty();
}

bool offerLegacyImport()
{
#ifdef Q_OS_WIN
    auto settings = preferences();
    if (registryName.isEmpty() || !validName(registryName)
        || (!settings.value("library/databaseReady").toBool() && !settings.value("player/queueStoreInitialized").toBool())
        || QFileInfo::exists(fileBase(settings) + ".library.sqlite")) return true;

    // A drive-root directory can be shared by several accounts. Never silently
    // adopt files from it. Do not search the working directory or other drives.
    const auto drive = qEnvironmentVariable("SystemDrive");
    if (drive.size() != 2 || drive[1] != ':' || !drive[0].isLetter()) return true;
    const auto old = drive + "/HKEY_CURRENT_USER/Software/Musica";
    if (!QFileInfo::exists(old + "/" + registryName + ".library.sqlite")
        && !QFileInfo::exists(old + "/" + registryName + ".queues.json")) return true;
    const auto message = QStringLiteral("An earlier version saved Musica data in %1.\n\n"
        "This folder may be shared with other Windows accounts. If these files are yours, "
        "choose Yes to copy your library and queues to %2. No starts a fresh library. "
        "Cancel closes Musica. Original files will be kept.")
        .arg(QDir::toNativeSeparators(old), QDir::toNativeSeparators(userDirectory()));
    const int answer = MessageBoxW(nullptr, message.toStdWString().c_str(), L"Recover Musica library",
        MB_YESNOCANCEL | MB_ICONQUESTION | MB_DEFBUTTON3);
    if (answer != IDYES) return answer == IDNO;
    if (!importLibrary(old, userDirectory(), registryName)) {
        MessageBoxW(nullptr, L"Musica could not copy the old library. The originals are unchanged. "
            L"Close any older version and check free space before trying again.", L"Musica", MB_OK | MB_ICONERROR);
        return false;
    }
#endif
    return true;
}
}
