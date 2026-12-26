#include "audiomixer.h"
#include "waveform.h"
#include "replaygain.h"
#include "taglibpath.h"
#include <audioproperties.h>
#include <fileref.h>
#include <QtConcurrentRun>

#include <QAudioBuffer>
#include <QMutex>
#include <QWaitCondition>
#include <QThreadPool>
#include <QProcess>
#include <QUuid>
#include <QStandardPaths>
#include <algorithm>
#include <cmath>
#include <cstring>

// The blocking pipe reader runs outside the audio and UI threads. Waiting here
// leaves the OS pipe full, so FFmpeg sleeps instead of filling QProcess RAM.
// The mutex protects both the byte budget and delivery to a live receiver.
struct PcmTrack::Pipe {
    QMutex mutex;
    QWaitCondition demand;
    PcmTrack *receiver = nullptr;
    qint64 allowed = 0;

    void run(const QString &program, const QStringList &args, int frameSize, const QString &probePath)
    {
        QProcess process;
        process.setProgram(program);
        process.setArguments(args);
        QByteArray pending, diagnostics;
        qint64 sent = 0, duration = 0;
        auto deliver = [&](bool finished, const QString &failure) {
            QMutexLocker lock(&mutex);
            if (!receiver) return;
            const auto size = pending.size() / frameSize * frameSize;
            auto chunk = pending.left(size);
            pending.remove(0, size);
            sent += size;
            QMetaObject::invokeMethod(receiver, [track = receiver, session = receiver->m_pipe, chunk, finished, failure, duration] {
                if (track->m_pipe != session) return;
                if (duration > 0 && !track->hasDuration()) track->setInfo({{"duration", duration}});
                track->receive(chunk, finished, failure);
            }, Qt::QueuedConnection);
            duration = 0;
        };
        {
            QMutexLocker lock(&mutex);
            if (!receiver) return;
        }
        process.start(QIODevice::ReadOnly);
        if (!process.waitForStarted(5000)) {
            deliver(true, process.errorString());
            return;
        }
        // Files opened directly can lack a library duration. Probe once off
        // the audio thread so seeking and transition planning work before EOF.
        if (!probePath.isEmpty()) {
            const auto path = TagLibPath::encode(probePath);
            TagLib::FileRef file(TagLibPath::data(path), true, TagLib::AudioProperties::Fast);
            if (!file.isNull() && file.audioProperties())
                duration = file.audioProperties()->lengthInMilliseconds();
        }
        for (;;) {
            {
                QMutexLocker lock(&mutex);
                while (receiver && sent >= allowed) demand.wait(&mutex);
                if (!receiver) break;
            }
            process.waitForReadyRead(50);
            diagnostics = (diagnostics + process.readAllStandardError()).right(2000);
            pending.append(process.readAllStandardOutput());
            if (process.state() == QProcess::NotRunning) {
                QString failure;
                if (process.exitStatus() != QProcess::NormalExit || process.exitCode() != 0) {
                    failure = QString::fromUtf8(diagnostics).trimmed();
                    if (failure.isEmpty()) failure = process.errorString();
                }
                deliver(true, failure);
                return;
            }
            if (pending.size() >= 32768 || (!sent && pending.size() >= frameSize))
                deliver(false, {});
        }
        process.kill();
        process.waitForFinished(1000);
    }
};

PcmTrack::PcmTrack(const QUrl &source, const QAudioFormat &pcmFormat)
    : url(source), format(pcmFormat)
{
    m_start.setSingleShot(true);
    connect(&m_start, &QTimer::timeout, this, &PcmTrack::startDecoder);
    connect(&m_replayGainReader, &QFutureWatcher<QVariantMap>::finished, this, [this] {
        if (m_replayGainReader.isCanceled() || !m_replayGainReader.isFinished()) return;
        replayGainInfo = m_replayGainReader.result();
        emit ready();
    });
}

PcmTrack::~PcmTrack() { m_replayGainReader.cancel(); cancelDecode(); }

void PcmTrack::cancelDecode()
{
    m_start.stop();
    if (const auto pipe = m_pipe) {
        QMutexLocker lock(&pipe->mutex);
        pipe->receiver = nullptr;
        m_pipe.reset();
        pipe->demand.wakeOne();
    }
    if (m_decoder) {
        disconnect(m_decoder.get(), nullptr, this, nullptr);
        m_decoder->stop();
        m_decoder.reset();
    }
}

