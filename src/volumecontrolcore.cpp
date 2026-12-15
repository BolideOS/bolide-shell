/*
 * Copyright (C) 2022 - Ed Beroset <beroset@ieee.org>
 * Copyright (C) 2017 - Florent Revest <revestflo@gmail.com>
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program. If not, see <http://www.gnu.org/licenses/>.
 *
 * Based on a code from lipstick under the following license.
 *
 * Copyright (C) 2012 Jolla Ltd.
 * Contact: Robin Burchell <robin.burchell@jollamobile.com>
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License version 2.1 as published by the Free Software Foundation
 * and appearing in the file LICENSE.LGPL included in the packaging
 * of this file.
 */

#include "volumecontrolcore.h"
#include "VolumeControl2.h"
#include "powerdaudiolease.h"
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusServiceWatcher>
#include <QDBusVariant>

/* 
 * This manipulates the master volume via the interface described here:
 * https://wiki.merproject.org/wiki/Nemo/Audio/MainVolume
 */

// PulseAudio's D-Bus peer has no bus daemon, so there is no service name: a
// named interface would drop the StepsUpdated signals, which carry no sender.
static const char *VOLUME_SERVICE = "";
static const char *VOLUME_PATH = "/com/meego/mainvolume2";
static const char *PULSE_SERVICE = "org.pulseaudio.Server";
static const char *PULSE_LOOKUP_PATH = "/org/pulseaudio/server_lookup1";
static const char *AUDIO_LEASE_PURPOSE = "settings-sound";
static const int PULSE_CALL_TIMEOUT_MS = 2000;

// PulseAudio announces itself on the session bus slightly before
// module-meego-mainvolume exports its object, so a fresh appearance gets a
// short, bounded ladder of retries. It only runs while PulseAudio is present
// or audio was explicitly requested, never while idle.
static const int RETRY_DELAYS_MS[] = {250, 500, 1000, 2000, 3000, 4000};
static const int RETRY_STEPS = int(sizeof(RETRY_DELAYS_MS) / sizeof(RETRY_DELAYS_MS[0]));

VolumeControlCore::VolumeControlCore(QObject *parent) :
    VolumeControlCore(Config(), parent)
{
}

VolumeControlCore::VolumeControlCore(const Config &config, QObject *parent) :
    QObject(parent),
    m_config(config),
    m_preview(this)
{
    if (m_config.leaseTransport)
        m_config.leaseTransport->setParent(this);

    m_retryTimer.setSingleShot(true);
    connect(&m_retryTimer, &QTimer::timeout, this, &VolumeControlCore::connectNow);
    m_idleTimer.setSingleShot(true);
    connect(&m_idleTimer, &QTimer::timeout, this, &VolumeControlCore::releaseAudio);

    QDBusConnection bus = QDBusConnection::sessionBus();
    if (bus.isConnected()) {
        m_watcher = new QDBusServiceWatcher(
            QString::fromLatin1(PULSE_SERVICE), bus,
            QDBusServiceWatcher::WatchForOwnerChange, this);
        connect(m_watcher, &QDBusServiceWatcher::serviceOwnerChanged,
                this, &VolumeControlCore::onPulseOwnerChanged);
    }

    connectNow();
}

VolumeControlCore::~VolumeControlCore()
{
    releaseAudio();
    dropConnection(false);
}

QString VolumeControlCore::pulseBusAddress() const
{
    const QByteArray fromEnv = qgetenv("PULSE_DBUS_SERVER");
    if (!fromEnv.isEmpty())
        return QString::fromLocal8Bit(fromEnv);

    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected() || !bus.interface())
        return QString();
    // Asking a service that is not there only produces errors.
    if (!bus.interface()->isServiceRegistered(QString::fromLatin1(PULSE_SERVICE)).value())
        return QString();

    QDBusMessage message = QDBusMessage::createMethodCall(
        QString::fromLatin1(PULSE_SERVICE), QString::fromLatin1(PULSE_LOOKUP_PATH),
        QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get"));
    message.setArguments({QStringLiteral("org.PulseAudio.ServerLookup1"),
                          QStringLiteral("Address")});
    message.setAutoStartService(false);
    const QDBusMessage reply = bus.call(message, QDBus::Block, PULSE_CALL_TIMEOUT_MS);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty())
        return QString();
    return reply.arguments().first().value<QDBusVariant>().variant().toString();
}

VolumeControlCore::ConnectResult VolumeControlCore::connectToPulse()
{
    if (m_iface)
        return ConnectResult::Connected;

    const QString address = pulseBusAddress();
    if (address.isEmpty())
        return ConnectResult::NotPresent;

    // A fresh connection name per attempt: reusing one hands back the stale
    // connection of a PulseAudio that has since gone away.
    const QString peerName = QStringLiteral("bolide-mainvolume-%1-%2")
        .arg(reinterpret_cast<quintptr>(this), 0, 16).arg(++m_connectionSerial);
    QDBusConnection con = QDBusConnection::connectToPeer(address, peerName);
    if (!con.isConnected()) {
        QDBusConnection::disconnectFromPeer(peerName);
        return ConnectResult::NotPresent;
    }

    auto *iface = new ComMeegoMainVolume2Interface(VOLUME_SERVICE, VOLUME_PATH, con, this);
    iface->setTimeout(PULSE_CALL_TIMEOUT_MS);
    const uint stepCount = iface->stepCount();
    const uint currentStep = iface->currentStep();
    if (iface->lastError().isValid() || stepCount < 2) {
        delete iface;
        QDBusConnection::disconnectFromPeer(peerName);
        return ConnectResult::NotReady;
    }

    m_iface = iface;
    m_peerName = peerName;
    connect(m_iface, &ComMeegoMainVolume2Interface::StepsUpdated, this, &VolumeControlCore::setSteps);
    con.connect(QString(), QStringLiteral("/org/freedesktop/DBus/Local"),
                QStringLiteral("org.freedesktop.DBus.Local"), QStringLiteral("Disconnected"),
                this, SLOT(onPeerDisconnected()));

    // The step count (starting from 0) defines the scale for any pending
    // volume; otherwise adopt what PulseAudio reports.
    if (m_pendingVolume >= 0) {
        maximumVolume = stepCount - 1;
        const int pending = m_pendingVolume;
        m_pendingVolume = -1;
        // The volume already is the pending one, so announce first; a failed
        // apply then reports the drop through dropConnection().
        emit availableChanged();
        // Only confirm audibly while the user is still waiting for it.
        if (!applyToPulse(pending, m_audioWanted))
            return ConnectResult::NotReady;
    } else {
        setSteps(stepCount, currentStep);
        emit availableChanged();
    }
    if (m_audioWanted)
        armIdleTimer();
    return ConnectResult::Connected;
}

