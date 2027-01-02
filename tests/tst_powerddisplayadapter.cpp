#include "powerddisplayadapter.h"
#include "powerdqnameddisplaytransport.h"
#include "powerddisplaytransport.h"

#include <QDateTime>
#include <QFile>
#include <QJsonObject>
#include <QList>
#include <QSignalSpy>
#include <QTest>

class FakeDisplayTransport : public PowerdDisplayTransport
{
    Q_OBJECT

public:
    explicit FakeDisplayTransport(QObject *parent = nullptr)
        : PowerdDisplayTransport(parent)
    {
    }

    bool available() const override { return m_available; }

    quint64 requestState() override
    {
        stateRequests.append(nextId());
        return stateRequests.last();
    }

    quint64 setPolicy(const QJsonObject &policy) override
    {
        policies.append(policy);
        return nextId();
    }

    quint64 requestDisplay(bool on) override
    {
        displayRequests.append(on);
        return nextId();
    }

    quint64 acquireInputLease(const QString &purpose, int ttlMs) override
    {
        leasePurposes.append(purpose);
        leaseTtls.append(ttlMs);
        return nextId();
    }

    quint64 renewInputLease(const QString &leaseId, int ttlMs) override
    {
        renewedLeaseIds.append(leaseId);
        leaseTtls.append(ttlMs);
        return nextId();
    }

    quint64 releaseInputLease(const QString &leaseId) override
    {
        releasedLeaseIds.append(leaseId);
        return nextId();
    }

    void setAvailable(bool available)
    {
        m_available = available;
        emit availabilityChanged(available);
    }

    void sendState(quint64 requestId, const QJsonObject &state)
    {
        emit stateReceived(requestId, state);
    }

    void sendStateSignal(const QJsonObject &state)
    {
        emit stateChanged(state);
    }

    void finish(quint64 requestId, const QString &outcome,
                const QJsonObject &state = QJsonObject(),
                const QString &leaseId = QString(),
                qint64 expiresAtMs = 0,
                const QString &error = QString())
    {
        QJsonObject result;
        result[QStringLiteral("outcome")] = outcome;
        if (!state.isEmpty())
            result[QStringLiteral("state")] = state;
        if (!leaseId.isEmpty())
            result[QStringLiteral("lease_id")] = leaseId;
        if (expiresAtMs > 0)
            result[QStringLiteral("expires_at_ms")] =
                static_cast<double>(expiresAtMs);
        if (!error.isEmpty())
            result[QStringLiteral("error")] = error;
        emit operationFinished(requestId, result);
    }

    quint64 nextId()
    {
        lastId = ++m_nextId;
        return lastId;
    }

    bool m_available = false;
    quint64 m_nextId = 0;
    quint64 lastId = 0;
    QList<quint64> stateRequests;
    QList<QJsonObject> policies;
    QList<bool> displayRequests;
    QList<QString> leasePurposes;
    QList<QString> renewedLeaseIds;
    QList<QString> releasedLeaseIds;
    QList<int> leaseTtls;
};

class TestPowerdDisplayAdapter : public QObject
{
    Q_OBJECT

private slots:
    void init();
    void lateServiceRefreshesState();
    void staleGenerationCannotRewriteState();
    void inputPolicySupportFollowsPowerd();
    void ambiguousPolicyDoesNotApplyOptimistically();
    void rejectedPolicyReportsFault();
    void leaseAcquireRenewRelease();
    void timeoutLeavesStateUnknown();
    void leaseIntentSurvivesLateService();
    void faultStatePersistsUntilNewerAppliedGeneration();
    void transitioningStateIsNotApplied();
    void malformedTelemetryDoesNotPoisonAppliedDisplay();
    void telemetrySurvivesDisplayTransitionAndFault();
    void ownerRestartAcceptsLowerGenerationAndReacquires();
    void unknownBatteryLevelStillPreservesChargerTelemetry();
    void chargingVisualRequiresBatteryChargingAndCable();
    void leaseReplacementIsSerialized();
    void lateReleaseCannotClearNewerLease();
    void serviceRestartRequiresVerifiedReacquire();
    void rejectedRenewalClearsActiveLease();
    void finalizedDisplayDbusContractBinds();
    void displayOffExpiresLeaseUntilWake();
    void acquirePendingReleaseCleansLateServerLease();
    void oldTimeoutCannotClearNewerLease();
    void ownerReplacementIsAtomicAndRejectsStaleIntrospection();
    void malformedDisplaySignaturesStayUnavailable();
    void displaySignalIsRequiredAndMustConnect();
    void actualPowerdXmlMatchesWhenShipped();
    void liveOperationResultShapesAreTruthful();

private:
    QString finalizedDisplayIntrospection() const;
    QJsonObject state(qint64 generation, bool displayOn = true,
                      bool tapEnabled = false) const;

    FakeDisplayTransport *m_transport = nullptr;
    PowerdDisplayAdapter *m_adapter = nullptr;
};

void TestPowerdDisplayAdapter::init()
{
    if (m_adapter)
        delete m_adapter;
    if (m_transport)
        delete m_transport;
    m_transport = new FakeDisplayTransport(this);
    m_adapter = new PowerdDisplayAdapter(m_transport);
}

