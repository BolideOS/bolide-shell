#include <QDBusConnection>
#include <QDBusError>
#include <QDBusServer>
#include <QElapsedTimer>
#include <QMutex>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QThread>
#include <QTimer>
#include <QtTest>

#include <atomic>
#include <memory>

#include "powerdaudiolease.h"
#include "volumecontrolcore.h"
#include "volumepreview.h"

// These tests drive the real implementation. The shell's VolumeControl is a
// forwarding shell around it, covered by tst_volumecontrolfacade.
using VolumeControl = VolumeControlCore;

// The host has no QtMultimedia: a counting stand-in for the preview sound.
static std::atomic<int> s_previewPlays{0};

VolumePreview::VolumePreview(QObject *owner) : m_owner(owner)
{
}

void VolumePreview::play()
{
    ++s_previewPlays;
}

namespace {

QString grant(const QString &leaseId, int ttlMs)
{
    return QStringLiteral(
        "{\"ok\":true,\"leaseId\":\"%1\",\"ttlMs\":%2,\"state\":\"running\","
        "\"reason\":\"\"}").arg(leaseId).arg(ttlMs);
}

// Records every powerd call and lets the test answer each one by hand.
class MockTransport : public AudioLeaseTransport
{
public:
    struct Pending {
        QString method;
        QVariantList args;
        Done done;
    };

    explicit MockTransport(QList<Pending> *log) : m_log(log) {}

    void call(const QString &method, const QVariantList &args,
              Done done) override
    {
        m_log->append({method, args, done});
    }

private:
    QList<Pending> *m_log;
};

using CallLog = QList<MockTransport::Pending>;

void answer(const CallLog &log, int index, const QString &json,
            bool failed = false)
{
    // The reply may add calls to the log, so never run it from inside it.
    const auto done = log.at(index).done;
    if (done)
        done(json, failed);
}

class FakeAudioStack;

class FakeMainVolume : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "com.Meego.MainVolume2")
    Q_PROPERTY(uint StepCount READ stepCount)
    Q_PROPERTY(uint CurrentStep READ currentStep WRITE setCurrentStep)

public:
    static constexpr uint kSteps = 21;

    using QObject::QObject;

    uint stepCount() const { return kSteps; }
    uint currentStep() const { return m_step; }
    void setInitialStep(uint step) { m_step = step; }
    void setCurrentStep(uint step)
    {
        m_step = step;
        // Like PulseAudio, announce it from the object's own thread.
        QMetaObject::invokeMethod(this, [this, step] {
            emit StepsUpdated(kSteps, step);
        }, Qt::QueuedConnection);
    }

signals:
    void StepsUpdated(uint stepCount, uint currentStep);

private:
    std::atomic<uint> m_step{10};
};

class FakeServerLookup : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.PulseAudio.ServerLookup1")
    Q_PROPERTY(QString Address READ address)

public:
    using QObject::QObject;

    QString address() const
    {
        QMutexLocker locker(&m_mutex);
        return m_address;
    }
    void setAddress(const QString &address)
    {
        QMutexLocker locker(&m_mutex);
        m_address = address;
    }

private:
    mutable QMutex m_mutex;
    QString m_address;
};

class FakePowerd : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.bolideos.powerd.ProfileManager")

public:
    explicit FakePowerd(FakeAudioStack *stack, QObject *parent)
        : QObject(parent), m_stack(stack) {}

public slots:
    QString AcquireAudioLease(const QString &purpose, int ttlMs);
    QString RenewAudioLease(const QString &leaseId, int ttlMs);
    QString ReleaseAudioLease(const QString &leaseId);
    QString GetAudioLeaseState();

private:
    FakeAudioStack *m_stack;
};

