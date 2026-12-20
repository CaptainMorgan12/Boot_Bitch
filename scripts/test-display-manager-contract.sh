#!/usr/bin/env bash
# This contract test sources the helper under test dynamically and sets the
# helper's globals directly so ShellCheck cannot track their use.
# shellcheck disable=SC1090,SC2034
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
HELPER="$ROOT_DIR/scripts/boot-bitch-helper.sh"

[[ -x "$HELPER" ]] || { echo "FAIL: helper is not executable" >&2; exit 1; }
bash -n "$HELPER"

# The persistent evidence cache (the cache-once layer) is DISABLED across
# this contract (TTL 0 = the documented kill switch): the fixtures' stubbed
# probes must fire deterministically on every call, never a served cached
# verdict.  The cache dir points at a throwaway path so a root-run contract
# never touches /var/cache either.
export BOOT_BITCH_PERSISTENT_CACHE_DIR="${TMPDIR:-/tmp}/boot-bitch-contract-pcache.$$"
export BOOT_BITCH_EVIDENCE_TTL_SECONDS=0

# The graphical-login stage must discover the configured manager and support
# common Debian-family managers without silently forcing SDDM.
grep -q '^detect_display_manager()' "$HELPER"
grep -q 'display_manager_package_for_service()' "$HELPER"
grep -q 'sddm.service).*sddm' "$HELPER"
grep -q 'gdm.service|gdm3.service).*gdm3' "$HELPER"
grep -q 'lightdm.service).*lightdm' "$HELPER"
grep -q 'greetd.service).*greetd' "$HELPER"
grep -q 'ly.service).*ly' "$HELPER"
grep -q 'Multiple display managers are installed' "$HELPER"
grep -q 'DISPLAY_MANAGER_SERVICE' "$HELPER"
grep -q 'enable "\$DISPLAY_MANAGER_SERVICE"' "$HELPER"
grep -q 'display-manager.service does not resolve to \$DISPLAY_MANAGER_LABEL' "$HELPER"

# Diagnostic evidence must include all supported manager names and graphics
# journal signals, while repair remains offline and never starts a GUI.
grep -q 'Installed display managers and units' "$HELPER"
grep -q 'Recent .*display-manager boot evidence' "$HELPER"
grep -q 'sddm|gdm|lightdm|greetd' "$HELPER"
grep -q 'msg_log dm-enable-offline' "$HELPER"
grep -q '^trial_display_manager_headless()' "$HELPER"
grep -q 'systemd-analyze --root=' "$HELPER"
grep -q 'msg_log dm-systemd-verify-pass' "$HELPER"

# Fedora/RPM display path: the same offline systemd flow with GDM (Fedora
# naming), rpm-aware installed-state queries and /etc/gdm/custom.conf.
grep -q '^target_rpm_package_installed()' "$HELPER"
grep -q 'gdm.service|gdm) printf' "$HELPER"
grep -q 'gdm3.service|gdm3) printf' "$HELPER"
grep -q 'known_services=(sddm.service gdm.service gdm3.service' "$HELPER"
grep -q '/etc/gdm/custom.conf' "$HELPER"
grep -q 'No supported package query backend is available' "$HELPER"

# The helper's stdout is a machine-readable contract consumed by the GUI and the
# contract tests, so it must pin a deterministic C locale before its first
# external command: every spawned tool (systemctl, dpkg, apt-get, grub-probe,
# ...) has to emit stable English regardless of the user's locale, otherwise the
# display-manager is-enabled grep and the grub-probe error greps would stop
# matching on a non-English system.  Assert the export sits in the top section
# of the helper (before the first function definition), and that the regenerated
# legacy helper carries the same pin near its top.
helper_top="$(sed -n '1,/^[A-Za-z_][A-Za-z0-9_]*()[[:space:]]*$/p' "$HELPER")"
grep -Fxq 'export LC_ALL=C' <<<"$helper_top" \
    || { echo 'FAIL: helper does not export LC_ALL=C before its first external command' >&2; exit 1; }
grep -Fxq 'export LANG=C' <<<"$helper_top" \
    || { echo 'FAIL: helper does not export LANG=C before its first external command' >&2; exit 1; }

LEGACY_HELPER="$ROOT_DIR/legacy/boot-bitch-helper.sh"
[[ -f "$LEGACY_HELPER" ]] || { echo 'FAIL: legacy helper is missing' >&2; exit 1; }
legacy_top="$(sed -n '1,/^# =/p' "$LEGACY_HELPER")"
grep -Fxq 'export LC_ALL=C' <<<"$legacy_top" \
    || { echo 'FAIL: legacy helper does not export LC_ALL=C near its top' >&2; exit 1; }
grep -Fxq 'export LANG=C' <<<"$legacy_top" \
    || { echo 'FAIL: legacy helper does not export LANG=C near its top' >&2; exit 1; }

# GDM is discovered from the installed unit when display-manager.service is
# missing (the Fedora default layout), labelled GDM, and its rpm package name
# resolves without dpkg evidence.
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    gdm_root="$(mktemp -d)"
    trap 'rm -rf -- "$gdm_root"' EXIT
    mkdir -p "$gdm_root/usr/lib/systemd/system" "$gdm_root/etc/systemd/system" "$gdm_root/usr/bin"
    : > "$gdm_root/usr/lib/systemd/system/gdm.service"
    : > "$gdm_root/usr/lib/systemd/system/graphical.target"
    TARGET_ROOT="$gdm_root"
    TARGET_OS_ID=fedora
    TARGET_DISTRO_FAMILY=fedora
    RUNNING_HOST_MODE=0
    target_package_installed() { [[ "$1" == "gdm" ]]; }
    detect_display_manager
    [[ "$DISPLAY_MANAGER_SERVICE" == gdm.service ]] \
        || { echo "FAIL: GDM was not detected from the installed unit: $DISPLAY_MANAGER_SERVICE" >&2; exit 1; }
    [[ "$DISPLAY_MANAGER_LABEL" == GDM ]] \
        || { echo "FAIL: Fedora GDM label is wrong: $DISPLAY_MANAGER_LABEL" >&2; exit 1; }
    [[ "$DISPLAY_MANAGER_PACKAGE" == gdm ]] \
        || { echo "FAIL: Fedora GDM package name is wrong: $DISPLAY_MANAGER_PACKAGE" >&2; exit 1; }
    [[ "$DISPLAY_MANAGER_UNIT_REL" == /usr/lib/systemd/system/gdm.service ]] \
        || { echo "FAIL: Fedora GDM unit path is wrong: $DISPLAY_MANAGER_UNIT_REL" >&2; exit 1; }
    [[ "$(display_manager_label_for_service gdm3.service)" == GDM3 ]] \
        || { echo 'FAIL: Debian gdm3 must stay GDM3' >&2; exit 1; }
)

# The rpm package-state branch answers installed queries without dpkg, and
# package_query_available accepts an rpm-only target.  Round 17: the query
# consults the once-per-run package list (evidence_package_list rpm), so the
# stub feeds the cached-list shape (<name>@<version>) and a changed package
# database is modelled with evidence_cache_invalidate (the same hook a
# changed-status repair uses).
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    rpm_dm_root="$(mktemp -d)"
    trap 'rm -rf -- "$rpm_dm_root"' EXIT
    mkdir -p "$rpm_dm_root/usr/bin" "$rpm_dm_root/var/lib/rpm"
    : > "$rpm_dm_root/usr/bin/rpm"; chmod +x "$rpm_dm_root/usr/bin/rpm"
    # Round 71: rpm backend detection requires a NON-EMPTY rpm package database
    # (the fixture's stubbed `rpm -qa` provides the package records).
    printf 'sqlite' > "$rpm_dm_root/var/lib/rpm/rpmdb.sqlite"
    TARGET_ROOT="$rpm_dm_root"
    TARGET_OS_ID=fedora
    TARGET_DISTRO_FAMILY=fedora
    RUNNING_HOST_MODE=0
    package_query_available \
        || { echo 'FAIL: an rpm-only target has no package query backend' >&2; exit 1; }
    run_selected_chroot() { printf 'gdm@47.3-1.fc44\n'; return 0; }
    target_package_installed gdm \
        || { echo 'FAIL: rpm-installed gdm was not recognized' >&2; exit 1; }
    evidence_cache_invalidate
    run_selected_chroot() { printf 'something-else@9\n'; return 0; }
    if target_package_installed gdm; then
        echo 'FAIL: a different rpm package satisfied the gdm query' >&2
        exit 1
    fi
    [[ "$(display_manager_package_for_service gdm.service)" == gdm ]] \
        || { echo 'FAIL: Fedora GDM package mapping is wrong' >&2; exit 1; }
)

# OpenRC/Alpine diagnostics must never claim systemd graphical.target or
# display-manager.service: the configured manager is the init service that
# provides display-manager and is enabled in a runlevel.
grep -q '^diagnostic_display_openrc()' "$HELPER"
grep -q '^alpine_display_manager_services()' "$HELPER"
grep -q '^alpine_service_enabled_runlevels()' "$HELPER"
grep -q '^alpine_package_state()' "$HELPER"
dm_services_body="$(sed -n '/^alpine_display_manager_services()/,/^}/p' "$HELPER")"
grep -q 'provide' <<<"$dm_services_body" \
    || { echo 'FAIL: Alpine display-manager discovery does not read OpenRC provide lines' >&2; exit 1; }
grep -q 'display-manager' <<<"$dm_services_body" \
    || { echo 'FAIL: Alpine display-manager discovery does not look for display-manager' >&2; exit 1; }
grep -q 'OpenRC service manager:' "$HELPER"
grep -q 'No OpenRC service provides display-manager' "$HELPER"
grep -q 'non_journald_log_source_label' "$HELPER"
grep -q '^syslog_non_user_filter()' "$HELPER"

# diagnostic_display dispatches to the OpenRC branch before any systemd probe.
display_body="$(sed -n '/^diagnostic_display()/,/^}/p' "$HELPER")"
grep -q 'diagnostic_display_openrc' <<<"$display_body" \
    || { echo 'FAIL: diagnostic_display does not dispatch to the OpenRC branch' >&2; exit 1; }
openrc_body="$(sed -n '/^diagnostic_display_openrc()/,/^}/p' "$HELPER")"
[[ -n "$openrc_body" ]] || { echo 'FAIL: diagnostic_display_openrc is missing' >&2; exit 1; }
for forbidden in 'display-manager.service is not enabled' 'Unable to determine default target' \
    'dpkg-query is not available' 'Systemd default target' 'graphical.target'; do
    if grep -Fq "$forbidden" <<<"$openrc_body"; then
        echo "FAIL: OpenRC display diagnostics claim systemd state: $forbidden" >&2
        exit 1
    fi
done

# ---------------------------------------------------------------------------
# Alpine/OpenRC display-manager repair contract: the repair path detects the
# service that provides display-manager, validates its apk package and init
# script offline, restores only the default-runlevel symlink and never runs
# systemctl or starts the graphical session.
# ---------------------------------------------------------------------------
grep -q '^detect_alpine_display_manager()' "$HELPER"
grep -q '^alpine_display_manager_command_path()' "$HELPER"
grep -q '^preflight_alpine_display_manager()' "$HELPER"
grep -q '^adaptive_alpine_display_manager_repair()' "$HELPER"
grep -q '^target_apk_package_installed()' "$HELPER"
grep -q 'Multiple OpenRC services provide display-manager' "$HELPER"
grep -q 'sh -n' "$HELPER"
grep -q 'rc-service -e' "$HELPER"
grep -q 'msg_log dm-openrc-restore-link' "$HELPER"
grep -q 'reason openrc-runlevel-enabled' "$HELPER"

# adaptive_display_manager_repair dispatches to the OpenRC branch before the
# systemd preflight/restore functions.
adaptive_display_body="$(sed -n '/^adaptive_display_manager_repair()/,/^}/p' "$HELPER")"
grep -q 'adaptive_alpine_display_manager_repair' <<<"$adaptive_display_body" \
    || { echo 'FAIL: adaptive_display_manager_repair does not dispatch to the OpenRC branch' >&2; exit 1; }
openrc_repair_body="$(sed -n '/^adaptive_alpine_display_manager_repair()/,/^}/p' "$HELPER")"
[[ -n "$openrc_repair_body" ]] || { echo 'FAIL: adaptive_alpine_display_manager_repair is missing' >&2; exit 1; }
for forbidden in 'systemctl' 'restore_display_manager' 'graphical.target' 'display-manager.service' 'rc-service .* start'; do
    if grep -Eq "$forbidden" <<<"$openrc_repair_body"; then
        echo "FAIL: OpenRC display-manager repair claims systemd or starts the GUI: $forbidden" >&2
        exit 1
    fi
done
grep -q 'ln -sfn "/etc/init.d/\$DISPLAY_MANAGER_SERVICE"' <<<"$openrc_repair_body" \
    || { echo 'FAIL: OpenRC repair does not restore the runlevel symlink' >&2; exit 1; }

# Behaviour with stubbed preflight/chroot runners: an already-correct runlevel
# link is unchanged, a missing link is restored and reports changed, and an
# ambiguous provide display-manager set fails closed.
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    dm_root="$(mktemp -d)"
    trap 'rm -rf -- "$dm_root"' EXIT
    SESSION_LOG="$dm_root/session.log"
    SESSION_DIR="$dm_root/session"
    mkdir -p "$SESSION_DIR" "$dm_root/etc/init.d" "$dm_root/etc/runlevels/default" \
        "$dm_root/usr/bin" "$dm_root/lib/apk/db"
    : > "$SESSION_LOG"
    printf '#!/sbin/openrc-run\nprovide display-manager\ncommand=/usr/bin/lightdm\n' > "$dm_root/etc/init.d/lightdm"
    chmod +x "$dm_root/etc/init.d/lightdm"
    : > "$dm_root/usr/bin/lightdm"; chmod +x "$dm_root/usr/bin/lightdm"
    printf 'P:lightdm\n\n' > "$dm_root/lib/apk/db/installed"
    TARGET_ROOT="$dm_root"
    TARGET_DISTRO_FAMILY=alpine
    RUNNING_HOST_MODE=0
    run_chroot_try() { CHROOT_TRY_RC=0; CHROOT_TRY_OUTPUT=''; }
    ln -sfn /etc/init.d/lightdm "$dm_root/etc/runlevels/default/lightdm"
    dm_out="$(adaptive_alpine_display_manager_repair)"
    grep -Fqx 'Repair change status display: unchanged|reason:openrc-runlevel-enabled|param:lightdm' <<<"$dm_out" \
        || { echo 'FAIL: OpenRC unchanged status is wrong' >&2; printf '%s\n' "$dm_out" >&2; exit 1; }
    rm -f "$dm_root/etc/runlevels/default/lightdm"
    dm_out="$(adaptive_alpine_display_manager_repair)"
    grep -Fqx 'Repair change status display: changed' <<<"$dm_out" \
        || { echo 'FAIL: OpenRC changed status is wrong' >&2; printf '%s\n' "$dm_out" >&2; exit 1; }
    [[ "$(readlink "$dm_root/etc/runlevels/default/lightdm")" == /etc/init.d/lightdm ]] \
        || { echo 'FAIL: OpenRC runlevel link was not restored' >&2; exit 1; }
    printf '#!/sbin/openrc-run\nprovide display-manager\n' > "$dm_root/etc/init.d/sddm"
    chmod +x "$dm_root/etc/init.d/sddm"
    if dm_out="$(adaptive_alpine_display_manager_repair 2>&1)"; then
        echo 'FAIL: ambiguous OpenRC display-manager set was accepted' >&2
        exit 1
    fi
    grep -Fq 'Multiple OpenRC services provide display-manager' <<<"$dm_out" \
        || { echo 'FAIL: ambiguous OpenRC reason is missing' >&2; exit 1; }
)

# Static regression guard: Ubuntu gdm3.service has `[Install] Alias=display-manager.service`
# (no WantedBy), so `systemctl is-enabled gdm3` returns "alias", not "enabled".
# The systemd restore/already-correct checks must accept every valid enabled
# state (enabled, enabled-runtime, alias, indirect), not just "enabled".
grep -Eq "grep -Exq 'enabled\|enabled-runtime\|alias\|indirect'" "$HELPER" \
    || { echo 'FAIL: systemd display-manager is-enabled check no longer accepts the alias/indirect enabled states' >&2; exit 1; }

# ---------------------------------------------------------------------------
# greetd landing contract (rounds 58/78/83b): the landing brings the wlgreet
# GRAPHICAL greeter AND the post-login desktop-session command, every landing
# failure routes through the component-level refusal (the distinguished exit
# code + the truthful unchanged status — never a stage ERROR), and the
# round-83b write-verify trap (the Debian-family config.toml whose
# [default_session] is the LAST section) is pinned.
# ---------------------------------------------------------------------------
grep -q 'DM_LANDING_REFUSAL_RC=42' "$HELPER" \
    || { echo 'FAIL: greetd landing refusal code is missing' >&2; exit 1; }
grep -q 'display_manager_greetd_write_session_command' "$HELPER" \
    || { echo 'FAIL: greetd session-command write is missing' >&2; exit 1; }
grep -q 'display_manager_greetd_session_shell' "$HELPER" \
    || { echo 'FAIL: greetd session-shell detection is missing' >&2; exit 1; }
grep -q 'reason greetd-no-session-shell' "$HELPER" \
    || { echo 'FAIL: greetd-no-session-shell refusal is missing' >&2; exit 1; }
grep -q 'reason greetd-config-missing' "$HELPER" \
    || { echo 'FAIL: greetd-config-missing refusal is missing' >&2; exit 1; }
grep -q 'reason greetd-config-write-failed' "$HELPER" \
    || { echo 'FAIL: greetd-config-write-failed refusal is missing' >&2; exit 1; }
grep -q 'reason greetd-config-write-verify-failed' "$HELPER" \
    || { echo 'FAIL: greetd-config-write-verify-failed refusal is missing' >&2; exit 1; }
grep -q 'reason greetd-gnome-wayland-unsupported' "$HELPER" \
    || { echo 'FAIL: greetd-gnome-wayland-unsupported refusal is missing (the round-83c GNOME class)' >&2; exit 1; }
grep -q '^greetd_greeter_is_bare_wlgreet()' "$HELPER" \
    || { echo 'FAIL: the bare-non-compositor greeter residue detector is missing (the round-83c heal)' >&2; exit 1; }
grep -q '^display_manager_greetd_shell_is_gnome_wayland()' "$HELPER" \
    || { echo 'FAIL: the GNOME-Wayland session classifier is missing (the round-83c honest handling)' >&2; exit 1; }
grep -q '^display_manager_services_same_manager()' "$HELPER" \
    || { echo 'FAIL: the §15.6 alias-pair comparison helper is missing (the round-83c purge deferral)' >&2; exit 1; }
grep -q 'grep -Eq .*AutomaticLoginEnable' "$HELPER" \
    || { echo 'FAIL: the GDM autologin disable probe is missing' >&2; exit 1; }
grep -q '/etc/gdm3/custom.conf' "$HELPER" \
    || { echo 'FAIL: the Ubuntu /etc/gdm3/custom.conf autologin path is not probed (the round-83c finding 2)' >&2; exit 1; }
grep -q 'switch_rc == DM_LANDING_REFUSAL_RC' "$HELPER" \
    || { echo 'FAIL: the walk-through no longer re-displays the menu on a greetd-landing refusal' >&2; exit 1; }
write_config_body="$(sed -n '/^display_manager_greetd_write_config()/,/^}/p' "$HELPER")"
if grep -q '[[:space:]]fail ' <<<"$write_config_body"; then
    echo 'FAIL: greetd config write still hard-fails (the round-83b stage-ERROR class)' >&2
    exit 1
fi
if grep -q 'command = "wlgreet"' <<<"$write_config_body"; then
    echo 'FAIL: the greetd write still carries the bare-wlgreet tail-flush shape (the write-verify trap)' >&2
    exit 1
fi

# The DM-landing generalization: the per-DM landing dispatch, the LightDM
# greeter machinery, the standard-DM presence checks and the ly template
# confirmation must all exist.
grep -q '^display_manager_landing_preflight()' "$HELPER" \
    || { echo 'FAIL: the per-DM landing preflight dispatch is missing' >&2; exit 1; }
grep -q '^display_manager_landing()' "$HELPER" \
    || { echo 'FAIL: the per-DM landing dispatch is missing' >&2; exit 1; }
grep -q '^lightdm_configured_greeter()' "$HELPER" \
    || { echo 'FAIL: the LightDM greeter probe is missing' >&2; exit 1; }
