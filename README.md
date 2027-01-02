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

## Adaptive UI and accessibility

Settings > Display & sound > Display exposes independent Standard/Large/Extra Large text and
control sizes plus an installed-font selector with a System Default choice.
The values are persisted and applied immediately by the shared
`org.bolide.ui 1.0` `UiScale` singleton at
`/org/bolideos/settings/text-size`, `/control-size`, and `/font-family`.
Text uses a 1.0/1.25/1.5 scale. Interactive targets use 44/52/60 px minimums
unless their normal content requires more room.

Settings menu rows, titles, labels, switches, selectors, action buttons,
editors, selectors, launcher layouts, watchfaces, glances, notifications, and
Quick Panel controls consume the shared scale contract. Long and localized
text wraps, variable-height rows retain snapping and hit testing, scroll areas
include their final action, and missing/failed QML or service data renders a
recoverable state instead of a blank page. The adaptive conversion does not
change the display wake/lifecycle path or the 770 ms physical wake ceiling.
The watch-face picker clips previews to its scroll area, and glance values
wrap or stack instead of truncating when space is limited. Missing wallpaper
sources recover automatically; they do not open a blocking retry dialog.
Background references are normalized to the bundled shell wallpapers and
missing legacy launcher paths recover to a packaged JPEG without an error
dialog. Wallpaper settings also accept `solid:#RRGGBB` values; the Wallpaper
page starts with Pure black (`solid:#000000`, no lit pixels), followed by navy,
midnight, forest, plum and charcoal. Home, Settings, watch-face and nightstand previews render image and
solid backgrounds consistently.
The home grid handles long presses only on the watch face; a long press on a
glance card opens Settings -> Glances.
Battery history scrolls below the measured header. The battery, health,
Nightstand, and profile and automation editors size their vertical scroll
content from the viewport so it stays visible after reopening.

### Glances

The glance list (`src/applauncher/006-glances.qml`) shows compact Garmin-style
cards, about three per screen: a name line with a small icon, an optional thin
graph line, and a value line (left, with an optional right-aligned value).
`src/qml/GlanceCard.qml` draws one card and `src/qml/GlanceBar.qml` its graph
(a thin full-goal line with a thicker progress line, or coloured segments with
a notch on the active one). Name-only cards (Calculator, any installed app)
and two-line cards (Weather, Last Activity) use the same view. Every card is
the same height, a third of the list, so each is an easy target.
Long and scaled text wraps and the card grows; nothing is clipped.
The card at the middle of the list is the selected one, as on Garmin: its
left bar is wider, in the same accent colour, over a tint of that colour, and
the other cards keep a thinner bar. The first card is
selected at the top of the list and the last one at the bottom. The text sits
clear of the wider bar, so it does not move when the selection changes.

Every size, font, spacing and colour comes from the `GlanceStyle` singleton
(`src/qml/GlanceStyle.qml`, module `org.bolide.glances`, registered in
`src/main.cpp`). Foreground colours are opaque and fixed per metric. Changing
one value there restyles every glance. The per-glance details (layout, bands,
icon, accent, route) are data in `src/qml/GlanceCatalog.js`; `GlanceData.js`
turns a catalogue entry and a Fitness record into the plain card model.

The list is one persisted key, `/desktop/bolide/glances/list` (ordered ids).
The default is Start Workout, Steps, Heart Rate, Calories, Calculator and
Calendar, followed by a permanent Edit row that opens Settings -> Glances.
Start Workout is a name-only card that opens the workout list; the Last Activity
detail shows the recent workouts below the last one. An id is a
catalogue glance (for example `steps`, `sleep`, `hrv-status`,
`notifications`) or `app:<desktop file>`, a name-only card for an installed
app.

Settings -> Glances (`src/qml/settings/GlancesPage.qml`) shows the added
glances with a drag handle and a remove button, a Reorder mode with up/down
buttons, and an Add section with every glance and installed app that is not in
the list yet. The page and the list share the catalogue and the key, so a
change in either appears in the other. The page is created only when opened.

The Steps goal is automatic (adaptive from the prior days, else 7,500) and
the Calories glance shows the estimated total with its projected end-of-day
value; both are computed in the Fitness runtime and reach the shell as the
record's `goal` field. Fitness publishes additive fields (`goal`, `metric`,
`hasBaseline`, `score`, `durationMinutes`, `valueLeft`, `valueRight`, `items`,
`sparkline`, `detail`) next to the existing ones.

Tapping Weather, Sun, VO2 Max, Training Status, Training Effect, Endurance,
Last Activity, Steps, Heart Rate, Sleep, Calories or Readiness opens a multi-page detail
screen from `src/qml/details/` (one `DetailPager`, a pure `Details*.js` page
builder per glance, swipe right goes back). The pages, formulas, data audit
and versioned data contracts are in `GLANCE_DETAILS.md` (BolideOS project
root); the MicroCore sync design is in `GLANCE_SYNC.md`; the Readiness formula is in
`READINESS_RESEARCH.md` and the HRV / Stress / Respiration feasibility answer in
`HRV_STRESS_RESPIRATION_RESEARCH.md`. Details never start a timer, poll or fetch.

Calendar, Weather, Sun, Alarm and Notifications are read from the system by
`src/qml/glances/GlanceSource*.qml`. Each loads asynchronously, only when its
glance is in the list and the list has been shown once, and then follows the
source's change signals. There are no timers or polling, and nothing runs at
startup or on the wake path. Hidden (removed) glances get no card; the Fitness
runtime still publishes all of its glances.

## Time zone and town

Settings > Time & language > Time zone is a search for the town you are in
(`TownPicker.qml`), typed on the watch's keyboard (`Keyboard` of
`org.bolide.ui`), which shows the two best towns above its keys; Done lists
them all. The letters may be anywhere in the name, other names and states work ("bombay",
"portland or"), and one wrong, missing or swapped letter is forgiven. The town
sets the time zone through timed, so alarms follow it, and the place the Sun
glance computes sunrise and sunset for.