// powerd and PulseAudio on a private bus, on their own thread: VolumeControl
// makes blocking D-Bus calls, which a same-thread fake could never answer.
// While at least one lease exists the fake "starts the audio bundle", which
// makes PulseAudio appear shortly afterwards, like the real powerd does.
class FakeAudioStack : public QObject
{
    Q_OBJECT

public:
    explicit FakeAudioStack(const QString &socketDir)
        : m_dir(socketDir)
    {
        m_volume = new FakeMainVolume(this);
        m_lookup = new FakeServerLookup(this);
        m_powerd = new FakePowerd(this, this);
    }

    QStringList calls() const
    {
        QMutexLocker locker(&m_mutex);
        return m_calls;
    }
    uint currentStep() const { return m_volume->currentStep(); }
    bool pulsePresent() const { return m_present; }

    QString acquire(const QString &purpose, int ttlMs)
    {
        record(QStringLiteral("Acquire:%1:%2").arg(purpose).arg(ttlMs));
        if (m_refuseLeases) {
            return QStringLiteral(
                "{\"ok\":false,\"leaseId\":\"\",\"ttlMs\":0,"
                "\"state\":\"off\",\"reason\":\"refused\"}");
        }
        const QString id = QStringLiteral("L%1").arg(m_nextLease++);
        m_leases.insert(id);
        if (m_leases.size() == 1) {
            QTimer::singleShot(m_startDelayMs, this, [this] {
                if (!m_leases.isEmpty())
                    pulseAppears(m_startStep);
            });
        }
        return grant(id, ttlMs);
    }

    QString renew(const QString &leaseId, int ttlMs)
    {
        record(QStringLiteral("Renew:%1:%2").arg(leaseId).arg(ttlMs));
        if (!m_leases.contains(leaseId))
            return QStringLiteral("{\"ok\":false,\"reason\":\"unknown\"}");
        return grant(leaseId, ttlMs);
    }

    QString release(const QString &leaseId)
    {
        record(QStringLiteral("Release:%1").arg(leaseId));
        if (!m_leases.remove(leaseId))
            return QStringLiteral("{\"ok\":false,\"reason\":\"unknown\"}");
        if (m_leases.isEmpty())
            pulseVanishes();
        return QStringLiteral("{\"ok\":true}");
    }

public slots:
    void init()
    {
        m_bus = QDBusConnection::connectToBus(
            QDBusConnection::SessionBus, QStringLiteral("fake-audio-stack"));
        m_bus.registerObject(QStringLiteral("/org/bolideos/powerd"), m_powerd,
                             QDBusConnection::ExportAllSlots);
        m_bus.registerObject(
            QStringLiteral("/org/pulseaudio/server_lookup1"), m_lookup,
            QDBusConnection::ExportAllProperties);
        m_bus.registerService(QStringLiteral("org.bolideos.powerd"));
    }

    void shutdown()
    {
        pulseVanishes();
        m_bus.unregisterService(QStringLiteral("org.bolideos.powerd"));
        m_bus = QDBusConnection(QString());
        QDBusConnection::disconnectFromBus(QStringLiteral("fake-audio-stack"));
    }

    void pulseAppears(uint step)
    {
        if (m_present)
            return;
        m_volume->setInitialStep(step);
        m_exportReady = m_exportDelayMs <= 0;
        m_server = new QDBusServer(
            QStringLiteral("unix:path=%1/pulse-%2").arg(m_dir).arg(++m_serial),
            this);
        if (!m_server->isConnected())
            qWarning() << "fake PulseAudio cannot listen:"
                       << m_server->lastError().message();
        connect(m_server, &QDBusServer::newConnection, this,
                &FakeAudioStack::onPeer);
        m_lookup->setAddress(m_server->address());
        m_present = true;
        m_bus.registerService(QStringLiteral("org.pulseaudio.Server"));
        if (m_exportDelayMs > 0) {
            QTimer::singleShot(m_exportDelayMs, this, [this] {
                m_exportReady = true;
                exportVolume();
            });
        }
    }

    // PulseAudio exits: its bus name goes and every peer connection closes.
    void pulseVanishes()
    {
        if (!m_present)
            return;
        m_present = false;
        m_bus.unregisterService(QStringLiteral("org.pulseaudio.Server"));
        closePeer();
        delete m_server;
        m_server = nullptr;
    }

