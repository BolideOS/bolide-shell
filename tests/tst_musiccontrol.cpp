// MusicControl follows the headless Songs player on the session bus: it must
// show the player's state without ever starting it, and pass commands on.

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QSignalSpy>
#include <QtTest>

#include "musiccontrol.h"

namespace {
const char *kService = "org.bolideos.Music";
}

class FakeMusic : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.bolideos.Music")

public:
    bool wantPlay = true;
    QString title = QStringLiteral("Song");
    int toggles = 0;

    QString json() const
    {
        return QStringLiteral("{\"wantPlay\":%1,\"title\":\"%2\"}")
            .arg(wantPlay ? "true" : "false", title);
    }

public slots:
    Q_SCRIPTABLE QString Snapshot() { return json(); }
    Q_SCRIPTABLE QString Toggle()
    {
        ++toggles;
        wantPlay = !wantPlay;
        return json();
    }
    Q_SCRIPTABLE QString Next() { return json(); }
    Q_SCRIPTABLE QString Previous() { return json(); }

signals:
    Q_SCRIPTABLE void Changed(const QString &snapshot);
};

class TstMusicControl : public QObject
{
    Q_OBJECT

private:
    QDBusConnection serviceBus() const
    {
        return QDBusConnection::connectToBus(QDBusConnection::SessionBus,
                                             QStringLiteral("fake-music"));
    }

    void publish(FakeMusic &fake)
    {
        QDBusConnection bus = serviceBus();
        QVERIFY(bus.registerObject(QStringLiteral("/org/bolideos/Music"),
                                   &fake,
                                   QDBusConnection::ExportScriptableSlots
                                       | QDBusConnection::ExportScriptableSignals));
        QVERIFY(bus.registerService(kService));
    }

    void withdraw()
    {
        QDBusConnection bus = serviceBus();
        bus.unregisterService(kService);
        bus.unregisterObject(QStringLiteral("/org/bolideos/Music"));
    }

private slots:
    void cleanup() { withdraw(); }

    void idleWithoutTheService()
    {
        MusicControl control;
        QTest::qWait(100);
        QVERIFY(!control.running());
        QVERIFY(!control.hasTrack());
        QVERIFY(!control.playing());
        control.toggle();
        QTest::qWait(100);
        // The call must not have started anything.
        QVERIFY(!QDBusConnection::sessionBus().interface()->isServiceRegistered(
            kService));
    }

    void followsTheServiceAndItsChanges()
    {
        MusicControl control;
        QSignalSpy spy(&control, &MusicControl::stateChanged);
        FakeMusic fake;
        publish(fake);

        QTRY_VERIFY(control.running());
        QVERIFY(control.hasTrack());
        QVERIFY(control.playing());
        QCOMPARE(control.title(), QStringLiteral("Song"));

        fake.wantPlay = false;
        fake.title = QStringLiteral("Other");
        emit fake.Changed(fake.json());
        QTRY_VERIFY(!control.playing());
        QCOMPARE(control.title(), QStringLiteral("Other"));
        QVERIFY(control.hasTrack());

        withdraw();
        QTRY_VERIFY(!control.running());
        QVERIFY(!control.hasTrack());
        QVERIFY(!control.playing());
        QVERIFY(spy.count() >= 3);
    }

    void startsRunningWhenTheServiceWasAlreadyUp()
    {
        FakeMusic fake;
        fake.wantPlay = false;
        publish(fake);

        MusicControl control;
        QTRY_VERIFY(control.running());
        QVERIFY(control.hasTrack());
        QVERIFY(!control.playing());
    }

    void toggleReachesTheServiceAndAppliesItsReply()
    {
        FakeMusic fake;
        publish(fake);
        MusicControl control;
        QTRY_VERIFY(control.playing());

        control.toggle();
        QTRY_COMPARE(fake.toggles, 1);
        QTRY_VERIFY(!control.playing());

        control.toggle();
        QTRY_COMPARE(fake.toggles, 2);
        QTRY_VERIFY(control.playing());
    }

    void noTrackMeansNoNowPlayingControl()
    {
        FakeMusic fake;
        fake.title.clear();
        publish(fake);
        MusicControl control;
        QTRY_VERIFY(control.running());
        QVERIFY(!control.hasTrack());
    }
};

QTEST_MAIN(TstMusicControl)
#include "tst_musiccontrol.moc"
