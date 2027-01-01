# Notes for agents working on bolide-shell

Battery life comes first on this watch, and `bolide-powerd` owns all power
policy. Read its `AGENTS.md` first:
https://github.com/BolideOS/bolide-powerd/blob/main/AGENTS.md

The settings pages only show and change what powerd owns. Do not start services,
timers or radios from the shell; call powerd over D-Bus instead. The phone sync
pages are `src/qml/settings/PhoneSyncSection.qml`, `SyncSchedulePage.qml` and
`SyncScheduleEditPage.qml`. Keep `SyncSchedule.js` in step with
`RadioSyncScheduler::intervals()`.
