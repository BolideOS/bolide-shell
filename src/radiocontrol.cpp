#include "radiocontrol.h"

#include <QDBusArgument>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDBusPendingCallWatcher>
#include <QDBusServiceWatcher>
#include <QDBusVariant>
#include <QVariantMap>

namespace {

const QString kMceService = QStringLiteral("com.nokia.mce");
const QString kMceRequestPath = QStringLiteral("/com/nokia/mce/request");
const QString kMceRequestInterface = QStringLiteral("com.nokia.mce.request");
const QString kMceSignalPath = QStringLiteral("/com/nokia/mce/signal");
const QString kMceSignalInterface = QStringLiteral("com.nokia.mce.signal");

const QString kConnmanService = QStringLiteral("net.connman");
const QString kConnmanWifiPath =
    QStringLiteral("/net/connman/technology/wifi");
const QString kConnmanTechnology = QStringLiteral("net.connman.Technology");

const QString kBluezService = QStringLiteral("org.bluez");
const QString kBluezAdapterPath = QStringLiteral("/org/bluez/hci0");
const QString kBluezAdapter = QStringLiteral("org.bluez.Adapter1");
const QString kDBusProperties =
    QStringLiteral("org.freedesktop.DBus.Properties");

const int kMceTimeoutMs = 5000;
const int kQueryTimeoutMs = 5000;
// connman answers SetProperty(Powered) once the device is enabled.
const int kPowerOnTimeoutMs = 20000;

QString serviceForRadio(const QString &radio)
{
    if (radio == QLatin1String("wifi"))
        return kConnmanService;
    if (radio == QLatin1String("bluetooth"))
        return kBluezService;
    return QString();
}

QDBusPendingCallWatcher *watchCall(
    QDBusConnection &bus, const QDBusMessage &message, int timeoutMs,
    QObject *parent, std::function<void(const QDBusMessage &)> handler)
{
    auto *watcher = new QDBusPendingCallWatcher(
        bus.asyncCall(message, timeoutMs), parent);
    QObject::connect(
        watcher, &QDBusPendingCallWatcher::finished, parent,
        [watcher, handler](QDBusPendingCallWatcher *) {
            const QDBusMessage reply = watcher->reply();
            watcher->deleteLater();
            handler(reply);
        });
    return watcher;
}

} // namespace

PowerdRadioBackend::PowerdRadioBackend(const QDBusConnection &bus,
                                       QObject *parent)
    : RadioBackend(parent), m_bus(bus)
{
    auto *watcher = new QDBusServiceWatcher(
        QString(), m_bus, QDBusServiceWatcher::WatchForRegistration
            | QDBusServiceWatcher::WatchForUnregistration, this);
    watcher->addWatchedService(kMceService);
    watcher->addWatchedService(kConnmanService);
    watcher->addWatchedService(kBluezService);
    connect(watcher, &QDBusServiceWatcher::serviceRegistered,
            this, &PowerdRadioBackend::onServiceRegistered);
    connect(watcher, &QDBusServiceWatcher::serviceUnregistered,
            this, &PowerdRadioBackend::onServiceUnregistered);
    m_bus.connect(kMceService, kMceSignalPath, kMceSignalInterface,
                  QStringLiteral("radio_states_ind"),
                  this, SLOT(onRadioStatesInd(uint)));
}

void PowerdRadioBackend::queryStates(StatesDone done)
{
    QDBusMessage message = QDBusMessage::createMethodCall(
        kMceService, kMceRequestPath, kMceRequestInterface,
        QStringLiteral("get_radio_states"));
    watchCall(m_bus, message, kQueryTimeoutMs, this,
              [done](const QDBusMessage &reply) {
        if (reply.type() != QDBusMessage::ReplyMessage
                || reply.arguments().size() != 1) {
            if (done)
                done(false, 0);
            return;
        }
        if (done)
            done(true, reply.arguments().at(0).toUInt());
    });
}

