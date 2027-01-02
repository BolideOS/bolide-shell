#include "powerddisplayadapter.h"
#include "powerddisplaytransport.h"

#include <QDateTime>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonValue>
#include <QSet>
#include <climits>
#include <cstdint>
#include <cmath>

namespace {
constexpr int DEFAULT_REQUEST_TIMEOUT_MS = 5000;
constexpr int MIN_LEASE_TTL_MS = 1000;
constexpr int MAX_LEASE_TTL_MS = 5 * 60 * 1000;
}

PowerdDisplayAdapter::PowerdDisplayAdapter(
    PowerdDisplayTransport *transport, QObject *parent)
    : QObject(parent)
    , m_transport(transport)
    , m_latestStateRequest(0)
    , m_requestTimeoutMs(DEFAULT_REQUEST_TIMEOUT_MS)
    , m_serviceAvailable(transport && transport->available())
    , m_stateKnown(false)
    , m_inputPolicySupported(true)
    , m_wakeGesturesSupported(true)
    , m_telemetryKnown(false)
    , m_telemetryGeneration(-1)
    , m_batteryKnown(false)
    , m_stateStatus(QStringLiteral("unknown"))
    , m_retryable(false)
    , m_batteryLevel(-1)
    , m_charging(false)
    , m_chargerConnected(false)
    , m_chargingVisualActive(false)
    , m_displayOn(false)
    , m_displayState(QStringLiteral("unknown"))
    , m_aodEnabled(false)
    , m_tiltEnabled(false)
    , m_tapEnabled(false)
    , m_blankPolicy(QStringLiteral("unknown"))
    , m_touchDiagnostics(QStringLiteral("unknown"))
    , m_inputLeaseRequested(false)
    , m_inputLeaseStatus(QStringLiteral("released"))
    , m_reacquireAfterState(false)
    , m_releasePending(false)
    , m_reacquireQueued(false)
    , m_desiredLeaseTtlMs(0)
    , m_leaseGeneration(0)
    , m_inputLeaseExpiresAtMs(0)
    , m_inputLeaseTtlMs(0)
    , m_leaseRenewalTimer(new QTimer(this))
    , m_stateGeneration(-1)
    , m_faultGeneration(-1)
{
    m_leaseRenewalTimer->setSingleShot(true);
    connect(m_leaseRenewalTimer, &QTimer::timeout,
            this, &PowerdDisplayAdapter::onInputLeaseTimer);

    if (!m_transport) {
        markFault(QStringLiteral("powerd display transport unavailable"));
        return;
    }

    connect(m_transport, &PowerdDisplayTransport::availabilityChanged,
            this, &PowerdDisplayAdapter::onAvailabilityChanged);
    connect(m_transport, &PowerdDisplayTransport::stateReceived,
            this, &PowerdDisplayAdapter::onStateReceived);
    connect(m_transport, &PowerdDisplayTransport::stateChanged,
            this, &PowerdDisplayAdapter::onStateChanged);
    connect(m_transport, &PowerdDisplayTransport::operationFinished,
            this, &PowerdDisplayAdapter::onOperationFinished);

    if (m_serviceAvailable)
        refresh();
}

bool PowerdDisplayAdapter::serviceAvailable() const
{
    return m_serviceAvailable;
}

bool PowerdDisplayAdapter::stateKnown() const
{
    return m_stateKnown;
}

bool PowerdDisplayAdapter::inputPolicySupported() const
{
    return m_inputPolicySupported;
}

bool PowerdDisplayAdapter::wakeGesturesSupported() const
{
    return m_wakeGesturesSupported;
}

bool PowerdDisplayAdapter::telemetryKnown() const
{
    return m_telemetryKnown;
}

qint64 PowerdDisplayAdapter::telemetryGeneration() const
{
    return m_telemetryGeneration;
}

bool PowerdDisplayAdapter::batteryKnown() const
{
    return m_batteryKnown;
}

QString PowerdDisplayAdapter::stateStatus() const
{
    return m_stateStatus;
}

QString PowerdDisplayAdapter::fault() const
{
    return m_fault;
}

bool PowerdDisplayAdapter::retryable() const
{
    return m_retryable;
}

int PowerdDisplayAdapter::batteryLevel() const
{
    return m_batteryLevel;
}

bool PowerdDisplayAdapter::charging() const
{
    return m_charging;
}

bool PowerdDisplayAdapter::chargerConnected() const
{
    return m_chargerConnected;
}

bool PowerdDisplayAdapter::chargingVisualActive() const
{
    return m_chargingVisualActive;
}

bool PowerdDisplayAdapter::displayOn() const
{
    return m_displayOn;
}

QString PowerdDisplayAdapter::displayState() const
{
    return m_displayState;
}

bool PowerdDisplayAdapter::aodEnabled() const
{
    return m_aodEnabled;
}

