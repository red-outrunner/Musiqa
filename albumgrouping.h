#pragma once

#include <QHash>
#include <QStringView>
#include <QVariantList>

namespace AlbumGrouping {
inline constexpr QStringView supportedArtistSeparators = u",;|&";
void updateIdentity(QVariantMap &track);
QVariantList artistCredits(const QString &artist, bool split, const QString &separators);
void updateTrackOrder(QVariantMap &track, const QString &filePath);
QHash<QString, QString> reconcile(QVariantList &tracks);
bool trackLessThan(const QVariant &left, const QVariant &right);
}