void PowerdRadioBackend::changeStates(quint32 states, quint32 mask,
                                      ChangeDone done)
{
    QDBusMessage message = QDBusMessage::createMethodCall(
        kMceService, kMceRequestPath, kMceRequestInterface,
        QStringLiteral("req_radio_states_change"));
    message << QVariant::fromValue(uint(states))
            << QVariant::fromValue(uint(mask));
    watchCall(m_bus, message, kMceTimeoutMs, this,
              [done](const QDBusMessage &reply) {
        const bool ok = reply.type() == QDBusMessage::ReplyMessage;
        if (done) {
            done(ok, ok ? QString()
                        : (reply.errorMessage().isEmpty()
                               ? reply.errorName()
                               : reply.errorMessage()));
        }
    });
}

void PowerdRadioBackend::ensurePowered(const QString &radio, PoweredDone done)
{
    if (radio == QLatin1String("wifi")) {
        QDBusMessage get = QDBusMessage::createMethodCall(
            kConnmanService, kConnmanWifiPath, kConnmanTechnology,
            QStringLiteral("GetProperties"));
        watchCall(m_bus, get, kQueryTimeoutMs, this,
                  [this, done](const QDBusMessage &reply) {
            if (reply.type() != QDBusMessage::ReplyMessage
                    || reply.arguments().isEmpty()) {
                done(false);
                return;
            }
            const QVariantMap properties = qdbus_cast<QVariantMap>(
                reply.arguments().at(0).value<QDBusArgument>());
            if (properties.value(QStringLiteral("Powered")).toBool()) {
                done(true);
                return;
            }
            QDBusMessage set = QDBusMessage::createMethodCall(
                kConnmanService, kConnmanWifiPath, kConnmanTechnology,
                QStringLiteral("SetProperty"));
            set << QStringLiteral("Powered")
                << QVariant::fromValue(QDBusVariant(true));
            watchCall(m_bus, set, kPowerOnTimeoutMs, this,
                      [done](const QDBusMessage &setReply) {
                done(setReply.type() == QDBusMessage::ReplyMessage);
            });
        });
        return;
    }
    if (radio == QLatin1String("bluetooth")) {
        QDBusMessage get = QDBusMessage::createMethodCall(
            kBluezService, kBluezAdapterPath, kDBusProperties,
            QStringLiteral("Get"));
        get << kBluezAdapter << QStringLiteral("Powered");
        watchCall(m_bus, get, kQueryTimeoutMs, this,
                  [this, done](const QDBusMessage &reply) {
            if (reply.type() != QDBusMessage::ReplyMessage
                    || reply.arguments().isEmpty()) {
                done(false);
                return;
            }
            const QVariant value = reply.arguments().at(0);
            const bool powered = value.canConvert<QDBusVariant>()
                ? value.value<QDBusVariant>().variant().toBool()
                : value.toBool();
            if (powered) {
                done(true);
                return;
            }
            QDBusMessage set = QDBusMessage::createMethodCall(
                kBluezService, kBluezAdapterPath, kDBusProperties,
                QStringLiteral("Set"));
            set << kBluezAdapter << QStringLiteral("Powered")
                << QVariant::fromValue(QDBusVariant(true));
            watchCall(m_bus, set, kPowerOnTimeoutMs, this,
                      [done](const QDBusMessage &setReply) {
                done(setReply.type() == QDBusMessage::ReplyMessage);
            });
        });
        return;
    }
    done(false);
}

bool PowerdRadioBackend::serviceAvailable(const QString &radio) const
{
    const QString service = serviceForRadio(radio);
    if (service.isEmpty() || !m_bus.isConnected())
        return false;
    const QDBusConnectionInterface *bus = m_bus.interface();
    return bus && bus->isServiceRegistered(service).value();
}

QString PowerdRadioBackend::radioForService(const QString &name) const
{
    if (name == kConnmanService)
        return QStringLiteral("wifi");
    if (name == kBluezService)
        return QStringLiteral("bluetooth");
    return QString();
}

void PowerdRadioBackend::onRadioStatesInd(uint states)
{
    emit statesChanged(states);
}

