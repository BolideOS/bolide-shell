#include "powerdqnameddisplaytransport.h"

#include <QDBusConnectionInterface>
#include <QDBusPendingCallWatcher>
#include <QDBusReply>
#include <QJsonDocument>
#include <QJsonParseError>
#include <QXmlStreamReader>

namespace {
const auto POWERD_SERVICE = QStringLiteral("org.bolideos.powerd");
const auto POWERD_PATH = QStringLiteral("/org/bolideos/powerd");
const auto INTROSPECT_INTERFACE =
    QStringLiteral("org.freedesktop.DBus.Introspectable");
}

PowerdNamedDisplayTransport::PowerdNamedDisplayTransport(QObject *parent)
    : PowerdDisplayTransport(parent)
    , m_bus(QDBusConnection::systemBus())
    , m_serviceWatcher(POWERD_SERVICE, m_bus,
                       QDBusServiceWatcher::WatchForOwnerChange, this)
    , m_serviceOwned(false)
    , m_available(false)
    , m_nextRequestId(0)
    , m_ownerGeneration(0)
    , m_stateSignalConnected(false)
    , m_requireSignalConnection(true)
    , m_forceSignalConnectionFailure(false)
{
    connect(&m_serviceWatcher,
            &QDBusServiceWatcher::serviceOwnerChanged,
            this,
            &PowerdNamedDisplayTransport::onServiceOwnerChanged);
    checkServiceOwner();
}

bool PowerdNamedDisplayTransport::available() const
{
    return m_available;
}

quint64 PowerdNamedDisplayTransport::requestState()
{
    return callMethod(methodFor(RequestKind::State),
                      RequestKind::State, QVariantList());
}

quint64 PowerdNamedDisplayTransport::setPolicy(const QJsonObject &policy)
{
    const QString json = QString::fromUtf8(
        QJsonDocument(policy).toJson(QJsonDocument::Compact));
    return callMethod(methodFor(RequestKind::Policy),
                      RequestKind::Policy, QVariantList{json});
}

quint64 PowerdNamedDisplayTransport::requestDisplay(bool on)
{
    if (!m_available)
        return 0;
    return callMethod(methodFor(RequestKind::Display),
                      RequestKind::Display, QVariantList{on});
}

quint64 PowerdNamedDisplayTransport::acquireInputLease(
    const QString &purpose, int ttlMs)
{
    return callMethod(methodFor(RequestKind::AcquireLease),
                      RequestKind::AcquireLease,
                      QVariantList{purpose, ttlMs});
}

quint64 PowerdNamedDisplayTransport::renewInputLease(
    const QString &leaseId, int ttlMs)
{
    return callMethod(methodFor(RequestKind::RenewLease),
                      RequestKind::RenewLease,
                      QVariantList{leaseId, ttlMs});
}

quint64 PowerdNamedDisplayTransport::releaseInputLease(
    const QString &leaseId)
{
    return callMethod(methodFor(RequestKind::ReleaseLease),
                      RequestKind::ReleaseLease,
                      QVariantList{leaseId});
}

void PowerdNamedDisplayTransport::checkServiceOwner()
{
    const QDBusMessage message = QDBusMessage::createMethodCall(
        QStringLiteral("org.freedesktop.DBus"),
        QStringLiteral("/org/freedesktop/DBus"),
        QStringLiteral("org.freedesktop.DBus"),
        QStringLiteral("NameHasOwner"));
    QDBusMessage ownedMessage = message;
    ownedMessage.setArguments(QVariantList{POWERD_SERVICE});
    QDBusPendingCall call = m_bus.asyncCall(ownedMessage);
    auto *watcher = new QDBusPendingCallWatcher(call, this);
    connect(watcher, &QDBusPendingCallWatcher::finished,
            this, &PowerdNamedDisplayTransport::onNameHasOwnerFinished);
}

void PowerdNamedDisplayTransport::onNameHasOwnerFinished()
{
    auto *watcher = qobject_cast<QDBusPendingCallWatcher *>(sender());
    if (!watcher)
        return;
    QDBusPendingReply<bool> reply = *watcher;
    watcher->deleteLater();
    if (reply.isError() || !reply.value()) {
        onServiceOwnerChanged(POWERD_SERVICE, QString(), QString());
        return;
    }
    ++m_ownerGeneration;
    m_serviceOwned = true;
    introspectService(m_ownerGeneration);
}

void PowerdNamedDisplayTransport::onServiceOwnerChanged(
    const QString &service, const QString &oldOwner,
    const QString &newOwner)
{
    if (service != POWERD_SERVICE)
        return;
    ++m_ownerGeneration;
    resetContract();
    if (newOwner.isEmpty()) {
        m_serviceOwned = false;
        return;
    }
    m_serviceOwned = true;
    if (oldOwner != newOwner)
        introspectService(m_ownerGeneration);
}