void PcmTrack::setInfo(const QVariantMap &info)
{
    if (info.value("duration").toLongLong() > 0) m_estimatedFrames = frameAt(info.value("duration").toLongLong());
    if (info.contains("albumFiles")) {
        m_albumFiles = info.value("albumFiles").toStringList();
        if (m_gainMode == "album") loadReplayGain(m_gainMode);
    }
    if (info.contains("analyzedGain")) analyzedGain = info.value("analyzedGain").toMap();
    if (info.contains("replayGain")) replayGainInfo = info.value("replayGain").toMap();
}
double PcmTrack::gainScale(const QString &mode) const
{
    if (mode != "off" && !replayGainInfo.contains(mode + "Gain") && !analyzedGain.isEmpty())
        return ReplayGain::scale(analyzedGain, "track");
    return ReplayGain::scale(replayGainInfo, mode);
}

void PcmTrack::loadReplayGain(const QString &mode)
{
    if (mode != "track" && mode != "album") {
        m_replayGainReader.cancel();
        m_gainMode.clear();
        m_requestedFiles.clear();
        replayGainInfo.clear();
        return;
    }
    if (!url.isLocalFile()) return;
    QStringList files{url.toLocalFile()};
    if (mode == "album") {
        for (const auto &source : m_albumFiles) {
            const auto path = QUrl(source).toLocalFile();
            if (!path.isEmpty() && path != files.first()) files.append(path);
        }
    }
    if (mode == m_gainMode && files == m_requestedFiles) return;
    m_gainMode = mode;
    m_requestedFiles = files;
    replayGainInfo.clear();
    m_replayGainReader.cancel();
    m_replayGainReader.setFuture(QtConcurrent::run([files, mode](QPromise<QVariantMap> &promise) {
        for (const auto &file : files) {
            if (promise.isCanceled()) return;
            const auto tags = ReplayGain::read(file, mode);
            if (tags.contains(mode + "Gain")) { promise.addResult(tags); return; }
        }
        promise.addResult(QVariantMap{});
    }));
}

void PcmTrack::setWaveformEnabled(bool enabled)
{
    if (enabled == m_waveformEnabled) return;
    m_waveformEnabled = enabled;
    waveform.clear();
    if (!enabled || !streaming()) return;
    // Include already buffered audio, even when paused. Reading the ring directly
    // avoids asking the decoder to fill ahead or changing the playback position.
    for (qint64 frame = m_first; frame < m_frames;) {
        const auto offset = (frame - m_origin) % m_capacity;
        const auto count = qMin(m_frames - frame, m_capacity - offset);
        Waveform::measure(waveform, m_pcm.constData() + offset * format.bytesPerFrame(),
                          int(count), format.channelCount(), frame, durationFrames());
        frame += count;
    }
}

void PcmTrack::inspectSilence(const char *data, int frames)
{
    // Only inspect the two edges. Quiet passages between songs in a mix
    // always remain on the original timeline.
    const int stride = format.bytesPerFrame();
    auto audible = [&](int frame) {
        for (int c = 0; c < format.channelCount(); ++c) {
            float sample;
            std::memcpy(&sample, data + frame * stride + c * sizeof(float), sizeof(float));
            if (std::abs(sample) > 0.001f) return true;
        }
        return false;
    };
    if (m_introPending) {
        int i = 0;
        while (i < frames && !audible(i)) ++i;
        if (i < frames || m_frames + i >= qMin<qint64>(frameAt(12000), format.sampleRate() * 12LL)) {
            if (m_frames + i >= frameAt(150)) m_audioStart = qMax<qint64>(0, m_frames + i - frameAt(20));
            m_introPending = false;
        }
    }
    for (int i = frames - 1; i >= 0; --i) {
        if (audible(i)) { m_lastSound = m_frames + i + 1; break; }
    }
}

bool PcmTrack::append(const char *data, qint64 bytes)
{
    const int stride = format.bytesPerFrame();
    if (!error.isEmpty() || stride <= 0 || bytes < 0 || bytes % stride) return false;
    const qint64 count = bytes / stride;
    if (skipSilence && count) inspectSilence(data, int(count));
    if (!streaming()) {
        // Prebuilt PCM supplied directly to the mixer.
        m_pcm.append(data, bytes);
    } else {
        if (count > m_capacity) return false;
        if (m_waveformEnabled)
            Waveform::measure(waveform, data, int(count), format.channelCount(), m_frames, m_estimatedFrames);
        const auto offset = (m_frames - m_origin) % m_capacity * stride;
        const auto first = qMin(bytes, m_capacity * stride - offset);
        if (m_pcm.size() < offset + first) m_pcm.resize(offset + first);
        std::memcpy(m_pcm.data() + offset, data, first);
        if (first < bytes) std::memcpy(m_pcm.data(), data + first, bytes - first);
        m_first = qMax(m_first, m_frames + count - m_capacity);
    }
    m_frames += count;
    return true;
}

