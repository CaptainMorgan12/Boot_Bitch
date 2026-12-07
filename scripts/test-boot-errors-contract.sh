#!/usr/bin/env bash
# Boot errors (`errors` diagnostic) shared boot-failure classification
# contract.  The `errors` diagnostic is the canonical place for boot-failure
# evidence: `boot_failure_classification()` is the single shared classifier
# that reads the session journal cache and sets BOOT_REACHED +
# BOOT_FAILURE_MARKERS, `diagnostic_errors()` emits them, and the GPU capability
# gate consumes the same BOOT_REACHED instead of re-deriving it.
#
# Static wiring plus a behavioural harness that sources the helper without main
# and stubs only the read-only journal cache.  No real block device, package
# manager or journalctl is ever touched.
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
grep -q '^boot_failure_classification()' "$HELPER" \
    || fail 'helper is missing boot_failure_classification()'
grep -q '^diagnostic_errors()' "$HELPER" \
    || fail 'helper is missing diagnostic_errors()'
grep -q 'BOOT_REACHED="grub"' "$HELPER" \
    || fail 'BOOT_REACHED must default to grub'
grep -q "printf 'Boot reached: %s" "$HELPER" \
    || fail 'diagnostic_errors must emit a Boot reached: line'
grep -q "printf 'Boot failure markers:" "$HELPER" \
    || fail 'diagnostic_errors must emit a Boot failure markers: line'
# The classifier must reuse the existing session journal cache, never spawn a
# fresh journalctl.  It reads the boot HEAD slice (the earliest entries), not
# the newest-entry window, because the boot-complete markers land in the first
# couple of minutes and fall outside the newest-1600 tail on a long boot.
# (Round 17: the classifier consumes the once-per-run filtered-slice cache
# evidence_journal_filtered head-4000, which pipes
# journal_cached_boot_head_lines through the cancel guard and the
# boot-relevant filter byte-identically.)
grep -q 'evidence_journal_filtered head-4000' "$HELPER" \
    || fail 'the classifier must read the shared session journal head cache'
grep -q '^evidence_journal_filtered()' "$HELPER" \
    || fail 'helper is missing evidence_journal_filtered()'
grep -q '^journal_cached_boot_head_lines()' "$HELPER" \
    || fail 'helper is missing journal_cached_boot_head_lines()'
grep -q 'boot-head-4000.json' "$HELPER" \
    || fail 'the journal cache must capture the earliest boot entries as boot-head-4000.json'
grep -q '^non_systemd_current_boot_syslog_lines()' "$HELPER" \
    || fail 'helper is missing non_systemd_current_boot_syslog_lines()'
grep -q 'non_systemd_current_boot_syslog_lines' "$HELPER" \
    || fail 'the classifier must consume the current-boot syslog slice on the non-journald path'

# ---------------------------------------------------------------------------
# Behavioural harness
# ---------------------------------------------------------------------------
sandbox="$(mktemp -d)"
cleanup_sandbox() { rm -rf -- "$sandbox"; }
trap cleanup_sandbox EXIT

fake_root="$sandbox/root"
mkdir -p "$fake_root/var/log/journal"

source <(sed '/^main "$@"/d' "$HELPER")
trap - EXIT INT TERM HUP

JOURNAL_FIXTURE="$sandbox/journal.txt"
journal_cached_boot_head_lines() { head -n "${1:-4000}" "$JOURNAL_FIXTURE" 2>/dev/null || true; }
journal_boot_relevant_filter() { cat; }
non_journald_log_fallback_ready() { return 1; }
non_systemd_raw_log_lines() { :; }
target_logging_backend() { printf 'journald\n'; }
target_journal_evidence_present() { return 0; }

TARGET_ROOT="$fake_root"
RUNNING_HOST_MODE=0
SESSION_DIR="$sandbox/session"
SESSION_LOG="$sandbox/session.log"
mkdir -p "$SESSION_DIR"
: > "$SESSION_LOG"

# classify <snippet>: feed a hand-crafted journal snippet through the shared
# classifier and print "BOOT_REACHED|BOOT_FAILURE_MARKERS".  Round 17: the
# per-run evidence cache (the once-per-run filtered journal slice) is reset
# per scenario exactly like the classification memo — each scenario models a
# different journal state within one process.
classify() {
    BOOT_FAILURE_CLASSIFIED=0
    evidence_cache_invalidate
    printf '%s\n' "$1" > "$JOURNAL_FIXTURE"
    boot_failure_classification
    printf '%s|%s\n' "$BOOT_REACHED" "$BOOT_FAILURE_MARKERS"
}