void PowerdNamedDisplayTransport::introspectService(
    quint64 ownerGeneration)
{
    if (!m_serviceOwned)
        return;
    QDBusMessage message = QDBusMessage::createMethodCall(
        POWERD_SERVICE, POWERD_PATH, INTROSPECT_INTERFACE,
        QStringLiteral("Introspect"));
    QDBusPendingCall call = m_bus.asyncCall(message);
    auto *watcher = new QDBusPendingCallWatcher(call, this);
    m_introspectionGenerations.insert(watcher, ownerGeneration);
    connect(watcher, &QDBusPendingCallWatcher::finished,
            this, &PowerdNamedDisplayTransport::onIntrospectionFinished);
}

void PowerdNamedDisplayTransport::onIntrospectionFinished(
    QDBusPendingCallWatcher *watcher)
{
    const quint64 ownerGeneration =
        m_introspectionGenerations.take(watcher);
    QDBusPendingReply<QString> reply = *watcher;
    watcher->deleteLater();
    if (ownerGeneration != m_ownerGeneration || !m_serviceOwned) {
        return;
    }
    if (reply.isError()) {
        resetContract();
        return;
    }
    parseIntrospection(reply.value(), ownerGeneration);
}

bool PowerdNamedDisplayTransport::parseIntrospection(
    const QString &xml, quint64 ownerGeneration)
{
    if (ownerGeneration != m_ownerGeneration || !m_serviceOwned)
        return false;
    QList<MethodSpec> methods;
    QString signalInterface;
    QString signalName;
    QString signalSignature;
    QString currentInterface;
    bool inMethod = false;
    bool inSignal = false;
    bool inStateSignal = false;
    MethodSpec method;

    QXmlStreamReader reader(xml);
    while (!reader.atEnd()) {
        reader.readNext();
        if (reader.isStartElement()) {
            const QString element = reader.name().toString();
            if (element == QLatin1String("interface")) {
                currentInterface =
                    reader.attributes().value(
                        QStringLiteral("name")).toString();
            } else if (element == QLatin1String("method")) {
                method = MethodSpec();
                method.interface = currentInterface;
                method.name = reader.attributes().value(
                    QStringLiteral("name")).toString();
                inMethod = true;
            } else if (element == QLatin1String("signal")) {
                inSignal = true;
                const QString candidate =
                    reader.attributes().value(
                        QStringLiteral("name")).toString();
                const QString normalized = normalizeName(candidate);
                inStateSignal =
                    normalized == QLatin1String("displaystatechanged");
                if (inStateSignal) {
                    signalInterface = currentInterface;
                    signalName = candidate;
                    signalSignature.clear();
                }
            } else if ((inMethod || inSignal)
                       && element == QLatin1String("arg")) {
                if (inMethod) {
                    ArgumentSpec argument;
                    argument.direction = reader.attributes().value(
                        QStringLiteral("direction")).toString();
                    argument.type = reader.attributes().value(
                        QStringLiteral("type")).toString();
                    method.arguments.append(argument);
                } else if (inStateSignal) {
                    signalSignature += reader.attributes().value(
                        QStringLiteral("type")).toString();
                }
            }
        } else if (reader.isEndElement()) {
            const QString element = reader.name().toString();
            if (element == QLatin1String("method") && inMethod) {
                methods.append(method);
                inMethod = false;
            } else if (element == QLatin1String("signal") && inSignal) {
                inSignal = false;
                inStateSignal = false;
            }
        }
    }

    if (reader.hasError()) {
        resetContract();
        return false;
    }
    const bool bound =
        bindContract(methods, signalInterface,
                     signalName, signalSignature);
    if (!bound)
        resetContract();
    return bound;
}