`TownSearch` (`src/townsearch.cpp`) reads `towns/towns.tsv`: 170,000 towns from
[GeoNames](https://www.geonames.org) (CC BY 4.0), made by
`towns/generate_towns.py`. The file is only opened when the page is, and never
touches the network.

## Battery and health settings

The shell's Health page is a client of `bolide-powerd`; it does not own a
sensor daemon or a workout. Health tracking, the dedicated hardware step
counter, 10-minute HR burst mode, optional low/medium/high HR modes, retention,
and applied/fault diagnostics are read and written through
`org.bolideos.powerd.ProfileManager`. HRV and SpO2 are shown as unsupported on
Beluga and are serialized as disabled.

The Settings menu has eight rows: Personalization (watch face, face colour,
wallpaper, theme), Home screen (glances, swipe pages, buttons, quick panel, launcher),
Display & sound, Battery, Health, Connections, Time & language and System. A
group is a `SettingsMenu.qml` page filled from `menuGroups` in
`qml/settings/main.qml`; a new page needs an entry there and a route.

The Buttons page sets what a button beside the power key opens: Today (the
default), Start workout, Notifications, the launcher, an installed app, the
screen or nothing. Powerd stores the choice and reads the button;
`qml/buttons/ButtonShortcuts.qml` opens the page when powerd reports a press. A
press that lit the screen always opens the page. Pressed again with the page in
view, the button goes back to the watchface. A running workout stays open, and
a ringing alarm keeps the screen. An app that was removed falls back to Today.

The settings menu root is asynchronously compiled while the resident shell is
still display-off after boot. Display-off pops and destroys detail pages but
keeps the instantiated root resident for the next tap; its wallpaper resource
is suspended while blank to avoid background work. The Loader waits for the
prepared root component instead of compiling the same source a second time.
Reopening the menu first presents the resident root, then resumes the wallpaper
through asynchronous Loader/Image work after the slide is visible. A fresh
runtime that starts display-on defers compilation until after the 770 ms
physical wake ceiling. Detail pages remain lazy and are incubated
asynchronously from the prepared inline components, so no page remains alive
across a blank and object construction does not monopolize the tap callback.
Opening Settings does not preload the Fitness runtime; that work starts only
when the Workouts route is requested. The
Health page takes an explicit snapshot on
navigation/refresh without polling while the display is off. Workout/Hike state
comes from `GetCurrentState`; closing the shell or fitness UI is not a request
to stop a daemon-owned workout.

Holding the visible center watch face for three seconds opens the watch face page
of Settings (`qml/settings/WatchfacePage.qml`). Choosing a face there, or going
back, returns to the watch face; opened from the Settings menu the page stays
open and back leads to the menu. The Nightstand and always-on display faces are
chosen on the same page with another `configKey`. A normal tap or grid drag
remains a tap/swipe: small pointer motion does not cancel the hold unless it
crosses the grid's swipe threshold, and after the hold the finger no longer
drags the panels. The selector hit target is above asynchronous preview QML,
so bundled and fallback previews select consistently. Custom nightstand watch
faces are instantiated only while that mode is active.

Home and picker watch-face clocks use minute updates. Bundled faces have no
seconds digits, second hands or continuously blinking decorations; the DOS
cursor is static. Display-off clock gating is unchanged. This policy does not
change workout timers, alarms or sensor schedules.

Idle wakeups in the shell: the Nightstand AOD re-sync after a powerd restart
uses the `powerdDisplay.serviceAvailable` signal (a filtered owner watch)
instead of a system-bus `NameOwnerChanged` subscription that woke the shell for
every transient bus client. The charging animations in the quick panel
(`ValueMeter` wave/particles and the flash icon) run only while the compositor
display is on and restart on display-on.

The original Stride face (`020-stride.qml`) shows time, date, battery and today's
persisted steps, with a round-safe layout and shared text/font preferences.
Stride reads `GetHealthSummary` on activation and at minute changes of the
existing shell clock while visible and awake. It never acquires a sensor lease
or loads Fitness, and makes no health requests from picker previews, ambient
mode or a blank display. Replies from an earlier activation/day are discarded;
missing, invalid or unavailable data is shown as `--`, never a fabricated zero.
Today's stored value can remain visible in ambient mode without a refresh.

Watch faces draw no background of their own, so the wallpaper shows through
them; choose Pure black as the wallpaper for a black screen. The LCD faces
033 to 035 are the exception while awake: they are a lit panel. A thin
dark outline keeps text legible over a picture. Ambient mode is always
black. The picker shows a face's name from `qml/FaceNames.js`, or its file name
without the number.

Settings > Personalization > Face color recolours the white parts of all faces
(`qml/FaceColors.qml`, `qml/FaceTint.qml`). A second colour makes a gradient,
which runs in one of eight directions or outwards from the centre. White, the
default, adds no work. A colour is picked on a full-screen colour field
(`qml/settings/ColorPickerPage.qml`): hold and slide, the colour under the
finger fills a band in the other half of the screen, and letting go picks it.
Swiping in from the left edge leaves without a change. The choices are stored at
`/desktop/bolide/watchface/foreground-color`, `foreground-gradient-color`
(empty for none) and `foreground-gradient-direction` (`n`, `ne`, `e`, `se`, `s`,
`sw`, `w`, `nw`, `radial`).

The Portrait Clock face (`024-portrait-clock.qml`) keeps the middle of the
screen free for a wallpaper with a person in it: the time is along the bottom
and steps, heart rate and battery are in one line at the top.

Twenty static backgrounds are bundled in the image: Prism Tide (vivid
cyan/magenta), Solar Ember (orange/gold), Polar Night (dark teal/indigo) and
Obsidian (near-black monochrome), plus Astral Vanguard and Celestial Ascension
(original AI-generated cosmic 3D artwork), Celestial Promise (an original
AI-generated composition with a small standing figure), and ten original
AI-generated fantasy scenes: Sword Mist, Star Gate, Lotus Tide, Azure Serpent,
Summit Dawn, Violet Storm, Crimson Pagoda, Ember Rings, Frost Phoenix and
Spirit Sea, plus Neon Dusk, Graphite Waves and Aurora, which match the themes of
those names. They appear in the wallpaper picker. Each has a 512 px image and 140/160/180/200/227 px
picker thumbnails; the original artwork is preserved in `artwork/`
(`stride-backgrounds.png`, `cosmic-backgrounds.png`, `celestial-promise.png`
and one `<name>.png` per scene). The scenes keep a dark centre with the detail
at the rim and bottom, so the central time and stats stay legible with the
dark outline; Azure Serpent and Frost Phoenix have bright rings that reach the
side margins of wide text rows.
Brightness varies: Crimson Pagoda,
Summit Dawn and Ember Rings are darkest and cheapest on an OLED panel; Frost
Phoenix is the brightest and costs the most display power.
None adds an animation or timer.

A picture fills the screen and keeps its proportions: what does not fit is cut
off at the sides, nothing is stretched. The shell draws it at 110 % of the
screen to move it on a swipe. `scripts/push-wallpapers.py` in `meta-bolide` puts
your own pictures on the watch.

Settings > Personalization > Wallpaper opens at the current picture. A tap on a picture shows it
full screen; only Set stores it, and then the picker closes. Cancel or a swipe
right leaves the wallpaper as it was. Holding a picture asks whether to delete
it from the watch. If it was in use, the standard wallpaper takes its place, or
black without that one. A picture that came with the system is back after the
next flash. A swipe right from anywhere on a Settings
page goes back, not only one from the left edge.

Brighter backgrounds light more OLED pixels and use more display power than
black.

The G-Shock LCD face (`022-gshock-lcd.qml`) is a Casio Pathfinder-style analog
and LCD face. The bezel, glass windows and their shadows are pre-rendered 3D art
(`watchfaces-img/gshock-*`, generated by
`artwork/gshock-lcd/generate_gshock_lcd.py`; the watch only composites it). On
top of it the face draws:

- a dot matrix across the top that shows the weekday name (5x7 dot font, English
  three-letter caps), a seven-pip week strip with today raised, and the steps
  of the last 12 hours as bars on a baseline ticked every three hours;
- a seven-segment LCD with today's steps and a smaller one with the last
  heart-rate reading, labelled `HR` and its age (`HR 25M`, `HR 5H`) once it is
  older than ten minutes;
- an analog battery gauge on the left (needle only; a charging bolt lights while
  charging), a decorative scanner dial, and a weather gauge at the bottom centre
  with the current condition icon. When the phone has not pushed a current
  forecast (or the code is unknown) it shows a crossed-out cloud, meaning
  "sync weather";
- hour and minute hands only. There are no seconds.

Data comes from `GetHealthSummary` (steps and last HR) and
`GetHealthDataAggregated("steps", from, to, 60)` (the 12 hourly buckets), read
on activation and at minute changes while the face is visible, awake and not a
picker preview. The chart is refetched only when the hour or the step total
changed. Missing or invalid data is shown as `--` and a dashed baseline;
a reachable store with no step rows today shows `0`. Replies from an earlier activation are discarded. Weather uses
the same `/org/asteroidos/weather` keys as the weather glance. The LCDs are
`Canvas.Image` items repainted only when their data changes; there are no
timers or animations. Ambient mode keeps the art loaded and shows only the
hands (dimmed) and twelve hour marks; no health requests are made. Picker
previews use sample data. Faces are loaded from
`/usr/share/bolide-launcher/watchfaces`, a directory that holds only `.qml`
files, so this face takes its logic from the shell resources
(`qrc:/qml/GShockLcd.js`, source `qml/GShockLcd.js`) and reads its textures
from `/usr/share/bolide-shell/watchfaces-img` when the relative path does not
exist. Changing the helper therefore needs a shell rebuild; the face QML and
textures can be hand-deployed. The helper is covered by
`tests/tst_gshock_lcd.qml`:

```sh
QT_QPA_PLATFORM=offscreen qmltestrunner -input tests/tst_gshock_lcd.qml
```

The Low Power face (`023-lowpower.qml`) is a text-only face meant
for the watch's lowest-power wake state: a small grey date, a small white
AM/PM (only on a 12-hour clock), a large pure-white time, and a row of three
muted pink-red stats underneath — steps, last heart-rate reading, and battery
percentage. It only ever reads data that is cheap in low-power operation: like
Stride it calls `GetHealthSummary` solely while active (never in
ambient or a picker preview), updates at minute changes, and has no timer,
canvas or animation. Steps follow the same rule as Stride: missing or
invalid data shows `-- steps`, but a reachable store with no step rows today
is a real `0`. Heart rate shows the last reading's value and dims (rather than
appending an age label) once it is older than ten minutes, and shows `--` when
there is no reading at all. Battery reads `powerdDisplay.batteryLevel`/
`batteryKnown` the same way the other faces do, with a charging icon when
`chargingVisualActive` is set. There is no artwork to unload; use it with
the Pure black wallpaper to keep every other OLED pixel off. The face is self-contained
(no helper `.js` file), so it can be hand-deployed like Stride.

