# Boot Bitch 0.2.33

The changes in this release are listed below.

Released 2026-12-03.

- Reboot evidence: every repair that only takes effect at the next reboot now reports it truthfully, the Repair tab carries a persistent reminder with Reboot Now and Later buttons, reminders survive restarts per repair target, and a display-manager change that is reversed before the reboot clears the reminder automatically.
- Kernel care: the Ubuntu kernel derivation and the bare-vmlinuz pairing are fixed, kernel removals complete with a live absence proof through the target's own package database, and the module-versus-kernel compatibility guard now warns and confirms before a repository-latest kernel install that would break a module, with the prior-kernel remedy annotated against a later upgrade re-breaking it.
- Display and interface: the graphical-login repair gains a proven X11 fallback for greetd installations, the reboot banner reflows inline with its buttons at every window width, the Repair scroll area adapts in both directions without blank space, the snapshot summaries split per class, and the reversed display-manager restore no longer leaves a stale reminder.
- Snapshots and accounts: the Snapshots tab gains a Scope selector with home-scope listing, inspection, creation, deletion and rollback beside the root scope, and a new accounts repair finds users whose home directory is missing, traces how it went missing through a forensic ladder, and re-creates it backup-first only after that accounting.
- Speed and reliability: boot-menu parsers, firmware reads and backend probes run in single passes with per-request caches, BIOS targets skip needless firmware inventory, busy work is deferred until a mutation needs it, the progress-dialog stall is root-caused and fixed, and the portability and deploy-tooling cleanup completes across all seven test systems.
- Known limitations: the home-scope snapshot Enable action and its cancel path stay deferred, the accounts walk-through is not yet ported to the legacy edition, the graphics-menu confirmation question remains open, and an Arabic translation backlog plus a few development-leftover cleanups carry into the next cycle.

The Debian package, AppImage, Arch package, RPM, APK and Debian Etch legacy package are built from the
complete source tree and validated in their target environments. Verify
downloaded artifacts against the SHA256SUMS attached to this release. The
AppImage update metadata (boot-bitch_0.2.33_x86_64.AppImage.zsync) is attached
alongside the AppImage so Gear Lever/AppImageUpdate detect the release.

[Full source diff: v0.2.32...v0.2.33](https://github.com/CaptainMorgan12/Boot_Bitch/compare/v0.2.32...v0.2.33).