bool PowerdNamedDisplayTransport::bindContract(
    const QList<MethodSpec> &methods,
    const QString &stateSignalInterface,
    const QString &stateSignal, const QString &stateSignalSignature)
{
    MethodSpec *resetTargets[] = {
        &m_stateMethod, &m_policyMethod, &m_displayMethod,
        &m_acquireLeaseMethod, &m_renewLeaseMethod,
        &m_releaseLeaseMethod
    };
    for (MethodSpec *target : resetTargets)
        *target = MethodSpec();

    for (const MethodSpec &method : methods) {
        const QString name = normalizeName(method.name);
        if (m_stateMethod.name.isEmpty()
                && name == QLatin1String("getdisplaystate")
                && hasSignature(method, {}, {QStringLiteral("s")})) {
            m_stateMethod = method;
        } else if (m_policyMethod.name.isEmpty()
                   && name == QLatin1String("setdisplaypolicy")
                   && hasSignature(method, {QStringLiteral("s")},
                                   {QStringLiteral("s")})) {
            m_policyMethod = method;
        } else if (name == QLatin1String("requestdisplaystate")
                   && hasSignature(method, {QStringLiteral("b")},
                                   {QStringLiteral("s")})) {
            m_displayMethod = method;
        } else if (name
                   == QLatin1String("acquiredisplayinputlease")
                   && hasSignature(method,
                                   {QStringLiteral("s"), QStringLiteral("i")},
                                   {QStringLiteral("s")})) {
            m_acquireLeaseMethod = method;
        } else if (name
                   == QLatin1String("renewdisplayinputlease")
                   && hasSignature(method,
                                   {QStringLiteral("s"), QStringLiteral("i")},
                                   {QStringLiteral("s")})) {
            m_renewLeaseMethod = method;
        } else if (name
                   == QLatin1String("releasedisplayinputlease")
                   && hasSignature(method, {QStringLiteral("s")},
                                   {QStringLiteral("s")})) {
            m_releaseLeaseMethod = method;
        }
    }

    if (m_stateMethod.name.isEmpty()
            || m_policyMethod.name.isEmpty()
            || m_displayMethod.name.isEmpty()
            || m_acquireLeaseMethod.name.isEmpty()
            || m_renewLeaseMethod.name.isEmpty()
            || m_releaseLeaseMethod.name.isEmpty()) {
        return false;
    }

    if (stateSignal != QLatin1String("DisplayStateChanged")
            || stateSignalSignature != QLatin1String("s"))
        return false;
    if (m_requireSignalConnection
            && !connectStateSignal(
                stateSignalInterface, stateSignal,
                stateSignalSignature)) {
        return false;
    } else if (!m_requireSignalConnection) {
        m_stateSignalInterface = stateSignalInterface;
        m_stateSignalName = stateSignal;
        m_stateSignalSignature = stateSignalSignature;
        m_stateSignalConnected = true;
    }

    if (!m_available) {
        m_available = true;
        emit availabilityChanged(true);
    }
    return true;
}

QString PowerdNamedDisplayTransport::normalizeName(const QString &name)
{
    QString normalized;
    normalized.reserve(name.size());
    for (const QChar character : name) {
        if (character.isLetterOrNumber())
            normalized.append(character.toLower());
    }
    return normalized;
}

bool PowerdNamedDisplayTransport::isInput(const ArgumentSpec &argument)
{
    return argument.direction.isEmpty()
        || argument.direction == QLatin1String("in");
}

bool PowerdNamedDisplayTransport::hasSignature(
    const MethodSpec &method,
    const QStringList &inputTypes,
    const QStringList &outputTypes)
{
    QStringList actualInputs;
    QStringList actualOutputs;
    for (const ArgumentSpec &argument : method.arguments) {
        if (isInput(argument))
            actualInputs.append(argument.type);
        else if (argument.direction == QLatin1String("out"))
            actualOutputs.append(argument.type);
    }
    return actualInputs == inputTypes && actualOutputs == outputTypes;
}

void PowerdNamedDisplayTransport::disconnectStateSignal()
{
    if (!m_stateSignalConnected)
        return;
    if (m_requireSignalConnection) {
        m_bus.disconnect(
            POWERD_SERVICE, POWERD_PATH, m_stateSignalInterface,
            m_stateSignalName, m_stateSignalSignature, this,
            SLOT(onDisplayStateSignal(QString)));
    }
    m_stateSignalConnected = false;
    m_stateSignalInterface.clear();
    m_stateSignalName.clear();
    m_stateSignalSignature.clear();
}

bool PowerdNamedDisplayTransport::connectStateSignal(
    const QString &interface, const QString &signal,
    const QString &signature)
{
    disconnectStateSignal();
    if (m_forceSignalConnectionFailure)
        return false;
    const bool connected = m_bus.connect(
        POWERD_SERVICE, POWERD_PATH, interface, signal, signature, this,
        SLOT(onDisplayStateSignal(QString)));
    if (!connected)
        return false;
    m_stateSignalInterface = interface;
    m_stateSignalName = signal;
    m_stateSignalSignature = signature;
    m_stateSignalConnected = true;
    return true;
}

void PowerdNamedDisplayTransport::resetContract()
{
    if (!m_available && !m_serviceOwned)
        return;
    const bool wasAvailable = m_available;
    m_available = false;
    m_stateMethod = MethodSpec();
    m_policyMethod = MethodSpec();
    m_displayMethod = MethodSpec();
    m_acquireLeaseMethod = MethodSpec();
    m_renewLeaseMethod = MethodSpec();
    m_releaseLeaseMethod = MethodSpec();
    disconnectStateSignal();
    if (wasAvailable) {
        emit availabilityChanged(false);
    }
}

