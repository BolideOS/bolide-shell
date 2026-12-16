/*
 * Wi-Fi / Bluetooth on-off control for the quick panel and Settings pages.
 *
 * The radios are demand-gated by powerd: connman, wpa_supplicant, bluez and
 * the WCNSS firmware only exist while something asked for them. Writing
 * connman's or bluez's Powered property is therefore not enough; the radio
 * must be requested from powerd (MCE req_radio_states_change), which starts
 * the subsystem, and released again so the radio can collapse.
 *
 * Nothing here polls. The one-second retry and the 45 second deadline only
 * run while a request is waiting for the stack to come up; both stop as soon
 * as the radio is confirmed powered or the request is released. A start that
 * never completes is released so a failed bring-up cannot hold the radio on.
 */

#ifndef RADIOCONTROL_H
#define RADIOCONTROL_H

#include <QDBusConnection>
#include <QObject>
#include <QString>
#include <QTimer>

#include <functional>

class RadioBackend : public QObject
{
    Q_OBJECT

public:
    using StatesDone = std::function<void(bool ok, quint32 states)>;
    using ChangeDone = std::function<void(bool ok, const QString &error)>;
    using PoweredDone = std::function<void(bool powered)>;

    explicit RadioBackend(QObject *parent = nullptr) : QObject(parent) {}

    virtual void queryStates(StatesDone done) = 0;
    virtual void changeStates(quint32 states, quint32 mask,
                              ChangeDone done) = 0;
    // Makes the radio's stack (connman technology / bluez adapter) powered
    // when it is reachable. powered=false means "not there yet or refused".
    virtual void ensurePowered(const QString &radio, PoweredDone done) = 0;
    virtual bool serviceAvailable(const QString &radio) const = 0;

signals:
    void statesChanged(quint32 states);
    void serviceChanged(const QString &radio, bool available);
    void powerdAvailable();
};

class PowerdRadioBackend : public RadioBackend
{
    Q_OBJECT

public:
    explicit PowerdRadioBackend(
        const QDBusConnection &bus = QDBusConnection::systemBus(),
        QObject *parent = nullptr);

    void queryStates(StatesDone done) override;
    void changeStates(quint32 states, quint32 mask, ChangeDone done) override;
    void ensurePowered(const QString &radio, PoweredDone done) override;
    bool serviceAvailable(const QString &radio) const override;

private slots:
    void onRadioStatesInd(uint states);
    void onServiceRegistered(const QString &name);
    void onServiceUnregistered(const QString &name);

private:
    QString radioForService(const QString &name) const;

    QDBusConnection m_bus;
};

class RadioControl : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString radio READ radio WRITE setRadio NOTIFY radioChanged)
    Q_PROPERTY(bool requested READ requested NOTIFY requestedChanged)
    Q_PROPERTY(bool starting READ starting NOTIFY startingChanged)
    Q_PROPERTY(bool serviceAvailable READ serviceAvailable
               NOTIFY serviceAvailableChanged)
    Q_PROPERTY(QString lastError READ lastError NOTIFY lastErrorChanged)

public:
    static constexpr quint32 WlanBit = 1u << 2;
    static constexpr quint32 BluetoothBit = 1u << 3;
    static constexpr int StartDeadlineMs = 45000;
    static constexpr int EnsureRetryMs = 1000;

    // QML construction: talks to powerd over the system bus.
    explicit RadioControl(QObject *parent = nullptr);
    // Takes ownership of the backend.
    explicit RadioControl(RadioBackend *backend, QObject *parent = nullptr);

    QString radio() const { return m_radio; }
    // "wifi" or "bluetooth"; anything else leaves the control inert.
    void setRadio(const QString &radio);

    // The user (not a sync schedule) wants the radio on.
    bool requested() const { return m_requested; }
    // Requested, but the stack is not confirmed powered yet.
    bool starting() const { return m_requested && !m_poweredConfirmed; }
    bool serviceAvailable() const { return m_serviceAvailable; }
    QString lastError() const { return m_lastError; }

    Q_INVOKABLE void setRequested(bool on);
    Q_INVOKABLE void toggle() { setRequested(!m_requested); }

    // Tests shorten the start deadline and the retry interval.
    void setTiming(int deadlineMs, int retryMs);

signals:
    void radioChanged();
    void requestedChanged();
    void startingChanged();
    void serviceAvailableChanged();
    void lastErrorChanged();
    // The request was withdrawn because powerd refused it or the stack never
    // came up. Not emitted for ordinary user-initiated off requests.
    void failed(const QString &reason);

private:
    quint32 bit() const;
    void applyStates(quint32 states);
    void setRequestedInternal(bool on);
    void setPoweredConfirmed(bool confirmed);
    void setServiceAvailable(bool available);
    void setLastError(const QString &error);
    void attemptEnsure();
    void onDeadline();
    void fail(bool wasOn, const QString &reason);
    void sendChange(bool on);
    void refreshStates();

    RadioBackend *m_backend;
    QTimer m_deadline;
    QTimer m_retry;
    QString m_radio;
    QString m_lastError;
    bool m_requested = false;
    bool m_poweredConfirmed = false;
    bool m_serviceAvailable = false;
    bool m_ensureInFlight = false;
    int m_pendingChanges = 0;
    quint64 m_generation = 0;
    quint64 m_stateEpoch = 0;
};

/*
 * Airplane mode: the radio kill switch (the MCE master bit).
 *
 * Switching it on makes powerd shut Wi-Fi, Bluetooth and the modem down and
 * keeps profiles and sync windows from starting them again; the user can
 * still turn a radio on by hand. Switching it off only lifts that block,
 * radios stay off until something asks for them. The tile follows powerd's
 * radio_states_ind, so a change from another client shows up too.
 */
class AirplaneControl : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool active READ active NOTIFY activeChanged)
    Q_PROPERTY(QString lastError READ lastError NOTIFY lastErrorChanged)

public:
    static constexpr quint32 MasterBit = 1u << 0;

    // QML construction: talks to powerd over the system bus.
    explicit AirplaneControl(QObject *parent = nullptr);
    // Takes ownership of the backend.
    explicit AirplaneControl(RadioBackend *backend, QObject *parent = nullptr);

    bool active() const { return m_active; }
    QString lastError() const { return m_lastError; }

    Q_INVOKABLE void setActive(bool on);
    Q_INVOKABLE void toggle() { setActive(!m_active); }

signals:
    void activeChanged();
    void lastErrorChanged();
    // powerd refused the change; the control is back on the real state.
    void failed(const QString &reason);

private:
    void applyStates(quint32 states);
    void setActiveInternal(bool on);
    void setLastError(const QString &error);
    void refreshStates();

    RadioBackend *m_backend;
    QString m_lastError;
    bool m_active = false;
    int m_pendingChanges = 0;
    quint64 m_stateEpoch = 0;
};

#endif