    // The peer connection dies but the bus never announces anything.
    void pulseClosesPeerOnly() { closePeer(); }

    // The volume changes behind the shell's back (hardware keys, other apps).
    void pulseChangesStep(uint step) { m_volume->setCurrentStep(step); }

    void setRefuseLeases(bool refuse) { m_refuseLeases = refuse; }
    void setExportDelay(int ms) { m_exportDelayMs = ms; }
    void setStartStep(uint step) { m_startStep = step; }
    void setPowerdPresent(bool present)
    {
        if (present)
            m_bus.registerService(QStringLiteral("org.bolideos.powerd"));
        else
            m_bus.unregisterService(QStringLiteral("org.bolideos.powerd"));
    }

private slots:
    void onPeer(const QDBusConnection &peer)
    {
        m_peer = peer;
        if (m_exportReady)
            exportVolume();
    }

private:
    void exportVolume()
    {
        if (m_peer.isConnected()) {
            m_peer.registerObject(
                QStringLiteral("/com/meego/mainvolume2"), m_volume,
                QDBusConnection::ExportAllProperties
                    | QDBusConnection::ExportAllSignals);
        }
    }

    void closePeer()
    {
        if (!m_peer.isConnected())
            return;
        QDBusConnection::disconnectFromPeer(m_peer.name());
        m_peer = QDBusConnection(QString());
    }

    void record(const QString &call)
    {
        QMutexLocker locker(&m_mutex);
        m_calls.append(call);
    }

    QString m_dir;
    FakeMainVolume *m_volume;
    FakeServerLookup *m_lookup;
    FakePowerd *m_powerd;
    QDBusConnection m_bus{QString()};
    QDBusConnection m_peer{QString()};
    QDBusServer *m_server = nullptr;
    mutable QMutex m_mutex;
    QStringList m_calls;
    QSet<QString> m_leases;
    int m_nextLease = 1;
    int m_serial = 0;
    int m_startDelayMs = 100;
    int m_exportDelayMs = 0;
    uint m_startStep = 10;
    bool m_refuseLeases = false;
    bool m_exportReady = true;
    std::atomic<bool> m_present{false};
};

QString FakePowerd::AcquireAudioLease(const QString &purpose, int ttlMs)
{
    return m_stack->acquire(purpose, ttlMs);
}

QString FakePowerd::RenewAudioLease(const QString &leaseId, int ttlMs)
{
    return m_stack->renew(leaseId, ttlMs);
}

QString FakePowerd::ReleaseAudioLease(const QString &leaseId)
{
    return m_stack->release(leaseId);
}

QString FakePowerd::GetAudioLeaseState()
{
    return QStringLiteral("{\"ok\":true}");
}

} // namespace

class TestVolumeControl : public QObject
{
    Q_OBJECT

private slots:
    void initTestCase();
    void init();
    void cleanup();

    void leaseAcquireSendsPurposeAndTtlAndHoldsTheGrant();
    void leaseRefusalsStayQuiet_data();
    void leaseRefusalsStayQuiet();
    void leaseRenewsAtHalfTtlOnlyWhileHeld();
    void leaseDroppedByPowerdIsReacquiredOnce();
    void leaseReleasedWhileAcquiringGivesTheLateGrantBack();
    void leaseIsReleasedOnDestruction();

    void controlTakesNoLeaseUntilAsked();
    void controlRequestsOneLeaseWithPurposeAndTtl();
    void controlGivesTheLeaseBackWhenIdle();
    void controlRefusalStaysQuiet();

    void pendingVolumeIsAppliedOnceAudioComesUp();
    void adoptsPulseAudiosVolumeWhenNothingIsPending();
    void reconnectsWhenPulseAudioRestarts();
    void followsVolumeChangesMadeElsewhere();
    void dropsAConnectionLostWithoutABusNotice();
    void retriesWhileMainVolumeIsNotYetExported();
    void refusedLeaseKeepsTheIntentAndAppliesItSilently();
    void missingPowerdStaysQuiet();

private:
    void startStack();
    VolumeControl::Config busConfig(int idleReleaseMs = 400,
                                    int startGraceMs = 4000);

