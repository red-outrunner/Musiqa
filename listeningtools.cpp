#include "storagepaths.h"
#include "listeningtools.h"
#include "playbackengine.h"
#include "playbackworker.h"
#include <QScopedValueRollback>
#include "integrateddecoder.h"
#include <cmath>

ListeningTools::ListeningTools(PlaybackEngine *player)
    : QObject(player), m_player(player), m_settings(StoragePaths::preferences()), m_tempoAvailable(IntegratedDecoder::hasTempo())
{
    m_skip = m_settings.value("playback/skipSilence", false).toBool();
    m_resume = m_settings.value("playback/resumeLongTracks", true).toBool();
    m_profiles = m_settings.value("playback/deviceProfiles", false).toBool();
    m_positions = m_settings.value("playback/longPositions").toMap();
    m_checkpoint.setInterval(30000);
    m_checkpoint.setSingleShot(true);
    connect(&m_checkpoint, &QTimer::timeout, this, &ListeningTools::flush);
    connect(player, &PlaybackEngine::listeningProgress, this,
        [this](const QString &, const QUrl &url, qint64 pos, qint64 duration, bool playing, bool finished) {
            remember(url, pos, duration, !playing || finished);
        });
    connect(player, &PlaybackEngine::playbackStateChanged, this, [this] {
        if (m_player->playbackState() == QMediaPlayer::PausedState)
            remember(m_player->source(), m_player->position(), m_player->duration(), true);
    });
    connect(player, &PlaybackEngine::mediaStatusChanged, this, [this] {
        if (m_player->mediaStatus() == QMediaPlayer::EndOfMedia)
            remember(m_player->source(), 0, m_player->duration(), true);
    });
    connect(player, &PlaybackEngine::equalizerChanged, this, [this] { saveProfile(m_player->m_activeOutputKey); });
    connect(player->audioOutput(), &QAudioOutput::volumeChanged, this, [this] { saveProfile(m_player->m_activeOutputKey); });
}

ListeningTools::~ListeningTools()
{
    if (m_chapterReader) m_chapterReader->cancel();
    m_analysis.cancel();
    flush();
}

void ListeningTools::updateProcessing()
{
    m_player->dispatch([this] { m_player->m_worker->setProcessing(m_speed, m_skip); });
    emit processingChanged();
}

void ListeningTools::setSpeed(double value)
{
    if (!std::isfinite(value) || value < 0.5 || value > 2 || (!hasFfmpeg() && value != 1)) return;
    value = std::round(value * 100) / 100;
    if (m_speed == value) return;
    m_speed = value;
    updateProcessing();
}

void ListeningTools::setSkipSilence(bool enabled)
{
    if (m_skip == enabled) return;
    m_skip = enabled;
    m_settings.setValue("playback/skipSilence", enabled);
    updateProcessing();
}

void ListeningTools::setResumeLongTracks(bool enabled)
{
    if (m_resume == enabled) return;
    m_resume = enabled;
    m_settings.setValue("playback/resumeLongTracks", enabled);
    emit preferencesChanged();
}

void ListeningTools::remember(const QUrl &url, qint64 position, qint64 duration, bool force)
{
    if (!m_resume || url.isEmpty() || duration < 600000) return;
    const QString key = url.toString();
    if (position < 5000 || position >= duration - 10000) {
        if (m_positions.remove(key)) m_dirty = true;
    } else {
        m_positions.insert(key, position);
        m_dirty = true;
    }
    if (force) flush();
    else if (m_dirty && !m_checkpoint.isActive()) m_checkpoint.start();
}

void ListeningTools::flush()
{
    if (!m_dirty) return;
    m_settings.setValue("playback/longPositions", m_positions);
    m_dirty = false;
    m_checkpoint.stop();
}

qint64 ListeningTools::resumePosition(const QUrl &url, qint64 duration) const
{
    if (!m_resume || duration < 600000) return 0;
    const qint64 stored = m_positions.value(url.toString()).toLongLong();
    return stored >= 5000 && stored < duration - 10000 ? stored : 0;
}

bool ListeningTools::markA(qint64 position)
{
    if (position < 0 || position > m_player->duration() - 250) return false;
    if (m_b >= 0) clearLoop();
    m_a = position;
    emit loopChanged();
    return true;
}

bool ListeningTools::markB(qint64 position)
{
    if (m_a < 0 || position < m_a + 250 || position > m_player->duration()) return false;
    m_b = position;
    m_player->dispatch([this] { m_player->m_worker->setLoop(m_a, m_b); });
    emit loopChanged();
    return true;
}

void ListeningTools::clearLoop()
{
    const bool active = m_b >= 0;
    resetLoop();
    if (active) m_player->dispatch([this] { m_player->m_worker->setLoop(0, 0); });
}

void ListeningTools::resetLoop()
{
    if (m_a < 0) return;
    m_a = m_b = -1;
    emit loopChanged();
}

void ListeningTools::setDeviceProfiles(bool enabled)
{
    if (enabled == m_profiles) return;
    if (!enabled) saveProfile(m_player->m_activeOutputKey);
    m_settings.setValue("playback/deviceProfiles", m_profiles = enabled);
    if (enabled) activateProfile();
    emit preferencesChanged();
}

void ListeningTools::activateProfile()
{
    m_ready = true;
    restoreProfile(m_player->m_activeOutputKey);
}

void ListeningTools::saveProfile(const QString &key)
{
    if (!m_ready || !m_profiles || m_restoring || key.isEmpty()) return;
    const auto options = m_player->exportOptions();
    QVariantMap profile{{"volume", double(m_player->audioOutput()->volume())}};
    for (auto i = options.cbegin(); i != options.cend(); ++i)
        if (i.key().startsWith("equalizer")) profile.insert(i.key(), i.value());
    m_settings.setValue("audioProfiles/" + key, profile);
}

void ListeningTools::restoreProfile(const QString &key)
{
    if (!m_ready || !m_profiles || m_restoring || key.isEmpty()) return;
    const auto profile = m_settings.value("audioProfiles/" + key).toMap();
    if (profile.isEmpty()) { saveProfile(key); return; }
    QScopedValueRollback<bool> guard(m_restoring, true);
    auto options = m_player->exportOptions();
    for (auto it = profile.cbegin(); it != profile.cend(); ++it)
        if (it.key().startsWith("equalizer")) options.insert(it.key(), it.value());
    if (!m_player->importOptions(options)) return;
    const auto volume = profile.value("volume", -1).toDouble();
    if (volume >= 0 && volume <= 1) {
        emit volumeRequested(volume);
        m_player->audioOutput()->setVolume(float(volume));
    }
}