This face is also selectable as the shell's **ambient (always-on/low-power)
watchface**, independent of the normal watch-face picker: Settings > Display & sound > Display
has a new "Ambient watchface" toggle and picker (defaulting to the Low Power
face, but off by default so existing behaviour is unchanged) that lets any
face be shown while the shell is in ambient mode instead of simply dimming the
normal face. Enabling it keeps a second, off-screen instance of the chosen
ambient face resident and refreshing on the same once-a-minute cadence
whenever the shell is genuinely awake (never while ambient itself), so it has
already-fresh step/HR/battery data cached the moment ambient mode begins
(health data cannot be requested while ambient). This is a deliberate
trade-off: turning the feature on means a second face instance refreshes in
the background (bounded to once a minute) even though it is not visible yet;
the setting defaults to off and has no effect on anyone who does not enable
it.

Six faces share one data model (`qml/faces/FaceModel.qml`, with its pure
functions in `FaceData.js` and its text in `FaceText.qml`):

- Rings (`025-rings.qml`): three rings for steps against the goal of the Steps
  glance, hours of today with movement, and battery, around the time;
- Aurora (`026-aurora.qml`): the time as tall as the screen, in the colours of
  the sky at that hour, with a narrow column for the date and readings;
- Meridian (`027-meridian.qml`): an analog dial whose marks and numerals follow
  the edge of the glass;