    QTemporaryDir m_dir;
    QThread m_thread;
    FakeAudioStack *m_stack = nullptr;
};

void TestVolumeControl::initTestCase()
{
    qunsetenv("PULSE_DBUS_SERVER");
    QVERIFY(m_dir.isValid());
    if (!QDBusConnection::sessionBus().isConnected())
        QSKIP("needs a session bus (run under dbus-run-session)");
}

void TestVolumeControl::init()
{
    s_previewPlays = 0;
}

void TestVolumeControl::cleanup()
{
    if (!m_stack)
        return;
    QMetaObject::invokeMethod(m_stack, "shutdown", Qt::BlockingQueuedConnection);
    // Delete it on its own thread: its D-Bus objects relay signals, and the
    // destroyed() of an exported object must be emitted where it lives.
    QMetaObject::invokeMethod(m_stack, "deleteLater", Qt::QueuedConnection);
    m_thread.quit();
    QVERIFY(m_thread.wait(5000));
    m_stack = nullptr;
}

void TestVolumeControl::startStack()
{
    m_stack = new FakeAudioStack(m_dir.path());
    m_stack->moveToThread(&m_thread);
    m_thread.start();
    QMetaObject::invokeMethod(m_stack, "init", Qt::BlockingQueuedConnection);
}

VolumeControl::Config TestVolumeControl::busConfig(int idleReleaseMs,
                                                   int startGraceMs)
{
    VolumeControl::Config config;
    config.leaseTransport =
        new PowerdBusAudioLeaseTransport(QDBusConnection::sessionBus());
    config.idleReleaseMs = idleReleaseMs;
    config.startGraceMs = startGraceMs;
    return config;
}

void TestVolumeControl::leaseAcquireSendsPurposeAndTtlAndHoldsTheGrant()
{
    CallLog log;
    PowerdAudioLease lease(new MockTransport(&log));
    QSignalSpy held(&lease, &PowerdAudioLease::heldChanged);

    lease.acquire(QStringLiteral("settings-sound"), 30000);
    QCOMPARE(lease.state(), PowerdAudioLease::Acquiring);
    QCOMPARE(log.size(), 1);
    QCOMPARE(log.at(0).method, QStringLiteral("AcquireAudioLease"));
    QCOMPARE(log.at(0).args,
             (QVariantList{QStringLiteral("settings-sound"), 30000}));
    QVERIFY(!lease.renewTimerActive());

    // Asking again while a request is in flight or held sends nothing.
    lease.acquire(QStringLiteral("settings-sound"), 30000);
    QCOMPARE(log.size(), 1);

    answer(log, 0, grant(QStringLiteral("L1"), 30000));
    QVERIFY(lease.held());
    QCOMPARE(lease.leaseId(), QStringLiteral("L1"));
    QVERIFY(lease.renewTimerActive());
    QCOMPARE(held.size(), 1);
    QCOMPARE(held.at(0).at(0).toBool(), true);

    lease.acquire(QStringLiteral("settings-sound"), 30000);
    QCOMPARE(log.size(), 1);
}

void TestVolumeControl::leaseRefusalsStayQuiet_data()
{
    QTest::addColumn<QString>("reply");
    QTest::addColumn<bool>("failed");
    QTest::newRow("ok false") << QStringLiteral(
        "{\"ok\":false,\"leaseId\":\"\",\"reason\":\"audio disabled\"}")
                              << false;
    QTest::newRow("not json") << QStringLiteral("nope") << false;
    QTest::newRow("empty") << QString() << false;
    QTest::newRow("array") << QStringLiteral("[1,2]") << false;
    QTest::newRow("missing lease id") << QStringLiteral("{\"ok\":true}") << false;
    QTest::newRow("empty lease id")
        << QStringLiteral("{\"ok\":true,\"leaseId\":\"\"}") << false;
    QTest::newRow("call failed") << QString() << true;
}

