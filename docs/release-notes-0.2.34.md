# Boot Bitch 0.2.34

The changes in this release are listed below.

Released 2026-12-08.

- Interactive repairs: every mutating action in the interactive repair menus now asks one uniform per-action confirmation before the first change, a decline re-offers the menu instead of ending the session, the per-request prompt budget is raised so long sessions stay reliable, and the four longest repair descriptions are rewritten to the brevity contract, rendering within the five-line bar in German.
- Snapshots: the home scope gains the Enable action and the Cancel verb with the full enablement flow, creating a snapshot auto-provisions a missing configuration and store, the rollback machinery survived sixteen adversarial passes; the rollback plan and its confirmations are slimmed, cancelling a stale staged rollback clears its reminder, and the snapshot evidence stays honest while a rollback is staged — a non-pending cancel never touches the running home.
- Legacy edition: the missing-home accounts repair is ported to the Debian Etch edition with the translated Qt3 menu flow, so both editions trace how a home directory went missing through the same forensic ladder and recreate it backup-first.
- Diagnostics and boot entries: the boot-history diagnostic detects the freeze-signature class (the nvidia-open memory-allocation failure with the graphics-server collapse) and an incomplete module build is reported honestly, the EFI boot-entries view marks the saved entry and re-points it with Make Default, and the snapshot-tab buttons enable only when the live operation state allows them.
- Full Repair: the package stages stream their command output live while the simulation-first decisions still capture it, and every mount release now peels the stacked mounts until none remains, closing the leaked-mount class on a completed repair.
- Translations: the committed-target family, the commit-verb class and the rollback-family wording are corrected across all 23 shipped catalogs, the wrong engaged, theatre-staged, botanical-root and English read-only senses are replaced by each language's engineering terms catalog-wide (the conventions are pinned so future fills cannot re-seed them), and the legacy edition's 18 catalogs carry the same corrections.

The Debian package, AppImage, Arch package, RPM, APK and Debian Etch legacy package are built from the
complete source tree and validated in their target environments. Verify
downloaded artifacts against the SHA256SUMS attached to this release. The
AppImage update metadata (boot-bitch_0.2.34_x86_64.AppImage.zsync) is attached
alongside the AppImage so Gear Lever/AppImageUpdate detect the release.

[Full source diff: v0.2.33...v0.2.34](https://github.com/CaptainMorgan12/Boot_Bitch/compare/v0.2.33...v0.2.34).