expect() {
    local name="$1" snippet="$2" want_reached="$3" want_markers="$4" got
    got="$(classify "$snippet")"
    [[ "$got" == "${want_reached}|${want_markers}" ]] \
        || fail "$name: got '$got', want '${want_reached}|${want_markers}'"
}

# desktop: the graphical session marker is the highest reached level.
expect desktop \
    'Oct 04 10:00:00 host systemd: Reached target Graphical Interface.' \
    'desktop' ''

# login-manager: a display manager started but no desktop session yet.
expect login-manager \
    'Oct 04 10:00:00 host systemd: Started Simple Desktop Display Manager.' \
    'login-manager' ''

# tty: multi-user reached but not graphical -> tty-only marker.
expect tty \
    'Oct 04 10:00:00 host systemd: Reached target Multi-User System.' \
    'tty' 'tty-only'

# kernel: only the kernel/command-line marker is present.
expect kernel \
    'Oct 04 10:00:00 host kernel: Linux version 6.8.0-123' \
    'kernel' ''

# grub: no boot evidence -> the fail-closed default.
expect grub \
    '' \
    'grub' ''

# emergency-shell: dropped to the emergency shell.
expect emergency-shell \
    'Oct 04 10:00:00 host systemd: Welcome to emergency mode.' \
    'grub' 'emergency-shell'

# nomodeset: kernel cmdline evidence -> graphics-save-mode (and kernel reached).
expect nomodeset \
    'Oct 04 10:00:00 host kernel: Command line: BOOT_IMAGE=/vmlinuz root=/dev/sda1 nomodeset' \
    'kernel' 'graphics-save-mode'

# rescue: an obvious rescue-shell marker.
expect rescue \
    'Oct 04 10:00:00 host systemd: Started Rescue Shell.' \
    'grub' 'rescue'

# combined markers: tty-only plus nomodeset, comma-joined deterministically.
expect tty-nomodeset \
    $'Oct 04 10:00:00 host systemd: Reached target Multi-User System.\nOct 04 10:00:00 host kernel: Command line: BOOT_IMAGE=/vmlinuz root=/dev/sda1 nomodeset' \
    'tty' 'graphics-save-mode,tty-only'

# rsyslog unit-interpolated forms: systemd interpolates the unit name into the
# message ("graphical.target - Graphical Interface." / "gdm.service - GNOME
# Display Manager." / "systemd-logind.service - User Login Management."), not
# the short journald form.  Both forms must classify identically.
expect desktop-rsyslog \
    'Oct 04 10:00:00 host systemd: Reached target graphical.target - Graphical Interface.' \
    'desktop' ''

expect login-manager-rsyslog \
    'Oct 04 10:00:00 host systemd: Started gdm.service - GNOME Display Manager.' \
    'login-manager' ''

expect tty-rsyslog \
    'Oct 04 10:00:00 host systemd: Reached target multi-user.target - Multi-User System.' \
    'tty' 'tty-only'

expect tty-rsyslog-logind \
    'Oct 04 10:00:00 host systemd: Started systemd-logind.service - User Login Management.' \
    'tty' 'tty-only'

# ---- head slice: a boot longer than 1600 entries ----------------------------
# The boot-complete markers live in the earliest entries (first couple of
# minutes), outside the newest-1600 tail on a long boot.  The classifier must
# read the boot head slice so the marker is still visible and the boot is
# classified desktop, not the grub default.
HEAD_SLICE_FIXTURE="$sandbox/head-slice.txt"
{
    printf '%s\n' 'Oct 04 10:00:00 host systemd: Reached target Graphical Interface.'
    i=0
    while (( i < 2000 )); do
        printf '%s\n' "Oct 04 10:00:01 host systemd: filler-$i.service: line $i"
        (( i += 1 ))
    done
} > "$HEAD_SLICE_FIXTURE"
if grep -q 'Reached target Graphical Interface' <<<"$(tail -n 1600 "$HEAD_SLICE_FIXTURE" 2>/dev/null)"; then
    fail 'head-slice fixture: boot marker unexpectedly inside the newest-1600 tail'
