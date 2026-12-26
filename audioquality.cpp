#include "listeningtools.h"
#include "taglibpath.h"

#include <QFileInfo>
#include <QtConcurrentRun>
#include <aiffproperties.h>
#include <fileref.h>
#include <flacproperties.h>
#include <mp4properties.h>
#include <wavproperties.h>
#include <wavpackproperties.h>

QString ListeningTools::describeAudio(const QUrl &url)
{
    if (!url.isLocalFile()) return {};
    const QFileInfo file(url.toLocalFile());
    if (!file.isFile()) return {};
    const auto path = TagLibPath::encode(file.filePath());
    TagLib::FileRef ref(TagLibPath::data(path), true, TagLib::AudioProperties::Fast);
    const auto *audio = ref.audioProperties();
    if (!audio) return {};
    QString format = file.suffix().toUpper();
    int bits = 0;
    if (auto *flac = dynamic_cast<const TagLib::FLAC::Properties *>(audio)) bits = flac->bitsPerSample();
    else if (auto *wav = dynamic_cast<const TagLib::RIFF::WAV::Properties *>(audio)) bits = wav->bitsPerSample();
    else if (auto *aiff = dynamic_cast<const TagLib::RIFF::AIFF::Properties *>(audio)) bits = aiff->bitsPerSample();
    else if (auto *wv = dynamic_cast<const TagLib::WavPack::Properties *>(audio)) bits = wv->bitsPerSample();
    else if (auto *mp4 = dynamic_cast<const TagLib::MP4::Properties *>(audio)) {
        if (mp4->codec() == TagLib::MP4::Properties::ALAC) {
            format = "ALAC";
            bits = mp4->bitsPerSample();
        } else if (mp4->codec() == TagLib::MP4::Properties::AAC) format = "AAC";
    }
    QStringList parts;
    if (!format.isEmpty()) parts << format;
    if (bits > 0) parts << tr("%1-bit").arg(bits);
    if (audio->sampleRate() > 0) parts << tr("%1 kHz").arg(audio->sampleRate() / 1000.0);
    if (!bits && audio->bitrate() > 0) parts << tr("%1 kbps").arg(audio->bitrate());
    return parts.join("  ·  ");
}

void ListeningTools::requestQuality(const QUrl &url)
{
    auto *watcher = new QFutureWatcher<QString>(this);
    connect(watcher, &QFutureWatcher<QString>::finished, this, [this, watcher, url] {
        watcher->deleteLater();
        emit qualityReady(url, watcher->result());
    });
    watcher->setFuture(QtConcurrent::run(&ListeningTools::describeAudio, url));
}