void TestVolumeControl::leaseRefusalsStayQuiet()
{
    QFETCH(QString, reply);
    QFETCH(bool, failed);

    CallLog log;
    PowerdAudioLease lease(new MockTransport(&log));
    QSignalSpy held(&lease, &PowerdAudioLease::heldChanged);
    QSignalSpy refused(&lease, &PowerdAudioLease::acquireFailed);

    lease.acquire(QStringLiteral("settings-sound"), 30000);
    answer(log, 0, reply, failed);

    QCOMPARE(lease.state(), PowerdAudioLease::Idle);
    QVERIFY(!lease.renewTimerActive());
    QCOMPARE(held.size(), 0);
    QCOMPARE(refused.size(), 1);
    QCOMPARE(log.size(), 1);

    // A later interaction may simply try again.
    lease.acquire(QStringLiteral("settings-sound"), 30000);
    QCOMPARE(log.size(), 2);
}

void TestVolumeControl::leaseRenewsAtHalfTtlOnlyWhileHeld()
{
    CallLog log;
    PowerdAudioLease lease(new MockTransport(&log));
    QSignalSpy held(&lease, &PowerdAudioLease::heldChanged);

    lease.acquire(QStringLiteral("settings-sound"), 1000);
    QTest::qWait(700);
    QCOMPARE(log.size(), 1); // no renew timer before a grant
    answer(log, 0, grant(QStringLiteral("L1"), 1000));

    QTest::qWait(200);
    QCOMPARE(log.size(), 1); // not before half the ttl
    QTRY_COMPARE_WITH_TIMEOUT(log.size(), 2, 1500);
    QCOMPARE(log.at(1).method, QStringLiteral("RenewAudioLease"));
    QCOMPARE(log.at(1).args, (QVariantList{QStringLiteral("L1"), 1000}));
    QVERIFY(!lease.renewTimerActive()); // one renew in flight, none queued
    answer(log, 1, grant(QStringLiteral("L1"), 1000));
    QVERIFY(lease.renewTimerActive());
    QTRY_COMPARE_WITH_TIMEOUT(log.size(), 3, 1500);
    QCOMPARE(log.at(2).method, QStringLiteral("RenewAudioLease"));

    lease.release();
    QCOMPARE(log.size(), 4);
    QCOMPARE(log.at(3).method, QStringLiteral("ReleaseAudioLease"));
    QCOMPARE(log.at(3).args, (QVariantList{QStringLiteral("L1")}));
    QVERIFY(!lease.renewTimerActive());
    QCOMPARE(held.size(), 2);
    QCOMPARE(held.at(1).at(0).toBool(), false);

    // Nothing runs once the lease is gone.
    QTest::qWait(700);
    QCOMPARE(log.size(), 4);
}

void TestVolumeControl::leaseDroppedByPowerdIsReacquiredOnce()
{
    CallLog log;
    PowerdAudioLease lease(new MockTransport(&log));
    QSignalSpy held(&lease, &PowerdAudioLease::heldChanged);

    lease.acquire(QStringLiteral("settings-sound"), 1000);
    answer(log, 0, grant(QStringLiteral("L1"), 1000));
    QTRY_COMPARE_WITH_TIMEOUT(log.size(), 2, 1500);

    // powerd restarted and no longer knows the lease.
    answer(log, 1, QStringLiteral("{\"ok\":false,\"reason\":\"unknown\"}"));
    QVERIFY(!lease.held());
    QCOMPARE(held.size(), 2);
    QCOMPARE(log.size(), 3);
    QCOMPARE(log.at(2).method, QStringLiteral("AcquireAudioLease"));
    answer(log, 2, grant(QStringLiteral("L2"), 1000));
    QVERIFY(lease.held());
    QCOMPARE(lease.leaseId(), QStringLiteral("L2"));

    // A second loss is not chased forever: the lease just ends.
    QTRY_COMPARE_WITH_TIMEOUT(log.size(), 4, 1500);
    answer(log, 3, QStringLiteral("{\"ok\":false}"));
    QCOMPARE(lease.state(), PowerdAudioLease::Idle);
    QVERIFY(!lease.renewTimerActive());
    QTest::qWait(300);
    QCOMPARE(log.size(), 4);
}

