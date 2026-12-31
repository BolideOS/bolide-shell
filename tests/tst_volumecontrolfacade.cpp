#include <QDBusConnection>
#include <QSignalSpy>
#include <QtTest>

#include "volumecontrol.h"
#include "volumepreview.h"

// The host has no QtMultimedia: a silent stand-in for the preview sound.
VolumePreview::VolumePreview(QObject *owner) : m_owner(owner)
{
}

void VolumePreview::play()
{
}

// Lipstick allocates 48 bytes for its own VolumeControl and then runs the
// constructor of this executable's class of the same name. A larger object
// overruns that block and crashes the shell on start-up.
class TestVolumeControlFacade : public QObject
{
    Q_OBJECT

private slots:
    void initTestCase();
    void fitsTheAllocationLipstickMakes();
    void forwardsTheVolumeAndItsSignal();
    void staysUnavailableWithoutPulseAudio();
    void aLevelOutlivesTheObjectThatSetIt();
    void exposesTheQmlSurface();
};

void TestVolumeControlFacade::initTestCase()
{
    qunsetenv("PULSE_DBUS_SERVER");
    if (!QDBusConnection::sessionBus().isConnected())
        QSKIP("needs a session bus (run under dbus-run-session)");
}

void TestVolumeControlFacade::fitsTheAllocationLipstickMakes()
{
    QVERIFY(sizeof(VolumeControl) <= 12 * sizeof(void *));
}

void TestVolumeControlFacade::forwardsTheVolumeAndItsSignal()
{
    VolumeControl control;
    QSignalSpy changed(&control, &VolumeControl::volumeChanged);

    control.setVolume(40);
    QCOMPARE(control.volume(), 40);
    QCOMPARE(changed.count(), 1);

    control.setVolume(150);
    QCOMPARE(control.volume(), 100);
    QCOMPARE(changed.count(), 2);

    control.setVolume(100);
    QCOMPARE(changed.count(), 2);
}

void TestVolumeControlFacade::staysUnavailableWithoutPulseAudio()
{
    VolumeControl control;
    QSignalSpy available(&control, &VolumeControl::availableChanged);

    QVERIFY(!control.available());
    control.requestAudio();
    control.releaseAudio();
    control.refresh();
    QVERIFY(!control.available());
    QCOMPARE(available.count(), 0);
}

void TestVolumeControlFacade::aLevelOutlivesTheObjectThatSetIt()
{
    VolumeControl pullDown;
    QSignalSpy changed(&pullDown, &VolumeControl::volumeChanged);
    {
        VolumeControl soundPage;
        soundPage.setVolume(40);
    }
    QCOMPARE(pullDown.volume(), 40);
    QCOMPARE(changed.count(), 1);
}

void TestVolumeControlFacade::exposesTheQmlSurface()
{
    VolumeControl control;
    const QMetaObject *meta = control.metaObject();

    QVERIFY(meta->indexOfProperty("volume") >= 0);
    QVERIFY(meta->indexOfProperty("available") >= 0);
    QVERIFY(meta->indexOfMethod("refresh()") >= 0);
    QVERIFY(meta->indexOfMethod("requestAudio()") >= 0);
    QVERIFY(meta->indexOfMethod("releaseAudio()") >= 0);

    QVERIFY(control.setProperty("volume", 25));
    QCOMPARE(control.property("volume").toInt(), 25);
}

QTEST_GUILESS_MAIN(TestVolumeControlFacade)

#include "tst_volumecontrolfacade.moc"
