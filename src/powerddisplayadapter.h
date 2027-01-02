#ifndef POWERDDISPLAYADAPTER_H
#define POWERDDISPLAYADAPTER_H

#include <QHash>
#include <QJsonObject>
#include <QObject>
#include <QTimer>
#include <QString>

class PowerdDisplayTransport;

class PowerdDisplayAdapter : public QObject
{
    Q_OBJECT

    Q_PROPERTY(bool serviceAvailable READ serviceAvailable NOTIFY serviceAvailableChanged)
    Q_PROPERTY(bool stateKnown READ stateKnown NOTIFY stateKnownChanged)
    Q_PROPERTY(bool inputPolicySupported READ inputPolicySupported NOTIFY inputPolicySupportedChanged)
    Q_PROPERTY(bool wakeGesturesSupported READ wakeGesturesSupported NOTIFY wakeGesturesSupportedChanged)
    Q_PROPERTY(QString stateStatus READ stateStatus NOTIFY stateStatusChanged)
    Q_PROPERTY(bool telemetryKnown READ telemetryKnown NOTIFY telemetryKnownChanged)
    Q_PROPERTY(qint64 telemetryGeneration READ telemetryGeneration NOTIFY telemetryGenerationChanged)
    Q_PROPERTY(bool batteryKnown READ batteryKnown NOTIFY batteryKnownChanged)
    Q_PROPERTY(QString fault READ fault NOTIFY faultChanged)
    Q_PROPERTY(bool retryable READ retryable NOTIFY retryableChanged)
    Q_PROPERTY(int batteryLevel READ batteryLevel NOTIFY batteryLevelChanged)
    Q_PROPERTY(bool charging READ charging NOTIFY chargingChanged)
    Q_PROPERTY(bool chargerConnected READ chargerConnected NOTIFY chargerConnectedChanged)
    Q_PROPERTY(bool chargingVisualActive READ chargingVisualActive NOTIFY chargingVisualActiveChanged)
    Q_PROPERTY(bool displayOn READ displayOn NOTIFY displayOnChanged)
    Q_PROPERTY(QString displayState READ displayState NOTIFY displayStateChanged)
    Q_PROPERTY(bool aodEnabled READ aodEnabled NOTIFY aodEnabledChanged)
    Q_PROPERTY(bool tiltEnabled READ tiltEnabled NOTIFY tiltEnabledChanged)
    Q_PROPERTY(bool tapEnabled READ tapEnabled NOTIFY tapEnabledChanged)
    Q_PROPERTY(QString blankPolicy READ blankPolicy NOTIFY blankPolicyChanged)
    Q_PROPERTY(QString touchDiagnostics READ touchDiagnostics NOTIFY touchDiagnosticsChanged)
    Q_PROPERTY(QString inputLeaseId READ inputLeaseId NOTIFY inputLeaseIdChanged)
    Q_PROPERTY(bool inputLeaseActive READ inputLeaseActive NOTIFY inputLeaseActiveChanged)
    Q_PROPERTY(QString inputLeaseStatus READ inputLeaseStatus NOTIFY inputLeaseStatusChanged)
    Q_PROPERTY(qint64 stateGeneration READ stateGeneration NOTIFY stateGenerationChanged)

public:
    enum class Operation {
        State,
        Policy,
        Display,
        AcquireLease,
        RenewLease,
        ReleaseLease,
        CleanupLease
    };

    explicit PowerdDisplayAdapter(PowerdDisplayTransport *transport,
                                  QObject *parent = nullptr);

    bool serviceAvailable() const;
    bool stateKnown() const;
    bool inputPolicySupported() const;
    bool wakeGesturesSupported() const;
    QString stateStatus() const;
    bool telemetryKnown() const;
    qint64 telemetryGeneration() const;
    bool batteryKnown() const;
    QString fault() const;
    bool retryable() const;
    int batteryLevel() const;
    bool charging() const;
    bool chargerConnected() const;
    bool chargingVisualActive() const;
    bool displayOn() const;
    QString displayState() const;
    bool aodEnabled() const;
    bool tiltEnabled() const;
    bool tapEnabled() const;
    QString blankPolicy() const;
    QString touchDiagnostics() const;
    QString inputLeaseId() const;
    bool inputLeaseActive() const;
    QString inputLeaseStatus() const;
    qint64 stateGeneration() const;

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void setAodEnabled(bool enabled);
    Q_INVOKABLE void setTiltEnabled(bool enabled);
    Q_INVOKABLE void setTapEnabled(bool enabled);
    Q_INVOKABLE void setBlankPolicy(const QString &policy);
    Q_INVOKABLE void requestDisplayOn();
    Q_INVOKABLE void requestDisplayOff();
    Q_INVOKABLE void acquireInputLease(const QString &purpose, int ttlMs);
    Q_INVOKABLE void renewInputLease();
    Q_INVOKABLE void releaseInputLease();

