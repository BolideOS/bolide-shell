// BluetoothModel follows BlueZ without ever blocking the GUI thread or
// starting bluetoothd, scans only while asked to, and drives pair / connect /
// disconnect. BlueZ is a fake org.bluez on a private session bus.

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusVariant>
#include <QDBusVirtualObject>
#include <QElapsedTimer>
#include <QSignalSpy>
#include <QtTest>

#include <memory>

#include "bluetoothaudiohold.h"
#include "bluetoothmodel.h"
#include "powerdaudiolease.h"

namespace {

const QString kAdapterPath = QStringLiteral("/org/bluez/hci0");
const QString kAdapterIface = QStringLiteral("org.bluez.Adapter1");
const QString kDeviceIface = QStringLiteral("org.bluez.Device1");
const char *kService = "org.bluez";
const QString kPulseService = QStringLiteral("org.PulseAudio1");
const QString kA2dpSink =
    QStringLiteral("0000110b-0000-1000-8000-00805f9b34fb");

// powerd's audio lease API: grants every lease unless told to refuse.
class FakePowerd : public AudioLeaseTransport
{
public:
    void call(const QString &method, const QVariantList &,
              Done done) override
    {
        methods << method;
        if (!done)
            return;
        if (deny)
            done(QString(), true);
        else if (method.startsWith(QLatin1String("Renew"))
                 && !renewRefusal.isEmpty())
            done(QStringLiteral("{\"ok\":false,\"reason\":\"%1\"}")
                     .arg(renewRefusal),
                 false);
        else
            done(QStringLiteral(
                     "{\"ok\":true,\"leaseId\":\"lease-1\",\"ttlMs\":%1}")
                     .arg(ttlMs),
                 false);
    }

    QStringList methods;
    bool deny = false;
    // Renewals are refused with this reason, as powerd does for a lease it
    // reclaimed or forgot. A short TTL makes the renewal come quickly.
    QString renewRefusal;
    int ttlMs = 60000;
};

QString devicePath(const QString &id)
{
    return kAdapterPath + QStringLiteral("/dev_") + id;
}

class FakeBluez : public QDBusVirtualObject
{
public:
    explicit FakeBluez(const QDBusConnection &bus) : m_bus(bus) {}

    QString introspect(const QString &) const override { return QString(); }

    bool handleMessage(const QDBusMessage &message,
                       const QDBusConnection &) override
    {
        const QString member = message.member();
        const QString subject = message.path().section('/', -1);
        if (member == QLatin1String("Set"))
            calls << message.arguments().at(1).toString() + ':' + subject;
        else if (message.path() == kAdapterPath
                 || message.path() == QLatin1String("/"))
            calls << member;
        else
            calls << member + ':' + subject;

        if (hold.contains(member)) {
            held << message;
            return true;
        }
        complete(message);
        return true;
    }

    void addAdapter(bool powered)
    {
        objects[kAdapterPath][kAdapterIface] = {
            {QStringLiteral("Powered"), powered},
            {QStringLiteral("Discovering"), false},
        };
    }

    QVariantMap deviceProperties(const QString &id, const QString &name,
                                 bool paired, bool connected) const
    {
        QVariantMap properties{
            {QStringLiteral("Address"), QStringLiteral("00:00:00:00:00:") + id},
            {QStringLiteral("Alias"),
             name.isEmpty() ? QStringLiteral("00-") + id : name},
            {QStringLiteral("Paired"), paired},
            {QStringLiteral("Connected"), connected},
        };
        if (!name.isEmpty())
            properties.insert(QStringLiteral("Name"), name);
        return properties;
    }

    void addDevice(const QString &id, const QString &name, bool paired,
                   bool connected)
    {
        objects[devicePath(id)][kDeviceIface] =
            deviceProperties(id, name, paired, connected);
    }

    void announceDevice(const QString &id, const QString &name, bool paired,
                        bool connected)
    {
        addDevice(id, name, paired, connected);
        QDBusMessage signal = QDBusMessage::createSignal(
            QStringLiteral("/"),
            QStringLiteral("org.freedesktop.DBus.ObjectManager"),
            QStringLiteral("InterfacesAdded"));
        signal << QVariant::fromValue(QDBusObjectPath(devicePath(id)))
               << QVariant::fromValue(objects.value(devicePath(id)));
        m_bus.send(signal);
    }