void PowerdRadioBackend::onServiceRegistered(const QString &name)
{
    if (name == kMceService) {
        emit powerdAvailable();
        return;
    }
    const QString radio = radioForService(name);
    if (!radio.isEmpty())
        emit serviceChanged(radio, true);
}

void PowerdRadioBackend::onServiceUnregistered(const QString &name)
{
    const QString radio = radioForService(name);
    if (!radio.isEmpty())
        emit serviceChanged(radio, false);
}

RadioControl::RadioControl(QObject *parent)
    : RadioControl(new PowerdRadioBackend(), parent)
{
}

RadioControl::RadioControl(RadioBackend *backend, QObject *parent)
    : QObject(parent), m_backend(backend)
{
    m_backend->setParent(this);
    m_deadline.setSingleShot(true);
    m_deadline.setInterval(StartDeadlineMs);
    m_retry.setSingleShot(true);
    m_retry.setInterval(EnsureRetryMs);
    connect(&m_deadline, &QTimer::timeout, this, &RadioControl::onDeadline);
    connect(&m_retry, &QTimer::timeout, this, &RadioControl::attemptEnsure);
    connect(m_backend, &RadioBackend::statesChanged, this,
            [this](quint32 states) {
        // Newer than any query still in flight.
        ++m_stateEpoch;
        if (m_pendingChanges == 0)
            applyStates(states);
    });
    connect(m_backend, &RadioBackend::serviceChanged, this,
            [this](const QString &radio, bool available) {
        if (radio != m_radio)
            return;
        setServiceAvailable(available);
        if (available) {
            attemptEnsure();
            return;
        }
        setPoweredConfirmed(false);
        // powerd may bring the stack back; give it the normal start window.
        if (m_requested && !m_deadline.isActive())
            m_deadline.start();
    });
    connect(m_backend, &RadioBackend::powerdAvailable, this, [this]() {
        if (bit() != 0)
            refreshStates();
    });
}

void RadioControl::refreshStates()
{
    const quint64 epoch = m_stateEpoch;
    m_backend->queryStates([this, epoch](bool ok, quint32 states) {
        if (ok && epoch == m_stateEpoch && m_pendingChanges == 0)
            applyStates(states);
    });
}

void RadioControl::setTiming(int deadlineMs, int retryMs)
{
    m_deadline.setInterval(deadlineMs);
    m_retry.setInterval(retryMs);
}

quint32 RadioControl::bit() const
{
    if (m_radio == QLatin1String("wifi"))
        return WlanBit;
    if (m_radio == QLatin1String("bluetooth"))
        return BluetoothBit;
    return 0;
}

void RadioControl::setRadio(const QString &radio)
{
    if (radio == m_radio)
        return;
    m_radio = radio;
    emit radioChanged();
    if (bit() == 0)
        return;
    setServiceAvailable(m_backend->serviceAvailable(m_radio));
    refreshStates();
}

void RadioControl::applyStates(quint32 states)
{
    if (bit() == 0)
        return;
    const bool on = (states & bit()) != 0;
    if (on != m_requested)
        setRequestedInternal(on);
}

void RadioControl::setRequestedInternal(bool on)
{
    const bool wasStarting = starting();
    const bool changed = m_requested != on;
    m_requested = on;
    m_poweredConfirmed = false;
    ++m_generation;
    ++m_stateEpoch;
    if (on) {
        m_deadline.start();
        attemptEnsure();
    } else {
        m_deadline.stop();
        m_retry.stop();
    }
    if (changed)
        emit requestedChanged();
    if (starting() != wasStarting)
        emit startingChanged();
}

void RadioControl::setPoweredConfirmed(bool confirmed)
{
    if (m_poweredConfirmed == confirmed)
        return;
    const bool wasStarting = starting();
    m_poweredConfirmed = confirmed;
    if (starting() != wasStarting)
        emit startingChanged();
}

void RadioControl::setServiceAvailable(bool available)
{
    if (m_serviceAvailable == available)
        return;
    m_serviceAvailable = available;
    emit serviceAvailableChanged();
}