bool PowerdDisplayAdapter::tiltEnabled() const
{
    return m_tiltEnabled;
}

bool PowerdDisplayAdapter::tapEnabled() const
{
    return m_tapEnabled;
}

QString PowerdDisplayAdapter::blankPolicy() const
{
    return m_blankPolicy;
}

QString PowerdDisplayAdapter::touchDiagnostics() const
{
    return m_touchDiagnostics;
}

QString PowerdDisplayAdapter::inputLeaseId() const
{
    return m_inputLeaseId;
}

bool PowerdDisplayAdapter::inputLeaseActive() const
{
    return !m_inputLeaseId.isEmpty();
}

QString PowerdDisplayAdapter::inputLeaseStatus() const
{
    return m_inputLeaseStatus;
}

qint64 PowerdDisplayAdapter::stateGeneration() const
{
    return m_stateGeneration;
}

void PowerdDisplayAdapter::refresh()
{
    if (!m_transport || !m_serviceAvailable) {
        markUnknown(QStringLiteral("powerd display service unavailable"));
        return;
    }

    const quint64 requestId = m_transport->requestState();
    m_latestStateRequest = requestId;
    if (!beginRequest(requestId, Operation::State))
        markFault(QStringLiteral("powerd state request could not be started"));
}

void PowerdDisplayAdapter::setAodEnabled(bool enabled)
{
    QJsonObject policy;
    policy[QStringLiteral("aod_enabled")] = enabled;
    if (!m_serviceAvailable) {
        markUnknown(QStringLiteral("powerd display service unavailable"));
        return;
    }
    const quint64 requestId = m_transport
        ? m_transport->setPolicy(policy) : 0;
    if (!beginRequest(requestId, Operation::Policy))
        markFault(QStringLiteral("AOD request could not be started"));
}

void PowerdDisplayAdapter::setTiltEnabled(bool enabled)
{
    QJsonObject policy;
    policy[QStringLiteral("tilt_enabled")] = enabled;
    if (!m_serviceAvailable) {
        markUnknown(QStringLiteral("powerd display service unavailable"));
        return;
    }
    const quint64 requestId = m_transport
        ? m_transport->setPolicy(policy) : 0;
    if (!beginRequest(requestId, Operation::Policy))
        markFault(QStringLiteral("tilt request could not be started"));
}

void PowerdDisplayAdapter::setTapEnabled(bool enabled)
{
    QJsonObject policy;
    policy[QStringLiteral("tap_enabled")] = enabled;
    if (!m_serviceAvailable) {
        markUnknown(QStringLiteral("powerd display service unavailable"));
        return;
    }
    const quint64 requestId = m_transport
        ? m_transport->setPolicy(policy) : 0;
    if (!beginRequest(requestId, Operation::Policy))
        markFault(QStringLiteral("tap request could not be started"));
}

void PowerdDisplayAdapter::setBlankPolicy(const QString &policyName)
{
    QJsonObject policy;
    policy[QStringLiteral("blank_policy")] = policyName;
    if (!m_serviceAvailable) {
        markUnknown(QStringLiteral("powerd display service unavailable"));
        return;
    }
    const quint64 requestId = m_transport
        ? m_transport->setPolicy(policy) : 0;
    if (!beginRequest(requestId, Operation::Policy))
        markFault(QStringLiteral("blank policy request could not be started"));
}

void PowerdDisplayAdapter::requestDisplayOn()
{
    if (!m_serviceAvailable) {
        markUnknown(QStringLiteral("powerd display service unavailable"));
        return;
    }
    const quint64 requestId = m_transport
        ? m_transport->requestDisplay(true) : 0;
    if (!beginRequest(requestId, Operation::Display))
        markFault(QStringLiteral("display-on request could not be started"));
}

void PowerdDisplayAdapter::requestDisplayOff()
{
    if (!m_serviceAvailable) {
        markUnknown(QStringLiteral("powerd display service unavailable"));
        return;
    }
    const quint64 requestId = m_transport
        ? m_transport->requestDisplay(false) : 0;
    if (!beginRequest(requestId, Operation::Display))
        markFault(QStringLiteral("display-off request could not be started"));
}

void PowerdDisplayAdapter::acquireInputLease(
    const QString &purpose, int ttlMs)
{
    const int boundedTtl = qBound(MIN_LEASE_TTL_MS, ttlMs, MAX_LEASE_TTL_MS);
    if (purpose.trimmed().isEmpty()) {
        markFault(QStringLiteral("input lease purpose is required"));
        return;
    }

    m_inputLeaseRequested = true;
    m_desiredLeasePurpose = purpose.trimmed();
    m_desiredLeaseTtlMs = boundedTtl;
    setInputLeaseStatus(QStringLiteral("requested"));

    if (!m_inputLeaseId.isEmpty()) {
        if (m_inputLeasePurpose == m_desiredLeasePurpose
                && m_inputLeaseTtlMs == m_desiredLeaseTtlMs) {
            renewInputLease();
            return;
        }
        m_reacquireQueued = true;
        releaseForReacquire();
        return;
    }

    if (!m_serviceAvailable || m_releasePending) {
        markUnknown(QStringLiteral("input lease requested; waiting for powerd"));
        return;
    }
    requestDesiredInputLease();
}