    void dropDevice(const QString &id)
    {
        objects.remove(devicePath(id));
        QDBusMessage signal = QDBusMessage::createSignal(
            QStringLiteral("/"),
            QStringLiteral("org.freedesktop.DBus.ObjectManager"),
            QStringLiteral("InterfacesRemoved"));
        signal << QVariant::fromValue(QDBusObjectPath(devicePath(id)))
               << QStringList{kDeviceIface};
        m_bus.send(signal);
    }

    void change(const QString &path, const QString &iface,
                const QVariantMap &changed)
    {
        for (auto it = changed.constBegin(); it != changed.constEnd(); ++it)
            objects[path][iface][it.key()] = it.value();
        QDBusMessage signal = QDBusMessage::createSignal(
            path, QStringLiteral("org.freedesktop.DBus.Properties"),
            QStringLiteral("PropertiesChanged"));
        signal << iface << changed << QStringList();
        m_bus.send(signal);
    }

    void changeDevice(const QString &id, const QVariantMap &changed)
    {
        change(devicePath(id), kDeviceIface, changed);
    }

    void changeAdapter(const QVariantMap &changed)
    {
        change(kAdapterPath, kAdapterIface, changed);
    }

    void releaseHeld()
    {
        hold.clear();
        const QList<QDBusMessage> pending = held;
        held.clear();
        for (const QDBusMessage &message : pending)
            complete(message);
    }

    int count(const QString &call) const { return calls.count(call); }

    QStringList calls;
    QSet<QString> hold;
    QMap<QString, QString> fail;
    QMap<QString, BluezInterfaces> objects;
    QList<QDBusMessage> held;

private:
    void complete(const QDBusMessage &message)
    {
        const QString member = message.member();
        const QString path = message.path();
        if (fail.contains(member)) {
            m_bus.send(message.createErrorReply(fail.value(member),
                                                QStringLiteral("fake")));
            return;
        }
        if (member == QLatin1String("GetManagedObjects")) {
            BluezObjects reply;
            for (auto it = objects.constBegin(); it != objects.constEnd();
                 ++it)
                reply.insert(QDBusObjectPath(it.key()), it.value());
            m_bus.send(message.createReply(QVariant::fromValue(reply)));
            return;
        }
        m_bus.send(message.createReply());
        if (member == QLatin1String("StartDiscovery"))
            changeAdapter({{QStringLiteral("Discovering"), true}});
        else if (member == QLatin1String("StopDiscovery"))
            changeAdapter({{QStringLiteral("Discovering"), false}});
        else if (member == QLatin1String("Pair"))
            change(path, kDeviceIface, {{QStringLiteral("Paired"), true}});
        else if (member == QLatin1String("Connect"))
            change(path, kDeviceIface, {{QStringLiteral("Connected"), true}});
        else if (member == QLatin1String("Disconnect"))
            change(path, kDeviceIface, {{QStringLiteral("Connected"), false}});
    }

    QDBusConnection m_bus;
};

QStringList names(const BluetoothModel &model)
{
    QStringList list;
    for (int row = 0; row < model.rowCount(); ++row)
        list << model.data(model.index(row, 0), BluetoothModel::NameRole)
                    .toString();
    return list;
}

QString status(const BluetoothModel &model, int row)
{
    return model.data(model.index(row, 0), BluetoothModel::StatusRole)
        .toString();
}

QDBusConnection clientBus() { return QDBusConnection::sessionBus(); }

} // namespace

class TstBluetoothModel : public QObject
{
    Q_OBJECT

private:
    void publish()
    {
        QVERIFY(m_peer.registerService(kService));
    }

    void withdraw() { m_peer.unregisterService(kService); }

    // A paired A2DP speaker; PulseAudio and powerd are the test's to fake.
    void addSpeaker(bool connected = false)
    {
        m_fake->addAdapter(true);
        m_fake->addDevice(QStringLiteral("A"), QStringLiteral("Speaker"), true,
                          connected);
        m_fake->objects[devicePath(QStringLiteral("A"))][kDeviceIface]
                       [QStringLiteral("UUIDs")] = QStringList{kA2dpSink};
    }

