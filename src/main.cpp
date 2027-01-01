/*
 * bolide-shell: Combined BolideOS launcher + settings in one process.
 * Registers QML types from both bolide-launcher and bolide-settings,
 * with settings loaded in-process via a Loader in the compositor.
 *
 * Both original projects remain untouched — this is a drop-in replacement.
 */

#include <QFont>
#include <QQuickItem>
#include <QQuickWindow>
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
#include "fontcatalog.h"
#include "townsearch.h"
#include "wallpaperstore.h"
#include "launcherlocalemanager.h"
#include "gesturefilterarea.h"
#include "notificationsnoozer.h"
#include "applauncher.h"
#include "glanceregistry.h"
#include "fitnessruntimeadapter.h"
#include "fitnessshellhost.h"

// Settings types
#include "volumecontrol.h"
#include "bluetoothmodel.h"
#include "musiccontrol.h"
#include "radiocontrol.h"
#include "sysinfo.h"
#include "powerdqnameddisplaytransport.h"
#include "powerddisplayadapter.h"

int main(int argc, char **argv)
{
    QmlPath::append(":/qml/");
    HomeApplication app(argc, argv, QString());
    // The watch's journal keeps warnings and above, and takes a plain line for
    // less. Only errors are worth keeping, such as who switched the watch off.
    qSetMessagePattern(QStringLiteral(
        "%{if-critical}<4>%{endif}%{if-category}%{category}: %{endif}"
        "%{message}"));

    PowerdNamedDisplayTransport *displayTransport =
        new PowerdNamedDisplayTransport(&app);
    PowerdDisplayAdapter *powerdDisplay =
        new PowerdDisplayAdapter(displayTransport, &app);
    FirstRun *firstRun = new FirstRun(powerdDisplay, &app);
    LauncherLocaleManager *launcherLocaleManager = new LauncherLocaleManager();
    QObject::connect(app.localeManager(), SIGNAL(localeChanged()), launcherLocaleManager, SLOT(onLocaleChanged()));

    // Load settings translations (not covered by LauncherLocaleManager)
    QTranslator *settingsTranslator = new QTranslator(launcherLocaleManager);
    settingsTranslator->load(QLocale(), "bolide-settings", ".", "/usr/share/translations", ".qm");
    app.installTranslator(settingsTranslator);

    QGuiApplication::setFont(QFont("Noto Sans"));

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
    app.engine()->rootContext()->setContextProperty(
        "powerdDisplay", powerdDisplay);
    GlanceRegistry *glanceRegistry = new GlanceRegistry(&app);
    if (!glanceRegistry->registerService()) {
        qWarning("Failed to register org.bolideos.Glances");
    }
    app.engine()->rootContext()->setContextProperty(
        "glanceRegistry", glanceRegistry);
    FitnessRuntimeAdapter *fitnessRuntime =
        new FitnessRuntimeAdapter(&app);
    FitnessShellHost *fitnessHost =
        new FitnessShellHost(fitnessRuntime, &app);
    fitnessHost->prepareFitnessComponent(app.engine());
    QObject::connect(
        glanceRegistry,
        &GlanceRegistry::workoutsRequested,
        fitnessHost,
        &FitnessShellHost::requestWorkoutsPage);
    QObject::connect(
        glanceRegistry,
        &GlanceRegistry::glancesRequested,
        fitnessHost,
        &FitnessShellHost::requestGlancesPage);
    app.engine()->rootContext()->setContextProperty(
        "fitnessHost", fitnessHost);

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

    // Register settings QML types
    qmlRegisterType<VolumeControl>("org.bolide.settings", 1, 0, "VolumeControl");
    qmlRegisterType<RadioControl>("org.bolide.settings", 1, 0, "RadioControl");
    qmlRegisterType<AirplaneControl>("org.bolide.settings", 1, 0, "AirplaneControl");
    qmlRegisterType<MusicControl>("org.bolide.settings", 1, 0, "MusicControl");
    qmlRegisterType<BluetoothModel>("org.bolide.settings", 1, 0, "BluetoothModel");
    qmlRegisterType<SysInfo>("org.bolide.settings", 1, 0, "SysInfo");
    qmlRegisterType<FontCatalog>("org.bolide.settings", 1, 0, "FontCatalog");
    qmlRegisterType<WallpaperStore>("org.bolide.settings", 1, 0, "WallpaperStore");
    qmlRegisterType<TownSearch>("org.bolide.settings", 1, 0, "TownSearch");
    qmlRegisterSingletonType(QUrl("qrc:/qml/settings/Theme.qml"), "org.bolide.theme", 1, 0, "Theme");
    qmlRegisterSingletonType(QUrl("qrc:/qml/settings/ShellUiScale.qml"), "org.bolide.shellui", 1, 0, "UiScale");
    qmlRegisterSingletonType(QUrl("qrc:/qml/GlanceStyle.qml"), "org.bolide.glances", 1, 0, "GlanceStyle");

    // setCompositorPath creates the compositor QML synchronously, so every
    // compositor-visible context object must be registered first.
    app.setCompositorPath("qrc:/qml/compositor.qml");
    app.setQmlPath("qrc:/qml/MainScreen.qml");

    // HomeApplication already selected hwcomposer. Child processes need the
    // Wayland backend so invoker-launched apps create client surfaces here.
    qputenv("EGL_PLATFORM", QByteArrayLiteral("wayland"));
    qputenv("QT_QPA_PLATFORM", QByteArrayLiteral("wayland"));
    qputenv("QT_WAYLAND_DISABLE_WINDOWDECORATION",
            QByteArrayLiteral("1"));
    app.mainWindowInstance()->showFullScreen();
    HomeWindow *homeWindow = app.mainWindowInstance();
    if (homeWindow->rootObject())
        fitnessHost->attachWindow(homeWindow->rootObject()->window());
    else
        qCritical("Failed to attach Fitness runtime: shell window has no root object");

    // No preloading needed — settings is in-process now

    return app.exec();
}