void VolumeControlCore::connectNow()
{
    switch (connectToPulse()) {
    case ConnectResult::Connected:
        m_retryTimer.stop();
        break;
    case ConnectResult::NotReady:
        scheduleRetry();
        break;
    case ConnectResult::NotPresent:
        if (m_audioWanted)
            scheduleRetry();
        break;
    }
}

void VolumeControlCore::scheduleRetry()
{
    if (m_retryStep < RETRY_STEPS)
        m_retryTimer.start(RETRY_DELAYS_MS[m_retryStep++]);
}

void VolumeControlCore::dropConnection(bool notify)
{
    m_retryTimer.stop();
    if (!m_iface)
        return;
    delete m_iface;
    m_iface = nullptr;
    QDBusConnection::disconnectFromPeer(m_peerName);
    m_peerName.clear();
    if (notify)
        emit availableChanged();
}

void VolumeControlCore::onPulseOwnerChanged(const QString &, const QString &oldOwner,
                                        const QString &newOwner)
{
    if (!oldOwner.isEmpty())
        dropConnection();
    if (!newOwner.isEmpty()) {
        m_retryStep = 0;
        connectNow();
    }
}

void VolumeControlCore::onPeerDisconnected()
{
    // A late signal from an already replaced connection must not drop the
    // current one.
    if (m_iface && !QDBusConnection(m_peerName).isConnected())
        dropConnection();
}

void VolumeControlCore::refresh()
{
    if (m_iface && !QDBusConnection(m_peerName).isConnected())
        dropConnection();
    m_retryStep = 0;
    connectNow();
}

void VolumeControlCore::setSteps(uint stepCount, uint currentStep)
{
    /* The pulseaudio API reports the step count (starting from 0), 
     * so the maximum volume is stepCount - 1
     */
    maximumVolume = stepCount > 1 ? stepCount - 1 : 0;
    quint32 clampedVolume = qMin(currentStep, maximumVolume);
    int newVolumePercentage = maximumVolume
        ? int(100.0 * clampedVolume / maximumVolume) : 0;

    if (volumePercentage != newVolumePercentage) {
        volumePercentage = newVolumePercentage;
        emit volumeChanged();
    }
}

void VolumeControlCore::setVolume(int volume)
{
    int newVolumePercentage = qBound(0, volume, 100);
    const bool changed = volumePercentage != newVolumePercentage;
    volumePercentage = newVolumePercentage;
    if (changed)
        emit volumeChanged();

    if (!m_iface) {
        // PulseAudio is down: keep the intent for when it comes back.
        m_pendingVolume = newVolumePercentage;
        return;
    }
    if (changed && !applyToPulse(newVolumePercentage, true) && m_audioWanted) {
        m_retryStep = 0;
        scheduleRetry();
    }
}

bool VolumeControlCore::applyToPulse(int percentage, bool preview)
{
    quint32 newVolume = maximumVolume / 100.0 * percentage;
    m_iface->setCurrentStep(newVolume);
    if (m_iface->lastError().isValid()) {
        // PulseAudio vanished before the bus told us: keep the intent.
        m_pendingVolume = percentage;
        dropConnection();
        return false;
    }
    if (preview && percentage > 0)
        m_preview.play();
    if (m_audioWanted)
        armIdleTimer();
    return true;
}

void VolumeControlCore::ensureLease()
{
    if (m_lease)
        return;
    AudioLeaseTransport *transport = m_config.leaseTransport
        ? m_config.leaseTransport : new PowerdBusAudioLeaseTransport();
    m_lease = new PowerdAudioLease(transport, this);
    connect(m_lease, &PowerdAudioLease::heldChanged, this, &VolumeControlCore::onLeaseHeldChanged);
}

void VolumeControlCore::armIdleTimer()
{
    m_idleTimer.start(available() ? m_config.idleReleaseMs : m_config.startGraceMs);
}

void VolumeControlCore::requestAudio()
{
    m_audioWanted = true;
    ensureLease();
    m_lease->acquire(QString::fromLatin1(AUDIO_LEASE_PURPOSE), m_config.leaseTtlMs);
    armIdleTimer();
    if (!available()) {
        m_retryStep = 0;
        connectNow();
    }
}

void VolumeControlCore::releaseAudio()
{
    m_audioWanted = false;
    m_idleTimer.stop();
    m_retryTimer.stop();
    if (m_lease)
        m_lease->release();
}

void VolumeControlCore::onLeaseHeldChanged(bool held)
{
    if (held && m_audioWanted && !available()) {
        // The lease is what starts PulseAudio; start looking for it now.
        m_retryStep = 0;
        connectNow();
    }
}
