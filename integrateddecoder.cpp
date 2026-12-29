#include "integrateddecoder.h"
#include "backgroundwork.h"
#include <QCoreApplication>
#include <QFileInfo>
#include <atomic>
#ifdef Q_OS_WIN
#include <qt_windows.h>
#else
#include <time.h>
#endif

extern "C" {
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavfilter/avfilter.h>
#include <libavfilter/buffersink.h>
#include <libavfilter/buffersrc.h>
#include <libavutil/opt.h>
}

namespace IntegratedDecoder {
namespace {
std::atomic<qint64> decoderTime{0};

struct Input {
    AVFormatContext *file = nullptr;
    ~Input() { avformat_close_input(&file); }

    int open(const QString &path, const Cancel &cancel)
    {
        if (!QFileInfo(path).isFile()) return AVERROR(ENOENT);
        file = avformat_alloc_context();
        if (!file) return AVERROR(ENOMEM);
        file->interrupt_callback = {[](void *data) {
            return int((*static_cast<const Cancel *>(data))());
        }, const_cast<Cancel *>(&cancel)};
        AVDictionary *options = nullptr;
        av_dict_set(&options, "protocol_whitelist", "file", 0);
        const auto rc = avformat_open_input(&file, path.toUtf8().constData(), nullptr, &options);
        av_dict_free(&options);
        if (rc < 0) return rc;
        return avformat_find_stream_info(file, nullptr);
    }
};

struct Session {
    const Request &request;
    const Cancel &cancel;
    const Consume &consume;
    Result &result;
    Input input{};
    AVCodecContext *codec = nullptr;
    AVFilterGraph *graph = nullptr;
    AVFilterContext *source = nullptr, *sink = nullptr, *gain = nullptr;
    AVFormatContext *mux = nullptr;
    AVPacket *packet = av_packet_alloc();
    AVFrame *frame = av_frame_alloc(), *output = av_frame_alloc();
    AVStream *stream = nullptr;
    qint64 duration = 0, nextSample = 0, written = 0, cpu = threadCpuNs();
    bool playback() const { return request.task == Task::Playback; }

    void sampleCpu()
    {
        if (!playback()) return;
        const auto now = threadCpuNs();
        if (now > cpu) decoderTime.fetch_add(now - cpu, std::memory_order_relaxed);
        cpu = now;
    }

    ~Session()
    {
        av_frame_free(&frame);
        av_frame_free(&output);
        av_packet_free(&packet);
        avfilter_graph_free(&graph);
        avcodec_free_context(&codec);
        if (mux) {
            if (mux->pb) {
                uint8_t *data = nullptr;
                avio_close_dyn_buf(mux->pb, &data);
                av_free(data);
            }
            avformat_free_context(mux);
        }
        sampleCpu();
    }

    int startFingerprint()
    {
        int rc = avformat_alloc_output_context2(&mux, nullptr, "chromaprint", nullptr);
        if (rc < 0) return rc;
        auto *audio = avformat_new_stream(mux, nullptr);
        if (!audio) return AVERROR(ENOMEM);
        audio->time_base = {1, request.rate};
        auto *params = audio->codecpar;
        params->codec_type = AVMEDIA_TYPE_AUDIO;
        params->codec_id = AV_CODEC_ID_PCM_S16LE;
        params->sample_rate = request.rate;
#if LIBAVUTIL_VERSION_MAJOR >= 57
        av_channel_layout_default(&params->ch_layout, 1);
#else
        params->channels = 1;
        params->channel_layout = AV_CH_LAYOUT_MONO;
#endif
        if ((rc = avio_open_dyn_buf(&mux->pb)) < 0) return rc;
        if ((rc = av_opt_set(mux->priv_data, "fp_format", "raw", 0)) < 0) return rc;
        return avformat_write_header(mux, nullptr);
    }