QJsonObject TestPowerdDisplayAdapter::state(
    qint64 generation, bool displayOn, bool tapEnabled) const
{
    QJsonObject value;
    value[QStringLiteral("generation")] =
        static_cast<double>(generation);
    value[QStringLiteral("state_status")] = QStringLiteral("applied");
    value[QStringLiteral("display_state")] =
        displayOn ? QStringLiteral("on") : QStringLiteral("off");
    value[QStringLiteral("display_on")] = displayOn;
    value[QStringLiteral("aod_enabled")] = false;
    value[QStringLiteral("tilt_enabled")] = true;
    value[QStringLiteral("tap_enabled")] = tapEnabled;
    value[QStringLiteral("blank_policy")] = QStringLiteral("profile");
    value[QStringLiteral("battery_level")] = 73;
    value[QStringLiteral("charging")] = false;
    value[QStringLiteral("charger_connected")] = false;
    value[QStringLiteral("fault_retryable")] = false;
    return value;
}

QString TestPowerdDisplayAdapter::finalizedDisplayIntrospection() const
{
    return QStringLiteral(R"(
        <node name="/org/bolideos/powerd">
          <interface name="org.bolideos.powerd.DisplayManager">
            <method name="GetDisplayState">
              <arg type="s" direction="out"/>
            </method>
            <method name="SetDisplayPolicy">
              <arg type="s" direction="in"/>
              <arg type="s" direction="out"/>
            </method>
            <method name="RequestDisplayState">
              <arg type="b" direction="in"/>
              <arg type="s" direction="out"/>
            </method>
            <method name="AcquireDisplayInputLease">
              <arg type="s" direction="in"/>
              <arg type="i" direction="in"/>
              <arg type="s" direction="out"/>
            </method>
            <method name="RenewDisplayInputLease">
              <arg type="s" direction="in"/>
              <arg type="i" direction="in"/>
              <arg type="s" direction="out"/>
            </method>
            <method name="ReleaseDisplayInputLease">
              <arg type="s" direction="in"/>
              <arg type="s" direction="out"/>
            </method>
            <signal name="DisplayStateChanged">
              <arg type="s"/>
            </signal>
          </interface>
        </node>
    )");
}

void TestPowerdDisplayAdapter::lateServiceRefreshesState()
{
    QVERIFY(!m_adapter->serviceAvailable());
    QCOMPARE(m_adapter->stateStatus(), QStringLiteral("unknown"));

    m_transport->setAvailable(true);
    QCOMPARE(m_transport->stateRequests.size(), 1);
    m_transport->sendState(
        m_transport->stateRequests.last(), state(10));

    QVERIFY(m_adapter->serviceAvailable());
    QVERIFY(m_adapter->stateKnown());
    QCOMPARE(m_adapter->stateStatus(), QStringLiteral("applied"));
    QCOMPARE(m_adapter->batteryLevel(), 73);
    QCOMPARE(m_adapter->stateGeneration(), 10);
}

void TestPowerdDisplayAdapter::staleGenerationCannotRewriteState()
{
    m_transport->setAvailable(true);
    m_transport->sendState(m_transport->stateRequests.last(), state(10, true, false));
    QVERIFY(!m_adapter->tapEnabled());

    m_transport->sendStateSignal(state(9, false, true));
    QVERIFY(!m_adapter->tapEnabled());
    QVERIFY(m_adapter->displayOn());

    m_transport->sendStateSignal(state(11, false, true));
    QVERIFY(m_adapter->tapEnabled());
    QVERIFY(!m_adapter->displayOn());
    QCOMPARE(m_adapter->stateGeneration(), 11);
}

void TestPowerdDisplayAdapter::inputPolicySupportFollowsPowerd()
{
    QVERIFY(m_adapter->inputPolicySupported());
    QSignalSpy changed(m_adapter,
                       &PowerdDisplayAdapter::inputPolicySupportedChanged);

    m_transport->setAvailable(true);
    m_transport->sendState(m_transport->stateRequests.last(), state(10));
    QVERIFY(m_adapter->stateKnown());
    QVERIFY(m_adapter->inputPolicySupported());
    QCOMPARE(changed.count(), 0);

    QJsonObject unsupported = state(11);
    unsupported[QStringLiteral("input_policy_supported")] = false;
    m_transport->sendStateSignal(unsupported);
    QVERIFY(!m_adapter->inputPolicySupported());
    QVERIFY(!m_adapter->wakeGesturesSupported());
    QCOMPARE(changed.count(), 1);

    QJsonObject supported = state(12);
    supported[QStringLiteral("input_policy_supported")] = true;
    m_transport->sendStateSignal(supported);
    QVERIFY(m_adapter->inputPolicySupported());
    QVERIFY(m_adapter->wakeGesturesSupported());
    QCOMPARE(changed.count(), 2);

    // A missing or malformed key means supported.
    QJsonObject unsupportedAgain = state(13);
    unsupportedAgain[QStringLiteral("input_policy_supported")] = false;
    unsupportedAgain[QStringLiteral("wake_gestures_supported")] = true;
    m_transport->sendStateSignal(unsupportedAgain);
    QVERIFY(!m_adapter->inputPolicySupported());
    QVERIFY(m_adapter->wakeGesturesSupported());
    m_transport->sendStateSignal(state(14));
    QVERIFY(m_adapter->inputPolicySupported());
    QJsonObject malformed = state(15);
    malformed[QStringLiteral("input_policy_supported")] = QStringLiteral("no");
    m_transport->sendStateSignal(malformed);
    QVERIFY(m_adapter->inputPolicySupported());
}