qint64 PcmTrack::durationFrames() const { return complete ? m_frames : qMax(m_frames, m_estimatedFrames); }

QByteArray PcmTrack::readFrames(qint64 position, int count)
{
    if (!contains(position) || count <= 0) return {};
    const auto length = qMin<qint64>(count, m_frames - position);
    const int stride = format.bytesPerFrame();
    if (!streaming()) return m_pcm.mid(position * stride, length * stride);
    const auto offset = (position - m_origin) % m_capacity;
    const auto first = qMin(length, m_capacity - offset);
    QByteArray result(m_pcm.constData() + offset * stride, first * stride);
    if (first < length) result.append(m_pcm.constData(), (length - first) * stride);
    requestThrough(position + length);
    return result;
}

void PcmTrack::requestThrough(qint64 position)
{
    if (complete || !streaming()) return;
    // Start with two seconds and refill in quarter-second steps as samples
    // are consumed. Leave three seconds behind the mixer for hardware rewind.
    const auto rate = format.sampleRate();
    const qint64 ahead = qMin<qint64>(17LL * rate, 2LL * rate + position - m_origin);
    const auto target = refillLimit > 0 ? qMin(refillLimit, position + ahead) : position + ahead;
    if (target < m_target + rate / 4) return;
    m_target = target;
    if (m_pipe) {
        QMutexLocker lock(&m_pipe->mutex);
        m_pipe->allowed = (m_target - m_origin) * format.bytesPerFrame();
        m_pipe->demand.wakeOne();
    } else if (m_decoder && m_decoder->bufferAvailable()) {
        readQtBuffer();
    }
}

void PcmTrack::decode(qint64 frame)
{
    cancelDecode();
    complete = false;
    error.clear();
    m_origin = m_frames = m_first = qMax<qint64>(0, frame);
    m_introPending = skipSilence && !m_origin && !resumeMs;
    m_audioStart = m_trimEnd = m_lastSound = 0;
    m_capacity = 20LL * format.sampleRate();
    m_target = m_origin + 2LL * format.sampleRate();
    m_discard = 0;
    m_pcm.clear();
    // Coalesce scrub gestures and rapid skips before launching a process.
    m_start.start(45);
}

void PcmTrack::seekTo(qint64 frame)
{
    if (!streaming()) return;
    // A pending refill may still overwrite the oldest samples after a
    // backward seek. Allow one second for decoder block rounding.
    const auto safeStart = m_target - m_capacity + format.sampleRate();
    if (contains(frame) && (complete || ((m_pipe || m_decoder) && frame >= safeStart))) return;
    if (frame == m_origin && m_frames == m_origin && !complete && (m_start.isActive() || m_pipe || m_decoder)) return;
    decode(frame);
}

void PcmTrack::receive(const QByteArray &data, bool finished, const QString &failure)
{
    if (!failure.isEmpty()) error = tr("Couldn't decode audio: %1").arg(failure);
    const bool first = m_frames == m_origin || m_introPending;
    if (error.isEmpty() && !data.isEmpty() && !append(data.constData(), data.size()))
        error = tr("Invalid decoded audio block.");
    if (finished && m_frames == m_origin && !m_origin && error.isEmpty())
        error = tr("No audio samples were decoded.");
    complete = finished && error.isEmpty();
    if (complete) {
        m_introPending = false;
        if (skipSilence && m_lastSound > 0 && m_frames - m_lastSound >= frameAt(150))
            m_trimEnd = qMin(m_frames - m_lastSound - frameAt(20), qMin<qint64>(frameAt(12000), 12LL * format.sampleRate()));
    } else if (m_introPending && error.isEmpty() && m_frames >= m_target - format.sampleRate() / 4) {
        // Advance demand only as far as the bounded intro search requires.
        m_target += format.sampleRate();
        if (m_pipe) {
            QMutexLocker lock(&m_pipe->mutex);
            m_pipe->allowed = m_target * format.bytesPerFrame();
            m_pipe->demand.wakeOne();
        }
    }
    if (!error.isEmpty() && m_pipe) cancelDecode();
    if (first || finished || !error.isEmpty()) emit ready();
}