- Portrait Clock (`024-portrait-clock.qml`), described above;
- Dashboard (`028-dashboard.qml`): the time over a chart of the lowest and
  highest heart rate of each half hour in the last 12 hours, with small dials
  for steps, battery and weather;
- Horizon (`029-horizon.qml`): the time at the top and one small line with date,
  steps and battery at the bottom, for wallpapers with their subject in the
  middle. `artwork/horizon-digits` makes its digits.

They change once a minute, and have no seconds, timer
or animation. `GetHealthSummary` and, for Rings and Dashboard, one
`GetHealthDataAggregated` history are read when the face wakes and at minute
changes, never in ambient mode, off screen or in a picker preview; the history
only when it can have changed. A reading that is missing or too old shows `--`.
Ambient mode keeps the dimmed time. The faces need the shared files compiled
into the shell, so a new helper means a shell rebuild; the faces themselves can
be hand-deployed. Their tests:

```sh
QT_QPA_PLATFORM=offscreen qmltestrunner -import tests/mock-qml-powerui -input tests/tst_faces.qml
```

Later faces use the same model:

- Colossus (`030-colossus.qml`): the hour over the minute in digits that fill
  the screen, with the wallpaper around and inside them. Ambient mode shows
  them hollow. `artwork/colossus-digits` makes the digits.
- Amber (`031-amber.qml`): an instrument panel over the wallpaper, with battery
  and heart-rate needles, weather, steps against the goal, the time beside the
  moon phase, the week, the date, today's low and the active hours.
- Amber Duo (`032-amber-duo.qml`): the same panel in orange and white. Of two
  face colours, the first takes the time, date and needles, the second the rest.
- Sunset LCD (`033-sunset-lcd.qml`): an orange back-lit LCD with slanted digits
  for date, battery, time, heart rate, weekday, steps and weather, and a dial
  for the step goal.
- Dual Dial (`034-dual-dial.qml`): a grey LCD in a metal body with date, week
  number, time and week, steps and heart rate, and dials for battery and active
  hours beside the weather.
- Winter LCD (`035-winter-lcd.qml`): a Christmas LCD with the battery as fir
  trees, the days left until 25 December, weather and date, the time wearing a
  Santa hat, steps and heart rate.

031 to 035 write every number in LCD segments, with the unlit ones faint behind;
`artwork/lcd-font` makes the fonts. The weather is that of the Weather glance,
with the same expiry, and the moon phase follows from the date. In ambient mode
033 to 035 drop the lit panel and show only the time and date on black. A face
colour tints the LCD of 033 to 035. The picker previews and the ambient,
unknown-data and round-screen behaviour are covered by `tst_watchfaces`:

```sh
cmake -S tests -B build-tests && cmake --build build-tests --target tst_watchfaces
QT_QPA_PLATFORM=offscreen ctest --test-dir build-tests -R watchfaces --output-on-failure
```

Settings > Personalization > Theme recolours Settings, its pages and the apps: Classic,
Deep Blue, Ember, Arctic, Neon Dusk (violet with pink and cyan), Graphite (greys with
orange) and Aurora (teal fading to night blue, mint accents, and a violet to teal pill
with no border). The themes live in `bolide-ui` (`org.bolide.theme`), which apps use too.
A theme never changes the wallpaper. The wallpapers Neon Dusk, Graphite Waves and
Aurora match the last three; `artwork/theme_wallpapers.py` draws them in every size.

Profiles are not filtered by a shell-side list. Every profile returned by
`GetProfiles`, including an installed `week` profile, is available in the
profile selector. A selection is shown as active only after
`SetActiveProfile` succeeds and a matching read-back or
`ActiveProfileChanged` confirms the requested ID. A successful write with
failed read-back remains explicitly unconfirmed; it does not restore the old
highlight. If read-back reports a different valid active profile, that profile
is shown.
**Battery** (Settings > Battery, route `powermanager`, `PowerManagerPage.qml`)
is the one power menu. It shows the charge level and estimate on top, then
five large rows:

- **Full mode** (subtitle shows the active profile), when the watch is fully on
  (`{"view": "modes"}`): the power profile picker (with each profile's
  description), profile editing, and **Screen** and **Radios & sync** (the
  matching groups of the page described under Power management page).
- **BAND mode** (subtitle like "On 23:00-07:00, steps + heart rate", or
  "Off"): the BAND mode group of the same page, with the schedule, the sensors
  (**Steps only**, or **Steps + heart rate** every 2 minutes where the sensor
  MCU supports it; the interval is fixed in the MCU firmware) and **Start BAND
  now**.
- **Workouts**: the power profile (sensors and GPS) of each workout type
  (`WorkoutPowerPage.qml`, route `workoutpower`). The Fitness workout settings
  change the same value.
- **Charge limit**: 100, 95, 90 or 85 %, through `SetChargeLimitEnabled` and
  `SetChargeLimitPercent`.
- **Health & history**: the current state (including "charging paused"
  from `GetCurrentState().battery.charging_paused`), battery health, and the
  7-day history (`{"view": "health"}`). Battery health is clamped to 100 %
  because the fuel gauge can report slightly more than the design capacity.

