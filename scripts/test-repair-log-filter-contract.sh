#!/usr/bin/env bash
# Contract test for the repair-log TPM2/LUKS verbose noise filter.
#
# tpm2-tools on TPM2/LUKS targets makes the initramfs tooling print a verbose
# enrollment dump (tpm2-* policy fields, multi-line hex blobs, cryptsetup
# keyslot and digest hex) after every image build.  The filter must collapse
# those blocks into one concise summary line in the repair transcript without
# suppressing errors, warnings or unrelated output, and the raw captured
# command output must stay available to callers that parse it.
#
# The helper under test is sourced dynamically and its globals are set
# directly, so ShellCheck cannot track their use.
# shellcheck disable=SC1090,SC2034
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
HELPER="${HELPER:-$ROOT_DIR/scripts/boot-bitch-helper.sh}"

[[ -x "$HELPER" ]] || { echo "FAIL: helper is not executable" >&2; exit 1; }
bash -n "$HELPER"

fail_test() { echo "FAIL: $*" >&2; exit 1; }

# ---------------------------------------------------------------------------
# Static contract: the filter exists and every repair transcript pipeline
# runs through it (run_chroot, run_chroot_keyed, run_chroot_try and the UKI
# builder paths — the vendor builder's two chroot branches plus the direct
# ukify fallback; run_chroot_try_display delegates to run_chroot_try; rounds
# 142/143: the snapshot-config Enable verbs' create-config/store-creation
# transcripts — the full snapper create-config and the store-only btrfs
# create per scope, plus the round-143 first-snapshot creates per scope;
# round 146: the manual snapshot-creation verbs' snapper create transcripts
# per scope; round 182: run_chroot_try's post-hoc session-log feed is now an
# if/else pair — the live-streamed branch suppresses the duplicate stdout
# (tee >/dev/null), the fallback keeps the historical single print — both
# feeds still run through the filter, so the count moved 14 -> 15; round 194:
# the display-manager switch's debconf pre-seed (display_manager_preseed_
# default) feeds the target's debconf-set-selections through the filter, so
# the count moved 15 -> 16; round 220: the snapshot-deletion batch's two
# snapper delete pipelines (the chroot branch and the native host branch of
# snapshot_delete_batch) run through the filter, so the count moved
# 16 -> 18; F5 B1: the two HOME manual snapshot-creation verbs (the target
# chroot snapper -c home create and the native host snapper -c home create)
# run through the filter, so the count moved 18 -> 20; D10: the two HOME
# enable verbs' snapper create-config + first-snapshot transcripts per scope
# (the target chroot pair and the native host pair) run through the filter,
# so the count moved 20 -> 24; round 234: the capture-and-parse package-stage
# runner's two session-log feeds (the live tee branch and the buffered
# fallback of run_chroot_capture_streaming) run through the filter, so the
# count moved 24 -> 26; the 2026-12-07 review-close round:
# rpm_transaction_try's two session-log feeds (the live tee branch and the
# buffered fallback of the dnf simulation streaming port) run through the
# filter, so the count moved 26 -> 28; the live Fedora snapshot-findings
# round: the ride-the-root target home snapshot's snapper create transcript
# (create_snapshot_target_home_rides_root) runs through the filter, so the
# count moved 28 -> 29; the 2026-12-18 C round: preflight_grub's
# trial-generation stderr print runs through the filter too (the C2.1
# snapshot-listing condensation covers the tool's trial pass), so the count
# moved 29 -> 30).
# ---------------------------------------------------------------------------
grep -q '^repair_log_filter()' "$HELPER" || fail_test 'missing repair_log_filter helper'
# The 2026-12-10 session-storage round: the rollback transaction's filtered
# pipelines feed the session log through session_log_tee (the ENOSPC-degrading
# tee) instead of a bare tee, so the count matches either tee form — the
# invariant is the FILTER, not the tee spelling.
filtered_pipelines="$(grep -cE 'repair_log_filter \| (tee -a "\$SESSION_LOG"|session_log_tee)' "$HELPER" || true)"
[[ "$filtered_pipelines" -eq 30 ]] \
    || fail_test "expected 30 filtered transcript pipelines, found $filtered_pipelines"

# ---------------------------------------------------------------------------
# Fixture: the exact verbose block shape observed in the TUXEDO repair log,
# plus surrounding concise lines, an error and a warning inside the block and
# a non-block hex line that must never be collapsed.
# ---------------------------------------------------------------------------
WORK_ROOT="$(mktemp -d)"
trap 'rm -rf -- "$WORK_ROOT"' EXIT