void PowerdDisplayAdapter::renewInputLease()
{
    if (m_inputLeaseId.isEmpty() || !m_serviceAvailable
            || m_releasePending)
        return;
    ++m_leaseGeneration;
    const quint64 requestId = m_transport
        ? m_transport->renewInputLease(m_inputLeaseId, m_inputLeaseTtlMs)
        : 0;
    if (!beginRequest(requestId, Operation::RenewLease,
                      m_leaseGeneration)) {
        markLeaseUnconfirmed(
            QStringLiteral("input lease renewal could not be started"));
    }
}

void PowerdDisplayAdapter::releaseInputLease()
{
    m_leaseRenewalTimer->stop();
    ++m_leaseGeneration;
    m_inputLeaseRequested = false;
    m_reacquireQueued = false;
    m_desiredLeasePurpose.clear();
    m_desiredLeaseTtlMs = 0;
    if (m_inputLeaseId.isEmpty()) {
        m_inputLeasePurpose.clear();
        m_inputLeaseExpiresAtMs = 0;
        setInputLeaseStatus(QStringLiteral("released"));
        return;
    }
    if (!m_serviceAvailable) {
        markLeaseUnconfirmed(
            QStringLiteral("input lease release deferred; powerd unavailable"));
        return;
    }
    m_releasePending = true;
    setInputLeaseStatus(QStringLiteral("releasing"));
    const quint64 requestId = m_transport
        ? m_transport->releaseInputLease(m_inputLeaseId) : 0;
    if (!beginRequest(requestId, Operation::ReleaseLease,
                      m_leaseGeneration)) {
        markLeaseUnconfirmed(
            QStringLiteral("input lease release outcome is unknown"));
    }
}

void PowerdDisplayAdapter::setRequestTimeoutMs(int timeoutMs)
{
    m_requestTimeoutMs = qMax(1, timeoutMs);
}

void PowerdDisplayAdapter::onAvailabilityChanged(bool available)
{
    if (m_serviceAvailable == available)
        return;
    m_serviceAvailable = available;
    emit serviceAvailableChanged();
    if (available) {
        m_reacquireAfterState = m_inputLeaseRequested;
        refresh();
    } else {
        ++m_leaseGeneration;
        invalidatePendingRequests();
        if (m_stateGeneration != -1) {
            m_stateGeneration = -1;
            emit stateGenerationChanged();
        }
        m_faultGeneration = -1;
        m_leaseRenewalTimer->stop();
        m_releasePending = false;
        setInputLease(QString(), 0);
        setInputLeaseStatus(
            m_inputLeaseRequested ? QStringLiteral("unconfirmed")
                                  : QStringLiteral("released"));
        clearTelemetry();
        if (m_displayOn) {
            m_displayOn = false;
            emit displayOnChanged();
        }
        if (m_displayState != QLatin1String("unknown")) {
            m_displayState = QStringLiteral("unknown");
            emit displayStateChanged();
        }
        if (m_aodEnabled) {
            m_aodEnabled = false;
            emit aodEnabledChanged();
        }
        if (m_tiltEnabled) {
            m_tiltEnabled = false;
            emit tiltEnabledChanged();
        }
        if (m_tapEnabled) {
            m_tapEnabled = false;
            emit tapEnabledChanged();
        }
        if (m_blankPolicy != QLatin1String("unknown")) {
            m_blankPolicy = QStringLiteral("unknown");
            emit blankPolicyChanged();
        }
        if (m_retryable) {
            m_retryable = false;
            emit retryableChanged();
        }
        if (m_touchDiagnostics != QLatin1String("unknown")) {
            m_touchDiagnostics = QStringLiteral("unknown");
            emit touchDiagnosticsChanged();
        }
        markUnknown(QStringLiteral(
            "powerd unavailable; input lease outcome is unknown"));
    }
}

void PowerdDisplayAdapter::onStateReceived(
    quint64 requestId, const QJsonObject &state)
{
    if (requestId != m_latestStateRequest)
        return;
    finishRequest(requestId);
    applyState(state);
    if (m_stateKnown && m_reacquireAfterState) {
        m_reacquireAfterState = false;
        if (m_inputLeaseRequested && m_inputLeaseId.isEmpty())
            requestDesiredInputLease();
    }
}

void PowerdDisplayAdapter::onStateChanged(const QJsonObject &state)
{
    applyState(state);
    if (m_stateKnown && m_reacquireAfterState) {
        m_reacquireAfterState = false;
        if (m_inputLeaseRequested && m_inputLeaseId.isEmpty())
            requestDesiredInputLease();
    }
}

