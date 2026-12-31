#include "bluetoothmodel.h"

#include "bluetoothaudiohold.h"

#include <QDBusArgument>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusPendingCall>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>

namespace {

const QString kService = QStringLiteral("org.bluez");
const QString kRoot = QStringLiteral("/");
const QString kObjectManager =
    QStringLiteral("org.freedesktop.DBus.ObjectManager");
const QString kProperties = QStringLiteral("org.freedesktop.DBus.Properties");
const QString kAdapter = QStringLiteral("org.bluez.Adapter1");
const QString kDevice = QStringLiteral("org.bluez.Device1");
const QString kA2dpSink =
    QStringLiteral("0000110b-0000-1000-8000-00805f9b34fb");
const QString kHeartRateService =
    QStringLiteral("0000180d-0000-1000-8000-00805f9b34fb");

const int kQueryTimeoutMs = 5000;
const int kDisconnectTimeoutMs = 10000;
// Connect can sit in a page timeout for ~30 s before BlueZ gives up.
const int kConnectTimeoutMs = 45000;
// PulseAudio may still be registering its A2DP endpoint when the first
// attempt goes out.
const int kAudioConnectRetries = 2;
// Pairing waits for the person to confirm on the other device.
const int kPairTimeoutMs = 70000;

QStringList stringList(const QVariant &value)
{
    if (value.canConvert<QDBusArgument>())
        return qdbus_cast<QStringList>(value.value<QDBusArgument>());
    return value.toStringList();
}

} // namespace

BluetoothModel::BluetoothModel(QObject *parent)
    : BluetoothModel(QDBusConnection::systemBus(), parent)
{
}

BluetoothModel::BluetoothModel(const QDBusConnection &bus, QObject *parent)
    : QAbstractListModel(parent), m_bus(bus),
      m_watcher(kService, m_bus, QDBusServiceWatcher::WatchForRegistration
                    | QDBusServiceWatcher::WatchForUnregistration)
{
    qDBusRegisterMetaType<BluezInterfaces>();
    qDBusRegisterMetaType<BluezObjects>();

    m_scanTimer.setSingleShot(true);
    m_scanTimer.setInterval(ScanTimeoutMs);
    connect(&m_scanTimer, &QTimer::timeout, this,
            &BluetoothModel::onScanTimeout);
    connect(&m_watcher, &QDBusServiceWatcher::serviceRegistered, this,
            [this] { refresh(); });
    connect(&m_watcher, &QDBusServiceWatcher::serviceUnregistered, this,
            [this] { reset(); });

    m_bus.connect(kService, QString(), kProperties,
                  QStringLiteral("PropertiesChanged"), this,
                  SLOT(onPropertiesChanged(QDBusMessage)));
    m_bus.connect(kService, kRoot, kObjectManager,
                  QStringLiteral("InterfacesAdded"), this,
                  SLOT(onInterfacesAdded(QDBusMessage)));
    m_bus.connect(kService, kRoot, kObjectManager,
                  QStringLiteral("InterfacesRemoved"), this,
                  SLOT(onInterfacesRemoved(QDBusMessage)));

    refresh();
}

BluetoothModel::~BluetoothModel()
{
    // Never leave the radio scanning because the page went away.
    stopDiscovery();
}

int BluetoothModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : m_rows.size();
}

QVariant BluetoothModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() < 0 || index.row() >= m_rows.size())
        return QVariant();
    const Device device = m_devices.value(m_rows.at(index.row()));
    switch (role) {
    case NameRole:
        return displayName(device);
    case AddressRole:
        return device.address;
    case PairedRole:
        return device.paired;
    case ConnectedRole:
        return device.connected;
    case StatusRole:
        return statusOf(device);
    case HeartRateStrapRole:
        return isHeartRateStrap(device);
    }
    return QVariant();
}

QHash<int, QByteArray> BluetoothModel::roleNames() const
{
    return {
        {NameRole, "name"},
        {AddressRole, "address"},
        {PairedRole, "paired"},
        {ConnectedRole, "connected"},
        {StatusRole, "status"},
        {HeartRateStrapRole, "heartRateStrap"},
    };
}