cat > "$WORK_ROOT/verbose-block.txt" <<'BLOCK'
update-initramfs: Generating /boot/initrd.img-6.1.0-test
	tpm2-hash-pcrs:   7
	tpm2-pcr-bank:    sha256
	tpm2-pubkey:
	            (null)
	tpm2-pubkey-pcrs: 
	tpm2-primary-alg: ecc
	tpm2-pin:         false
	tpm2-pcrlock:     false
	tpm2-salt:        false
	tpm2-srk:         true
	tpm2-pcrlock-nv:  false
	tpm2-policy-hash:
	            80 33 9f 04 b4 57 03 0f b2 f7 39 9b 6c 7f 7a 90
	tpm2-blob:  00 9e 00 20 62 7d 75 83 e1 16 1b a0 dc 1e 6f cc
	            95 1a 49 b7 d4 85 55 38 b4 2d a0 81 ed df 4a 0f
	tpm2-pcrlock: warning: pcrlock policy not sealed
	Keyslot:    3
Digests:
  0: pbkdf2
	Hash:       sha512
	Iterations: 562540
	Salt:       
c5 
65 
	Digest:     
c2 
78 
Command successful.
BLOCK

filtered="$(bash -c 'source <(sed "/^main \"\$@\"\$/d" "$1"); repair_log_filter' _ "$HELPER" < "$WORK_ROOT/verbose-block.txt")"

grep -Fq 'update-initramfs: Generating /boot/initrd.img-6.1.0-test' <<<"$filtered" \
    || fail_test 'filter dropped the concise initramfs header'
grep -Fq 'Command successful.' <<<"$filtered" \
    || fail_test 'filter dropped the concise command result line'
grep -Fq 'TPM2/LUKS verbose output filtered:' <<<"$filtered" \
    || fail_test 'filter did not emit the summary line'
grep -Fq 'tpm2-hash-pcrs=7' <<<"$filtered" \
    || fail_test 'summary does not carry tpm2-hash-pcrs'
grep -Fq 'tpm2-pcr-bank=sha256' <<<"$filtered" \
    || fail_test 'summary does not carry tpm2-pcr-bank'
grep -Fq 'tpm2-primary-alg=ecc' <<<"$filtered" \
    || fail_test 'summary does not carry tpm2-primary-alg'
grep -Fq 'keyslot=3' <<<"$filtered" \
    || fail_test 'summary does not carry the keyslot'
grep -Fq 'line(s) suppressed' <<<"$filtered" \
    || fail_test 'summary does not carry the suppressed-line count'
grep -Fq 'tpm2-pcrlock: warning: pcrlock policy not sealed' <<<"$filtered" \
    || fail_test 'filter hid a warning inside the verbose block'
for verbose in 'tpm2-blob' 'tpm2-policy-hash' 'Keyslot:' 'Digests:' '562540' '95 1a 49 b7' 'tpm2-pubkey:'; do
    if grep -Fq "$verbose" <<<"$filtered"; then
        fail_test "filter leaked verbose content: $verbose"
    fi
done

# A non-block hex line outside any verbose block must pass through untouched.
printf 'sha256 digest: 00 9e 00 20 62 7d 75 83\n' > "$WORK_ROOT/unrelated.txt"
unrelated="$(bash -c 'source <(sed "/^main \"\$@\"\$/d" "$1"); repair_log_filter' _ "$HELPER" < "$WORK_ROOT/unrelated.txt")"
grep -Fq 'sha256 digest: 00 9e 00 20 62 7d 75 83' <<<"$unrelated" \
    || fail_test 'filter collapsed unrelated hex-looking output'

# Real failures pass through: a block at EOF still yields the summary, and an
# update-initramfs failure line is never suppressed.
cat > "$WORK_ROOT/failure.txt" <<'FAILURE'
update-initramfs: Generating /boot/initrd.img-6.1.0-test
	tpm2-blob:  00 9e 00 20 62 7d 75 83
update-initramfs: failed for /boot/initrd.img-6.1.0-test with 1.
FAILURE
failure="$(bash -c 'source <(sed "/^main \"\$@\"\$/d" "$1"); repair_log_filter' _ "$HELPER" < "$WORK_ROOT/failure.txt")"
grep -Fq 'TPM2/LUKS verbose output filtered' <<<"$failure" \
    || fail_test 'filter did not summarize a block terminated by a failure line'
