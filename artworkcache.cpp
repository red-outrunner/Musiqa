#include "artworkcache.h"
#include <QCryptographicHash>
#include <QDir>
#include <QFileInfo>
#include <QImageReader>
#include <QPainter>
#include <QPainterPath>
#include <QLinearGradient>
#include <QMutexLocker>
#include <QQmlEngine>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QDateTime>
#include <QCoreApplication>
#include <QtConcurrentRun>
#include <algorithm>

ArtworkProvider::ArtworkProvider(std::shared_ptr<ArtworkMemory> memory)
    : QQuickImageProvider(Image, ForceAsynchronousImageLoading), m_memory(std::move(memory)) {}
QString CacheManager::thumbnailDirectory()
{
    return QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + "/thumbnails";
}
namespace {
QImage albumPrint(const QString &title, int edge)
{
    // A stable palette and a different set of contours for each album.
    const auto seed = QCryptographicHash::hash(title.normalized(QString::NormalizationForm_C).toCaseFolded().toUtf8(), QCryptographicHash::Sha256);
    const auto byte = [&](int i) { return quint8(seed.at(i)); };
    const int hue = (byte(0) * 256 + byte(1)) % 360;
    QImage image(edge, edge, QImage::Format_RGB32);
    QPainter p(&image);
    p.setRenderHint(QPainter::Antialiasing);
    p.scale(edge / 512.0, edge / 512.0);
    QLinearGradient sky(0, 0, 512, 512);
    sky.setColorAt(0, QColor::fromHsv(hue, 130, 235));
    sky.setColorAt(1, QColor::fromHsv((hue + 45) % 360, 175, 125));
    p.fillRect(QRectF(0, 0, 512, 512), sky);
    p.setPen(Qt::NoPen);
    p.setBrush(QColor::fromHsv((hue + 160) % 360, 80, 255));
    const QPointF sun(100 + byte(2) * 1.2, 78 + byte(3) * 0.55);
    const int radius = 48 + byte(4) % 68;
    p.drawEllipse(sun, radius, radius);
    for (int n = 0; n < 4; ++n) {
        const int y = 180 + 66 * n;
        QPainterPath ridge;
        ridge.moveTo(0, y + byte(5 + n) / 3);
        ridge.cubicTo(150, y - byte(10 + n), 325, y + byte(14 + n), 512, y - byte(18 + n) / 3);
        ridge.lineTo(512, 512); ridge.lineTo(0, 512);
        p.fillPath(ridge, QColor::fromHsv((hue + 25 + n * 9) % 360, 160, 155 - n * 32));
    }
    const auto words = title.simplified().split(' ', Qt::SkipEmptyParts);
    if (!words.isEmpty()) {
        const auto initials = (words.first().left(1) + (words.size() > 1 ? words.last().left(1) : QString())).toUpper();
        QFont font; font.setBold(true); font.setPixelSize(edge < 100 ? 150 : 102);
        p.setFont(font); p.setPen(QColor(255, 255, 255, 225));
        p.drawText(QRectF(32, 280, 448, 210), Qt::AlignBottom | Qt::AlignLeft, initials);
    }
    return image;
}

// Three pairs of sliding box filters approximate a Gaussian in linear time.
// Run on the image provider thread at a fixed size, independent of the screen.
QImage blurCover(QImage image, int radius)
{
    if (!radius || image.isNull()) return image;
    // Each pass transposes a square thumbnail. Reject malformed cache entries.
    if (image.width() != image.height() || image.width() <= radius) return {};
    image = image.convertToFormat(QImage::Format_RGB32);
    const int edge = image.width(), span = 2 * radius + 1;
    QImage next(image.size(), image.format());
    if (next.isNull()) return {};
    for (int pass = 0; pass < 6; ++pass) {
        for (int y = 0; y < edge; ++y) {
            const auto *row = reinterpret_cast<const QRgb *>(image.constScanLine(y));
            int r = 0, g = 0, b = 0;
            for (int x = -radius; x <= radius; ++x) {
                const auto pixel = row[qMax(x, 0)];
                r += qRed(pixel); g += qGreen(pixel); b += qBlue(pixel);
            }
            for (int x = 0; x < edge; ++x) {
                reinterpret_cast<QRgb *>(next.scanLine(x))[y] = qRgb((r + radius) / span, (g + radius) / span, (b + radius) / span);
                const auto a = row[qMax(0, x - radius)], z = row[qMin(edge - 1, x + radius + 1)];
                r += qRed(z) - qRed(a); g += qGreen(z) - qGreen(a); b += qBlue(z) - qBlue(a);
            }
        }
        image.swap(next);
    }
    return image;
}
}