void TestPowerdDisplayAdapter::ambiguousPolicyDoesNotApplyOptimistically()
{
    m_transport->setAvailable(true);
    m_transport->sendState(m_transport->stateRequests.last(), state(1, true, false));

    m_adapter->setTapEnabled(true);
    const quint64 requestId = m_transport->lastId;
    m_transport->finish(
        requestId, QStringLiteral("unknown"), QJsonObject(),
        QString(), 0, QStringLiteral("timed out"));

    QVERIFY(!m_adapter->tapEnabled());
    QVERIFY(!m_adapter->stateKnown());
    QCOMPARE(m_adapter->stateStatus(), QStringLiteral("unknown"));
}

void TestPowerdDisplayAdapter::rejectedPolicyReportsFault()
{
    m_transport->setAvailable(true);
    m_transport->sendState(m_transport->stateRequests.last(), state(1, true, false));

    m_adapter->setAodEnabled(true);
    m_transport->finish(
        m_transport->lastId, QStringLiteral("rejected"), QJsonObject(),
        QString(), 0, QStringLiteral("profile forbids AOD"));

    QVERIFY(!m_adapter->aodEnabled());
    QVERIFY(!m_adapter->stateKnown());
    QCOMPARE(m_adapter->stateStatus(), QStringLiteral("fault"));
    QCOMPARE(m_adapter->fault(), QStringLiteral("profile forbids AOD"));
}

void TestPowerdDisplayAdapter::leaseAcquireRenewRelease()
{
    m_transport->setAvailable(true);
    m_transport->sendState(m_transport->stateRequests.last(), state(1, true, false));

    m_adapter->acquireInputLease(QStringLiteral("first-run"), 50000);
    QCOMPARE(m_transport->leaseTtls.last(), 50000);
    m_transport->finish(
        m_transport->lastId, QStringLiteral("applied"), QJsonObject(),
        QStringLiteral("lease-1"),
        QDateTime::currentMSecsSinceEpoch() + 50000);
    QCOMPARE(m_adapter->inputLeaseId(), QStringLiteral("lease-1"));
    QVERIFY(m_adapter->inputLeaseActive());

    m_adapter->renewInputLease();
    QCOMPARE(m_transport->renewedLeaseIds.last(), QStringLiteral("lease-1"));
    m_transport->finish(
        m_transport->lastId, QStringLiteral("applied"), QJsonObject(),
        QStringLiteral("lease-1"),
        QDateTime::currentMSecsSinceEpoch() + 50000);

    m_adapter->releaseInputLease();
    QCOMPARE(m_transport->releasedLeaseIds.last(), QStringLiteral("lease-1"));
    m_transport->finish(
        m_transport->lastId, QStringLiteral("applied"));
    QVERIFY(!m_adapter->inputLeaseActive());
}

void TestPowerdDisplayAdapter::timeoutLeavesStateUnknown()
{
    m_transport->setAvailable(true);
    m_transport->sendState(m_transport->stateRequests.last(), state(1, true, false));
    m_adapter->setRequestTimeoutMs(5);

    m_adapter->setTiltEnabled(false);
    QTRY_VERIFY_WITH_TIMEOUT(
        m_adapter->stateStatus() == QStringLiteral("unknown"), 100);
    QVERIFY(!m_adapter->stateKnown());
}

void TestPowerdDisplayAdapter::leaseIntentSurvivesLateService()
{
    m_adapter->acquireInputLease(QStringLiteral("tutorial"), 60000);
    QCOMPARE(m_transport->leasePurposes.size(), 0);
    QVERIFY(!m_adapter->inputLeaseActive());
    QCOMPARE(m_adapter->stateStatus(), QStringLiteral("unknown"));

    m_transport->setAvailable(true);
    m_transport->sendState(
        m_transport->stateRequests.last(), state(1));
    QCOMPARE(m_transport->leasePurposes.last(), QStringLiteral("tutorial"));
    m_transport->finish(
        m_transport->lastId, QStringLiteral("applied"), QJsonObject(),
        QStringLiteral("late-lease"),
        QDateTime::currentMSecsSinceEpoch() + 60000);
    QCOMPARE(m_adapter->inputLeaseId(), QStringLiteral("late-lease"));
}