void PowerdDisplayAdapter::onOperationFinished(
    quint64 requestId, const QJsonObject &result)
{
    const auto it = m_pending.constFind(requestId);
    if (it == m_pending.constEnd())
        return;
    const PendingRequest pending = *it;
    const Operation operation = pending.operation;
    finishRequest(requestId);

    QString outcome = result.value(
        QStringLiteral("outcome")).toString(QStringLiteral("unknown"));
    static const QSet<QString> acceptedOutcomes = {
        QStringLiteral("applied"),
        QStringLiteral("rejected"),
        QStringLiteral("unknown")
    };
    if (!acceptedOutcomes.contains(outcome))
        outcome = QStringLiteral("unknown");
    const QString error = result.value(
        QStringLiteral("error")).toString(QStringLiteral("operation failed"));
    const QJsonValue retryableValue =
        result.value(QStringLiteral("retryable"));
    const bool retryable = outcome == QLatin1String("applied")
        ? false
        : (retryableValue.isBool() ? retryableValue.toBool() : false);
    if (m_retryable != retryable) {
        m_retryable = retryable;
        emit retryableChanged();
    }
    const bool staleLeaseOperation =
        (operation == Operation::AcquireLease
         || operation == Operation::RenewLease
         || operation == Operation::ReleaseLease)
        && pending.leaseGeneration != m_leaseGeneration;
    if (operation == Operation::CleanupLease) {
        if (outcome != QLatin1String("applied"))
            markUnknown(error);
        return;
    }
    if (operation == Operation::AcquireLease
            && outcome == QLatin1String("applied")
            && (staleLeaseOperation || !m_inputLeaseRequested)) {
        const QString leaseId =
            result.value(QStringLiteral("lease_id")).toString();
        releaseStaleLease(leaseId);
        return;
    }
    if (staleLeaseOperation)
        return;

    if (outcome == QLatin1String("rejected")) {
        if (operation == Operation::AcquireLease
                || operation == Operation::RenewLease
                || operation == Operation::ReleaseLease) {
            markLeaseUnconfirmed(error);
        } else {
            markFault(error);
        }
        return;
    }
    if (outcome != QLatin1String("applied")) {
        if (operation == Operation::AcquireLease
                || operation == Operation::RenewLease
                || operation == Operation::ReleaseLease) {
            markLeaseUnconfirmed(error);
        } else {
            markUnknown(error);
        }
        return;
    }

    const QJsonObject state = result.value(
        QStringLiteral("state")).toObject();
    if (!state.isEmpty())
        applyState(state);

    if (operation == Operation::AcquireLease) {
        const QString leaseId =
            result.value(QStringLiteral("lease_id")).toString();
        const qint64 expiresAtMs = static_cast<qint64>(
            result.value(QStringLiteral("expires_at_ms")).toDouble(0));
        if (leaseId.isEmpty() || expiresAtMs <= 0) {
            markLeaseUnconfirmed(
                QStringLiteral("powerd did not return a verified input lease"));
            return;
        }
        setInputLease(leaseId, expiresAtMs);
        m_inputLeasePurpose = m_desiredLeasePurpose;
        m_inputLeaseTtlMs = m_desiredLeaseTtlMs;
        m_inputLeaseRequested = true;
        m_reacquireQueued = false;
        setInputLeaseStatus(QStringLiteral("active"));
    } else if (operation == Operation::RenewLease) {
        const qint64 expiresAtMs = static_cast<qint64>(
            result.value(QStringLiteral("expires_at_ms")).toDouble(0));
        if (expiresAtMs <= 0) {
            markLeaseUnconfirmed(
                QStringLiteral("powerd did not verify renewed lease expiry"));
            return;
        }
        setInputLease(m_inputLeaseId, expiresAtMs);
        setInputLeaseStatus(QStringLiteral("active"));
    } else if (operation == Operation::ReleaseLease) {
        setInputLease(QString(), 0);
        m_inputLeasePurpose.clear();
        m_inputLeaseTtlMs = 0;
        m_releasePending = false;
        setInputLeaseStatus(QStringLiteral("released"));
        if (m_reacquireQueued && m_inputLeaseRequested) {
            m_reacquireQueued = false;
            requestDesiredInputLease();
        }
    } else if (state.isEmpty()) {
        refresh();
    }
}

bool PowerdDisplayAdapter::beginRequest(
    quint64 requestId, Operation operation, quint64 leaseGeneration)
{
    if (requestId == 0 || !m_serviceAvailable)
        return false;
    QTimer *timer = new QTimer(this);
    timer->setSingleShot(true);
    connect(timer, &QTimer::timeout, this, [this, requestId]() {
        requestTimedOut(requestId);
    });
    m_pending.insert(
        requestId,
        PendingRequest{operation, timer, leaseGeneration});
    timer->start(m_requestTimeoutMs);
    emit operationStateChanged();
    return true;
}

