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

#ifndef VOLUMECONTROLCORE_H
#define VOLUMECONTROLCORE_H

#include <QObject>
#include <QPointer>
#include <QString>
#include <QTimer>

#include "volumepreview.h"

class AudioLeaseTransport;
class ComMeegoMainVolume2Interface;
class PowerdAudioLease;
class QDBusServiceWatcher;

/*
 * Master volume via com.Meego.MainVolume2, with PulseAudio treated as a
 * service that may be absent: audio is demand-gated off to save battery.
 *
 * - `available` is true only while the MainVolume2 interface is usable.
 * - The peer connection is made lazily and re-made whenever PulseAudio
 *   (re)appears on the session bus; nothing polls while idle.
 * - requestAudio() takes a powerd audio lease so PulseAudio gets started; a
 *   volume or mute change made while it is down is kept and applied (with
 *   the preview sound) as soon as the interface becomes available. The lease
 *   is given back shortly after the last interaction.
 *
 * This is the real implementation. VolumeControl (volumecontrol.h) is only a
 * small forwarding shell around it; see the size note there.
 */
class VolumeControlCore : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int volume READ volume WRITE setVolume NOTIFY volumeChanged)
    Q_PROPERTY(bool available READ available NOTIFY availableChanged)

public:
    struct Config {
        // Null: talk to powerd on the system bus (created on first use).
        AudioLeaseTransport *leaseTransport = nullptr;
        int leaseTtlMs = 30000;
        int idleReleaseMs = 10000;
        // How long a lease may wait for PulseAudio before it is given up.
        int startGraceMs = 20000;
    };

    explicit VolumeControlCore(QObject *parent = nullptr);
    explicit VolumeControlCore(const Config &config, QObject *parent = nullptr);
    ~VolumeControlCore() override;

    int volume() const { return volumePercentage; }
    void setVolume(int volume);
    bool available() const { return m_iface != nullptr; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void requestAudio();
    Q_INVOKABLE void releaseAudio();

signals:
    void volumeChanged();
    void availableChanged();

private slots:
    void setSteps(uint stepCount, uint currentStep);
    void onPulseOwnerChanged(const QString &name, const QString &oldOwner,
                             const QString &newOwner);
    void onPeerDisconnected();
    void onLeaseHeldChanged(bool held);

private:
    enum class ConnectResult { Connected, NotPresent, NotReady };

    ConnectResult connectToPulse();
    void connectNow();
    void scheduleRetry();
    void dropConnection(bool notify = true);
    QString pulseBusAddress() const;
    bool applyToPulse(int percentage, bool preview);
    void ensureLease();
    void armIdleTimer();

    Config m_config;
    QDBusServiceWatcher *m_watcher = nullptr;
    ComMeegoMainVolume2Interface *m_iface = nullptr;
    QString m_peerName;
    quint64 m_connectionSerial = 0;
    PowerdAudioLease *m_lease = nullptr;
    VolumePreview m_preview;
    QTimer m_retryTimer;
    QTimer m_idleTimer;
    int m_retryStep = 0;
    bool m_audioWanted = false;
    int m_pendingVolume = -1;
    int volumePercentage = 0;
    quint32 maximumVolume = 0;
};

#endif
