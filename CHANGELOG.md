# Changelog

## Unreleased

- (no unreleased changes yet)

## 0.2.35 — 2026-12-19

- Kernel care: the new kernel manager lists each installed kernel (size, packages, held state and module-build availability); holds and releases run per kernel or chain-wide through the detected backend; a held kernel blocks removals and name-colliding installs, naming the reason; prior, additional and repository-latest kernels install with proven installability; superseded kernels remove with strict per-kernel matching; installs never change the explicitly selected standard boot kernel.
- Fedora and RPM systems: the guarded dnf5 backend completes the kernel and repair surface — holds match the stored name-and-version form, an install blocked by a held package name is refused with the direction to release first, the dracut initramfs rebuild detaches leftover build mounts before cleaning, input and network repairs offer driver reinstalls from installed packages, a kernel install preserves the boot default the vendor hook would flip.
- Graphical login: the display-manager walk-through defers the running session's manager so a live repair never logs the user out, suppresses its own staged transition instead of re-reporting it as a conflict, and clears every identified automatic-login configuration at each landing (a surface that cannot be safely identified is reported and left untouched) — the switch confirmation and the reboot record name the plain-login landing.
- Repairs and evidence: the interactive repairs show the collected facts above their menus, the snapshot operations complete against the live operation state, a session's own artifacts are reclaimed on every exit path including a full temporary filesystem, the storage budget preflight refuses before the first write when space is short, and the running-operation indicator always names the actual pending work.
- Fixes: the snapshot-store IO-error line becomes one explanation (exit code and post-verification decide); reboot banners clear accessibility labels on hide; home-delete remount stops making the target root writable twice; freeze-signature detection covers the target's last boot; home capability row resolves its subvolume name in the caller's shell, not a lost substitution; concurrent-Snapper refusal names the likely cause (apt snapshot hooks and timers).
- Translations and wording: the French and Arabic catalogs are re-derived, the promoted-action verbs and the build-tree and software-lock terms follow the corrected conventions across all 23 shipped catalogs, and the self-announcing honesty qualifiers are dropped from every user-facing string — the fact stands alone.

## 0.2.34 — 2026-12-08

- Interactive repairs: every mutating action in the interactive repair menus now asks one uniform per-action confirmation before the first change, a decline re-offers the menu instead of ending the session, the per-request prompt budget is raised so long sessions stay reliable, and the four longest repair descriptions are rewritten to the brevity contract, rendering within the five-line bar in German.
- Snapshots: the home scope gains the Enable action and the Cancel verb with the full enablement flow, creating a snapshot auto-provisions a missing configuration and store, the rollback machinery survived sixteen adversarial passes; the rollback plan and its confirmations are slimmed, cancelling a stale staged rollback clears its reminder, and the snapshot evidence stays accurate while a rollback is staged — a non-pending cancel never touches the running home.
- Legacy edition: the missing-home accounts repair is ported to the Debian Etch edition with the translated Qt3 menu flow, so both editions trace how a home directory went missing through the same forensic ladder and recreate it backup-first.
- Diagnostics and boot entries: the boot-history diagnostic detects the freeze-signature class (the nvidia-open memory-allocation failure with the graphics-server collapse) and an incomplete module build is reported, the EFI boot-entries view marks the saved entry and re-points it with Make Default, and the snapshot-tab buttons enable only when the live operation state allows them.
- Full Repair: the package stages stream their command output live while the simulation-first decisions still capture it, and every mount release now peels the stacked mounts until none remains, closing the leaked-mount class on a completed repair.
- Translations: the committed-target family, the commit-verb class and the rollback-family wording are corrected across all 23 shipped catalogs, the wrong engaged, theatre-staged, botanical-root and English read-only senses are replaced by each language's engineering terms catalog-wide (the conventions are pinned so future fills cannot re-seed them), and the legacy edition's 18 catalogs carry the same corrections.

## 0.2.33 — 2026-12-03

- Reboot evidence: every repair that only takes effect at the next reboot reports it; the Repair tab carries a persistent reminder with Reboot Now and Later buttons, and a display-manager change reversed before the reboot clears the reminder automatically.
- Kernel care: the Ubuntu kernel derivation and the bare-vmlinuz pairing are fixed, kernel removals complete with a live absence proof through the target's own package database, and the module-versus-kernel compatibility guard warns and confirms before a repository-latest kernel install that would break a module, with the prior-kernel remedy annotated against a later upgrade re-breaking it.
- Display and snapshots: the graphical-login repair gains a proven X11 fallback for greetd installations, the reboot banner reflows inline with its buttons at every window width, and the Snapshots tab gains a Scope selector with home-scope listing, inspection, creation, deletion and rollback beside the root scope.
- Accounts: a new repair finds users whose home directory is missing, traces how it went missing through a forensic ladder (rollback trail, session history, filesystem residue), and re-creates it backup-first only after that accounting.
- Speed and reliability: boot-menu parsers, firmware reads and backend probes run in single passes with per-request caches; the Alpine EFI checkpoint leg reuses the verified build instead of rebuilding it; the progress-dialog stall is root-caused and fixed; the deploy portability cleanup completes across all seven test systems.
- Fixes: the test-suite portability gaps on Alpine (the fixture chown and dpkg assumptions), the reversed display-manager restore stale reminder, the per-class snapshot count discrepancy, and the greetd landing refusal where a proven X11 session exists.

## 0.2.32 — 2026-11-26