void PowerdDisplayAdapter::finishRequest(quint64 requestId)
{
    const auto it = m_pending.find(requestId);
    if (it == m_pending.end())
        return;
    if (it->timer) {
        it->timer->stop();
        it->timer->deleteLater();
    }
    m_pending.erase(it);
    if (requestId == m_latestStateRequest)
        m_latestStateRequest = 0;
    emit operationStateChanged();
}

void PowerdDisplayAdapter::requestTimedOut(quint64 requestId)
{
    const auto constIt = m_pending.constFind(requestId);
    if (constIt == m_pending.constEnd())
        return;
    const PendingRequest pending = *constIt;
    const Operation operation = pending.operation;

    if (operation == Operation::AcquireLease) {
        auto it = m_pending.find(requestId);
        if (it->timer) {
            it->timer->stop();
            it->timer->deleteLater();
            it->timer = nullptr;
        }
        if (pending.leaseGeneration == m_leaseGeneration) {
            ++m_leaseGeneration;
            markLeaseUnconfirmed(
                QStringLiteral("powerd input lease acquire timed out"));
        }
        return;
    }

    finishRequest(requestId);
    if (operation == Operation::RenewLease
            || operation == Operation::ReleaseLease) {
        if (pending.leaseGeneration != m_leaseGeneration)
            return;
        ++m_leaseGeneration;
        markLeaseUnconfirmed(
            QStringLiteral("powerd display lease request timed out"));
    } else if (operation == Operation::CleanupLease) {
        markUnknown(
            QStringLiteral("stale input lease cleanup timed out"));
    } else {
        markUnknown(QStringLiteral("powerd display request timed out"));
    }
}

