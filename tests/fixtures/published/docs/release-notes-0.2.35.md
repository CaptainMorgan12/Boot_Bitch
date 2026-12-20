# Boot Bitch 0.2.35

The changes in this release are listed below.

Released 2026-12-19.

- Kernel care: the new kernel manager lists each installed kernel (size, packages, held state and module-build availability); holds and releases run per kernel or chain-wide through the detected backend; a held kernel blocks removals and name-colliding installs, naming the reason; prior, additional and repository-latest kernels install with proven installability; superseded kernels remove with strict per-kernel matching; installs never change the explicitly selected standard boot kernel.
- Fedora and RPM systems: the guarded dnf5 backend completes the kernel and repair surface — holds match the stored name-and-version form, an install blocked by a held package name is refused with the direction to release first, the dracut initramfs rebuild detaches leftover build mounts before cleaning, input and network repairs offer driver reinstalls from installed packages, a kernel install preserves the boot default the vendor hook would flip.
- Graphical login: the display-manager walk-through defers the running session's manager so a live repair never logs the user out, suppresses its own staged transition instead of re-reporting it as a conflict, and clears every identified automatic-login configuration at each landing (a surface that cannot be safely identified is reported and left untouched) — the switch confirmation and the reboot record name the plain-login landing.
- Repairs and evidence: the interactive repairs show the collected facts above their menus, the snapshot operations complete against the live operation state, a session's own artifacts are reclaimed on every exit path including a full temporary filesystem, the storage budget preflight refuses before the first write when space is short, and the running-operation indicator always names the actual pending work.
- Fixes: the snapshot-store IO-error line becomes one explanation (exit code and post-verification decide); reboot banners clear accessibility labels on hide; home-delete remount stops making the target root writable twice; freeze-signature detection covers the target's last boot; home capability row resolves its subvolume name in the caller's shell, not a lost substitution; concurrent-Snapper refusal names the likely cause (apt snapshot hooks and timers).
- Translations and wording: the French and Arabic catalogs are re-derived, the promoted-action verbs and the build-tree and software-lock terms follow the corrected conventions across all 23 shipped catalogs, and the self-announcing honesty qualifiers are dropped from every user-facing string — the fact stands alone.

The Debian package, AppImage, Arch package, RPM, APK and Debian Etch legacy package are built from the
complete source tree and validated in their target environments. Verify
downloaded artifacts against the SHA256SUMS attached to this release. The
AppImage update metadata (boot-bitch_0.2.35_x86_64.AppImage.zsync) is attached
alongside the AppImage so Gear Lever/AppImageUpdate detect the release.

[Full source diff: v0.2.34...v0.2.35](https://github.com/CaptainMorgan12/Boot_Bitch/compare/v0.2.34...v0.2.35).