    bool leaseReleased(const FakePowerd *powerd) const
    {
        return powerd->methods.contains(QStringLiteral("ReleaseAudioLease"));
    }

    // Calls that reached BlueZ, without the initial object listing.
    QStringList calls() const
    {
        QStringList list = m_fake->calls;
        list.removeAll(QStringLiteral("GetManagedObjects"));
        return list;
    }

    QDBusConnection m_peer = QDBusConnection(QString());
    std::unique_ptr<FakeBluez> m_fake;

private slots:
    void initTestCase()
    {
        qDBusRegisterMetaType<BluezInterfaces>();
        qDBusRegisterMetaType<BluezObjects>();
        m_peer = QDBusConnection::connectToBus(QDBusConnection::SessionBus,
                                               QStringLiteral("fake-bluez"));
    }

    void init()
    {
        m_fake.reset(new FakeBluez(m_peer));
        QVERIFY(m_peer.registerVirtualObject(QStringLiteral("/"),
                                             m_fake.get(),
                                             QDBusConnection::SubPath));
    }

    void cleanup()
    {
        withdraw();
        m_peer.unregisterService(kPulseService);
        m_peer.unregisterObject(QStringLiteral("/"));
        m_fake.reset();
    }

    void idleWithoutBluezAndNeverStartsIt()
    {
        BluetoothModel model(clientBus());
        model.setScanning(true);
        QTest::qWait(100);
        QVERIFY(!model.available());
        QVERIFY(!model.powered());
        QVERIFY(!model.connected());
        QCOMPARE(model.rowCount(), 0);
        model.activate(0);
        model.rescan();
        QTest::qWait(100);
        QVERIFY(!QDBusConnection::sessionBus().interface()->isServiceRegistered(
            kService));
    }

    void listsDevicesConnectedFirstThenPairedThenByName()
    {
        m_fake->addAdapter(true);
        m_fake->addDevice(QStringLiteral("A"), QStringLiteral("Zed"), true,
                          false);
        m_fake->addDevice(QStringLiteral("B"), QStringLiteral("Beta"), true,
                          true);
        // BlueZ hears every advertiser; the nameless ones are noise.
        m_fake->addDevice(QStringLiteral("C"), QString(), false, false);
        m_fake->addDevice(QStringLiteral("D"), QStringLiteral("alpha"), false,
                          false);
        m_fake->addDevice(QStringLiteral("E"), QStringLiteral("Charlie"), true,
                          false);
        publish();

        BluetoothModel model(clientBus());
        QTRY_VERIFY(model.available());
        QVERIFY(model.powered());
        QVERIFY(model.connected());
        QCOMPARE(names(model), (QStringList{QStringLiteral("Beta"),
                                            QStringLiteral("Charlie"),
                                            QStringLiteral("Zed"),
                                            QStringLiteral("alpha")}));
        QCOMPARE(status(model, 0), QStringLiteral("connected"));
        QCOMPARE(status(model, 1), QStringLiteral("paired"));
        QCOMPARE(status(model, 3), QStringLiteral("available"));
    }

    void followsBluezComingAndGoing()
    {
        BluetoothModel model(clientBus());
        QTest::qWait(100);
        QVERIFY(!model.available());

        m_fake->addAdapter(true);
        m_fake->addDevice(QStringLiteral("A"), QStringLiteral("Speaker"), true,
                          true);
        publish();
        QTRY_VERIFY(model.available());
        QTRY_COMPARE(model.rowCount(), 1);
        QVERIFY(model.powered());
        QVERIFY(model.connected());

        withdraw();
        QTRY_VERIFY(!model.available());
        QCOMPARE(model.rowCount(), 0);
        QVERIFY(!model.powered());
        QVERIFY(!model.connected());
    }

