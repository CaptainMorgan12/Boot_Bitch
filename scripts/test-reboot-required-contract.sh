#!/usr/bin/env bash
# Reboot-required evidence marker (F1, plan-reboot-required-evidence P1) helper
# contract.
#
# Static wiring plus a behavioural harness that sources the helper without main
# and drives each emission site's CHANGED path together with its unchanged
# no-op control: the generalized marker appears ONLY on the changed verdict
# (D4 — never an unchanged no-op), the rollback's legacy
# HOST_ROLLBACK_REBOOT_REQUIRED=1 line coexists byte-exactly with the
# generalized marker, and the shared emitter keeps the stable single-line
# machine shape.  No real block device, package manager, bootloader or
# firmware is ever touched.
# shellcheck disable=SC1090,SC2034,SC2317
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
HELPER="${HELPER:-$ROOT_DIR/scripts/boot-bitch-helper.sh}"

[[ -x "$HELPER" ]] || { echo 'FAIL: helper is not executable' >&2; exit 1; }
bash -n "$HELPER"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

# ---------------------------------------------------------------------------
# Static wiring contracts
# ---------------------------------------------------------------------------
grep -q '^repair_reboot_required_emit()' "$HELPER" \
    || fail 'the shared emitter repair_reboot_required_emit() is missing'
grep -q "printf 'Repair reboot required: %s|%s" "$HELPER" \
    || fail 'the emitter does not carry the stable marker line shape'
grep -q '^repair_reboot_required_clear()' "$HELPER" \
    || fail 'the shared clear emitter repair_reboot_required_clear() is missing'
grep -q "printf 'Repair reboot required clear: %s" "$HELPER" \
    || fail 'the clear emitter does not carry the stable ordered-clear line shape'

# The rollback coexistence (F1 P1): the legacy HOST_ROLLBACK_REBOOT_REQUIRED=1
# line stays BYTE-EXACTLY and the generalized rollback marker sits on the same
# success path directly below it (the round-143-era rollback fixtures keep
# grepping the legacy line — the host-snapshot contract re-verifies it).
awk '
    index($0, "printf '"'"'HOST_ROLLBACK_REBOOT_REQUIRED=1\\n'"'"'") { legacy = NR }
    index($0, "repair_reboot_required_emit rollback ") { gen = NR }
    END {
        if (!legacy) exit 1
        if (!gen) exit 2
        if (gen <= legacy || gen > legacy + 4) exit 3
    }' "$HELPER" \
    || fail 'the rollback legacy line and the generalized rollback marker must coexist adjacently'

# assert that a pattern appears within $3 lines after the anchor line.
adjacent_after() {
    local anchor="$1" pattern="$2" window="$3"
    awk -v anchor="$anchor" -v pat="$pattern" -v win="$window" '
        index($0, anchor) { want = 1; left = win }
        want {
            left--
            if (index($0, pat)) { found = 1; exit }
            if (left <= 0) exit
        }
        END { exit(found ? 0 : 1) }
    ' "$HELPER" || fail "no '$pattern' within $window lines after '$anchor'"
}

# Every §2.2 site: the emit call rides the site's changed verdict, adjacent to
# the site's own status/note marker.
adjacent_after 'msg_log numlock-pending-reboot' \
    'repair_reboot_required_emit numlock ' 6
adjacent_after 'msg_log dm-staged-completion' \
    'display_manager_reboot_transition_outcome ' 8
adjacent_after 'repair_change_status efi-reorder changed' \
    'repair_reboot_required_emit boot-entry-save ' 8
adjacent_after 'repair_change_status efi-delete changed' \
    'repair_reboot_required_emit boot-entry-save ' 8
adjacent_after 'repair_change_status efi-rename changed' \
    'repair_reboot_required_emit boot-entry-save ' 8
adjacent_after 'repair_change_status grub-reorder changed' \
    'repair_reboot_required_emit boot-entry-save ' 8
# The kernel remedy emits (install-prior-kernel + the standalone switch).
grep -q 'repair_reboot_required_emit kernels "the prior compatible kernel $cand"' "$HELPER" \
    || fail 'the prior-kernel install remedy must emit the kernels marker'
grep -q 'repair_reboot_required_emit kernels "the next-boot default now boots the prior compatible kernel $cand"' "$HELPER" \
    || fail 'the standalone next-boot-default switch must emit the kernels marker'