    int setup()
    {
        graph = avfilter_graph_alloc();
        if (!graph) return AVERROR(ENOMEM);
        graph->nb_threads = 1;
        const auto fmt = av_get_sample_fmt_name(AVSampleFormat(frame->format));
        if (!fmt || frame->sample_rate <= 0) return AVERROR_INVALIDDATA;
        char layout[256] = {};
#if LIBAVUTIL_VERSION_MAJOR >= 57
        if (frame->ch_layout.order == AV_CHANNEL_ORDER_UNSPEC)
            av_channel_layout_default(&frame->ch_layout, frame->ch_layout.nb_channels);
        if (av_channel_layout_describe(&frame->ch_layout, layout, sizeof(layout)) < 0) return AVERROR_INVALIDDATA;
#else
        if (!frame->channel_layout) frame->channel_layout = av_get_default_channel_layout(frame->channels);
        av_get_channel_layout_string(layout, sizeof(layout), frame->channels, frame->channel_layout);
#endif
        const auto rate = QByteArray::number(frame->sample_rate);
        const auto args = "time_base=1/" + rate + ":sample_rate=" + rate + ":sample_fmt=" + fmt + ":channel_layout=" + layout;
        AVFilterContext *last = nullptr;
        auto add = [&](const char *name, const QByteArray &options = {}) {
            const auto *filter = avfilter_get_by_name(name);
            if (!filter) return AVERROR_FILTER_NOT_FOUND;
            AVFilterContext *node = nullptr;
            int rc = avfilter_graph_create_filter(&node, filter, name, options.isEmpty() ? nullptr : options.constData(), nullptr, graph);
            if (rc >= 0 && last) rc = avfilter_link(last, 0, node, 0);
            last = node;
            return rc;
        };
        int rc = add("abuffer", args);
        if (rc < 0) return rc;
        source = last;
        if (request.startUs) {
            const auto start = av_rescale(request.startUs, frame->sample_rate, AV_TIME_BASE);
            if ((rc = add("atrim", "start_pts=" + QByteArray::number(qlonglong(start)))) < 0) return rc;
        }
        if (request.speed != 1 && (rc = add("atempo", "tempo=" + QByteArray::number(request.speed))) < 0) return rc;
        if (request.task == Task::Gain) {
            if ((rc = add("replaygain")) < 0) return rc;
            gain = last;
        } else {
            const auto format = QByteArray("sample_fmts=") + (mux ? "s16" : "flt")
                + ":sample_rates=" + QByteArray::number(request.rate)
                + ":channel_layouts=" + QByteArray::number(request.channels) + "c";
            if ((rc = add("aformat", format)) < 0) return rc;
        }
        if ((rc = add("abuffersink")) < 0) return rc;
        sink = last;
        return avfilter_graph_config(graph, nullptr);
    }

    int drain()
    {
        while (!cancel()) {
            av_frame_unref(output);
            int rc = av_buffersink_get_frame(sink, output);
            if (rc == AVERROR(EAGAIN) || rc == AVERROR_EOF) return 0;
            if (rc < 0) return rc;
            if (!playback() && BackgroundWork::yielding()) BackgroundWork::checkpoint();
            if (mux) {
                AVPacket pcm{};
                pcm.data = output->data[0];
                pcm.size = 2 * qMin<qint64>(output->nb_samples, 120LL * request.rate - written);
                pcm.pts = pcm.dts = written;
                pcm.duration = pcm.size / 2;
                if ((rc = av_write_frame(mux, &pcm)) < 0) return rc;
                written += pcm.duration;
                if (written >= 120LL * request.rate) return 1;
            } else if (consume) {
                sampleCpu();
                if (!consume(reinterpret_cast<const char *>(output->data[0]), output->nb_samples, duration))
                    return AVERROR_EXIT;
            }
        }
        return AVERROR_EXIT;
    }

    int decode(AVPacket *data)
    {
        int rc = avcodec_send_packet(codec, data);
        if (rc < 0) return rc;
        while (!cancel()) {
            rc = avcodec_receive_frame(codec, frame);
            if (rc == AVERROR(EAGAIN) || rc == AVERROR_EOF) return 0;
            if (rc < 0) return rc;
            if (!graph && (rc = setup()) < 0) return rc;
            if (frame->best_effort_timestamp != AV_NOPTS_VALUE) {
                const auto origin = stream->start_time == AV_NOPTS_VALUE ? 0 : stream->start_time;
                nextSample = av_rescale_q(frame->best_effort_timestamp - origin, stream->time_base, {1, frame->sample_rate});
            }
            frame->pts = nextSample;
            nextSample += frame->nb_samples;
            if ((rc = av_buffersrc_add_frame(source, frame)) < 0) return rc;
            if ((rc = drain()) != 0) return rc;
        }
        return AVERROR_EXIT;
    }

