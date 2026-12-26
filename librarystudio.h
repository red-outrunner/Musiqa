#pragma once
#include <QObject>
#include <memory>
#include <QDate>
#include <QElapsedTimer>
#include <QSettings>
#include <QUrl>
#include <QVariantMap>
#include <QTemporaryDir>

class TrackListModel;
class QNetworkAccessManager;
class QNetworkReply;

class LibraryStudio : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString message READ message NOTIFY changed)
    Q_PROPERTY(bool smartQueue READ smartQueue WRITE setSmartQueue NOTIFY changed)
    Q_PROPERTY(bool automaticBackup READ automaticBackup WRITE setAutomaticBackup NOTIFY changed)
    Q_PROPERTY(QString backupFolder READ backupFolder NOTIFY changed)
    Q_PROPERTY(QString lastBackup READ lastBackup NOTIFY changed)
    Q_PROPERTY(QString profile READ profile CONSTANT)
    Q_PROPERTY(QVariantList profiles READ profiles NOTIFY changed)
    Q_PROPERTY(bool searching READ searching NOTIFY artworkChanged)
    Q_PROPERTY(QString artworkStatus READ artworkStatus NOTIFY artworkChanged)
public:
    explicit LibraryStudio(TrackListModel *library);
    static void selectStartupProfile();
    QString profile() const;
    QVariantList profiles() const;
    Q_INVOKABLE bool createProfile(const QString &name);
    Q_INVOKABLE bool switchProfile(const QString &id);
    QString message() const { return m_message; }
    bool smartQueue() const;
    void setSmartQueue(bool enabled);
    bool automaticBackup() const;
    void setAutomaticBackup(bool enabled);
    QString lastBackup() const;
    QString backupFolder() const;
    Q_INVOKABLE bool chooseBackupFolder(const QUrl &url);
    Q_INVOKABLE bool backupDue() const;
    Q_INVOKABLE bool backup(const QVariantMap &extra);
    Q_INVOKABLE void showBackups() const;
    Q_INVOKABLE QVariantList discover(const QString &kind, const QString &seed, const QStringList &exclude, int days) const;
    Q_INVOKABLE QVariantMap summary(const QString &period, int offset) const;
    Q_INVOKABLE QStringList tags(const QString &url) const;
    Q_INVOKABLE QStringList allTags() const;
    Q_INVOKABLE bool editTags(const QStringList &urls, const QString &names, const QString &operation);
    Q_INVOKABLE QVariantList tree() const;
    Q_INVOKABLE bool createFolder(const QString &name, const QString &parent);
    Q_INVOKABLE bool moveNode(const QString &id, const QString &parent);
    Q_INVOKABLE bool removeFolder(const QString &id);
    Q_INVOKABLE QVariantList nestedSongs(const QString &id) const;
    Q_INVOKABLE QVariantList deleted() const;
    Q_INVOKABLE bool recover(const QString &id);
    void recordDeleted(const QString &url, const QString &trashPath);
    void recordPlaylist(const QVariantMap &playlist);
    Q_INVOKABLE QVariantMap corrections(const QString &url, const QVariantMap &fields) const;
    Q_INVOKABLE void searchArtwork(const QString &artist, const QString &album, const QString &groupId = {});
    Q_INVOKABLE void cancelArtwork();
    bool searching() const { return m_reply != nullptr; }
    QString artworkStatus() const { return m_artworkStatus; }
signals:
    void changed();
    void restartRequested();
    void artworkChanged();
    void artworkReady(const QUrl &image);
private:
    bool report(const QString &message, bool success = false);
    void requestImage(const QUrl &url, bool metadata);
    void setArtworkStatus(const QString &status);
    TrackListModel *m_library;
    QSettings &m_settings;
    QSettings m_registry, m_local;
    QString m_message, m_artworkStatus;
    QNetworkAccessManager *m_network = nullptr;
    QNetworkReply *m_reply = nullptr;
    QElapsedTimer m_lastLookup;
    std::unique_ptr<QTemporaryDir> m_images;
    QStringList m_releases;
};