# The input/network menu emits gate on the reboot_pending + changed verdict (D4).
grep -q 'if (( reboot_pending == 1 )) && \[\[ "${REPAIR_CHANGE_STATUS_LAST_STATE:-}" == changed \]\]; then' "$HELPER" \
    || fail 'the input/network menu marker must gate on reboot_pending + the changed verdict'
grep -q 'repair_reboot_required_emit input-devices ' "$HELPER" \
    || fail 'the input menu marker call is missing'
grep -q 'repair_reboot_required_emit network ' "$HELPER" \
    || fail 'the network menu marker call is missing'
# The DM switch and the numlock no-op short-circuits stay marker-free (D4).
grep -q 'repair_reboot_required_emit display-switch ' "$HELPER" \
    || fail 'the display-switch marker call is missing'
# The minimal-label generalization (the user's 2026-12-11 ruling, the
# round-16 display-switch shape applied to EVERY record): the emitter is
# DETAIL-ONLY — the scope clauses are gone (the GUI's "Reboot required
# for …" prefix carries the landing promise and the clauses rode
# untranslated English through the German UI), and the generic per-repair
# artifact phrases are gone too (the repair name names the repair; the
# artifacts live in the transcript + the diagnostics).  A real identifier
# (the kernel version, the display manager name) stays in the detail.
if grep -q 'takes effect at the next reboot/login of the running host' "$HELPER"; then
    fail 'the emitter must NOT carry the HOST scope clause anymore (the minimal-label ruling)'
fi
if grep -q "takes effect at the repair target's next boot" "$HELPER"; then
    fail 'the emitter must NOT carry the TARGET scope clause anymore (the minimal-label ruling)'
fi
grep -q 'repair_reboot_required_emit display-switch "\$detail"' "$HELPER" \
    || fail 'the display-switch record must carry its action naming as the detail'

# ---------------------------------------------------------------------------
# Behavioural harness
# ---------------------------------------------------------------------------
sandbox="$(mktemp -d)"
trap 'rm -rf -- "$sandbox"' EXIT

source <(sed '/^main "$@"/d' "$HELPER")
trap - EXIT INT TERM HUP

fake_root="$sandbox/root"
mkdir -p "$fake_root"
TARGET_ROOT="$fake_root"
RUNNING_HOST_MODE=0
SESSION_DIR="$sandbox/session"
SESSION_LOG="$sandbox/session.log"
mkdir -p "$SESSION_DIR"
: > "$SESSION_LOG"
DPKG_PATH_OWNER_INDEX=""

run_selected_chroot() { return 0; }
run_chroot_try_display() { CHROOT_TRY_RC=0; CHROOT_TRY_OUTPUT=''; return 0; }
run_chroot_try() { CHROOT_TRY_RC=0; CHROOT_TRY_OUTPUT=''; return 0; }
profile_target_backends() {
    TARGET_DISTRO_FAMILY=debian
    TARGET_PACKAGE_MANAGERS=(apt/dpkg)
    TARGET_PACKAGE_MANAGER=apt/dpkg
    TARGET_SERVICE_MANAGERS=(systemd)
    TARGET_SERVICE_MANAGER=systemd
    TARGET_DISPLAY_BACKEND=systemd
    TARGET_INITRAMFS_BACKENDS=(initramfs-tools)
    TARGET_INITRAMFS_BACKEND=initramfs-tools
    TARGET_LOGGING_BACKEND=journald
    TARGET_BOOTLOADER_BACKEND=grub
    TARGET_ESP_MOUNT=unresolved
    TARGET_KERNEL_LAYOUT='versioned vmlinuz-* kernels'
    TARGET_REPAIR_BACKEND='Debian/APT'
}
preflight_package_manager_not_interrupted() { return 0; }
prepare_target() { :; }
prepare_running_host() { :; }
shell_interactive_ready() { return 1; }
shell_interactive_enabled() { [[ "${BOOT_BITCH_SESSION_PROTOCOL:-0}" == 1 ]]; }
interactive_menu_scoped_regen() { :; }

# ---- the emitter unit -------------------------------------------------------
# The minimal-label ruling (the user's 2026-12-11): EVERY record is
# detail-only — the scope clause and the em-dash tail are gone, and the
# emitted shape is IDENTICAL in host and target mode (the GUI routes by
# the run's scope, never by parsing wording).
out="$(repair_reboot_required_emit numlock 'the change takes effect at boot')"
[[ "$out" == 'Repair reboot required: numlock|the change takes effect at boot' ]] \
    || fail "emitter shape: [$out]"