void TestVolumeControl::leaseReleasedWhileAcquiringGivesTheLateGrantBack()
{
    CallLog log;
    PowerdAudioLease lease(new MockTransport(&log));
    QSignalSpy held(&lease, &PowerdAudioLease::heldChanged);

    lease.acquire(QStringLiteral("settings-sound"), 30000);
    lease.release();
    QCOMPARE(lease.state(), PowerdAudioLease::Idle);

    answer(log, 0, grant(QStringLiteral("L9"), 30000));
    QCOMPARE(log.size(), 2);
    QCOMPARE(log.at(1).method, QStringLiteral("ReleaseAudioLease"));
    QCOMPARE(log.at(1).args, (QVariantList{QStringLiteral("L9")}));
    QCOMPARE(held.size(), 0);
    QVERIFY(!lease.renewTimerActive());
}

void TestVolumeControl::leaseIsReleasedOnDestruction()
{
    CallLog log;
    {
        PowerdAudioLease lease(new MockTransport(&log));
        lease.acquire(QStringLiteral("settings-sound"), 30000);
        answer(log, 0, grant(QStringLiteral("L1"), 30000));
    }
    QCOMPARE(log.size(), 2);
    QCOMPARE(log.at(1).method, QStringLiteral("ReleaseAudioLease"));
    QCOMPARE(log.at(1).args, (QVariantList{QStringLiteral("L1")}));
}

void TestVolumeControl::controlTakesNoLeaseUntilAsked()
{
    CallLog log;
    VolumeControl::Config config;
    config.leaseTransport = new MockTransport(&log);
    VolumeControl control(config);

    QVERIFY(!control.available());
    control.refresh();
    control.setVolume(40);
    QTest::qWait(400);
    QCOMPARE(log.size(), 0);
    QVERIFY(!control.available());
    QCOMPARE(control.volume(), 40);
}

void TestVolumeControl::controlRequestsOneLeaseWithPurposeAndTtl()
{
    CallLog log;
    VolumeControl::Config config;
    config.leaseTransport = new MockTransport(&log);
    VolumeControl control(config);

    control.requestAudio();
    control.requestAudio();
    control.requestAudio();
    QCOMPARE(log.size(), 1);
    QCOMPARE(log.at(0).method, QStringLiteral("AcquireAudioLease"));
    QCOMPARE(log.at(0).args,
             (QVariantList{QStringLiteral("settings-sound"), 30000}));
}

void TestVolumeControl::controlGivesTheLeaseBackWhenIdle()
{
    CallLog log;
    VolumeControl::Config config;
    config.leaseTransport = new MockTransport(&log);
    config.startGraceMs = 250;
    VolumeControl control(config);

    control.requestAudio();
    answer(log, 0, grant(QStringLiteral("L1"), 30000));

    // PulseAudio never shows up, so the wait for it is bounded.
    QTRY_COMPARE_WITH_TIMEOUT(log.size(), 2, 3000);
    QCOMPARE(log.at(1).method, QStringLiteral("ReleaseAudioLease"));
    QCOMPARE(log.at(1).args, (QVariantList{QStringLiteral("L1")}));
    QTest::qWait(600);
    QCOMPARE(log.size(), 2);
    QVERIFY(!control.available());

    // The next interaction asks again.
    control.requestAudio();
    QCOMPARE(log.size(), 3);
    QCOMPARE(log.at(2).method, QStringLiteral("AcquireAudioLease"));
}