bool BluetoothModel::listed(const Device &device)
{
    // BlueZ keeps every advertiser it hears; the nameless ones are noise.
    return device.paired || device.connected || !device.name.isEmpty();
}

QString BluetoothModel::displayName(const Device &device)
{
    if (!device.alias.isEmpty())
        return device.alias;
    if (!device.name.isEmpty())
        return device.name;
    return device.address;
}

bool BluetoothModel::before(const Device &a, const Device &b)
{
    if (a.connected != b.connected)
        return a.connected;
    if (a.paired != b.paired)
        return a.paired;
    const int byName =
        displayName(a).compare(displayName(b), Qt::CaseInsensitive);
    if (byName != 0)
        return byName < 0;
    return a.path < b.path;
}

QString BluetoothModel::statusOf(const Device &device)
{
    if (!device.busy.isEmpty())
        return device.busy;
    if (device.connected)
        return QStringLiteral("connected");
    if (device.paired)
        return QStringLiteral("paired");
    return QStringLiteral("available");
}

bool BluetoothModel::offers(const Device &device, const QString &service)
{
    return device.uuids.contains(service, Qt::CaseInsensitive);
}

bool BluetoothModel::isAudioSink(const Device &device)
{
    return offers(device, kA2dpSink);
}

bool BluetoothModel::isHeartRateStrap(const Device &device)
{
    // Earphones that measure heart rate are still for listening.
    return offers(device, kHeartRateService) && !isAudioSink(device);
}

BluetoothAudioHold *BluetoothModel::audioHold()
{
    return m_audioHold ? m_audioHold : BluetoothAudioHold::shared();
}
void BluetoothModel::refresh()
{
    const quint64 generation = ++m_generation;
    QDBusMessage message = QDBusMessage::createMethodCall(
        kService, kRoot, kObjectManager,
        QStringLiteral("GetManagedObjects"));
    // BlueZ is demand-gated by powerd; never start it for a list.
    message.setAutoStartService(false);
    auto *watcher = new QDBusPendingCallWatcher(
        m_bus.asyncCall(message, kQueryTimeoutMs), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this,
            [this, watcher, generation](QDBusPendingCallWatcher *) {
        QDBusPendingReply<BluezObjects> reply = *watcher;
        watcher->deleteLater();
        if (generation != m_generation || reply.isError())
            return;
        const BluezObjects objects = reply.value();
        for (auto it = objects.constBegin(); it != objects.constEnd(); ++it)
            addObject(it.key().path(), it.value());
    });
}

void BluetoothModel::reset()
{
    ++m_generation;
    beginResetModel();
    m_devices.clear();
    m_rows.clear();
    endResetModel();
    m_adapterPath.clear();
    m_scanTimer.stop();
    m_startPending = false;
    m_discoveryOwned = false;
    m_scanExpired = false;
    setAvailable(false);
    setPowered(false);
    setDiscovering(false);
    updateConnected();
}

void BluetoothModel::addObject(const QString &path,
                               const BluezInterfaces &interfaces)
{
    if (interfaces.contains(kAdapter)
            && (m_adapterPath.isEmpty() || m_adapterPath == path)) {
        m_adapterPath = path;
        setAvailable(true);
        applyAdapter(interfaces.value(kAdapter));
    }
    if (interfaces.contains(kDevice))
        applyDevice(path, interfaces.value(kDevice));
}

void BluetoothModel::applyAdapter(const QVariantMap &properties)
{
    if (properties.contains(QStringLiteral("Discovering"))) {
        const bool discovering =
            properties.value(QStringLiteral("Discovering")).toBool();
        // BlueZ ended our session by itself.
        if (!discovering && m_discoveryOwned && !m_startPending) {
            m_discoveryOwned = false;
            m_scanTimer.stop();
        }
        setDiscovering(discovering);
    }
    if (properties.contains(QStringLiteral("Powered"))) {
        const bool powered =
            properties.value(QStringLiteral("Powered")).toBool();
        setPowered(powered);
        if (powered)
            startDiscovery();
    }
}

