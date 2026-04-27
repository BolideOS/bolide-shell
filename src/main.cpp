/*
 * bolide-shell: Combined BolideOS launcher + settings in one process.
 * Registers QML types from both bolide-launcher and bolide-settings,
 * with settings loaded in-process via a Loader in the compositor.
 *
 * Both original projects remain untouched — this is a drop-in replacement.
 */

#include <QFont>
#include <QScreen>
#include <QQmlEngine>
#include <QQmlContext>
#include <QTranslator>
#include <sys/utsname.h>

#include <lipstickqmlpath.h>
#include <homeapplication.h>
#include <homewindow.h>
#include <localemanager.h>

// Launcher types
#include "applauncherbackground.h"
#include "firstrun.h"
#include "launcherlocalemanager.h"
#include "gesturefilterarea.h"
#include "notificationsnoozer.h"
#include "applauncher.h"
#include "glanceregistry.h"

// Settings types
#include "volumecontrol.h"
#include "tilttowake.h"
#include "taptowake.h"
#include "sysinfo.h"

int main(int argc, char **argv)
{
    QmlPath::append(":/qml/");
    HomeApplication app(argc, argv, QString());

    FirstRun *firstRun = new FirstRun();
    LauncherLocaleManager *launcherLocaleManager = new LauncherLocaleManager();
    QObject::connect(app.localeManager(), SIGNAL(localeChanged()), launcherLocaleManager, SLOT(onLocaleChanged()));

    // Load settings translations (not covered by LauncherLocaleManager)
    QTranslator *settingsTranslator = new QTranslator(launcherLocaleManager);
    settingsTranslator->load(QLocale(), "bolide-settings", ".", "/usr/share/translations", ".qm");
    app.installTranslator(settingsTranslator);

    QGuiApplication::setFont(QFont("Noto Sans"));
    app.setCompositorPath("qrc:/qml/compositor.qml");

    Qt::ScreenOrientation nativeOrientation = app.primaryScreen()->nativeOrientation();
    QByteArray v = qgetenv("LAUNCHER_NATIVEORIENTATION");
    if (!v.isEmpty()) {
        switch (v.toInt()) {
        case 1:  nativeOrientation = Qt::PortraitOrientation; break;
        case 2:  nativeOrientation = Qt::LandscapeOrientation; break;
        case 4:  nativeOrientation = Qt::InvertedPortraitOrientation; break;
        case 8:  nativeOrientation = Qt::InvertedLandscapeOrientation; break;
        default: nativeOrientation = app.primaryScreen()->nativeOrientation();
        }
    }
    if (nativeOrientation == Qt::PrimaryOrientation)
        nativeOrientation = app.primaryScreen()->primaryOrientation();

    app.engine()->rootContext()->setContextProperty("nativeOrientation", nativeOrientation);
    app.engine()->rootContext()->setContextProperty("firstRun", firstRun);

    // Kernel version for settings About page
    utsname buf;
    uname(&buf);
    app.engine()->rootContext()->setContextProperty("qtVersion", QString(qVersion()));
    app.engine()->rootContext()->setContextProperty("kernelVersion", QString(buf.release));

    // Register launcher QML types
    qmlRegisterType<AppLauncherBackground>("org.bolide.launcher", 1, 0, "AppLauncherBackground");
    qmlRegisterType<GestureFilterArea>("org.bolide.launcher", 1, 0, "GestureFilterArea");
    qmlRegisterType<NotificationSnoozer>("org.bolide.launcher", 1, 0, "NotificationSnoozer");
    qmlRegisterType<AppLauncher>("org.bolide.launcher", 1, 0, "AppLauncher");

    // Glance registry — central D-Bus service for app glance data
    GlanceRegistry *glanceRegistry = GlanceRegistry::instance();
    glanceRegistry->registerService();
    app.engine()->rootContext()->setContextProperty("glanceRegistry", glanceRegistry);

    // Register settings QML types
    qmlRegisterType<VolumeControl>("org.bolide.settings", 1, 0, "VolumeControl");
    qmlRegisterType<TiltToWake>("org.bolide.settings", 1, 0, "TiltToWake");
    qmlRegisterType<TapToWake>("org.bolide.settings", 1, 0, "TapToWake");
    qmlRegisterType<SysInfo>("org.bolide.settings", 1, 0, "SysInfo");
    qmlRegisterSingletonType(QUrl("qrc:/qml/settings/Theme.qml"), "org.bolide.theme", 1, 0, "Theme");

    app.setQmlPath("qrc:/qml/MainScreen.qml");

    // Platform env (EGL_PLATFORM, QT_QPA_PLATFORM) comes from
    // /var/lib/environment/compositor/*.conf — do NOT override here.
    // The compositor IS the hwcomposer, not a wayland client.
    app.mainWindowInstance()->showFullScreen();

    // No preloading needed — settings is in-process now

    return app.exec();
}