RUNNING_HOST_MODE=1
out="$(repair_reboot_required_emit kernels 'a kernel change')"
[[ "$out" == 'Repair reboot required: kernels|a kernel change' ]] \
    || fail "emitter host-mode shape (the tail must be gone): [$out]"
out="$(repair_reboot_required_emit numlock 'the change takes effect at boot')"
[[ "$out" == 'Repair reboot required: numlock|the change takes effect at boot' ]] \
    || fail "emitter host-mode parity (no scope clause): [$out]"
RUNNING_HOST_MODE=0
out="$(repair_reboot_required_emit kernels $'line1\nline2\tmore')"
[[ "$out" == 'Repair reboot required: kernels|line1 line2 more' ]] \
    || fail "emitter detail sanitization: [$out]"
# The detail-bearing records keep ONLY their informative specifics — the
# action naming (the display switch) and the real identifier (the kernel
# version) — with no tail appended.
out="$(repair_reboot_required_emit display-switch 'the display manager switch to SDDM')"
[[ "$out" == 'Repair reboot required: display-switch|the display manager switch to SDDM' ]] \
    || fail "emitter display-switch shape: [$out]"
out="$(repair_reboot_required_emit kernels 'the prior compatible kernel 7.2.12+deb14-amd64')"
[[ "$out" == 'Repair reboot required: kernels|the prior compatible kernel 7.2.12+deb14-amd64' ]] \
    || fail "emitter kernels identifier shape: [$out]"
# The empty-detail record (the generic-detail drop): the line stays a
# single machine-parseable record with the empty detail after the pipe.
out="$(repair_reboot_required_emit initramfs '')"
[[ "$out" == 'Repair reboot required: initramfs|' ]] \
    || fail "emitter empty-detail shape: [$out]"
out="$(repair_reboot_required_emit '' whatever)"
[[ -z "$out" ]] || fail 'an empty key must emit nothing'
out="$(repair_reboot_required_clear display-switch)"
[[ "$out" == 'Repair reboot required clear: display-switch' ]] \
    || fail "clear emitter shape: [$out]"
out="$(repair_reboot_required_clear '')"
[[ -z "$out" ]] || fail 'an empty clear key must emit nothing'

# ---- numlock_mechanism_present: the any-vs-all span (0.2.35 fix) -----------
# The per-image loop must require EVERY installed kernel image to carry the
# payload — one carrying + one stale must FAIL (the apply path then rebuilds
# the stale image), all-carrying early-exits, and zero images fail closed.
# The REAL sourced function is driven (not stubbed) via a fake lister.
numlock_any_root="$sandbox/numlock-all"
mkdir -p "$numlock_any_root/etc/initramfs-tools/hooks" \
         "$numlock_any_root/etc/initramfs-tools/scripts/init-top" \
         "$numlock_any_root/boot"
printf 'x' > "$numlock_any_root/etc/initramfs-tools/hooks/bb-numlock"
printf 'x' > "$numlock_any_root/etc/initramfs-tools/scripts/init-top/bb-numlock"
TARGET_ROOT="$numlock_any_root"
TARGET_INITRAMFS_BACKEND=initramfs-tools
TARGET_SERVICE_MANAGER=systemd
# The lister ladder: a shell function satisfies `command -v lsinitramfs`, and
# the payload line is emitted only for the "carries" image (the stale image
# lists something else).
lsinitramfs() { [[ "$1" == *carries* ]] && printf 'usr/libexec/boot-bitch/numlock-on\n'; }
touch "$numlock_any_root/boot/initrd.img-1.0-carries" \
      "$numlock_any_root/boot/initrd.img-2.0-stale"
if numlock_mechanism_present; then
    fail 'numlock_mechanism_present must FAIL while one image lacks the payload'
fi
# Both images carrying -> the already-enabled early-exit.
mv "$numlock_any_root/boot/initrd.img-2.0-stale" \
   "$numlock_any_root/boot/initrd.img-2.0-carries"
numlock_mechanism_present \
    || fail 'numlock_mechanism_present must PASS when every image carries the payload'
