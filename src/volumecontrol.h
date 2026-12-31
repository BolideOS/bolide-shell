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

#ifndef VOLUMECONTROL_H
#define VOLUMECONTROL_H

#include <QObject>
#include <QSharedPointer>

class VolumeControlCore;

/*
 * The volume object lipstick and the settings QML use.
 *
 * Lipstick has its own class of this name, and HomeApplication allocates
 * exactly 48 bytes for it before calling VolumeControl::VolumeControl(), which
 * resolves to this executable's constructor. Anything this object holds beyond
 * that allocation corrupts the heap and kills the shell on start-up, so every
 * piece of state lives in a heap-allocated VolumeControlCore, which all of
 * these objects share, and this class stays a thin forwarder. Do not add data members here.
 */
class VolumeControl : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int volume READ volume WRITE setVolume NOTIFY volumeChanged)
    Q_PROPERTY(bool available READ available NOTIFY availableChanged)

public:
    explicit VolumeControl(QObject *parent = nullptr);

    int volume() const;
    void setVolume(int volume);
    bool available() const;

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void requestAudio();
    Q_INVOKABLE void releaseAudio();

signals:
    void volumeChanged();
    void availableChanged();

private:
    QSharedPointer<VolumeControlCore> m_core;
};

static_assert(sizeof(VolumeControl) <= 12 * sizeof(void *),
              "VolumeControl must fit the 48-byte allocation lipstick makes on 32-bit ARM");

#endif