fi
grep -q 'Reached target Graphical Interface' <<<"$(head -n 4000 "$HEAD_SLICE_FIXTURE" 2>/dev/null)" \
    || fail 'head-slice fixture: boot marker missing from the 4000-entry head slice'

journal_cached_boot_head_lines() { head -n "${1:-4000}" "$HEAD_SLICE_FIXTURE" 2>/dev/null || true; }
BOOT_FAILURE_CLASSIFIED=0
evidence_cache_invalidate
boot_failure_classification
[[ "$BOOT_REACHED" == desktop ]] \
    || fail "head slice: boot beyond the 1600-entry tail classified '$BOOT_REACHED', want 'desktop'"
[[ -z "$BOOT_FAILURE_MARKERS" ]] \
    || fail "head slice: unexpected boot failure markers '$BOOT_FAILURE_MARKERS'"

# ---- diagnostic_errors emits the shared classification ----------------------
ERRORS_FIXTURE="$sandbox/errors-journal.txt"
printf '%s\n' \
    'Oct 04 10:00:00 host systemd: Reached target Graphical Interface.' \
    'Oct 04 10:00:01 host systemd: unit.service: Failed with result timeout.' \
    > "$ERRORS_FIXTURE"

# Re-route the classifier's journal read to the errors fixture and stub the
# error-priority pipeline pieces diagnostic_errors uses.
journal_cached_boot_head_lines() { head -n "${1:-4000}" "$ERRORS_FIXTURE" 2>/dev/null || true; }
journal_cached_error_lines() { :; }
journal_current_boot_actionable() { cat; }
collapse_similar_journal_lines() { cat; }
diagnostic_package_manager_logs() { :; }
target_journal_evidence_present() { return 0; }
profile_target_backends() { TARGET_LOGGING_BACKEND=journald; }

out="$(diagnostic_errors)"
grep -q '^Boot reached: desktop$' <<<"$out" \
    || fail "diagnostic_errors must emit 'Boot reached: desktop'; got: $out"
grep -q '^Boot failure markers: none$' <<<"$out" \
    || fail "diagnostic_errors must emit 'Boot failure markers: none' when clean; got: $out"

# ---- freeze-signature evidence (the TUXEDO freeze hunt) --------------------
# The boot-history diagnostic names the freeze class — the nvidia-drm NVKMS
# memory-allocation failure + the compositor EGL/GBM buffer-allocation
# collapse + the abrupt boot end (no shutdown sequence in the boot tail: a
# hard power-off).  Class-level, not vendor-worded: the fixture pins the REAL
# TUXEDO journal line shapes (captured 2026-12-07 from the freeze boots) plus
# the differently-worded same-class variants and the unrelated lines.
# Diagnostic wording only: the signature must NOT add a boot-history failure
# line and must NOT mark the kernel broken (no repair gate consumes it).
FREEZE_SANDBOX="$sandbox/freeze"
mkdir -p "$FREEZE_SANDBOX"
SESSION_DIR="$FREEZE_SANDBOX/session"
mkdir -p "$SESSION_DIR"