void BluetoothModel::applyDevice(const QString &path,
                                 const QVariantMap &properties)
{
    Device &device = m_devices[path];
    device.path = path;
    if (properties.contains(QStringLiteral("Address")))
        device.address = properties.value(QStringLiteral("Address")).toString();
    if (properties.contains(QStringLiteral("Name")))
        device.name = properties.value(QStringLiteral("Name")).toString();
    if (properties.contains(QStringLiteral("Alias")))
        device.alias = properties.value(QStringLiteral("Alias")).toString();
    if (properties.contains(QStringLiteral("Paired")))
        device.paired = properties.value(QStringLiteral("Paired")).toBool();
    if (properties.contains(QStringLiteral("Connected")))
        device.connected =
            properties.value(QStringLiteral("Connected")).toBool();
    if (properties.contains(QStringLiteral("UUIDs")))
        device.uuids = stringList(properties.value(QStringLiteral("UUIDs")));
    sync(path);
    updateConnected();
}

void BluetoothModel::removeDevice(const QString &path)
{
    const int row = m_rows.indexOf(path);
    if (row >= 0) {
        beginRemoveRows(QModelIndex(), row, row);
        m_rows.removeAt(row);
        endRemoveRows();
    }
    m_devices.remove(path);
    updateConnected();
}

void BluetoothModel::sync(const QString &path)
{
    const auto it = m_devices.constFind(path);
    if (it == m_devices.constEnd())
        return;
    const Device &device = it.value();
    const int row = m_rows.indexOf(path);

    if (!listed(device)) {
        if (row >= 0) {
            beginRemoveRows(QModelIndex(), row, row);
            m_rows.removeAt(row);
            endRemoveRows();
        }
        return;
    }

    // Where the device belongs among the other listed ones.
    int target = 0;
    for (const QString &other : qAsConst(m_rows)) {
        if (other == path)
            continue;
        if (before(device, m_devices.value(other)))
            break;
        ++target;
    }

    if (row < 0) {
        beginInsertRows(QModelIndex(), target, target);
        m_rows.insert(target, path);
        endInsertRows();
        return;
    }
    if (target != row) {
        const int destination = target > row ? target + 1 : target;
        beginMoveRows(QModelIndex(), row, row, QModelIndex(), destination);
        m_rows.move(row, target);
        endMoveRows();
    }
    const QModelIndex changed = index(target);
    emit dataChanged(changed, changed);
}

void BluetoothModel::updateConnected()
{
    bool any = false;
    for (const Device &device : qAsConst(m_devices)) {
        if (device.connected) {
            any = true;
            break;
        }
    }
    if (any == m_connected)
        return;
    m_connected = any;
    emit connectedChanged();
}

void BluetoothModel::setAvailable(bool available)
{
    if (m_available == available)
        return;
    m_available = available;
    emit availableChanged();
}

void BluetoothModel::setPowered(bool powered)
{
    if (m_powered == powered)
        return;
    m_powered = powered;
    if (!powered) {
        m_scanTimer.stop();
        m_discoveryOwned = false;
        setDiscovering(false);
    }
    emit poweredChanged();
}

void BluetoothModel::setDiscovering(bool discovering)
{
    if (m_discovering == discovering)
        return;
    m_discovering = discovering;
    emit discoveringChanged();
}

void BluetoothModel::setLastError(const QString &error)
{
    if (m_lastError == error)
        return;
    m_lastError = error;
    emit lastErrorChanged();
}

void BluetoothModel::setBusy(const QString &path, const QString &busy)
{
    const auto it = m_devices.find(path);
    if (it == m_devices.end() || it->busy == busy)
        return;
    it->busy = busy;
    const int row = m_rows.indexOf(path);
    if (row >= 0) {
        const QModelIndex changed = index(row);
        emit dataChanged(changed, changed);
    }
}