    void liveChangesUpdateRowsWithoutResettingTheList()
    {
        m_fake->addAdapter(true);
        m_fake->addDevice(QStringLiteral("A"), QStringLiteral("Zed"), true,
                          false);
        m_fake->addDevice(QStringLiteral("B"), QStringLiteral("Beta"), true,
                          false);
        publish();
        BluetoothModel model(clientBus());
        QTRY_COMPARE(model.rowCount(), 2);
        QSignalSpy resets(&model, &QAbstractItemModel::modelReset);
        QSignalSpy moves(&model, &QAbstractItemModel::rowsMoved);
        QVERIFY(!model.connected());

        m_fake->announceDevice(QStringLiteral("N"), QStringLiteral("Nova"),
                               false, false);
        QTRY_COMPARE(names(model), (QStringList{QStringLiteral("Beta"),
                                                QStringLiteral("Zed"),
                                                QStringLiteral("Nova")}));

        m_fake->changeDevice(QStringLiteral("A"),
                             {{QStringLiteral("Connected"), true}});
        QTRY_COMPARE(names(model), (QStringList{QStringLiteral("Zed"),
                                                QStringLiteral("Beta"),
                                                QStringLiteral("Nova")}));
        QVERIFY(model.connected());
        QCOMPARE(moves.count(), 1);

        m_fake->changeDevice(QStringLiteral("A"),
                             {{QStringLiteral("Connected"), false}});
        QTRY_VERIFY(!model.connected());
        QCOMPARE(names(model).first(), QStringLiteral("Beta"));

        // A nameless advertiser shows up once it has a name.
        m_fake->announceDevice(QStringLiteral("X"), QString(), false, false);
        QTest::qWait(100);
        QCOMPARE(model.rowCount(), 3);
        m_fake->changeDevice(QStringLiteral("X"),
                             {{QStringLiteral("Name"), QStringLiteral("Xray")},
                              {QStringLiteral("Alias"),
                               QStringLiteral("Xray")}});
        QTRY_COMPARE(model.rowCount(), 4);
        QVERIFY(names(model).contains(QStringLiteral("Xray")));

        m_fake->dropDevice(QStringLiteral("N"));
        QTRY_COMPARE(model.rowCount(), 3);
        QVERIFY(!names(model).contains(QStringLiteral("Nova")));
        QCOMPARE(resets.count(), 0);
    }

    void discoveryRunsOnlyWhileScanning()
    {
        m_fake->addAdapter(true);
        publish();
        BluetoothModel model(clientBus());
        QTRY_VERIFY(model.powered());
        QTest::qWait(100);
        QCOMPARE(m_fake->count(QStringLiteral("StartDiscovery")), 0);

        model.setScanning(true);
        QTRY_VERIFY(model.discovering());
        QCOMPARE(m_fake->count(QStringLiteral("StartDiscovery")), 1);

        model.setScanning(false);
        QTRY_VERIFY(!model.discovering());
        QCOMPARE(m_fake->count(QStringLiteral("StopDiscovery")), 1);
    }

    void scanStopsByItselfAndRescanRestartsIt()
    {
        m_fake->addAdapter(true);
        publish();
        BluetoothModel model(clientBus());
        QTRY_VERIFY(model.powered());
        model.setScanTimeout(100);

        model.setScanning(true);
        QTRY_VERIFY(model.discovering());
        QTRY_VERIFY(!model.discovering());
        QCOMPARE(m_fake->count(QStringLiteral("StopDiscovery")), 1);
        QTest::qWait(250);
        QCOMPARE(m_fake->count(QStringLiteral("StartDiscovery")), 1);
        QVERIFY(model.scanning());

        model.rescan();
        QTRY_VERIFY(model.discovering());
        QCOMPARE(m_fake->count(QStringLiteral("StartDiscovery")), 2);
    }

    void scanWaitsForThePowerAndStopsWhenTheModelGoesAway()
    {
        m_fake->addAdapter(false);
        publish();
        {
            BluetoothModel model(clientBus());
            QTRY_VERIFY(model.available());
            model.setScanning(true);
            QTest::qWait(100);
            QVERIFY(!model.powered());
            QCOMPARE(m_fake->count(QStringLiteral("StartDiscovery")), 0);

            m_fake->changeAdapter({{QStringLiteral("Powered"), true}});
            QTRY_VERIFY(model.powered());
            QTRY_VERIFY(model.discovering());
        }
        QTRY_COMPARE(m_fake->count(QStringLiteral("StopDiscovery")), 1);
    }