# Zero images -> fail closed (nothing to prove, nothing proven).
rm -f "$numlock_any_root/boot/initrd.img-1.0-carries" \
      "$numlock_any_root/boot/initrd.img-2.0-carries"
if numlock_mechanism_present; then
    fail 'numlock_mechanism_present must FAIL closed on zero installed images'
fi
unset -f lsinitramfs
TARGET_ROOT="$fake_root"

# ---- numlock: the changed apply emits; the no-op does not -------------------
numlock_payload_path() { printf '%s\n' "$sandbox/numlock-on"; }
touch "$sandbox/numlock-on"
chmod +x "$sandbox/numlock-on"
numlock_unavailable_reason() { return 0; }
numlock_propagation_drop_evidenced() { return 1; }
numlock_boot_decrypt_prompt() { return 1; }
numlock_integrate_initramfs_tools() { :; }
adaptive_initramfs_repair() { :; }
numlock_mechanism_present_calls=0
numlock_mechanism_present() {
    numlock_mechanism_present_calls=$((numlock_mechanism_present_calls + 1))
    (( numlock_mechanism_present_calls == 1 )) && return 1
    return 0
}
numlock_out="$(run_numlock_repair)"
grep -q '^Repair reboot required: numlock|$' <<<"$numlock_out" \
    || fail "the numlock changed apply must emit the minimal-label marker (got: $numlock_out)"
grep -q '^Repair change status numlock: changed$' <<<"$numlock_out" \
    || fail 'the numlock apply must report changed'
# The already-enabled no-op short-circuit emits no marker (D4).
numlock_mechanism_present() { return 0; }
numlock_out="$(run_numlock_repair)"
if grep -q '^Repair reboot required: ' <<<"$numlock_out"; then
    fail "the numlock already-enabled no-op must emit no marker (got: $numlock_out)"
fi
grep -q 'unchanged|reason:numlock-already-enabled' <<<"$numlock_out" \
    || fail 'the numlock no-op must report the already-enabled verdict'

# ---- input menu: changed include-initramfs emits; the no-op does not --------
BOOT_BITCH_SESSION_PROTOCOL=1
BOOT_BITCH_SESSION_REQUEST=""
INPUT_BASELINE_B64="eA=="
helper_menu_prompt() {
    local calls
    calls="$(cat "$sandbox/prompt-calls" 2>/dev/null || printf '0')"
    calls=$((calls + 1))
    printf '%s' "$calls" > "$sandbox/prompt-calls"
    # Round 3 (G1): the include-initramfs action is M-class — record 1 is
    # the menu, record 2 the dispatch-level CONFIRM (accepted), later
    # records abort the re-display.
    if (( calls == 1 )); then HELPER_MENU_ANSWER="${MENU_ANSWER:-1}"; elif (( calls == 2 )); then HELPER_MENU_ANSWER="y"; else HELPER_MENU_ANSWER="0"; fi
    return 0
}
parse_cached_input_inventory() { :; }
input_collect_evidence() { :; }
input_reverify() { :; }
input_state_calls=0
# The menu re-renders read the state through a command substitution (a fork),
# so the stub's call counter must live in a file, not a shell variable.
input_evidence_state() {
    local calls
    calls="$(cat "$sandbox/input-state-calls" 2>/dev/null || printf '0')"
    calls=$((calls + 1))
    printf '%s' "$calls" > "$sandbox/input-state-calls"
    if (( calls == 1 )); then
        printf 'keyboard unavailable at decrypt prompt\n'
    else
        printf 'input verified\n'
    fi
}
input_include_initramfs_delta() {
    local state="$1"
    [[ "$state" == "keyboard unavailable at decrypt prompt" ]] && printf 'atkbd\n'
    return 0
}
input_menu_inclusion_evidence() { :; }
input_repair_verify() {
    repair_change_status input-devices "unchanged|$(reason input-verified)"
    return 0
}
input_repair_include_initramfs() {
    repair_change_status input-devices "${INPUT_INCLUDE_STUB_STATE:-changed}"
    return 0
}
INPUT_INCLUDE_STUB_STATE=changed
rm -f "$sandbox/prompt-calls" "$sandbox/input-state-calls"
input_out="$(input_interactive_menu 2>/dev/null || true)"
grep -q '^Repair reboot required: input-devices|$' <<<"$input_out" \
    || fail "the changed input include-initramfs must emit the minimal-label marker (got: $input_out)"
