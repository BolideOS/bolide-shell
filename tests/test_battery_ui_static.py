import pathlib
import posixpath
import re
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[1]
QML = ROOT / "src" / "qml"
SETTINGS = QML / "settings"
SOURCE_ROOT = ROOT.parent


# Settings pages that other pages open, not the menu.
UNLISTED_PAGES = {
    "ambientwatchface", "nightstandwatchface", "powermanagement",
    "syncschedule", "workoutpower",
}


class BatteryUiStaticTests(unittest.TestCase):
    @classmethod
    def read(cls, path):
        return path.read_text(encoding="utf-8")

    def test_settings_panel_prewarms_and_survives_display_off(self):
        panel = self.read(QML / "SettingsPanel.qml")
        compositor = self.read(QML / "compositor.qml")
        self.assertNotIn("interval: 3000", panel)
        self.assertIn("physicalWakeHardCeilingMs: 770", panel)
        self.assertRegex(
            panel,
            r"wakePreloadDelayMs:\s*physicalWakeHardCeilingMs \+ 130",
        )
        self.assertIn('"qrc:/qml/settings/main.qml"', panel)
        preload = panel.split("function preload()", 1)[1].split(
            "function schedulePreload()", 1
        )[0]
        self.assertIn("prepareMainComponent()", preload)
        self.assertIn("function prepareMainComponent()", panel)
        self.assertIn("preparedMainComponentReady", panel)
        self.assertIn("function schedulePreload()", panel)
        self.assertIn("function suspend()", panel)
        self.assertIn("function unload()", panel)
        self.assertIn("sourcePrepared", panel)
        self.assertIn("settingsLoader.item.backToMainMenu()", panel)
        self.assertIn("function showPage(key)", panel)
        self.assertIn("settingsPanel.openPendingPage()", panel)
        self.assertIn("!settingsPanel.displayOn && !settingsPanel.active", panel)
        self.assertIn("settingsLoader.active = false", panel)
        self.assertIn("[SHELL] Settings content visible in ", panel)
        self.assertIn("[SHELL] Settings preload ready in ", panel)
        self.assertIn('settingsLoader.source = ""', panel)
        self.assertIn("settingsLoader.active = false", panel)
        self.assertIn("settingsLoader.active = true", panel)
        self.assertIn("asynchronous: true", panel)
        self.assertIn("!settingsLoader.item.menuReady", panel)
        self.assertIn("active: false", panel)
        self.assertEqual(panel.count("Timer {"), 1)
        self.assertIn("interval: wakePreloadDelayMs", panel)
        self.assertIn("settingsPanel.schedulePreload()", compositor)
        self.assertIn('settingsPanel.showPage("workouts")', compositor)
        self.assertIn("settingsPanel.preload()", compositor)
        self.assertIn("displayOn: Lipstick.compositor.displayOn", compositor)
        self.assertIn("onDisplayOn:", compositor)
        self.assertIn("settingsPanel.displayTurnedOff(openApp.keepable())", compositor)
        self.assertNotIn('if (settingsPanel.active) settingsPanel.hide()', compositor)

        suspend = panel.split("function suspend()", 1)[1].split(
            "function unload()", 1
        )[0]
        self.assertIn("settingsLoader.item.backToMainMenu()", suspend)
        self.assertNotIn("settingsLoader.active = false", suspend)
        self.assertIn("settingsLoader.item.suspendBackground()", suspend)
        show = panel.split("function show()", 1)[1].split(
            "function showPage(key)", 1
        )[0]
        self.assertNotIn("settingsLoader.item.resumeBackground()", show)
        report_visible = panel.split(
            "function reportVisible()", 1
        )[1].split("function show()", 1)[0]
        self.assertIn(
            "settingsLoader.item.resumeBackground()", report_visible
        )
        self.assertNotIn('settingsLoader.source = ""', suspend)
        self.assertNotIn(
            'source: "qrc:/qml/settings/main.qml"',
            panel.split("Loader {", 1)[1].split(
                "Loader {", 1
            )[0],
        )
        ready_handler = panel.split(
            "if (status === Loader.Ready)", 1
        )[1].split("if (status === Loader.Error)", 1)[0]
        self.assertIn(
            "if (!settingsPanel.displayOn && !settingsPanel.active)",
            ready_handler,
        )

    def test_settings_menu_keeps_detail_pages_lazy(self):
        main = self.read(SETTINGS / "main.qml")
        panel = self.read(QML / "SettingsPanel.qml")
        menu = self.read(SETTINGS / "SettingsMenu.qml")
        settings_list = main.split("SettingsMenu {", 1)[1].split("}", 1)[0]
        self.assertIn('objectName: "settingsRootList"', settings_list)
        self.assertIn("anchors.fill: parent", settings_list)
        detail_pages = (
            "QuickPanelPage",
            "WorkoutsPage",
            "TimePage",
            "DatePage",
            "TimezonePage",
            "LanguagePage",
            "BluetoothPage",
            "WiFiPage",
            "DisplayPage",
            "SoundPage",
            "NightstandPage",
            "NightstandWatchfacePage",
            "UnitsPage",
            "GlancesPage",
            "WatchfacePage",
            "LauncherPage",
            "USBPage",
            "PowerPage",
            "PowerManagerPage",
            "HealthPage",
            "AboutPage",
            "ThemePage",
        )
        for page in detail_pages:
            if page != "WorkoutsPage":
                self.assertIn(page + " {}", main)
        self.assertRegex(
            main, r"Component \{\s+id: wallpaperLayer\s+WallpaperPage \{")

        # Every page can be reached from the menu, and every row leads somewhere.
        pages = set(re.findall(
            r'^ +"(\w+)": \w+(?:Layer|Component)', main, re.M))
        groups = set(re.findall(r'menuGroupEntry\("(\w+)"', main))
        self.assertEqual(
            groups, set(re.findall(r'^ {8}"(\w+)": \{title:', main, re.M)))
        rows = re.findall(r'pageKey: "(\w+)"', main)
        self.assertEqual(len(rows), len(set(rows)))
        self.assertEqual(set(rows) - pages, set())
        self.assertEqual(pages - set(rows) - groups, UNLISTED_PAGES)
        self.assertIn("property Component firstPage: firstPageComponent", main)
        self.assertIn("function push(component, properties)", main)
        self.assertIn("function pop(layer)", main)
        self.assertIn("anchors.fill: parent", main)
        self.assertIn(
            "onSettingsPageRequested(pageKey)",
            panel,
        )
        launcher = self.read(SETTINGS / "LauncherPage.qml")
        self.assertIn("id: appLauncher", launcher)
        self.assertIn(
            "openSettingsPage(const QString &pageKey)",
            self.read(ROOT / "src" / "glanceregistry.h"),
        )
        self.assertIn("preventStealing: true", menu)
        self.assertIn("function openPage(key)", main)
        self.assertIn(
            "component.incubateObject(\n"
            "                layerStack, pageProperties, Qt.Asynchronous)",
            main,
        )
        self.assertIn("property var pendingIncubator: null", main)
        self.assertIn("pageCreationPending", main)
        # A deep link hides the root menu while its page incubates; menu
        # taps keep using openPage and leave the menu showing.
        self.assertIn("function openPageDirect(key)", main)
        self.assertIn("property bool directPagePending: false", main)
        self.assertIn(
            "firstPageItem.visible =\n"
            "                    layers.length === 0 && !directPagePending",
            main,
        )
        self.assertIn(
            "settingsLoader.item.openPageDirect(pendingPage)",
            self.read(ROOT / "src" / "qml" / "SettingsPanel.qml"),
        )
        self.assertIn(
            "[SHELL] Settings page \" + key + \" ready in ",
            main,
        )
        self.assertIn('id: powerManagerLayer; PowerManagerPage {}', main)
        self.assertIn('id: healthLayer; HealthPage {}', main)
        self.assertIn('"powermanager": powerManagerLayer', main)
        selector = self.read(SETTINGS / "WatchfaceSelector.qml")
        self.assertIn("property bool nightstand: false", selector)
        self.assertIn(
            "/usr/share/bolide-shell/watchfaces-preview",
            selector,
        )
        self.assertIn("z: 10", selector)
        self.assertNotIn(
            "${assetPath}watchfaces-preview/",
            selector,
        )
        self.assertIn('pageKey: "powermanager"', main)
        self.assertIn('qsTr("Battery")', main)
        self.assertNotIn('qsTr("Battery Profile Manager")', main)
        self.assertNotIn("property bool workoutsActive", main)
        self.assertIn('fitnessHost.requestWorkoutsPage()', main)
        self.assertNotIn("id: workoutsLoader", main)
        compact_item = self.read(SETTINGS / "CompactListItem.qml")
        self.assertIn("onReleased:", compact_item)
        self.assertIn("interval: 120", compact_item)
        self.assertIn("activationTimer.restart()", compact_item)
        self.assertNotIn("Qt.createComponent(url, Component.Asynchronous)", main)
        for page_name in ("TimePage.qml", "DatePage.qml"):
            page = self.read(SETTINGS / page_name)
            self.assertIn("top: title.bottom", page)
            self.assertRegex(page, r"PageTitle \{\s*id: title")
        self.assertIn(
            'app.openPage("nightstandwatchface")',
            self.read(SETTINGS / "NightstandPage.qml"),
        )

    def test_wifi_dialog_uses_asteroid_text_field_api(self):
        # org.asteroid.controls TextField is a FocusScope, not a Qt Quick
        # Controls TextField: it has no accepted signal or font group, and a
        # bad binding makes the whole Settings menu fail to load.
        dialog = self.read(SETTINGS / "WiFiConnectionDialog.qml")
        field = dialog.split("TextField {", 1)[1].split(
            "Component.onCompleted", 1)[0]
        self.assertIn("fontPixelSize:", field)
        self.assertIn("fontFamily: UiScale.fontFamily ||", field)
        self.assertIn("onEnterKeyClicked: root.submit()", field)
        self.assertNotIn("font.pixelSize", field)
        self.assertNotIn("onAccepted", field)

    def test_fitness_is_embedded_once_through_runtime_host(self):
        main = self.read(ROOT / "src" / "main.cpp")
        cmake = self.read(ROOT / "src" / "CMakeLists.txt")
        recipe = self.read(
            ROOT.parent / "meta-bolide" / "recipes-bolide"
            / "bolide-shell" / "bolide-shell_git.bb"
        )
        resources = self.read(ROOT / "src" / "resources.qrc")
        settings = self.read(SETTINGS / "main.qml")
        workouts = self.read(SETTINGS / "WorkoutsPage.qml")
        fitness_runtime = self.read(
            SOURCE_ROOT / "bolide-fitness" / "src" / "fitnessruntime.cpp"
        )
        fitness_backend = self.read(
            SOURCE_ROOT
            / "bolide-fitness"
            / "src"
            / "core"
            / "workoutbackend.cpp"
        )
        fitness_backend_header = self.read(
            SOURCE_ROOT
            / "bolide-fitness"
            / "src"
            / "core"
            / "workoutbackend.h"
        )

        self.assertEqual(main.count("new FitnessRuntimeAdapter"), 1)
        self.assertEqual(main.count("new FitnessShellHost"), 1)
        self.assertIn('"fitnessHost", fitnessHost', main)
        self.assertLess(
            main.index('"fitnessHost", fitnessHost'),
            main.index('app.setCompositorPath("qrc:/qml/compositor.qml")'),
        )
        self.assertIn("fitnessHost->attachWindow(", main)
        panel = self.read(QML / "SettingsPanel.qml")
        self.assertIn("function hide()", panel)
        self.assertIn("fitnessHost.setViewActive(false)", panel)
        self.assertIn('pendingPage = ""', panel)
        self.assertIn(
            "find_package(BolideFitness 1 CONFIG REQUIRED)",
            cmake,
        )
        self.assertIn("BolideFitness::FitnessRuntime", cmake)
        self.assertIn("bolide-fitness", recipe)
        self.assertIn("settings/WorkoutsPage.qml", resources)
        self.assertIn("GlanceCard.qml", resources)
        self.assertNotIn("GlanceSummaryRow.qml", resources)
        self.assertNotIn('"workouts":', settings)
        self.assertIn('"workouts"', settings)
        # Workouts live in the glances; Settings has no row for them.
        self.assertNotIn('pageKey: "workouts"', settings)
        self.assertNotIn("fitnessHost.glanceCardUrl", workouts)
        self.assertIn("fitnessView.item.openGlance(pageId, true)", workouts)
        self.assertIn("fitnessHost.activeGlance", workouts)
        self.assertIn("fitnessHost.markWorkoutsViewReady()", workouts)
        self.assertIn("property bool routeActive: false", workouts)
        self.assertIn("directWorkoutsLoader", panel)
        self.assertIn("directWorkoutsActive", panel)
        self.assertIn("fitnessHost.qmlEntryUrl", workouts)
        self.assertIn(
            "fitnessHost->prepareFitnessComponent(app.engine())",
            main,
        )
        self.assertIn("settingsPanel.showGlance", self.read(QML / "compositor.qml"))
        destruction = workouts.split(
            "Component.onDestruction:", 1
        )[1].split("Loader", 1)[0]
        self.assertNotIn("closeGlance", destruction)
        self.assertIn(
            "GlanceRegistry::workoutsRequested",
            main,
        )
        self.assertIn("GlanceRegistry::glancesRequested", main)
        self.assertIn("Desktop.panelsGrid.moveTo(0, 1)",
                      self.read(QML / "compositor.qml"))
        self.assertIn("readonly property bool fitnessViewWanted: fitnessHost.ready", workouts)
        self.assertIn("&& root.routeActive", workouts)
        self.assertIn("fitnessView.setSource(\n            fitnessHost.qmlEntryUrl", workouts)
        # The view is created on the requested page via initial properties; a
        # creation-then-route sequence shows the default page first.
        self.assertIn('"initialPageId": armedPageId', workouts)
        self.assertIn("root.landOnActiveGlance()", workouts)
        self.assertNotIn("source: active", workouts)
        self.assertIn("fitnessHost.setViewActive(true)", workouts)
        self.assertIn("fitnessHost.setViewActive(false)", workouts)
        self.assertNotIn("viewFramePresented", workouts)
        self.assertNotIn("BusyIndicator", workouts)
        self.assertIn('color: "#050505"', workouts)
        update_route = workouts.split(
            "function updateRouteActivity()", 1
        )[1].split("Rectangle {", 1)[0]
        self.assertIn(
            "if (fitnessView.status === Loader.Ready)\n"
            "                fitnessHost.setViewActive(true)",
            update_route,
        )
        self.assertIn(
            "else\n                fitnessHost.setViewActive(false)",
            update_route,
        )
        attach_window = fitness_runtime.split(
            "void FitnessRuntime::attachWindow", 1
        )[1].split("void FitnessRuntime::setDisplayVisible", 1)[0]
        set_visible = fitness_runtime.split(
            "void FitnessRuntime::setDisplayVisible", 1
        )[1].split("void FitnessRuntime::requestGlance", 1)[0]
        first_frame = fitness_runtime.split(
            "void FitnessRuntime::firstFramePresented", 1
        )[1].split("WorkoutManager *FitnessRuntime::workoutManager", 1)[0]
        self.assertNotIn("firstFramePresented();", attach_window)
        self.assertNotIn("firstFramePresented();", set_visible)
        self.assertIn("!d->effectiveDisplayVisible", first_frame)
        self.assertIn("15000", first_frame)
        self.assertNotIn("QDBusInterface", fitness_backend_header)
        self.assertNotIn("QDBusInterface", fitness_backend)
        self.assertIn("isServiceRegistered", fitness_backend)
        self.assertIn("m_bus.call(", fitness_backend)

        shell_sources = "\n".join(
            path.read_text(encoding="utf-8", errors="replace")
            for path in (ROOT / "src").rglob("*")
            if path.is_file()
            and path.suffix in {".cpp", ".h", ".qml"}
        )
        self.assertNotIn("new WorkoutManager", shell_sources)
        self.assertNotIn("WorkoutManager::instance()", shell_sources)
        self.assertNotIn("StartWorkout", workouts)
        self.assertNotIn("StopWorkout", workouts)

    def test_launcher_exposes_pinnable_fitness_glances_in_process(self):
        glance_layout = self.read(
            ROOT / "src" / "applauncher" / "006-glances.qml"
        )
        glance_card = self.read(QML / "GlanceCard.qml")
        catalog = self.read(QML / "GlanceCatalog.js")

        # The glances the list can show are the catalogue's, not the list's.
        for glance_id in (
            "workouts",
            "readiness",
            "training-status",
            "sleep",
            "heart-rate",
            "steps",
            "hrv-status",
            "stress",
            "respiration",
            "sensors-lab",
            "calories",
            "distance",
            "endurance",
            "recovery-time",
        ):
            self.assertIn('"' + glance_id + '": {', catalog)
            if glance_id != "workouts":
                self.assertNotIn('"' + glance_id + '"', glance_layout)
        self.assertIn("glanceRegistry.allGlances()", glance_layout)
        registry = self.read(ROOT / "src" / "glanceregistry.cpp")
        self.assertIn("if (mappingChanged)", registry)
        self.assertNotIn('root["glances"]', registry)
        self.assertNotIn('glancesChanged() &&', registry)
        self.assertIn("Desktop.showWorkouts()", glance_layout)
        self.assertIn("Desktop.showFitnessGlance(record)", glance_layout)
        # A tap before Fitness has published (empty registry after boot)
        # still routes by the catalogue's fitness id.
        self.assertIn("if (!record)", glance_layout)
        self.assertIn('"glanceId": glanceEntry.fitnessId', glance_layout)
        self.assertNotIn("record && Desktop.showFitnessGlance", glance_layout)
        self.assertIn('Desktop.showSettingsPage("glances")', glance_layout)
        self.assertIn("contentY = originY", glance_layout)
        self.assertIn("function onGlancesPageRequested()", glance_layout)
        # The Fitness runtime is the only publisher of the Fitness cards and
        # starts lazily, so showing the page asks the host to schedule that
        # start (the host defers it with a one-shot timer; this page holds
        # no timer, and nothing runs inside the swipe or on the wake path).
        self.assertNotIn("fitnessHost.refreshGlances()", glance_layout)
        self.assertEqual(
            glance_layout.count("fitnessHost.scheduleGlanceRefresh()"), 1)
        self.assertEqual(
            glance_layout.count("fitnessHost.cancelGlanceRefresh()"), 1)
        self.assertIn("neededSources.fitness === true", glance_layout)
        host_source = self.read(ROOT / "src" / "fitnessshellhost.cpp")
        self.assertIn("m_glanceRefreshTimer.setSingleShot(true)", host_source)
        self.assertIn("m_glanceRefreshTimer.stop()", host_source)
        self.assertIn("function showPinnedGlances()", glance_layout)
        self.assertIn("import QtQuick 2.12", glance_layout)
        self.assertIn("\nListView {\n", glance_layout)
        self.assertNotIn("reuseItems:", glance_layout)
        self.assertIn(
            "glanceList.rows.length * glanceList.cardHeight",
            glance_layout,
        )
        self.assertIn('objectName: "glanceCardLoader"', glance_layout)
        self.assertNotIn("cachedHeight", glance_layout)
        self.assertIn("model: glanceList.rows", glance_layout)
        self.assertIn('source: "qrc:/qml/GlanceCard.qml"', glance_layout)
        self.assertIn("asynchronous: false", glance_layout)
        self.assertNotIn("active: {", glance_layout)
        self.assertNotIn("glanceRefreshTimer", glance_layout)

        # A card's tap and long press both come from the card itself.
        self.assertIn("onClicked: card.activated()", glance_card)
        self.assertIn("onPressAndHold: card.longPressed()", glance_card)
        self.assertIn("function onLongPressed()", glance_layout)

        # Calendar, notifications, weather and sun load lazily, after the
        # first visit and only while a glance of the list needs them.
        for source in ("calendar", "notifications", "weather", "sun", "alarm",
                       "music"):
            self.assertIn(
                "glanceList.neededSources.%s === true" % source,
                glance_layout,
            )
        self.assertEqual(6, glance_layout.count("asynchronous: true"))
        self.assertEqual(6, glance_layout.count("active: glanceList.everShown"))

    def test_glances_settings_page_shares_the_glance_list_catalogue(self):
        catalog = self.read(QML / "GlanceCatalog.js")
        data = self.read(QML / "GlanceData.js")
        page = self.read(SETTINGS / "GlancesPage.qml")
        main = self.read(SETTINGS / "main.qml")
        qrc = self.read(ROOT / "src" / "resources.qrc")
        glance_layout = self.read(
            ROOT / "src" / "applauncher" / "006-glances.qml"
        )

        catalog_ids = re.findall(
            r'"([a-z0-9:.-]+)"',
            catalog.split("var ids = [", 1)[1].split("]", 1)[0],
        )
        defined = set(
            re.findall(
                r'^    "([a-z0-9:.-]+)": \{$',
                catalog.split("var fitness = {", 1)[1].split(
                    "// The order of the", 1)[0],
                re.MULTILINE,
            )
        )
        self.assertEqual(23, len(catalog_ids))
        self.assertEqual(len(catalog_ids), len(set(catalog_ids)))
        self.assertEqual(set(catalog_ids), defined)
        # Daily Activity is gone; nothing is pinned or mandatory.
        self.assertNotIn("activity", catalog_ids)
        self.assertNotIn("mandatoryId", catalog + page + glance_layout)
        self.assertNotIn("/desktop/bolide/glances/order", page + glance_layout)
        self.assertNotIn("/desktop/bolide/glances/hidden", page + glance_layout)
        for removed in ("health", "altitude", "floors-climbed", "body-battery",
                        "pulse-ox", "temperature"):
            self.assertNotIn('"' + removed + '"', catalog)
        for glance_id in ("recovery-time", "workouts"):
            self.assertNotIn(
                '"' + glance_id + '",',
                catalog.split("var defaultList = [", 1)[1].split("]", 1)[0],
            )
        default_list = re.findall(
            r'^    ([\w"-]+),?$',
            catalog.split("var defaultList = [", 1)[1].split("]", 1)[0],
            re.MULTILINE,
        )
        self.assertEqual(
            ['"start-workout"', '"steps"', '"heart-rate"', '"calories"',
             "calculatorId", '"calendar"'],
            default_list,
        )

        # Both pages read and write the one persisted list.
        for source in (page, glance_layout):
            self.assertIn("key: GlanceCatalog.listKey", source)
            self.assertIn("defaultValue: GlanceCatalog.defaultList", source)
        self.assertIn(
            'import "qrc:/qml/GlanceCatalog.js" as GlanceCatalog',
            glance_layout,
        )
        self.assertIn(
            'import "../GlanceCatalog.js" as GlanceCatalog', page
        )
        for helper in ("withAdded", "withRemoved", "movedList",
                       "availableIds", "normalizedList"):
            self.assertIn("GlanceCatalog." + helper, page)
        self.assertIn("GlanceCatalog.rows(", glance_layout)
        self.assertIn("GlanceCatalog.entry(", glance_layout)

        # Opening the menu must not cost anything while the screen is off:
        # no timers, no connections, no animation, nothing deferred.
        for source in (page, catalog, data):
            for forbidden in (r"\bTimer\b", r"\bConnections\b",
                              r"callLater", r"\bBehavior\s+on\b",
                              r"\bAnimation\b", r"\bsetTimeout\b"):
                self.assertIsNone(re.search(forbidden, source), forbidden)
        # The installed-app list is read only by the page that is open.
        self.assertIn("GlanceInstalledApps", page)
        self.assertIn("Loader", page)

        self.assertIn("Component { id: glancesLayer; GlancesPage {} }", main)
        self.assertIn('"glances": glancesLayer', main)
        self.assertIn('pageKey: "glances"', main)
        self.assertIn(
            '<file alias="settings/GlancesPage.qml">'
            "qml/settings/GlancesPage.qml</file>",
            qrc,
        )
        for alias, path in (
            ("GlanceCatalog.js", "qml/GlanceCatalog.js"),
            ("GlanceData.js", "qml/GlanceData.js"),
            ("GlanceStyle.qml", "qml/GlanceStyle.qml"),
            ("GlanceBar.qml", "qml/GlanceBar.qml"),
            ("GlanceCard.qml", "qml/GlanceCard.qml"),
            ("GlanceSpark.qml", "qml/GlanceSpark.qml"),
            ("glances/GlanceInstalledApps.qml",
             "qml/glances/GlanceInstalledApps.qml"),
            ("glances/GlanceSourceCalendar.qml",
             "qml/glances/GlanceSourceCalendar.qml"),
            ("glances/GlanceSourceNotifications.qml",
             "qml/glances/GlanceSourceNotifications.qml"),
            ("glances/GlanceSourceWeather.qml",
             "qml/glances/GlanceSourceWeather.qml"),
            ("glances/GlanceSourceSun.qml",
             "qml/glances/GlanceSourceSun.qml"),
            ("glances/SunGlance.js", "qml/glances/SunGlance.js"),
            ("glances/Solar.js", "qml/glances/Solar.js"),
            ("glances/GlanceSourceAlarm.qml",
             "qml/glances/GlanceSourceAlarm.qml"),
            ("glances/AlarmGlance.js", "qml/glances/AlarmGlance.js"),
            ("glances/GlanceSourceMusic.qml",
             "qml/glances/GlanceSourceMusic.qml"),
        ):
            self.assertIn(
                '<file alias="%s">%s</file>' % (alias, path), qrc
            )
            self.assertTrue((ROOT / "src" / path).is_file(), path)

    def test_glance_views_keep_every_look_value_in_one_style_object(self):
        # GLANCES_SPEC.md section 3: sizes and colours live in GlanceStyle
        # and the catalogue, never in the card, the bar or the list.
        card = self.read(QML / "GlanceCard.qml")
        bar = self.read(QML / "GlanceBar.qml")
        spark = self.read(QML / "GlanceSpark.qml")
        data = self.read(QML / "GlanceData.js")
        layout = self.read(
            ROOT / "src" / "applauncher" / "006-glances.qml"
        )
        style = self.read(QML / "GlanceStyle.qml")

        self.assertIn("pragma Singleton", style)
        self.assertIn("UiScale", style)
        for name, source in (
            ("GlanceCard.qml", card),
            ("GlanceBar.qml", bar),
            ("GlanceSpark.qml", spark),
            ("GlanceData.js", data),
            ("006-glances.qml", layout),
        ):
            self.assertIsNone(
                re.search(r"#[0-9a-fA-F]{3,8}\b", source), name
            )
            self.assertIsNone(
                re.search(r"Qt\.rgba|Qt\.(darker|lighter|tint)", source),
                name,
            )
            # Foreground stays fully opaque: no alpha anywhere in a card.
            self.assertIsNone(re.search(r"\bopacity\s*:", source), name)
            self.assertIsNone(re.search(r"font\.pixelSize\s*:\s*\d", source), name)
        # Sizes come from GlanceStyle, so the list and cards only use it.
        self.assertIn("GlanceStyle.", card)
        self.assertIn("GlanceStyle.", bar)
        self.assertIn("GlanceStyle.targetVisibleCards", layout)
        self.assertIn("GlanceStyle.cardMinHeight", layout)
        # No timers, polling or animation in anything a glance draws.
        for path in (
            QML / "GlanceCard.qml",
            QML / "GlanceBar.qml",
            QML / "GlanceSpark.qml",
            QML / "glances" / "GlanceInstalledApps.qml",
            QML / "glances" / "GlanceSourceCalendar.qml",
            QML / "glances" / "GlanceSourceNotifications.qml",
            QML / "glances" / "GlanceSourceWeather.qml",
            QML / "glances" / "GlanceSourceSun.qml",
            QML / "glances" / "SunGlance.js",
            QML / "glances" / "Solar.js",
            QML / "glances" / "GlanceSourceAlarm.qml",
            QML / "glances" / "AlarmGlance.js",
            QML / "glances" / "GlanceSourceMusic.qml",
            QML / "details" / "DetailsSun.js",
            QML / "details" / "SunDetail.qml",
            QML / "details" / "DetailsHikes.js",
            QML / "details" / "DetailsVo2.js",
            QML / "details" / "Vo2Detail.qml",
            QML / "details" / "DetailsTraining.js",
            QML / "details" / "TrainingDetail.qml",
            QML / "details" / "DetailsTrainingEffect.js",
            QML / "details" / "TrainingEffectDetail.qml",
            QML / "details" / "DetailsEndurance.js",
            QML / "details" / "EnduranceDetail.qml",
            QML / "details" / "DetailsLastActivity.js",
            QML / "details" / "LastActivityDetail.qml",
            QML / "details" / "DetailsDaily.js",
            QML / "details" / "DetailsSteps.js",
            QML / "details" / "StepsDetail.qml",
            QML / "details" / "DetailsHeartRate.js",
            QML / "details" / "HeartRateDetail.qml",
            QML / "details" / "DetailsSleep.js",
            QML / "details" / "SleepDetail.qml",
            QML / "details" / "DetailHypnogram.qml",
            QML / "details" / "DetailsCalories.js",
            QML / "details" / "CaloriesDetail.qml",
            QML / "details" / "DetailsReadiness.js",
            QML / "details" / "ReadinessDetail.qml",
            ROOT / "src" / "applauncher" / "006-glances.qml",
        ):
            source = self.read(path)
            for forbidden in (r"\bTimer\b", r"callLater",
                              r"\bAnimation\b", r"\bBehavior\s+on\b"):
                self.assertIsNone(re.search(forbidden, source), (path, forbidden))

    def test_glance_details_are_light_demand_gated_and_style_only(self):
        # GLANCE_DETAILS.md: a detail is built only when it is opened, holds
        # no timer, polls nothing, and takes every size and colour from
        # GlanceStyle like the glance cards do.
        sources = sorted((QML / "details").glob("*"))
        sources.append(SETTINGS / "GlanceDetailPage.qml")
        self.assertGreaterEqual(len(sources), 12)
        for path in sources:
            source = self.read(path)
            name = path.name
            self.assertIsNone(re.search(r"#[0-9a-fA-F]{3,8}\b", source), name)
            self.assertIsNone(
                re.search(r"Qt\.rgba|Qt\.(darker|lighter|tint)", source), name
            )
            self.assertIsNone(re.search(r"\bopacity\s*:", source), name)
            self.assertIsNone(re.search(r"font\.pixelSize\s*:\s*\d", source), name)
            for forbidden in (r"\bTimer\b", r"callLater", r"\bAnimation\b",
                              r"\bBehavior\s+on\b", r"\bTransition\b",
                              r"XMLHttpRequest", r"\bWorkerScript\b"):
                self.assertIsNone(re.search(forbidden, source), (name, forbidden))
        # Every detail file ships in the resource file.
        qrc = self.read(ROOT / "src" / "resources.qrc")
        for path in sources:
            if path.parent == QML / "details":
                self.assertIn("details/" + path.name, qrc, path.name)
        self.assertIn("settings/GlanceDetailPage.qml", qrc)
        # A page is created by the settings layer on demand, as a Component.
        main = self.read(SETTINGS / "main.qml")
        self.assertIn(
            'Component { id: weatherDetailLayer; '
            'GlanceDetailPage { detailKey: "weather" } }', main
        )
        self.assertIn('"weather-detail": weatherDetailLayer', main)
        for key in ("sun", "vo2", "training", "training-effect",
                    "endurance", "last-activity", "steps", "heart-rate",
                    "sleep", "calories", "readiness"):
            head, *tail = key.split("-")
            layer = head + "".join(word.capitalize() for word in tail)
            self.assertIn(
                'Component { id: %sDetailLayer; '
                'GlanceDetailPage { detailKey: "%s" } }' % (layer, key), main
            )
            self.assertIn('"%s-detail": %sDetailLayer' % (key, layer), main)

    def test_quick_panel_toggles_never_look_disabled(self):
        # An off toggle used to be drawn at 20-30 % opacity, so most of the
        # pull-down looked greyed out. Every toggle state stays solid; the
        # on/off difference is the fill, ring and icon colour.
        source = self.read(QML / "quickpanel" / "QuickPanelToggle.qml")
        opacities = [float(v) for v in re.findall(
            r"opacity\s*:[^\n]*?\b(\d*\.\d+|\d+)\b", source)]
        self.assertTrue(opacities)
        self.assertGreaterEqual(min(opacities), 0.7, opacities)
        self.assertNotIn("ma.checkable ? 0.", source)
        self.assertIn("border.width: ma.checkable && !ma.checked", source)
        self.assertIn('ma.checkable && ma.checked ? "#f0f0f0"', source)

    def test_sound_page_never_looks_disabled_and_audio_is_demand_driven(self):
        # Audio is demand-gated off on the watch. The Sound page used to draw
        # its mute circle at 20-40 % opacity, so it looked greyed out, and
        # VolumeControl connected to PulseAudio once and never again.
        sound = self.read(SETTINGS / "SoundPage.qml")
        opacities = [float(v) for v in re.findall(
            r"opacity\s*:[^\n]*?\b(\d*\.\d+|\d+)\b", sound)]
        self.assertTrue(opacities)
        self.assertGreaterEqual(min(opacities), 1.0, opacities)
        self.assertNotRegex(sound, r"\benabled\s*:")
        for forbidden in ("Timer", "callLater", "Animation", "Behavior on"):
            self.assertNotIn(forbidden, sound)
        self.assertIn('objectName: "soundMuteButton"', sound)
        self.assertIn("Math.max(Dims.w(27), UiScale.controlPx(56))", sound)
        self.assertIn('"#222222"', sound)
        self.assertIn('"#f0f0f0"', sound)
        self.assertNotIn("requestAudio", sound)
        levels = self.read(QML / "sound" / "SoundLevels.qml")
        self.assertIn('key: "/desktop/bolide/last-volume"', levels)
        for forbidden in ("Timer", "callLater"):
            self.assertNotIn(forbidden, levels)
        # Showing the level never asks for audio; only a touch does.
        self.assertEqual(levels.count("control.requestAudio()"), 1)
        completed = levels.split("Component.onCompleted", 1)[1].split("\n    }", 1)[0]
        self.assertNotIn("requestAudio", completed)

        control = self.read(ROOT / "src" / "volumecontrolcore.cpp")
        header = self.read(ROOT / "src" / "volumecontrolcore.h")
        facade = self.read(ROOT / "src" / "volumecontrol.h")
        lease = self.read(ROOT / "src" / "powerdaudiolease.cpp")
        self.assertIn("Q_PROPERTY(bool available READ available", header)
        # Lipstick allocates 48 bytes for its own VolumeControl and then runs
        # this class's constructor: the shell's class must stay a thin shell
        # with a single pointer, and the state belongs to the core.
        self.assertIn("static_assert(sizeof(VolumeControl)", facade)
        self.assertEqual(re.findall(r"^\s*[\w<>]+\s*\*?\s*m_\w+;", facade, re.M),
                         ["    QSharedPointer<VolumeControlCore> m_core;"])
        self.assertIn("QDBusServiceWatcher", control)
        self.assertIn("org.pulseaudio.Server", control)
        # No polling: every timer is single shot and none starts in a
        # constructor; the only ones that run exist while audio is wanted.
        for source in (control, lease):
            self.assertNotIn("setInterval", source)
            self.assertNotIn("startTimer(", source)
            self.assertNotIn("QTimer::singleShot(0", source)
        self.assertIn("m_retryTimer.setSingleShot(true)", control)
        self.assertIn("m_idleTimer.setSingleShot(true)", control)
        self.assertIn("m_renewTimer.setSingleShot(true)", lease)
        constructor = control.split("VolumeControlCore::VolumeControlCore", 1)[1].split(
            "VolumeControlCore::~VolumeControlCore", 1)[0]
        self.assertNotRegex(constructor, r"Timer\.start\(")
        self.assertNotIn("armIdleTimer()", constructor)
        # powerd lease: asynchronous, never a blocking call on the GUI thread.
        self.assertIn("AcquireAudioLease", lease)
        self.assertIn("RenewAudioLease", lease)
        self.assertIn("ReleaseAudioLease", lease)
        self.assertIn("asyncCall", lease)
        self.assertNotIn("QDBusConnection::BlockWithGui", lease)

    def test_glance_tap_does_no_work_before_it_launches(self):
        # A tap hands over to the launcher or the detail page at once: the
        # handler is a switch of direct calls, with no loader, model rebuild
        # or file access in front of them (under 500 ms to a visible app).
        layout = self.read(ROOT / "src" / "applauncher" / "006-glances.qml")
        start = layout.index("function activate(glanceEntry, record)")
        end = layout.index("anchors.fill: parent", start)
        handler = layout[start:end]
        for forbidden in (r"Loader", r"\.source\s*=", r"\.active\s*=",
                          r"XMLHttpRequest", r"setTimeout", r"Qt\.createComponent",
                          r"refreshSources", r"\.sync\(", r"incubate"):
            self.assertIsNone(re.search(forbidden, handler), forbidden)
        self.assertIn("Desktop.showSettingsPage(glanceEntry.detail)", handler)
        self.assertIn("launchInstalledApp(glanceEntry.target)", handler)
        launch = layout[layout.index("function launchInstalledApp"):start]
        self.assertIn("Desktop.launchApplication(", launch)
        for forbidden in (r"Loader", r"XMLHttpRequest", r"Qt\.createComponent",
                          r"incubate"):
            self.assertIsNone(re.search(forbidden, launch), forbidden)

    def test_watchface_selection_is_clickable_across_launchers(self):
        glance_layout = self.read(
            ROOT / "src" / "applauncher" / "006-glances.qml"
        )
        glance_card = self.read(QML / "GlanceCard.qml")
        shell_main = self.read(QML / "MainScreen.qml")
        shell_selector = self.read(SETTINGS / "WatchfaceSelector.qml")
        launcher_main = self.read(
            SOURCE_ROOT / "bolide-launcher" / "src" / "qml" / "MainScreen.qml"
        )
        settings_selector = self.read(
            SOURCE_ROOT
            / "bolide-settings"
            / "src"
            / "qml"
            / "WatchfaceSelector.qml"
        )
        settings_page = self.read(
            SOURCE_ROOT
            / "bolide-settings"
            / "src"
            / "qml"
            / "WatchfacePage.qml"
        )

        self.assertIn(
            "active: centerPanelItem.nightstandWatchfaceActive",
            shell_main,
        )
        self.assertIn(
            "active: nightstandWatchfaceActive",
            launcher_main,
        )
        for selector in (shell_selector, settings_selector):
            self.assertIn("z: 10", selector)
            self.assertIn("selectSource", selector)
            self.assertIn("watchfacePreviewGrid", selector)
            self.assertIn("clip: true", selector)
        self.assertIn("signal selectionCommitted(string source)", settings_selector)
        self.assertIn("onSelectionCommitted", settings_page)
        # Tap and long press both open something; long press opens the same
        # Settings -> Glances menu as the Edit row.
        self.assertIn('Desktop.showSettingsPage("glances")', glance_layout)
        self.assertIn("Desktop.showFitnessGlance(record)", glance_layout)
        self.assertIn("onClicked: card.activated()", glance_card)
        self.assertIn("onPressAndHold: card.longPressed()", glance_card)
        self.assertNotIn("activationTimer", glance_card)
        self.assertNotIn("editMode", glance_layout)

        shell_recipe = self.read(
            ROOT.parent
            / "meta-bolide"
            / "recipes-bolide"
            / "bolide-shell"
            / "bolide-shell_git.bb"
        )
        self.assertIn("pkg_postinst:${PN}()", shell_recipe)
        self.assertIn(
            "touch /usr/share/bolide-launcher/applauncher/006-glances.qml",
            shell_recipe,
        )

    def test_main_screen_dbus_objects_are_siblings(self):
        main = self.read(QML / "MainScreen.qml")
        lines = main.splitlines()
        power_line = next(
            index for index, line in enumerate(lines)
            if line.strip() == "DBusInterface {"
            and index + 1 < len(lines)
            and lines[index + 1].strip() == "id: powerProfileDbus"
        )
        owner_line = next(
            index for index, line in enumerate(lines)
            if line.strip() == "Connections {"
            and index + 1 < len(lines)
            and lines[index + 1].strip() == "target: powerdDisplay"
        )
        self.assertEqual(
            len(lines[power_line]) - len(lines[power_line].lstrip()),
            len(lines[owner_line]) - len(lines[owner_line].lstrip()),
        )
        self.assertGreater(owner_line, power_line)

    def test_shell_does_not_subscribe_to_all_system_bus_owner_changes(self):
        # An unfiltered org.freedesktop.DBus NameOwnerChanged handler wakes the
        # shell for every transient system-bus client, screen on or off.
        for path in (QML / "MainScreen.qml", QML / "QuickPanel.qml"):
            source = self.read(path)
            self.assertNotIn("systemDbusMonitor", source)
            self.assertNotIn("function nameOwnerChanged", source)
        for path in sorted(QML.rglob("*.qml")):
            if path.parent.name in ("compositor", "quickpanel"):
                continue
            source = self.read(path)
            for block in re.findall(
                    r"DBusInterface\s*\{[^}]*\}", source, re.S):
                if 'service: "org.freedesktop.DBus"' in block:
                    self.assertNotIn("signalsEnabled: true", block, path)

    def test_charging_animations_stop_while_display_is_off(self):
        main = self.read(QML / "MainScreen.qml")
        quick = self.read(QML / "QuickPanel.qml")
        self.assertIn(
            "QuickPanel { displayActive: Lipstick.compositor.displayOn }",
            main,
        )
        self.assertIn("property bool displayActive: true", quick)
        flash = quick.split("id: flashIcon", 1)[1].split("Label {", 1)[0]
        self.assertRegex(
            flash,
            r"running: isCharging && options\.value\.batteryAnimation\s*"
            r"&& rootitem\.displayActive",
        )
        meter = quick.split("id: valueMeter", 1)[1].split("Icon {", 1)[0]
        self.assertRegex(
            meter,
            r"enableAnimations: batteryChargePercentage\.known\s*"
            r"&& options\.value\.batteryAnimation\s*"
            r"&& rootitem\.displayActive",
        )

    def test_compositor_guards_missing_home_qml(self):
        compositor = self.read(QML / "compositor.qml")
        self.assertIn("&& Desktop.panelsGrid", compositor)
        self.assertIn('console.warn("[SHELL] Failed to wrap window', compositor)
        self.assertIn("if (Desktop.desktop)", compositor)
        self.assertIn("w.window && w.window.rootItem", compositor)
        self.assertIn("? w.window.rootItem.z : 1", compositor)

    def test_invoker_children_use_wayland_after_compositor_initialization(self):
        main = self.read(ROOT / "src" / "main.cpp")
        self.assertLess(
            main.index("HomeApplication app"),
            main.index('qputenv("EGL_PLATFORM"'),
        )
        self.assertLess(
            main.index('qputenv("QT_QPA_PLATFORM"'),
            main.index("app.mainWindowInstance()->showFullScreen()"),
        )
        self.assertIn('QByteArrayLiteral("wayland")', main)
        self.assertIn(
            'qputenv("QT_WAYLAND_DISABLE_WINDOWDECORATION"',
            main,
        )

        launcher = self.read(ROOT / "src" / "applauncher.cpp")
        self.assertIn(
            'env.insert(QStringLiteral("EGL_PLATFORM"), '
            'QStringLiteral("wayland"))',
            launcher,
        )
        self.assertIn(
            'env.insert(QStringLiteral("QT_QPA_PLATFORM"), '
            'QStringLiteral("wayland"))',
            launcher,
        )

    def test_quick_panel_migrates_fixed_and_supported_toggle_ids(self):
        quick = self.read(QML / "QuickPanel.qml")
        settings = self.read(SETTINGS / "QuickPanelPage.qml")

        self.assertIn("Layout.visibleToggles(sliderToggles.value", quick)
        self.assertIn("Layout.migratedOrder(sliderToggles.value", quick)
        self.assertNotIn("pressDelay: 200", quick)
        self.assertIn(
            '"airplaneModeToggle": airplaneModeToggleComponent',
            quick,
        )
        self.assertNotIn("NetworkManager { id: networkManager }", quick)
        self.assertIn("id: airplaneModeToggleComponent", quick)
        self.assertIn("AirplaneControl {", quick)
        self.assertIn("onClicked: airplaneControl.toggle()", quick)
        self.assertNotIn("networkManager.offlineMode", quick)

        self.assertIn("function isFixedToggle(toggleId)", settings)
        self.assertIn("if (isFixedToggle(toggleId))", settings)
        self.assertIn("return true", settings)

    def test_glance_launcher_registry_is_packaged_and_exposed(self):
        main = self.read(ROOT / "src" / "main.cpp")
        cmake = self.read(ROOT / "src" / "CMakeLists.txt")
        launcher = self.read(
            ROOT / "src" / "applauncher" / "006-glances.qml"
        )
        self.assertIn("#include \"glanceregistry.h\"", main)
        self.assertIn("new GlanceRegistry(&app)", main)
        self.assertIn("glanceRegistry->registerService()", main)
        self.assertIn(
            '"glanceRegistry", glanceRegistry',
            main,
        )
        self.assertIn("glanceregistry.cpp", cmake)
        self.assertIn("glanceregistry.h", cmake)
        self.assertIn("typeof glanceRegistry !== \"undefined\"", launcher)
        self.assertIn("glanceRegistry.allGlances()", launcher)
        self.assertIn("function onGlancesChanged()", launcher)

    def test_launcher_clicks_mark_user_launches_for_compositor(self):
        desktop = self.read(QML / "desktop.js")
        main = self.read(QML / "MainScreen.qml")
        self.assertIn("launchTimestamp = Date.now()", desktop)
        self.assertIn("launchAppName = app.title", desktop)
        self.assertIn("function launchApplication(app)", desktop)
        self.assertIn("requestInteractionBoost", desktop)
        self.assertLess(
            desktop.index("launchTimestamp = Date.now()"),
            desktop.index("requestInteractionBoost()"),
        )
        self.assertLess(
            desktop.index("requestInteractionBoost()"),
            desktop.index("app.launchApplication()"),
        )
        self.assertIn("Desktop.requestInteractionBoost = function(durationMs)", main)
        self.assertIn('"RequestInteractionBoost"', main)
        self.assertIn('"type": "i", "value": durationMs > 0 ? durationMs : 5000', main)

        launchers = sorted((ROOT / "src" / "applauncher").glob("*.qml"))
        self.assertGreater(len(launchers), 0)
        for launcher in launchers:
            source = self.read(launcher)
            self.assertIn('import "qrc:/qml/desktop.js" as Desktop', source)
            self.assertIn("Desktop.launchApplication(", source)
            self.assertNotRegex(
                source,
                r"(?:model\.object|appItem|root\.selectedLauncherItem)"
                r"\.launchApplication\(\)",
            )

    def test_touch_down_boosts_cores_before_the_launching_tap(self):
        desktop = self.read(QML / "desktop.js")
        main = self.read(QML / "MainScreen.qml")
        gesture = self.read(ROOT / "src" / "gesturefilterarea.cpp")
        self.assertIn("onTouchPressed: if (!displayAmbient) Desktop.touchBoost()", main)
        self.assertIn("function touchBoost()", desktop)
        self.assertIn("now - lastTouchBoostMs < 2000", desktop)
        self.assertIn("requestInteractionBoost(4000)", desktop)
        press = gesture.index("case QEvent::MouseButtonPress:")
        self.assertIn("emit touchPressed();", gesture[press:press + 120])
        self.assertIn("emit touchPressed();", gesture[gesture.index("::mousePressEvent"):])

    def test_watchface_clamps_late_battery_color_lookup(self):
        watchface = self.read(
            ROOT / "src" / "watchfaces" / "000-default-digital.qml"
        )
        self.assertIn("segmentedArc.colorArray.length - 1", watchface)
        self.assertIn("Math.max(0, Math.min(", watchface)

    def test_health_page_has_required_dbus_calls_without_polling(self):
        health = self.read(SETTINGS / "HealthPage.qml")
        for method in (
            "GetHealthSettings",
            "SetHealthSettings",
            "GetCurrentState",
            "GetSensorDiagnostics",
        ):
            self.assertIn(method, health)
        self.assertNotRegex(health, r"\bTimer\s*\{")
        self.assertIn("ten_minute_burst", health)
        self.assertIn("HRV and SpO2 are not supported on this watch", health)
        profile_edit = self.read(SETTINGS / "ProfileEditPage.qml")
        self.assertIn("HRV: not supported", profile_edit)
        self.assertIn("SpO2: not supported", profile_edit)
        self.assertNotIn('updateSensor("spo2"', profile_edit)

    def test_failed_health_write_is_visible_and_rolled_back(self):
        health = self.read(SETTINGS / "HealthPage.qml")
        helper = self.read(SETTINGS / "BatteryUi.js")
        self.assertIn("BatteryUi.healthSaveResult", health)
        self.assertIn("function healthSettingsEqual", helper)
        self.assertIn("visible: saveFault !== \"\"", health)
        self.assertIn("Not applied", helper)
        self.assertIn('"settings": rolledBack', helper)

    def test_health_readback_failure_stays_pending_instead_of_rolling_back(self):
        health = self.read(SETTINGS / "HealthPage.qml")
        helper = self.read(SETTINGS / "BatteryUi.js")
        self.assertIn("BatteryUi.healthUnconfirmedResult", health)
        self.assertIn("BatteryUi.healthReadbackResult", health)
        self.assertIn("confirmationPending = unconfirmed.pending", health)
        self.assertIn("&& !confirmationPending", health)
        self.assertIn("function healthUnconfirmedResult", helper)
        self.assertIn('"pending": true', helper)
        self.assertIn('"settings": confirmed', helper)
        self.assertIn('"retrySettings": intended', helper)
        self.assertIn("Retry intended settings", health)

    def test_week_profile_is_not_hidden_by_a_static_list(self):
        selector = self.read(SETTINGS / "ProfileSelectorPage.qml")
        profile_list = self.read(SETTINGS / "ProfileListPage.qml")
        helper = self.read(SETTINGS / "BatteryUi.js")
        for source in (selector, profile_list):
            self.assertIn("BatteryUi.profilesFromJson(result)", source)
            self.assertIn("for (var i = 0; i < profiles.length; i++)", source)
        self.assertNotIn('["week"]', selector)
        self.assertNotIn('model.id === "week"', selector)
        self.assertIn("Profile list reply was not an array", helper)

    def test_profile_activation_failure_does_not_claim_active(self):
        selector = self.read(SETTINGS / "ProfileSelectorPage.qml")
        self.assertIn("highlight: model.id === activeProfileId", selector)
        self.assertIn("if (success !== true)", selector)
        self.assertIn("profileIdBeforeActivation", selector)
        self.assertIn("BatteryUi.profileActivationResult", selector)
        self.assertIn("BatteryUi.profileReadbackResult", selector)
        self.assertIn("BatteryUi.profileUnconfirmedResult", selector)
        self.assertIn('"activeProfileId": ""', self.read(SETTINGS / "BatteryUi.js"))
        self.assertIn("Intended profile: unconfirmed", selector)
        self.assertIn("activationGeneration", selector)
        self.assertIn("Verify profile activation", selector)
        self.assertIn("Cancel pending profile", selector)
        self.assertGreaterEqual(selector.count("visible: pendingProfileId !== \"\""), 2)
        self.assertIn("profileReadbackResult(\n                    pendingProfileId, newId", selector)

    def test_no_physical_device_battery_simulation_or_lifetime_claim(self):
        power = self.read(SETTINGS / "PowerManagerPage.qml")
        graph = self.read(SETTINGS / "BatteryHistoryGraph.qml")
        for forbidden in (
            "generateSimulatedHistory",
            "isEmulator",
            "Math.random",
            "estimatedDrainRate",
            "Days Remaining",
        ):
            self.assertNotIn(forbidden, power)
        self.assertIn('typedCall("GetBatteryHistory"', power)
        self.assertIn('{"type": "i", "value": 168}', power)
        self.assertIn('typedCall("GetBatteryPrediction"', power)
        self.assertIn("BatteryUi.batteryHistoryFromJson", power)
        self.assertIn("BatteryUi.batteryPredictionFromJson", power)
        self.assertIn("BatteryUi.currentStateFromJson", power)
        self.assertIn("historyState", power)
        self.assertIn("predictionState", power)
        self.assertIn("predictionData: batteryPrediction", power)
        self.assertIn("Prediction dashed line", graph)
        self.assertIn("hoursToFull", graph)
        self.assertIn("hoursRemaining", graph)
        helper = self.read(SETTINGS / "BatteryUi.js")
        self.assertIn(
            "entry.charger_connected !== undefined",
            helper,
        )
        self.assertIn(
            "normalizedEntry.charger_connected = entry.charger_connected",
            helper,
        )
        self.assertIn("normalizedEntry.screen_on = entry.screen_on", helper)
        self.assertIn(
            "normalizedEntry.workout_active = entry.workout_active",
            helper,
        )

    def test_battery_manager_has_truthful_loading_empty_and_error_states(self):
        power = self.read(SETTINGS / "PowerManagerPage.qml")
        graph = self.read(SETTINGS / "BatteryHistoryGraph.qml")
        for status in (
            "Loading profiles",
            "Active profile unavailable",
            "Loading battery history",
            "No recorded battery history",
            "Battery history unavailable",
            "Loading battery prediction",
            "Battery prediction unavailable",
            "Charging; time to full unavailable",
        ):
            self.assertIn(status, power)
        self.assertIn('historyState !== "ready"', power)
        self.assertIn('predictionState === "error"', power)
        self.assertIn("loadBatteryHistory()", power)
        self.assertIn("loadBatteryPrediction()", power)
        self.assertIn("onHistoryDataChanged", graph)
        self.assertIn("onPredictionDataChanged", graph)

    def test_profile_managed_display_controls_do_not_write_local_mce_state(self):
        sources = [
            self.read(SETTINGS / "DisplayPage.qml"),
            self.read(SETTINGS / "NightstandPage.qml"),
            self.read(QML / "QuickPanel.qml"),
            self.read(QML / "MainScreen.qml"),
        ]
        combined = "\n".join(sources)
        self.assertNotIn("lowPowerModeEnabled =", combined)
        self.assertNotIn("tiltToWake.enabled =", combined)
        self.assertIn("profile managed", self.read(SETTINGS / "DisplayPage.qml").lower())
        quick_sources = [
            self.read(QML / "QuickPanel.qml"),
            self.read(SETTINGS / "QuickPanelPage.qml"),
        ]
        for source in quick_sources:
            self.assertNotIn("aodToggle", source)
            self.assertNotIn("cinemaToggle", source)
            self.assertNotIn('enabled: false\n            opacity: 0.45', source)

    def test_nightstand_brightness_return_value_survives_restart(self):
        main = self.read(QML / "MainScreen.qml")
        self.assertIn('"/desktop/bolide/nightstand/saved-brightness"', main)
        self.assertNotIn("oldBrightness", main)
        self.assertIn("nightstandSavedBrightness.value < 0", main)
        self.assertIn("function restoreBrightness()", main)
        self.assertIn("function reconcile()", main)

    def test_nightstand_aod_override_is_scoped_and_restored(self):
        main = self.read(QML / "MainScreen.qml")
        nightstand = self.read(SETTINGS / "NightstandPage.qml")
        self.assertIn('typedCall("UpdateProfile"', main)
        self.assertIn("nightstandAodOverridePrevious", main)
        self.assertIn("Component.onDestruction: restore(false)", main)
        self.assertIn("if (!nightstandMode.ready", main)
        self.assertIn(
            "nightstandMode.ready && nightstandAlwaysOnDisplay.value", main)
        self.assertNotIn("nightstandAlwaysOnDisplay.value = false", main)
        self.assertIn("nightstandAodRetryRequest", main)
        self.assertIn("function profilesChanged()", main)
        self.assertIn(
            "nightstandAodController.profileChanged()", main
        )
        self.assertIn("function onServiceAvailableChanged()", main)
        self.assertIn("if (powerdDisplay.serviceAvailable)", main)
        self.assertIn("nightstandAodController.sync()", main)
        self.assertIn("property string transactionKind", main)
        self.assertIn("property string transactionProfileId", main)
        self.assertIn("property bool profileInspectionBusy", main)
        self.assertIn("nightstandProfileChangeAction", main)
        self.assertIn("nightstandRestoreTarget", main)
        self.assertIn("nightstandRestoreVerification", main)
        self.assertIn("nightstandEmptyActiveProfileAction", main)
        self.assertIn(
            "Nightstand active profile read-back was empty", main
        )
        controller = main.split("id: nightstandAodController", 1)[1].split(
            "Connections {", 1)[0]
        self.assertNotRegex(controller, r"\bTimer\s*\{")
        self.assertIn("Always-on display while docked", nightstand)
        self.assertIn("Nightstand AOD is pending verification", nightstand)
        self.assertIn("nightstandAodOverrideFault", nightstand)
        self.assertIn("Retry Nightstand AOD", nightstand)
        self.assertIn("profileAodStatus()", nightstand)
        self.assertIn("function nightstandApplyFailure", self.read(SETTINGS / "BatteryUi.js"))
        self.assertIn("function nightstandRestoreFailure", self.read(SETTINGS / "BatteryUi.js"))
        self.assertIn(
            "function nightstandProfileChangeAction",
            self.read(SETTINGS / "BatteryUi.js"),
        )
        action_source = self.read(SETTINGS / "BatteryUi.js")
        self.assertIn('if (!state.activeProfileId || !state.baseProfileId)', action_source)
        self.assertIn(
            'return state.activeProfileId === state.baseProfileId',
            action_source,
        )
        self.assertIn(
            "function nightstandRestoreVerification",
            self.read(SETTINGS / "BatteryUi.js"),
        )
        self.assertNotIn("lowPowerModeEnabled =", nightstand)

    def test_nonpreset_retention_has_an_editor_and_truthful_display(self):
        health = self.read(SETTINGS / "HealthPage.qml")
        helper = self.read(SETTINGS / "BatteryUi.js")
        self.assertIn("BatteryUi.retentionValues", health)
        self.assertIn("customRetentionDays", health)
        self.assertIn("Other number of days", health)
        self.assertIn("retentionLabel(customRetentionDays)", health)
        self.assertIn("function retentionValues", helper)

    def test_display_off_hides_and_resets_retained_settings(self):
        compositor = self.read(QML / "compositor.qml")
        panel = self.read(QML / "SettingsPanel.qml")
        self.assertIn("onDisplayOff:", compositor)
        self.assertIn("settingsPanel.displayTurnedOff(openApp.keepable())", compositor)
        self.assertIn("settingsPanel.dropStalePage()", compositor)
        self.assertIn("settingsLoader.item.backToMainMenu()", panel)

    def test_gesture_disabling_window_cannot_be_swiped_closed(self):
        compositor = self.read(QML / "compositor.qml")
        area = compositor.split("id: gestureArea", 1)[1].split(
            "property real swipeThreshold", 1
        )[0]
        for edge in ("acceptsDown", "acceptsRight"):
            body = area.split(edge + ":", 1)[1]
            body = re.split(r"\n\s+\w+:", body, maxsplit=1)[0]
            self.assertIn(
                "!comp.topmostWindowRequestsGesturesDisabled", body, edge
            )

    def test_ambient_refresh_does_not_latch_display_on(self):
        compositor = self.read(QML / "compositor.qml")
        about = compositor.split("onDisplayAboutToBeOn: {", 1)[1].split(
            "onDisplayOn: {", 1
        )[0]
        self.assertRegex(
            about,
            r"if \(!comp\.displayAmbient\) \{\s*comp\.displayOn = true",
        )
        on = compositor.split("onDisplayOn: {", 1)[1].split("}", 1)[0]
        self.assertIn("comp.displayOn = true", on)

    def test_workout_state_is_observed_but_never_stopped_by_shell(self):
        health = self.read(SETTINGS / "HealthPage.qml")
        shell_qml = "\n".join(
            path.read_text(encoding="utf-8")
            for path in QML.rglob("*.qml")
        )
        self.assertIn("GetCurrentState", health)
        self.assertIn("workoutSummary(currentState)", health)
        self.assertNotIn('typedCall("StopWorkout"', shell_qml)
        self.assertNotIn('call("StopWorkout"', shell_qml)

    def test_health_page_and_helper_are_packaged(self):
        resources = self.read(ROOT / "src" / "resources.qrc")
        main = self.read(SETTINGS / "main.qml")
        self.assertIn("settings/HealthPage.qml", resources)
        self.assertIn("settings/BatteryUi.js", resources)
        self.assertIn('"health": healthLayer', main)

    def test_production_shell_has_no_direct_mce_contract(self):
        # RadioControl is the one sanctioned client of powerd's MCE radio
        # bridge (powerd owns radio demand gating); it must stay radio-only.
        radio_bridge = ROOT / "src" / "radiocontrol.cpp"
        radio_source = radio_bridge.read_text(encoding="utf-8")
        for call in ("get_radio_states", "req_radio_states_change", "radio_states_ind"):
            self.assertIn(call, radio_source)
        for forbidden in ("get_display", "display_status", "battery", "charger"):
            self.assertNotIn(forbidden, radio_source.lower())

        production_files = [
            path
            for path in (ROOT / "src").rglob("*")
            if path.is_file()
            and path != radio_bridge
            and path.suffix in {".qml", ".cpp", ".h", ".xml", ".txt"}
        ]
        production = "\n".join(
            path.read_text(encoding="utf-8", errors="replace")
            for path in production_files
        )
        for forbidden in (
            "com.nokia.mce",
            "Nemo.Mce 1.0",
            "MceBatteryLevel",
            "MceBatteryState",
            "MceChargerType",
            "mceiface",
        ):
            self.assertNotIn(forbidden, production)

        cmake = self.read(ROOT / "CMakeLists.txt") + self.read(
            ROOT / "src" / "CMakeLists.txt"
        )
        self.assertNotIn("find_package(Mce", cmake)
        self.assertIn("powerddisplayadapter.cpp", cmake)
        self.assertIn("powerdqnameddisplaytransport.cpp", cmake)
        self.assertIn('option(BUILD_TESTS "Configure the host-only bolide-shell unit tests" OFF)', cmake)
        self.assertIn("add_subdirectory(tests)", cmake)

    def test_mce_policy_is_only_consumed_through_powerd_adapter(self):
        display = self.read(SETTINGS / "DisplayPage.qml")
        quick = self.read(QML / "QuickPanel.qml")
        first_run = self.read(ROOT / "src" / "firstrun.cpp")
        for source in (display, quick, first_run):
            self.assertIn("powerd", source.lower())
            self.assertNotIn("com.nokia.mce", source)
        self.assertIn("powerdDisplay.setTapEnabled", display)
        self.assertIn("powerdDisplay.requestDisplayOff()", quick)
        self.assertIn("acquireInputLease", first_run)
        main = self.read(QML / "MainScreen.qml")
        self.assertIn("powerdDisplay.serviceAvailable", main)
        self.assertIn("powerdDisplay.telemetryKnown", main)
        self.assertNotIn(
            "nightstandEnabled.value && powerdDisplay.stateKnown", main
        )
        transport = self.read(ROOT / "src" / "powerdqnameddisplaytransport.cpp")
        for contract_name in (
            "GetDisplayState",
            "SetDisplayPolicy",
            "RequestDisplayState",
            "AcquireDisplayInputLease",
            "RenewDisplayInputLease",
            "ReleaseDisplayInputLease",
            "DisplayStateChanged",
        ):
            self.assertIn(
                contract_name,
                self.read(ROOT / "tests" / "tst_powerddisplayadapter.cpp"),
            )
        self.assertIn("m_bus.asyncCall", transport)
        self.assertIn(
            "stateSignal != QLatin1String(\"DisplayStateChanged\")",
            transport,
        )
        self.assertIn(
            "hasSignature(method, {QStringLiteral(\"b\")}",
            transport,
        )

    def test_all_battery_consumers_gate_unknown_battery_value(self):
        consumers = [
            self.read(QML / "QuickPanel.qml"),
            self.read(SETTINGS / "QuickPanelPage.qml"),
        ]
        for path in (ROOT / "src" / "watchfaces").glob("*.qml"):
            source = path.read_text(encoding="utf-8")
            if "batteryChargePercentage" in source:
                consumers.append(source)
        self.assertEqual(len(consumers), 21)

        for source in consumers:
            self.assertIn("powerdDisplay.batteryKnown", source)
            self.assertNotIn("text: batteryChargePercentage.percent +", source)
            self.assertNotIn("text: batteryChargePercentage.percent\n", source)
            self.assertIn("displayText: known", source)
            self.assertNotRegex(
                source,
                r"property int percent:\s*known[^;]*:\s*0",
            )
            self.assertIn(
                "property int percent: powerdDisplay.batteryLevel", source
            )
        for quick in consumers[:2]:
            self.assertIn(
                "enableAnimations: batteryChargePercentage.known", quick
            )
            self.assertIn("powerdDisplay.charging", quick)
        for watchface in consumers[2:]:
            self.assertGreaterEqual(
                watchface.count("batteryChargePercentage.known"), 1
            )
            self.assertRegex(
                watchface,
                r"visible:[^\n]*batteryChargePercentage\.known",
            )

    def test_charging_icons_track_powerd_charging_and_cable(self):
        charging_faces = [
            self.read(QML / "watchfaces" / "001-words-worte-palabras-mots.qml")
            if (QML / "watchfaces").exists()
            else self.read(ROOT / "src" / "watchfaces" / "001-words-worte-palabras-mots.qml"),
            self.read(ROOT / "src" / "watchfaces" / "013-analog-nordic.qml"),
            self.read(
                ROOT / "src" / "watchfaces"
                / "017-contemporary-digital-rings.qml"
            ),
        ]
        for source in charging_faces:
            self.assertIn("id: batteryIcon", source)
            icon = source.split("id: batteryIcon", 1)[1].split(
                "ColorOverlay", 1
            )[0]
            self.assertIn("powerdDisplay.chargingVisualActive", icon)
        self.assertIn(
            "visible: batteryIcon.visible", charging_faces[1]
        )
        self.assertIn(
            "visible: batteryIcon.visible", charging_faces[2]
        )

    def test_adaptive_scale_contract_is_shared_and_persisted_once(self):
        display = self.read(SETTINGS / "DisplayPage.qml")
        resources = self.read(ROOT / "src" / "resources.qrc")
        main = self.read(ROOT / "src" / "main.cpp")
        cmake = self.read(ROOT / "src" / "CMakeLists.txt")
        ui_scale = self.read(
            ROOT.parent / "meta-bolide" / "recipes-bolide"
            / "bolide-ui" / "files" / "UiScale.qml"
        )

        self.assertIn("import org.bolide.shellui 1.0", display)
        self.assertIn("UiScale.textSize", display)
        self.assertIn("UiScale.controlSize", display)
        self.assertIn("UiScale.fontFamily", display)
        self.assertIn("FontCatalog", display)
        self.assertIn("fontcatalog.cpp", cmake)
        self.assertIn('qmlRegisterType<FontCatalog>', main)
        self.assertIn("settings/AdaptiveLabeledSwitch.qml", resources)
        self.assertIn("settings/AdaptiveActionButton.qml", resources)
        self.assertIn("settings/AdaptiveOptionCycler.qml", resources)
        self.assertIn("settings/AdaptiveLabel.qml", resources)
        self.assertIn('/org/bolideos/settings/text-size', ui_scale)
        self.assertIn('/control-size', ui_scale)
        self.assertIn('/font-family', ui_scale)
        self.assertIn("return Math.max(base, minimum)", ui_scale)
        for key in ("text-size", "control-size", "font-family"):
            self.assertNotIn("/org/bolideos/settings/" + key, display)

    def test_settings_shared_controls_wrap_and_scale(self):
        compact = self.read(SETTINGS / "CompactListItem.qml")
        title = self.read(SETTINGS / "PageTitle.qml")
        action = self.read(SETTINGS / "AdaptiveActionButton.qml")
        option = self.read(SETTINGS / "AdaptiveOptionCycler.qml")
        switch = self.read(SETTINGS / "AdaptiveLabeledSwitch.qml")
        snap = self.read(SETTINGS / "SnapListView.qml")
        for source in (compact, title, action, option, switch, snap):
            self.assertIn("UiScale", source)
        self.assertIn("implicitHeight", compact)
        self.assertIn("wrapMode: Text.WordWrap", compact)
        self.assertIn("implicitHeight", title)
        self.assertIn("itemHeight: UiScale.controlPx(44)", snap)
        self.assertNotIn("currentItemHeight", snap)
        self.assertIn("UiScale.controlPx(44)", action)
        self.assertIn("UiScale.controlPx(44)", option)
        self.assertIn("UiScale.controlPx(44)", switch)
        production = "\n".join(
            self.read(path) for path in SETTINGS.glob("*.qml")
            if not path.name.startswith("Adaptive")
        )
        for legacy in (
            r"(?<!Adaptive)LabeledSwitch\s*\{",
            r"(?<!Adaptive)OptionCycler\s*\{",
            r"(?<!Adaptive)LabeledActionButton\s*\{",
            r"(?<!Adaptive)Label\s*\{",
        ):
            self.assertNotRegex(production, legacy)

    def test_watchfaces_use_minute_clocks_without_seconds_or_blinking(self):
        for path in (QML / "MainScreen.qml", SETTINGS / "WatchfaceSelector.qml"):
            source = self.read(path)
            self.assertIn("updateFrequency: WallClock.Minute", source, path)
            self.assertNotIn("WallClock.Second", source, path)
        for path in (ROOT / "src" / "watchfaces").glob("*.qml"):
            source = self.read(path)
            self.assertNotRegex(
                source,
                r'getSeconds\s*\(|secondHand|secondCanvas|secondSVG|secondDisplay'
                r'|Animation\.Infinite|["\'][^"\']*\bss\b',
                path,
            )

    def test_gshock_lcd_face_is_minute_driven_idle_free_and_complete(self):
        source = self.read(ROOT / "src" / "watchfaces" / "022-gshock-lcd.qml")
        helper = self.read(ROOT / "src" / "qml" / "GShockLcd.js")
        # Nothing runs between minutes: no timers, animations or seconds.
        self.assertNotRegex(
            source, r"\bTimer\s*\{|Animation|Behavior on|callLater|interval:")
        self.assertNotRegex(source + helper, r"getSeconds|WallClock\.Second")
        # Health is only fetched while the face is awake, visible and not a
        # picker preview, and only once per minute change.
        self.assertIn("readonly property bool healthActive: ready && renderingActive", source)
        self.assertIn("&& !previewMode && !ambient", source)
        self.assertIn("onCurrentMinuteChanged:", source)
        self.assertIn("signalsEnabled: false", source)
        # Ambient keeps the loaded art and shows only the hands and marks.
        self.assertIn("visible: !face.ambient", source)
        self.assertNotRegex(source, r"active:\s*[^\n]*ambient")
        # Unsynced weather shows the crossed-out cloud, not a wrong icon.
        self.assertIn("gshock-cloud-off.png", source)
        # Faces load from a directory holding only .qml files: the helper
        # comes from the shell resources and the art falls back to the
        # install directory.
        self.assertIn('import "qrc:/qml/GShockLcd.js" as Gs', source)
        self.assertIn('<file alias="GShockLcd.js">qml/GShockLcd.js</file>',
                      self.read(ROOT / "src" / "resources.qrc"))
        self.assertNotRegex(source, r'import\s+[\'"][a-z]+\.js[\'"]')
        self.assertIn("file:///usr/share/bolide-shell/watchfaces-img/", source)
        # The art the face needs is installed and small enough to keep warm.
        img = ROOT / "src" / "watchfaces-img"
        for name in ("gshock-lcd-face.png", "gshock-hour.png",
                     "gshock-hour-shadow.png", "gshock-minute.png",
                     "gshock-minute-shadow.png", "gshock-needle.png",
                     "gshock-needle-shadow.png", "gshock-overlay.png",
                     "gshock-cloud-off.png", "gshock-bolt.png"):
            self.assertTrue((img / name).is_file(), name)
            self.assertIn(name, source)
        total = sum(p.stat().st_size for p in img.glob("gshock-*"))
        self.assertLess(total, 1024 * 1024)
        for size in (112, 128, 144, 160, 182):
            preview = (ROOT / "src" / "watchfaces-preview" / str(size)
                       / "022-gshock-lcd.png")
            self.assertTrue(preview.is_file(), preview)

    def test_every_face_is_complete_and_shows_the_wallpaper(self):
        faces = ROOT / "src" / "watchfaces"
        self.assertEqual([p.name for p in faces.iterdir() if p.suffix != ".qml"], [])
        labels = self.read(QML / "FaceNames.js")
        stems = {p.stem for p in faces.glob("*.qml")}
        self.assertEqual(set(re.findall(r'"(\d{3}-[\w-]+)":', labels)) - stems, set())
        for path in sorted(faces.glob("*.qml")):
            source = self.read(path)
            # Only .qml files are installed next to a face.
            self.assertNotRegex(source, r'import\s+[\'"][\w./-]+\.js[\'"]', path.name)
            for picture in re.findall(r'[\w-]+\.(?:png|jpe?g|svg)\b', source):
                found = list((ROOT / "src" / "watchfaces-img").rglob("*" + picture))
                self.assertTrue(found, (path.name, picture))
            # The wallpaper is the background: no face paints over it.
            for block in re.findall(r"Rectangle \{([^{}]*)\}", source):
                if re.search(r"anchors\.fill: (?:parent|face|root)\b", block):
                    self.assertNotRegex(
                        block, r'color: (?:"#000000"|"black"|"#000")\s', path.name)
            for size in (112, 128, 144, 160, 182):
                self.assertTrue((ROOT / "src" / "watchfaces-preview" / str(size)
                                 / f"{path.stem}.png").is_file(), (path.stem, size))

    def test_wallpapers_fill_the_screen_without_distortion(self):
        for path, count in ((QML / "MainScreen.qml", 1),
                            (SETTINGS / "main.qml", 1),
                            (SETTINGS / "WallpaperPage.qml", 1),
                            (SETTINGS / "WallpaperPreviewPage.qml", 1),
                            (SETTINGS / "FaceColorPage.qml", 1)):
            source = self.read(path)
            modes = re.findall(r"fillMode: Image\.(\w+)", source)
            self.assertEqual(modes, ["PreserveAspectCrop"] * count, path.name)
            self.assertEqual(len(re.findall(r"\bImage \{", source)), count, path.name)

    def test_data_faces_are_idle_free_and_packaged(self):
        qrc = self.read(ROOT / "src" / "resources.qrc")
        for name in ("FaceData.js", "FaceModel.qml", "FaceText.qml"):
            self.assertIn(f'<file alias="faces/{name}">qml/faces/{name}</file>', qrc)
            self.assertTrue((QML / "faces" / name).is_file())
        model = self.read(QML / "faces" / "FaceModel.qml")
        self.assertRegex(model, r"awake: ready && visible && !previewMode && !ambient")
        # Every request goes through call(), after the awake guard.
        self.assertEqual(model.count("typedCall("), 1)
        for function in ("refresh", "refreshHistory"):
            body = model.split(f"function {function}()", 1)[1]
            self.assertRegex(body.split("call(", 1)[0], r"if \(!awake")

        faces = ("024-portrait-clock", "025-rings", "026-aurora", "027-meridian", "028-dashboard",
                 "029-horizon")
        sources = {face: self.read(ROOT / "src" / "watchfaces" / f"{face}.qml")
                   for face in faces}
        for face, source in {**sources, "model": model}.items():
            for banned in ("Timer", "Animation", "Behavior", "DBusInterface {"):
                if face != "model" or banned != "DBusInterface {":
                    self.assertNotIn(banned, source, face)
        for face, source in sources.items():
            self.assertIn("Faces.FaceModel {", source, face)
            # powerd answers an unknown metric with an empty list, not an error.
            self.assertIn(re.search(r'history: "(\w*)"', source + 'history: ""')[1],
                          ("", "steps", "hr"), face)
            self.assertIn("ambient", source, face)
            for size in (112, 128, 144, 160, 182):
                self.assertTrue((ROOT / "src" / "watchfaces-preview" / str(size)
                                 / f"{face}.png").is_file(), (face, size))

    def test_every_theme_defines_every_value(self):
        source = self.read(SETTINGS / "Theme.qml")
        names = re.findall(r'"(\w+)"', re.search(
            r"themeNames: \[(.*?)\]", source, re.S).group(1))
        labels = source.split("function themeLabel", 1)[1]
        tables = {
            name: dict(re.findall(r'^ {12}"(\w+)":\s*(.+?),?$', body, re.M))
            for name, body in re.findall(
                r'^ {8}"(\w+)": \{\n(.*?)^ {8}\}', source, re.S | re.M)
        }
        self.assertEqual(sorted(names), sorted(tables))
        for name in names:
            self.assertIn(f'"{name}": "', labels)
            self.assertEqual(set(tables[name]), set(tables["classic"]), name)
            for key, value in tables[name].items():
                self.assertRegex(
                    value,
                    r'^("(#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?|rgba\([\d.,]+\)|\w+)"|[\d.]+)$',
                    (name, key))

    def test_all_shell_text_surfaces_use_shared_scale_contract(self):
        settings_sources = list(SETTINGS.glob("*.qml"))
        watchfaces = list((ROOT / "src" / "watchfaces").glob("*.qml"))
        launchers = list((ROOT / "src" / "applauncher").glob("*.qml"))
        self.assertGreaterEqual(len(watchfaces), 23)
        self.assertGreaterEqual(len(launchers), 7)

        for path in watchfaces + launchers:
            source = self.read(path)
            if path.name == "006-glances.qml":
                # The list has no text of its own; its cards scale through
                # GlanceStyle and GlanceCard.
                self.assertIn("import org.bolide.shellui 1.0", source, path)
                self.assertIn("GlanceStyle", source, path)
                continue
            if "Faces.FaceText {" in source:
                # FaceText scales; other text here is fitted to its box.
                self.assertNotIn("font.pixelSize: Dims", source, path)
                continue
            self.assertIn("import org.bolide.ui 1.0", source, path)
            self.assertIn("UiScale", source, path)
        self.assertIn("UiScale.textPx(", self.read(QML / "faces" / "FaceText.qml"))
        for path in settings_sources:
            if "font.pixelSize:" in self.read(path):
                self.assertNotRegex(
                    self.read(path),
                    r"font\.pixelSize:\s*Dims",
                    path,
                )

    def test_broken_preview_and_route_fallbacks_are_visible(self):
        wallpaper = self.read(SETTINGS / "WallpaperPage.qml")
        watchface = self.read(SETTINGS / "WatchfaceSelector.qml")
        launcher = self.read(SETTINGS / "LauncherPage.qml")
        about = self.read(SETTINGS / "AboutPage.qml")
        panel = self.read(QML / "SettingsPanel.qml")
        home = self.read(QML / "MainScreen.qml")

        self.assertIn("/usr/share/bolide-shell/wallpapers/", wallpaper)
        self.assertNotRegex(wallpaper, r"===?[^;\n]*\|[^|]")
        self.assertIn("previewQml.status === Loader.Error", watchface)
        self.assertIn("preview.status !== Loader.Ready", launcher)
        self.assertIn("launcherColorOverride", launcher)
        self.assertIn('about.operatingSystemName ||', about)
        self.assertIn("retryFailedLoad", panel)
        self.assertIn("retryWatchface", home)

    def test_runtime_surfaces_have_recovery_and_adaptive_targets(self):
        sources = [
            self.read(QML / "SettingsPanel.qml"),
            self.read(QML / "MainScreen.qml"),
            self.read(QML / "QuickPanel.qml"),
            self.read(QML / "GlanceCard.qml"),
            self.read(QML / "GlanceStyle.qml"),
            self.read(QML / "today" / "Today.qml"),
        ]
        combined = "\n".join(sources)
        self.assertGreaterEqual(combined.count("UiScale"), 20)
        self.assertIn("Retry", self.read(QML / "SettingsPanel.qml"))
        self.assertIn("Loader.Error", combined)
        self.assertIn("UiScale.controlPx(44)", combined)
        self.assertNotIn("physicalWakeHardCeilingMs: 771", combined)

    def test_adaptive_review_regressions_are_guards(self):
        settings_main = self.read(SETTINGS / "main.qml")
        switch = self.read(SETTINGS / "AdaptiveLabeledSwitch.qml")
        slider = self.read(SETTINGS / "ThemedSlider.qml")
        workouts = self.read(SETTINGS / "WorkoutsPage.qml")
        power = self.read(SETTINGS / "PowerPage.qml")
        quick = self.read(SETTINGS / "QuickPanelPage.qml")
        home = self.read(QML / "MainScreen.qml")
        satellite = self.read(
            ROOT / "src" / "watchfaces"
            / "006-analog-weather-satellite.qml"
        )

        self.assertIn("result.pop = function()", settings_main)
        self.assertIn("menu.indexAt(menu.width / 2",
                      self.read(SETTINGS / "SettingsMenu.qml"))
        self.assertIn("signal toggled(bool nextChecked)", switch)
        self.assertNotIn("root.checked = !root.checked", switch)
        self.assertIn("valueEdited", slider)
        self.assertIn("selector.value = Qt.binding", slider)
        self.assertIn("fitnessView.status === Loader.Error", workouts)
        self.assertIn("retryFitnessView", workouts)
        self.assertIn("hasImageFailure()", home)
        self.assertIn("wallpaperLoader.item.status", home)
        self.assertIn("Math.max(powerItems.itemHeight, implicitHeight)", power)
        self.assertIn("const wasEnabled =\n                                isToggleEnabled(toggleId)", quick)
        self.assertIn("horizontalCenterOffset: -dayBox.width * .21", satellite)
        self.assertIn("verticalCenterOffset: dayBox.width * .09", satellite)

    def test_shell_text_scale_is_a_wrapper_over_the_shared_scale(self):
        wrapper = self.read(SETTINGS / "ShellUiScale.qml")
        main = self.read(ROOT / "src" / "main.cpp")
        resources = self.read(ROOT / "src" / "resources.qrc")
        label = self.read(SETTINGS / "AdaptiveLabel.qml")
        settings_main = self.read(SETTINGS / "main.qml")
        home = self.read(QML / "MainScreen.qml")

        # The wrapper doubles text for the shell only; the shared singleton
        # that watchfaces and apps use must keep its own tiers.
        self.assertIn("import org.bolide.ui 1.0 as Base", wrapper)
        self.assertIn("readonly property real controlScale", wrapper)
        for setter in ("setTextSize", "setControlSize", "setFontFamily"):
            self.assertIn("function %s(" % setter, wrapper)
        self.assertIn("settings/ShellUiScale.qml", resources)
        self.assertRegex(main, r'"org\.bolide\.shellui".*"UiScale"')
        for path in (
            SETTINGS / "Theme.qml",
            SETTINGS / "BatteryHistoryGraph.qml",
        ):
            self.assertIn("import org.bolide.ui 1.0", self.read(path), path)
            self.assertNotIn("org.bolide.shellui", self.read(path), path)
        for path in (
            QML / "GlanceStyle.qml",
            QML / "today" / "Today.qml",
            QML / "SettingsPanel.qml",
            QML / "notifications" / "NotificationView.qml",
            QML / "notifications" / "NotificationPreview.qml",
            QML / "notifications" / "NotificationsPanel.qml",
            QML / "notifications" / "NotificationActions.qml",
            QML / "notifications" / "NotificationButton.qml",
        ):
            self.assertIn("import org.bolide.shellui 1.0", self.read(path), path)
            self.assertNotIn("import org.bolide.ui 1.0", self.read(path), path)

        # Large text must wrap instead of shrinking whole phrases; only a
        # single over-wide word is allowed to shrink.
        self.assertIn("TextMetrics", label)
        self.assertIn("Text.HorizontalFit : Text.FixedSize", label)

        # Readability: the wallpaper is dimmed behind Settings and the edge
        # indicators are muted.
        self.assertIn("settingsWallpaperScrim", settings_main)
        self.assertIn("opacity: 0.65", settings_main.split(
            "settingsWallpaperScrim", 1)[1].split("}", 1)[0])
        self.assertEqual(
            len(re.findall(
                r"\n\s*Indicator \{ id: \w+; edge: Qt\.\w+; opacity: 0\.4 \}",
                home,
            )),
            4,
        )

    def test_calendar_integration_is_static_and_targets_shipped_ids(self):
        today = self.read(QML / "today" / "Today.qml")
        for forbidden in ("Timer", "running:", "opacity:"):
            self.assertNotIn(forbidden, today)
        # Temperatures are whole degrees and unsynced weather is not drawn.
        self.assertIn("GlanceData.degrees(", today)
        self.assertNotIn("val-273", today)
        self.assertIn("validKelvin(minTemp.value)", today)
        # A missing temperature key must not default to 273 K (0 C).
        self.assertNotIn("defaultValue: 273", today)
        self.assertIn('"/org/bolideos/calendar/open-request"', today)
        self.assertIn("launcherItem(launcher, GlanceCatalog.calendarAppId)", today)

        catalog = self.read(QML / "GlanceCatalog.js")
        confs = [
            self.read(
                SOURCE_ROOT / "meta-bolide" / "recipes-bolide" / recipe
                / recipe / "lipstick.conf"
            )
            for recipe in ("bolide-shell", "bolide-launcher")
        ]
        targets = set(re.findall(r'"app:([^"]+\.desktop)"', catalog))
        self.assertIn("bolide-calendar.desktop", targets)
        self.assertIn("asteroid-weather.desktop", targets)
        for target in targets:
            for conf in confs:
                self.assertRegex(conf, r"applications\\" + re.escape(target) + r"=\d+")

        calendar = self.read(SOURCE_ROOT / "bolide-calendar" / "src" / "main.qml")
        page = self.read(SETTINGS / "CalendarPage.qml")
        for key in ("view-mode", "week-start"):
            full = '"/org/bolideos/calendar/' + key + '"'
            self.assertIn(full, calendar)
            self.assertIn(full, page)
        self.assertIn("settings/CalendarPage.qml", self.read(ROOT / "src" / "resources.qrc"))

    def test_watchface_chooser_is_lazy_hold_select_cancel(self):
        main = self.read(QML / "MainScreen.qml")
        compositor = self.read(QML / "compositor.qml")
        chooser = self.read(SETTINGS / "WatchfaceChooser.qml")
        page = self.read(SETTINGS / "WatchfacePage.qml")
        selector = self.read(SETTINGS / "WatchfaceSelector.qml")
        resources = self.read(ROOT / "src" / "resources.qrc")
        gesture_header = self.read(ROOT / "src" / "gesturefilterarea.h")
        gesture_source = self.read(ROOT / "src" / "gesturefilterarea.cpp")

        self.assertIn("pressAndHoldInterval", gesture_header)
        self.assertIn(
            "active: centerPanelItem.nightstandWatchfaceActive", main
        )
        self.assertIn("z: 10", selector)
        self.assertIn("void pressAndHold(qreal x, qreal y)", gesture_header)
        self.assertIn("m_pressAndHoldTimer->stop()", gesture_source)
        self.assertIn("totalDelta", gesture_source)
        self.assertIn("onPressAndHold: desktop.openWatchfaceChooser()", main)
        guard = main.split("function canOpenWatchfaceChooser()", 1)[1].split(
            "function openWatchfaceChooser()", 1
        )[0]
        self.assertIn("desktop.visible && Lipstick.compositor.displayOn", guard)
        self.assertIn("&& wallClock.enabled", guard)
        self.assertNotIn("nightstand", guard)
        self.assertNotIn("onNightstandChanged", main)
        self.assertIn("enabled: !desktop.watchfaceChooserRequested", main)
        self.assertIn("active: desktop.watchfaceChooserRequested", main)
        self.assertIn(
            'qrc:/qml/settings/WatchfaceChooser.qml', main
        )
        self.assertIn("function onDisplayOff() {\n            if (watchfaceChooserRequested)\n                cancelWatchfaceChooser()", main)
        self.assertIn("watchfaceChooserActive", compositor)
        self.assertIn("cancelWatchfaceChooser", compositor)
        self.assertIn("openingWatchface", chooser)
        self.assertIn("watchfacePage.watchface = openingWatchface", chooser)
        self.assertIn("onSelectionCommitted: root.selected(source)", chooser)
        self.assertIn("selectWatchface(source)", page)
        self.assertIn("selectionCommitted(source)", selector)
        self.assertIn('key: "/desktop/bolide/watchface"', page)
        self.assertIn("settings/WatchfaceChooser.qml", resources)
        self.assertIn(
            "actualWatchfaceHoldOnlyCommitsAfterStationaryPress",
            self.read(ROOT / "tests" / "tst_adaptiveui.cpp"),
        )
        self.assertIn(
            "watchfaceChooserSelectAndCancelAreExplicit",
            self.read(ROOT / "tests" / "tst_adaptiveui.cpp"),
        )

    def test_bluetooth_uses_the_async_model_not_the_blocking_status(self):
        # qml-asteroid's BluetoothStatus asks BlueZ synchronously on the GUI
        # thread, which froze the whole shell while bluetoothd streamed audio.
        import xml.etree.ElementTree as ET

        resources = ET.parse(ROOT / "src" / "resources.qrc").getroot()
        for entry in resources.iter("file"):
            if entry.text.endswith(".qml"):
                self.assertNotIn(
                    "BluetoothStatus",
                    self.read(ROOT / "src" / entry.text),
                    entry.text,
                )

        page = self.read(SETTINGS / "BluetoothPage.qml")
        self.assertIn("BluetoothModel {", page)
        self.assertIn('radio: "bluetooth"', page)
        self.assertIn("AdaptiveLabeledSwitch", page)
        self.assertIn("radio.setRequested(nextChecked)", page)
        self.assertIn("model: bt", page)
        self.assertIn("bt.activate(index)", page)
        # Scanning costs battery: only while the page shows and the radio is on.
        self.assertIn("scanning: root.visible && radio.requested", page)

        panel = self.read(QML / "QuickPanel.qml")
        self.assertIn("BluetoothModel {", panel)
        self.assertNotIn("scanning", panel.split("BluetoothModel {", 1)[1]
                         .split("}", 1)[0])

        main = self.read(ROOT / "src" / "main.cpp")
        self.assertIn('"BluetoothModel"', main)
        cmake = self.read(ROOT / "src" / "CMakeLists.txt")
        self.assertIn("bluetoothmodel.cpp", cmake)

        model = self.read(ROOT / "src" / "bluetoothmodel.cpp")
        self.assertIn("setAutoStartService(false)", model)
        self.assertNotIn("QDBusInterface", model)
        self.assertNotRegex(model, r"\bcall\(")

    def test_settings_menu_labels_are_not_oversized(self):
        item = self.read(SETTINGS / "CompactListItem.qml")
        self.assertRegex(
            item, r"property int labelFontSize:\s*UiScale\.textPx\(Dims\.l\(5\.5\)\)"
        )
        panel = self.read(SETTINGS / "QuickPanelPage.qml")
        self.assertNotIn("Dims.l(9)", panel)
        for name in (
            "PowerManagerPage", "ProfileSelectorPage", "ProfileListPage",
            "ProfileEditPage", "AutomationEditPage", "FillBarRow",
            "PowerPage", "ChargeLimitPage",
        ):
            self.assertNotIn(
                "labelFontSize: UiScale.textPx(Dims.l(9))",
                self.read(SETTINGS / (name + ".qml")), name)

    def test_charge_limit_page_offers_four_limits_through_powerd(self):
        page = self.read(SETTINGS / "ChargeLimitPage.qml")
        manager = self.read(SETTINGS / "PowerManagerPage.qml")
        ui = self.read(SETTINGS / "BatteryUi.js")
        qrc = self.read(ROOT / "src" / "resources.qrc")
        for limit in ("100", "95", "90", "85"):
            self.assertIn("limit: %s;" % limit, page)
        for call in (
            "GetChargeLimitEnabled", "GetChargeLimitPercent",
            "SetChargeLimitEnabled", "SetChargeLimitPercent",
        ):
            self.assertIn('typedCall("%s"' % call, page)
        self.assertIn("chargeLimitChanged", page)
        self.assertNotIn("enabled: false", page)
        self.assertIn("ChargeLimitPage.qml", qrc)
        self.assertIn("ChargeLimitPage {}", manager)
        self.assertIn("layerStack.push(chargeLimitLayer)", manager)
        self.assertIn("charging_paused", ui)
        self.assertIn("charge_limit_percent", ui)

    def test_power_mode_picker_shows_descriptions(self):
        selector = self.read(SETTINGS / "ProfileSelectorPage.qml")
        item = self.read(SETTINGS / "CompactListItem.qml")
        self.assertIn('qsTr("Power profile")', selector)
        self.assertIn("subtitle:", selector)
        self.assertIn("property string subtitle", item)
        self.assertIn("property int subtitleLines: 2", item)

    def test_battery_health_is_clamped_and_shown_near_the_top(self):
        manager = self.read(SETTINGS / "PowerManagerPage.qml")
        ui = self.read(SETTINGS / "BatteryUi.js")
        self.assertIn("Math.min(100, healthPercent)", ui)
        self.assertLess(
            manager.index('qsTr("Battery health")'),
            manager.index('objectName: "batteryHistoryHeading"'))
        self.assertIn('objectName: "batteryHealthPercent"', manager)

    def test_relative_script_imports_resolve_inside_the_qrc(self):
        # The qrc aliases files away from the source layout, so a relative
        # import that works in the source tree (and in host tests) can be
        # missing on the device, where the whole detail renders blank.
        import xml.etree.ElementTree as ET

        resources = ET.parse(ROOT / "src" / "resources.qrc").getroot()
        shipped = {}
        for group in resources.findall("qresource"):
            prefix = group.get("prefix", "/")
            for entry in group.findall("file"):
                alias = entry.get("alias") or entry.text
                shipped[posixpath.normpath(prefix + "/" + alias)] = entry.text
        missing = []
        for alias, source in shipped.items():
            if not source.endswith((".qml", ".js")):
                continue
            text = self.read(ROOT / "src" / source)
            refs = re.findall(r'\.import\s+"([^"]+)"', text)
            refs += re.findall(
                r"^import\s+['\"]([^'\"]+\.(?:js|qml))['\"]", text, re.M
            )
            for ref in refs:
                if ref.startswith(("qrc:", "/")):
                    continue
                target = posixpath.normpath(
                    posixpath.join(posixpath.dirname(alias), ref)
                )
                if target not in shipped:
                    missing.append("%s -> %s" % (alias, ref))
        self.assertEqual(missing, [])

    def test_every_shell_type_used_is_imported(self):
        # A missing import only shows up when that page is opened.
        qrc = self.read(ROOT / "src" / "resources.qrc")
        shipped = dict(re.findall(r'<file alias="([^"]+)">([^<]+)</file>', qrc))
        folders = {}
        for alias in shipped:
            folder, name = posixpath.split(alias)
            if name.endswith(".qml"):
                folders.setdefault(folder, set()).add(name[:-4])
        own = set().union(*folders.values())
        # Also registered from C++, and imported by module name.
        own.discard("VolumeControl")
        unknown = []
        for alias, source in shipped.items():
            if not source.endswith(".qml"):
                continue
            text = re.sub(r"//.*|/\*[\s\S]*?\*/", "",
                          re.sub(r'^import "qrc:/qml/', 'import "@', self.read(
                              ROOT / "src" / source), flags=re.M))
            folder = posixpath.dirname(alias)
            known = set(folders.get(folder, ()))
            for ref in re.findall(r'^import "([^"]*)"', text, re.M):
                path = ref[1:] if ref.startswith("@") else posixpath.join(folder, ref)
                path = posixpath.normpath(path or ".")
                known |= folders.get("" if path == "." else path, set())
            used = set(re.findall(r"(?:^|[\s:])([A-Z]\w+)\s*\{", text))
            unknown += ["%s: %s" % (alias, name)
                        for name in sorted((used & own) - known)]
        self.assertEqual(unknown, [])

    def test_no_inline_components(self):
        # "component X: Y {}" crashes the Qt 5.15 engine when the page loads.
        found = [str(path.relative_to(ROOT)) for path in (ROOT / "src").rglob("*.qml")
                 if re.search(r"^\s*component\s+[A-Z]\w*\s*:", self.read(path), re.M)]
        self.assertEqual(found, [])


if __name__ == "__main__":
    unittest.main()