# The frozen prior boot (-b -1) in the REAL line shapes: SDDM started
# (login-manager reached — so the classifier alone sees a "fine" boot), the
# real nvidia-drm line ("[drm:nv_drm_gem_alloc_nvkms_memory_ioctl
# [nvidia_drm]] *ERROR* [nvidia-drm] … Failed to allocate NVKMS memory for GEM
# object", SYSLOG_IDENTIFIER "kernel"), the real kwin line ("kwin_scene_opengl:
# Failed to allocate an egl gbm swapchain graphics buffer", identifier
# "kwin_wayland_wrapper"), and the boot ends without a shutdown sequence.
FREEZE_HEAD='{"__REALTIME_TIMESTAMP":"1765000001000000","_HOSTNAME":"host","SYSLOG_IDENTIFIER":"systemd","MESSAGE":"Started sddm.service - Simple Desktop Display Manager."}
{"__REALTIME_TIMESTAMP":"1765000002000000","_HOSTNAME":"host","_TRANSPORT":"kernel","SYSLOG_IDENTIFIER":"kernel","MESSAGE":"Linux version 6.14.4-tuxedo-1 (gcc) #1 SMP"}
{"__REALTIME_TIMESTAMP":"1765000003000000","_HOSTNAME":"host","_TRANSPORT":"kernel","SYSLOG_IDENTIFIER":"kernel","MESSAGE":"[drm:nv_drm_gem_alloc_nvkms_memory_ioctl [nvidia_drm]] *ERROR* [nvidia-drm] [GPU ID 0x00000100] Failed to allocate NVKMS memory for GEM object"}
{"__REALTIME_TIMESTAMP":"1765000004000000","_HOSTNAME":"host","SYSLOG_IDENTIFIER":"kwin_wayland_wrapper","MESSAGE":"kwin_scene_opengl: Failed to allocate an egl gbm swapchain graphics buffer"}'
# The same class, DIFFERENTLY WORDED (the coordinator's 2026-12-07 ruling —
# a reworded line of the same class must fire): the allocation tokens
# re-ordered and a different compositor (gnome-shell) collapsing on gbm.
FREEZE_HEAD_VARIANT='{"__REALTIME_TIMESTAMP":"1765000001000000","_HOSTNAME":"host","SYSLOG_IDENTIFIER":"systemd","MESSAGE":"Started sddm.service - Simple Desktop Display Manager."}
{"__REALTIME_TIMESTAMP":"1765000002000000","_HOSTNAME":"host","_TRANSPORT":"kernel","SYSLOG_IDENTIFIER":"kernel","MESSAGE":"Linux version 6.14.4-tuxedo-1 (gcc) #1 SMP"}
{"__REALTIME_TIMESTAMP":"1765000003000000","_HOSTNAME":"host","_TRANSPORT":"kernel","SYSLOG_IDENTIFIER":"kernel","MESSAGE":"[drm] [nvidia-drm] [GPU ID 0x00000100] allocation of NVKMS GEM memory failed"}
{"__REALTIME_TIMESTAMP":"1765000004000000","_HOSTNAME":"host","SYSLOG_IDENTIFIER":"gnome-shell","MESSAGE":"meta: failed to allocate gbm buffer for output surface"}'
# The same boot without the driver-runtime-state lines (a plain hard
# power-off — no freeze class).
FREEZE_HEAD_PLAIN='{"__REALTIME_TIMESTAMP":"1765000001000000","_HOSTNAME":"host","SYSLOG_IDENTIFIER":"systemd","MESSAGE":"Started sddm.service - Simple Desktop Display Manager."}
{"__REALTIME_TIMESTAMP":"1765000002000000","_HOSTNAME":"host","_TRANSPORT":"kernel","SYSLOG_IDENTIFIER":"kernel","MESSAGE":"Linux version 6.14.4-tuxedo-1 (gcc) #1 SMP"}
{"__REALTIME_TIMESTAMP":"1765000003000000","_HOSTNAME":"host","SYSLOG_IDENTIFIER":"kwin_wayland","MESSAGE":"OpenGL context initialized"}'
# Unrelated lines (must NOT fire): the first carries alloc+memory but NO NVKMS
# token (the class requires the token combination), the second is the REAL
# boot -1 shape that matches the compositor token chain alone — a ghostty
# EGL-extension INFO line — never a collapse, and never enough for the trio.
FREEZE_HEAD_UNRELATED='{"__REALTIME_TIMESTAMP":"1765000001000000","_HOSTNAME":"host","SYSLOG_IDENTIFIER":"systemd","MESSAGE":"Started sddm.service - Simple Desktop Display Manager."}
{"__REALTIME_TIMESTAMP":"1765000002000000","_HOSTNAME":"host","_TRANSPORT":"kernel","SYSLOG_IDENTIFIER":"kernel","MESSAGE":"Linux version 6.14.4-tuxedo-1 (gcc) #1 SMP"}
{"__REALTIME_TIMESTAMP":"1765000003000000","_HOSTNAME":"host","_TRANSPORT":"kernel","SYSLOG_IDENTIFIER":"kernel","MESSAGE":"allocated 262144 KiB of system memory"}
{"__REALTIME_TIMESTAMP":"1765000004000000","_HOSTNAME":"host","SYSLOG_IDENTIFIER":"ghostty","MESSAGE":"info(opengl): EGL extensions=EGL_ANDROID_native_fence_sync EGL_EXT_buffer_age EGL_EXT_create_context EGL_WL_bind_wayland_display EGL_WL_wayland_eglstream"}'
# Abrupt tail in the REAL line shapes: the freeze lines are the last entries,
# no shutdown sequence.
FREEZE_TAIL_ABRUPT='{"__REALTIME_TIMESTAMP":"1765000100000000","_HOSTNAME":"host","_TRANSPORT":"kernel","SYSLOG_IDENTIFIER":"kernel","MESSAGE":"[drm:nv_drm_gem_alloc_nvkms_memory_ioctl [nvidia_drm]] *ERROR* [nvidia-drm] [GPU ID 0x00000100] Failed to allocate NVKMS memory for GEM object"}
{"__REALTIME_TIMESTAMP":"1765000101000000","_HOSTNAME":"host","SYSLOG_IDENTIFIER":"kwin_wayland_wrapper","MESSAGE":"kwin_scene_opengl: Failed to allocate an egl gbm swapchain graphics buffer"}'
# A plain abrupt tail: the boot ends without a shutdown sequence but carries
# NO driver-runtime-state lines.
FREEZE_TAIL_ABRUPT_PLAIN='{"__REALTIME_TIMESTAMP":"1765000100000000","_HOSTNAME":"host","SYSLOG_IDENTIFIER":"systemd","MESSAGE":"Started Session c1 of user guest."}
{"__REALTIME_TIMESTAMP":"1765000101000000","_HOSTNAME":"host","SYSLOG_IDENTIFIER":"dbus-daemon","MESSAGE":"[system] Successfully activated service org.freedesktop.login1"}'
# Clean tail: the shutdown sequence of a properly powered-off boot.
FREEZE_TAIL_CLEAN='{"__REALTIME_TIMESTAMP":"1765000200000000","_HOSTNAME":"host","SYSLOG_IDENTIFIER":"systemd","MESSAGE":"Reached target Shutdown."}
{"__REALTIME_TIMESTAMP":"1765000201000000","_HOSTNAME":"host","SYSLOG_IDENTIFIER":"systemd-shutdown","MESSAGE":"Powering off."}'

