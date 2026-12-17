#include "bluetoothaudiohold.h"

#include "powerdaudiolease.h"

#include <QCoreApplication>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>

namespace {

const QString kPulseService = QStringLiteral("org.PulseAudio1");
const char kPurpose[] = "bluetooth-connect";
// powerd renews at half of this while the hold lasts.
const int kLeaseTtlMs = 60000;
const int kGraceMs = 120000;
// PulseAudio and the ADSP take about 20 s to come up.
const int kReadyTimeoutMs = 40000;
// PulseAudio announces itself a moment before it registers its A2DP endpoint
// with BlueZ.
const int kSettleMs = 2000;
const int kQueryTimeoutMs = 5000;

} // namespace

BluetoothAudioHold *BluetoothAudioHold::shared()
{
    static QPointer<BluetoothAudioHold> hold;
    if (!hold) {
        hold = new BluetoothAudioHold(nullptr, QDBusConnection::sessionBus(),
                                      QCoreApplication::instance());
    }
    return hold;
}

BluetoothAudioHold::BluetoothAudioHold(AudioLeaseTransport *transport,
                                       const QDBusConnection &pulseBus,
                                       QObject *parent)
    : QObject(parent), m_pulseBus(pulseBus),
      m_pulseWatcher(kPulseService, m_pulseBus,
                     QDBusServiceWatcher::WatchForRegistration)
{
    m_lease = new PowerdAudioLease(
        transport ? transport : new PowerdBusAudioLeaseTransport(), this);
    connect(m_lease, &PowerdAudioLease::heldChanged, this,
            &BluetoothAudioHold::onLeaseHeldChanged);
    connect(m_lease, &PowerdAudioLease::acquireFailed, this,
            &BluetoothAudioHold::onLeaseFailed);
    connect(&m_pulseWatcher, &QDBusServiceWatcher::serviceRegistered, this,
            [this] { onPulseRegistered(); });

    for (QTimer *timer : {&m_graceTimer, &m_readyTimer, &m_settleTimer})
        timer->setSingleShot(true);
    setTimings(kGraceMs, kReadyTimeoutMs, kSettleMs);
    connect(&m_graceTimer, &QTimer::timeout, this,
            [this] { release(); });
    connect(&m_readyTimer, &QTimer::timeout, this, [this] { release(); });
    connect(&m_settleTimer, &QTimer::timeout, this, [this] {
        if (m_state == Waiting && m_lease->held())
            markReady();
    });
}

BluetoothAudioHold::~BluetoothAudioHold() = default;

void BluetoothAudioHold::setTimings(int graceMs, int readyTimeoutMs,
                                    int settleMs)
{
    m_graceTimer.setInterval(graceMs);
    m_readyTimer.setInterval(readyTimeoutMs);
    m_settleTimer.setInterval(settleMs);
}

void BluetoothAudioHold::acquire(QObject *context, Done done)
{
    m_waiters.push_back({context, std::move(done)});
    if (m_state == Ready) {
        m_graceTimer.start();
        QTimer::singleShot(0, this, [this] {
            if (m_state == Ready)
                finish(true);
        });
        return;
    }
    if (m_state == Waiting)
        return;
    m_state = Waiting;
    m_readyTimer.start();
    m_lease->acquire(QString::fromLatin1(kPurpose), kLeaseTtlMs);
}

void BluetoothAudioHold::release()
{
    m_state = Idle;
    m_graceTimer.stop();
    m_readyTimer.stop();
    m_settleTimer.stop();
    m_lease->release();
    finish(false);
}

void BluetoothAudioHold::onLeaseHeldChanged(bool held)
{
    if (held && m_state == Waiting) {
        checkPulse();
    } else if (held && m_state == Idle) {
        // A grant nobody is waiting for: give it back, or it is renewed forever.
        m_lease->release();
    } else if (!held && m_state != Idle) {
        // powerd took the lease back; whatever was waiting cannot finish.
        release();
    }
}

void BluetoothAudioHold::onLeaseFailed()
{
    if (m_state == Waiting)
        release();
}

void BluetoothAudioHold::checkPulse()
{
    QDBusMessage message = QDBusMessage::createMethodCall(
        QStringLiteral("org.freedesktop.DBus"),
        QStringLiteral("/org/freedesktop/DBus"),
        QStringLiteral("org.freedesktop.DBus"),
        QStringLiteral("NameHasOwner"));
    message << kPulseService;
    auto *watcher = new QDBusPendingCallWatcher(
        m_pulseBus.asyncCall(message, kQueryTimeoutMs), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this,
            [this, watcher](QDBusPendingCallWatcher *) {
        QDBusPendingReply<bool> reply = *watcher;
        watcher->deleteLater();
        if (m_state == Waiting && !reply.isError() && reply.value())
            markReady();
    });
}

void BluetoothAudioHold::onPulseRegistered()
{
    if (m_state == Waiting)
        m_settleTimer.start();
}

void BluetoothAudioHold::markReady()
{
    m_state = Ready;
    m_readyTimer.stop();
    m_settleTimer.stop();
    m_graceTimer.start();
    finish(true);
}

void BluetoothAudioHold::finish(bool ready)
{
    std::vector<Waiter> waiters;
    waiters.swap(m_waiters);
    for (Waiter &waiter : waiters) {
        if (waiter.context && waiter.done)
            waiter.done(ready);
    }
}