grep -q '^display_manager_lightdm_landing()' "$HELPER" \
    || { echo 'FAIL: the LightDM landing is missing' >&2; exit 1; }
grep -q '^display_manager_lightdm_write_greeter()' "$HELPER" \
    || { echo 'FAIL: the LightDM greeter-session write is missing' >&2; exit 1; }
grep -q 'greeter-session=' "$HELPER" \
    || { echo 'FAIL: the LightDM greeter-session configuration is missing' >&2; exit 1; }
grep -q 'reason lightdm-greeter-not-installable' "$HELPER" \
    || { echo 'FAIL: the lightdm-greeter-not-installable refusal is missing' >&2; exit 1; }
grep -q '^display_manager_standard_greeter_payload()' "$HELPER" \
    || { echo 'FAIL: the standard-DM greeter presence probe is missing' >&2; exit 1; }
grep -q '^display_manager_template_landing_confirm()' "$HELPER" \
    || { echo 'FAIL: the ly template landing confirmation is missing' >&2; exit 1; }
grep -q '^display_manager_dm_greeter_note()' "$HELPER" \
    || { echo 'FAIL: the per-DM greeter-note dispatch is missing' >&2; exit 1; }

# The install-candidate surface + the isolated foreign-package machinery:
# the shared single entry point, the suite-named candidate states and
# labels, the apply-time re-verification, and the MANUAL-ONLY install arm
# (the automated dispatch paths must never reach it).
grep -q '^isolated_apt_suite_flow()' "$HELPER" \
    || { echo 'FAIL: the shared isolated foreign-package entry point is missing' >&2; exit 1; }
grep -q '^display_manager_isolated_suite_verdict()' "$HELPER" \
    || { echo 'FAIL: the isolated Debian-suite availability ladder is missing' >&2; exit 1; }
grep -q '^display_manager_availability_install_state()' "$HELPER" \
    || { echo 'FAIL: the candidate install-state classifier is missing' >&2; exit 1; }
grep -q '^display_manager_install_candidate_preflight()' "$HELPER" \
    || { echo 'FAIL: the install-candidate apply-time re-verification is missing' >&2; exit 1; }
grep -q 'installable-trixie' "$HELPER" \
    || { echo 'FAIL: the trixie suite-named candidate state is missing' >&2; exit 1; }
grep -q 'installable-sid' "$HELPER" \
    || { echo 'FAIL: the sid suite-named candidate state is missing' >&2; exit 1; }
# Round 20 (the honesty): the suite candidate label derives from ONE build
# fact (isolated_apt_suite_install_shipped) — the install promise appears
# only for a build that ships the install arm; the honest label names the
# build fact otherwise.
grep -q '^isolated_apt_suite_install_shipped()' "$HELPER" \
    || { echo 'FAIL: the isolated-install arm build fact is missing' >&2; exit 1; }
grep -Fq ' — isolated install)' "$HELPER" \
    || { echo 'FAIL: the suite-named candidate label is missing' >&2; exit 1; }
grep -Fq '(isolated install not available in this build)' "$HELPER" \
    || { echo 'FAIL: the honest unshipped-arm candidate label is missing' >&2; exit 1; }
grep -Fq '(install from repositories)' "$HELPER" \
    || { echo 'FAIL: the install-from-repositories candidate label is missing' >&2; exit 1; }
grep -Fq 'repository availability is re-verified before any change' "$HELPER" \
    || { echo 'FAIL: the CONFIRM no longer names the apply-time availability re-verification' >&2; exit 1; }
grep -Fq 'the suite is scanned in a scratch directory, never added to this system' "$HELPER" \
    || { echo 'FAIL: the suite CONFIRM no longer names the isolated-install nature' >&2; exit 1; }
grep -q 'reason dm-install-candidate-unavailable' "$HELPER" \
    || { echo 'FAIL: the install-candidate refusal reason is missing' >&2; exit 1; }
grep -q 'reason dm-isolated-dep-conflict' "$HELPER" \
    || { echo 'FAIL: the isolated dependency-conflict refusal reason is missing' >&2; exit 1; }
grep -q 'reason dm-isolated-install-unavailable' "$HELPER" \
    || { echo 'FAIL: the isolated-install follow-up refusal reason is missing' >&2; exit 1; }
# Round 20 (the real-network scan fix): the chroot-relative path guard (the
# TARGET_ROOT="/" leading-slash class) + the concrete-reason contract (the
# scan failure names what it hit — the fetch error, the missing index —
# never a bare exit code).
grep -q '^isolated_apt_chroot_path()' "$HELPER" \
    || { echo 'FAIL: the isolated-scan chroot-path guard is missing' >&2; exit 1; }
grep -Fq 'scan wrote no package index' "$HELPER" \
    || { echo 'FAIL: the isolated-scan honest-index guard is missing' >&2; exit 1; }
grep -Fq 'Failed to fetch ' "$HELPER" \
    || { echo 'FAIL: the isolated-scan concrete-reason extraction is missing' >&2; exit 1; }
# The MANUAL-ONLY contract: the install arm's mode=install is reachable ONLY
# from the interactive walk-through path — the flow itself guards the
# session flag and the single legal call site is the switch's
# install-candidate preflight (the walk-through's own apply).
manual_only_body="$(sed -n '/^display_manager_install_candidate_preflight()/,/^}/p' "$HELPER")"
grep -Fq 'isolated_apt_suite_flow install' <<<"$manual_only_body" \
    || { echo 'FAIL: the install-candidate preflight lost the install-arm reach' >&2; exit 1; }
if grep -Eq '^run_repair|^adaptive_|^repair_boot_stack' "$HELPER" >/dev/null; then
    flow_sites="$(grep -vE '^[[:space:]]*#' "$HELPER" | grep -cF 'isolated_apt_suite_flow install')"
    [[ "$flow_sites" == 1 ]] \
        || { echo "FAIL: the install arm has $flow_sites call sites — the MANUAL-ONLY contract requires exactly one" >&2; exit 1; }
fi
grep -q 'plan-refused-manual-only' "$HELPER" \
    || { echo 'FAIL: the install arm lost the manual-only guard' >&2; exit 1; }
grep -q 'apt_config_fingerprint' "$HELPER" \
    || { echo 'FAIL: the apt-configuration fingerprint (the discriminating check) is missing' >&2; exit 1; }
grep -q 'TEMP_TARGET_PATHS+=("\$scratch")' "$HELPER" \
    || { echo 'FAIL: the isolated scratch is not registered for the EXIT-trap sweep' >&2; exit 1; }
# The landing-verify ordering: the ly template-instance confirmation and the
# standard-greeter presence checks verify the POST-DANCE state — the switch
# must call display_manager_landing_verify AFTER the enable/repoint dance
# (the X11 registry reconcile marks its end), never before the instance the
# dance enables exists (the pre-dance slot would fail every ly switch).
switch_body="$(sed -n '/^display_manager_switch()/,/^}/p' "$HELPER")"
x11_ln="$(grep -n 'display_manager_x11_registry_reconcile "\$unit" "\$to_label"' <<<"$switch_body" | head -n1 | cut -d: -f1)"
verify_ln="$(grep -n 'display_manager_landing_verify "\$to_service"' <<<"$switch_body" | head -n1 | cut -d: -f1)"
[[ -n "$x11_ln" && -n "$verify_ln" && "$verify_ln" -gt "$x11_ln" ]] \
    || { echo 'FAIL: the switch runs the landing verification before the enable/repoint dance' >&2; exit 1; }

# The round-83b landing shape: the stock agreety greeter + the
# [default_session]-LAST config.toml (the Debian-family trap shape) + the
# stock `command = "sway"` wlgreet.toml (the black-session shape) →
# the landing writes the wlgreet compositor greeter AND the detected desktop
# session command (a NON-GNOME desktop session — the GNOME-Wayland class is
# the round-83c refusal, drilled separately), rc 0, both verifies pass.
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    gd_root="$(mktemp -d)"
    trap 'rm -rf -- "$gd_root"' EXIT
    SESSION_LOG="$gd_root/session.log"; : > "$SESSION_LOG"
    SESSION_DIR="$gd_root/session"; mkdir -p "$SESSION_DIR"
    mkdir -p "$gd_root/etc/greetd" "$gd_root/usr/share/wayland-sessions" "$gd_root/usr/bin"
    printf '[terminal]\nvt = 1\n\n[default_session]\ncommand = "agreety --cmd /bin/sh"\nuser = "greeter"\n' \
        > "$gd_root/etc/greetd/config.toml"
    printf 'command = "sway"\noutputMode = "all"\nscale = 1\n' \
        > "$gd_root/etc/greetd/wlgreet.toml"
    printf '[Desktop Entry]\nName=Plasma\nExec=/usr/bin/startplasma-wayland\n' \
        > "$gd_root/usr/share/wayland-sessions/plasma.desktop"
    printf '#!/bin/sh\n' > "$gd_root/usr/bin/startplasma-wayland"; chmod +x "$gd_root/usr/bin/startplasma-wayland"
    TARGET_ROOT="$gd_root"
    TARGET_OS_ID=ubuntu
    TARGET_DISTRO_FAMILY=debian
    RUNNING_HOST_MODE=0
    INSTALLED_DESKTOP_PROBED=1
    INSTALLED_DESKTOP_FACT="kde-plasma-desktop (installed desktop metapackage)"
    target_package_installed() { [[ "$1" == wlgreet ]]; }
    display_manager_repo_availability() { printf 'available\n'; }
    display_manager_greetd_landing
    grep -Fq 'command = "sway --config /etc/greetd/sway-config"' "$gd_root/etc/greetd/config.toml" \
        || { echo 'FAIL: the [default_session]-last config.toml did not receive the wlgreet compositor command' >&2; exit 1; }
    grep -Fq 'command = "wlgreet"' "$gd_root/etc/greetd/config.toml" \
        && { echo 'FAIL: the bare-wlgreet tail-flush shape landed in the config' >&2; exit 1; }
    grep -Fq 'command = "/usr/bin/startplasma-wayland"' "$gd_root/etc/greetd/wlgreet.toml" \
        || { echo 'FAIL: the stock wlgreet.toml command was not rewritten to the detected desktop session' >&2; exit 1; }
)

# The Ubuntu live shape: the greeter is ALREADY configured (the compositor
# command) — the landing still rewrites the stock `command = "sway"`
# wlgreet.toml to the detected shell and leaves the greeter config untouched.
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    gd_root="$(mktemp -d)"
    trap 'rm -rf -- "$gd_root"' EXIT
    SESSION_LOG="$gd_root/session.log"; : > "$SESSION_LOG"
    SESSION_DIR="$gd_root/session"; mkdir -p "$SESSION_DIR"
    mkdir -p "$gd_root/etc/greetd" "$gd_root/usr/share/wayland-sessions" "$gd_root/usr/bin"
    printf '[terminal]\nvt = 7\n\n[default_session]\ncommand = "sway --config /etc/greetd/sway-config"\nuser = "_greetd"\n' \
        > "$gd_root/etc/greetd/config.toml"
    printf 'command = "sway"\n' > "$gd_root/etc/greetd/wlgreet.toml"
    printf '[Desktop Entry]\nName=Plasma\nExec=/usr/bin/startplasma-wayland\n' \
        > "$gd_root/usr/share/wayland-sessions/plasma.desktop"
    printf '#!/bin/sh\n' > "$gd_root/usr/bin/startplasma-wayland"; chmod +x "$gd_root/usr/bin/startplasma-wayland"
    TARGET_ROOT="$gd_root"
    TARGET_OS_ID=ubuntu
    TARGET_DISTRO_FAMILY=debian
    RUNNING_HOST_MODE=0
    INSTALLED_DESKTOP_PROBED=1
    INSTALLED_DESKTOP_FACT="kde-plasma-desktop (installed desktop metapackage)"
    target_package_installed() { [[ "$1" == wlgreet ]]; }
    display_manager_repo_availability() { printf 'available\n'; }
    before_config="$(sha256sum "$gd_root/etc/greetd/config.toml" | awk '{print $1}')"
    display_manager_greetd_landing
    after_config="$(sha256sum "$gd_root/etc/greetd/config.toml" | awk '{print $1}')"
    [[ "$before_config" == "$after_config" ]] \
        || { echo 'FAIL: the already-configured greeter config was rewritten' >&2; exit 1; }
    grep -Fq 'command = "/usr/bin/startplasma-wayland"' "$gd_root/etc/greetd/wlgreet.toml" \
        || { echo 'FAIL: the already-configured-greeter landing skipped the session-command write' >&2; exit 1; }
)

# The no-session-shell refusal: no session entries AND no resolvable existing
# command → the preflight AND the landing both refuse with the distinguished
# code and the truthful unchanged status (never a stage ERROR).
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    gd_root="$(mktemp -d)"
    trap 'rm -rf -- "$gd_root"' EXIT
    SESSION_LOG="$gd_root/session.log"; : > "$SESSION_LOG"
    SESSION_DIR="$gd_root/session"; mkdir -p "$SESSION_DIR"
    mkdir -p "$gd_root/etc/greetd"
    printf '[default_session]\ncommand = "sway --config /etc/greetd/sway-config"\nuser = "_greetd"\n' \
        > "$gd_root/etc/greetd/config.toml"
    TARGET_ROOT="$gd_root"
    RUNNING_HOST_MODE=0
    INSTALLED_DESKTOP_PROBED=1
    INSTALLED_DESKTOP_FACT=""
    target_package_installed() { [[ "$1" == wlgreet ]]; }
    display_manager_repo_availability() { printf 'available\n'; }
    repair_change_status() { printf 'Repair change status %s: %s\n' "$1" "$2"; }
    rc=0
    display_manager_greetd_landing_preflight || rc=$?
    [[ "$rc" == "$DM_LANDING_REFUSAL_RC" ]] \
        || { echo 'FAIL: the no-session-shell preflight did not refuse (rc='"$rc"')' >&2; exit 1; }
    [[ "${DISPLAY_MANAGER_LANDING_REFUSAL_REASON:-}" == greetd-no-session-shell ]] \
        || { echo 'FAIL: the no-session-shell refusal reason is missing' >&2; exit 1; }
    rc=0
    display_manager_greetd_landing || rc=$?
    [[ "$rc" == "$DM_LANDING_REFUSAL_RC" ]] \
        || { echo 'FAIL: the no-session-shell landing did not refuse (rc='"$rc"')' >&2; exit 1; }
    emit_out="$(display_manager_landing_emit_refusal_status)"
    grep -Fqx 'Repair change status display: unchanged|reason:greetd-no-session-shell' <<<"$emit_out" \
        || { echo 'FAIL: the no-session-shell refusal status line is wrong' >&2; printf '%s\n' "$emit_out" >&2; exit 1; }
)

# The custom-command keep: no session entries, but the existing wlgreet
# command resolves inside the scope → the landing keeps it (rc 0).
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    gd_root="$(mktemp -d)"
    trap 'rm -rf -- "$gd_root"' EXIT
    SESSION_LOG="$gd_root/session.log"; : > "$SESSION_LOG"
    SESSION_DIR="$gd_root/session"; mkdir -p "$SESSION_DIR"
    mkdir -p "$gd_root/etc/greetd" "$gd_root/usr/local/bin"
    printf '[default_session]\ncommand = "sway --config /etc/greetd/sway-config"\nuser = "_greetd"\n' \
        > "$gd_root/etc/greetd/config.toml"
    printf 'command = "/usr/local/bin/myshell"\n' > "$gd_root/etc/greetd/wlgreet.toml"
    printf '#!/bin/sh\n' > "$gd_root/usr/local/bin/myshell"; chmod +x "$gd_root/usr/local/bin/myshell"
    TARGET_ROOT="$gd_root"
    RUNNING_HOST_MODE=0
    INSTALLED_DESKTOP_PROBED=1
    INSTALLED_DESKTOP_FACT=""
    target_package_installed() { [[ "$1" == wlgreet ]]; }
    display_manager_repo_availability() { printf 'available\n'; }
    rc=0
    display_manager_greetd_landing || rc=$?
    [[ "$rc" == 0 ]] \
        || { echo 'FAIL: the resolvable custom post-login command was not kept (rc='"$rc"')' >&2; exit 1; }
    grep -Fq 'command = "/usr/local/bin/myshell"' "$gd_root/etc/greetd/wlgreet.toml" \
        || { echo 'FAIL: the custom post-login command was rewritten' >&2; exit 1; }
)

# The missing-config refusal: no /etc/greetd/config.toml → the landing
# refuses with the config-missing reason + the truthful status (never a stage
# ERROR).
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    gd_root="$(mktemp -d)"
    trap 'rm -rf -- "$gd_root"' EXIT
    SESSION_LOG="$gd_root/session.log"; : > "$SESSION_LOG"
    SESSION_DIR="$gd_root/session"; mkdir -p "$SESSION_DIR"
    mkdir -p "$gd_root/etc/greetd" "$gd_root/usr/share/wayland-sessions" "$gd_root/usr/bin"
    printf 'command = "sway"\n' > "$gd_root/etc/greetd/wlgreet.toml"
    printf '[Desktop Entry]\nName=Ubuntu\nExec=/usr/bin/gnome-session --session=ubuntu\n' \
        > "$gd_root/usr/share/wayland-sessions/ubuntu.desktop"
    printf '#!/bin/sh\n' > "$gd_root/usr/bin/gnome-session"; chmod +x "$gd_root/usr/bin/gnome-session"
    TARGET_ROOT="$gd_root"
    RUNNING_HOST_MODE=0
    INSTALLED_DESKTOP_PROBED=1
    INSTALLED_DESKTOP_FACT="ubuntu-desktop (installed desktop metapackage)"
    target_package_installed() { [[ "$1" == wlgreet ]]; }
    display_manager_repo_availability() { printf 'available\n'; }
    repair_change_status() { printf 'Repair change status %s: %s\n' "$1" "$2"; }
    rc=0
    display_manager_greetd_landing || rc=$?
    [[ "$rc" == "$DM_LANDING_REFUSAL_RC" ]] \
        || { echo 'FAIL: the missing-config landing did not refuse (rc='"$rc"')' >&2; exit 1; }
    [[ "${DISPLAY_MANAGER_LANDING_REFUSAL_REASON:-}" == greetd-config-missing ]] \
        || { echo 'FAIL: the missing-config refusal reason is wrong' >&2; exit 1; }
    emit_out="$(display_manager_landing_emit_refusal_status)"
    grep -Fqx 'Repair change status display: unchanged|reason:greetd-config-missing' <<<"$emit_out" \
        || { echo 'FAIL: the missing-config refusal status line is wrong' >&2; printf '%s\n' "$emit_out" >&2; exit 1; }
)

# ---------------------------------------------------------------------------
# Round 83c (the DM runtime fix — the FIVE applied findings): the
# bare-non-compositor residue heal, the GNOME-Wayland-under-greetd refusal,
# the gdm3-vs-gdm purge deferral (the live-serving daemon survives), the
# Ubuntu /etc/gdm3/custom.conf autologin path, and the §15.6 candidate
# canonicalization.
# ---------------------------------------------------------------------------

# FINDING 3 — the pre-fix residue heal: a config.toml carrying the broken
# tail-flush residue `command = "wlgreet"` (a bare greeter client, no
# compositor) must NOT be read as an already-configured greeter — the
# landing rewrites it through the single-path write (the compositor command)
# and still writes the detected non-GNOME session command.
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    gd_root="$(mktemp -d)"
    trap 'rm -rf -- "$gd_root"' EXIT
    SESSION_LOG="$gd_root/session.log"; : > "$SESSION_LOG"
    SESSION_DIR="$gd_root/session"; mkdir -p "$SESSION_DIR"
    mkdir -p "$gd_root/etc/greetd" "$gd_root/usr/share/wayland-sessions" "$gd_root/usr/bin"
    printf '[terminal]\nvt = 1\n\n[default_session]\ncommand = "wlgreet"\nuser = "_greetd"\n' \
        > "$gd_root/etc/greetd/config.toml"
    printf 'command = "sway"\n' > "$gd_root/etc/greetd/wlgreet.toml"
    printf '[Desktop Entry]\nName=Plasma\nExec=/usr/bin/startplasma-wayland\n' \
        > "$gd_root/usr/share/wayland-sessions/plasma.desktop"
    printf '#!/bin/sh\n' > "$gd_root/usr/bin/startplasma-wayland"; chmod +x "$gd_root/usr/bin/startplasma-wayland"
    TARGET_ROOT="$gd_root"
    RUNNING_HOST_MODE=0
    INSTALLED_DESKTOP_PROBED=1
    INSTALLED_DESKTOP_FACT="kde-plasma-desktop (installed desktop metapackage)"
    target_package_installed() { [[ "$1" == wlgreet ]]; }
    display_manager_repo_availability() { printf 'available\n'; }
    rc=0
    display_manager_greetd_landing || rc=$?
    [[ "$rc" == 0 ]] \
        || { echo 'FAIL: the bare-wlgreet residue landing did not succeed (rc='"$rc"')' >&2; exit 1; }
    grep -Fq 'command = "sway --config /etc/greetd/sway-config"' "$gd_root/etc/greetd/config.toml" \
        || { echo 'FAIL: the bare-wlgreet residue was not rewritten to the compositor greeter' >&2; exit 1; }
    grep -Fq 'command = "wlgreet"' "$gd_root/etc/greetd/config.toml" \
        && { echo 'FAIL: the bare-wlgreet residue survived the rewrite' >&2; exit 1; }
    grep -Fq 'msg:dm-greetd-greeter-residue-heal' "$SESSION_LOG" \
        || { echo 'FAIL: the residue-heal marker was not logged' >&2; cat "$SESSION_LOG" >&2; exit 1; }
    grep -Fq 'command = "/usr/bin/startplasma-wayland"' "$gd_root/etc/greetd/wlgreet.toml" \
        || { echo 'FAIL: the healed landing skipped the session-command write' >&2; exit 1; }
)