grep -Fq 'update-initramfs: failed for /boot/initrd.img-6.1.0-test with 1.' <<<"$failure" \
    || fail_test 'filter hid an update-initramfs failure'

# Idempotence: filtering the filtered transcript adds nothing and removes
# nothing.
twice="$(bash -c 'source <(sed "/^main \"\$@\"\$/d" "$1"); repair_log_filter' _ "$HELPER" <<<"$filtered")"
[[ "$twice" == "$filtered" ]] || fail_test 'filter is not idempotent'

# Empty input stays empty.
empty="$(printf '' | bash -c 'source <(sed "/^main \"\$@\"\$/d" "$1"); repair_log_filter' _ "$HELPER")"
[[ -z "$empty" ]] || fail_test 'filter invented output for empty input'

# ---------------------------------------------------------------------------
# Integration: run_chroot_try and run_chroot must write the filtered
# transcript to stdout and the session log while CHROOT_TRY_OUTPUT keeps the
# raw command output for callers that parse it.
# ---------------------------------------------------------------------------
source <(sed '/^main "\$@"$/d' "$HELPER")
trap - EXIT INT TERM HUP
trap 'rm -rf -- "$WORK_ROOT"' EXIT

SESSION_DIR="$WORK_ROOT/session"
SESSION_LOG="$SESSION_DIR/session.log"
mkdir -p "$SESSION_DIR"
: > "$SESSION_LOG"

run_selected_chroot()
{
    cat "$WORK_ROOT/verbose-block.txt"
}

run_chroot_try "Update initramfs for 6.1.0-test" update-initramfs -u -k 6.1.0-test \
    > "$WORK_ROOT/try.out" 2>&1
grep -Fq 'TPM2/LUKS verbose output filtered' "$WORK_ROOT/try.out" \
    || fail_test 'run_chroot_try stdout was not filtered'
grep -Fq 'TPM2/LUKS verbose output filtered' "$SESSION_LOG" \
    || fail_test 'run_chroot_try session log was not filtered'
if grep -Fq 'tpm2-blob' "$WORK_ROOT/try.out" "$SESSION_LOG"; then
    fail_test 'run_chroot_try leaked the verbose blob'
fi
grep -Fq 'tpm2-blob' <<<"$CHROOT_TRY_OUTPUT" \
    || fail_test 'CHROOT_TRY_OUTPUT must keep the raw command output'
grep -Fq 'update-initramfs: failed' <<<"$CHROOT_TRY_OUTPUT" && fail_test 'fixture unexpectedly failed'

: > "$SESSION_LOG"
run_selected_chroot()
{
    cat "$WORK_ROOT/failure.txt"
    return 1
}
if ( run_chroot "Update initramfs for 6.1.0-test" update-initramfs -u -k 6.1.0-test ) \
    > "$WORK_ROOT/chroot.out" 2>&1; then
    fail_test 'run_chroot accepted a failing command'
fi
grep -Fq 'TPM2/LUKS verbose output filtered' "$WORK_ROOT/chroot.out" \
    || fail_test 'run_chroot stdout was not filtered'
grep -Fq 'update-initramfs: failed for /boot/initrd.img-6.1.0-test with 1.' "$WORK_ROOT/chroot.out" \
    || fail_test 'run_chroot hid the command failure'
grep -Fq 'TPM2/LUKS verbose output filtered' "$SESSION_LOG" \
    || fail_test 'run_chroot session log was not filtered'

# ---------------------------------------------------------------------------
# Locale contract: display-only apply transcripts (run_chroot_try_display)
# re-inherit the caller's locale captured before the helper pins LC_ALL=C,
# while parsed transcripts (run_chroot_try and every simulation/probe) keep the
# C pin.  Run in a fresh subshell so the helper's `export LC_ALL=C` at source
# time cannot leak into the rest of this test.  The locale string is only
# propagated, never validated, so an uninstalled test locale is harmless.
# ---------------------------------------------------------------------------
locale_out="$(LC_ALL=de_DE.UTF-8 LANG=de_DE.UTF-8 bash -c '
    set -Eeuo pipefail
    source <(sed "/^main \"\$@\"\$/d" "$1")
    SESSION_LOG=/dev/null
    capture_file="$(mktemp)"
    run_selected_chroot() {
        local a
        for a in "$@"; do
            case "$a" in
                LC_ALL=*) printf "%s\n" "${a#LC_ALL=}" > "$capture_file" ;;
            esac
        done
        printf "tool transcript\n"
    }
    run_chroot_try_display "display-only apply" /bin/true >/dev/null 2>&1
    printf "display=%s\n" "$(cat "$capture_file")"
    : > "$capture_file"
    run_chroot_try "parsed transcript" /bin/true >/dev/null 2>&1
    printf "parsed=%s\n" "$(cat "$capture_file")"
    rm -f -- "$capture_file"
    printf "caller=%s\n" "${BOOT_BITCH_CALLER_LC_ALL}"