void PcmTrack::startDecoder()
{
    const auto ffmpeg = QStandardPaths::findExecutable(QStringLiteral("ffmpeg"));
    if (!ffmpeg.isEmpty() && url.isLocalFile()) {
        QStringList args{"-nostdin", "-v", "error", "-threads", "1", "-filter_threads", "1"};
        if (m_origin)
            args << "-ss" << QString::number(double(m_origin) * speed / format.sampleRate(), 'f', 9);
        args << "-i" << url.toLocalFile() << "-vn";
        if (speed != 1) args << "-af" << ("atempo=" + QString::number(speed, 'f', 4));
        args << "-ac" << QString::number(format.channelCount())
             << "-ar" << QString::number(format.sampleRate()) << "-f"
             << (QSysInfo::ByteOrder == QSysInfo::LittleEndian ? "f32le" : "f32be") << "pipe:1";
        m_pipe = std::make_shared<Pipe>();
        m_pipe->receiver = this;
        m_pipe->allowed = (m_target - m_origin) * format.bytesPerFrame();
        // Don't tie up the pool used by scans, metadata and artwork.
        static QThreadPool decoders;
        decoders.setMaxThreadCount(4);
        const auto probePath = hasDuration() ? QString{} : url.toLocalFile();
        decoders.start([pipe = m_pipe, ffmpeg, args, stride = format.bytesPerFrame(), probePath] {
            pipe->run(ffmpeg, args, stride, probePath);
        });
        return;
    }

    // QAudioDecoder has pull-based backpressure but no seek API. Discard the
    // prefix on fallback backends without keeping it in the rolling window.
    m_discard = m_origin;
    m_decoder = std::make_unique<QAudioDecoder>();
    m_decoder->setAudioFormat(format);
    connect(m_decoder.get(), &QAudioDecoder::bufferReady, this, &PcmTrack::readQtBuffer);
    connect(m_decoder.get(), &QAudioDecoder::durationChanged, this, [this](qint64 duration) {
        if (duration > 0) { m_estimatedFrames = duration * format.sampleRate() / 1000; emit ready(); }
    });
    connect(m_decoder.get(), &QAudioDecoder::finished, this, [this] { receive({}, true, {}); });
    connect(m_decoder.get(), qOverload<QAudioDecoder::Error>(&QAudioDecoder::error), this, [this](QAudioDecoder::Error code) {
        if (code != QAudioDecoder::NoError) receive({}, true, m_decoder->errorString());
    });
    m_decoder->setSource(url);
    m_decoder->start();
}

void PcmTrack::readQtBuffer()
{
    if (!m_decoder || m_frames >= m_target || !m_decoder->bufferAvailable()) return;
    const auto buffer = m_decoder->read();
    if (!buffer.isValid()) return;
    if (buffer.format() != format) {
        m_decoder->stop();
        receive({}, true, tr("Unsupported audio format."));
        return;
    }
    const qint64 skip = qMin<qint64>(m_discard, buffer.frameCount());
    m_discard -= skip;
    if (skip < buffer.frameCount()) {
        const auto offset = skip * format.bytesPerFrame();
        receive(QByteArray::fromRawData(buffer.constData<char>() + offset, buffer.byteCount() - offset), false, {});
    }
}

AudioMixer::AudioMixer(int rate, int channels) : m_rate(rate), m_channels(channels), m_tokenPrefix(QUuid::createUuid().toString(QUuid::WithoutBraces)) {}

AudioMixer::Voice AudioMixer::newVoice(const std::shared_ptr<PcmTrack> &track, const QString &id, qint64 frame)
{
    return {track, id, m_tokenPrefix + QLatin1Char(':') + id + QLatin1Char(':') + QString::number(++m_serial), frame,
        track ? track->gainScale(replayGainMode) : 1};
}