    void tappingAPairedDeviceStopsTheScanAndConnects()
    {
        m_fake->addAdapter(true);
        m_fake->addDevice(QStringLiteral("A"), QStringLiteral("Speaker"), true,
                          false);
        publish();
        BluetoothModel model(clientBus());
        QTRY_COMPARE(model.rowCount(), 1);
        model.setScanning(true);
        QTRY_VERIFY(model.discovering());

        m_fake->hold = {QStringLiteral("Connect")};
        model.activate(0);
        QCOMPARE(status(model, 0), QStringLiteral("connecting"));
        QTRY_VERIFY(m_fake->calls.contains(QStringLiteral("Connect:dev_A")));
        const int stopped = m_fake->calls.indexOf(
            QStringLiteral("StopDiscovery"));
        QVERIFY(stopped >= 0);
        QVERIFY(stopped < m_fake->calls.indexOf(
                              QStringLiteral("Connect:dev_A")));

        // A second tap while it is busy does nothing.
        model.activate(0);
        QTest::qWait(50);
        QCOMPARE(m_fake->count(QStringLiteral("Connect:dev_A")), 1);

        m_fake->releaseHeld();
        QTRY_VERIFY(model.connected());
        QTRY_COMPARE(status(model, 0), QStringLiteral("connected"));
        QVERIFY(model.lastError().isEmpty());
        QCOMPARE(m_fake->count(QStringLiteral("StartDiscovery")), 1);
    }

    void tappingAHeartRateStrapOnlyReportsIt()
    {
        const QString heartRate =
            QStringLiteral("0000180D-0000-1000-8000-00805F9B34FB");
        m_fake->addAdapter(true);
        m_fake->addDevice(QStringLiteral("A"), QStringLiteral("Strap"), false,
                          false);
        m_fake->addDevice(QStringLiteral("B"), QStringLiteral("Workout buds"),
                          false, false);
        const auto offer = [this](const char *id, const QStringList &uuids) {
            m_fake->objects[devicePath(QLatin1String(id))][kDeviceIface]
                           [QStringLiteral("UUIDs")] = uuids;
        };
        offer("A", {heartRate});
        offer("B", {heartRate, kA2dpSink});
        publish();
        BluetoothModel model(clientBus());
        QSignalSpy chosen(&model, &BluetoothModel::heartRateStrapChosen);
        QTRY_COMPARE(model.rowCount(), 2);
        const auto role = [&model](int row, int role) {
            return model.data(model.index(row), role);
        };
        QVERIFY(role(0, BluetoothModel::HeartRateStrapRole).toBool());
        // Earphones that measure heart rate are for listening.
        QVERIFY(!role(1, BluetoothModel::HeartRateStrapRole).toBool());
        model.setScanning(true);
        QTRY_VERIFY(model.discovering());

        model.activate(0);
        QCOMPARE(chosen.size(), 1);
        QCOMPARE(chosen.first().at(0),
                 role(0, BluetoothModel::AddressRole));
        QCOMPARE(chosen.first().at(1).toString(), QStringLiteral("Strap"));
        // powerd looks for it itself, so this scan makes way.
        QTRY_COMPARE(m_fake->count(QStringLiteral("StopDiscovery")), 1);
        QCOMPARE(m_fake->count(QStringLiteral("Pair:dev_A")), 0);
        QCOMPARE(m_fake->count(QStringLiteral("Connect:dev_A")), 0);

        model.activate(1);
        QTRY_VERIFY(m_fake->calls.contains(QStringLiteral("Pair:dev_B")));
        QCOMPARE(chosen.size(), 1);
    }

    void tappingANewDevicePairsTrustsAndConnects()
    {
        m_fake->addAdapter(true);
        m_fake->addDevice(QStringLiteral("A"), QStringLiteral("Phones"), false,
                          false);
        publish();
        BluetoothModel model(clientBus());
        QTRY_COMPARE(model.rowCount(), 1);

        m_fake->hold = {QStringLiteral("Pair")};
        model.activate(0);
        QCOMPARE(status(model, 0), QStringLiteral("pairing"));
        QTRY_VERIFY(m_fake->calls.contains(QStringLiteral("Pair:dev_A")));

        m_fake->releaseHeld();
        QTRY_VERIFY(model.connected());
        QCOMPARE(calls(),
                 (QStringList{QStringLiteral("Pair:dev_A"),
                              QStringLiteral("Trusted:dev_A"),
                              QStringLiteral("Connect:dev_A")}));
    }

