#include "volumecontrol.h"
#include "volumecontrolcore.h"

// The pull-down and the Sound page share one core. A level set on the page has
// to outlive it: PulseAudio needs a few seconds to start before it can take it.
static QSharedPointer<VolumeControlCore> sharedCore()
{
    static QWeakPointer<VolumeControlCore> shared;
    QSharedPointer<VolumeControlCore> core = shared.toStrongRef();
    if (!core) {
        core.reset(new VolumeControlCore);
        shared = core;
    }
    return core;
}

VolumeControl::VolumeControl(QObject *parent) :
    QObject(parent),
    m_core(sharedCore())
{
    connect(m_core.data(), &VolumeControlCore::volumeChanged, this, &VolumeControl::volumeChanged);
    connect(m_core.data(), &VolumeControlCore::availableChanged, this, &VolumeControl::availableChanged);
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
