#pragma once
#include <QVariantMap>
#include <functional>

namespace IntegratedDecoder {
enum class Task { Playback, Waveform, Gain, Fingerprint };
struct Request {
    QString path;
    int rate, channels;
    Task task = Task::Playback;
    qint64 startUs = 0;
    double speed = 1;
};
struct Result {
    QString error;
    double gain = 0, peak = 0;
    QByteArray fingerprint;
};
using Cancel = std::function<bool()>;
using Consume = std::function<bool(const char *data, int frames, qint64 durationMs)>;
Result run(const Request &request, const Cancel &cancel, const Consume &consume = {});
QVariantList chapters(const QString &path, const Cancel &cancel);
bool hasTempo();
bool hasGain();
bool hasFingerprint();
qint64 threadCpuNs();
qint64 totalCpuNs();
}