void TestPowerdDisplayAdapter::faultStatePersistsUntilNewerAppliedGeneration()
{
    m_transport->setAvailable(true);
    m_transport->sendState(m_transport->stateRequests.last(), state(1));
    QVERIFY(m_adapter->stateKnown());

    QJsonObject faultState;
    faultState[QStringLiteral("generation")] = 2.0;
    faultState[QStringLiteral("state_status")] =
        QStringLiteral("fault");
    faultState[QStringLiteral("fault")] =
        QStringLiteral("display apply failed");
    faultState[QStringLiteral("fault_retryable")] = true;
    faultState[QStringLiteral("touch_diagnostics")] =
        QStringLiteral("not-verified");
    m_transport->sendStateSignal(faultState);

    QVERIFY(!m_adapter->stateKnown());
    QCOMPARE(m_adapter->stateStatus(), QStringLiteral("fault"));
    QCOMPARE(m_adapter->fault(), QStringLiteral("display apply failed"));
    QVERIFY(m_adapter->retryable());
    QCOMPARE(m_adapter->touchDiagnostics(), QStringLiteral("not-verified"));

    QJsonObject sameGenerationApplied = state(2);
    sameGenerationApplied[QStringLiteral("tap_enabled")] = true;
    m_transport->sendStateSignal(sameGenerationApplied);
    QCOMPARE(m_adapter->stateStatus(), QStringLiteral("fault"));
    QVERIFY(!m_adapter->stateKnown());

    m_transport->sendStateSignal(state(3, true, true));
    QVERIFY(m_adapter->stateKnown());
    QCOMPARE(m_adapter->stateStatus(), QStringLiteral("applied"));
    QVERIFY(m_adapter->fault().isEmpty());
}

void TestPowerdDisplayAdapter::transitioningStateIsNotApplied()
{
    m_transport->setAvailable(true);
    m_transport->sendState(m_transport->stateRequests.last(), state(1));

    QJsonObject transitioning = state(2);
    transitioning[QStringLiteral("state_status")] =
        QStringLiteral("transitioning");
    transitioning[QStringLiteral("touch_diagnostics")] =
        QStringLiteral("lease-pending");
    m_transport->sendStateSignal(transitioning);

    QVERIFY(!m_adapter->stateKnown());
    QVERIFY(m_adapter->telemetryKnown());
    QCOMPARE(m_adapter->batteryLevel(), 73);
    QCOMPARE(m_adapter->stateStatus(), QStringLiteral("transitioning"));
    QCOMPARE(m_adapter->touchDiagnostics(), QStringLiteral("lease-pending"));
}

void TestPowerdDisplayAdapter::malformedTelemetryDoesNotPoisonAppliedDisplay()
{
    m_transport->setAvailable(true);
    m_transport->sendState(m_transport->stateRequests.last(), state(1));

    QJsonObject malformed = state(2);
    malformed[QStringLiteral("battery_level")] = 101;
    m_transport->sendStateSignal(malformed);
    QVERIFY(m_adapter->stateKnown());
    QVERIFY(!m_adapter->telemetryKnown());
    QCOMPARE(m_adapter->stateStatus(), QStringLiteral("applied"));

    QJsonObject invalidBoolean = state(3);
    invalidBoolean[QStringLiteral("tap_enabled")] =
        QStringLiteral("yes");
    m_transport->sendStateSignal(invalidBoolean);
    QVERIFY(!m_adapter->stateKnown());
    QCOMPARE(m_adapter->stateStatus(), QStringLiteral("unknown"));
}

void TestPowerdDisplayAdapter::telemetrySurvivesDisplayTransitionAndFault()
{
    m_transport->setAvailable(true);
    QJsonObject initial = state(1);
    initial[QStringLiteral("charging")] = true;
    initial[QStringLiteral("charger_connected")] = true;
    m_transport->sendState(
        m_transport->stateRequests.last(), initial);
    QVERIFY(m_adapter->telemetryKnown());
    QVERIFY(m_adapter->charging());
    QVERIFY(m_adapter->chargerConnected());

    QJsonObject transitioning = state(2);
    transitioning[QStringLiteral("state_status")] =
        QStringLiteral("transitioning");
    transitioning[QStringLiteral("charging")] = true;
    transitioning[QStringLiteral("charger_connected")] = true;
    m_transport->sendStateSignal(transitioning);
    QVERIFY(!m_adapter->stateKnown());
    QVERIFY(m_adapter->telemetryKnown());
    QVERIFY(m_adapter->chargerConnected());

    QJsonObject faultState = state(3);
    faultState[QStringLiteral("state_status")] =
        QStringLiteral("fault");
    faultState[QStringLiteral("fault")] =
        QStringLiteral("display policy fault");
    faultState[QStringLiteral("fault_retryable")] = true;
    faultState[QStringLiteral("charging")] = true;
    faultState[QStringLiteral("charger_connected")] = true;
    m_transport->sendStateSignal(faultState);
    QVERIFY(!m_adapter->stateKnown());
    QVERIFY(m_adapter->telemetryKnown());
    QVERIFY(m_adapter->charging());
    QVERIFY(m_adapter->chargerConnected());
}