# FINDING 4 — the GNOME-Wayland-under-greetd refusal: the detected session
# shell is a wayland-sessions gnome-session entry → the classifier names the
# class, the preflight AND the landing refuse with the distinguished code +
# the truthful unchanged status, and the wlgreet.toml stays untouched.
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    gd_root="$(mktemp -d)"
    trap 'rm -rf -- "$gd_root"' EXIT
    SESSION_LOG="$gd_root/session.log"; : > "$SESSION_LOG"
    SESSION_DIR="$gd_root/session"; mkdir -p "$SESSION_DIR"
    mkdir -p "$gd_root/etc/greetd" "$gd_root/usr/share/wayland-sessions" "$gd_root/usr/bin"
    printf '[default_session]\ncommand = "sway --config /etc/greetd/sway-config"\nuser = "_greetd"\n' \
        > "$gd_root/etc/greetd/config.toml"
    printf 'command = "sway"\n' > "$gd_root/etc/greetd/wlgreet.toml"
    printf '[Desktop Entry]\nName=Ubuntu\nExec=/usr/bin/gnome-session --session=ubuntu\nDesktopNames=ubuntu;GNOME\n' \
        > "$gd_root/usr/share/wayland-sessions/ubuntu.desktop"
    printf '#!/bin/sh\n' > "$gd_root/usr/bin/gnome-session"; chmod +x "$gd_root/usr/bin/gnome-session"
    TARGET_ROOT="$gd_root"
    RUNNING_HOST_MODE=0
    INSTALLED_DESKTOP_PROBED=1
    INSTALLED_DESKTOP_FACT="ubuntu-desktop (installed desktop metapackage)"
    target_package_installed() { [[ "$1" == wlgreet ]]; }
    display_manager_repo_availability() { printf 'available\n'; }
    repair_change_status() { printf 'Repair change status %s: %s\n' "$1" "$2"; }
    shell="$(display_manager_greetd_session_shell)"
    [[ "$shell" == "/usr/bin/gnome-session --session=ubuntu" ]] \
        || { echo 'FAIL: the GNOME fixture did not detect the gnome-session shell' >&2; exit 1; }
    display_manager_greetd_shell_is_gnome_wayland "$shell" \
        || { echo 'FAIL: the gnome-session wayland shell was not classified GNOME-Wayland' >&2; exit 1; }
    rc=0
    display_manager_greetd_landing_preflight || rc=$?
    [[ "$rc" == "$DM_LANDING_REFUSAL_RC" ]] \
        || { echo 'FAIL: the GNOME-wayland preflight did not refuse (rc='"$rc"')' >&2; exit 1; }
    [[ "${DISPLAY_MANAGER_LANDING_REFUSAL_REASON:-}" == greetd-gnome-wayland-unsupported ]] \
        || { echo 'FAIL: the GNOME-wayland refusal reason is wrong' >&2; exit 1; }
    rc=0
    display_manager_greetd_landing || rc=$?
    [[ "$rc" == "$DM_LANDING_REFUSAL_RC" ]] \
        || { echo 'FAIL: the GNOME-wayland landing did not refuse (rc='"$rc"')' >&2; exit 1; }
    emit_out="$(display_manager_landing_emit_refusal_status)"
    grep -Fqx 'Repair change status display: unchanged|reason:greetd-gnome-wayland-unsupported|param:/usr/bin/gnome-session --session=ubuntu' <<<"$emit_out" \
        || { echo 'FAIL: the GNOME-wayland refusal status line is wrong' >&2; printf '%s\n' "$emit_out" >&2; exit 1; }
    grep -Fq 'command = "sway"' "$gd_root/etc/greetd/wlgreet.toml" \
        || { echo 'FAIL: the GNOME-wayland refusal wrote the wlgreet.toml' >&2; exit 1; }
    # The X11 class is NOT refused: a shell resolved from an xsessions entry
    # (the same gnome-session Exec text) classifies as non-GNOME-Wayland.
    mkdir -p "$gd_root/usr/share/xsessions"
    printf '[Desktop Entry]\nName=GNOME Xorg\nExec=/usr/bin/gnome-session --session=ubuntu-xorg\n' \
        > "$gd_root/usr/share/xsessions/ubuntu-xorg.desktop"
    if display_manager_greetd_shell_is_gnome_wayland "/usr/bin/gnome-session --session=ubuntu-xorg"; then
        echo 'FAIL: an xsessions-only gnome-session Exec was classified GNOME-Wayland' >&2
        exit 1
    fi
)

# FINDING 1 — the staged-switch purge on the RUNNING host (round 237, the
# user's Fedora live finding): NO running display manager is ever stopped —
# the session-serving canonical gdm.service's gdm3 ALIAS member was already
# deferred (the round-83c breach class); the round-237 ruling extends the
# deferral to EVERY running DM and to the template-instance class (the
# ly@tty2 shape), while the offline disable still removes the enablement
# (persistent-only).  The CONTROL: a different serving manager leaves the
# non-serving gdm3 stray ALIVE too — never stopped on the running host
# (the staged semantics; the pin changed from the pre-round-237 stoppable
# shape to the deferral).
(
    if [[ ! -d /run/systemd/system ]]; then
        echo 'SKIP: non-systemd host (OpenRC/Alpine) — the running-session purge deferral is a systemd-only path.'
        exit 0
    fi
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    pr_root="$(mktemp -d)"
    trap 'rm -rf -- "$pr_root"' EXIT
    SESSION_LOG="$pr_root/session.log"; : > "$SESSION_LOG"
    SESSION_DIR="$pr_root/session"; mkdir -p "$SESSION_DIR"
    STATE_ROOT="$pr_root/state"; mkdir -p "$STATE_ROOT"
    mkdir -p "$pr_root/etc/systemd/system/multi-user.target.wants"
    ln -sfn /usr/lib/systemd/system/ly@.service \
        "$pr_root/etc/systemd/system/multi-user.target.wants/ly@tty2.service"
    TARGET_ROOT="$pr_root"
    RUNNING_HOST_MODE=1
    stopped=()
    systemctl() {
        local cmd="${1:-}" unit="${2:-}"
        if [[ "$cmd" == --root || "$cmd" == --root=* ]]; then
            cmd="${2:-}"
            unit="${3:-}"
        fi
        if [[ "$cmd" == "stop" ]]; then
            stopped+=("$unit")
            return 0
        fi
        if [[ "$cmd" == "is-enabled" ]]; then
            printf 'disabled\n'
            return 0
        fi
        if [[ "$cmd" == "disable" ]]; then
            rm -f "$pr_root/etc/systemd/system/multi-user.target.wants/$unit" 2>/dev/null
            return 0
        fi
        return 1
    }
    pgrep() { [[ "$1" == "-x" && "$2" == "gdm3" ]] && return 0; return 1; }
    pkill() { return 1; }
    display_manager_session_serving_service() { printf 'gdm.service\n'; }
    mutating_cancel_checkpoint() { return 0; }
    display_manager_purge_others greetd.service
    ((${#stopped[@]} == 0)) \
        || { echo "FAIL: a running DM was stopped on the running host: ${stopped[*]}" >&2; exit 1; }
    grep -Fq 'msg:dm-purge-session-deferred|param:GDM3' "$SESSION_LOG" \
        || { echo 'FAIL: the gdm3 alias of the session-serving GDM was not deferred' >&2; cat "$SESSION_LOG" >&2; exit 1; }
    grep -Fq 'deferred gdm3.service' "$STATE_ROOT/dm-deferred-state" \
        || { echo 'FAIL: the deferred marker lacks the gdm3 record' >&2; cat "$STATE_ROOT/dm-deferred-state" >&2; exit 1; }
    # The round-237 template-instance class: with the ly daemon running (the
    # pgrep stub is re-armed for ly in this leg) the instance is never
    # stopped while its enablement is persistent-removed.  The wants
    # symlink is re-created for this leg (the purge's own disable is what
    # removes it).
    stopped=()
    ln -sfn /usr/lib/systemd/system/ly@.service \
        "$pr_root/etc/systemd/system/multi-user.target.wants/ly@tty2.service"
    pgrep() { [[ "$1" == "-x" && "$2" == "ly" ]] && return 0; return 1; }
    display_manager_session_serving_service() { printf 'lightdm.service\n'; }
    display_manager_purge_others greetd.service
    [[ " ${stopped[*]} " != *" ly@tty2.service "* ]] \
        || { echo "FAIL: the running ly@tty2 instance was stopped: ${stopped[*]}" >&2; exit 1; }
    [[ ! -e "$pr_root/etc/systemd/system/multi-user.target.wants/ly@tty2.service" ]] \
        || { echo 'FAIL: the ly@tty2 enablement was not persistent-removed' >&2; exit 1; }
    grep -Fq 'deferred ly.service' "$STATE_ROOT/dm-deferred-state" \
        || { echo 'FAIL: the deferred marker lacks the ly record' >&2; cat "$STATE_ROOT/dm-deferred-state" >&2; exit 1; }
    grep -Fq 'instance ly@tty2.service' "$STATE_ROOT/dm-deferred-state" \
        || { echo 'FAIL: the deferred marker lacks the instance record' >&2; cat "$STATE_ROOT/dm-deferred-state" >&2; exit 1; }
    # The CONTROL (round-237 semantics): a different serving manager leaves
    # the non-serving gdm3 stray ALIVE too — the staged switch never stops a
    # running DM; the stop-note names the deferral.
    stopped=()
    pgrep() { [[ "$1" == "-x" && "$2" == "gdm3" ]] && return 0; return 1; }
    display_manager_purge_others greetd.service
    ((${#stopped[@]} == 0)) \
        || { echo "FAIL: the non-serving gdm3 stray was stopped on the running host: ${stopped[*]}" >&2; exit 1; }
    grep -Fq 'msg:dm-purge-stop-note|param:GDM3' "$SESSION_LOG" \
        || { echo 'FAIL: the deferred non-serving gdm3 stray lacks the stop-note' >&2; cat "$SESSION_LOG" >&2; exit 1; }
)

# ROUND 238 — the single-truth staged marker (the user's Fedora post-action
# loop): every staged action resets the marker to ITS shape (the scope tag +
# the landing record; the purge's deferred/instance records complete it),
# and the marker-first derivation renders the staged transition + suppresses
# the conflict line for the tool's OWN staged state — including the
# alias-less template landing (the ly class: the round-236b landing REMOVES
# the alias the round-52 suppression depended on, so the pair must derive
# from the marker, never the alias).  The post-action re-display shows the
# staged transition with NO conflict re-offer (the user's finding: the same
# conflict line + the same resolve entry re-appeared after the switch AND
# after the resolve).
(
    source <(sed '/^main "$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    r238_root="$(mktemp -d)"
    trap 'rm -rf -- "$r238_root"' EXIT
    mkdir -p "$r238_root/session" "$r238_root/target/usr/lib/systemd/system" \
        "$r238_root/target/etc/systemd/system/multi-user.target.wants"
    SESSION_DIR="$r238_root/session"
    SESSION_LOG="$SESSION_DIR/session.log"; : > "$SESSION_LOG"
    STATE_ROOT="$r238_root/state"; mkdir -p "$STATE_ROOT"
    TARGET_ROOT="$r238_root/target"
    RUNNING_HOST_MODE=1
    # The staged shape: the alias-less template landing (ly@tty2 enabled, no
    # display-manager.service alias), the sddm daemon still serving.
    touch "$TARGET_ROOT/usr/lib/systemd/system/ly@.service" \
        "$TARGET_ROOT/usr/lib/systemd/system/sddm.service" \
        "$TARGET_ROOT/usr/lib/systemd/system/lightdm.service" \
        "$TARGET_ROOT/usr/lib/systemd/system/gdm.service"
    ln -sfn /usr/lib/systemd/system/ly@.service \
        "$TARGET_ROOT/etc/systemd/system/multi-user.target.wants/ly@tty2.service"
    systemctl() {
        local cmd="${1:-}" unit="${2:-}"
        if [[ "$cmd" == --root || "$cmd" == --root=* ]]; then
            cmd="${2:-}"
            unit="${3:-}"
        fi
        if [[ "$cmd" == "is-active" ]]; then
            [[ "$unit" == "--quiet" ]] && unit="${4:-}"
            [[ "$unit" == sddm.service ]] && return 0
            return 1
        fi
        if [[ "$cmd" == "is-enabled" ]]; then
            case "$unit" in
                ly@tty2.service)
                    [[ -L "$TARGET_ROOT/etc/systemd/system/multi-user.target.wants/ly@tty2.service" ]] \
                        && printf 'enabled\n' || printf 'disabled\n' ;;
                ly.service)
                    [[ -L "$TARGET_ROOT/etc/systemd/system/multi-user.target.wants/ly@tty2.service" ]] \
                        && printf 'indirect\n' || printf 'disabled\n' ;;
                *) printf 'disabled\n' ;;
            esac
            return 0
        fi
        return 1
    }
    pgrep() { [[ "$1" == "-x" && "$2" == "sddm" ]] && return 0; return 1; }
    display_manager_package_for_service() { printf '%s\n' "${1%.service}"; }
    # The rig's CURRENT marker shape (the user's last action was the
    # pre-round-238 resolve): deferred + instance records, NO landing and NO
    # scope record — the fallback derivation must still read the staged pair.
    printf 'deferred sddm.service\ninstance ly@tty2.service\n' > "$STATE_ROOT/dm-deferred-state"
    pair="$(display_manager_deferred_transition)"
    [[ "$pair" == $'ly.service\tsddm.service\tly@tty2.service' ]] \
        || { echo "FAIL: the pre-round-238 marker did not derive the staged pair (got '${pair//$'\t'/,}')" >&2; exit 1; }
    # The decision correction: the round-192 active override (sddm is still
    # active) must yield to the staged landing — the resolve names ly.
    resolve_display_manager \
        || { echo "FAIL: the staged resolve refused (reason: $DISPLAY_MANAGER_RESOLVE_REASON)" >&2; exit 1; }
    [[ "$DISPLAY_MANAGER_SERVICE" == ly.service ]] \
        || { echo "FAIL: the staged decision did not name the landing (got $DISPLAY_MANAGER_SERVICE)" >&2; exit 1; }
    # The marker-first conflict derivation: no conflict, the staged line.
    display_manager_conflict_evidence
    [[ -z "$DISPLAY_MANAGER_CONFLICT_LINE" ]] \
        || { echo "FAIL: the staged state re-derived the conflict (${DISPLAY_MANAGER_CONFLICT_LINE})" >&2; exit 1; }
    [[ "$DISPLAY_MANAGER_TRANSITION_LINE" == 'ly enabled — takes effect at the next login/reboot; SDDM still serving the current session' ]] \
        || { echo "FAIL: the staged transition line did not render (got '${DISPLAY_MANAGER_TRANSITION_LINE}')" >&2; exit 1; }
    # The post-action re-display (the walk-through menu the user saw after
    # the switch): the Found block names the staged transition, the conflict
    # line and the resolve entry are ABSENT.
    : > "$r238_root/menu"
    shell_interactive_enabled() { return 0; }
    target_display_manager_backend() { printf 'systemd\n'; }
    display_manager_vendor_default() { printf 'sddm.service\n'; }
    display_manager_vendor_default_line() { printf 'SDDM (sddm.service)\n'; }
    display_manager_switch_candidates() { return 0; }
    boot_failure_classification() { BOOT_REACHED=desktop; }
    helper_menu_prompt() { printf '%s\n' "$1" > "$r238_root/menu"; HELPER_MENU_ANSWER=0; return 0; }
    repair_change_status() { :; }
    unlock_console_display_final_status() { :; }
    mutating_cancel_checkpoint() { :; }
    display_manager_interactive_menu
    grep -Fq 'current display manager: ly (ly.service)' "$r238_root/menu" \
        || { echo 'FAIL: the staged re-display did not name the landing as the current manager' >&2; cat "$r238_root/menu" >&2; exit 1; }
    grep -Fq 'pending display manager transition: ly enabled — takes effect at the next login/reboot; SDDM still serving the current session' "$r238_root/menu" \
        || { echo 'FAIL: the staged re-display lacks the pending-transition line' >&2; cat "$r238_root/menu" >&2; exit 1; }
    grep -Fq 'display manager conflict:' "$r238_root/menu" \
        && { echo 'FAIL: the staged re-display re-reported the conflict line' >&2; cat "$r238_root/menu" >&2; exit 1; }
    grep -Fq 'Resolve the display manager conflict' "$r238_root/menu" \
        && { echo 'FAIL: the staged re-display re-offered the resolve entry' >&2; cat "$r238_root/menu" >&2; exit 1; }
    grep -Fq 'Restore the default graphical login manager (SDDM)' "$r238_root/menu" \
        || { echo 'FAIL: the staged re-display lost the explicit restore option' >&2; cat "$r238_root/menu" >&2; exit 1; }
    # The staged-action marker reset: the switch/resolve/restore all reset
    # the marker to THIS action's shape (the scope tag + the landing record;
    # a stale earlier shape never leaks into the next transition).
    printf 'deferred lightdm.service\n' > "$STATE_ROOT/dm-deferred-state"
    display_manager_stage_marker_reset_landing lightdm.service
    [[ "$(cat "$STATE_ROOT/dm-deferred-state")" == $'scope host\nlanding lightdm.service' ]] \
        || { echo 'FAIL: the host-scope marker reset did not land the scope + landing records' >&2; cat "$STATE_ROOT/dm-deferred-state" >&2; exit 1; }
    RUNNING_HOST_MODE=0
    display_manager_stage_marker_reset_landing greetd.service
    [[ "$(cat "$STATE_ROOT/dm-deferred-state")" == $'scope target\nlanding greetd.service' ]] \
        || { echo 'FAIL: the target-scope marker reset did not land the scope + landing records' >&2; cat "$STATE_ROOT/dm-deferred-state" >&2; exit 1; }
    # A foreign-scope marker never reads as this scope's transition (the
    # cross-scope leak guard): the target-scope marker above must not
    # suppress on the running host.
    pair="$(display_manager_deferred_transition)"
    [[ -z "$pair" ]] \
        || { echo "FAIL: the target-scope marker leaked into the running-host derivation (got '${pair//$'\t'/,}')" >&2; exit 1; }
    # The landing must still be the configured primary: with the enablement
    # gone the marker fails open (a genuine conflict is never masked).
    RUNNING_HOST_MODE=1
    printf 'scope host\nlanding ly.service\ndeferred sddm.service\ninstance ly@tty2.service\n' > "$STATE_ROOT/dm-deferred-state"
    rm -f "$TARGET_ROOT/etc/systemd/system/multi-user.target.wants/ly@tty2.service"
    pair="$(display_manager_deferred_transition)"
    [[ -z "$pair" ]] \
        || { echo "FAIL: the marker suppressed with the landing no longer configured (got '${pair//$'\t'/,}')" >&2; exit 1; }
)

# FINDING 2 (round 239 re-pin — the autologin-residue clearing): a GDM
# landing CLEARS the automatic-login residue in EVERY GDM config layout, the
# Ubuntu /etc/gdm3/custom.conf included (AutomaticLoginEnable -> False + the
# AutomaticLogin line removed), and reports each cleared surface with the
# file + the knob (msg:dm-autologin-cleared).
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    al_root="$(mktemp -d)"
    trap 'rm -rf -- "$al_root"' EXIT
    SESSION_DIR="$al_root/session"; mkdir -p "$SESSION_DIR"
    SESSION_LOG="$SESSION_DIR/session.log"; : > "$SESSION_LOG"
    mkdir -p "$al_root/etc/gdm3"
    printf '[daemon]\nAutomaticLoginEnable=true\nAutomaticLogin=ubuntu\nWaylandEnable=true\n' \
        > "$al_root/etc/gdm3/custom.conf"
    TARGET_ROOT="$al_root"
    RUNNING_HOST_MODE=0
    display_manager_clear_autologin_residue gdm.service 1
    grep -Fxq 'AutomaticLoginEnable=False' "$al_root/etc/gdm3/custom.conf" \
        || { echo 'FAIL: the Ubuntu custom.conf autologin was not disabled' >&2; cat "$al_root/etc/gdm3/custom.conf" >&2; exit 1; }
    if grep -Fq 'AutomaticLogin=' "$al_root/etc/gdm3/custom.conf"; then
        echo 'FAIL: the Ubuntu custom.conf AutomaticLogin line survived' >&2
        exit 1
    fi
    grep -Fq 'msg:dm-autologin-cleared|param:GDM|param:/etc/gdm3/custom.conf' "$SESSION_LOG" \
        || { echo 'FAIL: the cleared GDM residue was not reported with its file' >&2; cat "$SESSION_LOG" >&2; exit 1; }
    [[ "$DISPLAY_MANAGER_AUTOLOGIN_CLEARED" == true ]] \
        || { echo 'FAIL: the residue clearing did not set the changed-landing flag' >&2; exit 1; }
)

# ROUND 239 — the autologin-residue clearing (the user's Fedora finding: the
# leftover autologin-user=fedora crashed the landed LightDM; the leftover
# [Autologin] auto-logged SDDM).  The landing CLEARS every identified
# automatic-login configuration on the scope — the landing DM's own
# fail-closed, the other DMs' with a note-only refusal — and each cleared
# surface is reported (file + knob); a surface that cannot be safely
# identified is never edited and never guessed.

# The lightdm residue: the autologin-user= line is removed from BOTH the
# main lightdm.conf and every conf.d drop-in, other seat settings stay, and
# the two cleared files are each reported with the knob name.
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    lm_root="$(mktemp -d)"
    trap 'rm -rf -- "$lm_root"' EXIT
    SESSION_DIR="$lm_root/session"; mkdir -p "$SESSION_DIR"
    SESSION_LOG="$SESSION_DIR/session.log"; : > "$SESSION_LOG"
    mkdir -p "$lm_root/etc/lightdm/lightdm.conf.d"
    printf '[Seat:*]\nallow-guest=false\nautologin-user=fedora\ngreeter-show-manual-login=true\n' \
        > "$lm_root/etc/lightdm/lightdm.conf"
    printf '[Seat:*]\nautologin-user=root\n' > "$lm_root/etc/lightdm/lightdm.conf.d/10-custom.conf"
    TARGET_ROOT="$lm_root"
    RUNNING_HOST_MODE=0
    display_manager_clear_autologin_residue lightdm.service 1
    if grep -Fq 'autologin-user' "$lm_root/etc/lightdm/lightdm.conf" "$lm_root/etc/lightdm/lightdm.conf.d/10-custom.conf"; then
        echo 'FAIL: the lightdm autologin-user residue survived' >&2
        exit 1
    fi
    grep -Fxq 'allow-guest=false' "$lm_root/etc/lightdm/lightdm.conf" \
        || { echo 'FAIL: the lightdm clearing dropped an unrelated seat setting' >&2; cat "$lm_root/etc/lightdm/lightdm.conf" >&2; exit 1; }
    grep -Fq 'msg:dm-autologin-cleared|param:LightDM|param:/etc/lightdm/lightdm.conf|param:autologin-user' "$SESSION_LOG" \
        || { echo 'FAIL: the main lightdm.conf clearing was not reported with file + knob' >&2; cat "$SESSION_LOG" >&2; exit 1; }
    grep -Fq 'msg:dm-autologin-cleared|param:LightDM|param:/etc/lightdm/lightdm.conf.d/10-custom.conf|param:autologin-user' "$SESSION_LOG" \
        || { echo 'FAIL: the lightdm conf.d clearing was not reported' >&2; cat "$SESSION_LOG" >&2; exit 1; }
)

# The sddm residue: the [Autologin] User= AND Session= lines are removed
# from the STOCK /etc/sddm.conf and from the conf.d drop-ins, section-scoped
# (a User= line OUTSIDE [Autologin] is never touched), and the report names
# the file + the removed knobs.
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    sd_root="$(mktemp -d)"
    trap 'rm -rf -- "$sd_root"' EXIT
    SESSION_DIR="$sd_root/session"; mkdir -p "$SESSION_DIR"
    SESSION_LOG="$SESSION_DIR/session.log"; : > "$SESSION_LOG"
    mkdir -p "$sd_root/etc/sddm.conf.d"
    printf '[Autologin]\nUser=fedora\nSession=plasma\n\n[Theme]\nCurrent=breeze\n' \
        > "$sd_root/etc/sddm.conf"
    printf '[Users]\nMaximumUid=60000\n\n[Autologin]\nUser=root\nSession=gnome\n' \
        > "$sd_root/etc/sddm.conf.d/10-autologin.conf"
    TARGET_ROOT="$sd_root"
    RUNNING_HOST_MODE=0
    display_manager_clear_autologin_residue sddm.service 1
    grep -Fxq '[Autologin]' "$sd_root/etc/sddm.conf" \
        || { echo 'FAIL: the sddm clearing removed the [Autologin] section header itself' >&2; exit 1; }
    grep -Fq 'User=' "$sd_root/etc/sddm.conf" && { echo 'FAIL: the sddm [Autologin] User survived' >&2; exit 1; }
    grep -Fq 'Session=' "$sd_root/etc/sddm.conf" && { echo 'FAIL: the sddm [Autologin] Session survived' >&2; exit 1; }
    grep -Fxq 'MaximumUid=60000' "$sd_root/etc/sddm.conf.d/10-autologin.conf" \
        || { echo 'FAIL: the sddm clearing dropped a non-Autologin section line' >&2; cat "$sd_root/etc/sddm.conf.d/10-autologin.conf" >&2; exit 1; }
    grep -Fq 'msg:dm-autologin-cleared|param:SDDM|param:/etc/sddm.conf|param:User, Session' "$SESSION_LOG" \
        || { echo 'FAIL: the sddm.conf clearing was not reported with file + knobs' >&2; cat "$SESSION_LOG" >&2; exit 1; }
    grep -Fq 'msg:dm-autologin-cleared|param:SDDM|param:/etc/sddm.conf.d/10-autologin.conf|param:User, Session' "$SESSION_LOG" \
        || { echo 'FAIL: the sddm conf.d clearing was not reported' >&2; cat "$SESSION_LOG" >&2; exit 1; }
)

# The scope-wide landing sweep: the landing DM's residue is cleared AND the
# OTHER installed managers' residue too (the single-primary hygiene — the
# user's Fedora shape: the sddm residue sat dormant while lightdm was the
# landing and the lightdm residue crashed the later lightdm landing).
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    sw_root="$(mktemp -d)"
    trap 'rm -rf -- "$sw_root"' EXIT
    SESSION_DIR="$sw_root/session"; mkdir -p "$SESSION_DIR"
    SESSION_LOG="$SESSION_DIR/session.log"; : > "$SESSION_LOG"
    mkdir -p "$sw_root/etc/lightdm" "$sw_root/etc/sddm.conf.d"
    printf '[Seat:*]\nautologin-user=fedora\n' > "$sw_root/etc/lightdm/lightdm.conf"
    printf '[Autologin]\nUser=fedora\nSession=plasma\n' > "$sw_root/etc/sddm.conf"
    TARGET_ROOT="$sw_root"
    RUNNING_HOST_MODE=0
    display_manager_landing_normalize_autologin lightdm.service
    if grep -Fq 'autologin-user' "$sw_root/etc/lightdm/lightdm.conf"; then
        echo 'FAIL: the landing lightdm residue survived the sweep' >&2
        exit 1
    fi
    if grep -Fq 'User=' "$sw_root/etc/sddm.conf"; then
        echo 'FAIL: the other-DM sddm residue survived the landing sweep' >&2
        cat "$sw_root/etc/sddm.conf" >&2
        exit 1
    fi
)