' _ "$HELPER")"

grep -Fqx 'display=de_DE.UTF-8' <<<"$locale_out" \
    || fail_test 'run_chroot_try_display did not propagate the caller locale'
grep -Fqx 'parsed=' <<<"$locale_out" \
    || fail_test 'run_chroot_try must not propagate the caller locale (LC_ALL=C pin)'
grep -Fqx 'caller=de_DE.UTF-8' <<<"$locale_out" \
    || fail_test 'caller locale was not captured before the helper export LC_ALL=C'

# The dnf5 simulation (a parsed safety transcript) must keep its explicit
# LC_ALL=C pin so its "Removing:"/"nothing provides" greps stay deterministic.
# Round 75: grep without -q (reads the whole stream, never exits at the first
# match) — a `grep -Fq` here races the producer under `set -o pipefail`
# (the sed dies of SIGPIPE once grep exits early, and the pipeline then
# fails even though the pin was found — rig-observed on BusyBox sed).
sed -n '/^rpm_transaction_try()$/,/^}/p' "$HELPER" | grep -F 'LC_ALL=C' >/dev/null \
    || fail_test 'dnf5 simulation lost its LC_ALL=C pin'

# ---------------------------------------------------------------------------
# The 2026-12-18 C2 condensation fixtures (the C rulings): the snapshot
# listing passes collapse to one counted line per pass (the wrappers stay,
# the per-snapshot rows are suppressed), a pass flushed by an error line
# re-prints its rows (the fail-open), and the repeated mechanical UKI/GRUB
# regeneration blocks inside ONE transcript collapse to counted one-liners
# (first block verbatim, middle repeats suppressed, final proof kept).
# ---------------------------------------------------------------------------
filter_run() { bash -c 'source <(sed "/^main \"\$@\"\$/d" "$1"); repair_log_filter' _ "$HELPER" <<<"$1"; }

# C2.1: one snapshot listing pass inside a grub regeneration collapses to one
# counted line; the Detecting/Found-N wrappers stay and the rows are gone.
snap_pass="Detecting snapshots ...
Found snapshot: 2024-01-15 12:00:00 | @/.snapshots/1/snapshot | pre    | N/A |
Found snapshot: 2024-01-16 12:00:00 | @/.snapshots/2/snapshot | post   | N/A |
Found snapshot: 2024-01-17 12:00:00 | @/.snapshots/3/snapshot | single | N/A |
Found 3 snapshot(s)
done"
snap_out="$(filter_run "$snap_pass")"
grep -Fq 'GRUB snapshot scan: 3 snapshot(s) listed (3 line(s) suppressed)' <<<"$snap_out" \
    || fail_test "the snapshot pass did not collapse to the counted line: $snap_out"
grep -Fq 'Detecting snapshots ...' <<<"$snap_out" \
    || fail_test 'the Detecting snapshots wrapper was dropped'
grep -Fq 'Found 3 snapshot(s)' <<<"$snap_out" \
    || fail_test 'the Found N snapshot(s) wrapper was dropped'
grep -Fq 'Found snapshot:' <<<"$snap_out" \
    && fail_test 'the per-snapshot rows leaked through the counted line'
grep -Fq 'done' <<<"$snap_out" || fail_test 'the done line was dropped'

# C2.4 fail-open: a snapshot pass INTERRUPTED by an error line (the failure
# arrives before the pass closes) re-prints its rows and emits no counted
# line (nothing was suppressed); the error stays.
snap_fail="Detecting snapshots ...
Found snapshot: A | @/.snapshots/1/snapshot | pre |
Found snapshot: B | @/.snapshots/2/snapshot | post |
error: grub-mkconfig failed."
snap_fail_out="$(filter_run "$snap_fail")"
grep -Fq 'Found snapshot: A | @/.snapshots/1/snapshot | pre |' <<<"$snap_fail_out" \
    || fail_test 'a failing snapshot pass must re-print its rows (A missing)'