void TestPowerdDisplayAdapter::ownerRestartAcceptsLowerGenerationAndReacquires()
{
    m_transport->setAvailable(true);
    m_transport->sendState(
        m_transport->stateRequests.last(), state(100));
    QCOMPARE(m_adapter->stateGeneration(), 100);
    QVERIFY(m_adapter->telemetryKnown());
    m_adapter->acquireInputLease(QStringLiteral("tutorial"), 60000);
    m_transport->finish(
        m_transport->lastId, QStringLiteral("applied"), QJsonObject(),
        QStringLiteral("old-lease"),
        QDateTime::currentMSecsSinceEpoch() + 60000);

    m_transport->setAvailable(false);
    QCOMPARE(m_adapter->stateGeneration(), -1);
    QCOMPARE(m_adapter->telemetryGeneration(), -1);
    QVERIFY(!m_adapter->telemetryKnown());
    QVERIFY(!m_adapter->inputLeaseActive());

    m_transport->setAvailable(true);
    QCOMPARE(m_transport->leasePurposes.size(), 1);
    m_transport->sendState(
        m_transport->stateRequests.last(), state(1));
    QCOMPARE(m_adapter->stateGeneration(), 1);
    QCOMPARE(m_adapter->telemetryGeneration(), 1);
    QVERIFY(m_adapter->telemetryKnown());
    QCOMPARE(m_transport->leasePurposes.size(), 2);
    m_transport->finish(
        m_transport->lastId, QStringLiteral("applied"), QJsonObject(),
        QStringLiteral("new-lease"),
        QDateTime::currentMSecsSinceEpoch() + 60000);
    QCOMPARE(m_adapter->inputLeaseId(), QStringLiteral("new-lease"));
}

void TestPowerdDisplayAdapter::unknownBatteryLevelStillPreservesChargerTelemetry()
{
    m_transport->setAvailable(true);
    QJsonObject unknownBattery = state(1);
    unknownBattery[QStringLiteral("battery_level")] = -1;
    unknownBattery[QStringLiteral("charging")] = true;
    unknownBattery[QStringLiteral("charger_connected")] = true;
    m_transport->sendState(
        m_transport->stateRequests.last(), unknownBattery);

    QVERIFY(m_adapter->telemetryKnown());
    QVERIFY(!m_adapter->batteryKnown());
    QCOMPARE(m_adapter->batteryLevel(), -1);
    QVERIFY(m_adapter->charging());
    QVERIFY(m_adapter->chargerConnected());
    QVERIFY(!m_adapter->chargingVisualActive());
}

void TestPowerdDisplayAdapter::chargingVisualRequiresBatteryChargingAndCable()
{
    m_transport->setAvailable(true);
    QJsonObject pluggedFull = state(1);
    pluggedFull[QStringLiteral("battery_level")] = 100;
    pluggedFull[QStringLiteral("charging")] = false;
    pluggedFull[QStringLiteral("charger_connected")] = true;
    m_transport->sendState(
        m_transport->stateRequests.last(), pluggedFull);
    QVERIFY(m_adapter->batteryKnown());
    QVERIFY(m_adapter->chargerConnected());
    QVERIFY(!m_adapter->charging());
    QVERIFY(!m_adapter->chargingVisualActive());

    QJsonObject charging = state(2);
    charging[QStringLiteral("charging")] = true;
    charging[QStringLiteral("charger_connected")] = true;
    m_transport->sendStateSignal(charging);
    QVERIFY(m_adapter->chargingVisualActive());

    QJsonObject graceAfterUndock = state(3);
    graceAfterUndock[QStringLiteral("charging")] = false;
    graceAfterUndock[QStringLiteral("charger_connected")] = false;
    m_transport->sendStateSignal(graceAfterUndock);
    QVERIFY(m_adapter->batteryKnown());
    QVERIFY(!m_adapter->chargingVisualActive());
}

void TestPowerdDisplayAdapter::leaseReplacementIsSerialized()
{
    m_transport->setAvailable(true);
    m_transport->sendState(m_transport->stateRequests.last(), state(1));

    m_adapter->acquireInputLease(QStringLiteral("tutorial"), 30000);
    m_transport->finish(
        m_transport->lastId, QStringLiteral("applied"), QJsonObject(),
        QStringLiteral("old-lease"),
        QDateTime::currentMSecsSinceEpoch() + 30000);

    m_adapter->acquireInputLease(QStringLiteral("settings"), 60000);
    QCOMPARE(m_transport->releasedLeaseIds.last(), QStringLiteral("old-lease"));
    QCOMPARE(m_transport->leasePurposes.size(), 1);

    const quint64 releaseId = m_transport->lastId;
    m_transport->finish(releaseId, QStringLiteral("applied"));
    QCOMPARE(m_transport->leasePurposes.size(), 2);
    QCOMPARE(m_transport->leasePurposes.last(), QStringLiteral("settings"));
}

