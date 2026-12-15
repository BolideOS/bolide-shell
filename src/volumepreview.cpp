#include "volumepreview.h"

#include <QMediaPlayer>
#include <QUrl>

VolumePreview::VolumePreview(QObject *owner) : m_owner(owner)
{
}

void VolumePreview::play()
{
    // One reusable player: a new one per step leaked a media pipeline for
    // every slider change in the long-lived process.
    if (!m_player) {
        m_player = new QMediaPlayer(m_owner);
        m_player->setMedia(
            QUrl::fromLocalFile("/usr/share/sounds/notification.wav"));
    }
    m_player->stop();
    m_player->play();
}