    void setRequestTimeoutMs(int timeoutMs);

signals:
    void serviceAvailableChanged();
    void stateKnownChanged();
    void inputPolicySupportedChanged();
    void wakeGesturesSupportedChanged();
    void stateStatusChanged();
    void telemetryKnownChanged();
    void telemetryGenerationChanged();
    void batteryKnownChanged();
    void faultChanged();
    void retryableChanged();
    void batteryLevelChanged();
    void chargingChanged();
    void chargerConnectedChanged();
    void chargingVisualActiveChanged();
    void displayOnChanged();
    void displayStateChanged();
    void aodEnabledChanged();
    void tiltEnabledChanged();
    void tapEnabledChanged();
    void blankPolicyChanged();
    void inputLeaseIdChanged();
    void inputLeaseActiveChanged();
    void inputLeaseStatusChanged();
    void touchDiagnosticsChanged();
    void stateGenerationChanged();
    void operationStateChanged();

private slots:
    void onAvailabilityChanged(bool available);
    void onStateReceived(quint64 requestId, const QJsonObject &state);
    void onStateChanged(const QJsonObject &state);
    void onOperationFinished(quint64 requestId,
                              const QJsonObject &result);
    void onInputLeaseTimer();

private:
    friend class TestPowerdDisplayAdapter;

    struct PendingRequest {
        Operation operation = Operation::State;
        QTimer *timer = nullptr;
        quint64 leaseGeneration = 0;
    };

    bool beginRequest(quint64 requestId, Operation operation,
                      quint64 leaseGeneration = 0);
    void finishRequest(quint64 requestId);
    void requestTimedOut(quint64 requestId);
    void applyState(const QJsonObject &state);
    void markUnknown(const QString &reason);
    void markFault(const QString &reason);
    void scheduleLeaseRenewal();
    void setInputLease(const QString &leaseId, qint64 expiresAtMs);
    void setInputLeaseStatus(const QString &status);
    void requestDesiredInputLease();
    void releaseForReacquire();
    void invalidatePendingRequests();
    void markLeaseUnconfirmed(const QString &reason);
    void releaseStaleLease(const QString &leaseId);
    void clearTelemetry();
    void updateChargingVisualActive();

    PowerdDisplayTransport *m_transport;
    QHash<quint64, PendingRequest> m_pending;
    quint64 m_latestStateRequest;
    int m_requestTimeoutMs;
    bool m_serviceAvailable;
    bool m_stateKnown;
    bool m_inputPolicySupported;
    bool m_wakeGesturesSupported;
    bool m_telemetryKnown;
    qint64 m_telemetryGeneration;
    bool m_batteryKnown;
    QString m_stateStatus;
    QString m_fault;
    bool m_retryable;
    int m_batteryLevel;
    bool m_charging;
    bool m_chargerConnected;
    bool m_chargingVisualActive;
    bool m_displayOn;
    QString m_displayState;
    bool m_aodEnabled;
    bool m_tiltEnabled;
    bool m_tapEnabled;
    QString m_blankPolicy;
    QString m_touchDiagnostics;
    QString m_inputLeaseId;
    QString m_inputLeasePurpose;
    bool m_inputLeaseRequested;
    QString m_inputLeaseStatus;
    bool m_reacquireAfterState;
    bool m_releasePending;
    bool m_reacquireQueued;
    QString m_desiredLeasePurpose;
    int m_desiredLeaseTtlMs;
    quint64 m_leaseGeneration;
    qint64 m_inputLeaseExpiresAtMs;
    int m_inputLeaseTtlMs;
    QTimer *m_leaseRenewalTimer;
    qint64 m_stateGeneration;
    qint64 m_faultGeneration;
};

#endif