    void tappingAConnectedDeviceDisconnectsIt()
    {
        m_fake->addAdapter(true);
        m_fake->addDevice(QStringLiteral("A"), QStringLiteral("Speaker"), true,
                          true);
        publish();
        BluetoothModel model(clientBus());
        QTRY_VERIFY(model.connected());

        model.activate(0);
        QCOMPARE(status(model, 0), QStringLiteral("disconnecting"));
        QTRY_VERIFY(!model.connected());
        QCOMPARE(calls(), (QStringList{QStringLiteral("Disconnect:dev_A")}));
        QCOMPARE(status(model, 0), QStringLiteral("paired"));
    }

    void failuresAreReportedByCodeAndClearedByTheNextTap()
    {
        m_fake->addAdapter(true);
        m_fake->addDevice(QStringLiteral("A"), QStringLiteral("New"), false,
                          false);
        m_fake->addDevice(QStringLiteral("B"), QStringLiteral("Old"), true,
                          false);
        m_fake->addDevice(QStringLiteral("C"), QStringLiteral("Live"), true,
                          true);
        publish();
        BluetoothModel model(clientBus());
        QTRY_COMPARE(model.rowCount(), 3);
        // Rows: Live (connected), Old (paired), New.

        m_fake->fail[QStringLiteral("Pair")] =
            QStringLiteral("org.bluez.Error.AuthenticationFailed");
        model.activate(2);
        QTRY_COMPARE(model.lastError(), QStringLiteral("pair-failed"));
        QCOMPARE(status(model, 2), QStringLiteral("available"));
        QVERIFY(!m_fake->calls.contains(QStringLiteral("Connect:dev_A")));

        m_fake->fail.clear();
        m_fake->fail[QStringLiteral("Connect")] =
            QStringLiteral("org.bluez.Error.Failed");
        model.activate(1);
        QVERIFY(model.lastError().isEmpty());
        QTRY_COMPARE(model.lastError(), QStringLiteral("connect-failed"));
        QCOMPARE(status(model, 1), QStringLiteral("paired"));

        m_fake->fail.clear();
        m_fake->fail[QStringLiteral("Disconnect")] =
            QStringLiteral("org.bluez.Error.Failed");
        model.activate(0);
        QTRY_COMPARE(model.lastError(), QStringLiteral("disconnect-failed"));
        QCOMPARE(status(model, 0), QStringLiteral("connected"));
    }

    void alreadyPairedOrConnectedCountsAsSuccess()
    {
        m_fake->addAdapter(true);
        m_fake->addDevice(QStringLiteral("A"), QStringLiteral("New"), false,
                          false);
        publish();
        BluetoothModel model(clientBus());
        QTRY_COMPARE(model.rowCount(), 1);

        m_fake->fail[QStringLiteral("Pair")] =
            QStringLiteral("org.bluez.Error.AlreadyExists");
        m_fake->fail[QStringLiteral("Connect")] =
            QStringLiteral("org.bluez.Error.AlreadyConnected");
        model.activate(0);
        QTRY_VERIFY(m_fake->calls.contains(QStringLiteral("Connect:dev_A")));
        QTest::qWait(100);
        QVERIFY(model.lastError().isEmpty());
        QCOMPARE(status(model, 0), QStringLiteral("available"));
        QCOMPARE(calls(),
                 (QStringList{QStringLiteral("Pair:dev_A"),
                              QStringLiteral("Trusted:dev_A"),
                              QStringLiteral("Connect:dev_A")}));
    }