# The landing sweep clears EVERY autologin knob, never one per manager: the
# landing DM's AND the other DMs' residue across the stock config AND the
# conf.d drop-ins — lightdm's autologin-user (main + drop-in), sddm's
# [Autologin] User AND Session (main + drop-in), gdm/gdm3's
# AutomaticLoginEnable + AutomaticLogin.  (the round-239 residue class: the
# leftover autologin-user crashed the landed LightDM and the leftover
# [Autologin] auto-logged SDDM — the sweep must leave NO knob behind, or a
# later landing resurrects the autologin.)
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    ek_root="$(mktemp -d)"
    trap 'rm -rf -- "$ek_root"' EXIT
    SESSION_DIR="$ek_root/session"; mkdir -p "$SESSION_DIR"
    SESSION_LOG="$SESSION_DIR/session.log"; : > "$SESSION_LOG"
    mkdir -p "$ek_root/etc/lightdm/lightdm.conf.d" "$ek_root/etc/sddm.conf.d" \
        "$ek_root/etc/gdm" "$ek_root/etc/gdm3"
    printf '[Seat:*]\nautologin-user=fedora\n' > "$ek_root/etc/lightdm/lightdm.conf"
    printf '[Seat:*]\nautologin-user=root\n' > "$ek_root/etc/lightdm/lightdm.conf.d/10-custom.conf"
    printf '[Autologin]\nUser=fedora\nSession=plasma\n' > "$ek_root/etc/sddm.conf"
    printf '[Autologin]\nUser=root\nSession=gnome\n' > "$ek_root/etc/sddm.conf.d/10-autologin.conf"
    printf '[daemon]\nAutomaticLoginEnable=true\nAutomaticLogin=ubuntu\n' > "$ek_root/etc/gdm/custom.conf"
    printf '[daemon]\nAutomaticLoginEnable=true\nAutomaticLogin=root\n' > "$ek_root/etc/gdm3/custom.conf"
    TARGET_ROOT="$ek_root"
    RUNNING_HOST_MODE=0
    display_manager_landing_normalize_autologin lightdm.service
    if grep -Fq 'autologin-user' \
        "$ek_root/etc/lightdm/lightdm.conf" "$ek_root/etc/lightdm/lightdm.conf.d/10-custom.conf"; then
        echo 'FAIL: the landing sweep left a lightdm autologin-user knob (main or drop-in)' >&2
        exit 1
    fi
    if grep -Eq '^[[:space:]]*(User|Session)[[:space:]]*=' \
        "$ek_root/etc/sddm.conf" "$ek_root/etc/sddm.conf.d/10-autologin.conf"; then
        echo 'FAIL: the landing sweep left an sddm [Autologin] User/Session knob' >&2
        cat "$ek_root/etc/sddm.conf" "$ek_root/etc/sddm.conf.d/10-autologin.conf" >&2
        exit 1
    fi
    if grep -Eq 'AutomaticLoginEnable[[:space:]]*=(True|true|1)[[:space:]]*$' \
        "$ek_root/etc/gdm/custom.conf" "$ek_root/etc/gdm3/custom.conf"; then
        echo 'FAIL: the landing sweep left a gdm AutomaticLoginEnable enabled' >&2
        exit 1
    fi
    if grep -Eq '^[[:space:]]*AutomaticLogin[[:space:]]*=' \
        "$ek_root/etc/gdm/custom.conf" "$ek_root/etc/gdm3/custom.conf"; then
        echo 'FAIL: the landing sweep left a gdm AutomaticLogin line' >&2
        exit 1
    fi
)

# The fail-closed refusal: a config surface that is a SYMBOLIC LINK (an
# unidentifiable target) is never edited — the LANDING DM's surface fails
# the sweep (return 1), the OTHER DM's surface is a note-only refusal
# (msg:dm-autologin-clear-refused, the file untouched, the sweep continues).
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    fc_root="$(mktemp -d)"
    trap 'rm -rf -- "$fc_root"' EXIT
    SESSION_DIR="$fc_root/session"; mkdir -p "$SESSION_DIR"
    SESSION_LOG="$SESSION_DIR/session.log"; : > "$SESSION_LOG"
    mkdir -p "$fc_root/etc/lightdm" "$fc_root/elsewhere"
    printf '[Seat:*]\nautologin-user=fedora\n' > "$fc_root/elsewhere/lightdm.conf"
    ln -s /elsewhere/lightdm.conf "$fc_root/etc/lightdm/lightdm.conf"
    TARGET_ROOT="$fc_root"
    RUNNING_HOST_MODE=0
    rc=0
    display_manager_clear_autologin_residue lightdm.service 1 || rc=$?
    [[ "$rc" == 1 ]] \
        || { echo 'FAIL: the landing DM symlink surface did not fail closed (rc='"$rc"')' >&2; exit 1; }
    grep -Fq 'msg:dm-autologin-clear-refused|param:LightDM|param:/etc/lightdm/lightdm.conf' "$SESSION_LOG" \
        || { echo 'FAIL: the landing refusal was not reported' >&2; cat "$SESSION_LOG" >&2; exit 1; }
    grep -Fq 'autologin-user=fedora' "$fc_root/elsewhere/lightdm.conf" \
        || { echo 'FAIL: the symlinked config content was edited' >&2; exit 1; }
    # The note-only leg: the same symlink surface on a NON-landing DM refuses
    # with a note and does not fail the sweep (the landing DM here is SDDM,
    # which has no config residue at all).
    rc=0
    display_manager_landing_normalize_autologin sddm.service || rc=$?
    [[ "$rc" == 0 ]] \
        || { echo 'FAIL: a note-only foreign-surface refusal failed the whole sweep (rc='"$rc"')' >&2; exit 1; }
    grep -Fq 'msg:dm-autologin-clear-refused|param:LightDM|param:/etc/lightdm/lightdm.conf' "$SESSION_LOG" \
        || { echo 'FAIL: the note-only foreign-surface refusal was not reported' >&2; cat "$SESSION_LOG" >&2; exit 1; }
)

# The pre-round-239 migration machinery is gone: the switch never preserves
# an automatic login (the user's ruling: autologin is not the default when
# switching), and the write/migration helpers no longer exist.
if grep -q 'display_manager_write_autologin\|dm-autologin-preserved\|dm-autologin-migration-unknown\|dm-autologin-disabled\|dm-autologin-partial-removed' "$HELPER"; then
    echo 'FAIL: the autologin carry-over migration machinery survived the round-239 reversal' >&2
    exit 1
fi
grep -q 'dm-autologin-cleared' "$HELPER" \
    || { echo 'FAIL: the dm-autologin-cleared reporting note is missing' >&2; exit 1; }
grep -q 'dm-autologin-clear-refused' "$HELPER" \
    || { echo 'FAIL: the dm-autologin-clear-refused fail-closed note is missing' >&2; exit 1; }

# FINDING 5 — the candidate canonicalization: the gdm3 alias member of the
# restore target (gdm) is never a separate switch candidate (the §15.6
# pair collapse); a different restore target keeps it.
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    cd_root="$(mktemp -d)"
    trap 'rm -rf -- "$cd_root"' EXIT
    TARGET_ROOT="$cd_root"
    RUNNING_HOST_MODE=0
    DISPLAY_MANAGER_CACHED_PARSED=1
    DISPLAY_MANAGER_CACHED_CANDIDATES=(sddm.service:installed gdm3.service:installed lightdm.service:installed)
    out="$(display_manager_switch_candidates greetd.service gdm.service)"
    grep -Fq 'sddm.service|SDDM|installed' <<<"$out" \
        || { echo 'FAIL: the canonicalized candidate list lost SDDM' >&2; printf '%s\n' "$out" >&2; exit 1; }
    grep -Fq 'lightdm.service|LightDM|installed' <<<"$out" \
        || { echo 'FAIL: the canonicalized candidate list lost LightDM' >&2; printf '%s\n' "$out" >&2; exit 1; }
    grep -Fq 'gdm3.service' <<<"$out" \
        && { echo 'FAIL: the gdm3 alias of the restore target remained a switch candidate' >&2; printf '%s\n' "$out" >&2; exit 1; }
    out="$(display_manager_switch_candidates greetd.service sddm.service)"
    grep -Fq 'gdm3.service|GDM3|installed' <<<"$out" \
        || { echo 'FAIL: the pair member vanished with an unrelated restore target' >&2; printf '%s\n' "$out" >&2; exit 1; }
)

