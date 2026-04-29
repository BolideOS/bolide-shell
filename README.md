# Bolide Shell

Bolide Shell is the monolithic UI and window manager for BolideOS. It replaces the separated modular architecture of AsteroidOS (which split the UI into `asteroid-launcher`, `asteroid-settings`, etc.) with a single, unified Qt/Wayland compositor and QML engine. 

## Differences from AsteroidOS

AsteroidOS uses a highly compartmentalized architecture where the main launcher, settings app, and other core UI components run as separate processes that communicate over Wayland and D-Bus.

**BolideOS / Bolide Shell** consolidates these components into a single monolithic binary:
- **Performance & Memory:** A single process running one QML engine drastically reduces RAM overhead and IPC (Inter-Process Communication) latency on hardware-constrained smartwatches.
- **Tighter Integration:** App-like pages (like Settings) are seamlessly compiled and loaded into the main shell's QML tree rather than launched as external Wayland client surfaces.
- **Rapid Transitions:** Switching from the watch face to the settings or app drawer is virtually instant, without the CPU overhead of launching separate Qt applications or tearing them down.

## Development

Please refer to `DEVELOPMENT.md` for information on building the system and troubleshooting common UI rendering and development issues.