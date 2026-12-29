#pragma once

#include <QCache>
#include <QObject>
#include <QTimer>
#include <QUrl>
#include <QVariantList>

#include <QFutureWatcher>

// Bins use absolute song time. Zero means that no samples have arrived yet.
class Waveform : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList levels READ levels NOTIFY levelsChanged)
    Q_PROPERTY(bool scanning READ scanning NOTIFY statusChanged)
    Q_PROPERTY(bool complete READ complete NOTIFY statusChanged)
    Q_PROPERTY(bool available READ available NOTIFY statusChanged)
public:
    explicit Waveform(QObject *parent = nullptr);
    ~Waveform() override;
    static constexpr int bins = 768;
    static void measure(QByteArray &levels, const char *pcm, int frames, int channels, qint64 start, qint64 length);
    void update(const QUrl &source, qint64 duration, const QByteArray &levels);
    QVariantList levels() const;
    bool scanning() const { return m_job; }
    bool complete() const { return !m_full.isEmpty(); }
    bool available() const;
    void setOnBattery(bool battery) {
        m_onBattery = battery;
        if (battery) cancel();
        emit statusChanged();
    }
    Q_INVOKABLE void generate();
    Q_INVOKABLE void cancel();
signals:
    void levelsChanged();
    void statusChanged();
    void failed();
private:
    bool m_onBattery = false;
    void publish();
    QUrl m_source;
    qint64 m_duration = 0;
    QByteArray m_live, m_scan, m_full;
    QString m_key;
    QCache<QString, QByteArray> m_cache{64};
    QFutureWatcher<QByteArray> *m_job = nullptr;
    QTimer m_refresh;
};