QImage ArtworkProvider::requestImage(const QString &id, QSize *size, const QSize &requested)
{
    const auto cached = [&](const QString &key, auto make) {
        {
            QMutexLocker lock(&m_memory->mutex);
            if (const auto *entry = m_memory->images.object(key)) return *entry;
        }
        auto image = make();
        QMutexLocker lock(&m_memory->mutex);
        if (!image.isNull() && m_memory->images.maxCost())
            m_memory->images.insert(key, new QImage(image), (image.sizeInBytes() + 1023) / 1024);
        return image;
    };
    if (id.startsWith("backdrop/")) {
        const int blur = qBound(0, id.section('/', 1, 1).toInt(), 100);
        const auto source = id.section('/', 2);
        if (source.startsWith("backdrop/")) return {};
        const int edge = blur ? 256 : 896;
        auto image = requestImage(source, nullptr, QSize(edge, edge));
        if (image.isNull()) return {};
        if (size) *size = image.size();
        if (!blur) return image;
        // Give subtle blur finer steps and let the upper range diffuse even
        // large shapes. The sliding window keeps the work bounded at full blur.
        const double strength = blur / 100.0;
        const int radius = qMax(1, qRound(edge * strength * (0.06 + 0.38 * strength)));
        const auto key = QStringLiteral("blur/%1/%2").arg(image.cacheKey()).arg(radius);
        return cached(key, [&] { return blurCover(image, radius); });
    }
    if (id.startsWith("print/")) {
        const auto name = QUrl::fromPercentEncoding(id.mid(6).toUtf8());
        const int edge = qBound(64, requested.width(), 1024);
        if (size) *size = QSize(edge, edge);
        return cached(id + "/" + QString::number(edge), [&] { return albumPrint(name, edge); });
    }
    const QUrl url(QUrl::fromPercentEncoding(id.section('?', 0, 0).toUtf8()));
    if (!url.isLocalFile() && url.scheme() != "qrc") return {};
    const QString path = url.isLocalFile() ? url.toLocalFile() : ":" + url.path();
    const QFileInfo info(path);
    const int pixels = qBound(64, ((qMax(requested.width(), requested.height()) + 31) / 32) * 32, 2048);
    const auto fingerprint = url.toString() + ':' + QString::number(info.size()) + ':'
        + QString::number(info.lastModified().toMSecsSinceEpoch()) + ':' + QString::number(pixels);
    const auto key = QString::fromLatin1(QCryptographicHash::hash(fingerprint.toUtf8(), QCryptographicHash::Sha256).toHex());
    {
        QMutexLocker lock(&m_memory->mutex);
        if (const auto *cached = m_memory->images.object(key)) { if (size) *size = cached->size(); return *cached; }
    }
    const auto cachedPath = CacheManager::thumbnailDirectory() + '/' + key + ".png";
    QImage image(cachedPath);
    if (image.isNull()) {
        QImageReader reader(path); reader.setAutoTransform(true);
        const auto original = reader.size();
        if (!original.isValid() || qint64(original.width()) * original.height() > 64000000) return {};
        reader.setScaledSize(original.scaled(pixels, pixels, Qt::KeepAspectRatio));
        image = reader.read();
        if (image.isNull()) return {};
        const int edge = qMin(image.width(), image.height());
        image = image.copy((image.width() - edge) / 2, (image.height() - edge) / 2, edge, edge).scaled(pixels, pixels, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
        if (QDir().mkpath(CacheManager::thumbnailDirectory())) {
            QSaveFile file(cachedPath);
            if (file.open(QIODevice::WriteOnly) && image.save(&file, "PNG")) file.commit();
        }
        qint64 budget = 0;
        {
            QMutexLocker lock(&m_memory->mutex);
            const auto now = QDateTime::currentMSecsSinceEpoch();
            if (now - m_memory->lastTrim >= 5000) { budget = qint64(m_memory->diskLimitMiB) * 1048576; m_memory->lastTrim = now; }
        }
        if (budget) {
            const auto files = QDir(CacheManager::thumbnailDirectory()).entryInfoList({"*.png"}, QDir::Files | QDir::NoSymLinks, QDir::Time | QDir::Reversed);
            qint64 bytes = 0; for (const auto &file : files) bytes += file.size();
            for (const auto &file : files) { if (bytes <= budget) break; if (QFile::remove(file.absoluteFilePath())) bytes -= file.size(); }
        }
    }
    if (size) *size = image.size();
    QMutexLocker lock(&m_memory->mutex);
    if (m_memory->images.maxCost()) m_memory->images.insert(key, new QImage(image), (image.sizeInBytes() + 1023) / 1024);
    return image;
}
CacheManager::CacheManager(QObject *parent)
    : QObject(parent), m_settings(QFileInfo(QSettings().fileName()).absoluteDir().filePath("cache.ini"), QSettings::IniFormat)
{
    m_memoryLimit = qBound(0, m_settings.value("memoryMiB", 32).toInt(), 256);
    m_diskLimit = qBound(32, m_settings.value("diskMiB", 128).toInt(), 2048);
    m_memory->images.setMaxCost(m_memoryLimit * 1024);
    m_memory->diskLimitMiB = m_diskLimit;
    connect(&m_worker, &QFutureWatcher<QVariantMap>::finished, this, [this] {
        const auto result = m_worker.result(); m_diskBytes = result.value("bytes").toLongLong();
        emit busyChanged(); emit statisticsChanged();
        if (result.value("clear").toBool()) { ++m_revision; emit revisionChanged(); }
        if (result.value("removed").toInt()) emit completed(tr("Removed %1 cached files.").arg(result.value("removed").toInt()));
    });
}
CacheManager::~CacheManager() { if (m_worker.isRunning()) m_worker.waitForFinished(); }
int CacheManager::memoryKiB() const { QMutexLocker lock(&m_memory->mutex); return m_memory->images.totalCost(); }
void CacheManager::setMemoryLimitMiB(int value)
{
    value = qBound(0, value, 256); if (value == m_memoryLimit) return;
    m_memoryLimit = value;
    { QMutexLocker lock(&m_memory->mutex); m_memory->images.setMaxCost(value * 1024); }
    m_settings.setValue("memoryMiB", value); emit limitsChanged(); emit statisticsChanged();
}
void CacheManager::setDiskLimitMiB(int value)
{
    value = qBound(32, value, 2048); if (value == m_diskLimit) return;
    m_diskLimit = value; { QMutexLocker lock(&m_memory->mutex); m_memory->diskLimitMiB = value; }
    m_settings.setValue("diskMiB", value); emit limitsChanged(); refresh();
}
QString CacheManager::thumbnail(const QString &url) const
{
    return url.isEmpty() ? QString() : "image://artwork/" + QString::fromLatin1(QUrl::toPercentEncoding(url)) + "?revision=" + QString::number(m_revision);
}
void CacheManager::refresh() { maintain(false, false); }
void CacheManager::clearThumbnails()
{
    if (busy()) return;
    { QMutexLocker lock(&m_memory->mutex); m_memory->images.clear(); }
    maintain(true, false);
}
void CacheManager::cleanAbandonedAudio() { maintain(false, true); }
void CacheManager::invalidate()
{
    { QMutexLocker lock(&m_memory->mutex); m_memory->images.clear(); }
    ++m_revision; emit revisionChanged();
}
void CacheManager::maintain(bool clear, bool audio)
{
    if (busy()) return;
    const auto directory = thumbnailDirectory(); const qint64 limit = qint64(m_diskLimit) * 1024 * 1024;
    m_worker.setFuture(QtConcurrent::run([directory, limit, clear, audio] {
        auto files = QDir(directory).entryInfoList({"*.png"}, QDir::Files | QDir::NoSymLinks, QDir::Time | QDir::Reversed);
        qint64 bytes = 0; int removed = 0;
        for (const auto &file : files) bytes += file.size();
        for (const auto &file : files) {
            if (!clear && bytes <= limit) break;
            if (QFile::remove(file.absoluteFilePath())) { bytes -= file.size(); ++removed; }
        }
        if (audio && QDir("/proc").exists()) {
            const QRegularExpression pattern("^musica-pcm-([0-9]+)-[A-Za-z0-9]+$");
            const auto cutoff = QDateTime::currentDateTimeUtc().addDays(-1);
            for (const auto &file : QDir(QDir::tempPath()).entryInfoList({"musica-pcm-*"}, QDir::Files | QDir::NoSymLinks)) {
                const auto match = pattern.match(file.fileName());
                if (match.hasMatch() && file.lastModified() < cutoff && !QFileInfo::exists("/proc/" + match.captured(1))
                    && QFile::remove(file.absoluteFilePath())) ++removed;
            }
        }
        return QVariantMap{{"bytes", bytes}, {"removed", removed}, {"clear", clear}};
    }));
    emit busyChanged();
}
void registerPerformanceTypes()
{
    qmlRegisterSingletonType<CacheManager>("MusicPlayer", 1, 0, "ArtworkCache", [](QQmlEngine *engine, QJSEngine *) -> QObject * {
        auto *manager = new CacheManager;
        engine->addImageProvider("artwork", new ArtworkProvider(manager->memory()));
        return manager;
    });
}