# The unchanged no-op emits no marker (D4).
INPUT_INCLUDE_STUB_STATE='unchanged|reason:input-no-op'
rm -f "$sandbox/input-state-calls" "$sandbox/prompt-calls"
input_out="$(input_interactive_menu 2>/dev/null || true)"
if grep -q '^Repair reboot required: ' <<<"$input_out"; then
    fail "the input unchanged no-op must emit no marker (got: $input_out)"
fi
grep -q 'input-no-op' <<<"$input_out" \
    || fail 'the input no-op verdict must be carried'

# ---- network menu: changed include-initramfs emits; the no-op does not ------
INPUT_BASELINE_B64=""
NETWORK_BASELINE_B64="eA=="
NETWORK_FAILURE_CLASS=module-blacklisted
network_parse_baseline() { :; }
parse_cached_network_inventory() { :; }
network_collect_evidence() { :; }
network_reverify() { :; }
network_state_calls=0
# File-backed counter (the command-substitution fork discipline, as above).
network_evidence_state() {
    local calls
    calls="$(cat "$sandbox/network-state-calls" 2>/dev/null || printf '0')"
    calls=$((calls + 1))
    printf '%s' "$calls" > "$sandbox/network-state-calls"
    if (( calls == 1 )); then
        printf 'network unavailable (module-blacklisted)\n'
    else
        printf 'network verified\n'
    fi
}
network_include_initramfs_delta() { :; }
network_menu_inclusion_evidence() { :; }
network_repair_verify() {
    repair_change_status network "unchanged|$(reason network-verified)"
    return 0
}
network_repair_remove_blacklist() {
    repair_change_status network "${NETWORK_INCLUDE_STUB_STATE:-changed}"
    return 0
}
NETWORK_INCLUDE_STUB_STATE=changed
rm -f "$sandbox/prompt-calls" "$sandbox/network-state-calls"
network_out="$(network_interactive_menu 2>/dev/null || true)"
grep -q '^Repair reboot required: network|$' <<<"$network_out" \
    || fail "the changed network include-initramfs must emit the minimal-label marker (got: $network_out)"
NETWORK_INCLUDE_STUB_STATE='unchanged|reason:network-no-op'
rm -f "$sandbox/network-state-calls" "$sandbox/prompt-calls"
network_out="$(network_interactive_menu 2>/dev/null || true)"
if grep -q '^Repair reboot required: ' <<<"$network_out"; then
    fail "the network unchanged no-op must emit no marker (got: $network_out)"
fi
grep -q 'network-no-op' <<<"$network_out" \
    || fail 'the network no-op verdict must be carried'

# ---- network menu HOST ARM (the W4 shape, the c2fded6 re-verification ------
# ---- gap): the FIRST render evaluates the W4 note guard before `choice` ----
# ---- is assigned, so the host session must survive the unset guard, reach --
# ---- the menu, and render the host wording (module-load/remove-blacklist ---
# ---- write the module config only on the running host — the initramfs ------
# ---- rebuild is target-only there).  The unset-variable death is an -------
# ---- immediate uncatchable shell exit, so the drive's rc is asserted -------
# ---- explicitly (a dead first render leaves the menu log empty). -----------
RUNNING_HOST_MODE=1
NETWORK_INCLUDE_STUB_STATE=changed
: > "$sandbox/network-menu-log"
helper_menu_prompt() {
    printf '%s\n' "$1" >> "$sandbox/network-menu-log"
    local calls
    calls="$(cat "$sandbox/prompt-calls" 2>/dev/null || printf '0')"
    calls=$((calls + 1))
    printf '%s' "$calls" > "$sandbox/prompt-calls"
    # Record 1 the menu, record 2 the dispatch-level CONFIRM (accepted),
    # later records abort the re-display (the walk-through shape above).
    if (( calls == 1 )); then HELPER_MENU_ANSWER="${MENU_ANSWER:-1}"; elif (( calls == 2 )); then HELPER_MENU_ANSWER="y"; else HELPER_MENU_ANSWER="0"; fi
    return 0
}
rm -f "$sandbox/prompt-calls" "$sandbox/network-state-calls"
set +e
network_out="$(network_interactive_menu 2>/dev/null)"
drive_rc=$?
set -e
if (( drive_rc != 0 )); then
    fail "the host network menu session must survive the first render (rc=$drive_rc; the unset-choice W4 class): [$(tr '\n' '|' < "$sandbox/network-menu-log" 2>/dev/null)]"