void BluetoothModel::onPropertiesChanged(const QDBusMessage &message)
{
    const QList<QVariant> arguments = message.arguments();
    if (arguments.size() < 2)
        return;
    const QString interface = arguments.at(0).toString();
    const QString path = message.path();
    const QVariantMap changed = qdbus_cast<QVariantMap>(
        arguments.at(1).value<QDBusArgument>());
    if (interface == kAdapter) {
        if (path == m_adapterPath)
            applyAdapter(changed);
    } else if (interface == kDevice) {
        // Devices announce themselves through InterfacesAdded first.
        if (m_devices.contains(path))
            applyDevice(path, changed);
    }
}

void BluetoothModel::onInterfacesAdded(const QDBusMessage &message)
{
    const QList<QVariant> arguments = message.arguments();
    if (arguments.size() < 2)
        return;
    addObject(arguments.at(0).value<QDBusObjectPath>().path(),
              qdbus_cast<BluezInterfaces>(
                  arguments.at(1).value<QDBusArgument>()));
}

void BluetoothModel::onInterfacesRemoved(const QDBusMessage &message)
{
    const QList<QVariant> arguments = message.arguments();
    if (arguments.size() < 2)
        return;
    const QString path = arguments.at(0).value<QDBusObjectPath>().path();
    const QStringList interfaces = stringList(arguments.at(1));
    if (interfaces.contains(kDevice))
        removeDevice(path);
    if (interfaces.contains(kAdapter) && path == m_adapterPath) {
        m_adapterPath.clear();
        m_scanTimer.stop();
        m_startPending = false;
        m_discoveryOwned = false;
        setAvailable(false);
        setPowered(false);
    }
}

void BluetoothModel::setScanning(bool on)
{
    if (m_scanning == on)
        return;
    m_scanning = on;
    m_scanExpired = false;
    if (on)
        startDiscovery();
    else
        stopDiscovery();
    emit scanningChanged();
}

void BluetoothModel::rescan()
{
    if (!m_scanning)
        return;
    m_scanExpired = false;
    if (m_discoveryOwned) {
        m_scanTimer.start();
        return;
    }
    startDiscovery();
}

void BluetoothModel::startDiscovery()
{
    if (!m_scanning || !m_powered || m_scanExpired || m_startPending
            || m_discoveryOwned || m_adapterPath.isEmpty())
        return;
    m_startPending = true;
    const quint64 generation = m_generation;
    QDBusMessage message = QDBusMessage::createMethodCall(
        kService, m_adapterPath, kAdapter, QStringLiteral("StartDiscovery"));
    message.setAutoStartService(false);
    auto *watcher = new QDBusPendingCallWatcher(
        m_bus.asyncCall(message, kQueryTimeoutMs), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this,
            [this, watcher, generation](QDBusPendingCallWatcher *) {
        QDBusPendingReply<> reply = *watcher;
        watcher->deleteLater();
        // BlueZ went away and came back: the session died with it.
        if (generation != m_generation)
            return;
        m_startPending = false;
        if (reply.isError()) {
            // Stay quiet until the user asks again instead of retrying.
            m_scanExpired = true;
            return;
        }
        m_discoveryOwned = true;
        if (!m_scanning || m_scanExpired) {
            stopDiscovery();
            return;
        }
        m_scanTimer.start();
    });
}

void BluetoothModel::stopDiscovery()
{
    m_scanTimer.stop();
    if (!m_discoveryOwned || m_adapterPath.isEmpty())
        return;
    m_discoveryOwned = false;
    QDBusMessage message = QDBusMessage::createMethodCall(
        kService, m_adapterPath, kAdapter, QStringLiteral("StopDiscovery"));
    message.setAutoStartService(false);
    m_bus.asyncCall(message, kQueryTimeoutMs);
}

void BluetoothModel::pauseScan()
{
    // Inquiry competes with a connection for the radio.
    if (!m_discoveryOwned && !m_startPending)
        return;
    m_scanExpired = true;
    stopDiscovery();
}

void BluetoothModel::onScanTimeout()
{
    m_scanExpired = true;
    stopDiscovery();
}