# The switch CONFIRM is a correctness gate, not a non-empty-answer check:
# helper_menu_prompt() succeeding for n/no must still decline before any switch
# mutation; only y/Y/yes proceeds, and a timeout/empty answer declines too.
(
    source <(sed '/^main "$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    confirm_root="$(mktemp -d)"
    trap 'rm -rf -- "$confirm_root"' EXIT
    answer=""
    helper_menu_prompt() { HELPER_MENU_ANSWER="$answer"; return 0; }
    display_manager_purge_summary() { return 0; }
    outcomes="$confirm_root/outcomes"
    : > "$outcomes"
    run_switch_decision() {
        answer="$1"
        if confirm_display_manager_switch LightDM SDDM installed 0 sddm.service >/dev/null; then
            printf 'proceed:%s\n' "$answer" >> "$outcomes"
        else
            printf 'decline:%s\n' "$answer" >> "$outcomes"
        fi
    }
    run_switch_decision n
    run_switch_decision no
    run_switch_decision maybe
    run_switch_decision y
    run_switch_decision Y
    run_switch_decision yes
    expected=$'decline:n\ndecline:no\ndecline:maybe\nproceed:y\nproceed:Y\nproceed:yes'
    [[ "$(cat "$outcomes")" == "$expected" ]] \
        || { echo 'FAIL: display-manager confirmation does not enforce y/Y/yes-only acceptance' >&2; cat "$outcomes" >&2; exit 1; }
    # The first three answers produced NO proceed evidence (the exact defect:
    # n used to fall through to display_manager_switch and change LightDM).
    [[ "$(grep -c '^proceed:' "$outcomes")" == 3 ]] \
        || { echo 'FAIL: a non-yes answer reached the simulated switch mutation' >&2; cat "$outcomes" >&2; exit 1; }
    answer=y
    helper_menu_prompt() { HELPER_MENU_ANSWER="$answer"; return 1; }
    if confirm_display_manager_switch LightDM SDDM installed 0 sddm.service >/dev/null; then
        echo 'FAIL: an expired/unanswered display-manager confirmation proceeded' >&2
        exit 1
    fi
)

# Responsiveness batch 3a: installed-desktop evidence is memoized across
# command-substitution subshells and refreshed after changed-status invalidation.
(
    source <(sed '/^main "$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    desktop_root="$(mktemp -d)"
    trap 'rm -rf -- "$desktop_root"' EXIT
    mkdir -p "$desktop_root/session" "$desktop_root/target"
    SESSION_DIR="$desktop_root/session"
    STATE_ROOT=""
    TARGET_ROOT="$desktop_root/target"
    EVIDENCE_CACHE_DIR=""
    JOURNAL_CACHE_DIR=""
    TARGET_PACKAGE_MANAGERS=(rpm)
    TARGET_PACKAGE_MANAGER=rpm
    : > "$desktop_root/probes"
    rpm_dnf_tool() { printf 'dnf5\n'; }
    run_selected_chroot_bounded() {
        printf 'probe\n' >> "$desktop_root/probes"
        if [[ "$*" == *"group list"* ]]; then
            printf 'workstation-desktop Workstation Desktop yes\n'
        else
            printf 'Id: workstation-desktop\nMandatory packages:\n: gdm\n'
        fi
    }
    installed_desktop_environment
    first_fact="$INSTALLED_DESKTOP_FACT"
    second_fact="$(installed_desktop_environment; printf '%s' "$INSTALLED_DESKTOP_FACT")"
    [[ "$first_fact" == 'workstation-desktop (installed comps group)' \
        && "$second_fact" == "$first_fact" && "$(wc -l < "$desktop_root/probes")" == 2 ]] \
        || { echo 'FAIL: desktop evidence was not shared across subshells' >&2; exit 1; }
    evidence_cache_invalidate
    installed_desktop_environment
    [[ "$(wc -l < "$desktop_root/probes")" == 4 ]] \
        || { echo 'FAIL: changed-status invalidation did not refresh desktop evidence' >&2; exit 1; }
)

# Menu rendering/abort stays read-only: console classification/repair is not
# run before the user chooses an actual mutating display action.
(
    source <(sed '/^main "$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    defer_root="$(mktemp -d)"
    trap 'rm -rf -- "$defer_root"' EXIT
    mkdir -p "$defer_root/session" "$defer_root/target"
    SESSION_DIR="$defer_root/session"
    SESSION_LOG="$SESSION_DIR/session.log"
    : > "$SESSION_LOG"
    TARGET_ROOT="$defer_root/target"
    DISPLAY_BASELINE_B64=""
    : > "$defer_root/calls"
    shell_interactive_enabled() { return 0; }
    target_display_manager_backend() { printf 'systemd\n'; }
    detect_display_manager() {
        DISPLAY_MANAGER_SERVICE=lightdm.service
        DISPLAY_MANAGER_PACKAGE=lightdm
        DISPLAY_MANAGER_LABEL=LightDM
        DISPLAY_MANAGER_UNIT_REL=/usr/lib/systemd/system/lightdm.service
    }
    display_manager_vendor_default() { return 0; }
    display_manager_vendor_default_line() { printf 'not derivable\n'; }
    display_manager_conflict_evidence() { DISPLAY_MANAGER_CONFLICT_LINE=""; }
    display_manager_switch_candidates() { return 0; }
    display_manager_already_correct() { return 1; }
    boot_failure_classification() { BOOT_REACHED=desktop; }
    helper_menu_prompt() { HELPER_MENU_ANSWER=0; return 0; }
    repair_unlock_console_routing() { printf 'console\n' >> "$defer_root/calls"; }
    ensure_target_rw_for_mutation() { printf 'promote\n' >> "$defer_root/calls"; }
    display_manager_restore_default() { printf 'restore\n' >> "$defer_root/calls"; }
    repair_change_status() { :; }
    unlock_console_display_final_status() { :; }
    mutating_cancel_checkpoint() { :; }
    display_manager_interactive_menu
    [[ ! -s "$defer_root/calls" ]] \
        || { echo 'FAIL: aborting the display menu classified/repaired the console or promoted the target' >&2; cat "$defer_root/calls" >&2; exit 1; }
)

# The stale X11 registry repair is another accepted mutating display path.  In
# the walk-through it must run the deferred console step before the registry
# write; the automated caller, which already ran that step, must not double it.
(
    source <(sed '/^main "$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    stale_root="$(mktemp -d)"
    trap 'rm -rf -- "$stale_root"' EXIT
    : > "$stale_root/calls"
    display_manager_x11_registry_stale() { return 0; }
    repair_unlock_console_routing() { printf 'console\n' >> "$stale_root/calls"; }
    display_manager_x11_registry_reconcile() { printf 'registry\n' >> "$stale_root/calls"; }
    repair_change_status_force() { :; }
    repair_change_status() { :; }
    display_manager_walkthrough_scoped_regen() { :; }
    DISPLAY_WALKTHROUGH_SESSION=1
    display_manager_x11_stale_repair /usr/lib/systemd/system/lightdm.service LightDM
    [[ "$(cat "$stale_root/calls")" == $'console\nregistry' ]] \
        || { echo 'FAIL: the accepted stale-registry repair skipped or reordered the console step' >&2; cat "$stale_root/calls" >&2; exit 1; }
    : > "$stale_root/calls"
    DISPLAY_WALKTHROUGH_SESSION=0
    display_manager_x11_stale_repair /usr/lib/systemd/system/lightdm.service LightDM
    [[ "$(cat "$stale_root/calls")" == registry ]] \
        || { echo 'FAIL: the automated stale-registry repair repeated the console step' >&2; cat "$stale_root/calls" >&2; exit 1; }
)

# Repository validation for the greetd component is deferred until after the
# switch CONFIRM as well; a decline cannot launch a fresh availability probe.
(
    source <(sed '/^main "$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    repo_root="$(mktemp -d)"
    trap 'rm -rf -- "$repo_root"' EXIT
    TARGET_ROOT="$repo_root"
    probes=0
    greetd_configured_greeter() { return 0; }
    display_manager_repo_availability() { probes=$((probes + 1)); printf 'available (apt/dpkg)\n'; }
    display_manager_greetd_session_shell() { printf '/usr/bin/startplasma-wayland\n'; }
    display_manager_greetd_shell_is_gnome_wayland() { return 1; }
    display_manager_purge_summary() { return 0; }
    helper_menu_prompt() { HELPER_MENU_ANSWER=n; return 0; }
    if confirm_display_manager_switch LightDM greetd installable 0 greetd.service; then
        echo 'FAIL: the greetd decline fixture proceeded' >&2
        exit 1
    fi
    [[ "$probes" == 0 ]] \
        || { echo 'FAIL: greetd repository validation ran before CONFIRM acceptance' >&2; exit 1; }
)

# Ordered reboot-reminder outcome: a completed transition back to the manager
# still serving the live session clears the stale reminder; a different new
# switch keeps the marker — the MINIMAL record (the action naming only, no
# landing promise, no scope clause; the user's 2026-12-11 ruling).  The
# configured alias must agree too, and the gdm/gdm3 alias pair compares as
# one manager.
(
    source <(sed '/^main "$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    outcome_root="$(mktemp -d)"
    trap 'rm -rf -- "$outcome_root"' EXIT
    mkdir -p "$outcome_root/etc/systemd/system"
    TARGET_ROOT="$outcome_root"
    RUNNING_HOST_MODE=1
    ln -s /usr/lib/systemd/system/sddm.service "$outcome_root/etc/systemd/system/display-manager.service"
    display_manager_session_serving_service() { printf 'sddm.service\n'; }
    out="$(display_manager_reboot_transition_outcome sddm.service 'the display manager switch to SDDM')"
    grep -Fqx 'Repair reboot required clear: display-switch' <<<"$out" \
        || { echo 'FAIL: a net-zero switch back to the serving manager did not clear the reminder' >&2; printf '%s\n' "$out" >&2; exit 1; }
    if grep -Fq 'Repair reboot required:' <<<"$out"; then
        echo 'FAIL: a net-zero serving-manager landing also emitted a reboot marker' >&2
        exit 1
    fi
    display_manager_session_serving_service() { printf 'lightdm.service\n'; }
    out="$(display_manager_reboot_transition_outcome sddm.service 'the display manager switch to SDDM')"
    grep -Fqx 'Repair reboot required: display-switch|the display manager switch to SDDM' <<<"$out" \
        || { echo 'FAIL: a different new switch lost its reboot marker' >&2; printf '%s\n' "$out" >&2; exit 1; }
    if grep -Fq 'Repair reboot required clear:' <<<"$out"; then
        echo 'FAIL: a different new switch incorrectly cleared the reminder' >&2
        exit 1
    fi
    rm -f "$outcome_root/etc/systemd/system/display-manager.service"
    ln -s /usr/lib/systemd/system/gdm3.service "$outcome_root/etc/systemd/system/display-manager.service"
    display_manager_session_serving_service() { printf 'gdm.service\n'; }
    out="$(display_manager_reboot_transition_outcome gdm.service 'the display manager restore to GDM')"
    grep -Fqx 'Repair reboot required clear: display-switch' <<<"$out" \
        || { echo 'FAIL: the alias-aware gdm/gdm3 serving-manager comparison did not clear' >&2; printf '%s\n' "$out" >&2; exit 1; }
    rm -f "$outcome_root/etc/systemd/system/display-manager.service"
    ln -s /usr/lib/systemd/system/sddm.service "$outcome_root/etc/systemd/system/display-manager.service"
    run_clear_then_different_switch() {
        display_manager_session_serving_service() { printf 'sddm.service\n'; }
        display_manager_reboot_transition_outcome sddm.service ""
        display_manager_session_serving_service() { printf 'lightdm.service\n'; }
        display_manager_reboot_transition_outcome sddm.service 'the display manager switch to SDDM'
    }
    out="$(run_clear_then_different_switch)"
    [[ "$(sed -n '1p' <<<"$out")" == 'Repair reboot required clear: display-switch' ]] \
        || { echo 'FAIL: the ordered clear record is missing before the different switch' >&2; printf '%s\n' "$out" >&2; exit 1; }
    grep -Fqx 'Repair reboot required: display-switch|the display manager switch to SDDM' <<<"$out" \
        || { echo 'FAIL: the different switch after a clear lost its new marker' >&2; printf '%s\n' "$out" >&2; exit 1; }
    rm -f "$outcome_root/etc/systemd/system/display-manager.service"
    ln -s /usr/lib/systemd/system/lightdm.service "$outcome_root/etc/systemd/system/display-manager.service"
    display_manager_session_serving_service() { printf 'sddm.service\n'; }
    out="$(display_manager_reboot_transition_outcome sddm.service 'the display manager switch to SDDM')"
    [[ -z "$out" ]] \
        || { echo 'FAIL: a serving-manager claim with a mismatching configured alias was not fail-closed' >&2; printf '%s\n' "$out" >&2; exit 1; }
    RUNNING_HOST_MODE=0
    out="$(display_manager_reboot_transition_outcome sddm.service 'the display manager switch to SDDM')"
    [[ -z "$out" ]] \
        || { echo 'FAIL: a target-scope transition invented a live-session clear proof' >&2; printf '%s\n' "$out" >&2; exit 1; }
)

# The already-configured switch path is a successful no-op restore to the
# serving manager and must clear too (the stale-candidate-list shape).
(
    source <(sed '/^main "$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    noop_switch_root="$(mktemp -d)"
    trap 'rm -rf -- "$noop_switch_root"' EXIT
    mkdir -p "$noop_switch_root/etc/systemd/system" "$noop_switch_root/session"
    ln -s /usr/lib/systemd/system/sddm.service "$noop_switch_root/etc/systemd/system/display-manager.service"
    TARGET_ROOT="$noop_switch_root"
    SESSION_DIR="$noop_switch_root/session"
    SESSION_LOG="$SESSION_DIR/session.log"; : > "$SESSION_LOG"
    RUNNING_HOST_MODE=1
    need() { :; }
    display_manager_unit_rel() { printf '/usr/lib/systemd/system/sddm.service\n'; }
    display_manager_x11_stale_repair() { return 1; }
    display_manager_session_serving_service() { printf 'sddm.service\n'; }
    repair_change_status() { :; }
    out="$(display_manager_switch sddm.service sddm.service)"
    grep -Fqx 'Repair reboot required clear: display-switch' <<<"$out" \
        || { echo 'FAIL: the already-configured switch did not clear the stale reminder' >&2; printf '%s\n' "$out" >&2; exit 1; }
)

# Both restore-default no-op branches (derived default and undecidable
# fallback) clear when the configured manager still serves the session.
(
    source <(sed '/^main "$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    noop_restore_root="$(mktemp -d)"
    trap 'rm -rf -- "$noop_restore_root"' EXIT
    mkdir -p "$noop_restore_root/etc/systemd/system" "$noop_restore_root/session"
    ln -s /usr/lib/systemd/system/sddm.service "$noop_restore_root/etc/systemd/system/display-manager.service"
    TARGET_ROOT="$noop_restore_root"
    SESSION_DIR="$noop_restore_root/session"
    SESSION_LOG="$SESSION_DIR/session.log"; : > "$SESSION_LOG"
    DISPLAY_BASELINE_B64=""
    RUNNING_HOST_MODE=1
    detect_display_manager() {
        DISPLAY_MANAGER_SERVICE=sddm.service
        DISPLAY_MANAGER_PACKAGE=sddm
        DISPLAY_MANAGER_LABEL=SDDM
        DISPLAY_MANAGER_UNIT_REL=/usr/lib/systemd/system/sddm.service
    }
    display_manager_vendor_default() { printf 'sddm.service\n'; }
    display_manager_already_correct() { return 0; }
    display_manager_x11_stale_repair() { return 1; }
    display_manager_session_serving_service() { printf 'sddm.service\n'; }
    repair_change_status() { :; }
    out="$(display_manager_restore_default)"
    grep -Fqx 'Repair reboot required clear: display-switch' <<<"$out" \
        || { echo 'FAIL: the derived-default already-configured restore did not clear' >&2; printf '%s\n' "$out" >&2; exit 1; }
    display_manager_vendor_default() { return 0; }
    out="$(display_manager_restore_default)"
    grep -Fqx 'Repair reboot required clear: display-switch' <<<"$out" \
        || { echo 'FAIL: the undecidable-fallback already-configured restore did not clear' >&2; printf '%s\n' "$out" >&2; exit 1; }
)

# The automated individual-tool restore has its own already-correct
# short-circuit; it must clear the same stale reminder without a popup.
(
    source <(sed '/^main "$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    adaptive_root="$(mktemp -d)"
    trap 'rm -rf -- "$adaptive_root"' EXIT
    mkdir -p "$adaptive_root/etc/systemd/system" "$adaptive_root/session"
    ln -s /usr/lib/systemd/system/sddm.service "$adaptive_root/etc/systemd/system/display-manager.service"
    TARGET_ROOT="$adaptive_root"
    SESSION_DIR="$adaptive_root/session"
    SESSION_LOG="$SESSION_DIR/session.log"; : > "$SESSION_LOG"
    DISPLAY_BASELINE_B64=""
    RUNNING_HOST_MODE=1
    repair_unlock_console_routing() { :; }
    target_display_manager_backend() { printf 'systemd\n'; }
    preflight_display_manager() {
        DISPLAY_MANAGER_SERVICE=sddm.service
        DISPLAY_MANAGER_PACKAGE=sddm
        DISPLAY_MANAGER_LABEL=SDDM
        DISPLAY_MANAGER_UNIT_REL=/usr/lib/systemd/system/sddm.service
    }
    boot_failure_classification() { BOOT_REACHED=desktop; }
    display_manager_x11_registry_stale() { return 1; }
    display_manager_already_correct() { return 0; }
    restore_display_manager() { :; }
    display_manager_session_serving_service() { printf 'sddm.service\n'; }
    repair_change_status() { :; }
    unlock_console_display_final_status() { :; }
    out="$(adaptive_display_manager_repair)"
    grep -Fqx 'Repair reboot required clear: display-switch' <<<"$out" \
        || { echo 'FAIL: the automated already-configured restore did not clear' >&2; printf '%s\n' "$out" >&2; exit 1; }
)

# A changed restore that lands on the still-serving manager is the user's
# SDDM → GDM → SDDM shape: the net DM state is unchanged, so clear rather
# than leaving the earlier display-switch reminder pending.
(
    source <(sed '/^main "$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    changed_restore_root="$(mktemp -d)"
    trap 'rm -rf -- "$changed_restore_root"' EXIT
    mkdir -p "$changed_restore_root/etc/systemd/system" "$changed_restore_root/session"
    ln -s /usr/lib/systemd/system/sddm.service "$changed_restore_root/etc/systemd/system/display-manager.service"
    TARGET_ROOT="$changed_restore_root"
    SESSION_DIR="$changed_restore_root/session"
    SESSION_LOG="$SESSION_DIR/session.log"; : > "$SESSION_LOG"
    STATE_ROOT="$changed_restore_root/state"; mkdir -p "$STATE_ROOT"
    DISPLAY_BASELINE_B64=""
    RUNNING_HOST_MODE=1
    detect_display_manager() {
        DISPLAY_MANAGER_SERVICE=lightdm.service
        DISPLAY_MANAGER_PACKAGE=lightdm
        DISPLAY_MANAGER_LABEL=LightDM
        DISPLAY_MANAGER_UNIT_REL=/usr/lib/systemd/system/lightdm.service
    }
    display_manager_vendor_default() { printf 'sddm.service\n'; }
    display_manager_already_correct() { return 1; }
    helper_menu_prompt() { HELPER_MENU_ANSWER=y; return 0; }
    repair_unlock_console_routing() { :; }
    restore_display_manager_to() { :; }
    display_manager_purge_others() { DISPLAY_MANAGER_SESSION_SERVING=sddm.service; }
    display_manager_session_serving_service() { printf 'sddm.service\n'; }
    repair_change_status() { :; }
    display_manager_walkthrough_scoped_regen() { :; }
    out="$(repair_reboot_required_emit display-switch 'the display manager switch to GDM'; display_manager_restore_default)"
    marker_line="$(grep -nFx 'Repair reboot required: display-switch|the display manager switch to GDM' <<<"$out" | head -n1 | cut -d: -f1)"
    clear_line="$(grep -nFx 'Repair reboot required clear: display-switch' <<<"$out" | head -n1 | cut -d: -f1)"
    [[ -n "$marker_line" && -n "$clear_line" && "$marker_line" -lt "$clear_line" ]] \
        || { echo 'FAIL: the changed restore back to the serving manager did not clear the earlier marker in order' >&2; printf '%s\n' "$out" >&2; exit 1; }
    [[ "$(grep -cF 'Repair reboot required: display-switch|' <<<"$out")" == 1 ]] \
        || { echo 'FAIL: the changed net-zero restore left an extra new reboot marker' >&2; printf '%s\n' "$out" >&2; exit 1; }
)

# G1 (round 3, the broken-decline fix): the restore-default and
# resolve-conflict CONFIRM declines are PER-ACTION declines — the
# walk-through survives them and re-prompts the menu.  The pre-fix shape:
# the CONFIRMs return 1 from BARE call sites under errexit, so a decline
# killed the whole walk-through (the round-201 silent-death class).  The
# drill re-arms set -e INSIDE the watchdog subshell around the real
# walk-through call (the §4.3 discipline — a `$( ... || true)` wrapper or a
# set +e subshell would mask the death exactly like the round-201 capture;
# the A/B negative control on the byte-exact pre-fix source must FAIL here
# with the discriminating rc-1 shape).
(
    source <(sed '/^main "$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    dd_root="$(mktemp -d)"
    trap 'rm -rf -- "$dd_root"' EXIT
    mkdir -p "$dd_root/session" "$dd_root/target"
    SESSION_DIR="$dd_root/session"
    SESSION_LOG="$SESSION_DIR/session.log"; : > "$SESSION_LOG"
    TARGET_ROOT="$dd_root/target"
    DISPLAY_BASELINE_B64=""
    RUNNING_HOST_MODE=0
    : > "$dd_root/prompts"
    : > "$dd_root/calls"
    : > "$dd_root/prompt-count"
    printf '0' > "$dd_root/prompt-count"
    shell_interactive_enabled() { return 0; }
    target_display_manager_backend() { printf 'systemd\n'; }
    detect_display_manager() {
        DISPLAY_MANAGER_SERVICE=lightdm.service
        DISPLAY_MANAGER_PACKAGE=lightdm
        DISPLAY_MANAGER_LABEL=LightDM
        DISPLAY_MANAGER_UNIT_REL=/usr/lib/systemd/system/lightdm.service
    }
    display_manager_vendor_default() { printf 'sddm.service\n'; }
    display_manager_vendor_default_line() { printf 'SDDM (sddm.service)\n'; }
    display_manager_conflict_evidence() { DISPLAY_MANAGER_CONFLICT_LINE=""; }
    display_manager_switch_candidates() { return 0; }
    display_manager_already_correct() { return 1; }
    boot_failure_classification() { BOOT_REACHED=desktop; }
    helper_menu_prompt() {
        local n=0
        n="$(cat "$dd_root/prompt-count" 2>/dev/null || true)"
        n=$((n + 1))
        printf '%s' "$n" > "$dd_root/prompt-count"
        printf '%s\n' "$1" >> "$dd_root/prompts"
        case "$n" in
            1) HELPER_MENU_ANSWER="1" ;;   # restore the vendor default
            2) HELPER_MENU_ANSWER="n" ;;   # decline the restore CONFIRM
            *) HELPER_MENU_ANSWER="0" ;;   # abort the re-prompted menu
        esac
        return 0
    }
    repair_unlock_console_routing() { printf 'console\n' >> "$dd_root/calls"; }
    ensure_target_rw_for_mutation() { :; }
    restore_display_manager_to() { printf 'restore-to\n' >> "$dd_root/calls"; }
    display_manager_purge_others() { printf 'purge\n' >> "$dd_root/calls"; }
    display_manager_reboot_transition_outcome() { :; }
    display_manager_walkthrough_scoped_regen() { :; }
    unlock_console_display_final_status() { :; }
    mutating_cancel_checkpoint() { :; }
    repair_change_status() {
        REPAIR_CHANGE_STATUS_LAST_STATE="$2"
        printf 'Repair change status %s: %s\n' "$1" "$2"
    }
    # The re-armed watchdog call (never a `$( ... || true)` mask).
    set +e
    ( set -e; display_manager_interactive_menu ) >"$dd_root/out" 2>&1
    walk_rc=$?
    set -e
    [[ "$walk_rc" == 0 ]] \
        || { echo "FAIL: the declined restore killed the walk-through (rc $walk_rc) instead of re-prompting" >&2; cat "$dd_root/out" >&2; exit 1; }
    [[ "$(cat "$dd_root/prompt-count")" -eq 3 ]] \
        || { echo "FAIL: the declined restore must re-prompt the walk-through menu (3 records), got $(cat "$dd_root/prompt-count")" >&2; cat "$dd_root/out" >&2; exit 1; }
    grep -Fq 'Restore the vendor default graphical login manager (SDDM)?' "$dd_root/prompts" \
        || { echo 'FAIL: the restore CONFIRM did not fire with the vendor-default question' >&2; cat "$dd_root/prompts" >&2; exit 1; }
    grep -Fq 'unchanged|reason:user-declined' "$dd_root/out" \
        || { echo 'FAIL: the declined restore did not report the per-action decline verdict' >&2; printf '%s\n' "$dd_root/out" >&2; exit 1; }
    [[ ! -s "$dd_root/calls" ]] \
        || { echo 'FAIL: a declined restore ran the mutation steps (console/restore/purge)' >&2; cat "$dd_root/calls" >&2; exit 1; }
)

# G1 (round 3): the resolve-conflict CONFIRM decline is the same per-action
# shape THROUGH the walk-through — rc 1 at the bare call site must never
# kill the session (the same re-armed watchdog shape).
(
    source <(sed '/^main "$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    rc_root="$(mktemp -d)"
    trap 'rm -rf -- "$rc_root"' EXIT
    mkdir -p "$rc_root/session" "$rc_root/target"
    SESSION_DIR="$rc_root/session"
    SESSION_LOG="$SESSION_DIR/session.log"; : > "$SESSION_LOG"
    TARGET_ROOT="$rc_root/target"
    DISPLAY_BASELINE_B64=""
    RUNNING_HOST_MODE=0
    : > "$rc_root/prompts"
    : > "$rc_root/calls"
    : > "$rc_root/prompt-count"
    printf '0' > "$rc_root/prompt-count"
    shell_interactive_enabled() { return 0; }
    target_display_manager_backend() { printf 'systemd\n'; }
    detect_display_manager() {
        DISPLAY_MANAGER_SERVICE=lightdm.service
        DISPLAY_MANAGER_PACKAGE=lightdm
        DISPLAY_MANAGER_LABEL=LightDM
        DISPLAY_MANAGER_UNIT_REL=/usr/lib/systemd/system/lightdm.service
    }
    display_manager_vendor_default() { printf 'sddm.service\n'; }
    display_manager_vendor_default_line() { printf 'SDDM (sddm.service)\n'; }
    display_manager_conflict_evidence() {
        DISPLAY_MANAGER_CONFLICT_LINE='gdm3.service vs lightdm.service'
        DISPLAY_MANAGER_CONFLICT_STRAY_UNITS=(gdm3.service)
        DISPLAY_MANAGER_CONFLICT_STRAY_RUNNING=()
        DISPLAY_MANAGER_CONFLICT_STRAY_INSTANCES=()
    }
    display_manager_resolution_target() { printf 'lightdm.service\tthe configured and currently used display manager\n'; }
    display_manager_switch_candidates() { return 0; }
    display_manager_already_correct() { return 1; }
    boot_failure_classification() { BOOT_REACHED=desktop; }
    helper_menu_prompt() {
        local n=0
        n="$(cat "$rc_root/prompt-count" 2>/dev/null || true)"
        n=$((n + 1))
        printf '%s' "$n" > "$rc_root/prompt-count"
        printf '%s\n' "$1" >> "$rc_root/prompts"
        case "$n" in
            1) HELPER_MENU_ANSWER="1" ;;   # resolve the conflict
            2) HELPER_MENU_ANSWER="n" ;;   # decline the resolve CONFIRM
            *) HELPER_MENU_ANSWER="0" ;;   # abort the re-prompted menu
        esac
        return 0
    }
    repair_unlock_console_routing() { printf 'console\n' >> "$rc_root/calls"; }
    ensure_target_rw_for_mutation() { :; }
    display_manager_session_serving_service() { printf 'gdm.service\n'; }
    systemctl() { printf 'disable\n' >> "$rc_root/calls"; }
    repair_change_status() {
        REPAIR_CHANGE_STATUS_LAST_STATE="$2"
        printf 'Repair change status %s: %s\n' "$1" "$2"
    }
    unlock_console_display_final_status() { :; }
    mutating_cancel_checkpoint() { :; }
    set +e
    ( set -e; display_manager_interactive_menu ) >"$rc_root/out" 2>&1
    walk_rc=$?
    set -e
    [[ "$walk_rc" == 0 ]] \
        || { echo "FAIL: the declined resolve-conflict killed the walk-through (rc $walk_rc) instead of re-prompting" >&2; cat "$rc_root/out" >&2; exit 1; }
    [[ "$(cat "$rc_root/prompt-count")" -eq 3 ]] \
        || { echo "FAIL: the declined resolve-conflict must re-prompt the walk-through menu (3 records), got $(cat "$rc_root/prompt-count")" >&2; cat "$rc_root/out" >&2; exit 1; }
    grep -Fq 'Resolve the display manager conflict from GDM3 (enabled unit) to LightDM?' "$rc_root/prompts" \
        || { echo 'FAIL: the resolve-conflict CONFIRM did not fire with the from→to question' >&2; cat "$rc_root/prompts" >&2; exit 1; }
    grep -Fq 'unchanged|reason:user-declined' "$rc_root/out" \
        || { echo 'FAIL: the declined resolve-conflict did not report the per-action decline verdict' >&2; printf '%s\n' "$rc_root/out" >&2; exit 1; }
    [[ ! -s "$rc_root/calls" ]] \
        || { echo 'FAIL: a declined resolve-conflict ran the mutation steps' >&2; cat "$rc_root/calls" >&2; exit 1; }
)

# G1 (round 3): the undecidable-fallback restore (no derivable vendor
# default) is M-class — the matching per-action CONFIRM fires before the
# purge; a decline reports the per-action verdict and never mutates, an
# acceptance proceeds.
(
    source <(sed '/^main "$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    ud_root="$(mktemp -d)"
    trap 'rm -rf -- "$ud_root"' EXIT
    mkdir -p "$ud_root/session"
    SESSION_DIR="$ud_root/session"
    SESSION_LOG="$SESSION_DIR/session.log"; : > "$SESSION_LOG"
    STATE_ROOT="$ud_root/state"; mkdir -p "$STATE_ROOT"
    TARGET_ROOT="$ud_root"
    RUNNING_HOST_MODE=0
    DISPLAY_BASELINE_B64=""
    DISPLAY_MANAGER_SERVICE=lightdm.service
    DISPLAY_MANAGER_LABEL=LightDM
    DISPLAY_MANAGER_UNIT_REL=/usr/lib/systemd/system/lightdm.service
    detect_display_manager() { :; }
    display_manager_vendor_default() { return 0; }
    display_manager_already_correct() { return 1; }
    display_manager_x11_stale_repair() { return 1; }
    : > "$ud_root/calls"
    captured=""
    helper_menu_prompt() { captured="$1"; HELPER_MENU_ANSWER=n; return 0; }
    repair_change_status() { printf 'Repair change status %s: %s\n' "$1" "$2"; }
    repair_unlock_console_routing() { printf 'console\n' >> "$ud_root/calls"; }
    restore_display_manager_to() { printf 'restore-to\n' >> "$ud_root/calls"; }
    display_manager_purge_others() { printf 'purge\n' >> "$ud_root/calls"; }
    display_manager_reboot_transition_outcome() { :; }
    display_manager_walkthrough_scoped_regen() { :; }
    rc=0
    display_manager_restore_default || rc=$?
    [[ "$rc" == 1 ]] \
        || { echo "FAIL: the declined undecidable restore must return the per-action decline rc (got $rc)" >&2; exit 1; }
    grep -Fq 'Restore the configured graphical login manager (LightDM)?' <<<"$captured" \
        || { echo 'FAIL: the undecidable restore CONFIRM did not fire with the configured-manager question' >&2; printf '%s\n' "$captured" >&2; exit 1; }
    [[ ! -s "$ud_root/calls" ]] \
        || { echo 'FAIL: a declined undecidable restore ran the mutation steps' >&2; cat "$ud_root/calls" >&2; exit 1; }
    # Acceptance proceeds to the mutation.
    helper_menu_prompt() { HELPER_MENU_ANSWER=y; return 0; }
    rc=0
    display_manager_restore_default || rc=$?
    [[ "$rc" == 0 ]] \
        || { echo "FAIL: the accepted undecidable restore must complete (rc $rc)" >&2; exit 1; }
    grep -Fq 'purge' "$ud_root/calls" \
        || { echo 'FAIL: an accepted undecidable restore must purge the other installed DMs' >&2; cat "$ud_root/calls" >&2; exit 1; }
)

# ---------------------------------------------------------------------------
# Round 31 (U4/U5): the multi-DE session-shell detection-match precedence
# (the evidence-first evaluation, pinned).  The selection ladder is:
#   (1) the entry matching the single-source desktop-environment fact (the
#       round-202 detection, case-insensitive, either direction — the
#       EVIDENCE-FIRST step that always beats collection order),
#   (2) the scope's exactly-one entry,
#   (3) otherwise NOTHING (the honest 0-for-no-result).
# Within a fact-matched family the first-collected entry wins (the glob
# order under the helper's LC_ALL=C pin: wayland-sessions before xsessions,
# byte collation — deterministic, never random).  The evaluation (the
# throwaway U4/U5 probe): the collation pick is OUTCOME-NEUTRAL for the
# greetd landing (every GNOME-wayland variant is the same refused class;
# every KDE/XFCE wayland variant is usable), so the family-level match is
# the precedence that matters and it is evidence-first.  Pinned here:
# the family precedence, the same-family class outcome, the determinism,
# the exactly-one fallback and the no-fact multi-entry honest empty state.
# ---------------------------------------------------------------------------

# U5 (precedence): several installed desktop sessions, the fact names KDE —
# the fact-matched plasma entry wins over the byte-earlier gnome entry, and
# the landing writes the plasma session command (never the gnome one).
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    md_root="$(mktemp -d)"
    trap 'rm -rf -- "$md_root"' EXIT
    SESSION_LOG="$md_root/session.log"; : > "$SESSION_LOG"
    SESSION_DIR="$md_root/session"; mkdir -p "$SESSION_DIR"
    mkdir -p "$md_root/etc/greetd" "$md_root/usr/share/wayland-sessions" \
        "$md_root/usr/share/xsessions" "$md_root/usr/bin"
    printf '[default_session]\ncommand = "sway --config /etc/greetd/sway-config"\nuser = "_greetd"\n' \
        > "$md_root/etc/greetd/config.toml"
    printf 'command = "sway"\n' > "$md_root/etc/greetd/wlgreet.toml"
    printf '[Desktop Entry]\nName=GNOME\nExec=/usr/bin/gnome-session --session=gnome\n' \
        > "$md_root/usr/share/wayland-sessions/gnome.desktop"
    printf '[Desktop Entry]\nName=Plasma\nExec=/usr/bin/startplasma-wayland\n' \
        > "$md_root/usr/share/wayland-sessions/plasma.desktop"
    printf '[Desktop Entry]\nName=Plasma X11\nExec=/usr/bin/startplasma-x11\n' \
        > "$md_root/usr/share/xsessions/plasma-xorg.desktop"
    printf '[Desktop Entry]\nName=Xfce Session\nExec=/usr/bin/startxfce4\n' \
        > "$md_root/usr/share/xsessions/xfce.desktop"
    for bin in gnome-session startplasma-wayland startplasma-x11 startxfce4; do
        printf '#!/bin/sh\n' > "$md_root/usr/bin/$bin"; chmod +x "$md_root/usr/bin/$bin"
    done
    TARGET_ROOT="$md_root"
    RUNNING_HOST_MODE=0
    INSTALLED_DESKTOP_PROBED=1
    INSTALLED_DESKTOP_FACT="KDE Plasma (installed comps groups)"
    target_package_installed() { [[ "$1" == wlgreet ]]; }
    display_manager_repo_availability() { printf 'available\n'; }
    shell="$(display_manager_greetd_session_shell)"
    [[ "$shell" == "/usr/bin/startplasma-wayland" ]] \
        || { echo "FAIL: the multi-DE fact match did not pick the KDE session (got: $shell)" >&2; exit 1; }
    if display_manager_greetd_shell_is_gnome_wayland "$shell"; then
        echo 'FAIL: the picked KDE shell was misclassified GNOME-Wayland' >&2
        exit 1
    fi
    rc=0
    display_manager_greetd_landing || rc=$?
    [[ "$rc" == 0 ]] || { echo "FAIL: the multi-DE landing did not succeed (rc=$rc)" >&2; exit 1; }
    grep -Fq 'command = "/usr/bin/startplasma-wayland"' "$md_root/etc/greetd/wlgreet.toml" \
        || { echo 'FAIL: the multi-DE landing did not write the fact-matched session command' >&2; cat "$md_root/etc/greetd/wlgreet.toml" >&2; exit 1; }
    if grep -Fq '/usr/bin/gnome-session' "$md_root/etc/greetd/wlgreet.toml"; then
        echo 'FAIL: the multi-DE landing wrote the non-matched gnome session' >&2
        exit 1
    fi
)

# U4 (same-family variants + the class outcome): two GNOME wayland entries —
# the first-collected variant wins deterministically (the byte collation
# picks gnome-classic over gnome: '-' < '.'), and whatever the variant, the
# picked shell classifies GNOME-Wayland and the landing refuses (the
# round-83c class — the pick never changes the OUTCOME).
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    gv_root="$(mktemp -d)"
    trap 'rm -rf -- "$gv_root"' EXIT
    SESSION_LOG="$gv_root/session.log"; : > "$SESSION_LOG"
    SESSION_DIR="$gv_root/session"; mkdir -p "$SESSION_DIR"
    mkdir -p "$gv_root/etc/greetd" "$gv_root/usr/share/wayland-sessions" "$gv_root/usr/bin"
    printf '[default_session]\ncommand = "sway --config /etc/greetd/sway-config"\nuser = "_greetd"\n' \
        > "$gv_root/etc/greetd/config.toml"
    printf 'command = "sway"\n' > "$gv_root/etc/greetd/wlgreet.toml"
    printf '[Desktop Entry]\nName=GNOME\nExec=/usr/bin/gnome-session --session=gnome\n' \
        > "$gv_root/usr/share/wayland-sessions/gnome.desktop"
    printf '[Desktop Entry]\nName=GNOME Classic\nExec=/usr/bin/gnome-session --session=gnome-classic\n' \
        > "$gv_root/usr/share/wayland-sessions/gnome-classic.desktop"
    printf '#!/bin/sh\n' > "$gv_root/usr/bin/gnome-session"; chmod +x "$gv_root/usr/bin/gnome-session"
    TARGET_ROOT="$gv_root"
    RUNNING_HOST_MODE=0
    INSTALLED_DESKTOP_PROBED=1
    INSTALLED_DESKTOP_FACT="GNOME (installed desktop metapackage)"
    target_package_installed() { [[ "$1" == wlgreet ]]; }
    display_manager_repo_availability() { printf 'available\n'; }
    repair_change_status() { printf 'Repair change status %s: %s\n' "$1" "$2"; }
    shell="$(display_manager_greetd_session_shell)"
    [[ "$shell" == /usr/bin/gnome-session* ]] \
        || { echo "FAIL: the same-family store did not detect a gnome-session shell (got: $shell)" >&2; exit 1; }
    # Determinism: re-creating the entries in the reverse creation order
    # leaves the pick byte-identical (the glob collation, never the
    # filesystem creation order).
    rm -f "$gv_root"/usr/share/wayland-sessions/*.desktop
    printf '[Desktop Entry]\nName=GNOME Classic\nExec=/usr/bin/gnome-session --session=gnome-classic\n' \
        > "$gv_root/usr/share/wayland-sessions/gnome-classic.desktop"
    printf '[Desktop Entry]\nName=GNOME\nExec=/usr/bin/gnome-session --session=gnome\n' \
        > "$gv_root/usr/share/wayland-sessions/gnome.desktop"
    shell_again="$(display_manager_greetd_session_shell)"
    [[ "$shell_again" == "$shell" ]] \
        || { echo "FAIL: the session-shell pick was not deterministic (got: $shell_again)" >&2; exit 1; }
    display_manager_greetd_shell_is_gnome_wayland "$shell" \
        || { echo 'FAIL: the picked same-family variant was not classified GNOME-Wayland' >&2; exit 1; }
    rc=0
    display_manager_greetd_landing || rc=$?
    [[ "$rc" == "$DM_LANDING_REFUSAL_RC" ]] \
        || { echo "FAIL: the same-family GNOME landing did not refuse (rc=$rc)" >&2; exit 1; }
    [[ "${DISPLAY_MANAGER_LANDING_REFUSAL_REASON:-}" == greetd-gnome-wayland-unsupported ]] \
        || { echo 'FAIL: the same-family GNOME refusal reason is wrong' >&2; exit 1; }
    grep -Fq 'command = "sway"' "$gv_root/etc/greetd/wlgreet.toml" \
        || { echo 'FAIL: the same-family GNOME refusal wrote the wlgreet.toml' >&2; exit 1; }
)

# U4 (the honest empty states): no desktop fact + MULTIPLE entries derives
# NOTHING (the caller keeps the wlgreet session picker); no fact + exactly
# ONE entry takes the exactly-one fallback.
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    es_root="$(mktemp -d)"
    trap 'rm -rf -- "$es_root"' EXIT
    SESSION_LOG="$es_root/session.log"; : > "$SESSION_LOG"
    SESSION_DIR="$es_root/session"; mkdir -p "$SESSION_DIR"
    mkdir -p "$es_root/usr/share/wayland-sessions" "$es_root/usr/bin"
    printf '[Desktop Entry]\nName=A\nExec=/usr/bin/shell-a\n' > "$es_root/usr/share/wayland-sessions/a.desktop"
    printf '[Desktop Entry]\nName=B\nExec=/usr/bin/shell-b\n' > "$es_root/usr/share/wayland-sessions/b.desktop"
    printf '#!/bin/sh\n' > "$es_root/usr/bin/shell-a"; chmod +x "$es_root/usr/bin/shell-a"
    printf '#!/bin/sh\n' > "$es_root/usr/bin/shell-b"; chmod +x "$es_root/usr/bin/shell-b"
    TARGET_ROOT="$es_root"
    RUNNING_HOST_MODE=0
    INSTALLED_DESKTOP_PROBED=1
    INSTALLED_DESKTOP_FACT="none detected"
    shell="$(display_manager_greetd_session_shell)"
    [[ -z "$shell" ]] \
        || { echo "FAIL: the no-fact multi-entry store derived a shell (got: $shell)" >&2; exit 1; }
    rm -f "$es_root/usr/share/wayland-sessions/b.desktop"
    shell="$(display_manager_greetd_session_shell)"
    [[ "$shell" == "/usr/bin/shell-a" ]] \
        || { echo "FAIL: the exactly-one fallback did not resolve (got: $shell)" >&2; exit 1; }
)

# ---------------------------------------------------------------------------
# F4 (the round-83c design note): the greetd X11-session fallback.  Where the
# detected session shell is the refused GNOME Wayland class AND a PROVEN X11
# GNOME-session entry exists (an installed, evidence-resolved xsessions entry
# for the detected GNOME family), the landing falls back to it instead of
# refusing — evidence-gated, never a hardcoded fallback.  The honest refusal
# stays when none exists (the Ubuntu shape: xsessions carries only the
# generic default entry — fixture-pinned).  The fallback changes ONLY the
# refusal decision; the primary session-shell ladder (the round-31 pinned
# behaviors) is byte-untouched.
# ---------------------------------------------------------------------------

# F4 (the fallback shape): a GNOME Wayland entry + a proven GNOME X11 entry —
# the primary pick stays the Wayland shell, the fallback probe resolves the
# X11 entry, the preflight no longer refuses, the landing writes the X11
# command (never the refused Wayland one), and the CONFIRM names the fallback.
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    fx_root="$(mktemp -d)"
    trap 'rm -rf -- "$fx_root"' EXIT
    SESSION_LOG="$fx_root/session.log"; : > "$SESSION_LOG"
    SESSION_DIR="$fx_root/session"; mkdir -p "$SESSION_DIR"
    mkdir -p "$fx_root/etc/greetd" "$fx_root/usr/share/wayland-sessions" \
        "$fx_root/usr/share/xsessions" "$fx_root/usr/bin"
    printf '[default_session]\ncommand = "sway --config /etc/greetd/sway-config"\nuser = "_greetd"\n' \
        > "$fx_root/etc/greetd/config.toml"
    printf 'command = "sway"\n' > "$fx_root/etc/greetd/wlgreet.toml"
    printf '[Desktop Entry]\nName=Ubuntu\nExec=/usr/bin/gnome-session --session=ubuntu\nDesktopNames=ubuntu;GNOME\n' \
        > "$fx_root/usr/share/wayland-sessions/ubuntu.desktop"
    printf '[Desktop Entry]\nName=Ubuntu on Xorg\nExec=/usr/bin/gnome-session --session=ubuntu-xorg\n' \
        > "$fx_root/usr/share/xsessions/ubuntu-xorg.desktop"
    printf '#!/bin/sh\n' > "$fx_root/usr/bin/gnome-session"; chmod +x "$fx_root/usr/bin/gnome-session"
    TARGET_ROOT="$fx_root"
    RUNNING_HOST_MODE=0
    INSTALLED_DESKTOP_PROBED=1
    INSTALLED_DESKTOP_FACT="ubuntu-desktop (installed desktop metapackage)"
    target_package_installed() { [[ "$1" == wlgreet ]]; }
    display_manager_repo_availability() { printf 'available\n'; }
    repair_change_status() { printf 'Repair change status %s: %s\n' "$1" "$2"; }
    # The primary ladder is untouched: it still picks the GNOME Wayland entry
    # (the refused class the fallback is keyed on).
    shell="$(display_manager_greetd_session_shell)"
    [[ "$shell" == "/usr/bin/gnome-session --session=ubuntu" ]] \
        || { echo "FAIL: the F4 fixture's primary pick regressed (got: $shell)" >&2; exit 1; }
    display_manager_greetd_shell_is_gnome_wayland "$shell" \
        || { echo 'FAIL: the F4 fixture trigger class was not detected' >&2; exit 1; }
    # The proven X11 fallback resolves (the evidence gate: an xsessions entry
    # whose Exec chain carries the gnome-session binary).
    x11="$(display_manager_greetd_x11_shell)"
    [[ "$x11" == "/usr/bin/gnome-session --session=ubuntu-xorg" ]] \
        || { echo "FAIL: the proven X11 GNOME fallback did not resolve (got: $x11)" >&2; exit 1; }
    # The diagnostic greetd-row annotation names the fallback (never the
    # fail prediction — the repair handles the class).
    note="$(display_manager_greetd_greeter_note greetd.service)"
    grep -Fq 'falls back to the detected X11 session of the same desktop' <<<"$note" \
        || { echo 'FAIL: the F4 annotation did not name the X11 fallback' >&2; printf '%s\n' "$note" >&2; exit 1; }
    if grep -Fq 'the login will fail to start the desktop' <<<"$note"; then
        echo 'FAIL: the F4 annotation carried the fail prediction despite the fallback' >&2
        exit 1
    fi
    # The preflight no longer refuses: the landing proceeds via the fallback.
    rc=0
    display_manager_greetd_landing_preflight || rc=$?
    [[ "$rc" == 0 ]] \
        || { echo "FAIL: the F4 preflight refused despite the proven X11 fallback (rc=$rc)" >&2; exit 1; }
    [[ -z "${DISPLAY_MANAGER_LANDING_REFUSAL_REASON:-}" ]] \
        || { echo 'FAIL: the F4 preflight recorded a refusal reason' >&2; exit 1; }
    rc=0
    display_manager_greetd_landing || rc=$?
    [[ "$rc" == 0 ]] || { echo "FAIL: the F4 landing did not succeed (rc=$rc)" >&2; exit 1; }
    grep -Fq 'command = "/usr/bin/gnome-session --session=ubuntu-xorg"' "$fx_root/etc/greetd/wlgreet.toml" \
        || { echo 'FAIL: the F4 landing did not write the X11 fallback command' >&2; cat "$fx_root/etc/greetd/wlgreet.toml" >&2; exit 1; }
    if grep -Fq -- '--session=ubuntu"' "$fx_root/etc/greetd/wlgreet.toml"; then
        echo 'FAIL: the F4 landing wrote the refused Wayland command' >&2
        exit 1
    fi
    grep -Fq 'msg:dm-greetd-x11-fallback' "$SESSION_LOG" \
        || { echo 'FAIL: the F4 fallback marker was not logged' >&2; cat "$SESSION_LOG" >&2; exit 1; }
    # The CONFIRM names the fallback before the switch (the round-207
    # warn-before pattern) — never the refusal wording.
    captured_prompt=""
    display_manager_purge_summary() { return 0; }
    helper_menu_prompt() { captured_prompt="$1"; HELPER_MENU_ANSWER=n; return 0; }
    if confirm_display_manager_switch LightDM greetd installable 0 greetd.service; then
        echo 'FAIL: the F4 CONFIRM decline proceeded' >&2
        exit 1
    fi
    grep -Fq 'falls back to the detected X11 session of the same desktop' <<<"$captured_prompt" \
        || { echo 'FAIL: the F4 CONFIRM did not name the X11 fallback' >&2; printf '%s\n' "$captured_prompt" >&2; exit 1; }
    if grep -Fq 'accepting this switch refuses' <<<"$captured_prompt"; then
        echo 'FAIL: the F4 CONFIRM carried the refusal wording' >&2
        exit 1
    fi
)

# F4 (the refusal shape — the Ubuntu rig): a GNOME Wayland entry + ONLY the
# generic default xsessions entry (no X11 GNOME session exists) — the
# fallback probe derives NOTHING (the generic entry is not GNOME-family
# evidence), the preflight AND the landing refuse with the round-83c reason,
# the truthful unchanged status still fires, the wlgreet.toml stays
# untouched, and the CONFIRM keeps the refusal wording.
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    fr_root="$(mktemp -d)"
    trap 'rm -rf -- "$fr_root"' EXIT
    SESSION_LOG="$fr_root/session.log"; : > "$SESSION_LOG"
    SESSION_DIR="$fr_root/session"; mkdir -p "$SESSION_DIR"
    mkdir -p "$fr_root/etc/greetd" "$fr_root/usr/share/wayland-sessions" \
        "$fr_root/usr/share/xsessions" "$fr_root/usr/bin"
    printf '[default_session]\ncommand = "sway --config /etc/greetd/sway-config"\nuser = "_greetd"\n' \
        > "$fr_root/etc/greetd/config.toml"
    printf 'command = "sway"\n' > "$fr_root/etc/greetd/wlgreet.toml"
    printf '[Desktop Entry]\nName=Ubuntu\nExec=/usr/bin/gnome-session --session=ubuntu\nDesktopNames=ubuntu;GNOME\n' \
        > "$fr_root/usr/share/wayland-sessions/ubuntu.desktop"
    printf '[Desktop Entry]\nName=Default Xsession\nExec=default-xsession\n' \
        > "$fr_root/usr/share/xsessions/lightdm-xsession.desktop"
    printf '#!/bin/sh\n' > "$fr_root/usr/bin/gnome-session"; chmod +x "$fr_root/usr/bin/gnome-session"
    TARGET_ROOT="$fr_root"
    RUNNING_HOST_MODE=0
    INSTALLED_DESKTOP_PROBED=1
    INSTALLED_DESKTOP_FACT="ubuntu-desktop (installed desktop metapackage)"
    target_package_installed() { [[ "$1" == wlgreet ]]; }
    display_manager_repo_availability() { printf 'available\n'; }
    repair_change_status() { printf 'Repair change status %s: %s\n' "$1" "$2"; }
    # The generic X11 entry is NOT GNOME-family evidence: no fallback.
    x11="$(display_manager_greetd_x11_shell)"
    [[ -z "$x11" ]] \
        || { echo "FAIL: a generic xsessions entry was taken as an X11 GNOME fallback (got: $x11)" >&2; exit 1; }
    # The diagnostic greetd-row annotation keeps the byte-unchanged honest
    # fail prediction (no fallback exists to name).
    note="$(display_manager_greetd_greeter_note greetd.service)"
    grep -Fq 'the login will fail to start the desktop. Run the graphical-login repair.' <<<"$note" \
        || { echo 'FAIL: the no-X11-GNOME annotation lost the honest fail prediction' >&2; printf '%s\n' "$note" >&2; exit 1; }
    if grep -Fq 'falls back to the detected X11 session' <<<"$note"; then
        echo 'FAIL: the no-X11-GNOME annotation named a fallback that does not exist' >&2
        exit 1
    fi
    rc=0
    display_manager_greetd_landing_preflight || rc=$?
    [[ "$rc" == "$DM_LANDING_REFUSAL_RC" ]] \
        || { echo "FAIL: the no-X11-GNOME preflight did not refuse (rc=$rc)" >&2; exit 1; }
    [[ "${DISPLAY_MANAGER_LANDING_REFUSAL_REASON:-}" == greetd-gnome-wayland-unsupported ]] \
        || { echo 'FAIL: the no-X11-GNOME refusal reason is wrong' >&2; exit 1; }
    rc=0
    display_manager_greetd_landing || rc=$?
    [[ "$rc" == "$DM_LANDING_REFUSAL_RC" ]] \
        || { echo "FAIL: the no-X11-GNOME landing did not refuse (rc=$rc)" >&2; exit 1; }
    emit_out="$(display_manager_landing_emit_refusal_status)"
    grep -Fqx 'Repair change status display: unchanged|reason:greetd-gnome-wayland-unsupported|param:/usr/bin/gnome-session --session=ubuntu' <<<"$emit_out" \
        || { echo 'FAIL: the no-X11-GNOME refusal status line is wrong' >&2; printf '%s\n' "$emit_out" >&2; exit 1; }
    grep -Fq 'command = "sway"' "$fr_root/etc/greetd/wlgreet.toml" \
        || { echo 'FAIL: the no-X11-GNOME refusal wrote the wlgreet.toml' >&2; exit 1; }
    # The CONFIRM keeps the refusal wording (the user learns the refusal
    # reason before accepting — no fallback exists to name).
    captured_prompt=""
    display_manager_purge_summary() { return 0; }
    helper_menu_prompt() { captured_prompt="$1"; HELPER_MENU_ANSWER=n; return 0; }
    if confirm_display_manager_switch LightDM greetd installable 0 greetd.service; then
        echo 'FAIL: the no-X11-GNOME CONFIRM decline proceeded' >&2
        exit 1
    fi
    grep -Fq 'accepting this switch refuses with that reason' <<<"$captured_prompt" \
        || { echo 'FAIL: the no-X11-GNOME CONFIRM lost the refusal wording' >&2; printf '%s\n' "$captured_prompt" >&2; exit 1; }
    if grep -Fq 'falls back to the detected X11 session' <<<"$captured_prompt"; then
        echo 'FAIL: the no-X11-GNOME CONFIRM named a fallback that does not exist' >&2
        exit 1
    fi
)

# ---------------------------------------------------------------------------
# The DM-landing generalization: the LightDM greeter probe + the honest
# installed-list annotation (the greetd warning's shape) — the configured
# greeter named, the missing/broken greeter warned.
# ---------------------------------------------------------------------------
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    note_root="$(mktemp -d)"
    trap 'rm -rf -- "$note_root"' EXIT
    mkdir -p "$note_root/etc/lightdm/lightdm.conf.d" "$note_root/usr/share/xgreeters"
    printf '[Seat:*]\ngreeter-session=slick-greeter\n' > "$note_root/etc/lightdm/lightdm.conf"
    : > "$note_root/usr/share/xgreeters/slick-greeter.desktop"
    TARGET_ROOT="$note_root"
    RUNNING_HOST_MODE=0
    out="$(display_manager_lightdm_greeter_note lightdm.service)"
    grep -Fq ' — greeter: slick-greeter' <<<"$out" \
        || { echo 'FAIL: the configured LightDM greeter was not named' >&2; printf '%s\n' "$out" >&2; exit 1; }
    rm -f "$note_root/usr/share/xgreeters/slick-greeter.desktop"
    out="$(display_manager_lightdm_greeter_note lightdm.service)"
    grep -Fq 'WARNING: the configured greeter (slick-greeter) is not installed' <<<"$out" \
        || { echo 'FAIL: the broken LightDM greeter was not warned' >&2; printf '%s\n' "$out" >&2; exit 1; }
    printf '[Seat:*]\n' > "$note_root/etc/lightdm/lightdm.conf"
    out="$(display_manager_lightdm_greeter_note lightdm.service)"
    grep -Fq 'WARNING: no greeter is configured' <<<"$out" \
        || { echo 'FAIL: the missing LightDM greeter was not warned' >&2; printf '%s\n' "$out" >&2; exit 1; }
    # The dispatch annotates only the matching DM shape (the SDDM row warns
    # here — the fixture scope carries no SDDM greeter payload).
    out="$(display_manager_dm_greeter_note sddm.service)"
    grep -Fq 'WARNING: the SDDM greeter payload is missing' <<<"$out" \
        || { echo 'FAIL: the greeter-note dispatch lost the SDDM warning' >&2; printf '%s\n' "$out" >&2; exit 1; }
)

# ---------------------------------------------------------------------------
# The LightDM landing: a working configured greeter is kept; an INSTALLED
# greeter package gets the guarded greeter-session drop-in write; the
# guarded install runs where the repositories carry the greeter; the
# component-level refusal fires where none is installable.
# ---------------------------------------------------------------------------
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    ld_root="$(mktemp -d)"
    trap 'rm -rf -- "$ld_root"' EXIT
    mkdir -p "$ld_root/session" "$ld_root/etc/lightdm/lightdm.conf.d" "$ld_root/usr/share/xgreeters"
    SESSION_DIR="$ld_root/session"
    TARGET_ROOT="$ld_root"
    RUNNING_HOST_MODE=0
    DISPLAY_MANAGER_LANDING_REFUSAL_REASON=""
    # Shape 1: the configured + present greeter is kept (no write).
    printf '[Seat:*]\ngreeter-session=slick-greeter\n' > "$ld_root/etc/lightdm/lightdm.conf"
    : > "$ld_root/usr/share/xgreeters/slick-greeter.desktop"
    display_manager_lightdm_landing
    [[ ! -e "$ld_root/etc/lightdm/lightdm.conf.d/90-boot-bitch-greeter.conf" ]] \
        || { echo 'FAIL: the configured LightDM greeter was rewritten' >&2; exit 1; }
    # Shape 2: an installed greeter package + no config -> the drop-in write.
    rm -f "$ld_root/etc/lightdm/lightdm.conf" "$ld_root/usr/share/xgreeters/slick-greeter.desktop"
    target_package_installed() { [[ "$1" == slick-greeter || "$1" == lightdm-gtk-greeter || "$1" == lightdm ]]; }
    display_manager_lightdm_landing
    grep -Fxq 'greeter-session=slick-greeter' "$ld_root/etc/lightdm/lightdm.conf.d/90-boot-bitch-greeter.conf" \
        || { echo 'FAIL: the LightDM greeter-session drop-in was not written' >&2; exit 1; }
    # Shape 3: no greeter anywhere -> the guarded install of the proven
    # repository greeter (the recorder proves the arm + the package).
    rm -f "$ld_root/etc/lightdm/lightdm.conf.d/90-boot-bitch-greeter.conf"
    : > "$ld_root/calls"
    target_package_installed() { [[ "$1" == lightdm ]]; }
    display_manager_repo_availability() { printf 'available (apt/dpkg)\n'; }
    TARGET_PACKAGE_MANAGER=apt/dpkg
    TARGET_PACKAGE_MANAGERS=(apt/dpkg)
    safe_apt_install_packages() {
        printf 'apt-install %s\n' "${@: -1}" >> "$ld_root/calls"
        [[ "${*: -1}" == slick-greeter ]] \
            && target_package_installed() { [[ "$1" == lightdm || "$1" == slick-greeter ]]; }
        return 0
    }
    display_manager_lightdm_landing
    grep -Fq 'apt-install slick-greeter' "$ld_root/calls" \
        || { echo 'FAIL: the LightDM landing did not run the guarded greeter install' >&2; cat "$ld_root/calls" >&2; exit 1; }
    grep -Fxq 'greeter-session=slick-greeter' "$ld_root/etc/lightdm/lightdm.conf.d/90-boot-bitch-greeter.conf" \
        || { echo 'FAIL: the installed greeter was not written to greeter-session' >&2; exit 1; }
    # Shape 4: nothing installable -> the component-level refusal.
    DISPLAY_MANAGER_LANDING_REFUSAL_REASON=""
    target_package_installed() { [[ "$1" == lightdm ]]; }
    display_manager_repo_availability() { printf 'not-available (apt/dpkg)\n'; }
    rc=0
    display_manager_lightdm_landing || rc=$?
    [[ "$rc" == "$DM_LANDING_REFUSAL_RC" ]] \
        || { echo "FAIL: the uninstallable-greeter LightDM landing did not refuse (rc=$rc)" >&2; exit 1; }
    [[ "${DISPLAY_MANAGER_LANDING_REFUSAL_REASON:-}" == lightdm-greeter-not-installable ]] \
        || { echo 'FAIL: the LightDM greeter refusal reason is wrong' >&2; exit 1; }
    emit_out="$(display_manager_landing_emit_refusal_status)"
    grep -Fqx 'Repair change status display: unchanged|reason:lightdm-greeter-not-installable|param:slick-greeter: not-available (apt/dpkg); lightdm-gtk-greeter: not-available (apt/dpkg)' <<<"$emit_out" \
        || { echo 'FAIL: the LightDM greeter refusal status line is wrong' >&2; printf '%s\n' "$emit_out" >&2; exit 1; }
    # The read-only preflight mirrors the decision before any evidence.
    DISPLAY_MANAGER_LANDING_REFUSAL_REASON=""
    rc=0
    display_manager_lightdm_landing_preflight || rc=$?
    [[ "$rc" == "$DM_LANDING_REFUSAL_RC" && "${DISPLAY_MANAGER_LANDING_REFUSAL_REASON:-}" == lightdm-greeter-not-installable ]] \
        || { echo 'FAIL: the LightDM preflight refusal is wrong' >&2; exit 1; }
)

# ---------------------------------------------------------------------------
# The standard-DM greeter payload presence check (GDM/GDM3/SDDM): the
# greeter ships with the package — the landing is a presence verification
# only, and a broken install refuses honestly.
# ---------------------------------------------------------------------------
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    std_root="$(mktemp -d)"
    trap 'rm -rf -- "$std_root"' EXIT
    mkdir -p "$std_root/usr/lib/x86_64-linux-gnu/sddm" "$std_root/usr/lib/gdm" \
        "$std_root/usr/bin" "$std_root/usr/libexec"
    : > "$std_root/usr/lib/x86_64-linux-gnu/sddm/sddm-greeter"
    : > "$std_root/usr/lib/gdm/gdm-wayland-session"
    TARGET_ROOT="$std_root"
    RUNNING_HOST_MODE=0
    display_manager_standard_greeter_payload sddm.service \
        || { echo 'FAIL: the present SDDM greeter payload was not detected' >&2; exit 1; }
    display_manager_standard_greeter_payload gdm.service \
        || { echo 'FAIL: the present GDM greeter payload was not detected' >&2; exit 1; }
    # The Fedora shapes: /usr/bin/sddm-greeter-qt6 + /usr/libexec/gdm-*-session.
    rm -f "$std_root/usr/lib/x86_64-linux-gnu/sddm/sddm-greeter" "$std_root/usr/lib/gdm/gdm-wayland-session"
    : > "$std_root/usr/bin/sddm-greeter-qt6"
    : > "$std_root/usr/libexec/gdm-wayland-session"
    display_manager_standard_greeter_payload sddm.service \
        || { echo 'FAIL: the Fedora SDDM greeter shape was not detected' >&2; exit 1; }
    display_manager_standard_greeter_payload gdm.service \
        || { echo 'FAIL: the Fedora GDM greeter shape was not detected' >&2; exit 1; }
    display_manager_standard_greeter_landing_check sddm.service \
        || { echo 'FAIL: the standard-DM landing check refused a present payload' >&2; exit 1; }
    # The broken-install shape: every payload gone -> absent + the honest
    # annotation + the landing refusal.
    rm -f "$std_root/usr/bin/sddm-greeter-qt6" "$std_root/usr/libexec/gdm-wayland-session"
    if display_manager_standard_greeter_payload sddm.service; then
        echo 'FAIL: the missing SDDM greeter payload was reported present' >&2
        exit 1
    fi
    out="$(display_manager_standard_greeter_note sddm.service)"
    grep -Fq 'WARNING: the SDDM greeter payload is missing' <<<"$out" \
        || { echo 'FAIL: the broken SDDM install was not annotated' >&2; printf '%s\n' "$out" >&2; exit 1; }
    # The landing check fails the landing (a stage error, the non-walk-through
    # shape — exercised through the fail() output in a subshell).
    if ( display_manager_standard_greeter_landing_check sddm.service ) 2>/dev/null; then
        echo 'FAIL: the standard-DM landing check passed a missing greeter' >&2
        exit 1
    fi
)

# ---------------------------------------------------------------------------
# The ly template landing confirmation: the enabled template instance IS the
# TUI login (nothing to configure) — confirmed when the instance is enabled,
# failed honestly when no instance is enabled.
# ---------------------------------------------------------------------------
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    ly_root="$(mktemp -d)"
    trap 'rm -rf -- "$ly_root"' EXIT
    mkdir -p "$ly_root/session" "$ly_root/target"
    SESSION_DIR="$ly_root/session"
    SESSION_LOG="$SESSION_DIR/session.log"; : > "$SESSION_LOG"
    TARGET_ROOT="$ly_root/target"
    RUNNING_HOST_MODE=0
    display_manager_label_for_service() { printf 'ly\n'; }
    display_manager_enabled_template_instance() { printf 'ly@tty2.service|tty2\n'; return 0; }
    display_manager_template_landing_confirm ly.service \
        || { echo 'FAIL: the enabled ly template instance was not confirmed' >&2; exit 1; }
    display_manager_enabled_template_instance() { return 1; }
    if ( display_manager_template_landing_confirm ly.service ) 2>/dev/null; then
        echo 'FAIL: the ly landing confirm passed a missing instance' >&2
        exit 1
    fi
)

# ---------------------------------------------------------------------------
# The isolated foreign-package machinery: the plan proof shapes, the
# scratch-dir isolation lifecycle (the sources byte-identical, the scratch
# registered for the EXIT-trap sweep), and the MANUAL-ONLY install arm.
# ---------------------------------------------------------------------------
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    iso_root="$(mktemp -d)"
    trap 'rm -rf -- "$iso_root"' EXIT
    mkdir -p "$iso_root/tmp" "$iso_root/session" "$iso_root/state" "$iso_root/etc/apt"
    printf 'deb http://tuxedo.example stable main\n' > "$iso_root/etc/apt/sources.list"
    SESSION_DIR="$iso_root/session"
    TARGET_ROOT="$iso_root"
    STATE_ROOT="$iso_root/state"
    RUNNING_HOST_MODE=0
    TEMP_TARGET_PATHS=()
    ISOLATED_APT_SUITE_METADATA_CACHE=()
    # Round 20 (the honest-index guard): the metadata scan only succeeds when
    # a suite index actually lands in the scratch lists — the stub writes one
    # (the real apt-get update writes the fetched Packages indexes).
    iso_stub_index() {
        local iso_dir
        for iso_dir in "$TARGET_ROOT"/tmp/boot-bitch-isoapt-*/lists; do
            : > "$iso_dir/dummy_Packages" 2>/dev/null || true
        done
    }
    run_selected_chroot_bounded() {
        if [[ "$*" == *"apt-get update"* ]]; then iso_stub_index; return 0; fi
        if [[ "$*" == *"apt-get install --simulate"* ]]; then
            printf 'The following NEW packages will be installed:\n'
            printf '  lightdm slick-greeter\n'
            printf 'Inst lightdm (1.32.0-2 Debian:13.0/stable [amd64])\n'
            printf 'Inst slick-greeter (2.0.3-2 Debian:13.0/stable [amd64])\n'
            printf 'Conf lightdm (1.32.0-2 Debian:13.0/stable [amd64])\n'
            return 0
        fi
        return 1
    }
    out="$(isolated_apt_suite_flow plan trixie lightdm)"
    grep -Fq 'plan-clean|lightdm=1.32.0-2 slick-greeter=2.0.3-2' <<<"$out" \
        || { echo 'FAIL: the isolated plan proof failed' >&2; printf '%s\n' "$out" >&2; exit 1; }
    grep -Fqx 'deb http://tuxedo.example stable main' "$iso_root/etc/apt/sources.list" \
        || { echo 'FAIL: the isolated scan modified the scope sources' >&2; exit 1; }
    # The scratch is registered in the per-target file registry (the probes
    # run in command-substitution subshells — the registry bridges them to
    # the EXIT-trap sweep), under our own /tmp/boot-bitch-isoapt-* shape.
    if ! grep -qE '^trixie=.*/tmp/boot-bitch-isoapt-' "$iso_root/state/isolated-apt-scratch."*.list; then
        echo 'FAIL: the isolated scratch was not registered for the EXIT-trap sweep' >&2
        ls -la "$iso_root/state" >&2 || true
        exit 1
    fi
    # The upgrade-pressure refusal (the dependency would force an upgrade).
    run_selected_chroot_bounded() {
        if [[ "$*" == *"apt-get update"* ]]; then iso_stub_index; return 0; fi
        printf 'The following NEW packages will be installed:\n  lightdm\n'
        printf 'The following packages will be upgraded:\n  libxcb-util1\n'
        printf 'Inst lightdm (1.32.0-2 Debian:13.0/stable [amd64])\n'
        return 0
    }
    ISOLATED_APT_SUITE_METADATA_CACHE=()
    out="$(isolated_apt_suite_flow plan sid lightdm)"
    grep -Fq 'plan-conflict|installing would upgrade libxcb-util1' <<<"$out" \
        || { echo 'FAIL: the upgrade-pressure refusal is wrong' >&2; printf '%s\n' "$out" >&2; exit 1; }
    # The absent shape (the suite index carries no package record).
    run_selected_chroot_bounded() {
        if [[ "$*" == *"apt-get update"* ]]; then iso_stub_index; return 0; fi
        printf 'E: Unable to locate package lightdm\n'
        return 100
    }
    ISOLATED_APT_SUITE_METADATA_CACHE=()
    out="$(isolated_apt_suite_flow plan trixie lightdm)"
    grep -Fq 'plan-absent|lightdm (the Debian trixie index carries no lightdm package)' <<<"$out" \
        || { echo 'FAIL: the absent-package verdict is wrong' >&2; printf '%s\n' "$out" >&2; exit 1; }
    # The unknown-dependency refusal (a dep the suite does not carry).
    run_selected_chroot_bounded() {
        if [[ "$*" == *"apt-get update"* ]]; then iso_stub_index; return 0; fi
        printf "E: Package 'libxcb-util1' has no installation candidate\n"
        return 100
    }
    ISOLATED_APT_SUITE_METADATA_CACHE=()
    out="$(isolated_apt_suite_flow plan trixie lightdm)"
    grep -Fq 'plan-conflict|the dependency libxcb-util1 is not available in Debian trixie' <<<"$out" \
        || { echo 'FAIL: the unknown-dependency refusal is wrong' >&2; printf '%s\n' "$out" >&2; exit 1; }
    # Round 20 (the concrete-reason contract): a failed metadata scan names
    # what it hit — the fetch error line, never a bare exit code.  The
    # registry + scratch are wiped first so the scan genuinely re-runs (the
    # registry reuse would otherwise skip the update).
    rm -f "$iso_root/state/isolated-apt-scratch."*.list
    rm -rf "$TARGET_ROOT"/tmp/boot-bitch-isoapt-*
    run_selected_chroot_bounded() {
        if [[ "$*" == *"apt-get update"* ]]; then
            printf "W: Failed to fetch http://deb.debian.org/debian/dists/trixie/InRelease  Temporary failure resolving 'deb.debian.org'\n"
            return 100
        fi
        return 1
    }
    ISOLATED_APT_SUITE_METADATA_CACHE=()
    out="$(isolated_apt_suite_flow plan trixie lightdm 2>/dev/null || true)"
    grep -Fq 'plan-probe-failed|' <<<"$out" \
        || { echo 'FAIL: the failed scan did not report a probe failure' >&2; printf '%s\n' "$out" >&2; exit 1; }
    grep -Fq 'Temporary failure resolving' <<<"$out" \
        || { echo 'FAIL: the failed scan did not carry the concrete fetch reason' >&2; printf '%s\n' "$out" >&2; exit 1; }
    # Round 20 (the honest-index guard): a scan that exits clean but wrote
    # NO suite index fails named (never a silent plan-absent).
    rm -f "$iso_root/state/isolated-apt-scratch."*.list
    rm -rf "$TARGET_ROOT"/tmp/boot-bitch-isoapt-*
    run_selected_chroot_bounded() {
        if [[ "$*" == *"apt-get update"* ]]; then return 0; fi
        return 1
    }
    ISOLATED_APT_SUITE_METADATA_CACHE=()
    out="$(isolated_apt_suite_flow plan trixie lightdm 2>/dev/null || true)"
    grep -Fq 'plan-probe-failed|the isolated Debian trixie scan wrote no package index' <<<"$out" \
        || { echo 'FAIL: the empty-index scan was not refused with the named reason' >&2; printf '%s\n' "$out" >&2; exit 1; }
    # The install arm is MANUAL-ONLY: the interactive walk-through is the
    # only legal caller; an automated path gets the refusal.
    DISPLAY_WALKTHROUGH_SESSION=0
    out="$(isolated_apt_suite_flow install trixie lightdm)"
    grep -Fq 'plan-refused-manual-only' <<<"$out" \
        || { echo 'FAIL: the install arm accepted a non-interactive caller' >&2; printf '%s\n' "$out" >&2; exit 1; }
    DISPLAY_WALKTHROUGH_SESSION=1
    out="$(isolated_apt_suite_flow install trixie lightdm)"
    grep -Fq 'plan-refused-not-shipped' <<<"$out" \
        || { echo 'FAIL: the install arm lost the not-shipped refusal' >&2; printf '%s\n' "$out" >&2; exit 1; }
)

# ---------------------------------------------------------------------------
# The isolated Debian-suite availability ladder + the candidate install-state
# classifier: the configured verdict stays first; a clean trixie/sid plan is
# the named positive shape; a not-clean plan, a probe failure and a probe-
# unavailable shape never become candidates.
# ---------------------------------------------------------------------------
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    ladder_root="$(mktemp -d)"
    trap 'rm -rf -- "$ladder_root"' EXIT
    mkdir -p "$ladder_root/session" "$ladder_root/state"
    SESSION_DIR="$ladder_root/session"
    TARGET_ROOT="$ladder_root"
    STATE_ROOT="$ladder_root/state"
    RUNNING_HOST_MODE=0
    # The cache-once layer is DISABLED in this fixture (TTL 0 = the
    # documented kill switch; the cache dir is the fixture's own): the
    # stubbed flows below must fire on every call, never a served cached
    # verdict — the live vs cached split is what the ladder asserts.
    export BOOT_BITCH_PERSISTENT_CACHE_DIR="$ladder_root/pcache"
    export BOOT_BITCH_EVIDENCE_TTL_SECONDS=0
    isolated_apt_suite_flow() {
        case "$2" in
            trixie) printf 'plan-clean|lightdm=1.32.0-2 slick-greeter=2.0.3-2\n'; return 0 ;;
            sid) printf 'plan-absent|lightdm\n'; return 0 ;;
        esac
        return 1
    }
    out="$(display_manager_isolated_suite_verdict lightdm 'not-available (apt/dpkg)')"
    grep -Fq 'available in Debian trixie (isolated)' <<<"$out" \
        || { echo 'FAIL: the clean trixie plan verdict is wrong' >&2; printf '%s\n' "$out" >&2; exit 1; }
    grep -Fqx 'lightdm=trixie:lightdm=1.32.0-2 slick-greeter=2.0.3-2' "$ladder_root/state/isolated-apt-plans."*.list \
        || { echo 'FAIL: the proven plan was not cached for the CONFIRM data' >&2; ls -la "$ladder_root/state" >&2 || true; exit 1; }
    isolated_apt_suite_flow() {
        printf 'plan-conflict|installing would upgrade libxcb-util1\n'
        return 0
    }
    rm -f "$ladder_root/state/isolated-apt-plans."*.list
    out="$(display_manager_isolated_suite_verdict lightdm 'not-available (apt/dpkg)')"
    grep -Fq 'available in Debian trixie (isolated; dependency plan not clean: installing would upgrade libxcb-util1)' <<<"$out" \
        || { echo 'FAIL: the not-clean plan verdict is wrong' >&2; printf '%s\n' "$out" >&2; exit 1; }
    isolated_apt_suite_flow() {
        printf 'plan-absent|lightdm\n'
        return 0
    }
    rm -f "$ladder_root/state/isolated-apt-plans."*.list
    out="$(display_manager_isolated_suite_verdict lightdm 'not-available (apt/dpkg)')"
    grep -Fq 'not-available (apt/dpkg; not in the configured repositories, Debian trixie or Debian sid)' <<<"$out" \
        || { echo 'FAIL: the both-suites-absent verdict is wrong' >&2; printf '%s\n' "$out" >&2; exit 1; }
    # The classifier admits only the exact positive shapes.
    [[ "$(display_manager_availability_install_state 'available (apt/dpkg)')" == configured ]] \
        || { echo 'FAIL: the configured classifier shape is wrong' >&2; exit 1; }
    [[ "$(display_manager_availability_install_state 'available in Debian trixie (isolated)')" == suite:trixie ]] \
        || { echo 'FAIL: the trixie classifier shape is wrong' >&2; exit 1; }
    [[ "$(display_manager_availability_install_state 'available in Debian sid (isolated)')" == suite:sid ]] \
        || { echo 'FAIL: the sid classifier shape is wrong' >&2; exit 1; }
    for bad in 'probe-unavailable (no lists)' 'available in Debian trixie (isolated; dependency plan not clean: x)' 'available' 'not-available (apt/dpkg)'; do
        [[ "$(display_manager_availability_install_state "$bad")" == unavailable ]] \
            || { echo "FAIL: the classifier admitted the non-positive verdict '$bad'" >&2; exit 1; }
    done
)

# ---------------------------------------------------------------------------
# The install-candidate apply-time re-verification: a failed probe, a
# not-clean isolated plan and the not-yet-shipped isolated install flow all
# refuse with the truthful unchanged status (the cache-gated candidate
# re-proven at apply — never a dangling changed status).
# ---------------------------------------------------------------------------
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    ic_root="$(mktemp -d)"
    trap 'rm -rf -- "$ic_root"' EXIT
    mkdir -p "$ic_root/session"
    SESSION_DIR="$ic_root/session"
    TARGET_ROOT="$ic_root"
    RUNNING_HOST_MODE=0
    target_package_installed() { return 1; }
    display_manager_package_for_service() { printf 'lightdm\n'; }
    # Shape 1: the probe says unavailable -> dm-install-candidate-unavailable.
    display_manager_repo_availability() { printf 'probe-unavailable (no package index lists in the scope)\n'; }
    rc=0
    display_manager_install_candidate_preflight lightdm.service || rc=$?
    [[ "$rc" == "$DM_LANDING_REFUSAL_RC" && "${DISPLAY_MANAGER_LANDING_REFUSAL_REASON:-}" == dm-install-candidate-unavailable ]] \
        || { echo 'FAIL: the unavailable install candidate did not refuse honestly' >&2; exit 1; }
    # Round 20 (the honesty): a suite candidate whose install arm this build
    # does NOT ship refuses deterministically with the SAME reason the
    # candidate label carries — the availability probe result is irrelevant,
    # no dependency re-scan runs, and the flow is never reached.
    display_manager_repo_availability() { printf 'available in Debian trixie (isolated)\n'; }
    isolated_apt_suite_flow() { printf 'flow-must-not-run\n'; return 0; }
    rc=0
    display_manager_install_candidate_preflight lightdm.service || rc=$?
    [[ "$rc" == "$DM_LANDING_REFUSAL_RC" && "${DISPLAY_MANAGER_LANDING_REFUSAL_REASON:-}" == dm-isolated-install-unavailable ]] \
        || { echo 'FAIL: the unshipped-arm suite candidate did not refuse deterministically' >&2; exit 1; }
    emit_out="$(display_manager_landing_emit_refusal_status)"
    grep -Fqx 'Repair change status display: unchanged|reason:dm-isolated-install-unavailable|param:trixie' <<<"$emit_out" \
        || { echo 'FAIL: the unshipped-arm refusal status line is wrong' >&2; printf '%s\n' "$emit_out" >&2; exit 1; }
    # The future shipped-arm shapes run with the arm fact stubbed shipped.
    isolated_apt_suite_install_shipped() { return 0; }
    # Shape 2: the suite plan re-verify finds a conflict -> dm-isolated-dep-conflict.
    display_manager_repo_availability() { printf 'available in Debian trixie (isolated)\n'; }
    isolated_apt_suite_flow() {
        [[ "$1" == plan ]] && { printf 'plan-conflict|installing would upgrade libxcb-util1\n'; return 0; }
        printf 'flow-install-called\n'
        return 0
    }
    rc=0
    display_manager_install_candidate_preflight lightdm.service || rc=$?
    [[ "$rc" == "$DM_LANDING_REFUSAL_RC" && "${DISPLAY_MANAGER_LANDING_REFUSAL_REASON:-}" == dm-isolated-dep-conflict ]] \
        || { echo 'FAIL: the dep-conflict install candidate did not refuse' >&2; exit 1; }
    # Shape 3: the clean plan reaches the MANUAL-ONLY install arm -> the
    # honest not-shipped refusal (the named follow-up).
    isolated_apt_suite_flow() {
        if [[ "$1" == plan ]]; then
            printf 'plan-clean|lightdm=1.32.0-2\n'
        else
            printf 'plan-refused-not-shipped\n'
        fi
        return 0
    }
    rc=0
    display_manager_install_candidate_preflight lightdm.service || rc=$?
    [[ "$rc" == "$DM_LANDING_REFUSAL_RC" && "${DISPLAY_MANAGER_LANDING_REFUSAL_REASON:-}" == dm-isolated-install-unavailable ]] \
        || { echo 'FAIL: the clean-plan isolated candidate did not refuse with the follow-up marker' >&2; exit 1; }
    emit_out="$(display_manager_landing_emit_refusal_status)"
    grep -Fqx 'Repair change status display: unchanged|reason:dm-isolated-install-unavailable|param:trixie' <<<"$emit_out" \
        || { echo 'FAIL: the isolated-install refusal status line is wrong' >&2; printf '%s\n' "$emit_out" >&2; exit 1; }
    # Shape 4: the configured-repository verdict passes (the guarded install
    # follows in display_manager_install_service).
    display_manager_repo_availability() { printf 'available (apt/dpkg)\n'; }
    display_manager_install_candidate_preflight lightdm.service \
        || { echo 'FAIL: the configured-repository install candidate did not pass the preflight' >&2; exit 1; }
    # Shape 5: an already-installed candidate never re-probes.
    target_package_installed() { return 0; }
    display_manager_install_candidate_preflight lightdm.service \
        || { echo 'FAIL: the installed candidate preflight failed' >&2; exit 1; }
)

