#include "volumecontrol.h"
#include "volumecontrolcore.h"

VolumeControl::VolumeControl(QObject *parent) :
    QObject(parent),
    m_core(new VolumeControlCore(this))
{
    connect(m_core, &VolumeControlCore::volumeChanged, this, &VolumeControl::volumeChanged);
    connect(m_core, &VolumeControlCore::availableChanged, this, &VolumeControl::availableChanged);
}

int VolumeControl::volume() const
{
    return m_core->volume();
}

void VolumeControl::setVolume(int volume)
{
    m_core->setVolume(volume);
}

bool VolumeControl::available() const
{
    return m_core->available();
}

void VolumeControl::refresh()
{
    m_core->refresh();
}

void VolumeControl::requestAudio()
{
    m_core->requestAudio();
}

void VolumeControl::releaseAudio()
{
    m_core->releaseAudio();
}