void RadioControl::setLastError(const QString &error)
{
    if (m_lastError == error)
        return;
    m_lastError = error;
    emit lastErrorChanged();
}

void RadioControl::setRequested(bool on)
{
    if (bit() == 0 || on == m_requested)
        return;
    setLastError(QString());
    setRequestedInternal(on);
    sendChange(on);
}

void RadioControl::sendChange(bool on)
{
    ++m_pendingChanges;
    m_backend->changeStates(
        on ? bit() : 0, bit(),
        [this, on](bool ok, const QString &error) {
            --m_pendingChanges;
            if (ok)
                return;
            fail(on, error.isEmpty() ? QStringLiteral("radio request refused")
                                     : error);
        });
}

void RadioControl::fail(bool wasOn, const QString &reason)
{
    setLastError(reason);
    // A refused enable leaves the radio off; a refused release leaves its
    // state unknown, so ask powerd rather than guessing.
    if (wasOn && m_requested && m_pendingChanges == 0) {
        setRequestedInternal(false);
    } else if (!wasOn && m_pendingChanges == 0) {
        refreshStates();
    }
    emit failed(reason);
}

void RadioControl::onDeadline()
{
    if (!m_requested || m_poweredConfirmed)
        return;
    const QString reason = QStringLiteral("radio did not start");
    setRequestedInternal(false);
    sendChange(false);
    setLastError(reason);
    emit failed(reason);
}

void RadioControl::attemptEnsure()
{
    if (bit() == 0 || !m_requested || m_poweredConfirmed
            || m_ensureInFlight || !m_serviceAvailable)
        return;
    m_ensureInFlight = true;
    const quint64 generation = m_generation;
    m_backend->ensurePowered(m_radio, [this, generation](bool powered) {
        m_ensureInFlight = false;
        if (!m_requested)
            return;
        if (powered && generation == m_generation) {
            m_retry.stop();
            m_deadline.stop();
            setPoweredConfirmed(true);
        } else if (m_deadline.isActive()) {
            m_retry.start();
        }
    });
}

AirplaneControl::AirplaneControl(QObject *parent)
    : AirplaneControl(new PowerdRadioBackend(), parent)
{
}

AirplaneControl::AirplaneControl(RadioBackend *backend, QObject *parent)
    : QObject(parent), m_backend(backend)
{
    m_backend->setParent(this);
    connect(m_backend, &RadioBackend::statesChanged, this,
            [this](quint32 states) {
        // Newer than any query still in flight.
        ++m_stateEpoch;
        if (m_pendingChanges == 0)
            applyStates(states);
    });
    connect(m_backend, &RadioBackend::powerdAvailable, this,
            [this]() { refreshStates(); });
    refreshStates();
}

void AirplaneControl::refreshStates()
{
    const quint64 epoch = m_stateEpoch;
    m_backend->queryStates([this, epoch](bool ok, quint32 states) {
        if (ok && epoch == m_stateEpoch && m_pendingChanges == 0)
            applyStates(states);
    });
}

void AirplaneControl::applyStates(quint32 states)
{
    setActiveInternal((states & MasterBit) == 0);
}

void AirplaneControl::setActiveInternal(bool on)
{
    ++m_stateEpoch;
    if (m_active == on)
        return;
    m_active = on;
    emit activeChanged();
}

void AirplaneControl::setLastError(const QString &error)
{
    if (m_lastError == error)
        return;
    m_lastError = error;
    emit lastErrorChanged();
}

void AirplaneControl::setActive(bool on)
{
    if (on == m_active)
        return;
    setLastError(QString());
    setActiveInternal(on);
    ++m_pendingChanges;
    m_backend->changeStates(
        on ? 0 : MasterBit, MasterBit,
        [this](bool ok, const QString &error) {
            --m_pendingChanges;
            if (ok)
                return;
            const QString reason = error.isEmpty()
                ? QStringLiteral("airplane mode request refused") : error;
            setLastError(reason);
            if (m_pendingChanges == 0)
                refreshStates();
            emit failed(reason);
        });
}
