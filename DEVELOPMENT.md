# Development Guide

## Known Issues and Troubleshooting

### The Black Screen Issue (QML Injection)
One of the biggest challenges when merging independent modules (like `bolide-settings`) into the monolithic `bolide-shell` was the "Black Screen of Death". The device would boot successfully, the dbus and display server would report running, but the compositor displayed absolutely nothing—just a pitch-black screen.

**Root cause:**
The main QML engine was attempting to parse and construct UI files that contained references to C++ singletons or context properties that had not been initialized or registered. When a main or dynamically loaded QML file hits a fatal `ReferenceError` (e.g. `ReferenceError: GlanceRegistry is not defined`), the entire Qt Wayland compositor graph will fail to resolve and silently abort rendering its scene graph. 

**The Fix:**
Any newly consolidated backend logic (such as `GlanceRegistry`, `LauncherLocaleManager`, `AppLauncher`) **must** be fully instantiated in C++ and registered to the QML Context in `src/main.cpp`.

```cpp
// Example fix in main.cpp:
GlanceRegistry glanceRegistry;
engine.rootContext()->setContextProperty("glanceRegistry", &glanceRegistry);
```

**Always perform dependency registration BEFORE calling `engine.load(...)`.**

If deploying yields a black screen:
1. Shell into the watch via `adb shell`.
2. View the systemd journal logs.
3. Look for QML `ReferenceError` or `module [X] is not installed` messages indicating missing bindings. Once those missing properties are exposed to the root context, the compositor will correctly render the UI.