void BluetoothModel::activate(int row)
{
    if (row < 0 || row >= m_rows.size())
        return;
    const QString path = m_rows.at(row);
    const Device device = m_devices.value(path);
    if (!device.busy.isEmpty())
        return;
    setLastError(QString());
    pauseScan();
    if (isHeartRateStrap(device)) {
        emit heartRateStrapChosen(device.address, displayName(device));
    } else if (device.connected) {
        std::function<void()> afterDisconnect;
        if (isAudioSink(device)) {
            // Nothing is using the speaker now; let the audio stack go.
            afterDisconnect = [this, path] {
                audioHold()->release();
                setBusy(path, QString());
            };
        }
        deviceCall(path, QStringLiteral("Disconnect"),
                   QStringLiteral("disconnecting"), kDisconnectTimeoutMs,
                   QStringLiteral("disconnect-failed"), afterDisconnect);
    } else if (device.paired) {
        connectDevice(path);
    } else {
        pairDevice(path);
    }
}

void BluetoothModel::deviceCall(const QString &path, const QString &method,
                                const QString &busy, int timeoutMs,
                                const QString &failure,
                                std::function<void()> onSuccess,
                                std::function<void()> onFailure, int retries)
{
    setBusy(path, busy);
    QDBusMessage message = QDBusMessage::createMethodCall(
        kService, path, kDevice, method);
    message.setAutoStartService(false);
    const quint64 generation = m_generation;
    auto *watcher = new QDBusPendingCallWatcher(
        m_bus.asyncCall(message, timeoutMs), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this,
            [this, watcher, generation, path, method, busy, timeoutMs, failure,
             onSuccess, onFailure, retries](QDBusPendingCallWatcher *) {
        QDBusPendingReply<> reply = *watcher;
        watcher->deleteLater();
        if (generation != m_generation)
            return;
        const QString error = reply.isError() ? reply.error().name()
                                              : QString();
        const bool ok = error.isEmpty()
            || error == QLatin1String("org.bluez.Error.AlreadyConnected")
            || error == QLatin1String("org.bluez.Error.AlreadyExists");
        if (!ok && retries > 0) {
            QTimer::singleShot(m_connectRetryMs, this,
                               [=] {
                if (generation == m_generation) {
                    deviceCall(path, method, busy, timeoutMs, failure,
                               onSuccess, onFailure, retries - 1);
                }
            });
            return;
        }
        if (!ok) {
            setBusy(path, QString());
            setLastError(failure);
            if (onFailure)
                onFailure();
            return;
        }
        if (onSuccess)
            onSuccess();
        else
            setBusy(path, QString());
    });
}

void BluetoothModel::pairDevice(const QString &path)
{
    deviceCall(path, QStringLiteral("Pair"), QStringLiteral("pairing"),
               kPairTimeoutMs, QStringLiteral("pair-failed"), [this, path] {
        // A trusted device reconnects on its own next time.
        QDBusMessage trust = QDBusMessage::createMethodCall(
            kService, path, kProperties, QStringLiteral("Set"));
        trust.setAutoStartService(false);
        trust << kDevice << QStringLiteral("Trusted")
              << QVariant::fromValue(QDBusVariant(true));
        m_bus.asyncCall(trust, kQueryTimeoutMs);
        connectDevice(path);
    });
}

void BluetoothModel::connectDevice(const QString &path)
{
    const QString failure = QStringLiteral("connect-failed");
    const auto it = m_devices.constFind(path);
    if (it == m_devices.constEnd() || !isAudioSink(it.value())) {
        deviceCall(path, QStringLiteral("Connect"),
                   QStringLiteral("connecting"), kConnectTimeoutMs, failure,
                   nullptr);
        return;
    }

    // A2DP needs PulseAudio, which is off unless something asked for audio.
    setBusy(path, QStringLiteral("connecting"));
    const quint64 generation = m_generation;
    audioHold()->acquire(this, [this, path, failure, generation](bool) {
        if (generation != m_generation)
            return;
        // Without powerd or PulseAudio the attempt is still worth making:
        // the audio stack may be running on its own.
        deviceCall(path, QStringLiteral("Connect"),
                   QStringLiteral("connecting"), kConnectTimeoutMs, failure,
                   [this, path] { setBusy(path, QString()); },
                   [this] { audioHold()->release(); }, kAudioConnectRetries);
    });
}