- Display manager: the graphical-login repair is a walk-through preferring the last successful login, then the in-use manager, then the vendor default; the greetd landing installs the greeter and writes the post-login session command for the detected desktop shell, or refuses where none exists, and after a restore-default the active manager stays current, hence not a switch candidate, until the reboot completes the staged transition.
- Kernel repair: the module-versus-kernel incompatibility evidence distinguishes genuine build failures (the module's own build log and its declared highest compatible kernel version) from half-configured state blockers; per-kernel remedies install the prior compatible kernel with a next-boot switch or update the vendor module package, and the module repair only points at these actions.
- Kernel removal: removing a kernel completes forcefully — packages, module tree, headers, pinned-only metapackages and DKMS entries all go with it, the surviving kernel's state stays intact, and the removal plan plus its safety validator derive from the then-current package state so a mid-session headers install is never refused as protected.
- Boot menu: the boot-entries view gains Move Up, Move Down and Save buttons that commit the reorder through a verified grub-reorder step into a persisted order file which survives the tool's own GRUB regeneration, plus a Current default indicator reconciled through the guarded saved-entry write.
- Num Lock: the early-boot Num Lock repair is now complete across every family — the Fedora getty drop-in fallback chain, the automatic propagation-drop detection and promotion, the Alpine OpenRC invocation fix, the mkinitcpio hook drop-in and the host payload self-placement — with the diagnostic reporting the console state and the revert restoring it.
- Fixes: the Arch kernel pairing false negative (a present flavour-named initramfs was reported missing), the display-manager switch refusal re-displays the candidate menu instead of failing the stage, the leftover %1 placeholder in the kernel downgrade confirmation, the busybox-awk stream-filter portability on Alpine, the GDM/GDM3 alias duplication, the cancel output leak in the transcript and the volatile-NVRAM EFI entry verdict with its durability note.

## 0.2.31 — 2026-11-13

- Renamed: the package, command, desktop entry, helper path and settings namespace are now `boot-bitch` (`boot-bitch-legacy` for the Debian Etch edition; catalogs are `boot-bitch_*.qm`). The rename ends the collision with the unrelated upstream `boot-repair` package whose higher version once replaced this application during an upgrade; the new packages are fully independent of the old name and the transition is manual.
- Snapshots: a successful target rollback keeps the list and shows the staged banner (no reboot buttons); preserved undo-point names resolve alongside numeric ids and appear in the list; the running-host rollback gains a Cancel that un-stages it, snapshot deletion lands with a guard on the staged source, and a repeated rollback click on the same staged snapshot reports a no-op.
- Interactive: the graphical-login manager repair becomes a walk-through — restore the vendor default (derived from package evidence) or switch to another manager behind a from→to confirmation — and the kernel, graphics, input and network menus regenerate exactly the affected diagnostic evidence at completion. User-supplied local-package installs cover Arch (`pacman -U`) and Alpine (`apk add <file>`) through the same guarded flow as the Debian and RPM verbs.
- Fixes: the Alpine mkinitfs inclusion evidence parse and the modules-file merge; the driver-conflict comma artifact and the lspci-without-libkmod note; the zpool capture-first hardening; the target rollback cancel resolves the root's undo point and mounts the promoted root before firmware isolation, undoing the /home swap fail-closed; the TUXEDO UKI post-install hook failure class is tolerated.
- Interface: the Systems drive list hugs its content with a three-row floor; the Logs reflow, elided title and floors; the Diagnostics results floor and scroll-to-bottom fix; the Snapshots finalize and the Settings capability-column tuning; the EFI boot-entries growth cap; the host rollback banner stays a few lines tall at the minimum window size; one reboot confirmation after a running-host rollback.
- Translations and documentation: all 23 shipped catalogs refresh to zero unfinished strings; the GitHub issue-reporting form and the CONTRIBUTING guidance landed; the README opening paragraph is now a stable release-independent description, the install section documents the SHA256SUMS verification and the source-change patch upgrade, and the exact-23 pipeline is documented; the host rollback keeps a Timeshift store untouched.

## 0.2.30 — 2026-11-06

- Input-device and network repair walk a ranked driver-fallback ladder through the delta menus, honoring the live-keyboard rule; the no-adapter classifier, the boot-log fallback and per-device firmware evidence with versions keep the verdicts evidence-based. The Boot capabilities table isolates the selected scope, shows Installed/Available/Missing, and fills the Packages cells from a shared per-distribution table plus probes.
- A module-build stage with an empty DKMS/akms/akmods state proves nothing to build and reports unchanged without a package-change confirmation. Kernel evidence names why a repository kernel is not installable, including the gcc-16-for-host blocker class, and the diagnostics are faster: a cached kernel inventory, a re-snapshotted broker, bounded initramfs readers and a re-executing broker cut the preamble stalls.
- Snapshot management is complete: one guarded action installs the missing packages, creates the Snapper root configuration and the first snapshot; the transactional rollback accepts single, pre and post snapshots on any detected root name, captures a separate /boot, optionally rolls a target /home back with the root, keeps the in-window confirmation and automatic restore, and re-rolls the chained replacement.
- Completion-side regeneration and reliability: a clean repair schedules the affected diagnostic regeneration, File Copy verifies checksums, helper-owned mounts are released before session cleanup, and the Fedora stall and menu-answer bound are fixed; declined or cancelled snapshot outcomes keep their recorded verdict, and the input include re-verify closes on the fresh inclusion evidence and the Etch-era rebuild proof.
- The Debian Etch legacy edition keeps full parity: interactive input and network repairs, the read-only EFI boot-entries and boot-menu views, the shared capability-packages table, the live-keyboard fallback, translated interface catalogs, the same confirm and cancel behavior, and a complete popup floor and content-hug contract; the secret-file NUL class, the tab gate and the settings-persistence fixes landed in both editions.
- Every standard dialog follows one measured popup contract — fixed historical openings, a 470-pixel drag floor, no maximum width, the content hug with the settled re-fit — and the File Copy and Logs rows reflow responsively at the narrowest width while Cancel stays available during interactive menus. Localization ships exactly the 23 supported catalogs, and the artifacts are validated across the Debian, AppImage, Arch, RPM, APK and Etch packages.

## 0.2.29 — 2026-10-27

- Host/Target isolation, snapshots and kernel evidence: target-scope dnf5 transactions skip the running-kernel protection; the dracut rebuild drops host-only mode, the fresh-procfs and identity-reading scope guarantees are contract-asserted, the Snapshots tab appears whenever a snapshot inventory exists (the Rollback button keeps its guard), already-mounted non-Linux disks report the clean verdict, and the kernel diagnostic names why a repository kernel is not installable.
- UI alignment, confirmations and capability installs: splitter handles drag down, capabilities sort on header click, package-mutating stages confirm inside the progress popup (a declined answer skips the stage, the plan continues), a missing display manager or boot-stack prerequisite gets a proven Install action that re-probes and regenerates the affected diagnostics, Add Note gains a resizable memo, and dialogs render one button order and default.
- Graphical login repair on every service manager: both editions detect a missing display manager (gdm, gdm3, kdm, lightdm and similar) and offer a proven Install that configures and enables it, so a graphical login returns after reboot, including on SysV-init targets. The display diagnostic flags the black-screen-after-unlock class and initramfs-backend switchover evidence, and the display repair appends console=tty0 last.
- Cancel, cache, indicator, shell and log fixes in both editions: cancelling an individual diagnostic clears only that result and caches nothing partial, a queued snapshot indicator always resolves, session logs are listed, deleted mid-run and appended to the selected prior log through the authenticated helper, declined shell commands report nothing-changed without invalidating the cache, and the interactive shells keep a controlling terminal where script(1) is absent.
- Security hardening in the backend and both GUIs: the Alpine kernel-suffix gains an allowlist, initramfs verification passes the image positionally, legacy menu-answer files never come from the environment, session logs are 0600, kernel zombie cleanups remove only realpath-contained trees, staged helper copies — AppImage's embedded helper and digest-pinned EFI label updater — are re-hashed before pkexec reuse, and a post-efi reconcile consolidates duplicate UKI entries.
- Debian Etch edition, bug fixes and polish: the Settings splitter drags, apt actions translate to apt-get, the SysV probe detects kdm and xdm, prompts commit on Enter, the Add Note memo mirrors the modern dialog, notes append correctly to the selected prior log, and the host-to-target switch no longer crashes; the mounts list collapses stacked and kernel pseudo mounts, and File Copy waits out a running diagnostic.

## 0.2.28 — 2026-10-16

- Diagnostics as the single evidence source: the Boot capabilities page reads the cached diagnostic evidence (Repair target / Host scope selector, change-aware refresh, translation-fit columns), and repairs consume multi-diagnostic baselines for kernel, GPU, boot-error, DKMS, initramfs, display, EFI and GRUB work, with a shared boot-reached classifier and a read-only package-state gate.
- EFI, boot menu and flows: a new EFI boot entries tab (reorder, rename, delete with verified and rolled-back NVRAM writes; BootCurrent is protected) and a read-only boot-menu tree view falling back through GRUB, extlinux and GRUB legacy; the LUKS unlock queues behind running work, the shells gain bash-style command history, and File Copy and shell diagnostics invalidate precisely on change.
- Kernel, module and GPU across distributions: Fedora akmods and Alpine akms module-build systems, Fedora/rpm kernel cleanup parity, a relaxed GPU gate that still derives the expected driver from hardware evidence, and the file-system check refuses offline-only tools on a still-mounted btrfs device.
- Debian Etch legacy GUI: the Settings splitter drags properly with pinned frame heights (a setSizes-driven drag controller works around Qt 3.3.7 drag-path bugs and keeps the mandatory safety section visible at every position), closing the window exits the application, and the unlock-LUKS popup is sized correctly.
- Bug fixes and UI/UX polish: firmware and bootloader changes are transactional — writes are verified and automatically rolled back, recovering from the earlier incident where a failed edit removed the EFI boot entries; the shell no longer loses commands typed while a command is running (prompt and command-field handling); and host and target scope state no longer leaks between sessions.
- Localization and polish: every new string is translated into 22 languages with German short action-word overrides, tooltips are shortened, and header and button rows reflow at the minimum window width.

## 0.2.27 — 2026-10-02

- Localization: the full GUI is translated into 22 languages via offline
  machine translation, with a language-independent backend — the privileged
  helper emits stable machine-readable `reason:`/`msg:` keys that the GUI
  renders in the active locale, while the machine-parsed session log stays
  English (`LC_ALL=C`) and only display-only transcripts follow the locale.
- Reliability and UI polish: the startup crash is fixed (the
  privileged-session readiness poll no longer nests an event loop); the Logs
  tab drops the redundant Clear button and fixes the German Clear/Delete
  collision; long titles elide and the Repair splitter is rebalanced.
- Helper hardening: the parsed output is pinned English, ZFS and
  display-manager detection are normalized, TUXEDO UKI `subvol=` and EFI
  boot-number hex handling are corrected, and the Arch GRUB fallback loader is
  reinstalled with an ESP backup/rollback.
- Process-leak fixes: a timed-out or cancelled command reaps its whole process
  tree (group kill plus a descendant cleanup) in the modern helper, the
  Etch port and the test harness, so apt/dpkg/pacman grandchildren can no
  longer outlive a run.
- Debian Etch: `apt <action>` shell commands translate to `apt-get` on targets
  without the modern apt binary, and the legacy GUI gains busy-indicator, Save
  As… share-default and parsed `--log-dir` parity.
- Development speed and test pipeline: a fast CI lane, parallel and
  cache-aware gates, an incremental hygiene scan, checksum-gated builds and a
  test-manifest budget contract; the UI suite is split into six translation
  units for parallel compiles.

## 0.2.26 — 2026-09-28

- Debian Etch support: a complete Qt 3 legacy edition — the same privileged
  helper with LUKS unlock, split-LVM targets, guarded menu.lst regeneration,
  file copy, host maintenance and Make Default — validated end-to-end on
  real Etch systems. This is the headline feature of the release.
- Interactive shell answers: the Chroot and Host Shells run under a pty and
  answer prompts through a GUI popup (free-text answers, repeated for
  debconf flows, the timeout pauses while a prompt waits), with clean
  transcripts and answers that are never interpreted.
- Security hardening across the helper, both GUIs and the legacy port
  generator: contained target mounts, a filtered private /dev for repair
  chroots, prompt-spoofing and protocol-bound hardening, per-disk session
  locks, process-group cleanup, verified helper and elevation paths,
  secret-file config writes and fail-loud port transforms.
- Repair and parity polish: evidence-gated, simulation-first package stages
  for apt/dpkg, pacman, apk and dnf5, single-build dracut, GRUB/GRUB2/
  extlinux regeneration with entry preservation, TUXEDO UKI rebuilds, EFI
  entry management, Make Default on every boot chain, and the Settings plan
  with per-scope availability in both editions.
- Fixes from user testing across Alpine, Fedora, Debian, Arch, TUXEDO OS
  and the Etch rigs, plus a faster quick development gate.

## 0.2.25 — 2026-09-19

- Native RPM and APK release artifacts: `scripts/package-rpm.sh` builds the
  CPack RPM with family-specific dependencies and the POSIX `/bin/sh`
  scriptlet, `scripts/package-alpine.sh` builds the signed APK with abuild,
  and `scripts/test-rpm.sh`/`test-apk.sh` validate both without installing
  them.
- Alpine, Arch and Fedora repair backends: guarded apk, pacman and dnf5
  package transactions with mkinitfs, mkinitcpio, dracut, GRUB/extlinux and
  display-manager stages join the Debian/APT backends; Arch host-maintenance
  package repair and upgrade stages are included, while standalone APT/dpkg
  stages remain unavailable on Arch.
- Running-host Btrfs snapshot rollback: the Snapshots tab lists Snapper root
  snapshots and Boot Bitch undo points and stages the name-preserving
  rollback (promote a writable copy, reconcile initramfs/UKI/GRUB, restore on
  failure), with a **Reboot required** reminder and never an automatic
  reboot.
- Read-only-first file system repair: diagnostics resolve the root, `/boot`,
  ESP and `/home` filesystems, run the matching read-only check and offer
  per-device repair only after issues are reported, with an extra warning for
  dangerous modes.
- Logging, UI and fixes: a fresh per-launch session log with retention and
  `@section` search, one authorization request per scope, a guarded Host
  Shell and responsive layouts; plus fixes from user testing (PackageKit, apt
  metadata retry, GRUB EFI firmware-ID handling) and package-manager-aware
  dependency setup.

## 0.2.24 — 2026-09-16

- Semantic icon atlas: the bundled icon set becomes the deterministic UI
  source across desktop themes, with the Qt SVG runtime dependency added for
  Arch and other minimal installations.
- Read-only-first File system repair: the new tool and Full Repair stage
  (ordered first) resolve the root, `/boot`, ESP and `/home` filesystems, run
  the matching read-only check, and offer per-device repair only after issues
  are found and the user confirms.
- Distribution/boot backend profiler: read-only diagnostics pair kernels with
  initramfs images and gate every repair tool and Full Repair stage on the
  scope's read-only evidence, so unavailable actions disable with a reason.
- UI polish and fixes: a busy indicator, one authorization request per scope,
  section-scoped diagnostics refresh, a guarded Host Shell, `@section` log
  search and responsive layouts; plus fixes from user testing (GRUB EFI
  firmware-ID handling, PackageKit, apt metadata retry, uninstall cleanup).

## 0.2.23 — 2026-09-15

Adds guarded running-host maintenance, repair-system folder browsing and
verified EFI destination and label maintenance.

- Maintain one canonical UKI, firmware fallback and WebFAI destination per
  maintained ESP, remove safely identified duplicates, and group retained
  firmware entries in BootOrder by drive and normal use (UKI/vendor loader
  before fallback and WebFAI); update existing descriptions only through a
  validated EFI_LOAD_OPTION rewrite with read-back.
- Record the detected UKI/GRUB boot chain and root-LUKS handoff in boot
  evidence so repairs preserve the expected single unlock path.
- UI/docs: keep the repaired-system folder browser's navigation and
  confirmation rows visible at compact sizes, annotate maintained entries with
  the drive model without duplicating model text, and clarify EFI behavior,
  icon fallbacks and Running Host versus selected-repair support.

## 0.2.22 — 2026-09-14

- Fix Host → Repair destination browsing to decode directory records
  correctly, and make the repaired-system browser compact by default, freely
  resizable and usable at small window sizes.

## 0.2.21 — 2026-09-14

- Protect multi-disk EFI state during TUXEDO UKI and conventional GRUB
  rebuilds: isolate vendor delete/create calls, classify every firmware entry,
  restore entries by stable PARTUUID/label/loader identity, preserve relative
  order, reconcile BootOrder/BootNext and refuse vendor-specific paths rather
  than guessing; restore a missing running-host TUXEDO UKI registration and
  annotate only the selected ESP's labels.
- Extend read-only diagnostics and guarded repairs to the explicitly selected
  Running Host, guard GRUB regeneration against dropping existing menu entries
  (reject and roll back), and make Host → Repair destination browsing use
  temporary read-only target mounts so the repair tree cannot be confused with
  the host's folders.

## 0.2.20 — 2026-09-13

- Bundle the semantic Qt/KDE icon atlas for tabs, diagnostics, repair stages
  and actions, preferring a usable host theme or freedesktop aliases before
  the bundled artwork and native high-contrast fallbacks; add filesystem-aware
  device icons and reject solid theme placeholders so controls remain readable
  on incomplete host themes.

## 0.2.19 — 2026-09-13

- Add CaptainMorgan12 attribution to the About dialog, AppStream metadata,
  Debian package metadata and copyright files, and add a Qt-aware AppImage
  build workflow with optional linuxdeploy Qt bundling.
- UI polish: keep GNOME/GTK snapshot rows compact and improve dark-theme icon
  contrast, including terminal and disabled-stage icons.

## 0.2.18 — 2026-09-13

- UI/CI polish: compact GNOME/GTK table rows that grow only when wrapped, dark
  theme glyph tinting with colored status artwork preserved, and
  `actions/checkout@v5` for Node.js 24 runners.

## 0.2.17 — 2026-09-13

- Packaging/theme docs: optional GNOME/GTK Qt platform-theme, XDG portal and
  GNOME Qt theme suggestions, with environment-driven GNOME theme selection
  documented while KDE keeps its native Plasma style.

## 0.2.16 — 2026-09-13

- Fix compact snapshot-row sizing on Qt 6.4/Ubuntu CI, install `pkexec` in the
  GitHub Actions test environment so repair-readiness UI checks run with the
  capability present, tolerate a lost executable bit on source-tree helpers by
  invoking readable shell helpers through `/bin/bash`, and revalidate the UI,
  Chroot Shell, display-manager, package, desktop-entry and AppStream checks.

## 0.2.15 — 2026-09-13

- First official GitHub release: a guarded Qt 6 recovery workflow for
  selecting targets, unlocking LUKS, inspecting boot state and applying
  supported repairs, with authoritative per-target diagnostic caching (stale
  evidence on edits, writes, shell, rollback and copies) and simulation-first
  package, DKMS, initramfs, GRUB, EFI/UKI and boot-stack paths that stop on
  unknown or unsafe failures.
- Evidence-based graphical-login repair (SDDM, GDM3, LightDM, greetd, ly,
  custom systemd managers) and guarded transactional Btrfs/Snapper rollback
  with automatic restoration on critical reconciliation failure.
- Feature set and packaging: Chroot Shell, guarded bidirectional File Copy,
  persistent categorized Logs, asynchronous snapshot loading, target
  configuration editors, protected ESP/firmware handling, KDE/Freedesktop and
  AppStream metadata, the `boot-repair(1)` manual page, and UI,
  helper-contract and staged Debian-package validation tests.

## Pre-release changelog

Versions 0.2.14 and earlier were development iterations before the first
public release. The entries below preserve the complete historical notes in
one section; they are not public GitHub releases.

### 0.2.14

- Added persistent categorized repair transcripts, section separators and stale diagnostic highlighting in Logs.
- Loaded Btrfs snapshots asynchronously and kept unsupported filesystems read-only with a clear explanation.
- Added compact responsive layouts, tab navigation controls, stable scrollbar gutters and adjustable Repair splitters.
- Added temporary recovery-host resolver support for chroot networking and improved APT refresh/error handling.
- These refinements were validated during development and are included in the 0.2.15 public release.

### 0.2.13

- Extend the adaptive repair policy beyond APT: DKMS, graphical login/SDDM, initramfs, EFI/UKI, GRUB and Boot stack reconciliation now run a simulation or read-only/trial preflight before their modifying command.
- DKMS inspects registered modules and installed-kernel header/build readiness first. When a matching `linux-headers-<kernel>` package is available, Boot Bitch simulates the package correction under the same protected-removal policy, installs it only if safe, then runs `dkms autoinstall` and verifies status. A recognized missing-header failure is corrected/retried once.
- SDDM recovery preflights `sddm`, `graphical.target`, the service unit and (on TUXEDO) the desktop meta-package. Missing/reinstall package corrections are APT-simulated and safety-checked before execution; the graphical session is still never started inside the repair chroot.
- Initramfs repair trial-builds every installed kernel with `mkinitramfs` into temporary `/run/boot-repair` session output before touching `/boot`. It validates crypttab/mapper state, creates a missing initrd instead of blindly updating it, verifies the resulting archive, and can restore a recognized stale recovery-mapper compatibility alias before one retry.
- TUXEDO UKI repair validates the ESP, newest kernel/modules, matching initramfs and free ESP working space before calling the vendor builder. A missing newest-kernel initramfs is repaired first. Conventional GRUB EFI repair preflights its exact target/id/mode and retries once with `--no-nvram` only for recognized firmware-variable/NVRAM failures.
- GRUB repair first generates a complete `grub-mkconfig` candidate into temporary session output, keeps stderr separate from the candidate, syntax-checks with `grub-script-check` when available, and only then runs `update-grub`. A recognized stale mapper/canonical-path failure is corrected and retried once.
- Boot stack reconciliation composes those same adaptive component workflows in order; it no longer hides initramfs/UKI/GRUB failures behind one compound command.
- Unknown DKMS/build, initramfs, EFI/UKI or GRUB failures remain hard stops. Boot Bitch does not auto-delete kernels, snapshots, EFI entries or arbitrary configuration in response to an unrecognized error.

### 0.2.12

- Individual target diagnostics write their output directly to the persistent Results pane; no redundant modal progress/output dialog is shown for a single diagnostic.
- **Run All** retains the consolidated privileged progress/output dialog and still populates the per-diagnostic cache.
- The Individual repair tools list now mirrors every Settings-controlled Full Repair stage one-for-one: dpkg configuration, broken dependencies, APT metadata refresh, adaptive package upgrade, DKMS, SDDM, initramfs, EFI/UKI, and GRUB.
- The Full Repair column explicitly reports whether each matching stage is enabled or disabled in Settings. Validate environment remains an automatic safety preflight; Boot stack reconciliation remains a manual recovery tool.
- Individual package-maintenance tools now invoke exactly the same helper stages used by Full Repair, avoiding UI/backend drift.

### 0.2.11

- Add the Boot Bitch boot-on-drive artwork as the real application icon. The source contains a 1024px RGBA master, the Qt executable embeds a resource fallback for build-tree execution, and Debian installs Freedesktop/KDE `hicolor` PNGs at 16, 22, 24, 32, 48, 64, 128, 256, 512 and 1024 pixels.
- Change the desktop entry to `Icon=org.bootrepair.BootRepair` and use the same icon for the Qt window/header instead of the generic `drive-harddisk` application icon. Device rows continue using storage/security theme icons because those communicate device state rather than application identity.
- Replace the hard-coded `apt-get -y upgrade` repair step with an adaptive simulation-first upgrade. Boot Bitch first simulates ordinary `upgrade`; when the target distribution explicitly rejects it or packages remain pending, it evaluates `full-upgrade`, with `dist-upgrade` as the compatible fallback.
- Refuse simulated transactions that remove essential packages, protected TUXEDO/desktop/kernel/boot packages, or more than 20 packages. The selected upgrade mode and complete simulation output are written to the repair session log before the actual command runs.
- Run a non-destructive `dpkg --audit` after a successful upgrade.
- Extend staged-install and `.deb` validation to verify the packaged hicolor icons and desktop icon name.

### 0.2.10

- Keep rollback planning, diagnostics, validation, snapshot inventory/inspection and File Copy preview strictly read-only all the way through helper cleanup; they no longer attempt to append the helper session log to a read-only target `/var/log`.
- Track the exact point a helper request crosses the read-write boundary. Target-side session-log persistence is permitted only after that point and only while `/var/log` is actually mounted read-write.
- Remove GNU awk warnings from snapshot OS-name parsing by using portable quote matching in the rollback inventory/preflight code.
- Retain the hardware-validated 0.2.9 rollback plan and all 0.2.8 unlock/session, diagnostics, snapshot inventory and verified File Copy behavior.

### 0.2.9

- **Transactional Btrfs snapshot rollback is enabled.** Selecting **Roll Back to Selected** first runs a privileged read-only rollback plan. The GUI shows that plan, requires a second warning confirmation, and requires typing `ROLLBACK` exactly before any Btrfs root switch occurs.
- The source snapshot is never renamed, modified or deleted. Boot Bitch creates a **writable Btrfs snapshot copy**, preserves the existing top-level `@` as `@rollback-before-<timestamp>`, promotes the writable candidate to `@`, and sets that new `@` as the Btrfs default subvolume so the next ordinary boot no longer depends on the snapshot menu.
- Separate Btrfs subvolumes listed by the selected snapshot's `fstab` (for example `/home`, `/root`, `/var/log`, swap and snapshot storage) remain outside the root rollback and are remounted from their real target subvolumes for post-switch validation.
- Post-switch reconciliation validates `fstab`/`crypttab`, kernel-to-modules state and dpkg consistency, rebuilds all target initramfs images, rebuilds the TUXEDO UKI through `create_boot_uki_base.sh` when present, verifies the rebuilt UKI root/LUKS/Btrfs-`@` command-line binding, regenerates GRUB, and verifies that the promoted root is actually mounted from `@`.
- The TUXEDO UKI path continues to preserve the target ESP's existing firmware `BootOrder`/`BootNext` relationship and does not remove or reorder entries belonging to other physical disks.
- **Automatic root restoration:** if critical post-switch validation, initramfs, UKI or GRUB reconciliation fails, Boot Bitch unmounts the failed candidate, restores the preserved old root to `@`, restores the previous Btrfs default subvolume, and reconciles the original root's boot stack. The failed candidate is retained as `@rollback-failed-<timestamp>` for investigation rather than deleted.
- A successful rollback retains the previous root as `@rollback-before-<timestamp>` for manual recovery. The snapshot inventory and cached target diagnostics are invalidated because the active normal root changed.
- Rollback refuses a target with no normal top-level `@`, a snapshot missing Linux root metadata, or less than 1 GiB of Btrfs free working space. Read-only **Inspect Selected** and **Load Snapshots** remain available independently of rollback.

### 0.2.8

- **Committed target is now visually persistent.** Clicking rows continues to change only the inspection selection, while pressing **Select Target** marks that physical drive with a persistent `✓ SELECTED TARGET` status, a subtle full-row target tint, and a separate **Committed target:** label beside the Systems actions. The marker survives clicking/inspecting other drives and is rebuilt after device refreshes.
- The committed physical target remains the target for Repair, Diagnostics, Snapshots and File Copy until another physical drive is explicitly committed with **Select Target**. This separates transient row focus from destructive-operation intent.
- The LUKS passphrase dialog is narrower and purpose-built instead of using the oversized static text-input dialog. The secret remains password-masked and is still sent only over the privileged helper pipe.
- A cryptsetup **bad-passphrase** result is now distinguished from other unlock failures. Boot Bitch offers **Retry** and asks only for the LUKS passphrase again; the already-authorized administrator helper session remains active, so Polkit is not repeated.
- Every privileged target request continues to unmount only the temporary repair mounts it created before returning. Ending **File → Lock Administrator Session** or closing Boot Bitch then closes only LUKS mappings opened by Boot Bitch itself; pre-existing/external mappings are never closed.
- Administrator-session shutdown now allows more time for owned mount/mapper cleanup before escalating from graceful QUIT to termination. Locking the session refreshes device topology afterward so a successfully closed Boot Bitch-owned mapper immediately appears locked in Systems.

### 0.2.7

- **Fix retained administrator-session exit code 126.** The broker still copies the authenticated helper to a root-owned runtime file, but child operations are now invoked explicitly through `bash`. This works when `/run` is mounted `noexec` while retaining the protection against re-executing a user-writable source-tree helper after authorization. Diagnostics, File Copy, validation and repair therefore reuse the authorized session instead of all failing with exit code 126.
- **Snapshots are now loaded through the guarded helper, not the desktop user's mount permissions.** The Snapshots tab can enumerate Snapper-style `@.snapshots/<id>/snapshot` or `.snapshots/<id>/snapshot` trees through a temporary read-only Btrfs top-level mount. This avoids permission failures on root-owned snapshot metadata.
- **Inspect Selected** performs a second read-only helper request for the chosen snapshot and reports Btrfs metadata, Snapper type/description, `/etc/os-release`, `fstab`, `crypttab` and visible kernel/initramfs files. No snapshot/subvolume/boot state is modified.
- Snapshot rows retain the relative Btrfs path internally and show creation/type/description/status in the table. The snapshot inventory is cleared when the selected target identity changes.
- Failed **Run All** diagnostics are no longer logged as if successful results had been generated/cached.
- Existing-mapper handling remains unchanged: a pre-opened LUKS mapping is shown as **Already Unlocked** and is never closed by Boot Bitch.
- In 0.2.7, transactional Btrfs rollback was deliberately still disabled while privileged snapshot inventory/inspection was being hardware-validated.

### 0.2.6

- **Unlock state is explicit.** A locked LUKS child can be unlocked even when another mapped filesystem exists on the same physical drive; an already-open mapping now shows **Already Unlocked** instead of looking like a broken disabled Unlock button. Encrypted child rows report **LUKS unlocked — mapped Linux filesystem visible** when `lsblk` exposes their mapped child.
- New mappings use the conventional **`luks-<UUID>`** name rather than a `boot-repair-*` name. If another recovery tool already opened the same LUKS device under a different mapper name, Boot Bitch reuses it and never closes/reopens it blindly.
- A LUKS mapping created by Boot Bitch stays open while the authorized app session is active so later diagnostics/repairs can reuse it. **Lock Administrator Session** or exiting Boot Bitch closes only mappings opened by Boot Bitch; mappings that were already open before Boot Bitch attached to them are left untouched.
- Every privileged target operation now avoids propagating a foreign recovery-only mapper name into chroot mount metadata. Boot Bitch prefers an existing `luks-*` alias; otherwise it mounts through the canonical `/dev/dm-N` node, reads the target `crypttab`, and creates a **temporary `/dev/mapper/<expected>` compatibility symlink** when the installed system expects another name. The alias is removed on cleanup. This prevents `grub-probe`, `cryptsetup-initramfs`, package postinst hooks and initramfs rebuilds from failing on a stale recovery-only mapper path.
- Adds **Graphical login / SDDM** to Diagnostics. It reports the target default systemd target, `display-manager.service`, SDDM/Plasma package state, the SDDM unit file, persistent SDDM journal output, and recent graphics/NVIDIA/DRM-related target log lines.
- Adds **Restore SDDM graphical login** as an individual repair tool and opt-in Full Repair stage. It works offline: verifies SDDM is installed, sets `graphical.target` as the target default, enables SDDM, repairs `display-manager.service`, verifies both symlinks, and deliberately **does not start SDDM inside the repair chroot**.
- Adds **EFI / UKI boot state** Diagnostics. On a selected target it inventories only that target ESP, decodes a visible TUXEDO `TUX.EFI` `.uname`/`.cmdline` when `objcopy` is available, checks that the embedded kernel exists under target `/boot`, and filters firmware entries by the selected ESP PARTUUID so unrelated disks are not treated as repair targets.
- EFI repair is now **distribution-aware**. When a TUXEDO target provides `/usr/sbin/create_boot_uki_base.sh`, Boot Bitch uses that vendor builder instead of blindly running `grub-install`. Before the build it records the existing `TUXEDO UKI` entry, `BootOrder`, and `BootNext` for the selected ESP; after the builder recreates the entry it substitutes only the recreated ID back into the old order and leaves entries for other disks untouched. Conventional GRUB EFI targets retain the guarded `grub-install` path.
- Adds manual **Boot stack reconciliation** for a partial update or snapshot/root rollback mismatch. It validates mapper/crypttab, rebuilds all target initramfs images, rebuilds the TUXEDO UKI when the target supplies the official builder, verifies the embedded UKI kernel when possible, and regenerates the GRUB fallback. It does **not** remove kernels, snapshots, EFI entries, or unrelated-drive boot records.
- Host Capabilities now includes offline `systemctl`, `efibootmgr`, and `objcopy` support. The one-command dependency setup installs `efibootmgr` and `binutils` as well.
- In 0.2.6, Btrfs snapshot rollback was still disabled while the mapper/chroot and boot-stack reconciliation primitives were being validated; 0.2.9 builds the transactional rollback path on those primitives.

### 0.2.5

- The first privileged operation opens one **administrator helper session** through Polkit. Subsequent privileged actions in the same Boot Bitch window reuse that session, so selecting another target diagnostic, validating, copying files, or running a repair does not repeatedly ask for the administrator password.
- The main Qt GUI still runs as the normal desktop user. The privileged process exposes only the existing whitelisted helper commands; it is not a root shell and does not accept arbitrary commands.
- **File → Lock Administrator Session** explicitly closes the privileged helper. Closing Boot Bitch also closes it. The next privileged action then requests authorization again.
- For source-tree testing, the broker copies the authenticated helper to a root-owned mode-0700 runtime file before serving requests. This prevents a user-writable development helper from being modified and re-executed as root after the one-time authorization.
- Diagnostic results are cached **per diagnostic**, not merely in the currently visible result pane. Switching among Environment, Boot, Kernel/initramfs, GRUB, Errors, Usage, fstab, Btrfs, Mapper, LUKS and Full report preserves each result until it is explicitly re-run or invalidated.
- Cached diagnostics display their **capture date/time**. Target cache identity uses the physical repair disk plus the visible root filesystem UUID when available, so harmless `/dev/mapper/name` versus `/dev/dm-N` alias changes do not discard results.
- **Run All** uses one read-only privileged request, fills every individual diagnostic cache, and then displays the cached **Full diagnostic report**. Browsing any individual result afterward does not re-run it or re-authorize.
- A successful target write still invalidates target diagnostics. Changing to a different target/root also invalidates them. Read-only validation does not.
- An already-open mapper created by another recovery tool is intentionally treated as **already unlocked**. In that state the Unlock button is disabled because Boot Bitch must not blindly close/reopen a mapper it did not create.
- Host Capabilities row height is recalculated from the current column widths: rows collapse to one line when the text fits and expand only when text actually wraps.

### 0.2.4

- **Run All Available** now caches each repair-target diagnostic result in the GUI. Selecting Environment, Boot, Kernel/initramfs, GRUB, Errors, Usage, fstab, Btrfs, Mapper, or LUKS after Run All displays the stored result immediately instead of invoking Polkit again.
- An individual cached diagnostic is labeled **Re-run Diagnostic**; it authorizes again only when fresh target data is explicitly requested. Changing the selected target/root component or successfully modifying the target invalidates the target cache.
- Adds **EFI bootloader** as a separate repair tool and optional Full Repair stage. It is off by default in Settings so EFI writes never appear implicitly in the repair plan.
- Before EFI repair the helper validates `/boot/efi` **while the target is still read-only**, confirms it is mounted from the selected physical repair disk and is a FAT filesystem, and only then allows read-write promotion. It re-checks the same conditions immediately before writing, derives or reuses the target EFI vendor/bootloader ID, and runs target `grub-install --target=x86_64-efi --efi-directory=/boot/efi --recheck`.
- When writable UEFI efivars are available, `grub-install` may update the firmware NVRAM entry. When efivars are unavailable/read-only, Boot Bitch uses `--no-nvram`, repairs the ESP files only, and reports that firmware registration was skipped.
- The helper verifies that a GRUB/shim EFI binary exists under the resulting `/boot/efi/EFI/<bootloader-id>/` directory. An individual EFI repair also regenerates GRUB configuration afterward.
- EFI reinstall never uses `grub-install --force`; an unsafe/unsupported ESP or target layout is refused instead of being forced.
- Host capability table rows now compute their height from the **current** column widths: ordinary rows collapse to one line and only genuinely wrapped Feature/Notes content expands vertically.

### 0.2.3

- Fixes the shared safety check that previously rejected an unlocked `/dev/mapper/boot-repair-*` Btrfs root as not belonging to its selected physical disk. The helper now uses `lsblk --inverse` to trace dm-crypt/LVM-style dependency stacks to their physical disk and retains a conservative sysfs fallback. Multi-disk stacks are still refused.
- Partition, LUKS, mapper and filesystem child rows in **Systems** are selectable for inspection. **Select Target** still resolves to the parent physical disk and preferred Linux root, so detail selection cannot bypass the physical-target boundary.
- When an unlocked Linux-capable child is visible beneath LUKS, the top-level status now says **Unlocked Linux filesystem — inspect to confirm** instead of continuing to look locked.
- Repair-target Diagnostics now call the privileged helper, mount the selected target and safely resolvable `/boot`/`/boot/efi` entries **read-only**, inspect the target, then unmount on helper exit.
- Target diagnostics now report real target OS identity, root subvolume, boot contents/mounts, kernel/initramfs pairing, GRUB configuration, persistent journal errors, free-space usage, `fstab`, Btrfs subvolumes, mapper status and `crypttab`/mapper references.
- **Run All Available** uses one read-only privileged helper invocation for the entire target report, avoiding one authorization prompt per diagnostic item.
- Running-host diagnostics remain unprivileged and unchanged. The repair helper still requires a separate authorization when a later modifying repair or Host → Repair copy is started.

### 0.2.2

- Enables **Preview Changes** and **Copy and Verify** for both Host → Repair and Repair → Host.
- Uses `rsync -aHAX --numeric-ids` and never adds `--delete`; unrelated destination files remain in place.
- Smart ownership compares the source numeric UID/GID identity names across the host and repaired system. If the same numeric IDs mean different users/groups, the copied item is assigned to the destination-directory owner instead of silently preserving the wrong account.
- Explicit **Preserve source numeric UID/GID** remains available for advanced recovery work.
- Host → Repair validates target containment, rejects path traversal/symlink escapes, performs a read-only target preflight, and only then remounts the selected target filesystem read-write.
- Sensitive target paths such as `/etc`, `/boot`, `/usr`, `/root` and `/var` require the GUI's extra confirmation token before the helper will write them.
- Repair → Host keeps the repaired filesystem read-only and refuses system-critical host destinations. Normal recovery destinations under `/home`, `/mnt`, `/media`, `/run/media`, `/tmp`, or a separate non-system mount are accepted.
- After each real copy, the helper performs a second checksum/metadata rsync dry-run and SHA-256 verification of regular files.
- Target destination directories may be created safely; newly created directories inherit the nearest existing target directory's numeric owner.
- Retains the Systems-tab **Unlock** button and correct **Bidirectional file copy** capability name.
- Expands `check-dev-env.sh` to verify the runtime tools needed for unlock, mounting, verified copy and guarded target work, while `setup-dev-deps.sh` installs them in one pass on Debian/Ubuntu/TUXEDO-family development hosts.

### 0.2.1

- Adds an **Unlock** button beside **Select Target** for locked LUKS repair candidates.
- Sends the LUKS passphrase to the privileged helper only through standard input; it is not put in argv or the application/helper logs.
- Uses deterministic `boot-repair-*` mapper names and refuses collisions rather than replacing an existing mapping.
- Refreshes the storage topology after unlock so the mapped ext4/Btrfs/Linux filesystem becomes the preferred repair component and can subsequently be repaired read-write through the existing guarded helper.
- Changes File Copy from a one-way Host → Repair concept to an explicit **Host → Repair / Repair → Host** direction selector. Changing direction clears staged paths so host and repair namespaces cannot be mixed accidentally.
- Adds host destination browsing for Repair → Host and safe absolute repair-path staging for the repair side. Version 0.2.2 completes the guarded execution/verification backend.
- Renames the rsync capability to **Bidirectional file copy** to avoid the mangled one-way feature label.
- Cleans Debian package metadata by removing the redundant explicit `util-linux` dependency, adding the runtime `cryptsetup` dependency for Unlock, and emitting the extended description as one properly wrapped value.

### 0.2.0

- Adds `scripts/boot-repair-helper.sh`, a whitelisted privileged backend used through `pkexec` when the GUI is not already root.
- Repeats host-protection checks inside the privileged helper rather than trusting only GUI state.
- Rejects root components that do not resolve exclusively to the selected physical disk.
- Mounts repairs in an isolated `/run/boot-repair/session.*` tree and unmounts in reverse order on exit.
- Adds guarded individual Package, DKMS, Initramfs and GRUB actions plus the configured Full Repair sequence.
- Keeps `apt upgrade` opt-in; it runs only when the existing Settings checkbox is explicitly enabled.
- Improves unlocked-LUKS target selection by preferring a visible Linux filesystem over the still-visible crypto container.
- Adds `scripts/check-dev-env.sh` and `scripts/setup-dev-deps.sh` for one-command Debian/Ubuntu/TUXEDO development setup and validation.
- Includes the privileged helper in the staged install and `.deb` validation workflow.

### 0.1.10

- Cleans the remaining Debian package QA warnings from the 0.1.9 validation pass.
- Uses a correctly named Debian changelog entry (`boot-repair (...)`) for `changelog.gz`.
- Wraps the Debian extended package description at conventional line lengths.
- Retains the one-command Release executable + `.deb` build in `scripts/build.sh`.
- Retains `install.sh --dry-run` for installation simulation and explicit `INSTALL` confirmation for future real installation.

### 0.1.9

- Licensed under the MIT License; see `LICENSE`.
- Adds `scripts/build.sh` for one-command Release executable + `.deb` generation without installing anything.
- Debian package now installs MIT copyright/license metadata, compressed changelog and a `boot-repair(1)` man page.
- Debian package Release binary is stripped during packaging.
- Desktop entry uses a single main category to avoid duplicate-menu hints.
- Removes the unnecessary explicit dependency on Debian's Essential `util-linux` package while runtime capability checks remain in the application.
- Package description and maintainer metadata are lint-friendly.
- `test-deb.sh` suppresses the harmless `/var/log/dpkg.log` dry-run permission warning.
- `install.sh` installs the generated `.deb` only after explicit `INSTALL` confirmation and supports `--dry-run`.
- `uninstall.sh` prefers package-manager removal for a `.deb` installation and retains a CMake-manifest fallback.

### 0.1.8

- Repair, Snapshots and File Copy target summaries now prefer a single line when space allows, but wrap cleanly at narrow widths instead of competing with headings.
- Target summary styling is consistent across those workflow pages.
- Debian package directory permissions are normalized to conventional 0755 regardless of the builder's umask.
- The `.deb` build/simulation workflow from 0.1.7 is retained unchanged.

### 0.1.7 and earlier

- Removes the developer-only **Preview Unlock Dialog** control; the real LUKS dialog will return with the privileged read-only backend.
- Keeps compact page target labels to the selected physical drive; automatically resolved partition/component details remain available in tooltips and device details.
- Adds native CPack Debian packaging with automatic shared-library dependency discovery.
- Adds `scripts/package-deb.sh` to build, stage-check and create a `.deb` without installing it.
- Adds `scripts/test-deb.sh` to inspect, extract, dependency-simulate and optionally lint the `.deb` without installing it.
- Adds a dedicated **Diagnostics** tab with vertical diagnostic navigation, running-host/repair-target scope selection, selectable results, Copy Results, Save Results and Run All Available.
- Diagnostics are always visible; Settings never hides troubleshooting tools. Availability is determined only by the selected system and visible capabilities.
- Adds read-only summaries for environment, boot, kernel/initramfs, GRUB, boot-error capability, disk usage, fstab, Btrfs, mapper/LUKS and combined-report views.
- Adds concise contextual **?** help to the major workflow pages while removing redundant explanatory prose.
- Adds **Help → Using Boot Bitch** with the minimum requirement to boot from a live/recovery system or another Linux installation on a different drive.
- Snapshot controls now reflow vertically on narrow windows and the page scrolls before controls can overlap the snapshot table.
- Selected-tool status text shares the same left edge as its title/description instead of using an inset status frame.
- Host capability identity fields use consistent non-wrapping form rows and spacing.
- The protected running-host summary is more compact and keeps drive/model/size/connection/mount information on one summary line when space allows.
- The Systems target-selection disclosure was removed because contextual help now carries that explanation.
- Tab labels shorten at narrow window widths instead of exposing ambiguous tab overflow artifacts.
- Informational labels and diagnostic/table contents remain selectable/copyable.
- Existing stable scrollbar gutters, wrapped logs, dynamic candidate sizing and responsive Systems/Repair layouts remain.
- No privileged or storage-changing functionality is enabled.
