#pragma once
#include <QVariantMap>
namespace ReplayGain {
QVariantMap read(const QString &file, const QString &mode = {});
double scale(const QVariantMap &tags, const QString &mode);
}