grep -Fq 'Found snapshot: B | @/.snapshots/2/snapshot | post |' <<<"$snap_fail_out" \
    || fail_test 'a failing snapshot pass must re-print its rows (B missing)'
grep -Fq 'error: grub-mkconfig failed.' <<<"$snap_fail_out" \
    || fail_test 'the failure line itself must stay visible'
grep -Fq 'GRUB snapshot scan:' <<<"$snap_fail_out" \
    && fail_test 'a failing snapshot pass must not claim a suppressed count'

# C2.2: three repeated GRUB regeneration blocks inside ONE transcript (the
# kernel postrm's zz-update-grub runs): the first block streams verbatim, the
# middle block is suppressed, the final block keeps its proof lines, and the
# counted one-liner names the repetition.
grub_repeats="Removing linux-image-6.8.0-tuxedo (6.8.0-1)
run-parts: executing /etc/kernel/postrm.d/zz-update-grub
Generating grub configuration file ...
Detecting snapshots ...
Found snapshot: 2024-01-15 12:00:00 | @/.snapshots/1/snapshot | pre |
Found snapshot: 2024-01-16 12:00:00 | @/.snapshots/2/snapshot | post |
Found 2 snapshot(s)
Found linux image: /boot/vmlinuz-6.9.0-tuxedo
done
Removing linux-image-6.7.0-tuxedo (6.7.0-1)
run-parts: executing /etc/kernel/postrm.d/zz-update-grub
Generating grub configuration file ...
Detecting snapshots ...
Found snapshot: 2024-01-15 12:00:00 | @/.snapshots/1/snapshot | pre |
Found snapshot: 2024-01-16 12:00:00 | @/.snapshots/2/snapshot | post |
Found 2 snapshot(s)
Found linux image: /boot/vmlinuz-6.9.0-tuxedo
done
Removing linux-image-6.6.0-tuxedo (6.6.0-1)
run-parts: executing /etc/kernel/postrm.d/zz-update-grub
Generating grub configuration file ...
Detecting snapshots ...
Found snapshot: 2024-01-15 12:00:00 | @/.snapshots/1/snapshot | pre |
Found snapshot: 2024-01-16 12:00:00 | @/.snapshots/2/snapshot | post |
Found 2 snapshot(s)
Found linux image: /boot/vmlinuz-6.9.0-tuxedo
done
0 upgraded, 0 newly installed, 3 to remove and 0 not upgraded."
grub_rep_out="$(filter_run "$grub_repeats")"
grep -Fq 'GRUB regeneration repeated 3 time(s) (2 pass(es) suppressed)' <<<"$grub_rep_out" \
    || fail_test "the repeated GRUB regens did not collapse to the counted line: $grub_rep_out"
# The first block streams verbatim (its menu-entry evidence stays).
[[ "$(grep -Fc 'Found linux image: /boot/vmlinuz-6.9.0-tuxedo' <<<"$grub_rep_out")" -eq 1 ]] \
    || fail_test 'the first GRUB regen block must stream verbatim exactly once'
# The final block keeps its proof (its done line): exactly two done lines
# survive (first + final), never three.
[[ "$(grep -c '^done$' <<<"$grub_rep_out")" -eq 2 ]] \
    || fail_test "expected the first and final done lines only: $grub_rep_out"
# The snapshot listing condenses per surviving pass: exactly two counted
# snapshot lines (first + final blocks), never a per-snapshot row.
[[ "$(grep -Fc 'GRUB snapshot scan:' <<<"$grub_rep_out")" -eq 2 ]] \
    || fail_test "expected two counted snapshot lines (first + final pass): $grub_rep_out"
grep -Fq 'Found snapshot:' <<<"$grub_rep_out" \
    && fail_test 'a per-snapshot row leaked through the repeated-block condensation'