    void aSlowBluezNeverBlocksTheEventLoop()
    {
        m_fake->addAdapter(true);
        m_fake->addDevice(QStringLiteral("A"), QStringLiteral("Speaker"), true,
                          false);
        m_fake->hold = {QStringLiteral("GetManagedObjects")};
        publish();

        QElapsedTimer elapsed;
        elapsed.start();
        BluetoothModel model(clientBus());
        QVERIFY2(elapsed.elapsed() < 500, "model construction blocked");

        int ticks = 0;
        QTimer ticker;
        connect(&ticker, &QTimer::timeout, [&ticks] { ++ticks; });
        ticker.start(10);
        QTest::qWait(300);
        QVERIFY(ticks > 10);
        QCOMPARE(model.rowCount(), 0);

        m_fake->releaseHeld();
        QTRY_COMPARE(model.rowCount(), 1);
        QVERIFY(model.available());
    }
    void aSpeakerWaitsForTheAudioStackBeforeItConnects()
    {
        addSpeaker();
        publish();
        auto *powerd = new FakePowerd;
        BluetoothAudioHold hold(powerd, clientBus());
        hold.setTimings(60000, 5000, 50);
        BluetoothModel model(clientBus());
        model.setAudioHold(&hold);
        QTRY_COMPARE(model.rowCount(), 1);

        model.activate(0);
        QCOMPARE(status(model, 0), QStringLiteral("connecting"));
        QTRY_VERIFY(powerd->methods.contains(
            QStringLiteral("AcquireAudioLease")));
        // PulseAudio is down, so BlueZ would refuse the A2DP profile.
        QTest::qWait(200);
        QVERIFY(!m_fake->calls.contains(QStringLiteral("Connect:dev_A")));
        QCOMPARE(status(model, 0), QStringLiteral("connecting"));

        QVERIFY(m_peer.registerService(kPulseService));
        QTRY_VERIFY(m_fake->calls.contains(QStringLiteral("Connect:dev_A")));
        QTRY_COMPARE(status(model, 0), QStringLiteral("connected"));
        QVERIFY(model.lastError().isEmpty());
        // The lease stays for the grace period so the speaker survives the
        // trip to the player.
        QVERIFY(!leaseReleased(powerd));
    }

    void aSpeakerConnectsAtOnceWhenAudioIsAlreadyUp()
    {
        addSpeaker();
        QVERIFY(m_peer.registerService(kPulseService));
        publish();
        auto *powerd = new FakePowerd;
        BluetoothAudioHold hold(powerd, clientBus());
        BluetoothModel model(clientBus());
        model.setAudioHold(&hold);
        QTRY_COMPARE(model.rowCount(), 1);

        model.activate(0);
        QTRY_COMPARE(status(model, 0), QStringLiteral("connected"));
    }

    void aRefusedSpeakerConnectIsRetriedThenGivesTheAudioStackBack()
    {
        addSpeaker();
        QVERIFY(m_peer.registerService(kPulseService));
        publish();
        auto *powerd = new FakePowerd;
        BluetoothAudioHold hold(powerd, clientBus());
        BluetoothModel model(clientBus());
        model.setAudioHold(&hold);
        model.setConnectRetryDelay(20);
        QTRY_COMPARE(model.rowCount(), 1);

        m_fake->fail = {{QStringLiteral("Connect"),
                         QStringLiteral("org.bluez.Error.Failed")}};
        model.activate(0);
        QTRY_COMPARE(model.lastError(), QStringLiteral("connect-failed"));
        QCOMPARE(m_fake->count(QStringLiteral("Connect:dev_A")), 3);
        QCOMPARE(status(model, 0), QStringLiteral("paired"));
        QVERIFY(leaseReleased(powerd));
    }

    void aSpeakerStillTriesToConnectWhenPowerdRefuses()
    {
        addSpeaker();
        publish();
        auto *powerd = new FakePowerd;
        powerd->deny = true;
        BluetoothAudioHold hold(powerd, clientBus());
        BluetoothModel model(clientBus());
        model.setAudioHold(&hold);
        QTRY_COMPARE(model.rowCount(), 1);

        model.activate(0);
        QTRY_COMPARE(status(model, 0), QStringLiteral("connected"));
    }

    void aDeviceWithoutA2dpNeverTouchesTheAudioStack()
    {
        m_fake->addAdapter(true);
        m_fake->addDevice(QStringLiteral("A"), QStringLiteral("Heart rate"),
                          true, false);
        publish();
        auto *powerd = new FakePowerd;
        BluetoothAudioHold hold(powerd, clientBus());
        BluetoothModel model(clientBus());
        model.setAudioHold(&hold);
        QTRY_COMPARE(model.rowCount(), 1);

        model.activate(0);
        QTRY_COMPARE(status(model, 0), QStringLiteral("connected"));
        QVERIFY(powerd->methods.isEmpty());
    }