void PowerdDisplayAdapter::applyState(const QJsonObject &state)
{
    const QJsonValue generationValue =
        state.value(QStringLiteral("generation"));
    const double generationNumber =
        generationValue.isDouble() ? generationValue.toDouble()
                                   : -1.0;
    if (!generationValue.isDouble()
            || generationNumber < 0
            || generationNumber > static_cast<double>(INT64_MAX)
            || std::floor(generationNumber) != generationNumber) {
        markUnknown(QStringLiteral("powerd display generation is invalid"));
        return;
    }
    const qint64 generation =
        static_cast<qint64>(generationNumber);
    if (m_stateGeneration >= 0 && generation < m_stateGeneration)
        return;

    if (m_stateGeneration != generation) {
        m_stateGeneration = generation;
        emit stateGenerationChanged();
    }

    const auto malformed = [this, generation](const QString &reason) {
        m_faultGeneration = generation;
        markUnknown(reason);
    };

    const QString stateStatus = state.value(
        QStringLiteral("state_status")).toString().toLower();
    static const QSet<QString> acceptedStatuses = {
        QStringLiteral("applied"),
        QStringLiteral("transitioning"),
        QStringLiteral("unknown"),
        QStringLiteral("fault")
    };
    if (!state.contains(QStringLiteral("state_status"))
            || !acceptedStatuses.contains(stateStatus)) {
        malformed(QStringLiteral("powerd display state_status is invalid"));
        return;
    }

    const QJsonObject display = state.value(
        QStringLiteral("display")).toObject();
    // Older powerd builds omit the key and always support input policy.
    const QJsonValue inputPolicyValue =
        state.value(QStringLiteral("input_policy_supported"));
    const bool inputPolicySupported =
        !inputPolicyValue.isBool() || inputPolicyValue.toBool();
    if (m_inputPolicySupported != inputPolicySupported) {
        m_inputPolicySupported = inputPolicySupported;
        emit inputPolicySupportedChanged();
    }
    // Tilt and tap wake come with the input policy, or on their own.
    const bool wakeGesturesSupported = inputPolicySupported
        || state.value(QStringLiteral("wake_gestures_supported")).toBool();
    if (m_wakeGesturesSupported != wakeGesturesSupported) {
        m_wakeGesturesSupported = wakeGesturesSupported;
        emit wakeGesturesSupportedChanged();
    }
    const QJsonObject battery = state.value(
        QStringLiteral("battery")).toObject();
    const auto valueFor = [&state](const QJsonObject &nested,
                                    const QString &topLevelKey,
                                    const QString &nestedKey) {
        return state.contains(topLevelKey)
            ? state.value(topLevelKey) : nested.value(nestedKey);
    };
    const QJsonValue batteryLevelValue = valueFor(
        battery, QStringLiteral("battery_level"), QStringLiteral("level"));
    const QJsonValue chargingValue = valueFor(
        battery, QStringLiteral("charging"), QStringLiteral("charging"));
    const QJsonValue chargerConnectedValue = valueFor(
        battery, QStringLiteral("charger_connected"),
        QStringLiteral("charger_connected"));

    const double batteryNumber = batteryLevelValue.toDouble(-101);
    const bool telemetryValid =
        batteryLevelValue.isDouble()
        && chargingValue.isBool()
        && chargerConnectedValue.isBool()
        && std::floor(batteryNumber) == batteryNumber
        && batteryNumber >= -1
        && batteryNumber <= 100
        && (!chargingValue.toBool()
            || chargerConnectedValue.toBool());

    if (telemetryValid) {
        if (m_telemetryGeneration != generation) {
            m_telemetryGeneration = generation;
            emit telemetryGenerationChanged();
        }
        if (!m_telemetryKnown) {
            m_telemetryKnown = true;
            emit telemetryKnownChanged();
        }
        const int batteryLevel = static_cast<int>(batteryNumber);
        const bool charging = chargingValue.toBool();
        const bool chargerConnected = chargerConnectedValue.toBool();
        if (m_batteryLevel != batteryLevel) {
            m_batteryLevel = batteryLevel;
            emit batteryLevelChanged();
        }
        const bool batteryKnown = batteryLevel >= 0;
        if (m_batteryKnown != batteryKnown) {
            m_batteryKnown = batteryKnown;
            emit batteryKnownChanged();
        }
        if (m_charging != charging) {
            m_charging = charging;
            emit chargingChanged();
        }
        if (m_chargerConnected != chargerConnected) {
            m_chargerConnected = chargerConnected;
            emit chargerConnectedChanged();
        }
        updateChargingVisualActive();
    } else {
        clearTelemetry();
    }

    const QJsonValue touchValue =
        state.value(QStringLiteral("touch_diagnostics"));
    if (!touchValue.isUndefined()) {
        QString touchDiagnostics;
        if (touchValue.isString()) {
            touchDiagnostics = touchValue.toString().trimmed();
        } else if (touchValue.isObject() || touchValue.isArray()) {
            touchDiagnostics = QString::fromUtf8(
                QJsonDocument(touchValue.isObject()
                                  ? QJsonDocument(touchValue.toObject())
                                  : QJsonDocument(touchValue.toArray()))
                    .toJson(QJsonDocument::Compact));
        } else {
            malformed(QStringLiteral(
                "powerd touch diagnostics are malformed"));
            return;
        }
        if (touchDiagnostics.isEmpty()) {
            malformed(QStringLiteral(
                "powerd touch diagnostics are empty"));
            return;
        }
        if (m_touchDiagnostics != touchDiagnostics) {
            m_touchDiagnostics = touchDiagnostics;
            emit touchDiagnosticsChanged();
        }
    }

    const QJsonValue faultRetryableValue =
        state.value(QStringLiteral("fault_retryable"));
    if (!faultRetryableValue.isUndefined()
            && !faultRetryableValue.isBool()) {
        malformed(QStringLiteral(
            "powerd fault_retryable is malformed"));
        return;
    }
    const bool stateRetryable = stateStatus == QLatin1String("applied")
        ? false
        : (faultRetryableValue.isBool()
               ? faultRetryableValue.toBool() : false);
    if (m_stateStatus != stateStatus) {
        m_stateStatus = stateStatus;
        emit stateStatusChanged();
    }
    if (stateStatus != QLatin1String("applied")) {
        if (m_retryable != stateRetryable) {
            m_retryable = stateRetryable;
            emit retryableChanged();
        }
        if (m_stateKnown) {
            m_stateKnown = false;
            emit stateKnownChanged();
        }
        const QString reportedFault = state.value(
            QStringLiteral("fault")).toString().trimmed();
        if (stateStatus == QLatin1String("fault")) {
            m_faultGeneration = generation;
            const QString fault = reportedFault.isEmpty()
                ? QStringLiteral("powerd reported a display fault")
                : reportedFault;
            if (m_fault != fault) {
                m_fault = fault;
                emit faultChanged();
            }

        } else if (stateStatus == QLatin1String("transitioning")) {
            if (m_fault.isEmpty() && !reportedFault.isEmpty()) {
                m_fault = reportedFault;
                emit faultChanged();
            }
        } else if (!reportedFault.isEmpty() && m_fault != reportedFault) {
            m_fault = reportedFault;
            emit faultChanged();
        }
        return;
    }

    if (!m_fault.isEmpty() && generation <= m_faultGeneration) {
        m_stateStatus = QStringLiteral("fault");
        emit stateStatusChanged();
        if (m_stateKnown) {
            m_stateKnown = false;
            emit stateKnownChanged();
        }
        return;
    }

    const QJsonValue displayStateValue = valueFor(
        display, QStringLiteral("display_state"), QStringLiteral("state"));
    const QJsonValue displayOnValue = valueFor(
        display, QStringLiteral("display_on"), QStringLiteral("on"));
    const QJsonValue aodEnabledValue = valueFor(
        display, QStringLiteral("aod_enabled"),
        QStringLiteral("aod_enabled"));
    const QJsonValue tiltEnabledValue = valueFor(
        display, QStringLiteral("tilt_enabled"),
        QStringLiteral("tilt_enabled"));
    const QJsonValue tapEnabledValue = valueFor(
        display, QStringLiteral("tap_enabled"),
        QStringLiteral("tap_enabled"));
    const QJsonValue blankPolicyValue = valueFor(
        display, QStringLiteral("blank_policy"),
        QStringLiteral("blank_policy"));

    if (!displayStateValue.isString()
            || !displayOnValue.isBool()
            || !aodEnabledValue.isBool()
            || !tiltEnabledValue.isBool()
            || !tapEnabledValue.isBool()
            || !blankPolicyValue.isString()) {
        malformed(QStringLiteral(
            "powerd applied display state is malformed"));
        return;
    }

    const QString displayState = displayStateValue.toString().toLower();
    static const QSet<QString> displayStates = {
        QStringLiteral("on"), QStringLiteral("off"),
        QStringLiteral("ambient"), QStringLiteral("lpm")
    };
    if (!displayStates.contains(displayState)
            ) {
        malformed(QStringLiteral(
            "powerd applied display state is invalid"));
        return;
    }

    const bool displayOn = displayOnValue.toBool();
    const bool aodEnabled = aodEnabledValue.toBool();
    const bool tiltEnabled = tiltEnabledValue.toBool();
    const bool tapEnabled = tapEnabledValue.toBool();
    const QString blankPolicy = blankPolicyValue.toString().trimmed();
    if (blankPolicy.isEmpty()
            || blankPolicy == QLatin1String("unknown")
            || (displayState == QLatin1String("off") && displayOn)
            || (displayState != QLatin1String("off") && !displayOn)) {
        malformed(QStringLiteral(
            "powerd applied display state is inconsistent"));
        return;
    }
    if (m_displayOn != displayOn) {
        m_displayOn = displayOn;
        emit displayOnChanged();
    }
    if (m_displayState != displayState) {
        m_displayState = displayState;
        emit displayStateChanged();
    }
    if (m_aodEnabled != aodEnabled) {
        m_aodEnabled = aodEnabled;
        emit aodEnabledChanged();
    }
    if (m_tiltEnabled != tiltEnabled) {
        m_tiltEnabled = tiltEnabled;
        emit tiltEnabledChanged();
    }
    if (m_tapEnabled != tapEnabled) {
        m_tapEnabled = tapEnabled;
        emit tapEnabledChanged();
    }
    if (m_blankPolicy != blankPolicy) {
        m_blankPolicy = blankPolicy;
        emit blankPolicyChanged();
    }

    if (!m_stateKnown) {
        m_stateKnown = true;
        emit stateKnownChanged();
    }
    if (!m_fault.isEmpty()) {
        m_fault.clear();
        m_faultGeneration = -1;
        emit faultChanged();
    }
    if (m_retryable != stateRetryable) {
        m_retryable = stateRetryable;
        emit retryableChanged();
    }
    scheduleLeaseRenewal();
}