# ---------------------------------------------------------------------------
# The cache-gated suite candidate parsing: the isolated plans line is the
# CONFIRM data; a suite candidate whose plan is missing fails closed.
# ---------------------------------------------------------------------------
(
    source <(sed '/^main "\$@"/d' "$HELPER")
    trap - EXIT INT TERM HUP
    cp_root="$(mktemp -d)"
    trap 'rm -rf -- "$cp_root"' EXIT
    mkdir -p "$cp_root/session"
    SESSION_DIR="$cp_root/session"
    TARGET_ROOT="$cp_root"
    RUNNING_HOST_MODE=0
    # The CONFIRM-data helper reads the parsed plans.
    DISPLAY_MANAGER_CACHED_PLANS=('lightdm.service=trixie:lightdm=1.32.0-2,slick-greeter=2.0.3-2')
    out="$(display_manager_cached_isolated_plan lightdm.service)"
    grep -Fqx 'trixie:lightdm=1.32.0-2,slick-greeter=2.0.3-2' <<<"$out" \
        || { echo 'FAIL: the cached isolated plan was not resolved' >&2; printf '%s\n' "$out" >&2; exit 1; }
    [[ -z "$(display_manager_cached_isolated_plan sddm.service)" ]] \
        || { echo 'FAIL: an unrelated service resolved a plan' >&2; exit 1; }
)

echo "PASS: graphical login manager detection, diagnostics, and repair contract is wired."
