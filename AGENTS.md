# Notes for agents working on bolide-shell

Battery life comes first on this watch, and `bolide-powerd` owns all power
policy. Read its `AGENTS.md` first:
https://github.com/BolideOS/bolide-powerd/blob/main/AGENTS.md

The settings pages only show and change what powerd owns. Do not start services,
timers or radios from the shell; call powerd over D-Bus instead. The phone sync
pages are in `src/qml/settings/`: `PhoneSyncPage.qml` (with
`PhoneSyncSection.qml`), `PhonePairPage.qml` and `SyncScheduleEditPage.qml`.
`PhoneSyncState.qml` gets their state; add no second place for it. Keep `SyncSchedule.js` in step with
`RadioSyncScheduler::intervals()`.