void PowerdDisplayAdapter::markUnknown(const QString &reason)
{
    if (m_stateKnown) {
        m_stateKnown = false;
        emit stateKnownChanged();
    }
    if (m_stateStatus != QLatin1String("unknown")) {
        m_stateStatus = QStringLiteral("unknown");
        emit stateStatusChanged();
    }
    if (m_fault != reason) {
        m_fault = reason;
        emit faultChanged();
    }
}

void PowerdDisplayAdapter::markFault(const QString &reason)
{
    m_faultGeneration = m_stateGeneration;
    if (m_stateKnown) {
        m_stateKnown = false;
        emit stateKnownChanged();
    }
    if (m_stateStatus != QLatin1String("fault")) {
        m_stateStatus = QStringLiteral("fault");
        emit stateStatusChanged();
    }
    if (m_fault != reason) {
        m_fault = reason;
        emit faultChanged();
    }
}

void PowerdDisplayAdapter::scheduleLeaseRenewal()
{
    m_leaseRenewalTimer->stop();
    if (m_inputLeaseId.isEmpty() || !m_serviceAvailable)
        return;

    const qint64 remainingMs =
        m_inputLeaseExpiresAtMs - QDateTime::currentMSecsSinceEpoch();
    const qint64 targetMs = m_displayOn
        ? (remainingMs > 0 ? remainingMs / 2 : m_inputLeaseTtlMs / 2)
        : qMax<qint64>(1, remainingMs);
    const int delay = qMax(1, static_cast<int>(
        qMin<qint64>(targetMs, INT_MAX)));
    m_leaseRenewalTimer->start(delay);
}

void PowerdDisplayAdapter::onInputLeaseTimer()
{
    if (!m_displayOn) {
        m_reacquireAfterState = m_inputLeaseRequested;
        markLeaseUnconfirmed(
            QStringLiteral("input lease expired while display was off"));
        return;
    }
    renewInputLease();
}