    int run()
    {
        if (!packet || !frame || !output) return AVERROR(ENOMEM);
        if (cancel()) return AVERROR_EXIT;
        int rc = input.open(request.path, cancel);
        if (rc < 0) return rc;
        auto *file = input.file;
        const int index = av_find_best_stream(file, AVMEDIA_TYPE_AUDIO, -1, -1, nullptr, 0);
        if (index < 0) return index;
        stream = file->streams[index];
        const auto *decoder = avcodec_find_decoder(stream->codecpar->codec_id);
        if (!decoder) return AVERROR_DECODER_NOT_FOUND;
        codec = avcodec_alloc_context3(decoder);
        if (!codec) return AVERROR(ENOMEM);
        if ((rc = avcodec_parameters_to_context(codec, stream->codecpar)) < 0) return rc;
        codec->pkt_timebase = stream->time_base;
        codec->thread_count = 1;
        if ((rc = avcodec_open2(codec, decoder, nullptr)) < 0) return rc;
        if (stream->duration > 0) duration = av_rescale_q(stream->duration, stream->time_base, {1, 1000});
        else if (file->duration > 0) duration = file->duration / 1000;
        if (request.startUs > 0) {
            // Give codecs a short preroll, then trim by decoded sample timestamps.
            const auto before = qMax<qint64>(0, request.startUs - 250000);
            const auto origin = stream->start_time == AV_NOPTS_VALUE ? 0 : stream->start_time;
            const auto target = origin + av_rescale_q(before, {1, AV_TIME_BASE}, stream->time_base);
            if (before && (rc = av_seek_frame(file, index, target, AVSEEK_FLAG_BACKWARD)) < 0) return rc;
            nextSample = av_rescale(before, codec->sample_rate, AV_TIME_BASE);
        }
        if (request.task == Task::Fingerprint && (rc = startFingerprint()) < 0) return rc;
        while (!cancel() && (rc = av_read_frame(file, packet)) >= 0) {
            if (packet->stream_index == index) rc = decode(packet);
            av_packet_unref(packet);
            if (rc != 0) break;
        }
        if (cancel()) return AVERROR_EXIT;
        if (rc == AVERROR_EOF) {
            rc = decode(nullptr);
            if (!rc && source) {
                if ((rc = av_buffersrc_add_frame(source, nullptr)) < 0) return rc;
                rc = drain();
            }
        }
        if (rc < 0 || !graph) return rc < 0 ? rc : AVERROR_INVALIDDATA;
        if (gain) {
            if ((rc = av_opt_get_double(gain->priv, "track_gain", 0, &result.gain)) < 0) return rc;
            return av_opt_get_double(gain->priv, "track_peak", 0, &result.peak);
        }
        if (mux) {
            if ((rc = av_write_trailer(mux)) < 0) return rc;
            uint8_t *bytes = nullptr;
            const auto size = avio_get_dyn_buf(mux->pb, &bytes);
            if (size > 0) result.fingerprint = QByteArray(reinterpret_cast<char *>(bytes), size);
        }
        return 0;
    }
};
}

Result run(const Request &request, const Cancel &cancel, const Consume &consume)
{
    Result result;
    Session session{request, cancel, consume, result};
    const int rc = session.run();
    if (rc < 0) {
        char message[AV_ERROR_MAX_STRING_SIZE] = {};
        av_strerror(rc, message, sizeof(message));
        result.error = QString::fromUtf8(message);
    }
    return result;
}

QVariantList chapters(const QString &path, const Cancel &cancel)
{
    Input input;
    QVariantList rows;
    if (input.open(path, cancel) < 0) return rows;
    for (unsigned i = 0; i < input.file->nb_chapters && !cancel(); ++i) {
        const auto *chapter = input.file->chapters[i];
        if (chapter->start < 0) continue;
        const auto *title = av_dict_get(chapter->metadata, "title", nullptr, 0);
        const auto name = title ? QString::fromUtf8(title->value) : QString();
        rows.append(QVariantMap{{"position", qint64(av_rescale_q(chapter->start, chapter->time_base, {1, 1000}))},
            {"name", name.isEmpty() ? QCoreApplication::translate("ListeningTools", "Chapter %1").arg(rows.size() + 1) : name}});
    }
    return rows;
}

bool hasTempo() { return avfilter_get_by_name("atempo"); }
bool hasGain() { return avfilter_get_by_name("replaygain"); }
bool hasFingerprint() { return av_guess_format("chromaprint", nullptr, nullptr); }
qint64 totalCpuNs() { return decoderTime.load(std::memory_order_relaxed); }
qint64 threadCpuNs()
{
#ifdef Q_OS_WIN
    FILETIME created, exited, kernel, user;
    if (!GetThreadTimes(GetCurrentThread(), &created, &exited, &kernel, &user)) return 0;
    const auto ticks = [](FILETIME t) { return (quint64(t.dwHighDateTime) << 32) + t.dwLowDateTime; };
    return (ticks(kernel) + ticks(user)) * 100;
#elif defined(CLOCK_THREAD_CPUTIME_ID)
    timespec ts{};
    if (!clock_gettime(CLOCK_THREAD_CPUTIME_ID, &ts)) return ts.tv_sec * 1000000000LL + ts.tv_nsec;
#endif
    return 0;
}
}