The power page summarizes reported profile policy (AOD, radios, GNSS, audio,
raw sensors, steps, and HR) and does not infer runtime, fabricate emulator
telemetry, or draw a battery-life projection. AOD, ambient-light and tilt are
profile managed instead of independently writing MCE state; where powerd reports
`wake_gestures_supported` without `input_policy_supported`, tilt and tap are one
choice for the watch and the profile editor hides its tilt row. Quick-panel AOD
and cinema toggles are absent. Nightstand uses a verified `UpdateProfile`
transaction for a temporary docked-only AOD override. It records the selected
profile and previous AOD value, restores both on undock/profile exit, and
recovers an interrupted override at shell startup. A rejected apply unchecks
the override marker but preserves the user's Nightstand intent; a failed
read-back or restore remains explicitly faulted/pending with the real profile
state shown.

### D-Bus contract assumptions

The UI expects these methods on service `org.bolideos.powerd`, object
`/org/bolideos/powerd`, interface `org.bolideos.powerd.ProfileManager`:

- `GetHealthSettings` and `SetHealthSettings(QString) -> bool`. The settings
  object uses `enabled`, metric objects with `enabled`, `minimum_mode`, and
  `sampling_mode`, plus `retention_days`. The canonical 10-minute mode is
  `sampling_mode: "ten_minute_burst"` with `cadence_seconds: 600`.
- `GetCurrentState` for the active profile, workout state, and battery
  `hardware_revision`/`capacity_source` provenance.
- `GetSensorDiagnostics` for backend readiness, leases, applied intervals,
  retained audit reasons, and last accepted HR/step source timestamps.
- `GetHealthSummary` for one read-only, bounded on-demand glance snapshot of
  persisted daily steps, latest genuine HR, recent movement and accepted sleep
  phase totals. The call does not acquire sensor leases.
- `GetProfiles`, `GetActiveProfile`, `GetProfile`, and
  `SetActiveProfile(QString) -> bool` for dynamic profile discovery and
  activation.
- `GetBatteryHistory(int hours) -> QString` for persisted daemon observations.
  The shell displays loading, empty, and error states separately and validates
  every returned entry. Older entries without `charger_connected` remain
  readable; the shell does not synthesize that field or any missing samples.
- `GetBatteryPrediction() -> QString` for the daemon's current estimate.
  Unavailable discharge values (`hours_remaining: -1`,
  `drain_rate_per_hour: 0`) and charging estimates
  (`charging: true`, `hours_to_full: -1`) are labeled unavailable rather than
  converted into a shell-side projection.
- `UpdateProfile(QString) -> bool` for Nightstand's temporary active-profile
  AOD transaction. Shell-side markers preserve the previous AOD value for
  restoration and startup recovery. Apply/restore failures preserve the
  Nightstand intent and marker and retry only on profile/service changes,
  display wake, or an explicit UI retry.
- `GetBandSchedule() -> QString`, `SetBandSchedule(QString) -> bool` and the
  `BandScheduleChanged()` signal for the BAND mode schedule (see Power
  management page). `GetBandSchedule` returns JSON:
  `{"available", "enabled", "bedtime_minute", "wake_minute"` (local minutes
  0..1439)`, "min_battery_percent", "heart_rate", "heart_rate_supported", "state"` (`disabled`, `armed`,
  `waiting_idle`, `entering`, `failed`, `suppressed`)`, "next_entry_epoch",
  "next_wake_epoch", "vetoes"` (any of `charger`, `display_on`, `lease`,
  `alarm_soon`, `rtc_invalid`, `battery_low`, `helper_missing`,
  `window_too_short`, `exit_hook_missing`, `suppressed`)`, "last"`
  (`entry_epoch`, `wake_epoch`, `reason` window/manual/unknown, `exit_cause`
  rtc/key/charger/unknown, `hook` pass/fail/unknown, `detail`)`,
  "estimated_percent_per_hour_min", "estimated_percent_per_hour_max"}`.
  `SetBandSchedule` takes a partial update of `enabled`, `bedtime_minute`,
  `wake_minute`, `min_battery_percent` and `heart_rate` and returns `false` for invalid
  input. A powerd without these methods, an `available: false` reply or an
  unparsable reply leaves the section disabled with "Not available on this
  build"; the shell never invents a schedule.
- `GetWorkoutProfiles() -> QString` (`{workoutType: profileId}`),
  `GetWorkoutProfileChoices() -> QString` (`[{id, name, description,
  heart_rate_ms, gps_ms}]`) and `SetWorkoutProfile(QString, QString) -> bool`
  for the Workouts page. `false` means a workout is running; the page keeps
  showing the stored profile.

Missing, malformed, or failed replies are displayed as unavailable/fault
states. They are never converted into simulated readings. SensorFW readiness
means the SensorFW backend is both selected and reported ready; a Sysfs backend
is labeled as such rather than called SensorFW.

### Sound page and demand-gated audio

On the watch the audio stack (PulseAudio plus the ADSP) is off until something
needs it, so the Sound page must work with PulseAudio absent. It never looks
disabled: the mute control is a solid circle (muted `#222222` with a `#8c8c8c`
ring, unmuted `#f0f0f0`) and the slider stays live. While PulseAudio is down the
page shows the last applied level (`/desktop/bolide/last-volume`).

- Opening the page takes nothing. The first slider change or mute tap stores the
  intent and calls `VolumeControl.requestAudio()`, which acquires a powerd audio
  lease with `AcquireAudioLease("settings-sound", 30000)` on
  `org.bolideos.powerd.ProfileManager` (system bus, asynchronous, never blocks
  the GUI thread; the reply is JSON `{"ok", "leaseId", "ttlMs", "state",
  "reason"}`). A missing powerd or `ok:false` is silent.
- A single-shot timer renews the lease (`RenewAudioLease`) at half its TTL while
  it is held. `ReleaseAudioLease` is sent about 10 s after the last interaction
  (20 s if PulseAudio never appears), on `releaseAudio()`, and on destruction.
  Nothing polls and no timer runs while idle.