fi
grep -q '^Network repair:$' "$sandbox/network-menu-log" \
    || fail "the host network menu first render must reach the menu (got: [$(tr '\n' '|' < "$sandbox/network-menu-log" 2>/dev/null)])"
grep -q '^Repair reboot required: network|$' <<<"$network_out" \
    || fail "the changed host remove-blacklist must emit the host W4 minimal-label marker (got: $network_out)"
grep -q '^Note: network-module changes take effect on the next boot — reboot to verify the fix\.$' "$sandbox/network-menu-log" \
    || fail "the host W4 in-window note must name the module change alone (got: [$(tr '\n' '|' < "$sandbox/network-menu-log" 2>/dev/null)])"
RUNNING_HOST_MODE=0

# ---- kernels: the prior-kernel install emits; the no-op does not ------------
# The per-backend install dispatch (F-G) keys off the detected package
# manager; the stubs below model the apt/dpkg branch.
TARGET_PACKAGE_MANAGER=apt/dpkg
TARGET_PACKAGE_MANAGERS=(apt/dpkg)
dkms_incompat_for_kernel() { printf 'zfs-dkms 2.4.4\tkernel=x\n'; }
dkms_incompat_bound_for_kernel() { printf '7.2\n'; }
dkms_incompat_prior_kernel_candidate() { printf '7.2.12+deb14-amd64\n'; }
dkms_incompat_prior_kernel_boot_default_availability() { printf 'available\n'; }
dkms_incompat_remedy_confirm() { return 0; }
dkms_incompat_prior_kernel_boot_default_ensure() { printf 'boot-default-switched\n'; }
prior_kernel_switch_reason_words() { :; }
safe_apt_install_packages() {
    SAFE_APT_INSTALL_NO_CHANGES="${SAFE_APT_INSTALL_NO_CHANGES_STUB:-0}"
    :
}
SAFE_APT_INSTALL_NO_CHANGES_STUB=0
kernel_out="$(dkms_incompat_remedy_install_prior_kernel 7.3.4-tuxedo-amd64 kernels)"
grep -q '^Repair reboot required: kernels|the prior compatible kernel 7.2.12+deb14-amd64$' <<<"$kernel_out" \
    || fail "the prior-kernel install must emit the kernels marker with the real identifier (got: $kernel_out)"
SAFE_APT_INSTALL_NO_CHANGES_STUB=1
kernel_out="$(dkms_incompat_remedy_install_prior_kernel 7.3.4-tuxedo-amd64 kernels)"
if grep -q '^Repair reboot required: ' <<<"$kernel_out"; then
    fail "the install no-op must emit no marker (got: $kernel_out)"
fi
grep -q 'unchanged|reason:install-package-no-op' <<<"$kernel_out" \
    || fail 'the install no-op must report the no-op verdict'
# The standalone next-boot-default switch emits on the changed switch only.
SAFE_APT_INSTALL_NO_CHANGES_STUB=0
dkms_incompat_prior_kernel_resolved() { printf '7.2.12+deb14-amd64\n'; }
dkms_incompat_prior_kernel_installed() { return 0; }
dkms_incompat_prior_kernel_boot_default_ensure() { printf 'boot-default-switched\n'; }
kernel_out="$(dkms_incompat_remedy_switch_prior_boot_default 7.3.4-tuxedo-amd64 kernels)"
grep -q '^Repair reboot required: kernels|the next-boot default now boots the prior compatible kernel 7.2.12+deb14-amd64$' <<<"$kernel_out" \
    || fail "the changed boot-default switch must emit the kernels marker with the real identifier (got: $kernel_out)"
# The already-correct switch is a genuine no-op: no reboot marker, and the
# honest unchanged verdict (the round-2 make-default no-op honesty).
dkms_incompat_prior_kernel_boot_default_ensure() { printf 'boot-default-switched|already-correct\n'; }
kernel_out="$(dkms_incompat_remedy_switch_prior_boot_default 7.3.4-tuxedo-amd64 kernels)"
if grep -q '^Repair reboot required: ' <<<"$kernel_out"; then
    fail "the already-correct switch must emit no marker (got: $kernel_out)"
