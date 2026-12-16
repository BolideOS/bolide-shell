#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusVariant>
#include <QDBusVirtualObject>
#include <QSignalSpy>
#include <QVariantMap>
#include <QtTest>

#include <functional>

#include "radiocontrol.h"

namespace {

constexpr quint32 kMaster = 1u << 0;
constexpr quint32 kWlan = 1u << 2;
constexpr quint32 kBluetooth = 1u << 3;

// Scriptable stand-in for powerd / connman / bluez.
class FakeBackend : public RadioBackend
{
public:
    struct Change {
        quint32 states;
        quint32 mask;
    };

    void queryStates(StatesDone done) override
    {
        ++queries;
        done(queryOk, states);
    }

    void changeStates(quint32 newStates, quint32 mask,
                      ChangeDone done) override
    {
        changes.append({newStates, mask});
        if (holdChanges) {
            heldChange = done;
            return;
        }
        if (changeOk)
            states = (states & ~mask) | (newStates & mask);
        done(changeOk, changeOk ? QString() : QStringLiteral("denied"));
    }

    void ensurePowered(const QString &radio, PoweredDone done) override
    {
        ensureRadios.append(radio);
        if (holdEnsure) {
            heldEnsure = done;
            return;
        }
        done(ensureCalls() > failEnsureCount);
    }

    bool serviceAvailable(const QString &) const override
    {
        return available;
    }

    int ensureCalls() const { return ensureRadios.size(); }

    quint32 states = 0;
    bool queryOk = true;
    bool changeOk = true;
    bool available = true;
    bool holdChanges = false;
    bool holdEnsure = false;
    int failEnsureCount = 0;
    int queries = 0;
    QList<Change> changes;
    QStringList ensureRadios;
    ChangeDone heldChange;
    PoweredDone heldEnsure;
};

// One object path answered by a callback; enough to fake a bus service.
class FakeEndpoint : public QDBusVirtualObject
{
public:
    using Handler = std::function<void(const QDBusMessage &,
                                       const QDBusConnection &)>;

    QString introspect(const QString &) const override { return QString(); }

    bool handleMessage(const QDBusMessage &message,
                       const QDBusConnection &connection) override
    {
        handler(message, connection);
        return true;
    }

    Handler handler;
};

} // namespace

class TestRadioControl : public QObject
{
    Q_OBJECT

private slots:
    void init();
    void cleanup();

    void turningOnRequestsTheRadioAndWaitsForThePoweredStack();
    void blueToothUsesItsOwnBit();
    void turningOffReleasesTheRequestAndStopsRetries();
    void refusedEnableRevertsAndReportsFailure();
    void unreachableStackIsRetriedUntilPowered();
    void stackThatNeverStartsIsReleasedAtTheDeadline();
    void startWaitsForTheServiceToAppear();
    void losingTheServiceRestartsTheStartWindow();
    void remoteStateChangesAreFollowed();
    void remoteStateIsIgnoredWhileOwnRequestIsInFlight();
    void initialStateIsReadWhenTheRadioIsSet();
    void inertWithoutAKnownRadio();

    void busEnableReachesPowerdAndConnman();
    void busBluetoothSetsTheAdapterPowered();
    void busDisableReleasesThePowerdRequest();
    void busRefusalWhenPowerdIsMissing();
    void busFollowsAnotherClientsRequest();

    void airplaneStartsFromThePowerdMasterBit();
    void airplaneToggleSendsOnlyTheMasterBit();
    void airplaneFollowsAnotherClient();
    void airplaneRefusalRestoresTheRealState();
private:
    void startBus();

    FakeBackend *m_fake = nullptr;
    RadioControl *m_control = nullptr;

    QDBusConnection m_peer = QDBusConnection(QString());
    FakeEndpoint m_mce;
    FakeEndpoint m_connman;
    FakeEndpoint m_bluez;
    quint32 m_busStates = 0;
    bool m_connmanPowered = false;
    bool m_bluezPowered = false;
    QStringList m_busLog;
};

void TestRadioControl::init()
{
    m_fake = new FakeBackend();
    m_control = new RadioControl(m_fake);
    m_control->setTiming(RadioControl::StartDeadlineMs, 5);
    m_control->setRadio(QStringLiteral("wifi"));
}