- `VolumeControl` is only a forwarding shell: all state lives in a
  heap-allocated `VolumeControlCore`. Lipstick has its own `VolumeControl` and
  `HomeApplication` allocates 48 bytes for it, then runs this executable's
  constructor of the same name (symbol interposition). Any data member added to
  `VolumeControl` overruns that block and crashes `bolide-shell` at start-up
  (`static_assert` in `volumecontrol.h`, `tst_volumecontrolfacade`). Put new
  state in the core.
- `VolumeControlCore` connects to PulseAudio lazily and reconnects: it watches
  `org.pulseaudio.Server` on the session bus, retries with a short bounded
  back-off while `com.Meego.MainVolume2` is still being exported, and drops the
  peer connection when PulseAudio goes away. `available` is true only while the
  interface answers. When PulseAudio appears the pending volume or mute is
  applied and the preview sound plays once.

### Wi-Fi and Bluetooth (demand-gated radios)

On the watch the Wi-Fi (wcnss) and Bluetooth stacks are off until something
requests them, so flipping Connman's or BlueZ's `Powered` flag alone does
nothing. `RadioControl` (`src/radiocontrol.cpp`, QML
`import org.bolide.settings 1.0`) is the single way the shell turns a radio on
or off. It asks powerd for the radio through its MCE radio bridge
(`req_radio_states_change`, `get_radio_states`, `radio_states_ind`; wlan = bit 4,
bluetooth = bit 8) and then sets `Powered` on the Connman wifi technology or the
BlueZ `hci0` adapter once the stack appears.

- Properties: `radio` (`"wifi"` or `"bluetooth"`), `requested`, `starting`
  (requested but the stack is not powered yet), `serviceAvailable`, `lastError`.
  Methods: `setRequested(bool)`, `toggle()`.
- Turning on retries every second for up to 45 s (Wi-Fi takes ~10 s until
  Connman is ready), then releases the request and sets `lastError`. Turning off
  releases the request so powerd can collapse the radio.
- This is the only production file allowed to contain `com.nokia.mce`; the
  static test pins it to radio calls only.
- The quick-panel Wi-Fi and Bluetooth tiles use `RadioControl`: tap toggles,
  press-and-hold opens the matching Settings page (`Desktop.showSettingsPage("wifi")`
  / `("bluetooth")`). A held press does not also fire the tap.
- `settings/WiFiPage.qml` (route `wifi`, shown only when `DeviceSpecs.hasWlan`)
  has the power switch, a scan list, and a connection dialog
  (`WiFiConnectionDialog.qml`) with the watch's keyboard for passwords,
  Connect/Disconnect, Autoconnect and Forget. It owns the single Connman
  `UserAgent` (only one may be registered) and the dialog answers it.
  `settings/BluetoothPage.qml` (route `bluetooth`) is the Bluetooth page: the
  power switch plus a device list driven by `BluetoothModel`, which talks to
  BlueZ asynchronously (connect, pair, disconnect, scan) and never blocks the
  GUI thread. Tapping an A2DP speaker goes through `BluetoothAudioHold`: BlueZ
  registers the A2DP endpoint only while PulseAudio runs, and powerd keeps
  PulseAudio up only while an audio lease exists. The hold takes a powerd audio
  lease, waits for `org.PulseAudio1` on the session bus, then connects (retrying
  twice). It keeps the lease for a 120 s grace after the connect so the speaker
  survives the move to the player, which then holds its own lease. After that,
  or on an explicit disconnect or failed connect, it releases the lease and an
  idle speaker drops with the audio stack. Non-audio devices never wake it.
  Both pages are ported from upstream AsteroidOS (GPL-3.0 headers kept).

### Phone sync page

`settings/PhoneSyncPage.qml` (route `phonesync`, Settings > Connections > Phone
sync, also linked from the Bluetooth page) is the only place for syncing with
the phone. Connections shows the current choice under it: "Every 6 h",
"Instant", "Off", or why it is paused, such as "Paused: airplane mode".

- `PhoneSyncSection.qml` is its content: **Sync now** (`SyncNow`), how the last
  sync went, **How often** (`SyncScheduleEditPage.qml`; only times have a start
  time) and which phone apps are set up. Without a paired phone the button is
  **Pair a phone**.
- `PhonePairPage.qml` says what to do on the phone while powerd lets a new one
  in (`PairPhone`, 5 minutes or until an app has synced), and then how it went.
  Leaving the page ends that (`CancelPairPhone`), unless the screen is off.
  In airplane mode it offers to turn that off first.
- `PhoneSyncState.qml` follows powerd (`GetPhoneSyncState`, `PhoneSyncChanged`,
  `GetRadioSyncSchedule`) for both. It exists only while it is shown, so an
  instant sync does not wake the shell.

### Power management page

`settings/PowerManagementPage.qml` (route `powermanagement`, also reachable
via the `syncschedule` key for backward compatibility) holds every
scheduled/power-saving rule, grouped as Screen, Radios & sync and BAND mode. A
`highlightSection` property (`screen`; `bluetooth`, `wifi` or `sync`; `sleep`)
narrows the page to that group, which is how the Battery rows and deep links
open it; without it every group is shown:

- **Screen** — the inactivity timeout (`AdaptiveOptionCycler` over
  `powerd.GetDisplayTimeoutChoicesMs()`, default 7 s, persisted via
  `SetDisplayTimeoutMs`), plus shortcuts to the writable Wake-on-tilt and
  Always-on-display switches that live on `DisplayPage.qml` (see below).
