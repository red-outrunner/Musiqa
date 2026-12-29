#pragma once
#include <QFutureWatcher>
#include <QObject>
#include <QSettings>
#include <QTimer>
#include <QUrl>
#include <QVariantMap>

class PlaybackEngine;

class ListeningTools : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool canAnalyze READ canAnalyze NOTIFY analysisChanged)
    Q_PROPERTY(bool hasFfmpeg READ hasFfmpeg CONSTANT)
    Q_PROPERTY(double speed READ speed WRITE setSpeed NOTIFY processingChanged)
    Q_PROPERTY(bool skipSilence READ skipSilence WRITE setSkipSilence NOTIFY processingChanged)
    Q_PROPERTY(bool resumeLongTracks READ resumeLongTracks WRITE setResumeLongTracks NOTIFY preferencesChanged)
    Q_PROPERTY(bool deviceProfiles READ deviceProfiles WRITE setDeviceProfiles NOTIFY preferencesChanged)
    Q_PROPERTY(qint64 loopA READ loopA NOTIFY loopChanged)
    Q_PROPERTY(qint64 loopB READ loopB NOTIFY loopChanged)
    Q_PROPERTY(QVariantList chapters READ chapters NOTIFY chaptersChanged)
    Q_PROPERTY(QString chapterStatus READ chapterStatus NOTIFY chaptersChanged)
    Q_PROPERTY(bool analyzing READ analyzing NOTIFY analysisChanged)
    Q_PROPERTY(QString analysisStatus READ analysisStatus NOTIFY analysisChanged)
public:
    explicit ListeningTools(PlaybackEngine *player);
    ~ListeningTools() override;
    void setOnBattery(bool battery);
    bool canAnalyze() const;
    bool hasFfmpeg() const { return m_tempoAvailable; }
    double speed() const { return m_speed; }
    bool skipSilence() const { return m_skip; }
    bool resumeLongTracks() const { return m_resume; }
    bool deviceProfiles() const { return m_profiles; }
    void setSpeed(double speed);
    void setSkipSilence(bool enabled);
    void setResumeLongTracks(bool enabled);
    void setDeviceProfiles(bool enabled);
    qint64 loopA() const { return m_a; }
    qint64 loopB() const { return m_b; }
    Q_INVOKABLE bool markA(qint64 position);
    Q_INVOKABLE bool markB(qint64 position);
    Q_INVOKABLE void clearLoop();
    void resetLoop();
    void saveProfile(const QString &key);
    void restoreProfile(const QString &key);
    Q_INVOKABLE void activateProfile();
    Q_INVOKABLE qint64 resumePosition(const QUrl &url, qint64 duration) const;
    void remember(const QUrl &url, qint64 position, qint64 duration, bool force);
    void flush();
    QVariantList chapters() const { return m_chapters; }
    QString chapterStatus() const { return m_chapterStatus; }
    Q_INVOKABLE void requestQuality(const QUrl &url);
    static QString describeAudio(const QUrl &url);
    Q_INVOKABLE void readChapters(const QUrl &track, const QUrl &cue);
    static QVariantList parseCue(const QByteArray &data, const QString &track);
    bool analyzing() const { return m_analyzing; }
    QString analysisStatus() const { return m_analysisStatus; }
    Q_INVOKABLE void analyze(const QStringList &urls);
    Q_INVOKABLE void cancelAnalysis();
    QVariantMap gainFor(const QUrl &url) const;
signals:
    void processingChanged();
    void preferencesChanged();
    void loopChanged();
    void volumeRequested(double value);
    void qualityReady(const QUrl &url, const QString &description);
    void chaptersChanged();
    void analysisChanged();
private:
    void updateProcessing();
    PlaybackEngine *m_player;
    QSettings m_settings;
    bool m_tempoAvailable;
    double m_speed = 1;
    bool m_skip = false, m_resume = true, m_profiles = false, m_ready = false, m_restoring = false;
    qint64 m_a = -1, m_b = -1;
    QVariantMap m_positions;
    bool m_dirty = false;
    QTimer m_checkpoint;
    QVariantList m_chapters;
    QString m_chapterStatus, m_analysisStatus;
    QFutureWatcher<QVariantMap> *m_chapterReader = nullptr;
    QFutureWatcher<QVariantMap> m_analysis;
    bool m_onBattery = false, m_analyzing = false;
    int m_total = 0, m_done = 0, m_failed = 0, m_measured = 0;
};