void TestPowerdDisplayAdapter::lateReleaseCannotClearNewerLease()
{
    m_transport->setAvailable(true);
    m_transport->sendState(m_transport->stateRequests.last(), state(1));
    m_adapter->acquireInputLease(QStringLiteral("tutorial"), 30000);
    m_transport->finish(
        m_transport->lastId, QStringLiteral("applied"), QJsonObject(),
        QStringLiteral("old-lease"),
        QDateTime::currentMSecsSinceEpoch() + 30000);

    m_adapter->setRequestTimeoutMs(5);
    m_adapter->acquireInputLease(QStringLiteral("settings"), 60000);
    const quint64 lateReleaseId = m_transport->lastId;
    QTRY_VERIFY_WITH_TIMEOUT(
        m_adapter->inputLeaseStatus() == QStringLiteral("unconfirmed"), 100);

    m_transport->setAvailable(false);
    m_transport->setAvailable(true);
    m_transport->sendState(m_transport->stateRequests.last(), state(2));
    m_transport->finish(
        m_transport->lastId, QStringLiteral("applied"), QJsonObject(),
        QStringLiteral("new-lease"),
        QDateTime::currentMSecsSinceEpoch() + 60000);
    QCOMPARE(m_adapter->inputLeaseId(), QStringLiteral("new-lease"));

    m_transport->finish(lateReleaseId, QStringLiteral("applied"));
    QCOMPARE(m_adapter->inputLeaseId(), QStringLiteral("new-lease"));
}

void TestPowerdDisplayAdapter::serviceRestartRequiresVerifiedReacquire()
{
    m_transport->setAvailable(true);
    m_transport->sendState(m_transport->stateRequests.last(), state(1));
    m_adapter->acquireInputLease(QStringLiteral("tutorial"), 60000);
    m_transport->finish(
        m_transport->lastId, QStringLiteral("applied"), QJsonObject(),
        QStringLiteral("old-lease"),
        QDateTime::currentMSecsSinceEpoch() + 60000);
    QVERIFY(m_adapter->inputLeaseActive());

    m_transport->setAvailable(false);
    QVERIFY(!m_adapter->inputLeaseActive());
    QCOMPARE(m_adapter->inputLeaseStatus(), QStringLiteral("unconfirmed"));
    QCOMPARE(m_transport->leasePurposes.size(), 1);

    m_transport->setAvailable(true);
    QCOMPARE(m_transport->leasePurposes.size(), 1);
    m_transport->sendState(m_transport->stateRequests.last(), state(2));
    QCOMPARE(m_transport->leasePurposes.size(), 2);
    QVERIFY(!m_adapter->inputLeaseActive());

    m_transport->finish(
        m_transport->lastId, QStringLiteral("applied"), QJsonObject(),
        QStringLiteral("new-lease"),
        QDateTime::currentMSecsSinceEpoch() + 60000);
    QVERIFY(m_adapter->inputLeaseActive());
}

void TestPowerdDisplayAdapter::rejectedRenewalClearsActiveLease()
{
    m_transport->setAvailable(true);
    m_transport->sendState(m_transport->stateRequests.last(), state(1));
    m_adapter->acquireInputLease(QStringLiteral("tutorial"), 60000);
    m_transport->finish(
        m_transport->lastId, QStringLiteral("applied"), QJsonObject(),
        QStringLiteral("lease-1"),
        QDateTime::currentMSecsSinceEpoch() + 60000);
    QVERIFY(m_adapter->inputLeaseActive());

    m_adapter->renewInputLease();
    m_transport->finish(
        m_transport->lastId, QStringLiteral("rejected"), QJsonObject(),
        QString(), 0, QStringLiteral("lease expired"));
    QVERIFY(!m_adapter->inputLeaseActive());
    QCOMPARE(m_adapter->inputLeaseStatus(), QStringLiteral("unconfirmed"));
}

void TestPowerdDisplayAdapter::finalizedDisplayDbusContractBinds()
{
    PowerdNamedDisplayTransport transport;
    transport.m_serviceOwned = true;
    transport.m_ownerGeneration = 1;
    transport.m_requireSignalConnection = false;
    QVERIFY(transport.parseIntrospection(
        finalizedDisplayIntrospection(), 1));
    QCOMPARE(transport.m_stateMethod.name,
             QStringLiteral("GetDisplayState"));
    QCOMPARE(transport.m_policyMethod.name,
             QStringLiteral("SetDisplayPolicy"));
    QCOMPARE(transport.m_displayMethod.name,
             QStringLiteral("RequestDisplayState"));
    QCOMPARE(transport.m_acquireLeaseMethod.name,
             QStringLiteral("AcquireDisplayInputLease"));
    QCOMPARE(transport.m_renewLeaseMethod.name,
             QStringLiteral("RenewDisplayInputLease"));
    QCOMPARE(transport.m_releaseLeaseMethod.name,
             QStringLiteral("ReleaseDisplayInputLease"));
    QCOMPARE(transport.m_displayMethod.arguments.at(0).type,
             QStringLiteral("b"));
    QVERIFY(transport.available());
}

void TestPowerdDisplayAdapter::displayOffExpiresLeaseUntilWake()
{
    m_transport->setAvailable(true);
    m_transport->sendState(
        m_transport->stateRequests.last(), state(1, false));
    m_adapter->acquireInputLease(QStringLiteral("tutorial"), 20);
    m_transport->finish(
        m_transport->lastId, QStringLiteral("applied"), QJsonObject(),
        QStringLiteral("display-off-lease"),
        QDateTime::currentMSecsSinceEpoch() + 20);

    QTRY_VERIFY_WITH_TIMEOUT(
        !m_adapter->inputLeaseActive(), 200);
    QCOMPARE(m_adapter->inputLeaseStatus(), QStringLiteral("unconfirmed"));

    m_transport->sendStateSignal(state(2, true));
    QCOMPARE(m_transport->leasePurposes.size(), 2);
}

