#include "musiccontrol.h"

#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QJsonDocument>
#include <QJsonObject>

namespace {
const QString kService = QStringLiteral("org.bolideos.Music");
const QString kPath = QStringLiteral("/org/bolideos/Music");
const QString kInterface = QStringLiteral("org.bolideos.Music");
}

MusicControl::MusicControl(QObject *parent)
    : MusicControl(QDBusConnection::sessionBus(), parent)
{
}

MusicControl::MusicControl(const QDBusConnection &bus, QObject *parent)
    : QObject(parent)
    , m_bus(bus)
    , m_watcher(kService, bus, QDBusServiceWatcher::WatchForOwnerChange)
{
    connect(&m_watcher, &QDBusServiceWatcher::serviceOwnerChanged,
            this, &MusicControl::onOwnerChanged);
    m_bus.connect(kService, kPath, kInterface, QStringLiteral("Changed"),
                  this, SLOT(onSnapshot(QString)));
    queryOwner();
}

void MusicControl::queryOwner()
{
    QDBusMessage call = QDBusMessage::createMethodCall(
        QStringLiteral("org.freedesktop.DBus"),
        QStringLiteral("/org/freedesktop/DBus"),
        QStringLiteral("org.freedesktop.DBus"),
        QStringLiteral("NameHasOwner"));
    call.setArguments({kService});
    auto *watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(call), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this,
            [this](QDBusPendingCallWatcher *w) {
                w->deleteLater();
                const QDBusPendingReply<bool> reply = *w;
                if (reply.isValid() && reply.value())
                    send(QStringLiteral("Snapshot"));
            });
}

void MusicControl::onOwnerChanged(const QString &, const QString &,
                                  const QString &newOwner)
{
    if (newOwner.isEmpty()) {
        setState(false, false, QString());
        return;
    }
    // The service is up; its state arrives with the Snapshot reply.
    send(QStringLiteral("Snapshot"));
}

// Commands go only to a service that is already on the bus, so a stale tap
// can never start the player.
void MusicControl::command(const QString &method)
{
    if (m_running)
        send(method);
}

void MusicControl::send(const QString &method)
{
    QDBusMessage call = QDBusMessage::createMethodCall(
        kService, kPath, kInterface, method);
    call.setAutoStartService(false);
    auto *watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(call), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this,
            [this](QDBusPendingCallWatcher *w) {
                w->deleteLater();
                const QDBusPendingReply<QString> reply = *w;
                if (reply.isValid())
                    onSnapshot(reply.value());
            });
}

void MusicControl::onSnapshot(const QString &json)
{
    const QJsonObject map = QJsonDocument::fromJson(json.toUtf8()).object();
    if (map.isEmpty())
        return;
    setState(true, map.value(QStringLiteral("wantPlay")).toBool(),
             map.value(QStringLiteral("title")).toString());
}

void MusicControl::setState(bool running, bool playing, const QString &title)
{
    if (m_running == running && m_playing == playing && m_title == title)
        return;
    m_running = running;
    m_playing = playing;
    m_title = title;
    emit stateChanged();
}
