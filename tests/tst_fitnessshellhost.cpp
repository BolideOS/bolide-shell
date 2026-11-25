#include <QtTest>

#include "fitnessruntimebackend.h"
#include "fitnessshellhost.h"

class FakeFitnessRuntimeBackend final
    : public FitnessRuntimeBackend
{
    Q_OBJECT

public:
    int initializeCalls = 0;
    int attachCalls = 0;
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
};

class TestFitnessShellHost : public QObject
{
    Q_OBJECT

private slots:
    void displayOffDefersInitialization();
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

    host.setDisplayOn(false);
    QVERIFY(!host.viewActive());
    QVERIFY(!backend->visibilityCalls.last());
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