void TestRadioControl::cleanup()
{
    delete m_control;
    m_control = nullptr;
    m_fake = nullptr;
    if (m_peer.isConnected()) {
        m_peer.unregisterService(QStringLiteral("com.nokia.mce"));
        m_peer.unregisterService(QStringLiteral("net.connman"));
        m_peer.unregisterService(QStringLiteral("org.bluez"));
        m_peer = QDBusConnection(QString());
        QDBusConnection::disconnectFromBus(QStringLiteral("fake-radio-stack"));
    }
}

void TestRadioControl::turningOnRequestsTheRadioAndWaitsForThePoweredStack()
{
    m_fake->holdEnsure = true;
    QSignalSpy requested(m_control, &RadioControl::requestedChanged);
    QSignalSpy starting(m_control, &RadioControl::startingChanged);

    m_control->setRequested(true);

    QVERIFY(m_control->requested());
    QVERIFY(m_control->starting());
    QCOMPARE(requested.count(), 1);
    QCOMPARE(m_fake->changes.size(), 1);
    QCOMPARE(m_fake->changes.at(0).states, kWlan);
    QCOMPARE(m_fake->changes.at(0).mask, kWlan);
    QCOMPARE(m_fake->ensureRadios, QStringList{QStringLiteral("wifi")});

    m_fake->heldEnsure(true);

    QVERIFY(m_control->requested());
    QVERIFY(!m_control->starting());
    QCOMPARE(starting.count(), 2);
}

void TestRadioControl::blueToothUsesItsOwnBit()
{
    m_control->setRadio(QStringLiteral("bluetooth"));
    m_control->setRequested(true);

    QCOMPARE(m_fake->changes.at(0).states, kBluetooth);
    QCOMPARE(m_fake->changes.at(0).mask, kBluetooth);
    QCOMPARE(m_fake->ensureRadios, QStringList{QStringLiteral("bluetooth")});

    m_control->setRequested(false);
    QCOMPARE(m_fake->changes.at(1).states, 0u);
    QCOMPARE(m_fake->changes.at(1).mask, kBluetooth);
}

void TestRadioControl::turningOffReleasesTheRequestAndStopsRetries()
{
    m_fake->failEnsureCount = 1000;
    m_control->setRequested(true);
    QTRY_VERIFY(m_fake->ensureCalls() >= 2);

    m_control->setRequested(false);
    QVERIFY(!m_control->requested());
    QVERIFY(!m_control->starting());
    QCOMPARE(m_fake->changes.size(), 2);
    QCOMPARE(m_fake->changes.at(1).states, 0u);
    QCOMPARE(m_fake->changes.at(1).mask, kWlan);

    const int calls = m_fake->ensureCalls();
    QTest::qWait(60);
    QCOMPARE(m_fake->ensureCalls(), calls);
}

void TestRadioControl::refusedEnableRevertsAndReportsFailure()
{
    m_fake->changeOk = false;
    QSignalSpy failed(m_control, &RadioControl::failed);

    m_control->setRequested(true);

    QVERIFY(!m_control->requested());
    QVERIFY(!m_control->starting());
    QCOMPARE(failed.count(), 1);
    QCOMPARE(m_control->lastError(), QStringLiteral("denied"));
}

void TestRadioControl::unreachableStackIsRetriedUntilPowered()
{
    m_fake->failEnsureCount = 3;
    m_control->setRequested(true);

    QTRY_VERIFY(!m_control->starting());
    QCOMPARE(m_fake->ensureCalls(), 4);
    QVERIFY(m_control->requested());

    // Confirmed: nothing keeps polling.
    QTest::qWait(60);
    QCOMPARE(m_fake->ensureCalls(), 4);
}

void TestRadioControl::stackThatNeverStartsIsReleasedAtTheDeadline()
{
    m_control->setTiming(80, 5);
    m_fake->failEnsureCount = 100000;
    QSignalSpy failed(m_control, &RadioControl::failed);

    m_control->setRequested(true);
    QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 1, 2000);

    QVERIFY(!m_control->requested());
    QCOMPARE(failed.at(0).at(0).toString(),
             QStringLiteral("radio did not start"));
    QCOMPARE(m_fake->changes.size(), 2);
    QCOMPARE(m_fake->changes.at(1).states, 0u);
    QCOMPARE(m_fake->changes.at(1).mask, kWlan);

    const int calls = m_fake->ensureCalls();
    QTest::qWait(60);
    QCOMPARE(m_fake->ensureCalls(), calls);
}

