#include <QtTest>
#include <QQmlEngine>

#include "fitnessruntimebackend.h"
#include "fitnessshellhost.h"

class FakeFitnessRuntimeBackend final
    : public FitnessRuntimeBackend
{
    Q_OBJECT

public:
    int initializeCalls = 0;
    int attachCalls = 0;
    int glanceRefreshCalls = 0;
    QList<bool> visibilityCalls;
    bool initializeResult = true;

    bool initialize() override
    {
        ++initializeCalls;
        return initializeResult;
    }

    void shutdown() override
    {
    }

    void attachWindow(QQuickWindow *) override
    {
        ++attachCalls;
    }

    QUrl qmlEntryUrl() const override
    {
        return QUrl(QStringLiteral("qrc:/qml/FitnessView.qml"));
    }

    QUrl glanceCardUrl() const override
    {
        return QUrl(QStringLiteral(
            "qrc:/qml/components/FitnessGlanceCard.qml"));
    }

    void setDisplayVisible(bool visible) override
    {
        visibilityCalls.append(visible);
    }

    void refreshGlances() override
    {
        ++glanceRefreshCalls;
    }

    bool active = false;
    bool workoutActive() const override
    {
        return active;
    }
};

class TestFitnessShellHost : public QObject
{
    Q_OBJECT

private slots:
    void displayOffDefersInitialization();
    void glanceRefreshDoesNotPrepareFullView();
    void glanceNavigationDefersRuntimeRefresh();
    void scheduledGlanceRefreshStartsTheRuntimeOncePerVisit();
    void readyLifecycleGatesRuntimeVisibility();
    void initializationFailureIsExplicit();
};

void TestFitnessShellHost::displayOffDefersInitialization()
{
    auto *backend = new FakeFitnessRuntimeBackend;
    FitnessShellHost host(backend);

    QVERIFY(!host.preload());
    QCOMPARE(backend->initializeCalls, 0);
    QVERIFY(!host.ready());
}

void TestFitnessShellHost::glanceRefreshDoesNotPrepareFullView()
{
    auto *backend = new FakeFitnessRuntimeBackend;
    FitnessShellHost host(backend);
    QQmlEngine engine;

    host.setDisplayOn(true);
    host.prepareFitnessComponent(&engine);
    host.refreshGlances();

    QVERIFY(host.ready());
    QCOMPARE(backend->initializeCalls, 1);
    QCOMPARE(backend->glanceRefreshCalls, 1);
    QVERIFY(!host.preparedFitnessComponent());

    QVERIFY(host.preload());
    QVERIFY(host.preparedFitnessComponent());
    QCOMPARE(backend->initializeCalls, 1);
}

void TestFitnessShellHost::glanceNavigationDefersRuntimeRefresh()
{
    auto *backend = new FakeFitnessRuntimeBackend;
    FitnessShellHost host(backend);
    QSignalSpy requested(
        &host, &FitnessShellHost::glancesPageRequested);

    host.setDisplayOn(true);
    host.requestGlancesPage();

    QCOMPARE(requested.count(), 1);
    QCOMPARE(backend->initializeCalls, 0);
    QCOMPARE(backend->glanceRefreshCalls, 0);
}

void TestFitnessShellHost::scheduledGlanceRefreshStartsTheRuntimeOncePerVisit()
{
    auto *backend = new FakeFitnessRuntimeBackend;
    FitnessShellHost host(backend);

    // Display off: nothing is scheduled.
    host.scheduleGlanceRefresh();
    QTest::qWait(900);
    QCOMPARE(backend->initializeCalls, 0);

    host.setDisplayOn(true);
    host.scheduleGlanceRefresh();
    // Deferred, not inside the swipe that showed the page.
    QCOMPARE(backend->initializeCalls, 0);
    QTRY_COMPARE(backend->initializeCalls, 1);
    QCOMPARE(backend->glanceRefreshCalls, 1);

    // Leaving the page before it fires cancels the start.
    host.scheduleGlanceRefresh();
    host.cancelGlanceRefresh();
    QTest::qWait(900);
    QCOMPARE(backend->glanceRefreshCalls, 1);

    // The display turning off cancels it as well.
    host.scheduleGlanceRefresh();
    host.setDisplayOn(false);
    QTest::qWait(900);
    QCOMPARE(backend->glanceRefreshCalls, 1);

    // A later visit refreshes again without re-initializing.
    host.setDisplayOn(true);
    host.scheduleGlanceRefresh();
    QTRY_COMPARE(backend->glanceRefreshCalls, 2);
    QCOMPARE(backend->initializeCalls, 1);
}

void TestFitnessShellHost::readyLifecycleGatesRuntimeVisibility()
{
    auto *backend = new FakeFitnessRuntimeBackend;
    FitnessShellHost host(backend);

    host.setDisplayOn(true);
    host.attachWindow(nullptr);
    QVERIFY(host.preload());
    QVERIFY(host.ready());
    QCOMPARE(backend->initializeCalls, 1);
    QCOMPARE(host.qmlEntryUrl(), QUrl(
        QStringLiteral("qrc:/qml/FitnessView.qml")));
    QVERIFY(backend->visibilityCalls.last() == false);

    host.setViewActive(true);
    QVERIFY(host.viewActive());
    QVERIFY(backend->visibilityCalls.last());
    QCOMPARE(backend->attachCalls, 1);

    QVariantMap glance;
    glance[QStringLiteral("id")] =
        QStringLiteral("training-readiness");
    host.openGlance(glance);
    QCOMPARE(host.activeGlance(), glance);
    host.closeGlance();
    QVERIFY(host.activeGlance().isEmpty());

    host.refreshGlances();
    QCOMPARE(backend->glanceRefreshCalls, 1);

    host.setDisplayOn(false);
    QVERIFY(!host.viewActive());
    QVERIFY(!backend->visibilityCalls.last());

    host.refreshGlances();
    QCOMPARE(backend->glanceRefreshCalls, 1);
    QVERIFY(host.preload());
    QCOMPARE(backend->initializeCalls, 1);
}

void TestFitnessShellHost::initializationFailureIsExplicit()
{
    auto *backend = new FakeFitnessRuntimeBackend;
    backend->initializeResult = false;
    FitnessShellHost host(backend);

    host.setDisplayOn(true);
    QVERIFY(!host.preload());
    QVERIFY(!host.ready());
    QVERIFY(host.error().contains(
        QStringLiteral("initialization failed")));
}

QTEST_MAIN(TestFitnessShellHost)
#include "tst_fitnessshellhost.moc"