fi
grep -q 'unchanged|reason:boot-default-already-correct|param:7.2.12+deb14-amd64' <<<"$kernel_out" \
    || fail "the already-correct switch must report the honest unchanged verdict (got: $kernel_out)"
dkms_incompat_prior_kernel_boot_default_ensure() { printf 'reason:no-grubenv\n'; }
prior_kernel_switch_reason_words() { printf 'no-grubenv\n'; }
kernel_out="$(dkms_incompat_remedy_switch_prior_boot_default 7.3.4-tuxedo-amd64 kernels)"
if grep -q '^Repair reboot required: ' <<<"$kernel_out"; then
    fail "the unavailable switch must emit no marker (got: $kernel_out)"
fi
grep -q 'unchanged|reason:prior-kernel-boot-default-unavailable' <<<"$kernel_out" \
    || fail 'the unavailable switch must report the honest unchanged verdict'

# ---- kernels: the install-no-switch completion (the user's standard-kernel
# model): the prior-kernel install just installs — no next-boot default switch
# rides it (the manual Make Standard / Boot into it action is the only switch).
# On a UKI-primary layout the completion names BOTH facts (the install + the
# primary UKI's still-embedded kernel); a non-UKI layout names the install with
# the Make Standard pointer.
SAFE_APT_INSTALL_NO_CHANGES_STUB=0
dkms_incompat_for_kernel() { printf 'zfs-dkms 2.4.4\tkernel=x\n'; }
prior_kernel_switch_reason_words() { :; }
is_tuxedo_uki_layout() { return 0; }
tuxedo_uki_current_embedded_kernel() { printf '7.3.9-tuxedo-amd64\n'; }
kernel_out="$(dkms_incompat_remedy_install_prior_kernel 7.3.4-tuxedo-amd64 kernels)"
grep -q 'changed|reason:prior-kernel-installed-uki|param:7.2.12+deb14-amd64|param:7.3.9-tuxedo-amd64' <<<"$kernel_out" \
    || fail "the UKI-primary prior-kernel install must carry the install + still-embedded-kernel reason (got: $kernel_out)"
if grep -q 'reason:prior-kernel-installed-default' <<<"$kernel_out"; then
    fail "the install must NOT carry the -default (switch) reason anymore (got: $kernel_out)"
fi
if grep -q 'reason:prior-kernel-installed|' <<<"$kernel_out"; then
    fail "the UKI-primary install must not carry the plain (non-UKI) install reason (got: $kernel_out)"
fi
# The reboot marker stays (the installed kernel takes effect once booted) and
# names the identifier.
grep -q '^Repair reboot required: kernels|the prior compatible kernel 7.2.12+deb14-amd64$' <<<"$kernel_out" \
    || fail "the UKI-primary prior-kernel install must keep the identifier reboot marker (got: $kernel_out)"

# The general (no-incompatibility-evidence) install-prior on UKI-primary
# carries the same install + still-embedded-kernel honesty.
dkms_incompat_for_kernel() { return 0; }
kernel_install_prior_resolved() { printf '7.2.12+deb14-amd64\tlinux-image-7.2.12+deb14-amd64\n'; }
kernel_out="$(dkms_incompat_remedy_install_prior_kernel 7.3.4-tuxedo-amd64 kernels)"
grep -q 'changed|reason:prior-kernel-general-installed-uki|param:7.2.12+deb14-amd64|param:7.3.9-tuxedo-amd64' <<<"$kernel_out" \
    || fail "the UKI-primary general install-prior must carry the install + still-embedded-kernel reason (got: $kernel_out)"

# A non-UKI layout names the install with the Make Standard pointer (no
# switch — the install never writes the saved_entry).
is_tuxedo_uki_layout() { return 1; }
dkms_incompat_for_kernel() { printf 'zfs-dkms 2.4.4\tkernel=x\n'; }
kernel_out="$(dkms_incompat_remedy_install_prior_kernel 7.3.4-tuxedo-amd64 kernels)"
grep -q 'changed|reason:prior-kernel-installed|param:7.2.12+deb14-amd64' <<<"$kernel_out" \
    || fail "the non-UKI prior-kernel install must report the plain install reason (got: $kernel_out)"
if grep -q 'reason:prior-kernel-installed-default' <<<"$kernel_out"; then
    fail "the non-UKI install must NOT carry a -default (switch) reason (got: $kernel_out)"
fi

echo 'reboot-required-contract: PASS'