    void disconnectingASpeakerGivesTheAudioStackBack()
    {
        addSpeaker();
        QVERIFY(m_peer.registerService(kPulseService));
        publish();
        auto *powerd = new FakePowerd;
        BluetoothAudioHold hold(powerd, clientBus());
        BluetoothModel model(clientBus());
        model.setAudioHold(&hold);
        QTRY_COMPARE(model.rowCount(), 1);
        model.activate(0);
        QTRY_COMPARE(status(model, 0), QStringLiteral("connected"));
        QVERIFY(!leaseReleased(powerd));

        model.activate(0);
        QTRY_COMPARE(status(model, 0), QStringLiteral("paired"));
        QVERIFY(leaseReleased(powerd));
    }

    void theHoldReleasesAfterTheGracePeriod()
    {
        QVERIFY(m_peer.registerService(kPulseService));
        auto *powerd = new FakePowerd;
        BluetoothAudioHold hold(powerd, clientBus());
        hold.setTimings(150, 5000, 50);
        QObject context;
        int ready = -1;
        hold.acquire(&context, [&ready](bool ok) { ready = ok; });
        QTRY_COMPARE(ready, 1);
        QVERIFY(hold.ready());
        QVERIFY(!leaseReleased(powerd));

        QTRY_VERIFY(leaseReleased(powerd));
        QVERIFY(!hold.ready());
    }

    void theHoldGivesUpWhenPulseAudioNeverAppears()
    {
        auto *powerd = new FakePowerd;
        BluetoothAudioHold hold(powerd, clientBus());
        hold.setTimings(60000, 100, 50);
        QObject context;
        int ready = -1;
        hold.acquire(&context, [&ready](bool ok) { ready = ok; });
        QTRY_COMPARE(ready, 0);
        QVERIFY(leaseReleased(powerd));
        QVERIFY(!hold.ready());
    }

    void aLeaseTakenBackAsIdleIsNotAskedForAgain()
    {
        QVERIFY(m_peer.registerService(kPulseService));
        auto *powerd = new FakePowerd;
        powerd->ttlMs = 500;
        BluetoothAudioHold hold(powerd, clientBus());
        QObject context;
        int ready = -1;
        hold.acquire(&context, [&ready](bool ok) { ready = ok; });
        QTRY_COMPARE(ready, 1);
        QVERIFY(hold.ready());

        powerd->renewRefusal = QStringLiteral("idle-revoked");
        QTRY_VERIFY_WITH_TIMEOUT(!hold.ready(), 3000);
        QTest::qWait(600);
        QCOMPARE(powerd->methods.count(QStringLiteral("AcquireAudioLease")), 1);
    }

    void aLeaseThatPowerdForgotIsNotReacquiredAndLeaked()
    {
        QVERIFY(m_peer.registerService(kPulseService));
        auto *powerd = new FakePowerd;
        powerd->ttlMs = 500;
        BluetoothAudioHold hold(powerd, clientBus());
        QObject context;
        int ready = -1;
        hold.acquire(&context, [&ready](bool ok) { ready = ok; });
        QTRY_COMPARE(ready, 1);

        // powerd restarted and knows nothing of the lease.
        powerd->renewRefusal = QStringLiteral("unknown-lease");
        QTRY_VERIFY_WITH_TIMEOUT(!hold.ready(), 3000);
        QTest::qWait(1200);
        QCOMPARE(powerd->methods.count(QStringLiteral("AcquireAudioLease")), 1);
        QCOMPARE(powerd->methods.count(QStringLiteral("RenewAudioLease")), 1);
    }

    void aGrantNobodyWaitsForIsGivenBack()
    {
        auto *powerd = new FakePowerd;
        BluetoothAudioHold hold(powerd, clientBus());
        QObject context;
        int ready = -1;
        hold.acquire(&context, [&ready](bool ok) { ready = ok; });
        QTRY_VERIFY(powerd->methods.contains(QStringLiteral("AcquireAudioLease")));
        // The waiter gives up while the grant is in flight.
        hold.release();
        QTRY_VERIFY(leaseReleased(powerd));
        QCOMPARE(ready, 0);
    }
};

QTEST_MAIN(TstBluetoothModel)
#include "tst_bluetoothmodel.moc"