void TestPowerdDisplayAdapter::acquirePendingReleaseCleansLateServerLease()
{
    m_transport->setAvailable(true);
    m_transport->sendState(
        m_transport->stateRequests.last(), state(1));
    m_adapter->acquireInputLease(
        QStringLiteral("tutorial"), 60000);
    const quint64 acquireId = m_transport->lastId;

    m_adapter->releaseInputLease();
    QCOMPARE(m_adapter->inputLeaseStatus(),
             QStringLiteral("released"));
    m_transport->finish(
        acquireId, QStringLiteral("applied"), QJsonObject(),
        QStringLiteral("cancelled-lease"),
        QDateTime::currentMSecsSinceEpoch() + 60000);

    QCOMPARE(m_transport->releasedLeaseIds.last(),
             QStringLiteral("cancelled-lease"));
    QVERIFY(!m_adapter->inputLeaseActive());
}

void TestPowerdDisplayAdapter::oldTimeoutCannotClearNewerLease()
{
    m_transport->setAvailable(true);
    m_transport->sendState(
        m_transport->stateRequests.last(), state(1));
    m_adapter->setRequestTimeoutMs(1000);

    m_adapter->acquireInputLease(QStringLiteral("old"), 60000);
    const quint64 oldAcquireId = m_transport->lastId;
    m_adapter->acquireInputLease(QStringLiteral("new"), 60000);
    const quint64 newAcquireId = m_transport->lastId;

    m_transport->finish(
        newAcquireId, QStringLiteral("applied"), QJsonObject(),
        QStringLiteral("new-lease"),
        QDateTime::currentMSecsSinceEpoch() + 60000);
    QCOMPARE(m_adapter->inputLeaseId(), QStringLiteral("new-lease"));

    m_adapter->requestTimedOut(oldAcquireId);
    QCOMPARE(m_adapter->inputLeaseId(), QStringLiteral("new-lease"));
    QVERIFY(m_adapter->inputLeaseActive());

    m_transport->finish(
        oldAcquireId, QStringLiteral("applied"), QJsonObject(),
        QStringLiteral("old-server-lease"),
        QDateTime::currentMSecsSinceEpoch() + 60000);
    QCOMPARE(m_transport->releasedLeaseIds.last(),
             QStringLiteral("old-server-lease"));
    QCOMPARE(m_adapter->inputLeaseId(), QStringLiteral("new-lease"));
}

void TestPowerdDisplayAdapter::ownerReplacementIsAtomicAndRejectsStaleIntrospection()
{
    PowerdNamedDisplayTransport transport;
    transport.m_serviceOwned = true;
    transport.m_ownerGeneration = 1;
    transport.m_requireSignalConnection = false;
    QVERIFY(transport.parseIntrospection(
        finalizedDisplayIntrospection(), 1));
    QVERIFY(transport.available());

    QSignalSpy availability(
        &transport, &PowerdDisplayTransport::availabilityChanged);
    transport.onServiceOwnerChanged(
        QStringLiteral("org.bolideos.powerd"),
        QStringLiteral(":1.10"), QStringLiteral(":1.11"));
    QVERIFY(!transport.available());
    QVERIFY(availability.count() >= 1);
    QVERIFY(!availability.last().last().toBool());

    QVERIFY(!transport.parseIntrospection(
        finalizedDisplayIntrospection(), 1));
    QVERIFY(!transport.available());
    QVERIFY(transport.parseIntrospection(
        finalizedDisplayIntrospection(),
        transport.m_ownerGeneration));
    QVERIFY(transport.available());
}

void TestPowerdDisplayAdapter::malformedDisplaySignaturesStayUnavailable()
{
    PowerdNamedDisplayTransport transport;
    transport.m_serviceOwned = true;
    transport.m_ownerGeneration = 1;
    transport.m_requireSignalConnection = false;

    QString malformed = finalizedDisplayIntrospection();
    malformed.replace(
        QStringLiteral(
            "<method name=\"RequestDisplayState\">\n"
            "              <arg type=\"b\" direction=\"in\"/>"),
        QStringLiteral(
            "<method name=\"RequestDisplayState\">\n"
            "              <arg type=\"s\" direction=\"in\"/>"));
    QVERIFY(!transport.parseIntrospection(malformed, 1));
    QVERIFY(!transport.available());

    QString missingOutput = finalizedDisplayIntrospection();
    missingOutput.replace(
        QStringLiteral(
            "              <arg type=\"s\" direction=\"out\"/>\n"
            "            </method>\n"
            "            <method name=\"RequestDisplayState\">"),
        QStringLiteral(
            "            </method>\n"
            "            <method name=\"RequestDisplayState\">"));
    QVERIFY(!transport.parseIntrospection(missingOutput, 1));
    QVERIFY(!transport.available());
}

