#ifndef VOLUMEPREVIEW_H
#define VOLUMEPREVIEW_H

class QMediaPlayer;
class QObject;

// Plays the short notification sound that confirms a volume change. Split
// out of VolumeControl so the control logic builds without QtMultimedia.
class VolumePreview
{
public:
    explicit VolumePreview(QObject *owner);

    void play();

private:
    QObject *m_owner;
    QMediaPlayer *m_player = nullptr;
};

#endif