void TestRadioControl::startWaitsForTheServiceToAppear()
{
    m_fake->available = false;
    m_control->setRadio(QStringLiteral("bluetooth"));
    m_control->setRadio(QStringLiteral("wifi"));
    QVERIFY(!m_control->serviceAvailable());

    m_control->setRequested(true);
    QVERIFY(m_control->starting());
    QCOMPARE(m_fake->ensureCalls(), 0);

    m_fake->available = true;
    emit m_fake->serviceChanged(QStringLiteral("bluetooth"), true);
    QCOMPARE(m_fake->ensureCalls(), 0);

    emit m_fake->serviceChanged(QStringLiteral("wifi"), true);
    QVERIFY(m_control->serviceAvailable());
    QVERIFY(!m_control->starting());
    QCOMPARE(m_fake->ensureCalls(), 1);
}

void TestRadioControl::losingTheServiceRestartsTheStartWindow()
{
    m_control->setRequested(true);
    QVERIFY(!m_control->starting());

    emit m_fake->serviceChanged(QStringLiteral("wifi"), false);
    QVERIFY(m_control->requested());
    QVERIFY(m_control->starting());
    QVERIFY(!m_control->serviceAvailable());

    const int calls = m_fake->ensureCalls();
    emit m_fake->serviceChanged(QStringLiteral("wifi"), true);
    QCOMPARE(m_fake->ensureCalls(), calls + 1);
    QVERIFY(!m_control->starting());
}

void TestRadioControl::remoteStateChangesAreFollowed()
{
    emit m_fake->statesChanged(kWlan | kBluetooth);
    QVERIFY(m_control->requested());
    QVERIFY(!m_control->starting());

    emit m_fake->statesChanged(kBluetooth);
    QVERIFY(!m_control->requested());
    // Following a remote change never sends a request back.
    QVERIFY(m_fake->changes.isEmpty());
}

void TestRadioControl::remoteStateIsIgnoredWhileOwnRequestIsInFlight()
{
    m_fake->holdChanges = true;
    m_control->setRequested(true);

    emit m_fake->statesChanged(0);
    QVERIFY(m_control->requested());

    m_fake->heldChange(true, QString());
    emit m_fake->statesChanged(0);
    QVERIFY(!m_control->requested());
}

void TestRadioControl::initialStateIsReadWhenTheRadioIsSet()
{
    auto *fake = new FakeBackend();
    fake->states = kWlan;
    RadioControl control(fake);
    control.setRadio(QStringLiteral("wifi"));

    QVERIFY(control.requested());
    QCOMPARE(fake->queries, 1);
}

void TestRadioControl::inertWithoutAKnownRadio()
{
    auto *fake = new FakeBackend();
    RadioControl control(fake);
    control.setRadio(QStringLiteral("nfc"));
    control.setRequested(true);

    QVERIFY(!control.requested());
    QVERIFY(fake->changes.isEmpty());
    QCOMPARE(fake->ensureCalls(), 0);
}