- **Bluetooth off time** / **Wi-Fi off time** — the existing
  "on" sync schedule (`GetRadioSyncSchedule`/`SetRadioSyncSchedule`) and the
  new "off" nudge schedule (`GetRadioOffSchedule`/`SetRadioOffSchedule`) for
  each radio, edited via `SyncScheduleEditPage.qml` and the new
  `RadioOffScheduleEditPage.qml` (same clock/interval UI, pointed at the off
  schedule's D-Bus calls).
- **Scheduled sync** — how often Wi-Fi comes on, and a link to the Phone sync
  page for Bluetooth. The `syncschedule` route lands here.
- **BAND mode** (`BandScheduleSection.qml`), top to bottom: a status line, a
  short explanation, the "On a schedule" switch, two large buttons ("Starts
  HH:MM", "Ends HH:MM") that open `BandScheduleEditPage.qml` (the same
  hour/minute spinners as `RadioOffScheduleEditPage.qml`; "Ends" stays usable
  with the schedule off because it also bounds a manual start), the two sensor
  rows ("Steps only", "Steps + heart rate", writing `heart_rate`), a "Wake on
  tilt" switch (`tilt_to_wake`, hidden when powerd does not report it), **Start
  BAND now**, last night's result and a battery-per-hour estimate. When the window
  starts powerd powers the watch off and an RTC alarm wakes it at the end time.
  To leave early, put the watch on the charger or hold the side key for 15
  seconds. The section talks to powerd directly (`GetBandSchedule`,
  `SetBandSchedule`, `BandScheduleChanged`, see the D-Bus list below); nothing
  is optimistic, it re-reads the state after every write and says "Couldn't
  save" when powerd refuses. When powerd reports `available: false`, answers
  garbage, or has no `GetBandSchedule` at all (an older build), every control is
  disabled and the section says "Not available on this build". The status line
  and the last-night line are derived in `PowerManagementUi.js` (`bandStatus`,
  `bandLast`, `bandEstimate`); QML only maps their ids to translated strings.
  The Bluetooth/Wi-Fi off schedules above stay separate: they only switch
  radios off.
  **Start BAND now** opens `BandStartPage.qml`, which enters BAND mode right
  away until the next end time (clamped to powerd's 4 minutes to 7 hours). It
  calls `EnterBand("idle:<seconds>")`, so powerd turns the screen off first and
  enters once it reports off; vetoes such as charging or a running activity are
  shown instead of starting.

Deep links: the Bluetooth, Wi-Fi and Display pages each end with a
`PowerManagementLinkRow` ("Schedule Bluetooth off", etc.) that opens the
matching group, scrolls straight to the section, and makes that
section's title blink 2-3 short pulses (~1.2 s total, Samsung-style) before
going still — no timers or animations run once the pulses finish. Link rows
use a large touch target (`height: Math.max(UiScale.controlPx(64), implicitHeight)`)
per the existing "buttons must be easy to hit" rule.

`main.qml`'s `openPage(key)` keeps its original single-argument signature (so
existing `QMetaObject::invokeMethod` callers, including the D-Bus
`settingsPageRequested` deep-link path and the C++ test suite, still resolve
it by arity); the new optional-properties variant is a separate function,
`openPageWithProperties(key, properties)`, used by `PowerManagementLinkRow` to
pass `{"highlightSection": "..."}` down to the opened page.

Pure-logic helpers live in `settings/PowerManagementUi.js` (a
`.pragma library`, following the `BatteryUi.js`/`SyncSchedule.js`
convention) so they are unit-testable without the full app context: the
timeout-label formatting, the BAND mode parsing/status helpers and the workout
profile parsers.
`tests/tst_powermanagementui.qml` also drives `BandScheduleSection`,
`BandScheduleEditPage`, the page itself and the Workouts pages against a fake
powerd. That needs
the self-contained module tree in `tests/mock-qml-powerui/` (a recording
`Nemo.DBus` mock whose `MockBus` singleton answers or fails each method, plus
stubs for the Asteroid controls); it is separate from `tests/mock-qml`, which
`tst_adaptiveui` uses:

```bash
QT_QPA_PLATFORM=offscreen qmltestrunner \
    -import tests/mock-qml-powerui -input tests/tst_powermanagementui.qml
```

That file also covers `SyncSchedule.js`'s `intervalText`/`indexOfInterval`/
`clockText`, which the sync, off-schedule, and Power management pages all
share and which previously had no direct test coverage. It is not registered
with `ctest`.

### Powerd display/MCE adapter

Production shell code does not call `com.nokia.mce` for battery, charger or
display state (the only exception is the radio-only `RadioControl` above) and
no longer links or generates the old MCE QML/D-Bus proxy. `PowerdDisplayAdapter` is the sole shell
entry point for battery/charger/display state, tap policy, blank policy,
display-on/off requests, and bounded input leases. Its D-Bus transport
asynchronously owns the powerd service and binds only an advertised
`org.bolideos.powerd` display contract; missing/incomplete introspection remains
unknown/fault and is never replaced by an MCE fallback.

The finalized display XML contract consumed by the transport is:

- `GetDisplayState() -> s`
- `SetDisplayPolicy(s policyJson) -> s resultJson`
- `RequestDisplayState(b on) -> s resultJson`
- `AcquireDisplayInputLease(s purpose, i ttlMs) -> s resultJson`
- `RenewDisplayInputLease(s leaseId, i ttlMs) -> s resultJson`
- `ReleaseDisplayInputLease(s leaseId) -> s resultJson`
- `DisplayStateChanged(s stateJson)`

The C++ suite parses the actual sibling
`../bolide-powerd/src/org.bolideos.powerd.xml` at test time. It must bind the
interface that owns these methods/signals; `DisplayManager` and
`ProfileManager` spellings are not assumed by the shell.

The state payload must contain an integer `generation` and a `state_status` in
`applied`, `transitioning`, `unknown`, or `fault`. Applied display state
requires a valid display enum and boolean policy/display values plus a
nonempty blank policy. Battery telemetry is integer 0-100/-1 and boolean
charging/connected values validated independently. `fault` and `touch_diagnostics`
remain explicit; an older or same-generation applied reply cannot clear a
reported fault. Lease replacement is serialized through verified release before
reacquire, and a service loss immediately makes the old lease inactive while
preserving the requested purpose for a verified-state-triggered reacquire.

Battery/charger telemetry has independent `telemetryKnown` and
`telemetryGeneration` validity. Valid battery level, charging and charger
fields remain usable while display state is `transitioning` or `fault`, so a
display-policy transition does not disable Nightstand's docked state. A service
owner loss clears display and telemetry generations, cached values and lease
truth before the next powerd owner is introspected.

Nightstand continues to use profile `UpdateProfile` for its scoped AOD
preference; it does not use the adapter's transient display policy API.

The monolithic shell keeps `hwcomposer` for its own platform initialization,
then switches the process environment used by later `invoker` children to
Wayland. Launcher-model apps and direct quick-panel app actions therefore
create Wayland client surfaces in the shell compositor instead of trying to
claim the hwcomposer device.

The quick panel reads both its legacy fixed-control list and its saved slider
order. Lock and Settings remain fixed even when an older persisted enabled map
contains `settingsButton: false`; unsupported stale IDs are omitted, missing
enabled defaults are filled without overwriting explicit user choices, and the
airplane control is backed by Connman's `NetworkManager.offlineMode`. The
default glance launcher receives the package's `GlanceRegistry` as a QML
context object, with null guards so a missing registry or model item can only
degrade a card rather than break scrolling. The glance list owns scrolling
until it reaches the beginning; a swipe back from there returns to the watch
face. A Fitness glance opens its full route in the embedded Fitness view,
not an enlarged summary card. Back closes the detail over the same list and
keeps its scroll position. Workouts opened inside Settings returns to
Settings instead.
Fitness metric payloads remain memory-only in `GlanceRegistry`; only its
desktop-to-provider mapping is persisted, so a prior HR/step/sleep value
cannot survive a restart as if it were current. Scrolling the glance panel
does not initialize or refresh the Fitness runtime; cached/default summaries
stay lightweight until the user opens Workouts or a glance detail, whose
asynchronous route owns the bounded `GetHealthSummary` refresh. This avoids
database, plugin and publication work on the flick path and creates no sensor
lease or standing poll timer. Burst D-Bus registrations are
coalesced into one 50 ms model notification so a cold Fitness publish cannot
rebuild every row once per card on the UI thread. A ListView prewarms the fixed
Fitness card set while the launcher is resident off-screen, so the first scroll
uses already-constructed rich delegates instead of loading row QML across the
viewport. It avoids properties unavailable in the QtQuick 2.12 import used by
the image.

Only an explicit `false` health write result restores the previous settings.
After a successful/unknown write outcome, malformed or unavailable read-back
keeps the intended controls disabled as pending. A valid authoritative snapshot
always replaces the controls and clears the pending lock, even when it differs;
the intended request remains available as an explicit retry action. Nonpreset
retention values are retained and shown directly, with a 1-365 day custom editor
rather than being mapped to a preset.

Profile activation callbacks are generation-tagged. A valid late
`ActiveProfileChanged` replaces the displayed ID and clears the pending lock;
unknown confirmation exposes working verify and cancel actions rather than
leaving the selector permanently disabled.

### Focused UI tests

Run the shell-only regressions without a device, build, or deploy:

```bash
QT_QPA_PLATFORM=offscreen qmltestrunner \
  -input tests/tst_battery_ui.qml
QT_QPA_PLATFORM=offscreen qmltestrunner \
  -input tests/tst_powermanagementui.qml
QT_QPA_PLATFORM=offscreen qmltestrunner \
  -input tests/tst_glances.qml
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests \
  -p 'test_*.py'
cmake -S . -B /tmp/bolide-shell-tests -DBUILD_TESTS=ON -G Ninja
cmake --build /tmp/bolide-shell-tests
QT_QPA_PLATFORM=offscreen ctest \
  --test-dir /tmp/bolide-shell-tests --output-on-failure
```

These cover 10-minute serialization, false-write rollback, successful-write
read-back failures, profile read-back mismatches/signals, nonpreset retention,
dynamic Week discovery, daemon-sourced diagnostics, display-off lazy unloading,
removed inert quick controls, static profile ownership, and the absence of
physical-device simulation or lifetime claims. Nightstand override mutation,
read-back, and reversible profile state are covered as well.
The host adaptive harness additionally instantiates the real Settings root and
all 21 detail routes at 320x360, reopens them after back, loads nested profile
and automation editors at Extra Large, exercises persisted text/control/font
selection, and verifies wrapping/RTL geometry with unavailable service replies.
Battery profile tests cover the Settings route, real history normalization,
legacy charger-field compatibility, current-state telemetry, unavailable
charging predictions, and daemon-value graph projections.
The C++ adapter suite additionally covers late powerd, state validation, stale
generation, explicit fault/transition status, ambiguous policy outcomes, exact
display contract introspection, serialized lease replacement, late release,
service loss/reappearance, rejected renewal, expiry, and no active lease after
unverified service disappearance.
The `tst_volumecontrol` suite runs the audio-lease client and `VolumeControlCore`
against a fake powerd and a fake PulseAudio peer on a private D-Bus; it needs a
session bus, so ctest runs it under `dbus-run-session` when that is installed.
`tst_volumecontrolfacade` checks that the `VolumeControl` the shell registers
stays within lipstick's 48-byte allocation and forwards to the core.

### Remaining integration gates

- `bolide-powerd` must actually install a valid `week` profile; the shell
  intentionally does not synthesize one.
- `SetActiveProfile` confirmation establishes the daemon's selected ID, not a
  transactional hardware acknowledgement for every downstream controller.
  Qualification still needs applied-state verification from powerd.
- Beluga SensorFW/vendor-HAL support, dedicated step data, HR source timestamps,
  lease expiry, and battery hardware/capacity discovery remain runtime
  integration facts.
- A measured baseline and the canonical 168-hour physical-watch qualification
  are required before any battery-life improvement is claimed. This UI change
  is not such evidence.