void PowerdDisplayAdapter::setInputLease(
    const QString &leaseId, qint64 expiresAtMs)
{
    const bool changed = m_inputLeaseId != leaseId;
    m_inputLeaseId = leaseId;
    m_inputLeaseExpiresAtMs = expiresAtMs;
    if (changed) {
        emit inputLeaseIdChanged();
        emit inputLeaseActiveChanged();
    }
    scheduleLeaseRenewal();
}

void PowerdDisplayAdapter::clearTelemetry()
{
    if (m_telemetryKnown) {
        m_telemetryKnown = false;
        emit telemetryKnownChanged();
    }
    if (m_telemetryGeneration != -1) {
        m_telemetryGeneration = -1;
        emit telemetryGenerationChanged();
    }
    if (m_batteryKnown) {
        m_batteryKnown = false;
        emit batteryKnownChanged();
    }
    if (m_batteryLevel != -1) {
        m_batteryLevel = -1;
        emit batteryLevelChanged();
    }
    if (m_charging) {
        m_charging = false;
        emit chargingChanged();
    }
    if (m_chargerConnected) {
        m_chargerConnected = false;
        emit chargerConnectedChanged();
    }
    updateChargingVisualActive();
}

void PowerdDisplayAdapter::updateChargingVisualActive()
{
    const bool active = m_batteryKnown && m_charging
        && m_chargerConnected;
    if (m_chargingVisualActive == active)
        return;
    m_chargingVisualActive = active;
    emit chargingVisualActiveChanged();
}

void PowerdDisplayAdapter::setInputLeaseStatus(const QString &status)
{
    if (m_inputLeaseStatus == status)
        return;
    m_inputLeaseStatus = status;
    emit inputLeaseStatusChanged();
}

void PowerdDisplayAdapter::requestDesiredInputLease()
{
    if (!m_inputLeaseRequested || !m_serviceAvailable
            || m_releasePending || !m_inputLeaseId.isEmpty()
            || m_desiredLeasePurpose.trimmed().isEmpty()
            || !m_transport) {
        return;
    }

    setInputLeaseStatus(QStringLiteral("acquiring"));
    ++m_leaseGeneration;
    const quint64 requestId = m_transport->acquireInputLease(
        m_desiredLeasePurpose, m_desiredLeaseTtlMs);
    if (!beginRequest(requestId, Operation::AcquireLease,
                      m_leaseGeneration)) {
        markLeaseUnconfirmed(
            QStringLiteral("input lease request could not be started"));
    }
}

void PowerdDisplayAdapter::releaseForReacquire()
{
    if (m_releasePending)
        return;
    if (m_inputLeaseId.isEmpty()) {
        requestDesiredInputLease();
        return;
    }
    if (!m_serviceAvailable) {
        markLeaseUnconfirmed(
            QStringLiteral("input lease replacement waiting for powerd"));
        return;
    }

    m_releasePending = true;
    setInputLeaseStatus(QStringLiteral("releasing-for-reacquire"));
    ++m_leaseGeneration;
    const quint64 requestId =
        m_transport->releaseInputLease(m_inputLeaseId);
    if (!beginRequest(requestId, Operation::ReleaseLease,
                      m_leaseGeneration)) {
        markLeaseUnconfirmed(
            QStringLiteral("input lease release could not be started"));
    }
}

void PowerdDisplayAdapter::invalidatePendingRequests()
{
    const QList<quint64> requestIds = m_pending.keys();
    for (quint64 requestId : requestIds) {
        const auto it = m_pending.find(requestId);
        if (it == m_pending.end())
            continue;
        if (it->operation == Operation::AcquireLease
                || it->operation == Operation::CleanupLease) {
            continue;
        }
        if (it->timer) {
            it->timer->stop();
            it->timer->deleteLater();
        }
        m_pending.erase(it);
    }
    m_latestStateRequest = 0;
    emit operationStateChanged();
}

void PowerdDisplayAdapter::markLeaseUnconfirmed(const QString &reason)
{
    m_leaseRenewalTimer->stop();
    m_releasePending = false;
    setInputLease(QString(), 0);
    setInputLeaseStatus(QStringLiteral("unconfirmed"));
    markUnknown(reason);
}

void PowerdDisplayAdapter::releaseStaleLease(const QString &leaseId)
{
    if (leaseId.isEmpty() || !m_serviceAvailable || !m_transport) {
        markUnknown(QStringLiteral(
            "stale input lease requires deferred cleanup"));
        return;
    }
    const quint64 requestId =
        m_transport->releaseInputLease(leaseId);
    if (!beginRequest(requestId, Operation::CleanupLease,
                      m_leaseGeneration)) {
        markUnknown(QStringLiteral(
            "stale input lease cleanup could not be started"));
    }
}