void TestRadioControl::startBus()
{
    m_busStates = 0;
    m_connmanPowered = false;
    m_bluezPowered = false;
    m_busLog.clear();
    m_peer = QDBusConnection::connectToBus(QDBusConnection::SessionBus,
                                           QStringLiteral("fake-radio-stack"));
    QVERIFY(m_peer.isConnected());

    m_mce.handler = [this](const QDBusMessage &message,
                           const QDBusConnection &bus) {
        if (message.member() == QLatin1String("get_radio_states")) {
            bus.send(message.createReply(QVariant::fromValue(uint(m_busStates))));
        } else if (message.member() == QLatin1String("req_radio_states_change")) {
            const quint32 states = message.arguments().at(0).toUInt();
            const quint32 mask = message.arguments().at(1).toUInt();
            m_busStates = (m_busStates & ~mask) | (states & mask);
            m_busLog << QStringLiteral("mce:%1:%2").arg(states).arg(mask);
            bus.send(message.createReply());
            QDBusMessage ind = QDBusMessage::createSignal(
                QStringLiteral("/com/nokia/mce/signal"),
                QStringLiteral("com.nokia.mce.signal"),
                QStringLiteral("radio_states_ind"));
            ind << QVariant::fromValue(uint(m_busStates));
            bus.send(ind);
        }
    };
    m_connman.handler = [this](const QDBusMessage &message,
                               const QDBusConnection &bus) {
        if (message.member() == QLatin1String("GetProperties")) {
            QVariantMap properties;
            properties.insert(QStringLiteral("Powered"), m_connmanPowered);
            bus.send(message.createReply(QVariant::fromValue(properties)));
        } else if (message.member() == QLatin1String("SetProperty")) {
            m_connmanPowered =
                message.arguments().at(1).value<QDBusVariant>().variant().toBool();
            m_busLog << QStringLiteral("connman:powered");
            bus.send(message.createReply());
        }
    };
    m_bluez.handler = [this](const QDBusMessage &message,
                             const QDBusConnection &bus) {
        if (message.member() == QLatin1String("Get")) {
            bus.send(message.createReply(
                QVariant::fromValue(QDBusVariant(m_bluezPowered))));
        } else if (message.member() == QLatin1String("Set")) {
            m_bluezPowered =
                message.arguments().at(2).value<QDBusVariant>().variant().toBool();
            m_busLog << QStringLiteral("bluez:powered");
            bus.send(message.createReply());
        }
    };
    QVERIFY(m_peer.registerVirtualObject(
        QStringLiteral("/com/nokia/mce/request"), &m_mce,
        QDBusConnection::SingleNode));
    QVERIFY(m_peer.registerVirtualObject(
        QStringLiteral("/net/connman/technology/wifi"), &m_connman,
        QDBusConnection::SingleNode));
    QVERIFY(m_peer.registerVirtualObject(
        QStringLiteral("/org/bluez/hci0"), &m_bluez,
        QDBusConnection::SingleNode));
}

void TestRadioControl::busEnableReachesPowerdAndConnman()
{
    startBus();
    QVERIFY(m_peer.registerService(QStringLiteral("com.nokia.mce")));
    delete m_control;
    m_control = new RadioControl(
        new PowerdRadioBackend(QDBusConnection::sessionBus()));
    m_control->setTiming(RadioControl::StartDeadlineMs, 20);
    m_control->setRadio(QStringLiteral("wifi"));

    // powerd starts the subsystem, but connman has not registered yet.
    m_control->setRequested(true);
    QTRY_COMPARE(m_busStates, kWlan);
    QVERIFY(m_control->starting());
    QVERIFY(!m_control->serviceAvailable());

    QVERIFY(m_peer.registerService(QStringLiteral("net.connman")));
    QTRY_VERIFY(!m_control->starting());
    QVERIFY(m_control->serviceAvailable());
    QVERIFY(m_connmanPowered);
    QVERIFY(m_control->requested());
}

void TestRadioControl::busBluetoothSetsTheAdapterPowered()
{
    startBus();
    QVERIFY(m_peer.registerService(QStringLiteral("com.nokia.mce")));
    QVERIFY(m_peer.registerService(QStringLiteral("org.bluez")));
    delete m_control;
    m_control = new RadioControl(
        new PowerdRadioBackend(QDBusConnection::sessionBus()));
    m_control->setTiming(RadioControl::StartDeadlineMs, 20);
    m_control->setRadio(QStringLiteral("bluetooth"));
    QTRY_VERIFY(m_control->serviceAvailable());

    m_control->setRequested(true);

    QTRY_VERIFY(!m_control->starting());
    QCOMPARE(m_busStates, kBluetooth);
    QVERIFY(m_bluezPowered);
}