void TestVolumeControl::controlRefusalStaysQuiet()
{
    CallLog log;
    VolumeControl::Config config;
    config.leaseTransport = new MockTransport(&log);
    VolumeControl control(config);

    control.requestAudio();
    answer(log, 0, QStringLiteral("{\"ok\":false,\"reason\":\"disabled\"}"));
    control.releaseAudio();
    QTest::qWait(300);
    QCOMPARE(log.size(), 1);
    QVERIFY(!control.available());
}

void TestVolumeControl::pendingVolumeIsAppliedOnceAudioComesUp()
{
    startStack();
    VolumeControl control(busConfig());
    QSignalSpy availability(&control, &VolumeControl::availableChanged);
    QVERIFY(!control.available());

    // The intent is kept while PulseAudio is down, and asks for nothing.
    control.setVolume(70);
    QCOMPARE(control.volume(), 70);
    QVERIFY(!control.available());
    QTest::qWait(150);
    QVERIFY(m_stack->calls().isEmpty());

    control.requestAudio();
    QTRY_VERIFY_WITH_TIMEOUT(control.available(), 8000);
    // 21 steps: step 14 of 20 is 70 percent, and the preview played once.
    QCOMPARE(m_stack->currentStep(), 14u);
    QCOMPARE(control.volume(), 70);
    QCOMPARE(s_previewPlays.load(), 1);

    // With no further interaction the lease goes back and audio stops again.
    QTRY_VERIFY_WITH_TIMEOUT(!control.available(), 5000);
    QCOMPARE(m_stack->calls(), (QStringList{
        QStringLiteral("Acquire:settings-sound:30000"),
        QStringLiteral("Release:L1")}));
    QCOMPARE(control.volume(), 70);
    QCOMPARE(s_previewPlays.load(), 1);
    QCOMPARE(availability.size(), 2);
}

void TestVolumeControl::adoptsPulseAudiosVolumeWhenNothingIsPending()
{
    startStack();
    CallLog log;
    VolumeControl::Config config;
    config.leaseTransport = new MockTransport(&log);
    VolumeControl control(config);
    QVERIFY(!control.available());
    QSignalSpy volume(&control, &VolumeControl::volumeChanged);

    QMetaObject::invokeMethod(m_stack, "pulseAppears",
                              Qt::BlockingQueuedConnection, Q_ARG(uint, 10u));
    QTRY_VERIFY_WITH_TIMEOUT(control.available(), 5000);
    QCOMPARE(control.volume(), 50);
    QCOMPARE(volume.size(), 1);
    QCOMPARE(s_previewPlays.load(), 0);
    QCOMPARE(log.size(), 0);
    QCOMPARE(m_stack->currentStep(), 10u);

    // A change made while it is up goes straight to PulseAudio with a preview.
    control.setVolume(100);
    QCOMPARE(m_stack->currentStep(), 20u);
    QCOMPARE(s_previewPlays.load(), 1);
}

void TestVolumeControl::reconnectsWhenPulseAudioRestarts()
{
    startStack();
    VolumeControl control;
    QSignalSpy availability(&control, &VolumeControl::availableChanged);

    QMetaObject::invokeMethod(m_stack, "pulseAppears",
                              Qt::BlockingQueuedConnection, Q_ARG(uint, 10u));
    QTRY_VERIFY_WITH_TIMEOUT(control.available(), 5000);
    QCOMPARE(control.volume(), 50);

    QMetaObject::invokeMethod(m_stack, "pulseVanishes",
                              Qt::BlockingQueuedConnection);
    QTRY_VERIFY_WITH_TIMEOUT(!control.available(), 5000);
    QCOMPARE(control.volume(), 50);

    QMetaObject::invokeMethod(m_stack, "pulseAppears",
                              Qt::BlockingQueuedConnection, Q_ARG(uint, 20u));
    QTRY_VERIFY_WITH_TIMEOUT(control.available(), 5000);
    QCOMPARE(control.volume(), 100);
    QCOMPARE(availability.size(), 3);
}

