/*
 * Now-playing control for the quick panel.
 *
 * The Songs player is a headless service (org.bolideos.Music on the session
 * bus) so music keeps playing after the shell closes the app on display-off.
 * Nothing on screen then says it is playing, so this follows that service and
 * lets the quick panel pause, resume and skip it without opening the app.
 *
 * Nothing here polls and nothing here starts the service: it only watches for
 * the bus name and the service's Changed signal, and sends a command when
 * asked. Without the service every property is empty.
 */

#ifndef MUSICCONTROL_H
#define MUSICCONTROL_H

#include <QDBusConnection>
#include <QDBusServiceWatcher>
#include <QObject>
#include <QString>

class MusicControl : public QObject
{
    Q_OBJECT
    // The service is on the bus.
    Q_PROPERTY(bool running READ running NOTIFY stateChanged)
    // The service has a track loaded, playing or paused.
    Q_PROPERTY(bool hasTrack READ hasTrack NOTIFY stateChanged)
    // Playback is wanted: playing, or starting up.
    Q_PROPERTY(bool playing READ playing NOTIFY stateChanged)
    Q_PROPERTY(QString title READ title NOTIFY stateChanged)

public:
    explicit MusicControl(QObject *parent = nullptr);
    explicit MusicControl(const QDBusConnection &bus, QObject *parent = nullptr);

    bool running() const { return m_running; }
    bool hasTrack() const { return m_running && !m_title.isEmpty(); }
    bool playing() const { return m_running && m_playing; }
    QString title() const { return m_title; }

    Q_INVOKABLE void toggle() { command(QStringLiteral("Toggle")); }
    Q_INVOKABLE void next() { command(QStringLiteral("Next")); }
    Q_INVOKABLE void previous() { command(QStringLiteral("Previous")); }

signals:
    void stateChanged();

private slots:
    void onOwnerChanged(const QString &name, const QString &oldOwner,
                        const QString &newOwner);
    void onSnapshot(const QString &json);

private:
    void command(const QString &method);
    void send(const QString &method);
    void queryOwner();
    void setState(bool running, bool playing, const QString &title);

    QDBusConnection m_bus;
    QDBusServiceWatcher m_watcher;
    bool m_running = false;
    bool m_playing = false;
    QString m_title;
};

#endif
