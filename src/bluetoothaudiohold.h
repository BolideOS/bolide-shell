/*
 * Keeps the audio stack up while a Bluetooth speaker is being connected.
 *
 * BlueZ's A2DP endpoint is registered by PulseAudio, and PulseAudio is
 * demand-gated off to save battery: with it down, connecting an A2DP speaker
 * fails with "Protocol not available". The hold takes a powerd audio lease,
 * waits for PulseAudio to appear on the session bus and gives the caller a
 * go-ahead.
 *
 * The lease is kept for a bounded grace period so the speaker survives the
 * trip from the Bluetooth page to the player (which takes its own lease); it
 * is then released again. Nothing polls: waiting is a bus-name watch and
 * single-shot timers that only run while a hold is in progress.
 */

#ifndef BLUETOOTHAUDIOHOLD_H
#define BLUETOOTHAUDIOHOLD_H

#include <QDBusConnection>
#include <QDBusServiceWatcher>
#include <QObject>
#include <QPointer>
#include <QTimer>

#include <functional>
#include <vector>

class AudioLeaseTransport;
class PowerdAudioLease;

class BluetoothAudioHold : public QObject
{
    Q_OBJECT

public:
    using Done = std::function<void(bool ready)>;

    // The hold the Bluetooth page uses; it outlives any one page.
    static BluetoothAudioHold *shared();

    // Takes ownership of `transport` (powerd on the system bus when null).
    // `pulseBus` is where PulseAudio announces org.PulseAudio1.
    explicit BluetoothAudioHold(
        AudioLeaseTransport *transport = nullptr,
        const QDBusConnection &pulseBus = QDBusConnection::sessionBus(),
        QObject *parent = nullptr);
    ~BluetoothAudioHold() override;

    bool ready() const { return m_state == Ready; }

    // Calls `done(true)` once the audio stack is up and the speaker can be
    // connected, or `done(false)` if it could not be brought up in time. The
    // callback is dropped if `context` is gone by then. The stack then stays
    // up for the grace period; every call restarts it.
    void acquire(QObject *context, Done done);
    // Gives the stack back now (failed connect, explicit disconnect).
    void release();

    // Tests shorten the waits.
    void setTimings(int graceMs, int readyTimeoutMs, int settleMs);

private:
    enum State { Idle, Waiting, Ready };

    struct Waiter {
        QPointer<QObject> context;
        Done done;
    };

    void onLeaseHeldChanged(bool held);
    void onLeaseFailed();
    void checkPulse();
    void onPulseRegistered();
    void markReady();
    void finish(bool ready);

    PowerdAudioLease *m_lease = nullptr;
    QDBusConnection m_pulseBus;
    QDBusServiceWatcher m_pulseWatcher;
    QTimer m_graceTimer;
    QTimer m_readyTimer;
    QTimer m_settleTimer;
    State m_state = Idle;
    std::vector<Waiter> m_waiters;
};

#endif