void AudioMixer::clear() { m_current = {}; m_next = {}; m_outgoing = {}; m_startPending = false; m_ended = false; }
void AudioMixer::setCurrent(const std::shared_ptr<PcmTrack> &track, const QString &id, qint64 frame, const QString &token)
{
    if (track) track->seekTo(frame);
    m_current = track ? newVoice(track, id, frame) : Voice{};
    if (!token.isEmpty()) m_current.token = token;
    m_outgoing = {}; m_startPending = bool(track); m_ended = false;
}
void AudioMixer::setNext(const std::shared_ptr<PcmTrack> &track, const QString &id)
{
    if (m_next.track == track && m_next.entryId == id) return;
    m_next = track ? newVoice(track, id) : Voice{};
}
bool AudioMixer::crossfadeTo(const std::shared_ptr<PcmTrack> &track, const QString &id, double seconds)
{
    if (!m_current.track || !track || !std::isfinite(seconds) || seconds <= 0
        || !m_current.track->error.isEmpty() || !track->error.isEmpty()) return false;
    const qint64 requested = qRound64(qMin(seconds, 70.0) * m_rate);
    if (!m_current.track->contains(m_current.frame) || !track->contains(track->audioStart())) return false;
    // Both voices refill independently, even when the overlap exceeds a window.
    const qint64 length = qMin(requested, qMin(m_current.track->audioEnd() - m_current.frame, track->audioEnd() - track->audioStart() - 1));
    if (length <= 0) return false;
    m_outgoing = m_current; m_current = newVoice(track, id, track->audioStart()); m_next = {};
    m_fadeLength = length; m_fadeFrame = 0;
    m_startPending = true; m_ended = false;
    return true;
}
void AudioMixer::seek(qint64 frame)
{
    m_current.frame = qMax<qint64>(0, frame);
    if (m_current.track) m_current.track->refillLimit = loopEnd;
    if (m_current.track) m_current.track->seekTo(m_current.frame);
    m_outgoing = {};
    m_ended = false;
}

MixerEvent AudioMixer::event(MixerEvent::Kind kind, const Voice &voice, qint64 offset) const
{
    return {kind, offset, voice.entryId, voice.token, voice.track ? voice.track->url : QUrl(), voice.frame,
        voice.track ? voice.track->durationFrames() : 0, voice.track};
}

QPair<qint64, qint64> AudioMixer::transitionPlan(const PcmTrack &from, const PcmTrack &to, double seconds)
{
    const auto requested = qRound64(qBound(0.0, seconds, 70.0) * from.format.sampleRate());
    // Leave at least one frame in the incoming track after the overlap.
    const auto length = qMin(requested, qMin(from.audioEnd(), qMax<qint64>(0, to.audioEnd() - to.audioStart() - 1)));
    return {from.audioEnd() - length, to.audioStart()};
}

