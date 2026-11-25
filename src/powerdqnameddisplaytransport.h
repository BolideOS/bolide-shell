#ifndef POWERDNAMEDDISPLAYTRANSPORT_H
#define POWERDNAMEDDISPLAYTRANSPORT_H

#include "powerddisplaytransport.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusServiceWatcher>
#include <QHash>
#include <QList>
#include <QSet>

class QDBusPendingCallWatcher;

class PowerdNamedDisplayTransport final : public PowerdDisplayTransport
{
    Q_OBJECT

public:
    enum class RequestKind {
        State,
        Policy,
        Display,
        AcquireLease,
        RenewLease,
        ReleaseLease
    };

    explicit PowerdNamedDisplayTransport(QObject *parent = nullptr);

    bool available() const override;
    quint64 requestState() override;
    quint64 setPolicy(const QJsonObject &policy) override;
    quint64 requestDisplay(bool on) override;
    quint64 acquireInputLease(const QString &purpose, int ttlMs) override;
    quint64 renewInputLease(const QString &leaseId, int ttlMs) override;
    quint64 releaseInputLease(const QString &leaseId) override;

private slots:
    void onServiceOwnerChanged(const QString &service,
                               const QString &oldOwner,
                               const QString &newOwner);
    void onNameHasOwnerFinished();
    void onIntrospectionFinished(QDBusPendingCallWatcher *watcher);
    void onCallFinished(QDBusPendingCallWatcher *watcher);
    void onDisplayStateSignal(const QString &stateJson);
    void onDisplayStateSignalWithGeneration(qint64 generation,
                                            const QString &stateJson);

private:
    friend class TestPowerdDisplayAdapter;

    struct ArgumentSpec {
        QString direction;
        QString type;
    };

    struct MethodSpec {
        QString interface;
        QString name;
        QList<ArgumentSpec> arguments;
    };

    struct PendingCall {
        RequestKind kind;
        quint64 requestId;
        quint64 ownerGeneration;
    };

    void checkServiceOwner();
    void introspectService(quint64 ownerGeneration);
    bool parseIntrospection(const QString &xml,
                            quint64 ownerGeneration);
    bool bindContract(const QList<MethodSpec> &methods,
                      const QString &stateSignalInterface,
                      const QString &stateSignal,
                      const QString &stateSignalSignature);
    static QString normalizeName(const QString &name);
    static bool isInput(const ArgumentSpec &argument);
    static bool hasSignature(const MethodSpec &method,
                             const QStringList &inputTypes,
                             const QStringList &outputTypes);
    void resetContract();
    void disconnectStateSignal();
    bool connectStateSignal(const QString &interface,
                            const QString &signal,
                            const QString &signature);
    quint64 callMethod(const MethodSpec *method,
                       RequestKind kind,
                       const QVariantList &arguments);
    const MethodSpec *methodFor(RequestKind kind) const;
    QJsonObject parseResultObject(const QVariant &argument) const;

    QDBusConnection m_bus;
    QDBusServiceWatcher m_serviceWatcher;
    bool m_serviceOwned;
    bool m_available;
    quint64 m_nextRequestId;
    quint64 m_ownerGeneration;
    MethodSpec m_stateMethod;
    MethodSpec m_policyMethod;
    MethodSpec m_displayMethod;
    MethodSpec m_acquireLeaseMethod;
    MethodSpec m_renewLeaseMethod;
    MethodSpec m_releaseLeaseMethod;
    QString m_stateSignalInterface;
    QString m_stateSignalName;
    QString m_stateSignalSignature;
    bool m_stateSignalConnected;
    bool m_requireSignalConnection;
    bool m_forceSignalConnectionFailure;
    QHash<QDBusPendingCallWatcher *, PendingCall> m_pendingCalls;
    QHash<QDBusPendingCallWatcher *, quint64> m_introspectionGenerations;
};

#endif
