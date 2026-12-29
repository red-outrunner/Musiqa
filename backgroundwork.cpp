#include "backgroundwork.h"
#include <QThread>
#include <atomic>
#include <chrono>

namespace {
std::atomic<qint64> deadline{0};
qint64 nowMs()
{
    using namespace std::chrono;
    return duration_cast<milliseconds>(steady_clock::now().time_since_epoch()).count();
}
}

QThreadPool *BackgroundWork::pool()
{
    static QThreadPool workers;
    static const bool configured = [] {
        workers.setMaxThreadCount(2);
        workers.setThreadPriority(QThread::LowPriority);
        return true;
    }();
    Q_UNUSED(configured)
    return &workers;
}

// A short grace period for startup, seeks and recovery, without blocking on
// the audio thread or starving library jobs for the duration of a long mix.
void BackgroundWork::prioritizeAudio() { deadline.store(nowMs() + 350); }
bool BackgroundWork::yielding() { return nowMs() < deadline.load(); }
void BackgroundWork::checkpoint()
{
    for (int i = 0; i < 20 && yielding(); ++i) QThread::msleep(20);
}
