#pragma once
#include <QThreadPool>

namespace BackgroundWork {
QThreadPool *pool();
void prioritizeAudio();
bool yielding();
void checkpoint();
}