MixerBlock AudioMixer::render(int requested)
{
    MixerBlock block;
    if (!m_current.track || m_ended || requested <= 0) return block;
    block.pcm.resize(requested * m_channels * int(sizeof(float)));
    auto *output = reinterpret_cast<float *>(block.pcm.data());
    int rendered = 0;
    while (rendered < requested && m_current.track) {
        if (m_startPending) {
            if (m_current.track->audioStart() < 0) { block.waiting = true; break; }
            if (!m_current.frame && !loopEnd) m_current.frame = m_current.track->audioStart();
            block.events.append(event(MixerEvent::Started, m_current, rendered));
            m_startPending = false;
        }
        if (loopEnd && (m_current.frame >= loopEnd ||
            (m_current.track->complete && m_current.frame >= m_current.track->availableEnd()
             && loopStart < m_current.track->availableEnd()))) {
            seek(loopStart);
            block.events.append(event(MixerEvent::Progress, m_current, rendered));
        }
        const bool canFade = !loopEnd && !stopAfterCurrent && crossfadeSeconds > 0 && m_next.track
            && m_current.track->hasDuration() && m_next.track->hasDuration()
            && m_next.track->contains(m_next.track->audioStart()) && m_next.track->error.isEmpty();
        if (!m_outgoing.track && canFade) {
            const auto plan = transitionPlan(*m_current.track, *m_next.track, crossfadeSeconds);
            if (m_current.frame >= plan.first && m_current.frame < m_current.track->availableEnd()) {
                m_outgoing = m_current; m_current = m_next; m_next = {};
                m_current.frame = plan.second;
                m_fadeLength = m_outgoing.track->audioEnd() - m_outgoing.frame; m_fadeFrame = 0;
                block.events.append(event(MixerEvent::Started, m_current, rendered));
            }
        }
        if (m_current.frame >= m_current.track->availableEnd()) {
            if (!m_current.track->complete) { block.waiting = true; break; }
            // A stale duration estimate can put the incoming EOF inside a fade.
            if (m_outgoing.track) {
                block.events.append(event(MixerEvent::Finished, m_outgoing, rendered));
                m_outgoing = {};
            }
            if (!stopAfterCurrent && gapless && m_next.track && (!m_next.track->contains(m_next.track->audioStart()) && !m_next.track->complete) && m_next.track->error.isEmpty()) { block.waiting = true; break; }
            block.events.append(event(MixerEvent::Finished, m_current, rendered));
            if (!stopAfterCurrent && gapless && m_next.track && m_next.track->contains(m_next.track->audioStart()) && m_next.track->error.isEmpty()) {
                m_current = m_next; m_next = {}; m_outgoing = {};
                m_current.frame = m_current.track->audioStart();
                block.events.append(event(MixerEvent::Started, m_current, rendered));
                continue;
            }
            block.events.append(event(MixerEvent::QueueEnded, m_current, rendered)); m_ended = true; break;
        }
        if (m_outgoing.track && (m_outgoing.track->complete || !m_outgoing.track->error.isEmpty())
            && m_outgoing.frame >= m_outgoing.track->availableEnd()) {
            block.events.append(event(MixerEvent::Finished, m_outgoing, rendered));
            m_outgoing = {};
        }
        int count = int(qMin<qint64>(requested - rendered, m_current.track->availableEnd() - m_current.frame));
        if (loopEnd) count = int(qMin<qint64>(count, loopEnd - m_current.frame));
        if (m_outgoing.track) count = int(qMin<qint64>(count, qMin(m_outgoing.track->availableEnd() - m_outgoing.frame, m_fadeLength - m_fadeFrame)));
        else if (canFade) {
            const auto plan = transitionPlan(*m_current.track, *m_next.track, crossfadeSeconds);
            if (plan.first > m_current.frame) count = int(qMin<qint64>(count, plan.first - m_current.frame));
        }
        if (count <= 0) { block.waiting = true; break; }
        m_current.track->refillLimit = loopEnd;
        const auto current = m_current.track->readFrames(m_current.frame, count);
        if (current.size() != count * m_channels * int(sizeof(float))) { block.waiting = true; break; }
        const auto *a = reinterpret_cast<const float *>(current.constData());
        const double gainTarget = m_current.track->gainScale(replayGainMode);
        const double outTarget = m_outgoing.track ? m_outgoing.track->gainScale(replayGainMode) : 1;
        const double smoothing = 1 - std::exp(-1.0 / (m_rate * 0.02));
        const auto ramp = [smoothing](Voice &voice, double target) {
            voice.gain += (target - voice.gain) * smoothing;
            if (std::abs(voice.gain - target) < 1e-7) voice.gain = target;
            return float(voice.gain);
        };
        if (m_outgoing.track) {
            const auto outgoing = m_outgoing.track->readFrames(m_outgoing.frame, count);
            if (outgoing.size() != current.size()) { block.waiting = true; break; }
            const auto *b = reinterpret_cast<const float *>(outgoing.constData());
            for (int frame = 0; frame < count; ++frame) {
                const double phase = double(m_fadeFrame + frame) / qMax<qint64>(1, m_fadeLength) * 1.5707963267948966;
                const float in = float(std::sin(phase)), out = float(std::cos(phase));
                const auto inGain = ramp(m_current, gainTarget), outGain = ramp(m_outgoing, outTarget);
                for (int channel = 0; channel < m_channels; ++channel) {
                    const float value = a[frame * m_channels + channel] * in * inGain + b[frame * m_channels + channel] * out * outGain;
                    const float limited = std::abs(value) > 0.95f ? std::copysign(0.95f + 0.05f * std::tanh((std::abs(value) - 0.95f) / 0.05f), value) : value;
                    output[(rendered + frame) * m_channels + channel] = limited;
                }
            }
            m_outgoing.frame += count; m_fadeFrame += count;
            block.events.append(event(MixerEvent::Progress, m_outgoing, rendered + count));
            if (m_fadeFrame >= m_fadeLength || (m_outgoing.track->complete && m_outgoing.frame >= m_outgoing.track->availableEnd())) { block.events.append(event(MixerEvent::Finished, m_outgoing, rendered + count)); m_outgoing = {}; }
        } else if (gainTarget == 1 && m_current.gain == 1) std::memcpy(output + rendered * m_channels, a, size_t(current.size()));
        else for (int frame = 0; frame < count; ++frame) {
            const auto gain = ramp(m_current, gainTarget);
            for (int channel = 0; channel < m_channels; ++channel) {
                const auto value = a[frame * m_channels + channel] * gain;
                output[(rendered + frame) * m_channels + channel] = std::isfinite(value) ? qBound(-1.0f, value, 1.0f) : 0;
            }
        }
        rendered += count; m_current.frame += count;
        block.events.append(event(MixerEvent::Progress, m_current, rendered));
    }
    block.pcm.resize(rendered * m_channels * int(sizeof(float)));
    return block;
}
