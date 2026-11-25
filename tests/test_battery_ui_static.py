import pathlib
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[1]
QML = ROOT / "src" / "qml"
SETTINGS = QML / "settings"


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
        self.assertIn(': "qrc:/qml/settings/main.qml"', panel)
        self.assertIn("function preload()", panel)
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
        self.assertIn("settingsPanel.suspend()", compositor)
        self.assertNotIn('if (settingsPanel.active) settingsPanel.hide()', compositor)

        suspend = panel.split("function suspend()", 1)[1].split(
            "function unload()", 1
        )[0]
        self.assertIn("settingsLoader.active = false", suspend)
        self.assertNotIn('settingsLoader.source = ""', suspend)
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
        settings_list = main.split("SnapListView {", 1)[1].split(
            "MouseArea {", 1
        )[0]
        self.assertIn("id: settingsList", settings_list)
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
            "DisplayPage",
            "SoundPage",
            "NightstandPage",
            "NightstandWatchfacePage",
            "UnitsPage",
            "WallpaperPage",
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
        self.assertIn("id: settingsListInput", main)
        self.assertIn("preventStealing: true", main)
        self.assertIn("function openPage(key)", main)
        self.assertIn('id: powerManagerLayer; PowerManagerPage {}', main)
        self.assertIn('id: healthLayer; HealthPage {}', main)
        self.assertIn('"powermanager": powerManagerLayer', main)
        selector = self.read(SETTINGS / "WatchfaceSelector.qml")
        self.assertIn("property bool nightstand: false", selector)
        self.assertIn(
            "/usr/share/bolide-shell/watchfaces-preview",
            selector,
        )
        self.assertNotIn(
            "${assetPath}watchfaces-preview/",
            selector,
        )
        self.assertIn('pageKey: "powermanager"', main)
        self.assertIn('qsTr("Battery Profile Manager")', main)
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
        self.assertIn("GlanceSummaryRow.qml", resources)
        self.assertNotIn('"workouts":', settings)
        self.assertIn('"workouts"', settings)
        self.assertIn('pageKey: "workouts"', settings)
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
        self.assertIn("active: fitnessHost.ready", workouts)
        self.assertIn("&& root.routeActive", workouts)
        self.assertIn("? fitnessHost.qmlEntryUrl", workouts)
        self.assertIn("fitnessHost.setViewActive(true)", workouts)
        self.assertIn("fitnessHost.setViewActive(false)", workouts)
        self.assertNotIn("viewFramePresented", workouts)
        self.assertNotIn("BusyIndicator", workouts)
        self.assertIn('color: "#050505"', workouts)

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
        glance_card = self.read(QML / "GlanceSummaryRow.qml")

        self.assertIn('"workouts"', glance_layout)
        self.assertIn('"readiness"', glance_layout)
        self.assertIn('"training-status"', glance_layout)
        for glance_id in (
            "sleep",
            "heart-rate",
            "steps",
            "hrv-status",
            "stress",
            "pulse-ox",
            "respiration",
            "temperature",
            "sensors-lab",
            "calories",
            "distance",
            "endurance",
            "altitude",
            "floors-climbed",
            "body-battery",
            "recovery-time",
        ):
            self.assertIn('"' + glance_id + '"', glance_layout)
        self.assertIn("glanceRegistry.allGlances()", glance_layout)
        self.assertIn("Desktop.showWorkouts()", glance_layout)
        self.assertIn("editMode", glance_layout)
        self.assertIn("/desktop/bolide/glances/order", glance_layout)
        self.assertIn("/desktop/bolide/glances/hidden", glance_layout)
        self.assertIn('bolide-fitness.desktop") >= 0', glance_layout)
        self.assertIn('String(appItem.title).toLowerCase().indexOf(', glance_layout)
        self.assertIn("contentY = originY", glance_layout)
        self.assertIn("function onGlancesPageRequested()", glance_layout)
        self.assertIn("glanceRegistry.hasGlance", glance_layout)
        self.assertIn("function showPinnedGlances()", glance_layout)
        self.assertIn("\nFlickable {\n", glance_layout)
        self.assertIn("id: glanceRows", glance_layout)
        self.assertIn("contentHeight: glanceRows.height", glance_layout)
        self.assertIn("id: launcherRows", glance_layout)
        self.assertNotIn("header: Component", glance_layout)
        self.assertIn("card.title = fallback.title", glance_layout)
        self.assertIn(
            "FitnessGlanceCard.qml\") >= 0)",
            glance_layout,
        )
        self.assertIn("qrc:/qml/GlanceSummaryRow.qml", glance_layout)
        self.assertIn("Desktop.showFitnessGlance(glanceRecord)", glance_layout)
        self.assertIn("barSegments", glance_card)
        self.assertIn("progress", glance_card)
        self.assertIn("onPressAndHold: editRequested()", glance_card)
        self.assertNotIn("activationTimer", glance_card)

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
        monitor_line = next(
            index for index, line in enumerate(lines)
            if index + 1 < len(lines)
            and lines[index + 1].strip() == "id: systemDbusMonitor"
        )
        self.assertEqual(
            len(lines[power_line]) - len(lines[power_line].lstrip()),
            len(lines[monitor_line]) - len(lines[monitor_line].lstrip()),
        )
        self.assertGreater(monitor_line, power_line)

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
        duplicate = self.read(QML / "quickpanel" / "QuickPanel.qml")
        settings = self.read(SETTINGS / "QuickPanelPage.qml")

        self.assertIn('id: fixedToggles', quick)
        self.assertIn('append("lockButton")', quick)
        self.assertIn('append("settingsButton")', quick)
        self.assertIn('var fixed = fixedToggles.value || []', quick)
        self.assertIn("append(fixed[i])", quick)
        self.assertNotIn("pressDelay: 200", quick)
        self.assertIn("if (isToggleEnabled(slider[j]))", quick)
        self.assertIn(
            '"airplaneModeToggle": airplaneModeToggleComponent',
            quick,
        )
        self.assertIn("NetworkManager { id: networkManager }", quick)
        self.assertIn("id: airplaneModeToggleComponent", quick)
        self.assertIn(
            "networkManager.offlineMode = !checked",
            quick,
        )

        self.assertIn(
            'id: airplaneModeToggleComponent',
            duplicate,
        )
        self.assertIn(
            '.filter(id => toggleEnabled.value[id] !== false)',
            duplicate,
        )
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
        self.assertIn("if (!glanceList.registryAvailable || !appItem)", launcher)
        self.assertIn("if (appItem)", launcher)
        self.assertIn("glanceRegistry.glanceForApp", launcher)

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
        self.assertIn("Desktop.requestInteractionBoost = function()", main)
        self.assertIn('"RequestInteractionBoost"', main)
        self.assertIn('"type": "i", "value": 5000', main)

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
        self.assertIn("HRV: unsupported on Beluga", health)
        self.assertIn("SpO2: unsupported on Beluga", health)
        profile_edit = self.read(SETTINGS / "ProfileEditPage.qml")
        self.assertIn("HRV: unsupported on Beluga", profile_edit)
        self.assertIn("SpO2: unsupported on Beluga", profile_edit)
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
        self.assertIn("no battery-life qualification is claimed", power)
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
        self.assertIn('historyState === "ready"', power)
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
            self.read(QML / "quickpanel" / "QuickPanel.qml"),
            self.read(QML / "MainScreen.qml"),
        ]
        combined = "\n".join(sources)
        self.assertNotIn("lowPowerModeEnabled =", combined)
        self.assertNotIn("tiltToWake.enabled =", combined)
        self.assertIn("profile managed", self.read(SETTINGS / "DisplayPage.qml").lower())
        quick_sources = [
            self.read(QML / "QuickPanel.qml"),
            self.read(QML / "quickpanel" / "QuickPanel.qml"),
            self.read(SETTINGS / "QuickPanelPage.qml"),
        ]
        for source in quick_sources:
            self.assertNotIn("aodToggle", source)
            self.assertNotIn("cinemaToggle", source)
            self.assertNotIn('enabled: false\n            opacity: 0.45', source)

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
        self.assertIn("function nameOwnerChanged", main)
        self.assertIn('name === "org.bolideos.powerd"', main)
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
        self.assertIn("Custom retention", health)
        self.assertIn("saved value:", health)
        self.assertIn("function retentionValues", helper)

    def test_display_off_hides_and_resets_retained_settings(self):
        compositor = self.read(QML / "compositor.qml")
        panel = self.read(QML / "SettingsPanel.qml")
        self.assertIn("onDisplayOff:", compositor)
        self.assertIn("settingsPanel.suspend()", compositor)
        self.assertIn("settingsLoader.item.backToMainMenu()", panel)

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
        production_files = [
            path
            for path in (ROOT / "src").rglob("*")
            if path.is_file()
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
        duplicate = self.read(QML / "quickpanel" / "QuickPanel.qml")
        first_run = self.read(ROOT / "src" / "firstrun.cpp")
        for source in (display, quick, duplicate, first_run):
            self.assertIn("powerd", source.lower())
            self.assertNotIn("com.nokia.mce", source)
        self.assertIn("powerdDisplay.setTapEnabled", display)
        self.assertIn("powerdDisplay.requestDisplayOff()", quick)
        self.assertIn("powerdDisplay.requestDisplayOff()", duplicate)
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
            self.read(QML / "quickpanel" / "QuickPanel.qml"),
            self.read(SETTINGS / "QuickPanelPage.qml"),
        ]
        for path in (ROOT / "src" / "watchfaces").glob("*.qml"):
            source = path.read_text(encoding="utf-8")
            if "batteryChargePercentage" in source:
                consumers.append(source)
        self.assertEqual(len(consumers), 22)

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
        for quick in consumers[:3]:
            self.assertIn(
                "enableAnimations: batteryChargePercentage.known", quick
            )
            self.assertIn("powerdDisplay.charging", quick)
        for watchface in consumers[3:]:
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

        self.assertIn("import org.bolide.ui 1.0", display)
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
        self.assertIn("indexAt(", self.read(SETTINGS / "main.qml"))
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

    def test_all_shell_text_surfaces_use_shared_scale_contract(self):
        settings_sources = list(SETTINGS.glob("*.qml"))
        watchfaces = list((ROOT / "src" / "watchfaces").glob("*.qml"))
        launchers = list((ROOT / "src" / "applauncher").glob("*.qml"))
        self.assertEqual(len(watchfaces), 20)
        self.assertGreaterEqual(len(launchers), 7)

        for path in watchfaces + launchers:
            source = self.read(path)
            self.assertIn("import org.bolide.ui 1.0", source, path)
            self.assertIn("UiScale", source, path)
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
            self.read(QML / "quickpanel" / "QuickPanel.qml"),
            self.read(QML / "GlanceSummaryRow.qml"),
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
        self.assertIn("indexAt(\n                        settingsList.width / 2", settings_main)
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
        self.assertIn("void pressAndHold(qreal x, qreal y)", gesture_header)
        self.assertIn("m_pressAndHoldTimer->stop()", gesture_source)
        self.assertIn("totalDelta", gesture_source)
        self.assertIn("onPressAndHold: desktop.openWatchfaceChooser()", main)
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


if __name__ == "__main__":
    unittest.main()
