#include "librarystudio.h"
#include <QBuffer>
#include <QCoreApplication>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QUrlQuery>
#include <QUuid>

void LibraryStudio::setArtworkStatus(const QString &status)
{
    m_artworkStatus = status;
    emit artworkChanged();
}

void LibraryStudio::cancelArtwork()
{
    if (m_reply) {
        auto *old = m_reply;
        m_reply = nullptr;
        old->abort();
    }
    m_releases.clear();
    setArtworkStatus({});
}

void LibraryStudio::searchArtwork(const QString &artist, const QString &album, const QString &groupId)
{
    if (searching()) return;
    const QUuid id(groupId);
    if (!id.isNull()) {
        m_releases.clear();
        requestImage(QUrl("https://coverartarchive.org/release-group/" + id.toString(QUuid::WithoutBraces) + "/front-500"), false);
        return;
    }
    if (album.trimmed().isEmpty() || artist.trimmed().isEmpty()) {
        setArtworkStatus(tr("Enter an artist and album to search."));
        return;
    }
    if (m_lastLookup.isValid() && m_lastLookup.elapsed() < 1100) {
        setArtworkStatus(tr("Wait a second before searching again."));
        return;
    }
    m_lastLookup.start();
    m_releases.clear();
    const auto quote = [](QString value) {
        return "\"" + value.simplified().left(200).replace("\\", "\\\\").replace("\"", "\\\"") + "\"";
    };
    QUrl endpoint("https://musicbrainz.org/ws/2/release-group/");
    QUrlQuery params;
    params.addQueryItem("query", "releasegroup:" + quote(album) + " AND artistname:" + quote(artist));
    params.addQueryItem("fmt", "json");
    params.addQueryItem("limit", "3");
    endpoint.setQuery(params);
    requestImage(endpoint, true);
}

void LibraryStudio::requestImage(const QUrl &url, bool metadata)
{
    if (!m_network) m_network = new QNetworkAccessManager(this);
    QNetworkRequest request(url);
    request.setRawHeader("User-Agent", "Musica/" + QCoreApplication::applicationVersion().toUtf8() + " (https://github.com/red-outrunner/Musiqa)");
    request.setTransferTimeout(15000);
    request.setMaximumRedirectsAllowed(5);
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::UserVerifiedRedirectPolicy);
    auto *reply = m_reply = m_network->get(request);
    setArtworkStatus(metadata ? tr("Searching MusicBrainz…") : tr("Fetching the cover preview…"));
    connect(reply, &QNetworkReply::redirected, this, [reply](const QUrl &location) {
        const auto host = location.host();
        if (location.scheme() == "https" && (host == "archive.org" || host.endsWith(".archive.org")
            || host == "coverartarchive.org" || host == "musicbrainz.org")) reply->redirectAllowed();
        else reply->abort();
    });
    connect(reply, &QIODevice::readyRead, this, [reply, metadata] {
        if (reply->bytesAvailable() > (metadata ? 512 * 1024 : 6 * 1024 * 1024)) reply->abort();
    });
    connect(reply, &QNetworkReply::finished, this, [this, reply, metadata] {
        reply->deleteLater();
        if (m_reply != reply) return;
        m_reply = nullptr;
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (reply->error() != QNetworkReply::NoError && status != 404) {
            setArtworkStatus(status == 503 || status == 429 ? tr("The artwork service is busy. Try again later or choose a local image.")
                : tr("Artwork lookup failed. %1").arg(reply->errorString()));
            return;
        }
        if (metadata) {
            const auto list = QJsonDocument::fromJson(reply->readAll()).object()["release-groups"].toArray();
            for (const auto &entry : list) {
                const QUuid id(entry.toObject()["id"].toString());
                if (!id.isNull() && m_releases.size() < 3) m_releases << id.toString(QUuid::WithoutBraces);
            }
        } else if (status == 200) {
            QBuffer buffer;
            buffer.setData(reply->readAll());
            buffer.open(QIODevice::ReadOnly);
            QImageReader reader(&buffer);
            const auto size = reader.size();
            if (size.isValid() && size.width() <= 2400 && size.height() <= 2400 &&
                (reader.format() == "jpeg" || reader.format() == "png")) {
                if (!m_images) m_images = std::make_unique<QTemporaryDir>();
                const auto path = m_images->filePath(QUuid::createUuid().toString(QUuid::WithoutBraces) + ".png");
                if (m_images->isValid() && reader.read().save(path)) {
                    setArtworkStatus(tr("Preview from Cover Art Archive. Save to embed this cover."));
                    emit artworkReady(QUrl::fromLocalFile(path));
                    return;
                }
            }
        }
        if (m_releases.isEmpty()) setArtworkStatus(tr("No matching cover found. Try another album name or a local file."));
        else requestImage(QUrl("https://coverartarchive.org/release-group/" + m_releases.takeFirst() + "/front-500"), false);
    });
}