FREEZE_HEAD_SERVED="$FREEZE_HEAD"
FREEZE_TAIL_SERVED="$FREEZE_TAIL_ABRUPT"
journalctl() {
    local boot="" n="" arg
    while (( $# > 0 )); do
        case "$1" in
            -b) boot="$2"; shift 2 ;;
            -n) n="$2"; shift 2 ;;
            *) shift ;;
        esac
    done
    [[ "$boot" == "-1" ]] || return 0
    if [[ -n "$n" ]]; then
        printf '%s\n' "$FREEZE_TAIL_SERVED"
    else
        printf '%s\n' "$FREEZE_HEAD_SERVED"
    fi
}
journal_cached_boot_ids() {
    printf '%s\n' '-1 deadbeef0001 Sun 2026-12-06 18:00:00 CET host'
}

freeze_run() {
    BOOT_HISTORY_COLLECTED=0
    BOOT_FAILURE_CLASSIFIED=0
    evidence_cache_invalidate
    diagnostic_errors
}

# A: the frozen boot in the REAL line shapes — the named freeze-signature
# finding, no boot-history failure line (the boot reached login-manager), no
# broken-kernel marking.
FREEZE_HEAD_SERVED="$FREEZE_HEAD"
FREEZE_TAIL_SERVED="$FREEZE_TAIL_ABRUPT"
out="$(freeze_run)"
grep -Fq 'Boot history freeze signature: 6.14.4-tuxedo-1 (boot -1): nvidia-drm NVKMS memory-allocation failure; compositor EGL/GBM buffer-allocation failure; boot ended abruptly (no shutdown sequence)' <<<"$out" \
    || fail "the frozen boot must report the named freeze signature; got: $out"
! grep -q '^Boot history failure:' <<<"$out" \
    || fail "the frozen boot (login-manager reached) must not add a boot-history failure line: $out"
[[ "${#BOOT_HISTORY_FAILED_KERNELS[@]}" -eq 0 ]] \
    || fail "the freeze signature must not mark the kernel broken (no repair gate): ${BOOT_HISTORY_FAILED_KERNELS[*]}"

# A2: the same class DIFFERENTLY WORDED must still fire (the class-level
# patterns are order-tolerant and cover kwin or any Wayland compositor).
FREEZE_HEAD_SERVED="$FREEZE_HEAD_VARIANT"
FREEZE_TAIL_SERVED="$FREEZE_TAIL_ABRUPT"
out="$(freeze_run)"
grep -Fq 'Boot history freeze signature: 6.14.4-tuxedo-1 (boot -1): nvidia-drm NVKMS memory-allocation failure; compositor EGL/GBM buffer-allocation failure; boot ended abruptly (no shutdown sequence)' <<<"$out" \
    || fail "a reworded line of the same class must still fire the freeze signature; got: $out"