# C2.2 fail-open: a middle repeat that carried a failure re-prints its full
# detail (never silently suppressed).
uki_fail="run-parts: executing /etc/kernel/postrm.d/zz-tuxedo-uki
create_boot_uki_base.sh: building TUX.EFI
done
run-parts: executing /etc/kernel/postrm.d/zz-tuxedo-uki
create_boot_uki_base.sh: building TUX.EFI
error: ESP space check failed
run-parts: /etc/kernel/postrm.d/zz-tuxedo-uki exited with return code 1
run-parts: executing /etc/kernel/postrm.d/zz-tuxedo-uki
create_boot_uki_base.sh: building TUX.EFI
written TUX.EFI
done"
uki_fail_out="$(filter_run "$uki_fail")"
grep -Fq 'error: ESP space check failed' <<<"$uki_fail_out" \
    || fail_test 'a failing suppressed UKI block must re-print its failure detail'
grep -Fq 'UKI regeneration repeated 3 time(s)' <<<"$uki_fail_out" \
    || fail_test "the UKI repeat did not collapse to the counted line: $uki_fail_out"
grep -Fq 'written TUX.EFI' <<<"$uki_fail_out" \
    || fail_test 'the final UKI block must keep its written-artifact proof line'

# Idempotence of the C2 shapes: filtering the filtered transcript adds and
# removes nothing.
twice_grub="$(filter_run "$grub_rep_out")"
[[ "$twice_grub" == "$grub_rep_out" ]] || fail_test 'C2 grub condensation is not idempotent'
twice_uki="$(filter_run "$uki_fail_out")"
[[ "$twice_uki" == "$uki_fail_out" ]] || fail_test 'C2 uki condensation is not idempotent'
twice_snap="$(filter_run "$snap_out")"
[[ "$twice_snap" == "$snap_out" ]] || fail_test 'C2 snapshot condensation is not idempotent'

# ---------------------------------------------------------------------------
# C2.3 (the per-run-note condensation): when BOOT_BITCH_SUPPRESS_RUN_NOTES=1
# the filter drops the repeated per-kernel "Command successful." and the
# TPM2/LUKS verbose-filter summary lines so the caller emits ONE counted note
# per request; the per-kernel build evidence (the update-initramfs headers)
# stays verbatim and failures still re-print (the fail-open rule).
# ---------------------------------------------------------------------------
filter_run_suppress() {
    BOOT_BITCH_SUPPRESS_RUN_NOTES=1 bash -c \
        'source <(sed "/^main \"\$@\"\$/d" "$1"); repair_log_filter' \
        _ "$HELPER" <<<"$1"
}

notes_two_kernels="update-initramfs: Generating /boot/initrd.img-6.1.0-1
	tpm2-blob:  00 9e 00 20 62 7d 75 83
	Keyslot:    3
Command successful.
update-initramfs: Generating /boot/initrd.img-6.1.0-2
	tpm2-blob:  00 9e 00 20 62 7d 75 83
	Keyslot:    3
Command successful."
notes_out="$(filter_run_suppress "$notes_two_kernels")"
grep -Fq 'update-initramfs: Generating /boot/initrd.img-6.1.0-1' <<<"$notes_out" \
    || fail_test 'the suppressed mode must keep the per-kernel initramfs header (kernel 1)'
grep -Fq 'update-initramfs: Generating /boot/initrd.img-6.1.0-2' <<<"$notes_out" \
    || fail_test 'the suppressed mode must keep the per-kernel initramfs header (kernel 2)'
grep -Fq 'TPM2/LUKS verbose output filtered' <<<"$notes_out" \
    && fail_test 'the suppressed mode must drop the per-run TPM2/LUKS summary'
grep -Fq 'Command successful.' <<<"$notes_out" \
    && fail_test 'the suppressed mode must drop the per-run Command successful. line'

# Fail-open: a failure inside the suppressed run still re-prints.
notes_fail="update-initramfs: Generating /boot/initrd.img-6.1.0-1
	tpm2-blob:  00 9e 00 20 62 7d 75 83
update-initramfs: failed for /boot/initrd.img-6.1.0-1 with 1."
notes_fail_out="$(filter_run_suppress "$notes_fail")"
grep -Fq 'update-initramfs: failed for /boot/initrd.img-6.1.0-1 with 1.' <<<"$notes_fail_out" \
    || fail_test 'the suppressed mode must never hide a per-kernel failure'

echo "PASS: repair-log TPM2/LUKS verbose noise is filtered with errors preserved; the C2 snapshot/regen condensations collapse with fail-open re-prints; the C2.3 per-run-note suppression drops the repeated notes but keeps the per-kernel evidence and failures."