void TestVolumeControl::followsVolumeChangesMadeElsewhere()
{
    startStack();
    VolumeControl control;
    QMetaObject::invokeMethod(m_stack, "pulseAppears",
                              Qt::BlockingQueuedConnection, Q_ARG(uint, 10u));
    QTRY_VERIFY_WITH_TIMEOUT(control.available(), 5000);

    QMetaObject::invokeMethod(m_stack, "pulseChangesStep",
                              Qt::BlockingQueuedConnection, Q_ARG(uint, 20u));
    QTRY_COMPARE_WITH_TIMEOUT(control.volume(), 100, 3000);
    QCOMPARE(s_previewPlays.load(), 0);
}

void TestVolumeControl::dropsAConnectionLostWithoutABusNotice()
{
    startStack();
    VolumeControl control;
    QMetaObject::invokeMethod(m_stack, "pulseAppears",
                              Qt::BlockingQueuedConnection, Q_ARG(uint, 10u));
    QTRY_VERIFY_WITH_TIMEOUT(control.available(), 5000);

    QMetaObject::invokeMethod(m_stack, "pulseClosesPeerOnly",
                              Qt::BlockingQueuedConnection);
    QTRY_VERIFY_WITH_TIMEOUT(!control.available(), 5000);

    // The next look finds PulseAudio's name and reconnects cleanly.
    control.refresh();
    QTRY_VERIFY_WITH_TIMEOUT(control.available(), 5000);
}

void TestVolumeControl::retriesWhileMainVolumeIsNotYetExported()
{
    startStack();
    QMetaObject::invokeMethod(m_stack, "setExportDelay",
                              Qt::BlockingQueuedConnection, Q_ARG(int, 600));
    VolumeControl control;
    QMetaObject::invokeMethod(m_stack, "pulseAppears",
                              Qt::BlockingQueuedConnection, Q_ARG(uint, 10u));
    QTRY_VERIFY_WITH_TIMEOUT(control.available(), 8000);
    QCOMPARE(control.volume(), 50);
}

void TestVolumeControl::refusedLeaseKeepsTheIntentAndAppliesItSilently()
{
    startStack();
    QMetaObject::invokeMethod(m_stack, "setRefuseLeases",
                              Qt::BlockingQueuedConnection, Q_ARG(bool, true));
    VolumeControl control(busConfig(200, 300));

    control.setVolume(60);
    control.requestAudio();
    QTRY_COMPARE_WITH_TIMEOUT(m_stack->calls().size(), 1, 3000);
    QTest::qWait(600);
    QVERIFY(!control.available());
    QCOMPARE(m_stack->calls().size(), 1);

    // Audio comes up some other way later: the kept level is applied, but
    // nobody is waiting for a confirmation beep any more.
    QMetaObject::invokeMethod(m_stack, "pulseAppears",
                              Qt::BlockingQueuedConnection, Q_ARG(uint, 10u));
    QTRY_VERIFY_WITH_TIMEOUT(control.available(), 5000);
    QCOMPARE(m_stack->currentStep(), 12u);
    QCOMPARE(control.volume(), 60);
    QCOMPARE(s_previewPlays.load(), 0);
}

void TestVolumeControl::missingPowerdStaysQuiet()
{
    startStack();
    QMetaObject::invokeMethod(m_stack, "setPowerdPresent",
                              Qt::BlockingQueuedConnection, Q_ARG(bool, false));
    VolumeControl control(busConfig(200, 300));

    control.setVolume(30);
    control.requestAudio();
    QTest::qWait(800);
    QVERIFY(!control.available());
    QVERIFY(m_stack->calls().isEmpty());
    QCOMPARE(control.volume(), 30);

    // And it still works once powerd is there.
    QMetaObject::invokeMethod(m_stack, "setPowerdPresent",
                              Qt::BlockingQueuedConnection, Q_ARG(bool, true));
    control.requestAudio();
    QTRY_VERIFY_WITH_TIMEOUT(control.available(), 8000);
    QCOMPARE(m_stack->currentStep(), 6u);
}

QTEST_GUILESS_MAIN(TestVolumeControl)

#include "tst_volumecontrol.moc"