void TestPowerdDisplayAdapter::displaySignalIsRequiredAndMustConnect()
{
    PowerdNamedDisplayTransport noSignal;
    noSignal.m_serviceOwned = true;
    noSignal.m_ownerGeneration = 1;
    noSignal.m_requireSignalConnection = false;
    QString xml = finalizedDisplayIntrospection();
    xml.replace(
        QStringLiteral(
            "            <signal name=\"DisplayStateChanged\">\n"
            "              <arg type=\"s\"/>\n"
            "            </signal>\n"),
        QString());
    QVERIFY(!noSignal.parseIntrospection(xml, 1));
    QVERIFY(!noSignal.available());

    PowerdNamedDisplayTransport failedConnection;
    failedConnection.m_serviceOwned = true;
    failedConnection.m_ownerGeneration = 1;
    failedConnection.m_requireSignalConnection = true;
    failedConnection.m_forceSignalConnectionFailure = true;
    QVERIFY(!failedConnection.parseIntrospection(
        finalizedDisplayIntrospection(), 1));
    QVERIFY(!failedConnection.available());
}

void TestPowerdDisplayAdapter::actualPowerdXmlMatchesWhenShipped()
{
    QFile file(QStringLiteral(BOLIDE_POWERD_XML_PATH));
    QVERIFY2(file.open(QIODevice::ReadOnly),
             qPrintable(file.errorString()));
    const QString xml = QString::fromUtf8(file.readAll());

    PowerdNamedDisplayTransport transport;
    transport.m_serviceOwned = true;
    transport.m_ownerGeneration = 1;
    transport.m_requireSignalConnection = false;
    QVERIFY(transport.parseIntrospection(xml, 1));
    QVERIFY(transport.available());
    QCOMPARE(transport.m_stateMethod.interface,
             transport.m_policyMethod.interface);
    QCOMPARE(transport.m_stateMethod.interface,
             transport.m_displayMethod.interface);
    QCOMPARE(transport.m_stateMethod.interface,
             transport.m_acquireLeaseMethod.interface);
    QCOMPARE(transport.m_stateMethod.interface,
             transport.m_renewLeaseMethod.interface);
    QCOMPARE(transport.m_stateMethod.interface,
             transport.m_releaseLeaseMethod.interface);
    QCOMPARE(transport.m_stateSignalInterface,
             transport.m_stateMethod.interface);
}

void TestPowerdDisplayAdapter::liveOperationResultShapesAreTruthful()
{
    m_transport->setAvailable(true);
    m_transport->sendState(
        m_transport->stateRequests.last(), state(1));

    m_adapter->setTapEnabled(true);
    const quint64 rejectedId = m_transport->lastId;
    QJsonObject rejected;
    rejected[QStringLiteral("outcome")] = QStringLiteral("rejected");
    rejected[QStringLiteral("retryable")] = true;
    rejected[QStringLiteral("error")] =
        QStringLiteral("profile denied tap");
    emit m_transport->operationFinished(rejectedId, rejected);
    QCOMPARE(m_adapter->stateStatus(), QStringLiteral("fault"));
    QVERIFY(m_adapter->retryable());
    QVERIFY(!m_adapter->tapEnabled());

    m_adapter->setTapEnabled(true);
    const quint64 unknownId = m_transport->lastId;
    QJsonObject unknown;
    unknown[QStringLiteral("outcome")] = QStringLiteral("unknown");
    unknown[QStringLiteral("retryable")] = true;
    unknown[QStringLiteral("error")] =
        QStringLiteral("powerd reply lost");
    emit m_transport->operationFinished(unknownId, unknown);
    QCOMPARE(m_adapter->stateStatus(), QStringLiteral("unknown"));
    QVERIFY(m_adapter->retryable());
    QVERIFY(!m_adapter->stateKnown());

    m_adapter->setTapEnabled(true);
    const quint64 appliedId = m_transport->lastId;
    QJsonObject applied;
    applied[QStringLiteral("outcome")] = QStringLiteral("applied");
    applied[QStringLiteral("retryable")] = false;
    applied[QStringLiteral("state")] = state(2, true, true);
    emit m_transport->operationFinished(appliedId, applied);
    QCOMPARE(m_adapter->stateStatus(), QStringLiteral("applied"));
    QVERIFY(!m_adapter->retryable());
    QVERIFY(m_adapter->stateKnown());
    QVERIFY(m_adapter->tapEnabled());

    m_adapter->acquireInputLease(QStringLiteral("settings"), 60000);
    const quint64 leaseId = m_transport->lastId;
    QJsonObject leaseApplied;
    leaseApplied[QStringLiteral("outcome")] =
        QStringLiteral("applied");
    leaseApplied[QStringLiteral("retryable")] = false;
    leaseApplied[QStringLiteral("lease_id")] =
        QStringLiteral("lease-live-shape");
    leaseApplied[QStringLiteral("expires_at_ms")] =
        static_cast<double>(
            QDateTime::currentMSecsSinceEpoch() + 60000);
    emit m_transport->operationFinished(leaseId, leaseApplied);
    QCOMPARE(m_adapter->inputLeaseId(),
             QStringLiteral("lease-live-shape"));
    QVERIFY(m_adapter->inputLeaseActive());
}

QTEST_MAIN(TestPowerdDisplayAdapter)

#include "tst_powerddisplayadapter.moc"