void TestRadioControl::busDisableReleasesThePowerdRequest()
{
    startBus();
    QVERIFY(m_peer.registerService(QStringLiteral("com.nokia.mce")));
    QVERIFY(m_peer.registerService(QStringLiteral("net.connman")));
    delete m_control;
    m_control = new RadioControl(
        new PowerdRadioBackend(QDBusConnection::sessionBus()));
    m_control->setRadio(QStringLiteral("wifi"));
    QTRY_VERIFY(m_control->serviceAvailable());

    m_control->setRequested(true);
    QTRY_VERIFY(!m_control->starting());
    QCOMPARE(m_busStates, kWlan);

    m_control->setRequested(false);
    QTRY_COMPARE(m_busStates, 0u);
    QVERIFY(!m_control->requested());
}

void TestRadioControl::busRefusalWhenPowerdIsMissing()
{
    delete m_control;
    m_control = new RadioControl(
        new PowerdRadioBackend(QDBusConnection::sessionBus()));
    m_control->setRadio(QStringLiteral("wifi"));
    QSignalSpy failed(m_control, &RadioControl::failed);

    m_control->setRequested(true);

    QTRY_COMPARE(failed.count(), 1);
    QVERIFY(!m_control->requested());
    QVERIFY(!m_control->lastError().isEmpty());
}

void TestRadioControl::busFollowsAnotherClientsRequest()
{
    startBus();
    QVERIFY(m_peer.registerService(QStringLiteral("com.nokia.mce")));
    delete m_control;
    m_control = new RadioControl(
        new PowerdRadioBackend(QDBusConnection::sessionBus()));
    m_control->setRadio(QStringLiteral("wifi"));
    QVERIFY(!m_control->requested());

    QDBusMessage ind = QDBusMessage::createSignal(
        QStringLiteral("/com/nokia/mce/signal"),
        QStringLiteral("com.nokia.mce.signal"),
        QStringLiteral("radio_states_ind"));
    ind << QVariant::fromValue(uint(kWlan));
    QVERIFY(m_peer.send(ind));
    QTRY_VERIFY(m_control->requested());

    ind.setArguments({QVariant::fromValue(uint(0))});
    QVERIFY(m_peer.send(ind));
    QTRY_VERIFY(!m_control->requested());
}

void TestRadioControl::airplaneStartsFromThePowerdMasterBit()
{
    auto *allowed = new FakeBackend();
    allowed->states = kMaster;
    AirplaneControl radiosOn(allowed);
    QVERIFY(!radiosOn.active());

    auto *killed = new FakeBackend();
    killed->states = kWlan;
    AirplaneControl radiosOff(killed);
    QVERIFY(radiosOff.active());
}

void TestRadioControl::airplaneToggleSendsOnlyTheMasterBit()
{
    auto *fake = new FakeBackend();
    fake->states = kMaster | kWlan;
    AirplaneControl control(fake);
    QSignalSpy changed(&control, &AirplaneControl::activeChanged);

    control.toggle();
    QVERIFY(control.active());
    QCOMPARE(changed.count(), 1);
    QCOMPARE(fake->changes.size(), 1);
    QCOMPARE(fake->changes.last().mask, quint32(kMaster));
    QCOMPARE(fake->changes.last().states, quint32(0));
    QCOMPARE(fake->ensureCalls(), 0);

    control.toggle();
    QVERIFY(!control.active());
    QCOMPARE(fake->changes.last().mask, quint32(kMaster));
    QCOMPARE(fake->changes.last().states, quint32(kMaster));
}

void TestRadioControl::airplaneFollowsAnotherClient()
{
    auto *fake = new FakeBackend();
    fake->states = kMaster;
    AirplaneControl control(fake);
    QVERIFY(!control.active());

    emit fake->statesChanged(0);
    QVERIFY(control.active());
    emit fake->statesChanged(kMaster);
    QVERIFY(!control.active());
}

void TestRadioControl::airplaneRefusalRestoresTheRealState()
{
    auto *fake = new FakeBackend();
    fake->states = kMaster;
    fake->changeOk = false;
    AirplaneControl control(fake);
    QSignalSpy failed(&control, &AirplaneControl::failed);

    control.setActive(true);
    QCOMPARE(failed.count(), 1);
    QVERIFY(!control.active());
    QVERIFY(!control.lastError().isEmpty());
}

QTEST_MAIN(TestRadioControl)
#include "tst_radiocontrol.moc"