# B: the healthy control — the same runtime-state lines but a clean shutdown
# sequence: no freeze signature (the abrupt end is part of the signature).
FREEZE_HEAD_SERVED="$FREEZE_HEAD"
FREEZE_TAIL_SERVED="$FREEZE_TAIL_CLEAN"
out="$(freeze_run)"
! grep -q '^Boot history freeze signature:' <<<"$out" \
    || fail "a cleanly shut-down boot must not report a freeze signature: $out"

# C: the abrupt end alone (a plain hard power-off without the
# driver-runtime-state lines) is not a freeze: positive evidence only.
FREEZE_HEAD_SERVED="$FREEZE_HEAD_PLAIN"
FREEZE_TAIL_SERVED="$FREEZE_TAIL_ABRUPT_PLAIN"
out="$(freeze_run)"
! grep -q '^Boot history freeze signature:' <<<"$out" \
    || fail "an abrupt end without the NVKMS/compositor lines must not report a freeze signature: $out"

# D: unrelated lines must not fire — the token subsets (alloc+memory without
# the NVKMS token; the ghostty EGL-extension INFO line matching the
# compositor chain alone — the real boot -1 shape) never complete the trio,
# even on an abruptly-ended boot.
FREEZE_HEAD_SERVED="$FREEZE_HEAD_UNRELATED"
FREEZE_TAIL_SERVED="$FREEZE_TAIL_ABRUPT_PLAIN"
out="$(freeze_run)"
! grep -q '^Boot history freeze signature:' <<<"$out" \
    || fail "unrelated lines must not report a freeze signature: $out"

# ---- non-journald path: scan the current boot slice, not a fixed tail --------
# On a long-lived messages file the boot markers sit far above a tail window;
# the classifier must scan from the last kernel "Command line:" marker so the
# markers are found without streaming the whole (audit-heavy) file.
CURBOOT_ROOT="$sandbox/curboot-root"
mkdir -p "$CURBOOT_ROOT/var/log"
CURBOOT_MESSAGES="$CURBOOT_ROOT/var/log/messages"
{
    i=0
    while (( i < 6000 )); do
        printf '%s\n' "Oct 03 09:00:00 host audit: AVC avc: denied old-boot-$i"
        (( i += 1 ))
    done
    printf '%s\n' 'Oct 04 10:00:00 host kernel: Command line: BOOT_IMAGE=/vmlinuz root=/dev/sda1'
    printf '%s\n' 'Oct 04 10:00:01 host systemd: Reached target graphical.target - Graphical Interface.'
    i=0
    while (( i < 2000 )); do
        printf '%s\n' "Oct 04 10:00:02 host audit: AVC avc: denied current-boot-$i"
        (( i += 1 ))
    done
} > "$CURBOOT_MESSAGES"

# The slice starts at the kernel command line, discarding the earlier boot's
# audit noise, and still includes the early boot marker.
slice="$(TARGET_ROOT="$CURBOOT_ROOT" non_systemd_current_boot_syslog_lines)"
grep -q '^Oct 04 10:00:00 host kernel: Command line:' <<<"$slice" \
    || fail 'current-boot slice must begin at the kernel Command line: marker'
grep -q 'Reached target graphical.target - Graphical Interface.' <<<"$slice" \
    || fail 'current-boot slice must include the early boot marker'
! grep -q 'old-boot-0' <<<"$slice" \
    || fail 'current-boot slice must discard earlier boots noise'

# The classifier routes the non-journald path through that slice and reaches
# desktop even though the marker sits deep in the file.
TARGET_ROOT="$CURBOOT_ROOT"
target_logging_backend() { printf 'messages\n'; }
non_journald_log_fallback_ready() { return 0; }
non_systemd_kernel_log_lines() { :; }
BOOT_FAILURE_CLASSIFIED=0
boot_failure_classification
[[ "$BOOT_REACHED" == desktop ]] \
    || fail "non-journald classifier classified '$BOOT_REACHED', want 'desktop'"
[[ -z "$BOOT_FAILURE_MARKERS" ]] \
    || fail "non-journald classifier: unexpected failure markers '$BOOT_FAILURE_MARKERS'"

echo 'boot-errors-contract: PASS'