quint64 PowerdNamedDisplayTransport::callMethod(
    const MethodSpec *method, RequestKind kind,
    const QVariantList &arguments)
{
    if (!m_available || !method || method->name.isEmpty())
        return 0;

    QDBusMessage message = QDBusMessage::createMethodCall(
        POWERD_SERVICE, POWERD_PATH,
        method->interface, method->name);
    message.setArguments(arguments);
    const quint64 requestId = ++m_nextRequestId;
    QDBusPendingCall call = m_bus.asyncCall(message);
    auto *watcher = new QDBusPendingCallWatcher(call, this);
    m_pendingCalls.insert(
        watcher, PendingCall{kind, requestId, m_ownerGeneration});
    connect(watcher, &QDBusPendingCallWatcher::finished,
            this, &PowerdNamedDisplayTransport::onCallFinished);
    return requestId;
}

const PowerdNamedDisplayTransport::MethodSpec *
PowerdNamedDisplayTransport::methodFor(RequestKind kind) const
{
    switch (kind) {
    case RequestKind::State: return &m_stateMethod;
    case RequestKind::Policy: return &m_policyMethod;
    case RequestKind::Display: return &m_displayMethod;
    case RequestKind::AcquireLease: return &m_acquireLeaseMethod;
    case RequestKind::RenewLease: return &m_renewLeaseMethod;
    case RequestKind::ReleaseLease: return &m_releaseLeaseMethod;
    }
    return nullptr;
}

QJsonObject PowerdNamedDisplayTransport::parseResultObject(
    const QVariant &argument) const
{
    QJsonParseError error;
    QJsonDocument document = QJsonDocument::fromJson(
        argument.toString().toUtf8(), &error);
    if (error.error == QJsonParseError::NoError && document.isObject())
        return document.object();
    return QJsonObject();
}

void PowerdNamedDisplayTransport::onCallFinished(
    QDBusPendingCallWatcher *watcher)
{
    const PendingCall pending = m_pendingCalls.take(watcher);
    const QDBusMessage reply = watcher->reply();
    watcher->deleteLater();
    if (pending.ownerGeneration != m_ownerGeneration || !m_serviceOwned)
        return;

    QJsonObject result;
    if (reply.type() == QDBusMessage::ErrorMessage) {
        result[QStringLiteral("outcome")] = QStringLiteral("unknown");
        result[QStringLiteral("error")] = reply.errorMessage();
    } else {
        const QVariantList arguments = reply.arguments();
        if (arguments.isEmpty()) {
            result[QStringLiteral("outcome")] = QStringLiteral("unknown");
            result[QStringLiteral("error")] =
                QStringLiteral("powerd did not return applied state");
        } else if (arguments.first().type() == QVariant::Bool) {
            const bool applied = arguments.first().toBool();
            result[QStringLiteral("outcome")] =
                applied ? QStringLiteral("applied")
                        : QStringLiteral("rejected");
            if (!applied)
                result[QStringLiteral("error")] =
                    QStringLiteral("powerd rejected display operation");
        } else {
            QJsonObject object = parseResultObject(arguments.first());
            if (object.isEmpty()) {
                result[QStringLiteral("outcome")] =
                    pending.kind == RequestKind::AcquireLease
                        && !arguments.first().toString().isEmpty()
                            ? QStringLiteral("applied")
                            : QStringLiteral("unknown");
                if (pending.kind == RequestKind::AcquireLease
                        && !arguments.first().toString().isEmpty()) {
                    result[QStringLiteral("lease_id")] =
                        arguments.first().toString();
                }
            } else if (pending.kind == RequestKind::State) {
                emit stateReceived(pending.requestId, object);
                return;
            } else {
                result = object;
                if (!result.contains(QStringLiteral("outcome"))) {
                    if (result.value(
                            QStringLiteral("applied")).toBool(false)
                        || result.value(
                            QStringLiteral("accepted")).toBool(false)
                        || result.value(
                            QStringLiteral("success")).toBool(false)) {
                        result[QStringLiteral("outcome")] =
                            QStringLiteral("applied");
                    } else {
                        result[QStringLiteral("outcome")] =
                            QStringLiteral("unknown");
                    }
                }
            }
        }
    }
    emit operationFinished(pending.requestId, result);
}

void PowerdNamedDisplayTransport::onDisplayStateSignal(
    const QString &stateJson)
{
    QJsonObject state = parseResultObject(stateJson);
    if (!state.isEmpty())
        emit stateChanged(state);
}

void PowerdNamedDisplayTransport::onDisplayStateSignalWithGeneration(
    qint64 generation, const QString &stateJson)
{
    QJsonObject state = parseResultObject(stateJson);
    if (state.isEmpty())
        return;
    if (!state.contains(QStringLiteral("generation")))
        state[QStringLiteral("generation")] = generation;
    emit stateChanged(state);
}
