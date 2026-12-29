#pragma once

#include <QAudioDecoder>
#include <QAudioFormat>
#include <QTimer>
#include <QVariantMap>
#include <QUrl>
#include <QFutureWatcher>
#include <memory>

// Frame numbers are absolute within the song, even after a seek or ring wrap.
class PcmTrack : public QObject
{
    Q_OBJECT
public:
    PcmTrack(const QUrl &url, const QAudioFormat &format);
    ~PcmTrack() override;
    void decode(qint64 frame = 0);
    void seekTo(qint64 frame);
    void cancelDecode();
    bool suspendVisuals = false;
    qint64 targetFrame() const { return m_target; }
    qint64 pcmBytes() const { return m_pcm.capacity(); }
    bool streaming() const { return m_capacity > 0; }
    bool hasDuration() const { return complete || m_estimatedFrames > 0; }
    qint64 firstFrame() const { return m_first; }
    bool contains(qint64 frame) const { return frame >= m_first && frame < m_frames; }
    void setInfo(const QVariantMap &info);
    void loadReplayGain(const QString &mode);
    QVariantMap replayGainInfo, analyzedGain;
    double gainScale(const QString &mode) const;
    // The ring stores output frames. File timestamps stay in source time.
    double speed = 1;
    bool skipSilence = false;
    qint64 resumeMs = 0, refillLimit = 0;
    qint64 mediaTime(qint64 frame) const { return qRound64(frame * 1000.0 * speed / format.sampleRate()); }
    qint64 frameAt(qint64 ms) const { return qRound64(ms * (format.sampleRate() / 1000.0) / speed); }
    qint64 audioStart() const { return resumeMs ? frameAt(resumeMs) : (m_introPending ? -1 : m_audioStart); }
    qint64 audioEnd() const { return complete ? m_frames - m_trimEnd : durationFrames(); }
    qint64 availableEnd() const { return m_frames - m_trimEnd; }
    void setWaveformEnabled(bool enabled);
    QByteArray waveform;
    bool append(const char *data, qint64 bytes);
    QByteArray readFrames(qint64 position, int count);
    qint64 frames() const { return m_frames; }
    qint64 durationFrames() const;
    bool complete = false;
    QString error;
    QUrl url;
    QAudioFormat format;
signals:
    void ready();
private:
    struct Pipe;
    void startDecoder();
    void requestThrough(qint64 position);
    void readQtBuffer();
    void receive(const QByteArray &data, bool finished, const QString &failure);
    std::shared_ptr<Pipe> m_pipe;
    std::unique_ptr<QAudioDecoder> m_decoder;
    QTimer m_start;
    QByteArray m_pcm;
    bool m_waveformEnabled = false;
    qint64 m_first = 0, m_origin = 0, m_capacity = 0, m_target = 0;
    qint64 m_discard = 0;
    qint64 m_frames = 0;
    qint64 m_estimatedFrames = 0;
    qint64 m_audioStart = 0, m_lastSound = 0, m_trimEnd = 0;
    bool m_introPending = false;
    void inspectSilence(const char *data, int frames);
    QString m_gainMode;
    QStringList m_albumFiles;
    QStringList m_requestedFiles;
    QFutureWatcher<QVariantMap> m_replayGainReader;
};

struct MixerEvent
{
    enum Kind { Started, Progress, Finished, QueueEnded } kind;
    qint64 offset = 0;
    QString entryId, token;
    QUrl url;
    qint64 position = 0, duration = 0; // Frames, relative to the file.
    std::shared_ptr<PcmTrack> track;
};

struct MixerBlock
{
    QByteArray pcm;
    QList<MixerEvent> events;
    bool waiting = false;
};

class AudioMixer
{
public:
    struct Voice {
        std::shared_ptr<PcmTrack> track;
        QString entryId, token;
        qint64 frame = 0;
        double gain = 1;
    };
    explicit AudioMixer(int sampleRate = 48000, int channels = 2);
    void setCurrent(const std::shared_ptr<PcmTrack> &track, const QString &entryId, qint64 frame = 0, const QString &token = {});
    void setNext(const std::shared_ptr<PcmTrack> &track, const QString &entryId);
    bool crossfadeTo(const std::shared_ptr<PcmTrack> &track, const QString &entryId, double seconds);
    void seek(qint64 frame);
    void clear();
    MixerBlock render(int frames);
    const Voice &current() const { return m_current; }
    const Voice &next() const { return m_next; }
    const Voice &outgoing() const { return m_outgoing; }
    qint64 loopStart = 0, loopEnd = 0;
    bool gapless = true;
    double crossfadeSeconds = 0;
    bool stopAfterCurrent = false;
    QString replayGainMode = QStringLiteral("off");
    bool ended() const { return m_ended; }
    static QPair<qint64, qint64> transitionPlan(const PcmTrack &from, const PcmTrack &to, double seconds);
private:
    MixerEvent event(MixerEvent::Kind kind, const Voice &voice, qint64 offset) const;
    Voice newVoice(const std::shared_ptr<PcmTrack> &track, const QString &id, qint64 frame = 0);
    int m_rate, m_channels;
    quint64 m_serial = 0;
    QString m_tokenPrefix;
    Voice m_current, m_next, m_outgoing;
    qint64 m_fadeLength = 0, m_fadeFrame = 0;
    bool m_startPending = false, m_ended = false;
};
