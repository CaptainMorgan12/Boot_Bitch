#!/usr/bin/env bash
# This contract test sources the helper under test dynamically and sets the
# helper's globals directly so ShellCheck cannot track their use.  The
# per-disk lock helpers assign fds through printf -v (dynamic fdvar), which
# ShellCheck cannot follow either.
# shellcheck disable=SC1090,SC2034,SC2154

# Global wall-time backstop. The contract completes in ~12 s on the reference
# host, but the CI runner is roughly three times slower (the 0.2.35 release
# push measured >30 s there against a 30 s budget), and a blocked FIFO/protocol
# reader must never leave CTest waiting forever on this process's output pipe.
# The budget therefore carries the runner slowdown headroom (90 s ≈ 3x the
# reference-host time), still a hang guard, never a linger allowance. The
# outer invocation enters a fresh timeout process group; on expiry TERM
# reaches the fixture tree, with a KILL escalation 2 s later. The named rc is
# reported loudly with the actual budget. CTest carries a slightly larger
# outer TIMEOUT as an independent final guard.
contract_wall_seconds="${BOOT_BITCH_CHROOT_CONTRACT_WALL_SECONDS:-90}"
if [[ ! "$contract_wall_seconds" =~ ^[1-9][0-9]*$ ]]; then
    echo "FAIL: BOOT_BITCH_CHROOT_CONTRACT_WALL_SECONDS must be a positive integer (got '$contract_wall_seconds')." >&2
    exit 2
fi
if [[ "${BOOT_BITCH_CHROOT_CONTRACT_BACKSTOP_ACTIVE:-0}" != "1" ]]; then
    BOOT_BITCH_CHROOT_CONTRACT_BACKSTOP_ACTIVE=1 \
        timeout --signal=TERM --kill-after=2s "${contract_wall_seconds}s" \
        bash -- "${BASH_SOURCE[0]}" "$@"
    contract_rc=$?
    if (( contract_rc == 124 || contract_rc == 137 )); then
        echo "FAIL: chroot-shell contract exceeded its global ${contract_wall_seconds}s wall-time budget (rc=$contract_rc)." >&2
    fi
    exit "$contract_rc"
fi
unset contract_wall_seconds
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
HELPER="$ROOT_DIR/scripts/boot-bitch-helper.sh"

[[ -x "$HELPER" ]] || { echo "FAIL: helper is not executable" >&2; exit 1; }
bash -n "$HELPER"

# Keep the shell action wired through every privileged entry point. This is a
# static contract test so it never mounts a real target or executes as root.
grep -q '^  \$PROGRAM_NAME shell' "$HELPER"
grep -q 'shell            Execute one reviewed command' "$HELPER"
grep -q 'unlock|validate|diagnostic-fingerprint|diagnose|config-read|config-write|snapshots|repair|shell|' "$HELPER"
grep -q '^        shell)' "$HELPER"
grep -q 'run_chroot_shell "\$1"' "$HELPER"

# The chroot shell must run commands non-interactively: stdin from /dev/null
# (never the privileged-session protocol pipe), a non-interactive dnf5/apt
# environment, a bounded runtime and a clear hint when a command still asks a
# question.  The host-shell path is deliberately unchanged.
chroot_shell_body="$(sed -n '/^run_chroot_shell()/,/^}/p' "$HELPER")"
[[ -n "$chroot_shell_body" ]] || { echo 'FAIL: run_chroot_shell is missing' >&2; exit 1; }
grep -Fq '< /dev/null' <<<"$chroot_shell_body" \
    || { echo 'FAIL: the chroot shell does not bind stdin to /dev/null' >&2; exit 1; }
grep -Fq 'DNF5_FORCE_INTERACTIVE=0' <<<"$chroot_shell_body" \
    || { echo 'FAIL: the chroot shell does not force dnf5 non-interactive' >&2; exit 1; }
grep -Fq 'DEBIAN_FRONTEND=noninteractive' <<<"$chroot_shell_body" \
    || { echo 'FAIL: the chroot shell does not keep apt non-interactive' >&2; exit 1; }
grep -Fq 'CHROOT_SHELL_TIMEOUT_SECONDS' <<<"$chroot_shell_body" \
    || { echo 'FAIL: the chroot shell runtime is not bounded by a named limit' >&2; exit 1; }
grep -Fq -- '--kill-after' <<<"$chroot_shell_body" \
    || { echo 'FAIL: the chroot shell bounded runtime cannot kill a stuck command' >&2; exit 1; }
grep -Fq 'interactive question' <<<"$chroot_shell_body" \
    || { echo 'FAIL: the chroot shell does not explain an interactive-prompt abort' >&2; exit 1; }
# The hint must name the concrete non-interactive form for every package
# backend family, and the failed command must be reported with its exit code.
for hint in 'dnf update -y' 'apt-get -y upgrade' 'pacman --noconfirm -Syu'; do
    grep -Fq "$hint" <<<"$chroot_shell_body" \
        || { echo "FAIL: the chroot shell prompt hint does not name '$hint'" >&2; exit 1; }
done
grep -Fq 'Chroot shell command failed (exit code $rc).' <<<"$chroot_shell_body" \
    || { echo 'FAIL: the chroot shell does not report the failed command' >&2; exit 1; }
# A5-14: an exit status of 127 (command not found) must teach the user which
# package tools the TARGET exposes: the hint names the detected package
# manager backend(s) from the backend profile instead of leaving the user
# guessing why the recovery host's tool is absent in the chroot.
grep -q '^shell_command_not_found_hint()' "$HELPER" \
    || { echo 'FAIL: the command-not-found hint helper is missing' >&2; exit 1; }
grep -Fq 'if (( rc == 127 )); then' <<<"$chroot_shell_body" \
    || { echo 'FAIL: the chroot shell does not branch on exit status 127' >&2; exit 1; }
grep -Fq 'shell_command_not_found_hint "in the target"' <<<"$chroot_shell_body" \
    || { echo 'FAIL: the chroot shell does not explain a command-not-found with the target backend' >&2; exit 1; }
grep -Fq 'NOTE: command not found $in_scope; $scope_possessive package manager backend is' "$HELPER" \
    || { echo 'FAIL: the command-not-found hint does not name the package backend' >&2; exit 1; }
grep -Fq 'package manager backends are: $(join_comma' "$HELPER" \
    || { echo 'FAIL: the command-not-found hint does not cover multiple detected backends' >&2; exit 1; }

# Host Maintenance mode uses a separate guarded host-shell path.  It must
# validate the running host identity and activate the host command guard, and
# must never be routed through the target chroot runner.
grep -q '^  \$PROGRAM_NAME host-shell' "$HELPER"
grep -q 'host-validate|host-diagnose|host-repair|host-default|host-shell' "$HELPER"
grep -q '^        host-shell)' "$HELPER"
host_shell_body="$(sed -n '/^run_host_shell()/,/^}/p' "$HELPER")"
[[ -n "$host_shell_body" ]] || { echo 'FAIL: run_host_shell is missing' >&2; exit 1; }
grep -q 'prepare_running_host' <<<"$host_shell_body"
grep -q 'prepare_host_command_guard' <<<"$host_shell_body"
if grep -q 'chroot' <<<"$host_shell_body"; then
    echo 'FAIL: host-shell must not enter a chroot' >&2
    exit 1
fi
# The interactive-prompt handling belongs to the target chroot shell only; the
# running-host shell keeps its existing behavior.
if grep -Fq 'CHROOT_SHELL_PROMPT_REGEX' <<<"$host_shell_body"; then
    echo 'FAIL: host-shell must not use the chroot-shell prompt handling' >&2
    exit 1
fi
# A5-14: the running-host shell names the live host's detected package
# backends on exit 127 as well, with host-scoped wording.
grep -Fq 'shell_command_not_found_hint "on the running host"' <<<"$host_shell_body" \
    || { echo 'FAIL: the running-host shell does not explain a command-not-found with the host backend' >&2; exit 1; }
grep -q '^mount_target_resolver()' "$HELPER"
grep -q 'mount_target_resolver' "$HELPER"
# A2-03: the resolver's realpath/path_within containment validation must run
# BEFORE any mkdir/touch of the destination, and a symlink final component is
# refused instead of being created through.
resolver_block="$(sed -n '/^mount_target_resolver()/,/^}/p' "$HELPER")"
resolver_within_line="$(grep -n 'path_within "\$dest_real"' <<<"$resolver_block" | head -n1 | cut -d: -f1 || true)"
resolver_symlink_line="$(grep -n 'target symlink: \$destination' <<<"$resolver_block" | head -n1 | cut -d: -f1 || true)"
resolver_mkdir_line="$(grep -n 'mkdir -p -- "\$(dirname -- "\$destination")"' <<<"$resolver_block" | head -n1 | cut -d: -f1 || true)"
resolver_touch_line="$(grep -n 'touch -- "\$destination"' <<<"$resolver_block" | head -n1 | cut -d: -f1 || true)"
[[ -n "$resolver_within_line" && -n "$resolver_mkdir_line" && -n "$resolver_touch_line" ]] \
    || { echo 'FAIL: the resolver containment/creation steps are missing' >&2; exit 1; }
[[ "$resolver_within_line" -lt "$resolver_mkdir_line" && "$resolver_within_line" -lt "$resolver_touch_line" ]] \
    || { echo 'FAIL: the resolver validates containment only after creating the destination' >&2; exit 1; }
[[ -n "$resolver_symlink_line" && "$resolver_symlink_line" -lt "$resolver_mkdir_line" ]] \
    || { echo 'FAIL: the resolver does not refuse a symlink final component before creating it' >&2; exit 1; }
# A1-01/A2-02: the cleanup session-log append into the target is contained:
# the resolved /var/log must stay inside the real target root and the log file
# must not be an existing symlink, with an evidence line on refusal.
cleanup_block="$(sed -n '/^cleanup()/,/^}/p' "$HELPER")"
grep -Fq 'session_logdir_real="$(realpath_existing "$TARGET_ROOT/var/log"' <<<"$cleanup_block" \
    || { echo 'FAIL: cleanup does not resolve the target /var/log before the append' >&2; exit 1; }
grep -Fq 'path_within "$session_logdir_real" "$session_root_real"' <<<"$cleanup_block" \
    || { echo 'FAIL: cleanup does not contain the resolved /var/log under the target root' >&2; exit 1; }
grep -Fq '[[ ! -L "$session_target_log" ]]' <<<"$cleanup_block" \
    || { echo 'FAIL: cleanup does not refuse an existing symlinked session log file' >&2; exit 1; }
grep -Fq 'msg_log session-log-not-appended' <<<"$cleanup_block" \
    || { echo 'FAIL: cleanup refusal evidence line is missing' >&2; exit 1; }
# A2-07: prepare_target's rw branch is the single deliberate write-boundary
# crossing point (chroot shell + config-write), so TARGET_WRITE_INTENT must be
# set there before the chroot mounts are installed.
prepare_block="$(sed -n '/^prepare_target()/,/^}/p' "$HELPER")"
grep -Fq 'TARGET_WRITE_INTENT=1' <<<"$prepare_block" \
    || { echo 'FAIL: prepare_target rw does not set TARGET_WRITE_INTENT' >&2; exit 1; }
awk '
    index($0, "if [[ \"$mode\" == \"rw\" ]]; then") { in_rw = 1 }
    in_rw && /TARGET_WRITE_INTENT=1/ { saw_intent = 1 }
    in_rw && /mount_target_boot_entry/ && !saw_intent { exit 1 }
    END { exit(saw_intent ? 0 : 1) }
' <<<"$prepare_block" \
    || { echo 'FAIL: TARGET_WRITE_INTENT is not set before the rw chroot mounts' >&2; exit 1; }

# A9-01: config-write transports the payload through a private content file
# (--content-file/--content-owner) so file contents never appear in argv or
# /proc cmdline; the deprecated argv form is only a legacy fallback.
grep -q '^config_content_file_path_safe()' "$HELPER" \
    || { echo 'FAIL: config_content_file_path_safe is missing' >&2; exit 1; }
grep -q '^config_content_file_owner_proven()' "$HELPER" \
    || { echo 'FAIL: config_content_file_owner_proven is missing' >&2; exit 1; }
grep -Fq -- '--content-file <path> --content-owner <uid>' "$HELPER" \
    || { echo 'FAIL: the usage text does not document the content-file transport' >&2; exit 1; }
grep -Fq 'config-write accepts either' "$HELPER" \
    || { echo 'FAIL: the config-write dispatcher does not reject a malformed option shape' >&2; exit 1; }
config_write_body="$(awk '/^config_content_file_path_safe\(\)/{f=1} f{print} /^run_target_config\(\)/{g=1} g && /^}/{exit}' "$HELPER")"
grep -Fq 'PKEXEC_UID' <<<"$config_write_body" \
    || { echo 'FAIL: the content-file owner proof does not use PKEXEC_UID' >&2; exit 1; }
grep -Fq 'SUDO_UID' <<<"$config_write_body" \
    || { echo 'FAIL: the content-file owner proof does not use SUDO_UID' >&2; exit 1; }
grep -Fq 'symlink-free regular file' <<<"$config_write_body" \
    || { echo 'FAIL: the content-file path safety refusal is missing' >&2; exit 1; }
grep -Fq 'owner cannot be proven' <<<"$config_write_body" \
    || { echo 'FAIL: the content-file owner refusal is missing' >&2; exit 1; }
grep -Fq 'limited to 1 MiB' <<<"$config_write_body" \
    || { echo 'FAIL: the content-file size cap is not 1 MiB' >&2; exit 1; }
grep -Fq 'cp -- "$content_file" "$tmp"' <<<"$config_write_body" \
    || { echo 'FAIL: the content file is not copied into the atomic temp file' >&2; exit 1; }
grep -Fq 'copy failed verification' <<<"$config_write_body" \
    || { echo 'FAIL: the content copy is not re-verified against the size cap' >&2; exit 1; }
if grep -q 'rm -f -- "\$content_file"' "$HELPER"; then
    echo 'FAIL: the helper must never delete the caller-supplied content file' >&2
    exit 1
fi
# Some distributions (for example TUXEDO OS) disable the plain apt/apt-get
# upgrade subcommand and demand full-upgrade instead.  Both shell paths must
# recognize exactly that command shape, retry it once with the equivalent
# transaction and log the mapping; every other command stays untouched and
# dnf/pacman/apk commands are never rewritten.
grep -q '^apt_shell_full_upgrade_command()' "$HELPER"
grep -q '^apt_shell_upgrade_policy_refused()' "$HELPER"
grep -q 'apt_shell_full_upgrade_command' <<<"$chroot_shell_body"
grep -q 'apt_shell_upgrade_policy_refused' <<<"$chroot_shell_body"
grep -q 'apt_shell_full_upgrade_command' <<<"$host_shell_body"
grep -q 'apt_shell_upgrade_policy_refused' <<<"$host_shell_body"
grep -Fq 'msg_log apt-upgrade-disabled' "$HELPER" \
    || { echo 'FAIL: the apt-upgrade policy mapping is not logged with the actual retry command' >&2; exit 1; }
# Repairs begin with a read-only preflight and only then promote the target to
# read-write.  Network-dependent stages must install the temporary host
# resolver during that promotion, just as the chroot shell path does.
promote_block="$(sed -n '/^promote_target_rw()/,/^}/p' "$HELPER")"
grep -q 'mount_target_resolver' <<<"$promote_block"
awk '
    /mount_special tmpfs none/ { saw_tmpfs = 1 }
    saw_tmpfs && /^[[:space:]]*mount_target_resolver[[:space:]]*$/ { found = 1 }
    END { exit(found ? 0 : 1) }
' <<<"$promote_block"
grep -q '^run_apt_update()' "$HELPER"
grep -q 'Refresh package metadata did not complete' "$HELPER"

# Evidence-based apt-intent translation: the reviewed shell command is probed
# through apt's own --help exit status (read-only evidence) and translated to
# apt-get only when this apt lacks the action; the mapping line is machine-
# readable and appears in both the request output and the session log.
grep -q '^apt_intent_translate()' "$HELPER"
grep -Fq 'apt "$sub" --help >/dev/null 2>&1' "$HELPER"
grep -Fq "msg_log apt-intent-translated " "$HELPER"
grep -q 'apt_intent_translate' <<<"$chroot_shell_body" \
    || { echo 'FAIL: the chroot shell does not apply the apt-intent translation' >&2; exit 1; }
grep -q 'apt_intent_translate' <<<"$host_shell_body" \
    || { echo 'FAIL: the running-host shell does not apply the apt-intent translation' >&2; exit 1; }

# Generic interactive input channel: the trigger is quiescence-while-alive
# (never prompt-text pattern matching), the wire carries base64 only, the
# answer arrives as ANSWER on the protocol pipe, and every failure closes the
# input and fails closed.  The channel only exists through the privileged
# session broker (BOOT_BITCH_SESSION_PROTOCOL=1).
grep -q 'SHELL_PROMPT_QUIET_TICKS=2' "$HELPER"
grep -q 'SHELL_PROMPT_TRAILING_BYTES=768' "$HELPER"
grep -q 'SHELL_ANSWER_WINDOW_SECONDS=600' "$HELPER"
grep -q '^shell_interactive_enabled()' "$HELPER"
grep -q '^shell_interactive_ready()' "$HELPER"
grep -q '^shell_command_string()' "$HELPER"
grep -q '^shell_run_interactive()' "$HELPER"
grep -q 'BOOT_BITCH_SESSION_PROTOCOL=1 BOOT_BITCH_SESSION_REQUEST=' "$HELPER" \
    || { echo 'FAIL: the broker does not arm the interactive channel env' >&2; exit 1; }
grep -q '^host_command_guard_body()' "$HELPER" \
    || { echo 'FAIL: the firmware guard body is not shared with the interactive host shell' >&2; exit 1; }
grep -Fq "printf 'PROMPT\\t%s\\t%s\\t%s\\n' \"\${BOOT_BITCH_SESSION_REQUEST:-0}\" \"\$pump_token\" \"\$encoded\"" "$HELPER" \
    || { echo 'FAIL: the interactive runner lost the token-carrying PROMPT wire record' >&2; exit 1; }
grep -Fq "printf 'PUMP\\t%s\\t%s\\n'" "$HELPER" \
    || { echo 'FAIL: the interactive runner lost the PUMP registration record' >&2; exit 1; }
grep -Fq 'pump_token="$(od -An -N8 -tx8 /dev/urandom 2>/dev/null | tr -d '"'"' \n'"'"' || true)"' "$HELPER" \
    || { echo 'FAIL: the pump token is not generated from /dev/urandom into a plain variable' >&2; exit 1; }
grep -Fq "export pump_token" "$HELPER" \
    && { echo 'FAIL: the pump token must never be exported' >&2; exit 1; }
grep -Fq 'answer_deadline=$(( $(shell_now_epoch) + SHELL_ANSWER_WINDOW_SECONDS ))' "$HELPER" \
    || { echo 'FAIL: the interactive runner lost the bounded ANSWER window' >&2; exit 1; }
# Round 132 (F3): the polled ANSWER read is the transport-aware bounded read
# (the round-125 rule — a PIPE transport never fires the main shell's read -t
# timeout, the round-131 N8 class): the poll calls the shared
# shell_protocol_poll_read with a 1 s window, and that reader carries the
# bounded pipe read in a trap-cleared command substitution plus the FIFO
# single-record background reader.
grep -Fq 'shell_protocol_poll_read 1 "$proto_answer_file"' "$HELPER" \
    || { echo 'FAIL: the interactive runner lost the transport-aware polled ANSWER read' >&2; exit 1; }
grep -Fq 'read -r -t "$window" tag id encoded' "$HELPER" \
    || { echo 'FAIL: the transport-aware ANSWER read lost its bounded pipe read' >&2; exit 1; }
grep -Fq '"PROMPT"$'"'"'\t'"'"'"$request_id"$'"'"'\t'"'"'"$pump_token"$'"'"'\t'"'"'*' "$HELPER" \
    || { echo 'FAIL: the broker lost the token-matching PROMPT passthrough for the active request' >&2; exit 1; }
grep -Fq 'printf '"'"'PROMPT\t%s\t%s\n'"'"' "$request_id" "$prompt_payload"' "$HELPER" \
    || { echo 'FAIL: the broker does not re-emit authenticated prompts in the 3-field GUI form' >&2; exit 1; }
grep -Fq 'interactive prompt was cancelled or no answer arrived in time' "$HELPER" \
    || { echo 'FAIL: the no-answer fail-closed message is missing' >&2; exit 1; }
grep -Fq 'interactive prompt was cancelled, so the command cannot continue' "$HELPER" \
    || { echo 'FAIL: the empty-answer cancel message is missing' >&2; exit 1; }
grep -Fq 'Chroot shell command was cancelled at an interactive prompt.' "$HELPER" \
    || { echo 'FAIL: the cancelled chroot shell is not reported' >&2; exit 1; }
grep -Fq 'msg_log host-shell-cancelled' "$HELPER" \
    || { echo 'FAIL: the cancelled running-host shell is not reported' >&2; exit 1; }
grep -Fq 'command -v script' "$HELPER" \
    || { echo 'FAIL: the PTY tool probe is missing' >&2; exit 1; }
grep -Fq 'setsid' "$HELPER" \
    || { echo 'FAIL: the process-group leader for the interactive runner is missing' >&2; exit 1; }
grep -q 'shell_interactive_ready && interactive_run=1' <<<"$chroot_shell_body" \
    || { echo 'FAIL: the chroot shell does not arm the interactive channel' >&2; exit 1; }
grep -q 'shell_interactive_ready && interactive_run=1' <<<"$host_shell_body" \
    || { echo 'FAIL: the running-host shell does not arm the interactive channel' >&2; exit 1; }
grep -q 'shell_run_interactive "$transcript" "$CHROOT_SHELL_TIMEOUT_SECONDS"' <<<"$chroot_shell_body" \
    || { echo 'FAIL: the chroot shell does not call the interactive runner' >&2; exit 1; }
grep -q 'shell_run_interactive "$transcript" 300' <<<"$host_shell_body" \
    || { echo 'FAIL: the running-host shell does not call the interactive runner' >&2; exit 1; }
# The interactive branch drops the non-interactive frontend switches so
# debconf/dpkg questions reach the popup; the plain branch keeps them and
# stays bound to /dev/null.
grep -q 'DEBIAN_FRONTEND=noninteractive' <<<"$chroot_shell_body" \
    || { echo 'FAIL: the plain chroot shell lost its non-interactive frontend' >&2; exit 1; }

# A5-01/A5-03/A5-05/A5-09/A1-09 wiring: the deadline is checked at the top of
# every pump iteration (EPOCHSECONDS with a date fallback), the dead-runner
# drain reads are bounded, the answer echo is redacted through the same filter
# logic, EOF is distinguished from a read timeout, and SIGPIPE is ignored.
interactive_body="$(sed -n '/^shell_run_interactive()/,/^}/p' "$HELPER")"
grep -Fq 'shell_now_epoch()' "$HELPER" \
    || { echo 'FAIL: the epoch clock helper is missing' >&2; exit 1; }
grep -Fq 'if (( now - begin >= deadline )); then' <<<"$interactive_body" \
    || { echo 'FAIL: the interactive pump lost the top-of-loop deadline check' >&2; exit 1; }
grep -Fq 'read -r -n 1 -t 2 -u 8 ch' <<<"$(sed -n '/^shell_pump_drain_dead()/,/^}/p' "$HELPER")" \
    || { echo 'FAIL: the dead-runner drain is not a bounded timed read' >&2; exit 1; }
grep -Fq '+ 5' <<<"$(sed -n '/^shell_pump_drain_dead()/,/^}/p' "$HELPER")" \
    || { echo 'FAIL: the dead-runner drain lost its deadline cap' >&2; exit 1; }
grep -Fq 'shell_expected_echo' <<<"$interactive_body" \
    || { echo 'FAIL: the interactive pump does not compute the expected answer echo' >&2; exit 1; }
grep -Fq 'redact_active=1' <<<"$interactive_body" \
    || { echo 'FAIL: the interactive pump does not arm the answer-echo redaction' >&2; exit 1; }
grep -Fq 'read_rc > 128' <<<"$interactive_body" \
    || { echo 'FAIL: the interactive pump does not distinguish a read timeout from EOF' >&2; exit 1; }
grep -Fq 'never emit a PROMPT' <<<"$interactive_body" \
    || { echo 'FAIL: the EOF path does not document the never-PROMPT rule' >&2; exit 1; }
grep -Fq "trap '' PIPE" "$HELPER" \
    || { echo 'FAIL: the SIGPIPE guards are missing' >&2; exit 1; }
# A1-06/A1-07 wiring: bounded protocol reads, overrun skip and the secret gate.
grep -Fq 'session_read_bounded()' "$HELPER" \
    || { echo 'FAIL: the bounded protocol reader is missing' >&2; exit 1; }
grep -Fq 'session_skip_to_end' "$HELPER" \
    || { echo 'FAIL: the bounded skip-to-END recovery is missing' >&2; exit 1; }
grep -Fq 'session_read_bounded 262144' "$HELPER" \
    || { echo 'FAIL: ARG/SECRET records are not bounded to 262144 encoded bytes' >&2; exit 1; }
grep -Fq 'decoded_total > 4194304' "$HELPER" \
    || { echo 'FAIL: the per-request 4 MiB decoded cap is missing' >&2; exit 1; }
grep -Fq 'A privileged-session secret is only permitted for the unlock command.' "$HELPER" \
    || { echo 'FAIL: the secret verb gate is missing' >&2; exit 1; }
# A5-08: the apt intent probe targets the chroot's own apt for offline targets.
grep -Fq 'RUNNING_HOST_MODE != 1 )) && [[ -n "$TARGET_ROOT" && -x "$TARGET_ROOT/usr/bin/apt" ]]' "$HELPER" \
    || { echo 'FAIL: the apt intent probe does not chroot into the target apt' >&2; exit 1; }
# A5-11: the chroot shell exits 124/125 explicitly instead of a generic 1.
grep -Fq 'exit 125' <<<"$chroot_shell_body" \
    || { echo 'FAIL: the chroot shell does not exit 125 on a prompt cancel' >&2; exit 1; }
grep -Fq 'exit 124' <<<"$chroot_shell_body" \
    || { echo 'FAIL: the chroot shell does not exit 124 on the deadline' >&2; exit 1; }

# The chroot shell neuters snapper's apt hook (Debian/TUXEDO
# /etc/apt/apt.conf.d/80snapper): its DPkg::Pre/Post-Invoke `snapper
# create|cleanup` runs can only fail on the absent system bus and print
# "Failure (org.freedesktop.DBus.Error.FileNotFound)."  The hook's documented
# kill-switch travels in the command environment (the hook itself is `|| true`,
# so skipping it cannot change the transaction).  The running-host shell keeps
# real host snapshots and must never receive the switch.
grep -Fq 'DISABLE_APT_SNAPSHOT=yes' <<<"$chroot_shell_body" \
    || { echo 'FAIL: the chroot shell does not carry the snapper apt-hook kill-switch' >&2; exit 1; }
if grep -Fq 'DISABLE_APT_SNAPSHOT=yes' <<<"$host_shell_body"; then
    echo 'FAIL: the running-host shell must keep real snapper snapshots' >&2
    exit 1
fi

# The environment switch alone cannot win where the target's
# /etc/default/snapper forces DISABLE_APT_SNAPSHOT="no" (the hook sources it
# before testing the variable), so the chroot session setup adds an
# evidence-based guard: it applies only when the target proves BOTH an
# executable /usr/bin/snapper AND an apt config referencing snapper (scanned
# under /etc/apt/apt.conf and /etc/apt/apt.conf.d/ — no hardcoded hook file
# names), it bind-mounts a session-tmp stub (never written to the target disk)
# read-only over the target's /etc/default/snapper, and it records the bind in
# MOUNTS so the EXIT cleanup detaches it in the normal reverse order.
grep -q '^chroot_shell_guard_snapper()' "$HELPER" \
    || { echo 'FAIL: the snapper guard function is missing' >&2; exit 1; }
guard_block="$(sed -n '/^chroot_shell_guard_snapper()/,/^}/p' "$HELPER")"
[[ -n "$guard_block" ]] || { echo 'FAIL: the snapper guard body is missing' >&2; exit 1; }
grep -Fq '[[ -x "$TARGET_ROOT/usr/bin/snapper" ]]' <<<"$guard_block" \
    || { echo 'FAIL: the snapper guard does not probe the target snapper binary' >&2; exit 1; }
grep -Fq 'grep -rqs -- '"'"'snapper'"'"' "$TARGET_ROOT/etc/apt/apt.conf" "$TARGET_ROOT/etc/apt/apt.conf.d"' <<<"$guard_block" \
    || { echo 'FAIL: the snapper guard does not scan the target apt config for snapper references' >&2; exit 1; }
grep -Fq 'snapper-default-guard' <<<"$guard_block" \
    || { echo 'FAIL: the snapper guard stub is not generated in the session directory' >&2; exit 1; }
grep -Fq 'DISABLE_APT_SNAPSHOT="yes"' <<<"$guard_block" \
    || { echo 'FAIL: the snapper guard stub does not declare the kill-switch' >&2; exit 1; }
grep -Fq 'Temporary Boot Bitch guard' <<<"$guard_block" \
    || { echo 'FAIL: the snapper guard stub is not marked as temporary' >&2; exit 1; }
grep -Fq 'mount --bind "$stub" "$target_file"' <<<"$guard_block" \
    || { echo 'FAIL: the snapper guard does not bind the stub over the target default file' >&2; exit 1; }
grep -Fq 'mount -o remount,bind,ro "$target_file"' <<<"$guard_block" \
    || { echo 'FAIL: the snapper guard bind is not read-only' >&2; exit 1; }
grep -Fq 'MOUNTS+=("$target_file")' <<<"$guard_block" \
    || { echo 'FAIL: the snapper guard bind is not recorded for cleanup' >&2; exit 1; }
grep -Fq 'msg_log snapper-guard-active' <<<"$guard_block" \
    || { echo 'FAIL: the snapper guard lost its evidence-named session log line' >&2; exit 1; }
# A2-08: a failed guard bind must warn (session log evidence) and continue;
# it must never abort the reviewed command.
grep -Fq 'msg_log snapper-guard-bind-failed' <<<"$guard_block" \
    || { echo 'FAIL: the snapper guard does not log a WARNING when its bind fails' >&2; exit 1; }
grep -Fq 'chroot_shell_guard_snapper' <<<"$chroot_shell_body" \
    || { echo 'FAIL: the chroot shell does not apply the snapper guard' >&2; exit 1; }
if grep -Fq 'chroot_shell_guard_snapper' <<<"$host_shell_body"; then
    echo 'FAIL: the running-host shell must never apply the snapper guard' >&2
    exit 1
fi

# Round 20 (ITEM 1): both shell paths run the command with a REAL terminal
# identifier — the caller's TERM carried (xterm as the fallback), never
# TERM=dumb, which made apt's pager print "WARNING: terminal is not fully
# functional" and block on RETURN — and a sane pager default (cat unless the
# caller explicitly carries a PAGER).  The output still streams through the
# byte-level transcript filter, which drops ANSI CSI/OSC sequences and BEL
# and normalizes CR/CRLF.
grep -q '^shell_term_value()' "$HELPER" \
    || { echo 'FAIL: the shell TERM policy function is missing' >&2; exit 1; }
grep -q '^shell_pager_value()' "$HELPER" \
    || { echo 'FAIL: the shell PAGER policy function is missing' >&2; exit 1; }
grep -q 'shell_term_value' <<<"$chroot_shell_body" \
    || { echo 'FAIL: the chroot shell does not carry the sanitized TERM' >&2; exit 1; }
grep -q 'shell_term_value' <<<"$host_shell_body" \
    || { echo 'FAIL: the running-host shell does not carry the sanitized TERM' >&2; exit 1; }
grep -q 'shell_pager_value' <<<"$chroot_shell_body" \
    || { echo 'FAIL: the chroot shell does not carry the pager default' >&2; exit 1; }
grep -q 'shell_pager_value' <<<"$host_shell_body" \
    || { echo 'FAIL: the running-host shell does not carry the pager default' >&2; exit 1; }
if grep -q 'TERM=dumb' <<<"$chroot_shell_body" || grep -q 'TERM=dumb' <<<"$host_shell_body"; then
    echo 'FAIL: a shell command environment still pins TERM=dumb (round-20 regression)' >&2
    exit 1
fi
# The policy functions themselves must fall back to xterm/cat on unsafe values.
term_fn="$(sed -n '/^shell_term_value()/,/^}/p' "$HELPER")"
pager_fn="$(sed -n '/^shell_pager_value()/,/^}/p' "$HELPER")"
grep -q 'term="xterm"' <<<"$term_fn" \
    || { echo 'FAIL: shell_term_value lost the xterm fallback' >&2; exit 1; }
grep -q 'pager="cat"' <<<"$pager_fn" \
    || { echo 'FAIL: shell_pager_value lost the cat fallback' >&2; exit 1; }
grep -q '^shell_stream_filter()' "$HELPER"
grep -q '^shell_filter_byte()' "$HELPER"
grep -q 'SHELL_FILTER_ESC' "$HELPER"
grep -q '\[@-~\]' "$HELPER" \
    || { echo 'FAIL: the transcript filter lost the CSI final-byte class' >&2; exit 1; }
grep -Fq 'shell_stream_filter | tee' <<<"$chroot_shell_body" \
    || { echo 'FAIL: the plain chroot shell does not stream through the transcript filter' >&2; exit 1; }
grep -Fq 'shell_stream_filter | tee' <<<"$host_shell_body" \
    || { echo 'FAIL: the plain running-host shell does not stream through the transcript filter' >&2; exit 1; }
grep -q 'shell_pump_input_byte "$ch"' <<<"$(sed -n '/^shell_run_interactive()/,/^}/p' "$HELPER")" \
    || { echo 'FAIL: the interactive pump does not use the redacting transcript filter' >&2; exit 1; }

# Target chroots receive a private writable /dev tmpfs instead of the
# read-only recovery-host /dev bind.  rpm/dnf5 package payloads that own /dev
# (for example Fedora's filesystem package) must be unpackable, but no write
# may reach the running host's /dev.
grep -q '^populate_writable_dev()' "$HELPER"
grep -q '^        dev-rw)$' "$HELPER"
dev_rw_block="$(sed -n '/^        dev-rw)$/,/^            ;;/p' "$HELPER")"
[[ -n "$dev_rw_block" ]] || { echo 'FAIL: mount_special has no dev-rw case' >&2; exit 1; }
grep -Fq 'mount -t tmpfs -o mode=755,nosuid,size=64M tmpfs "$destination"' <<<"$dev_rw_block" \
    || { echo 'FAIL: the private target /dev is not a writable tmpfs' >&2; exit 1; }
grep -Fq 'populate_writable_dev "$destination"' <<<"$dev_rw_block" \
    || { echo 'FAIL: the private target /dev is not populated' >&2; exit 1; }
if grep -q 'nodev' <<<"$dev_rw_block"; then
    echo 'FAIL: the private target /dev must allow device nodes' >&2
    exit 1
fi
# The private /dev must carry a fresh devpts instance for target-side PTY
# allocation (posix_openpt): gid=5 for the tty group, ptmxmode=000 so only the
# chroot root can use the instance's ptmx, and the copied host /dev/ptmx node
# (5:2, which would address the running host's devpts instance) replaced by a
# link into the private instance.
grep -Fq 'mount -t devpts -o newinstance,gid=5,mode=620,ptmxmode=000 devpts "$destination/pts"' <<<"$dev_rw_block" \
    || { echo 'FAIL: the private target /dev does not mount a fresh devpts instance' >&2; exit 1; }
grep -Fq 'ln -s pts/ptmx "$destination/ptmx"' <<<"$dev_rw_block" \
    || { echo 'FAIL: the target /dev/ptmx is not linked into the private devpts instance' >&2; exit 1; }
# The devpts mount must be recorded in MOUNTS after its /dev tmpfs parent so
# the EXIT cleanup unmounts it in the same reverse-order path as /dev.
mount_special_block="$(sed -n '/^mount_special()/,/^}/p' "$HELPER")"
grep -Fq 'MOUNTS+=("$destination/pts")' <<<"$mount_special_block" \
    || { echo 'FAIL: the private devpts mount is not recorded for cleanup' >&2; exit 1; }
awk '
    /^mount_special\(\)/ { in_fn = 1 }
    in_fn && index($0, "MOUNTS+=(\"$destination\")") { saw_parent = 1 }
    in_fn && saw_parent && index($0, "MOUNTS+=(\"$destination/pts\")") { pts_after_parent = 1 }
    in_fn && /^}/ { exit }
    END { exit(pts_after_parent ? 0 : 1) }
' <<<"$mount_special_block" \
    || { echo 'FAIL: the devpts mount is not recorded after its /dev parent for reverse cleanup' >&2; exit 1; }
cleanup_block="$(sed -n '/^cleanup()/,/^}/p' "$HELPER")"
grep -Fq 'for (( idx=${#MOUNTS[@]}-1; idx>=0; --idx ))' <<<"$cleanup_block" \
    || { echo 'FAIL: the cleanup path does not unmount MOUNTS in reverse order' >&2; exit 1; }
grep -Fq 'umount "$mountpoint" 2>/dev/null || true' <<<"$cleanup_block" \
    || { echo 'FAIL: the cleanup path lost the recorded-mount unmount' >&2; exit 1; }
# Four chroot installs: prepare_target rw, promote_target_rw,
# snapshot_mount_promoted_root_rw and the running-host rollback scratch chroot.
[[ "$(grep -c 'mount_special dev-rw none "\$TARGET_ROOT/dev"' "$HELPER")" == 4 ]] \
    || { echo 'FAIL: not every offline chroot installs the private writable /dev' >&2; exit 1; }
if grep -Eq 'mount_special rbind-ro /dev|remount,bind,rw,rec .*dev' "$HELPER"; then
    echo 'FAIL: the target /dev is still the recovery host bind' >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# Source the helper ONCE at top level so every fixture subshell below inherits
# its functions and globals via fork instead of re-parsing the 1.3 MB helper
# (38 re-sources collapse to 1).  Each fixture still runs in its own subshell,
# so a fixture's stubs and globals never leak into the next one; reset_helper_state
# restores the pristine helper globals in-process where a clean copy is needed,
# which is what a fresh source used to do.  Traps are deliberately not re-armed:
# subshells do not inherit the helper's EXIT/INT/TERM/HUP traps and every
# fixture disarms its own.
# ---------------------------------------------------------------------------
source <(sed '/^main "$@"/d' "$HELPER")
trap - EXIT INT TERM HUP USR1
HELPER_GLOBALS_RESTORE="$(
    declare -p \
        | grep -v '^declare -f ' \
        | grep -vE '^declare -[a-zA-Z]*r[a-zA-Z]* ' \
        | grep -vE '^declare -[a-zA-Z]* (BASH[A-Z_]*|PPID|_|EPOCH[A-Z_]*|SRANDOM|RANDOM|SECONDS|LINENO|FUNCNAME|PIPESTATUS|GROUPS|DIRSTACK|SHLVL|UID|EUID|BASHPID|OPTIND|OPTERR|IFS|PS[0-9]|HIST[A-Z_]*|COMP_[A-Z_]*|SHELLOPTS|OSTYPE|HOSTTYPE|MACHTYPE|PWD|OLDPWD|HOME|TERM|DISPLAY|SHELL|BASH_ARGV0|BASH_ENV|TMPDIR|MAIL|MAILCHECK|MAILPATH|LANG|LC_[A-Z_]*)[=(]' \
        | sed 's/^declare /declare -g /' || true
)"
reset_helper_state()
{
    eval "$HELPER_GLOBALS_RESTORE"
}

# Reap every still-live direct fixture job and its descendants. Fixtures whose
# broker/runner topology owns background readers install this as their EXIT
# trap: a normal return, assertion failure or signal can never strand a reader
# with the contract's stdout/stderr pipe still open.
reap_contract_jobs()
{
    local pids="" pid=""
    pids="$(jobs -pr)"
    for pid in $pids; do
        terminate_helper_tree "$pid"
    done
    wait 2>/dev/null || true
}

# populate_writable_dev copies the host device tree without recursing into the
# nested /dev mounts and always provides the essential device nodes.
dev_populate_root=""
dev_filter_root=""
shell_stub_root=""
cleanup_dev_contract()
{
    [[ -n "$dev_populate_root" ]] && rm -rf -- "$dev_populate_root"
    [[ -n "$dev_filter_root" ]] && rm -rf -- "$dev_filter_root"
    [[ -n "$shell_stub_root" ]] && rm -rf -- "$shell_stub_root"
}
trap cleanup_dev_contract EXIT
dev_populate_root="$(mktemp -d)"
mkdir -p "$dev_populate_root/src/disk/by-uuid" "$dev_populate_root/src/input" \
    "$dev_populate_root/src/pts" "$dev_populate_root/src/shm" "$dev_populate_root/src/mqueue"
printf 'uuid\n' > "$dev_populate_root/src/disk/by-uuid/abc"
ln -s ../../null "$dev_populate_root/src/disk/by-uuid/null-link"
printf 'input\n' > "$dev_populate_root/src/input/event0"
printf 'pts\n' > "$dev_populate_root/src/pts/inside"
printf 'shm\n' > "$dev_populate_root/src/shm/inside"
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    MOUNTS=()
    populate_writable_dev "$dev_populate_root/dst" "$dev_populate_root/src" || exit 1
    [[ "$(cat "$dev_populate_root/dst/disk/by-uuid/abc" 2>/dev/null)" == uuid ]] || exit 1
    [[ "$(readlink "$dev_populate_root/dst/disk/by-uuid/null-link" 2>/dev/null)" == ../../null ]] || exit 1
    [[ "$(cat "$dev_populate_root/dst/input/event0" 2>/dev/null)" == input ]] || exit 1
    [[ -d "$dev_populate_root/dst/pts" && ! -e "$dev_populate_root/dst/pts/inside" ]] || exit 1
    [[ -d "$dev_populate_root/dst/shm" && ! -e "$dev_populate_root/dst/shm/inside" ]] || exit 1
    [[ "$(stat -c '%a' "$dev_populate_root/dst/shm" 2>/dev/null)" == 1777 ]] || exit 1
    [[ -L "$dev_populate_root/dst/fd" && "$(readlink "$dev_populate_root/dst/fd" 2>/dev/null)" == /proc/self/fd ]] || exit 1
) || { echo 'FAIL: populate_writable_dev did not populate a private /dev' >&2; exit 1; }

# A1-02/A3-01: when the source is the real /dev, populate_writable_dev
# dispatches to the filtered populate, and the permissive tree copy stays
# available for the contract-test override source (the block above).
grep -q '^populate_writable_dev_filtered()' "$HELPER" \
    || { echo 'FAIL: the filtered private /dev populate function is missing' >&2; exit 1; }
grep -Fq 'populate_writable_dev_filtered "$destination" "$source"' "$HELPER" \
    || { echo 'FAIL: the real-/dev populate is not filtered' >&2; exit 1; }
grep -Fq 'cp -a "$entry" "$destination/$name" 2>/dev/null || true' "$HELPER" \
    || { echo 'FAIL: the permissive populate copy for the contract-test override source is gone' >&2; exit 1; }
grep -Fq "stat -c '%F %t %T'" "$HELPER" \
    || { echo 'FAIL: the filtered populate does not match devices by maj:min via stat' >&2; exit 1; }
grep -Fq "'character special file'|'character device'" "$HELPER" \
    || { echo 'FAIL: the filtered populate does not accept both GNU and BusyBox stat spellings' >&2; exit 1; }
grep -Fq 'disk/by-*/*' "$HELPER" \
    || { echo 'FAIL: the filtered populate does not recreate disk/by-* links' >&2; exit 1; }
grep -Fq 'retains its mknod capability' "$HELPER" \
    || { echo 'FAIL: the filtered populate lost the documented mknod escape-hatch intent' >&2; exit 1; }

# Behavioural filter check with a fake source tree: device identity is
# reported through a stat stub (both the GNU and the BusyBox %F spelling),
# the top-disk resolution is stubbed, and only the selected-disk devices plus
# the essential nodes may reach the destination.
dev_filter_root="$(mktemp -d)"
mkdir -p "$dev_filter_root/src/disk/by-uuid" "$dev_filter_root/src/disk/by-id" \
    "$dev_filter_root/src/mapper" "$dev_filter_root/src/input" \
    "$dev_filter_root/src/pts" "$dev_filter_root/src/shm"
for filter_node in null zero full random urandom tty console sda sda1 sdb sdb1 dm-1 kvm plain-file sock; do
    : > "$dev_filter_root/src/$filter_node"
done
: > "$dev_filter_root/src/mapper/control"
: > "$dev_filter_root/src/mapper/crypt-target"
: > "$dev_filter_root/src/mapper/vg-foreign"
: > "$dev_filter_root/src/input/event0"
mkfifo "$dev_filter_root/src/fifo"
ln -s ../../sda1 "$dev_filter_root/src/disk/by-uuid/target-uuid"
ln -s ../../sdb1 "$dev_filter_root/src/disk/by-uuid/foreign-uuid"
ln -s ../../sda "$dev_filter_root/src/disk/by-id/ata-target"
ln -s ../../sdb "$dev_filter_root/src/disk/by-id/ata-foreign"
# A1-02/A5-13: mirror the real recovery-host mapper geometry (for example
# /dev/mapper/luks-* -> ../dm-N): a mapper symlink to an allowed dm node must
# be recreated with its original link text so grub-probe's
# canonicalize_file_name resolves it inside the private /dev; a mapper
# symlink to a foreign device must never be recreated.
ln -s ../dm-1 "$dev_filter_root/src/mapper/luks-root"
ln -s ../sdb "$dev_filter_root/src/mapper/luks-foreign"
ln -s /proc/kcore "$dev_filter_root/src/core"

run_dev_filter_case()
{
    local style="$1"
    (
        reset_helper_state
        trap - EXIT INT TERM HUP
        MOUNTS=()
        TARGET_DISK=/dev/sda
        SESSION_LOG="$dev_filter_root/session-$style.log"
        : > "$SESSION_LOG"
        stat()
        {
            shift 2
            [[ "${1:-}" == -- ]] && shift
            local path="${1:-}" name ftype="" major="" minor=""
            name="$(basename -- "$path")"
            case "$name" in
                null) major=1; minor=3 ;;
                zero) major=1; minor=5 ;;
                full) major=1; minor=7 ;;
                random) major=1; minor=8 ;;
                urandom) major=1; minor=9 ;;
                tty) major=5; minor=0 ;;
                console) major=5; minor=1 ;;
                control) major=a; minor=ec ;;
                kvm) major=a; minor=e8 ;;
                event0) major=d; minor=40 ;;
                sda|sda1|sdb|sdb1|dm-1|crypt-target|vg-foreign) major=8; minor=0 ;;
            esac
            case "$name" in
                null|zero|full|random|urandom|tty|console|control|kvm|event0)
                    [[ "$style" == busybox ]] && ftype='character device' || ftype='character special file' ;;
                sda|sda1|sdb|sdb1|crypt-target|vg-foreign|dm-1)
                    [[ "$style" == busybox ]] && ftype='block device' || ftype='block special file' ;;
                *) ftype='regular file' ;;
            esac
            printf '%s %s %s\n' "$ftype" "$major" "$minor"
        }
        top_disks_for()
        {
            case "$1" in
                */sdb|*/sdb1|*/vg-foreign) printf '%s\n' /dev/sdb ;;
                */sda|*/sda1|*/crypt-target|*/dm-1) printf '%s\n' /dev/sda ;;
                *) return 1 ;;
            esac
        }
        populate_writable_dev_filtered "$dev_filter_root/dst-$style" "$dev_filter_root/src" || exit 1
    ) > "$dev_filter_root/filter-$style.log" 2>&1
}

if ! run_dev_filter_case gnu; then
    echo 'FAIL: the filtered private /dev populate failed (GNU stat spelling)' >&2
    cat "$dev_filter_root/filter-gnu.log" >&2
    exit 1
fi
if ! run_dev_filter_case busybox; then
    echo 'FAIL: the filtered private /dev populate failed (BusyBox stat spelling)' >&2
    cat "$dev_filter_root/filter-busybox.log" >&2
    exit 1
fi
for filter_style in gnu busybox; do
    filter_dst="$dev_filter_root/dst-$filter_style"
    for filter_essential in null zero full random urandom tty console; do
        [[ -e "$filter_dst/$filter_essential" ]] \
            || { echo "FAIL: essential node $filter_essential is missing from the filtered /dev ($filter_style)" >&2; exit 1; }
    done
    [[ -e "$filter_dst/mapper/control" ]] \
        || { echo "FAIL: the device-mapper control node is missing from the filtered /dev ($filter_style)" >&2; exit 1; }
    [[ -e "$filter_dst/sda" && -e "$filter_dst/sda1" ]] \
        || { echo "FAIL: selected-disk block devices are missing from the filtered /dev ($filter_style)" >&2; exit 1; }
    [[ -e "$filter_dst/mapper/crypt-target" ]] \
        || { echo "FAIL: the selected-disk mapper is missing from the filtered /dev ($filter_style)" >&2; exit 1; }
    [[ ! -e "$filter_dst/sdb" && ! -e "$filter_dst/sdb1" ]] \
        || { echo "FAIL: a foreign-disk block device reached the filtered /dev ($filter_style)" >&2; exit 1; }
    [[ ! -e "$filter_dst/mapper/vg-foreign" ]] \
        || { echo "FAIL: a foreign-disk mapper reached the filtered /dev ($filter_style)" >&2; exit 1; }
    [[ -L "$filter_dst/disk/by-uuid/target-uuid" && "$(readlink "$filter_dst/disk/by-uuid/target-uuid")" == ../../sda1 ]] \
        || { echo "FAIL: the allowed by-uuid link was not recreated ($filter_style)" >&2; exit 1; }
    [[ -L "$filter_dst/disk/by-id/ata-target" ]] \
        || { echo "FAIL: the allowed by-id link was not recreated ($filter_style)" >&2; exit 1; }
    [[ ! -L "$filter_dst/disk/by-uuid/foreign-uuid" && ! -e "$filter_dst/disk/by-uuid/foreign-uuid" ]] \
        || { echo "FAIL: a by-uuid link to a foreign device was recreated ($filter_style)" >&2; exit 1; }
    [[ ! -L "$filter_dst/disk/by-id/ata-foreign" && ! -e "$filter_dst/disk/by-id/ata-foreign" ]] \
        || { echo "FAIL: a by-id link to a foreign device was recreated ($filter_style)" >&2; exit 1; }
    # A1-02/A5-13: the mapper alias link to an allowed dm node is recreated
    # with its ORIGINAL link text (../dm-1) and resolves inside the private
    # /dev to the copied node -- exactly what grub-probe's canonicalize step
    # needs -- while a mapper link to a foreign device stays refused.
    [[ -e "$filter_dst/dm-1" ]] \
        || { echo "FAIL: the selected-disk dm node is missing from the filtered /dev ($filter_style)" >&2; exit 1; }
    [[ -L "$filter_dst/mapper/luks-root" && "$(readlink "$filter_dst/mapper/luks-root")" == ../dm-1 ]] \
        || { echo "FAIL: the allowed mapper symlink was not recreated with its original link text ($filter_style)" >&2; exit 1; }
    [[ "$(readlink -f "$filter_dst/mapper/luks-root" 2>/dev/null || true)" == "$dev_filter_root/dst-$filter_style/dm-1" ]] \
        || { echo "FAIL: the recreated mapper symlink does not resolve to the copied dm node inside the private /dev ($filter_style)" >&2; exit 1; }
    [[ ! -L "$filter_dst/mapper/luks-foreign" && ! -e "$filter_dst/mapper/luks-foreign" ]] \
        || { echo "FAIL: a mapper link to a foreign device was recreated ($filter_style)" >&2; exit 1; }
    [[ ! -e "$filter_dst/kvm" && ! -e "$filter_dst/input/event0" ]] \
        || { echo "FAIL: a non-essential character device reached the filtered /dev ($filter_style)" >&2; exit 1; }
    [[ ! -e "$filter_dst/plain-file" && ! -e "$filter_dst/sock" && ! -e "$filter_dst/fifo" && ! -e "$filter_dst/core" && ! -L "$filter_dst/core" ]] \
        || { echo "FAIL: a plain file, socket, fifo or non-device symlink reached the filtered /dev ($filter_style)" >&2; exit 1; }
    [[ -L "$filter_dst/fd" && "$(readlink "$filter_dst/fd")" == /proc/self/fd ]] \
        || { echo "FAIL: the /dev/fd proc link is missing from the filtered /dev ($filter_style)" >&2; exit 1; }
    [[ -d "$filter_dst/pts" && -d "$filter_dst/shm" ]] \
        || { echo "FAIL: the pts/shm directories are missing from the filtered /dev ($filter_style)" >&2; exit 1; }
    [[ "$(stat -c '%a' -- "$filter_dst/shm")" == 1777 ]] \
        || { echo "FAIL: the filtered /dev/shm mode is not 1777 ($filter_style)" >&2; exit 1; }
done

# Behavioural check with stubbed chroot/timeout runners: the command must
# receive stdin from /dev/null and the non-interactive dnf5/apt environment,
# and a prompt abort must be explained with the non-interactive flag in the
# command output and the session log.
shell_stub_root="$(mktemp -d)"
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    SESSION_DIR="$shell_stub_root"
    SESSION_LOG="$shell_stub_root/session.log"
    TARGET_ROOT="$shell_stub_root/target"
    mkdir -p "$TARGET_ROOT"
    prepare_target() { :; }
    # Mirror the production log() closely enough that the failure message is
    # observable in both the request output and the session log.
    log() { printf '%s\n' "$*" | tee -a "$SESSION_LOG" >&2; }
    # Drop timeout's options and duration, then run the wrapped command in this
    # shell process so the redirections under test stay observable.
    timeout()
    {
        while (( $# )) && [[ "$1" == -* || "$1" =~ ^[0-9]+$ ]]; do
            if [[ "$1" == "--kill-after" ]]; then shift 2; else shift; fi
        done
        "$@"
    }
    chroot()
    {
        printf '%s\n' "$@" > "$shell_stub_root/args"
        # Inspect the running command's own fd 0: the helper redirects the
        # whole chroot invocation from /dev/null. /proc/self (not the test
        # script's $$) reflects the redirection and stays meaningful no matter
        # what stdin ctest or CI hands to this script.
        readlink "/proc/self/fd/0" > "$shell_stub_root/stdin" 2>/dev/null || true
        printf 'Is this ok [y/N]: ' >&2
        return 1
    }
    # fail() exits the shell, so keep the request in a nested subshell and
    # absorb its status here.
    ( run_chroot_shell 'dnf update' ) > "$shell_stub_root/output" 2>&1 || true
)
grep -Fxq '/dev/null' "$shell_stub_root/stdin" \
    || { echo 'FAIL: the chroot shell command stdin is not /dev/null' >&2; exit 1; }
grep -Fq 'DNF5_FORCE_INTERACTIVE=0' "$shell_stub_root/args" \
    || { echo 'FAIL: the chroot shell command does not carry DNF5_FORCE_INTERACTIVE=0' >&2; exit 1; }
grep -Fq 'DEBIAN_FRONTEND=noninteractive' "$shell_stub_root/args" \
    || { echo 'FAIL: the chroot shell command does not carry DEBIAN_FRONTEND=noninteractive' >&2; exit 1; }
grep -Fq 'non-interactive flag' "$shell_stub_root/output" \
    || { echo 'FAIL: the interactive-prompt abort is not explained to the caller' >&2; exit 1; }
grep -Fq 'non-interactive flag' "$shell_stub_root/session.log" \
    || { echo 'FAIL: the interactive-prompt hint is missing from the session log' >&2; exit 1; }
grep -Fq 'Chroot shell command failed (exit code 1)' "$shell_stub_root/output" \
    || { echo 'FAIL: the failed chroot shell command is not reported in the output' >&2; exit 1; }
grep -Fq 'Chroot shell command failed (exit code 1)' "$shell_stub_root/session.log" \
    || { echo 'FAIL: the failed chroot shell command is not reported in the session log' >&2; exit 1; }

# A5-14: a command that does not exist in the target (exit 127) is explained
# with the target's detected package manager backend instead of leaving the
# user guessing which tool exists inside the chroot.
mkdir -p "$shell_stub_root/not-found"
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    SESSION_DIR="$shell_stub_root/not-found"
    SESSION_LOG="$shell_stub_root/not-found/session.log"
    TARGET_ROOT="$shell_stub_root/not-found/target"
    mkdir -p "$TARGET_ROOT"
    prepare_target() { :; }
    profile_target_backends() { TARGET_PACKAGE_MANAGERS=(pacman); }
    log() { printf '%s\n' "$*" | tee -a "$SESSION_LOG" >&2; }
    timeout()
    {
        while (( $# )) && [[ "$1" == -* || "$1" =~ ^[0-9]+$ ]]; do
            if [[ "$1" == "--kill-after" ]]; then shift 2; else shift; fi
        done
        "$@"
    }
    chroot()
    {
        printf "/bin/sh: line 1: apk: command not found\n" >&2
        return 127
    }
    ( run_chroot_shell 'apk update' ) > "$shell_stub_root/not-found/output" 2>&1 || true
)
grep -Fq "NOTE: command not found in the target; the target's package manager backend is pacman." \
    "$shell_stub_root/not-found/output" \
    || { echo 'FAIL: the chroot shell does not name the target package backend on exit 127' >&2; exit 1; }
grep -Fq "NOTE: command not found in the target; the target's package manager backend is pacman." \
    "$shell_stub_root/not-found/session.log" \
    || { echo 'FAIL: the chroot-shell backend hint is missing from the session log' >&2; exit 1; }
grep -Fq 'Chroot shell command failed (exit code 127)' "$shell_stub_root/not-found/output" \
    || { echo 'FAIL: the exit-127 chroot shell failure is not reported' >&2; exit 1; }

# Behavioural apt-upgrade retry for the chroot shell: a plain apt/apt-get
# upgrade that fails with the distribution policy message is retried once with
# full-upgrade (the caller's options are preserved) and the mapping line is
# emitted; the original policy failure stays in the transcript.
mkdir -p "$shell_stub_root/apt-retry"
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    SESSION_DIR="$shell_stub_root/apt-retry"
    SESSION_LOG="$shell_stub_root/apt-retry/session.log"
    TARGET_ROOT="$shell_stub_root/apt-retry/target"
    mkdir -p "$TARGET_ROOT"
    prepare_target() { :; }
    log() { printf '%s\n' "$*" | tee -a "$SESSION_LOG" >&2; }
    timeout()
    {
        while (( $# )) && [[ "$1" == -* || "$1" =~ ^[0-9]+$ ]]; do
            if [[ "$1" == "--kill-after" ]]; then shift 2; else shift; fi
        done
        "$@"
    }
    chroot()
    {
        local call
        call="$(cat "$shell_stub_root/apt-retry/calls" 2>/dev/null || echo 0)"
        call=$((call + 1))
        printf '%s\n' "$call" > "$shell_stub_root/apt-retry/calls"
        printf '%s\n' "$*" > "$shell_stub_root/apt-retry/args-$call"
        if (( call == 1 )); then
            printf "E: 'apt upgrade' is disabled on TUXEDO OS! Please use 'apt full-upgrade' instead.\n" >&2
            return 1
        fi
        printf 'mock full-upgrade completed\n'
        return 0
    }
    ( run_chroot_shell 'apt-get -y upgrade' ) > "$shell_stub_root/apt-retry/output" 2>&1 || true
)
apt_retry_root="$shell_stub_root/apt-retry"
[[ "$(cat "$apt_retry_root/calls")" == 2 ]] \
    || { echo 'FAIL: the chroot shell did not retry a policy-disabled apt upgrade exactly once' >&2; exit 1; }
if grep -Fq 'full-upgrade' "$apt_retry_root/args-1"; then
    echo 'FAIL: the first chroot shell attempt was already rewritten' >&2
    exit 1
fi
grep -Fq '/bin/sh -c apt-get -o Dpkg::Options::=--force-confdef' "$apt_retry_root/args-2" \
    || { echo 'FAIL: the chroot shell retry kept the round-196 never-prompt options' >&2; exit 1; }
grep -Fq -- '-y dist-upgrade' "$apt_retry_root/args-2" \
    || { echo 'FAIL: the chroot shell retry did not map apt-get upgrade to dist-upgrade with the original options' >&2; exit 1; }
grep -Fq "msg:apt-upgrade-disabled|param:apt-get -o Dpkg::Options::=--force-confdef" "$apt_retry_root/output" \
    || { echo 'FAIL: the chroot shell retry mapping is not reported to the caller with the actual retry command' >&2; exit 1; }
grep -Fq -- 'dist-upgrade' "$apt_retry_root/output" \
    || { echo 'FAIL: the chroot shell retry mapping does not name dist-upgrade' >&2; exit 1; }
grep -Fq 'disabled on TUXEDO OS' "$apt_retry_root/output" \
    || { echo 'FAIL: the chroot shell transcript lost the original policy failure' >&2; exit 1; }

# A dnf command and an apt command with an extra subcommand argument are not
# plain upgrades: they run exactly once and are never rewritten even when
# their output carries the same policy text.
for untouched_command in 'dnf update' 'apt-get upgrade extra'; do
    untouched_root="$shell_stub_root/untouched-$(printf '%s' "$untouched_command" | tr ' ' '-')"
    mkdir -p "$untouched_root"
    (
        reset_helper_state
        trap - EXIT INT TERM HUP
        SESSION_DIR="$untouched_root"
        SESSION_LOG="$untouched_root/session.log"
        TARGET_ROOT="$untouched_root/target"
        mkdir -p "$TARGET_ROOT"
        prepare_target() { :; }
        log() { printf '%s\n' "$*" | tee -a "$SESSION_LOG" >&2; }
        timeout()
        {
            while (( $# )) && [[ "$1" == -* || "$1" =~ ^[0-9]+$ ]]; do
                if [[ "$1" == "--kill-after" ]]; then shift 2; else shift; fi
            done
            "$@"
        }
        chroot()
        {
            printf '%s\n' "$*" >> "$untouched_root/calls"
            printf "E: 'apt upgrade' is disabled on TUXEDO OS! Please use 'apt full-upgrade' instead.\n" >&2
            return 1
        }
        ( run_chroot_shell "$untouched_command" ) > "$untouched_root/output" 2>&1 || true
    )
    [[ "$(wc -l < "$untouched_root/calls")" == 1 ]] \
        || { echo "FAIL: '$untouched_command' was retried but is not a plain apt upgrade" >&2; exit 1; }
    if grep -Fq 'msg:apt-upgrade-disabled' "$untouched_root/output"; then
        echo "FAIL: '$untouched_command' received the apt-upgrade mapping" >&2
        exit 1
    fi
done

# Evidence-based apt-intent translation for the chroot shell: a reviewed
# `apt <action>` command is probed through the target apt's own --help exit
# status (read-only evidence).  When this apt rejects the action, the command
# runs as apt-get with the mapping line logged; when apt accepts the action
# (or the backend is not Debian-family), the command runs verbatim.
apt_intent_root="$shell_stub_root/apt-intent"
mkdir -p "$apt_intent_root"
run_apt_intent_case()
{
    local case_root="$1" command="$2"
    mkdir -p "$case_root/target"
    # Model the TARGET's own apt (an offline target is probed through its
    # chroot's apt, never the host's).  APT_INTENT_NO_TARGET_APT=1 skips the
    # fake apt so a target with no /usr/bin/apt (Debian etch) is exercised.
    if [[ -z "${APT_INTENT_NO_TARGET_APT:-}" ]]; then
        mkdir -p "$case_root/target/usr/bin"
        : > "$case_root/target/usr/bin/apt"
        chmod +x "$case_root/target/usr/bin/apt"
    else
        # The no-apt case reuses a shared case root, so drop any fake apt a
        # previous case created; a target with no /usr/bin/apt is the point.
        rm -f "$case_root/target/usr/bin/apt"
    fi
    (
        reset_helper_state
        trap - EXIT INT TERM HUP
        SESSION_DIR="$case_root"
        SESSION_LOG="$case_root/session.log"
        TARGET_ROOT="$case_root/target"
        if [[ -n "${APT_INTENT_BACKEND:-}" ]]; then
            TARGET_PACKAGE_MANAGER="$APT_INTENT_BACKEND"
        fi
        prepare_target() { :; }
        log() { printf '%s\n' "$*" | tee -a "$SESSION_LOG" >&2; }
        timeout()
        {
            while (( $# )) && [[ "$1" == -* || "$1" =~ ^[0-9]+$ ]]; do
                if [[ "$1" == "--kill-after" ]]; then shift 2; else shift; fi
            done
            "$@"
        }
        chroot()
        {
            # Record every chroot invocation (the real command and the probe)
            # so the `/bin/sh -c ...` greps below observe the exact command.
            printf '%s\n' "$*" >> "$case_root/calls"
            # Emulate the read-only probe `chroot <root> apt <action> --help`
            # from the reject list; let the real command invocation through.
            if [[ "${2:-}" == "apt" && "${4:-}" == "--help" ]]; then
                if grep -Fxq "${3:-}" "$case_root/reject" 2>/dev/null; then
                    return 1
                fi
                return 0
            fi
            return 0
        }
        ( run_chroot_shell "$command" ) > "$case_root/output" 2>&1 || true
    )
}

printf 'full-upgrade\n' > "$apt_intent_root/reject"
run_apt_intent_case "$apt_intent_root" 'apt full-upgrade'
grep -Fq '/bin/sh -c apt-get -o Dpkg::Options::=--force-confdef' "$apt_intent_root/calls" \
    || { echo 'FAIL: a rejecting apt did not translate full-upgrade to apt-get dist-upgrade with the round-196 never-prompt options' >&2; exit 1; }
grep -Fq -- ' dist-upgrade' "$apt_intent_root/calls" \
    || { echo 'FAIL: a rejecting apt did not translate full-upgrade to apt-get dist-upgrade' >&2; exit 1; }
grep -Fq 'msg:apt-intent-translated|param:apt-get dist-upgrade' "$apt_intent_root/output" \
    || { echo 'FAIL: the apt-intent mapping line is missing from the request output' >&2; exit 1; }
grep -Fq 'msg:apt-intent-translated|param:apt-get dist-upgrade' "$apt_intent_root/session.log" \
    || { echo 'FAIL: the apt-intent mapping line is missing from the session log' >&2; exit 1; }

printf 'update\n' > "$apt_intent_root/reject"
run_apt_intent_case "$apt_intent_root" 'apt update'
grep -Fq '/bin/sh -c apt-get -o Dpkg::Options::=--force-confdef' "$apt_intent_root/calls" \
    || { echo 'FAIL: a rejecting apt did not translate apt update to apt-get update with the round-196 never-prompt options' >&2; exit 1; }
grep -Fq -- ' update' "$apt_intent_root/calls" \
    || { echo 'FAIL: a rejecting apt did not translate apt update to apt-get update' >&2; exit 1; }
grep -Fq 'msg:apt-intent-translated|param:apt-get update' "$apt_intent_root/output" \
    || { echo 'FAIL: the apt update mapping line is missing' >&2; exit 1; }

# An apt that supports the action runs the reviewed command with its action
# verbatim; the round-196 never-prompt translation still injects the conffile
# pair + the Origin/Label acceptance (logged through the same translated key).
: > "$apt_intent_root/reject"
: > "$apt_intent_root/calls"
run_apt_intent_case "$apt_intent_root" 'apt full-upgrade'
grep -Fq '/bin/sh -c apt -o Dpkg::Options::=--force-confdef' "$apt_intent_root/calls" \
    || { echo 'FAIL: a supporting apt command did not carry the round-196 never-prompt options' >&2; exit 1; }
grep -Fq -- ' full-upgrade' "$apt_intent_root/calls" \
    || { echo 'FAIL: a supporting apt command action was rewritten' >&2; exit 1; }
grep -Fq 'msg:apt-intent-translated|param:apt -o Dpkg::Options::=--force-confdef' "$apt_intent_root/output" \
    || { echo 'FAIL: the never-prompt translation line is missing' >&2; exit 1; }

# A known non-Debian backend never receives the apt rewrite even when the
# local apt would reject the action.
printf 'update\n' > "$apt_intent_root/reject"
: > "$apt_intent_root/calls"
APT_INTENT_BACKEND=dnf run_apt_intent_case "$apt_intent_root" 'apt update'
grep -Fq '/bin/sh -c apt update' "$apt_intent_root/calls" \
    || { echo 'FAIL: a non-Debian backend rewrote an apt command' >&2; exit 1; }

# An offline target with no /usr/bin/apt (e.g. Debian etch) must still
# translate `apt <action>` to apt-get: the host apt probe is host-mode-only,
# so the absent target apt can never fall through to the host's modern apt.
: > "$apt_intent_root/reject"
: > "$apt_intent_root/calls"
APT_INTENT_NO_TARGET_APT=1 run_apt_intent_case "$apt_intent_root" 'apt update'
grep -Fq '/bin/sh -c apt-get -o Dpkg::Options::=--force-confdef' "$apt_intent_root/calls" \
    || { echo 'FAIL: a target without /usr/bin/apt did not translate apt update to apt-get update with the round-196 never-prompt options' >&2; exit 1; }
grep -Fq -- ' update' "$apt_intent_root/calls" \
    || { echo 'FAIL: a target without /usr/bin/apt did not translate apt update to apt-get update' >&2; exit 1; }

# Behavioural apt-upgrade retry for the running-host shell: the same policy
# refusal is retried once with full-upgrade on the live host, and a successful
# retry is reported as a pass.
mkdir -p "$shell_stub_root/host-retry"
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    SESSION_DIR="$shell_stub_root/host-retry"
    SESSION_LOG="$shell_stub_root/host-retry/session.log"
    CURRENT_STAGE=""
    prepare_running_host() { :; }
    prepare_host_command_guard() { :; }
    log() { printf '%s\n' "$*" | tee -a "$SESSION_LOG" >&2; }
    # This apt accepts every action, so the intent probe never rewrites the
    # reviewed command before the policy retry below.
    apt() { return 0; }
    run_host_command_isolated()
    {
        local call
        call="$(cat "$shell_stub_root/host-retry/calls" 2>/dev/null || echo 0)"
        call=$((call + 1))
        printf '%s\n' "$call" > "$shell_stub_root/host-retry/calls"
        printf '%s\n' "$*" > "$shell_stub_root/host-retry/args-$call"
        if (( call == 1 )); then
            printf "E: 'apt upgrade' is disabled on TUXEDO OS! Please use 'apt full-upgrade' instead.\n"
            return 1
        fi
        printf 'mock host full-upgrade completed\n'
        return 0
    }
    ( run_host_shell /dev/test-disk /dev/test-root 'apt upgrade' ) \
        > "$shell_stub_root/host-retry/output" 2>&1 || true
)
host_retry_root="$shell_stub_root/host-retry"
[[ "$(cat "$host_retry_root/calls")" == 2 ]] \
    || { echo 'FAIL: the host shell did not retry a policy-disabled apt upgrade exactly once' >&2; exit 1; }
if grep -Fq 'full-upgrade' "$host_retry_root/args-1"; then
    echo 'FAIL: the first host shell attempt was already rewritten' >&2
    exit 1
fi
grep -Fq '/bin/bash -lc apt -o Dpkg::Options::=--force-confdef' "$host_retry_root/args-2" \
    || { echo 'FAIL: the host shell retry kept the round-196 never-prompt options' >&2; exit 1; }
grep -Fq -- ' full-upgrade' "$host_retry_root/args-2" \
    || { echo 'FAIL: the host shell retry did not map upgrade to full-upgrade' >&2; exit 1; }
grep -Fq "msg:apt-upgrade-disabled|param:apt -o Dpkg::Options::=--force-confdef" "$host_retry_root/output" \
    || { echo 'FAIL: the host shell retry mapping is not reported to the caller' >&2; exit 1; }
grep -Fq 'mock host full-upgrade completed' "$host_retry_root/output" \
    || { echo 'FAIL: the host shell retry result is missing from the output' >&2; exit 1; }
grep -Fq 'msg:host-shell-pass' "$host_retry_root/output" \
    || { echo 'FAIL: a successful host shell retry was not reported as a pass' >&2; exit 1; }

# A5-14: the running-host shell names the live host's detected package
# backends on exit 127, in host-scoped wording (plural form when several
# backends are detected).
mkdir -p "$shell_stub_root/host-not-found"
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    SESSION_DIR="$shell_stub_root/host-not-found"
    SESSION_LOG="$shell_stub_root/host-not-found/session.log"
    CURRENT_STAGE=""
    prepare_running_host() { :; }
    prepare_host_command_guard() { :; }
    profile_target_backends() { TARGET_PACKAGE_MANAGERS=(apt apk); }
    log() { printf '%s\n' "$*" | tee -a "$SESSION_LOG" >&2; }
    apt() { return 0; }
    run_host_command_isolated() { return 127; }
    ( run_host_shell /dev/test-disk /dev/test-root 'apk update' ) \
        > "$shell_stub_root/host-not-found/output" 2>&1 || true
)
grep -Fq "NOTE: command not found on the running host; the running host's package manager backends are: apt, apk." \
    "$shell_stub_root/host-not-found/output" \
    || { echo 'FAIL: the running-host shell does not name the host package backends on exit 127' >&2; exit 1; }
grep -Fq 'msg:host-shell-fail|param:127' "$shell_stub_root/host-not-found/output" \
    || { echo 'FAIL: the exit-127 host shell failure is not reported' >&2; exit 1; }

# Bash cannot store NUL bytes in variables; the old pattern rejected every
# command. NUL validation belongs to the GUI protocol boundary instead.
if grep -q 'command.*\\$.*0.*unsupported NUL' "$HELPER"; then
    echo "FAIL: helper contains the universal-rejecting Bash NUL check" >&2
    exit 1
fi


# ---------------------------------------------------------------------------
# shell_output_looks_like_prompt unit checks: the shared quiet-tick gate must
# recognize every package-manager backend's confirmation shape and reject the
# quiet-transaction text that follows an answered prompt.
# ---------------------------------------------------------------------------
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    accept_prompt() {
        shell_output_looks_like_prompt "$1" \
            || { echo "FAIL: expected a prompt marker, got a rejection: $(printf '%q' "$1")" >&2; return 1; }
    }
    reject_prompt() {
        shell_output_looks_like_prompt "$1" \
            && { echo "FAIL: expected a non-prompt, got a prompt marker: $(printf '%q' "$1")" >&2; return 1; }
    }
    accept_prompt 'Is this ok [y/N]: '                 # dnf confirmation
    accept_prompt 'Do you want to continue? [Y/n]'     # apt confirmation
    accept_prompt ':: Proceed with installation? [Y/n]' # pacman confirmation
    accept_prompt '… ? [Y/I/N/O/S/D/Z]'                # apt/dpkg conffile multi-choice
    accept_prompt '… ? [y/I/N/O/S/D/Z]'                # apt conffile mixed-case y
    accept_prompt 'Install these? y/N'                 # bare trailing y/N
    accept_prompt 'Continue?'                          # unbracketed trailing '?'
    reject_prompt 'Complete!'
    reject_prompt 'Downloading packages... 50%'
    reject_prompt 'Nothing to do.'
    reject_prompt 'https://example.com/some/path/file'
    exit 0
) || { echo 'FAIL: shell_output_looks_like_prompt cross-backend shape check failed' >&2; exit 1; }

# Case 6: the plain (non-interactive) shell path streams through the same
# transcript filter, so /dev/null-stdin runs produce equally clean evidence.
mkdir -p "$shell_stub_root/plain-filter"
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    SESSION_DIR="$shell_stub_root/plain-filter"
    SESSION_LOG="$shell_stub_root/plain-filter/session.log"
    TARGET_ROOT="$shell_stub_root/plain-filter/target"
    mkdir -p "$TARGET_ROOT"
    prepare_target() { :; }
    log() { printf '%s\n' "$*" | tee -a "$SESSION_LOG" >&2; }
    timeout()
    {
        while (( $# )) && [[ "$1" == -* || "$1" =~ ^[0-9]+$ ]]; do
            if [[ "$1" == "--kill-after" ]]; then shift 2; else shift; fi
        done
        "$@"
    }
    chroot()
    {
        printf 'Progress 10%%\rProgress 50%%\r\033[33mProgress 100%%\033[0m\r\nFinished\n'
        return 0
    }
    ( run_chroot_shell 'any command' ) > "$shell_stub_root/plain-filter/output" 2>&1 || true
)
plain_transcript="$shell_stub_root/plain-filter/chroot-shell-output"
printf 'Progress 10%%\nProgress 50%%\nProgress 100%%\nFinished\n' > "$shell_stub_root/plain-filter/expected"
cmp -s "$shell_stub_root/plain-filter/expected" "$plain_transcript" \
    || { echo 'FAIL: the plain shell transcript is not clean' >&2; cat -A "$plain_transcript" >&2; exit 1; }
if grep -Fq $'\x1b' "$plain_transcript"; then
    echo 'FAIL: the plain shell transcript still carries an ESC byte' >&2
    exit 1
fi
if grep -q '^$' "$plain_transcript"; then
    echo 'FAIL: the plain shell transcript contains a blank line' >&2
    exit 1
fi

# Filter behavioural case: apt pads progress lines to the terminal width with
# spaces/tabs and clears them with space runs, all CR-terminated.  A CR-ended
# line must be right-trimmed of trailing spaces/tabs before its newline is
# emitted (a pure-space CR line emits nothing at all), while a line ended by a
# real LF keeps its trailing whitespace.
filter_case_root="$shell_stub_root/filter-cr-trim"
mkdir -p "$filter_case_root"
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    # CR progress line padded with spaces -> trimmed; padded with spaces+tabs
    # -> trimmed; a pure-space/tab CR "clear" line -> gone entirely; an LF line
    # with trailing spaces -> kept verbatim; a CRLF line -> collapsed + trimmed.
    printf 'Reading state 10%%   \rReading state 50%% \t \r \t \rDone  \nLast line  \n' \
        | shell_stream_filter
) > "$filter_case_root/output"
printf 'Reading state 10%%\nReading state 50%%\nDone  \nLast line  \n' > "$filter_case_root/expected"
cmp -s "$filter_case_root/expected" "$filter_case_root/output" \
    || { echo 'FAIL: CR-ended lines are not trimmed / LF-ended lines are trimmed' >&2; \
         cat -A "$filter_case_root/output" >&2; exit 1; }
grep -Fxq 'Done  ' "$filter_case_root/output" \
    || { echo 'FAIL: an LF-terminated line lost its trailing spaces' >&2; exit 1; }
if grep -Eq '^[[:space:]]+$' "$filter_case_root/output"; then
    echo 'FAIL: a pure-whitespace CR gap line survived the trim' >&2
    exit 1
fi
if grep -q '^$' "$filter_case_root/output"; then
    echo 'FAIL: the filtered stream contains a blank line' >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# A5-10 filter bounds: an unterminated CSI/OSC sequence longer than 2048 bytes
# is dropped and the cap-triggering byte is reprocessed as plain content, so
# one ESC sequence can never swallow the stream.  (Digits are CSI parameter
# bytes and never final bytes, so the sequence cannot terminate by accident.)
# ---------------------------------------------------------------------------
filter_cap_root="$shell_stub_root/filter-seq-cap"
mkdir -p "$filter_cap_root"
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    {
        printf '\033['
        i=0
        while (( i < 3000 )); do
            printf '0'
            i=$((i + 1))
        done
        printf 'tail\n'
    } | shell_stream_filter
) > "$filter_cap_root/output"
[[ "$(wc -c < "$filter_cap_root/output")" == $((952 + 5)) ]] \
    || { echo "FAIL: the CSI cap did not resync after 2048 bytes (got $(wc -c < "$filter_cap_root/output") bytes)" >&2; exit 1; }
grep -Fq 'tail' "$filter_cap_root/output" \
    || { echo 'FAIL: the CSI resync lost the stream content after the sequence' >&2; exit 1; }
# OSC bound: BEL-terminated sequences still work and terminate below the cap.
filter_osc_root="$shell_stub_root/filter-osc-bel"
mkdir -p "$filter_osc_root"
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    printf '\033]0;title\007ok\n' | shell_stream_filter
) > "$filter_osc_root/output"
grep -Fxq 'ok' "$filter_osc_root/output" \
    || { echo 'FAIL: a BEL-terminated OSC title sequence was not dropped cleanly' >&2; exit 1; }

# ---------------------------------------------------------------------------
# A1-05 (behavioural): the broker forward loop authenticates prompts with the
# per-request pump token.  The PUMP registration line is consumed (never
# forwarded), only token-matching PROMPT records are re-emitted in the 3-field
# GUI form, and every other line -- including forged PROMPT-lookalikes -- goes
# out as an OUT record with ESC/BEL stripped and one trailing CR dropped.
# ---------------------------------------------------------------------------
forward_root="$shell_stub_root/forward"
mkdir -p "$forward_root"
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    {
        printf 'PUMP\t7\tTOKEN123\n'
        printf 'PROMPT\t7\tTOKEN123\taGVsbG8=\n'
        printf 'PROMPT\t7\tEVIL\tZm9yZ2Vk\n'
        printf 'PROMPT\t6\tTOKEN123\tZm9yZ2Vk\n'
        printf 'PROMPT\t7\tTOKEN123\textra\tfields\n'
        printf 'forged without registration\n'
        printf 'esc\x1b[31mred\x07\r\n'
    } | session_forward_request 7
) > "$forward_root/output"
grep -Fxq 'PROMPT	7	aGVsbG8=' "$forward_root/output" \
    || { echo 'FAIL: a token-matching prompt was not re-emitted in the 3-field GUI form' >&2; cat "$forward_root/output" >&2; exit 1; }
grep -Fxq 'OUT	7	PROMPT	7	EVIL	Zm9yZ2Vk' "$forward_root/output" \
    || { echo 'FAIL: a forged PROMPT-lookalike with a wrong token was not demoted to an OUT record' >&2; cat "$forward_root/output" >&2; exit 1; }
grep -Fxq 'OUT	7	PROMPT	6	TOKEN123	Zm9yZ2Vk' "$forward_root/output" \
    || { echo 'FAIL: a prompt for another request id was not demoted to an OUT record' >&2; exit 1; }
grep -Fxq 'OUT	7	PROMPT	7	TOKEN123	extra	fields' "$forward_root/output" \
    || { echo 'FAIL: a malformed token-carrying prompt line was not demoted to an OUT record' >&2; exit 1; }
grep -Fxq 'OUT	7	forged without registration' "$forward_root/output" \
    || { echo 'FAIL: an ordinary output line was not forwarded as an OUT record' >&2; exit 1; }
grep -Fxq 'OUT	7	esc[31mred' "$forward_root/output" \
    || { echo 'FAIL: the OUT payload was not stripped of ESC/BEL and the trailing CR' >&2; exit 1; }
if grep -q '^OUT	7	PUMP' "$forward_root/output"; then
    echo 'FAIL: the PUMP registration record leaked into the OUT stream' >&2
    exit 1
fi
# No registration at all (the non-interactive fallback): prompts are never
# forwarded.
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    printf 'PROMPT\t7\tTOKEN123\tZm9yZ2Vk\n' | session_forward_request 7
) > "$forward_root/no-reg"
grep -Fxq 'OUT	7	PROMPT	7	TOKEN123	Zm9yZ2Vk' "$forward_root/no-reg" \
    || { echo 'FAIL: an unregistered PROMPT-lookalike was forwarded without a PUMP registration' >&2; exit 1; }



# ---------------------------------------------------------------------------
# A5-06 (behavioural): the apt-upgrade retry rewrite is binary-aware --
# apt maps to full-upgrade, apt-get maps to dist-upgrade, and every other
# binary is refused.
# ---------------------------------------------------------------------------
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    [[ "$(apt_shell_full_upgrade_command 'apt upgrade')" == 'apt full-upgrade' ]] || exit 1
    [[ "$(apt_shell_full_upgrade_command 'apt-get upgrade')" == 'apt-get dist-upgrade' ]] || exit 2
    [[ "$(apt_shell_full_upgrade_command 'apt-get -y upgrade')" == 'apt-get -y dist-upgrade' ]] || exit 3
    [[ "$(apt_shell_full_upgrade_command 'sudo apt -y upgrade')" == 'sudo apt -y full-upgrade' ]] || exit 4
    apt_shell_full_upgrade_command 'dnf update' >/dev/null 2>&1 && exit 5
    apt_shell_full_upgrade_command 'aptitude upgrade' >/dev/null 2>&1 && exit 6
    exit 0
) || { echo 'FAIL: the binary-aware apt-upgrade retry matrix broke' >&2; exit 1; }

# ---------------------------------------------------------------------------
# A5-07 (behavioural): shell_command_string uses POSIX single-quote quoting;
# a round-trip through dash -c must reproduce every argument byte-for-byte.
# ---------------------------------------------------------------------------
if grep -Fq -- "printf -v arg '%q'" "$HELPER"; then
    echo "FAIL: shell_command_string still uses bash's %q instead of POSIX quoting" >&2
    exit 1
fi
grep -Fq "quoted+=\"'\\\\''\"" <<<"$(sed -n '/^shell_command_string()/,/^}/p' "$HELPER")" \
    || { echo 'FAIL: shell_command_string lost the POSIX single-quote escaping' >&2; exit 1; }
if command -v dash >/dev/null 2>&1; then
    quote_root="$shell_stub_root/quoting"
    mkdir -p "$quote_root"
    (
        reset_helper_state
        trap - EXIT INT TERM HUP
        quote_args=("plain" "with space" "quote'inside" 'dollar$HOME' 'star*' '' 'a"b' "back\\slash" "-dash" "tab	in")
        quote_cmd="$(shell_command_string printf '%s\n' "${quote_args[@]}")"
        quote_expected="$(printf '%s\n' "${quote_args[@]}")"
        quote_got="$(dash -c "$quote_cmd")"
        [[ "$quote_got" == "$quote_expected" ]] || exit 1
        exit 0
    ) || { echo 'FAIL: the POSIX quoting round-trip through dash -c broke' >&2; exit 1; }
fi

# ---------------------------------------------------------------------------
# A1-06 (behavioural): the protocol reader bounds every line (header 512,
# ARG/SECRET 262144 encoded bytes, 4 MiB decoded per request).  An overrun
# consumes the offending line, reports SESSION_ERROR + DONE 2 and skips to
# the request's END so the next request still parses.
# ---------------------------------------------------------------------------
bounded_root="$shell_stub_root/bounded-reader"
mkdir -p "$bounded_root"
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    # Unit: exact bound, EOF boundary, overrun consumption and clean EOF.
    printf 'hello\n' | { session_read_bounded 512 && [[ "$REPLY" == hello ]] || exit 1; }
    printf '0123\n' | { session_read_bounded 4 && [[ "$REPLY" == 0123 ]] || exit 1; }
    { printf 'x%.0s' $(seq 1 300); printf '\nNEXT\n'; } | {
        if session_read_bounded 16; then exit 1; fi
        session_read_bounded 16 || exit 1
        [[ "$REPLY" == NEXT ]] || exit 1
    }
    printf '' | { if session_read_bounded 16; then exit 1; fi; }
    exit 0
) || { echo 'FAIL: session_read_bounded does not bound/consume protocol lines' >&2; exit 1; }
# Broker level: an oversized ARG record is consumed, the request errors with
# DONE 2 and the stream recovers at END; a secret on a non-unlock verb is
# refused (A1-07).
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    STATE_ROOT="$bounded_root/state"
    mkdir -p "$STATE_ROOT"
    ensure_state_root() { :; }
    mktemp() { printf '%s\n' "$STATE_ROOT/session-helper.stub"; }
    cp() { :; }
    chown() { :; }
    chmod() { :; }
    {
        printf 'BEGIN\t1\t1\t0\n'
        head -c 307200 /dev/zero | tr '\0' 'A'
        printf '\nEND\t1\n'
        printf 'BEGIN\t2\t1\t1\n'
        printf 'ARG\t2\t%s\n' "$(printf 'shell' | base64 | tr -d '\n')"
        printf 'SECRET\t2\t%s\n' "$(printf 'hunter2' | base64 | tr -d '\n')"
        printf 'END\t2\n'
        printf 'QUIT\n'
    } | session_server
) > "$bounded_root/output" 2>&1
grep -Fq 'SESSION_READY	1' "$bounded_root/output" \
    || { echo 'FAIL: the bounded-reader broker never became ready' >&2; cat "$bounded_root/output" >&2; exit 1; }
grep -Fq 'SESSION_ERROR	1	Privileged-session argument record exceeds the protocol bound.' "$bounded_root/output" \
    || { echo 'FAIL: the oversized ARG record was not reported' >&2; cat "$bounded_root/output" >&2; exit 1; }
grep -Fq 'DONE	1	2' "$bounded_root/output" \
    || { echo 'FAIL: the oversized-ARG request did not finish with DONE 2' >&2; exit 1; }
grep -Fq 'SESSION_ERROR	2	A privileged-session secret is only permitted for the unlock command.' "$bounded_root/output" \
    || { echo 'FAIL: a secret on a non-unlock verb was not refused' >&2; cat "$bounded_root/output" >&2; exit 1; }
grep -Fq 'DONE	2	2' "$bounded_root/output" \
    || { echo 'FAIL: the secret-refused request did not finish with DONE 2' >&2; exit 1; }
if grep -Fq 'hunter2' "$bounded_root/output"; then
    echo 'FAIL: a secret leaked into the broker output' >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# Evidence-based snapper guard (behavioural).  Fake targets replay the hook's
# own logic through stubbed chroot/mount so the guard chain is exercised end
# to end.  With snapper evidence present, the read-only stub bind must make
# the hook observe DISABLE_APT_SNAPSHOT="yes" and skip snapper, and the
# target's real /etc/default/snapper must come back byte-identical.  Without
# the apt-config reference the guard must stay silent and the hook must still
# run (no hardcoded assumptions).
# ---------------------------------------------------------------------------
snapper_case_root="$shell_stub_root/snapper-guard"
mkdir -p "$snapper_case_root/target/etc/apt/apt.conf.d" "$snapper_case_root/target/etc/default" \
    "$snapper_case_root/target/usr/bin"
printf 'DISABLE_APT_SNAPSHOT="no"\n' > "$snapper_case_root/target/etc/default/snapper"
cp -p "$snapper_case_root/target/etc/default/snapper" "$snapper_case_root/expected-default"
printf 'DPkg::Pre-Invoke { "snapper create -d apt -c number -t pre -p || true"; };\n' \
    > "$snapper_case_root/target/etc/apt/apt.conf.d/80snapper"
printf '#!/bin/sh\nexit 0\n' > "$snapper_case_root/target/usr/bin/snapper"
chmod 0755 "$snapper_case_root/target/usr/bin/snapper"
: > "$snapper_case_root/mount-log"
: > "$snapper_case_root/seen-value"
: > "$snapper_case_root/snapper-invocations"
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    SESSION_DIR="$snapper_case_root"
    SESSION_LOG="$snapper_case_root/session.log"
    TARGET_ROOT="$snapper_case_root/target"
    prepare_target() { :; }
    log() { printf '%s\n' "$*" | tee -a "$SESSION_LOG" >&2; }
    timeout()
    {
        while (( $# )) && [[ "$1" == -* || "$1" =~ ^[0-9]+$ ]]; do
            if [[ "$1" == "--kill-after" ]]; then shift 2; else shift; fi
        done
        "$@"
    }
    # Emulate the guard's read-only bind: preserve the real file and swap the
    # stub over it for the lifetime of the session, exactly like a file bind.
    mount()
    {
        if [[ "$1" == "--bind" && "$3" == "$TARGET_ROOT/etc/default/snapper" ]]; then
            printf '%s\n' "$*" >> "$snapper_case_root/mount-log"
            cp -p "$TARGET_ROOT/etc/default/snapper" "$snapper_case_root/real-default-preserved" || return 1
            cp -p "$2" "$TARGET_ROOT/etc/default/snapper" || return 1
        fi
        return 0
    }
    # Replay the hook's own logic inside the fake target.
    chroot()
    {
        if . "$TARGET_ROOT/etc/default/snapper" 2>/dev/null \
            && [[ -x "$TARGET_ROOT/usr/bin/snapper" ]] \
            && [[ "x$DISABLE_APT_SNAPSHOT" != "xyes" ]]; then
            printf 'invoked\n' >> "$snapper_case_root/snapper-invocations"
        fi
        printf 'DISABLE=%s\n' "${DISABLE_APT_SNAPSHOT:-unset}" >> "$snapper_case_root/seen-value"
        return 0
    }
    ( run_chroot_shell 'apt autoremove' ) > "$snapper_case_root/output" 2>&1 || true
)
# The harness swapped the file while emulating the bind; restore the real one
# before asserting the end state.
cp -p "$snapper_case_root/real-default-preserved" "$snapper_case_root/target/etc/default/snapper"
grep -Fq -- '--bind' "$snapper_case_root/mount-log" \
    || { echo 'FAIL: the snapper guard never bound its stub during the session' >&2; cat "$snapper_case_root/mount-log" >&2; exit 1; }
grep -Fq 'DISABLE=yes' "$snapper_case_root/seen-value" \
    || { echo 'FAIL: the hook did not observe the guarded kill-switch value' >&2; cat "$snapper_case_root/seen-value" >&2; exit 1; }
[[ -s "$snapper_case_root/snapper-invocations" ]] \
    && { echo 'FAIL: the guarded hook still invoked snapper' >&2; cat "$snapper_case_root/snapper-invocations" >&2; exit 1; }
cmp -s "$snapper_case_root/expected-default" "$snapper_case_root/target/etc/default/snapper" \
    || { echo 'FAIL: the target /etc/default/snapper content changed' >&2; cat -A "$snapper_case_root/target/etc/default/snapper" >&2; exit 1; }
grep -Fq 'msg:snapper-guard-active' "$snapper_case_root/output" \
    || { echo 'FAIL: the guarded session did not log the guard line' >&2; cat "$snapper_case_root/output" >&2; exit 1; }

# Negative case: the apt config carries no snapper reference, so the guard
# must stay silent (no bind, no log line) and the hook must still run.
snapper_negative_root="$shell_stub_root/snapper-guard-no-evidence"
mkdir -p "$snapper_negative_root/target/etc/apt/apt.conf.d" "$snapper_negative_root/target/etc/default" \
    "$snapper_negative_root/target/usr/bin"
printf 'DISABLE_APT_SNAPSHOT="no"\n' > "$snapper_negative_root/target/etc/default/snapper"
printf 'APT::Get::Assume-Yes "true";\n' > "$snapper_negative_root/target/etc/apt/apt.conf.d/00assume-yes"
printf '#!/bin/sh\nexit 0\n' > "$snapper_negative_root/target/usr/bin/snapper"
chmod 0755 "$snapper_negative_root/target/usr/bin/snapper"
: > "$snapper_negative_root/mount-log"
: > "$snapper_negative_root/seen-value"
: > "$snapper_negative_root/snapper-invocations"
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    SESSION_DIR="$snapper_negative_root"
    SESSION_LOG="$snapper_negative_root/session.log"
    TARGET_ROOT="$snapper_negative_root/target"
    prepare_target() { :; }
    log() { printf '%s\n' "$*" | tee -a "$SESSION_LOG" >&2; }
    timeout()
    {
        while (( $# )) && [[ "$1" == -* || "$1" =~ ^[0-9]+$ ]]; do
            if [[ "$1" == "--kill-after" ]]; then shift 2; else shift; fi
        done
        "$@"
    }
    mount()
    {
        printf '%s\n' "$*" >> "$snapper_negative_root/mount-log"
        return 0
    }
    chroot()
    {
        if . "$TARGET_ROOT/etc/default/snapper" 2>/dev/null \
            && [[ -x "$TARGET_ROOT/usr/bin/snapper" ]] \
            && [[ "x$DISABLE_APT_SNAPSHOT" != "xyes" ]]; then
            printf 'invoked\n' >> "$snapper_negative_root/snapper-invocations"
        fi
        printf 'DISABLE=%s\n' "${DISABLE_APT_SNAPSHOT:-unset}" >> "$snapper_negative_root/seen-value"
        return 0
    }
    ( run_chroot_shell 'apt autoremove' ) > "$snapper_negative_root/output" 2>&1 || true
)
[[ -s "$snapper_negative_root/mount-log" ]] \
    && { echo 'FAIL: the snapper guard applied a bind without apt-config evidence' >&2; cat "$snapper_negative_root/mount-log" >&2; exit 1; }
grep -Fq 'DISABLE=no' "$snapper_negative_root/seen-value" \
    || { echo 'FAIL: the unguarded hook did not observe the target value' >&2; cat "$snapper_negative_root/seen-value" >&2; exit 1; }
grep -Fq 'invoked' "$snapper_negative_root/snapper-invocations" \
    || { echo 'FAIL: the unguarded hook should still run snapper' >&2; exit 1; }
if grep -Fq 'guarding the chroot shell against snapshots' "$snapper_negative_root/output"; then
    echo 'FAIL: the snapper guard logged without evidence' >&2
    cat "$snapper_negative_root/output" >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# A1-01/A2-02 (behavioural): cleanup() appends the session log into the target
# only through a contained path.  A symlinked /var/log or a symlinked log file
# must produce the refusal evidence line and create nothing outside the target;
# the plain-dir positive path still appends.
# ---------------------------------------------------------------------------
cleanup_append_root="$(mktemp -d)"
cleanup_dev_contract_append() { rm -rf -- "$cleanup_append_root"; }
trap 'cleanup_dev_contract; cleanup_dev_contract_append' EXIT

# Positive: plain /var/log directory, missing log file -> append happens.
mkdir -p "$cleanup_append_root/positive/target/var/log"
printf 'positive session evidence\n' > "$cleanup_append_root/positive/session.log"
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    TARGET_WRITE_INTENT=1
    TARGET_ROOT="$cleanup_append_root/positive/target"
    SESSION_LOG="$cleanup_append_root/positive/session.log"
    SESSION_DIR="" SESSION_HELPER_COPY=""
    TEMP_TARGET_PATHS=() MOUNTS=() SESSION_OWNED_MAPPERS=() TEMP_MAPPER_ALIASES=()
    target_path_is_mounted_rw() { return 0; }
    (cleanup) > "$cleanup_append_root/positive/output" 2>&1 || true
)
grep -Fq '===== Boot Bitch session ' "$cleanup_append_root/positive/target/var/log/boot-bitch-session.log" \
    || { echo 'FAIL: the positive session-log append never happened' >&2; cat "$cleanup_append_root/positive/output" >&2; exit 1; }
grep -Fq 'positive session evidence' "$cleanup_append_root/positive/target/var/log/boot-bitch-session.log" \
    || { echo 'FAIL: the appended session log does not carry the session content' >&2; exit 1; }
if grep -Fq 'was NOT appended' "$cleanup_append_root/positive/output"; then
    echo 'FAIL: the positive session-log append was refused' >&2
    exit 1
fi

# Refusal: /var/log is a symlink out of the target root.
mkdir -p "$cleanup_append_root/symlog/host-var-log" "$cleanup_append_root/symlog/target/var"
ln -s "$cleanup_append_root/symlog/host-var-log" "$cleanup_append_root/symlog/target/var/log"
printf 'symlog session evidence\n' > "$cleanup_append_root/symlog/session.log"
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    TARGET_WRITE_INTENT=1
    TARGET_ROOT="$cleanup_append_root/symlog/target"
    SESSION_LOG="$cleanup_append_root/symlog/session.log"
    SESSION_DIR="" SESSION_HELPER_COPY=""
    TEMP_TARGET_PATHS=() MOUNTS=() SESSION_OWNED_MAPPERS=() TEMP_MAPPER_ALIASES=()
    target_path_is_mounted_rw() { return 0; }
    (cleanup) > "$cleanup_append_root/symlog/output" 2>&1 || true
)
grep -Fq 'msg:session-log-not-appended' "$cleanup_append_root/symlog/output" \
    || { echo 'FAIL: the symlinked /var/log refusal evidence line is missing' >&2; cat "$cleanup_append_root/symlog/output" >&2; exit 1; }
[[ ! -e "$cleanup_append_root/symlog/host-var-log/boot-bitch-session.log" ]] \
    || { echo 'FAIL: the session log was written through the symlinked target /var/log' >&2; exit 1; }

# Refusal: the log file itself exists as a symlink to a host-side file.
mkdir -p "$cleanup_append_root/symfile/target/var/log" "$cleanup_append_root/symfile/host-logdir"
printf 'host original content\n' > "$cleanup_append_root/symfile/host-logdir/boot-bitch-session.log"
ln -s "$cleanup_append_root/symfile/host-logdir/boot-bitch-session.log" \
    "$cleanup_append_root/symfile/target/var/log/boot-bitch-session.log"
printf 'symfile session evidence\n' > "$cleanup_append_root/symfile/session.log"
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    TARGET_WRITE_INTENT=1
    TARGET_ROOT="$cleanup_append_root/symfile/target"
    SESSION_LOG="$cleanup_append_root/symfile/session.log"
    SESSION_DIR="" SESSION_HELPER_COPY=""
    TEMP_TARGET_PATHS=() MOUNTS=() SESSION_OWNED_MAPPERS=() TEMP_MAPPER_ALIASES=()
    target_path_is_mounted_rw() { return 0; }
    (cleanup) > "$cleanup_append_root/symfile/output" 2>&1 || true
)
grep -Fq 'msg:session-log-not-appended' "$cleanup_append_root/symfile/output" \
    || { echo 'FAIL: the symlinked log file refusal evidence line is missing' >&2; cat "$cleanup_append_root/symfile/output" >&2; exit 1; }
[[ "$(cat "$cleanup_append_root/symfile/host-logdir/boot-bitch-session.log")" == 'host original content' ]] \
    || { echo 'FAIL: the session log append followed the target symlink to a host file' >&2; exit 1; }

# ---------------------------------------------------------------------------
# A5-02 (static): process-tree lifecycle wiring.  The active-children registry
# exists, main() registers every run, cleanup() unregisters and kills the
# registered survivors BEFORE the session-log append and the unmount loop, and
# the group-kill is only ever attempted on a ps-proven process-group leader.
# ---------------------------------------------------------------------------
grep -q '^active_children_file()' "$HELPER" \
    || { echo 'FAIL: the active-children registry path helper is missing' >&2; exit 1; }
grep -q '^register_active_child()' "$HELPER" \
    || { echo 'FAIL: the helper-run registry entry point is missing' >&2; exit 1; }
grep -q '^unregister_active_child()' "$HELPER" \
    || { echo 'FAIL: the helper-run registry removal point is missing' >&2; exit 1; }
grep -q '^kill_registered_children()' "$HELPER" \
    || { echo 'FAIL: the registered-children reaper is missing' >&2; exit 1; }
grep -q '^terminate_helper_tree()' "$HELPER" \
    || { echo 'FAIL: the bounded tree teardown helper is missing' >&2; exit 1; }
grep -q '^is_process_group_leader()' "$HELPER" \
    || { echo 'FAIL: the process-group-leader proof is missing' >&2; exit 1; }
main_block="$(sed -n '/^main()/,/^}/p' "$HELPER")"
grep -Fq 'register_active_child' <<<"$main_block" \
    || { echo 'FAIL: main() does not register the helper run in the active-children registry' >&2; exit 1; }
kill_tree_block="$(sed -n '/^terminate_helper_tree()/,/^}/p' "$HELPER")"
grep -Fq 'kill -KILL -- -"$pid"' <<<"$kill_tree_block" \
    || { echo 'FAIL: the tree teardown lost the final group-KILL' >&2; exit 1; }
grep -Fq 'for child in /proc/[0-9]*' <<<"$kill_tree_block" \
    || { echo 'FAIL: the tree teardown lost the /proc child-group scan' >&2; exit 1; }
grep -Fq 'kill -- -"$child_pid"' <<<"$kill_tree_block" \
    || { echo 'FAIL: the tree teardown does not group-kill proven child leaders' >&2; exit 1; }
leader_block="$(sed -n '/^is_process_group_leader()/,/^}/p' "$HELPER")"
grep -Fq 'ps -o pgid=' <<<"$leader_block" \
    || { echo 'FAIL: the process-group-leader proof is not read from ps' >&2; exit 1; }
cleanup_block="$(sed -n '/^cleanup()/,/^}/p' "$HELPER")"
cleanup_kill_line="$(grep -n '^[[:space:]]*kill_registered_children' <<<"$cleanup_block" | head -n1 | cut -d: -f1 || true)"
cleanup_unregister_line="$(grep -n '^[[:space:]]*unregister_active_child' <<<"$cleanup_block" | head -n1 | cut -d: -f1 || true)"
cleanup_append_line="$(grep -n 'TARGET_WRITE_INTENT == 1' <<<"$cleanup_block" | head -n1 | cut -d: -f1 || true)"
cleanup_unmount_line="$(grep -n 'for (( idx=${#MOUNTS\[@\]}-1' <<<"$cleanup_block" | head -n1 | cut -d: -f1 || true)"
[[ -n "$cleanup_kill_line" && -n "$cleanup_unregister_line" && -n "$cleanup_append_line" && -n "$cleanup_unmount_line" ]] \
    || { echo 'FAIL: cleanup() lost the kill/append/unmount steps' >&2; exit 1; }
[[ "$cleanup_kill_line" -lt "$cleanup_unregister_line" \
    && "$cleanup_unregister_line" -lt "$cleanup_append_line" \
    && "$cleanup_append_line" -lt "$cleanup_unmount_line" ]] \
    || { echo 'FAIL: cleanup() must kill registered children BEFORE the session-log append and the unmount loop' >&2; exit 1; }

# ---------------------------------------------------------------------------
# D-C7 (static): tool-side session reaping wiring.  The dead-artifact sweep
# exists, runs at main() entry for every non-broker-dispatched helper run
# (the broker at authorization + standalone/legacy one-shots), refuses the
# recursive delete through a mount (the incident invariant — the mount
# refusal must sit BEFORE the rm), and the broker snapshot carries its owner
# pid so the sweep proves ownership per file instead of guessing.  The
# registry-empty removal sits in cleanup() AFTER the unregister, so a
# finished session leaves no 0-byte active-children behind.
# ---------------------------------------------------------------------------
grep -q '^sweep_orphaned_session_artifacts()' "$HELPER" \
    || { echo 'FAIL: the dead-session artifact sweep function is missing' >&2; exit 1; }
grep -q '^helper_pid_alive()' "$HELPER" \
    || { echo 'FAIL: the helper-run ownership proof is missing' >&2; exit 1; }
grep -Fq 'mktemp "$STATE_ROOT/session-helper.$$.XXXXXX"' "$HELPER" \
    || { echo 'FAIL: the broker snapshot no longer carries its owner pid' >&2; exit 1; }
grep -Fq 'sweep_orphaned_session_artifacts' <<<"$main_block" \
    || { echo 'FAIL: main() does not run the dead-session artifact sweep' >&2; exit 1; }
grep -Fq 'BOOT_BITCH_SESSION_BROKER' <<<"$main_block" \
    || { echo 'FAIL: the broker-dispatched request child skip is missing' >&2; exit 1; }
sweep_block="$(sed -n '/^sweep_orphaned_session_artifacts()/,/^}/p' "$HELPER")"
grep -Fq 'session_owner_alive "$entry" && continue' <<<"$sweep_block" \
    || { echo 'FAIL: the artifact sweep lost the live-session owner skip' >&2; exit 1; }
grep -Fq 'findmnt -rn -o TARGET' <<<"$sweep_block" \
    || { echo 'FAIL: the artifact sweep lost the mount-attached refusal' >&2; exit 1; }
sweep_rm_line="$(grep -n 'rm -rf -- "\$entry"' <<<"$sweep_block" | head -n1 | cut -d: -f1 || true)"
sweep_mount_line="$(grep -n 'findmnt -rn -o TARGET' <<<"$sweep_block" | head -n1 | cut -d: -f1 || true)"
[[ -n "$sweep_rm_line" && -n "$sweep_mount_line" && "$sweep_mount_line" -lt "$sweep_rm_line" ]] \
    || { echo 'FAIL: the artifact sweep must refuse the mount case BEFORE the recursive delete' >&2; exit 1; }
cleanup_registry_line="$(grep -n 'registry_file="\$(active_children_file)"' <<<"$cleanup_block" | head -n1 | cut -d: -f1 || true)"
[[ -n "$cleanup_registry_line" && "$cleanup_unregister_line" -lt "$cleanup_registry_line" ]] \
    || { echo 'FAIL: the empty-registry removal must run AFTER the unregister' >&2; exit 1; }

# ---------------------------------------------------------------------------
# R12 (2026-12-02, the round-6 review residual — the live-namespace fixture
# formally DECLINED, the static pin landed): the namespace-pass live-skip (a
# LIVE session keeps its propagated mount copies in every mount namespace) is
# covered code-verified only by design: the pass walks the REAL /proc and
# detaches through nsenter, so an unprivileged static contract can never
# drive it with fake namespaces, and a real-namespace fixture would need
# root.  The SHARED liveness decision (session_owner_alive) is pinned
# behaviorally by the main-sweep fixture above; the pass-specific skip line
# is therefore pinned statically here instead — dropping it fails this
# contract (the declined behavioral drill is recorded in the D-C6/R12 debt
# row with this rationale).
# ---------------------------------------------------------------------------
sweep_ns_block="$(sed -n '/^sweep_stale_target_mounts_namespaces()/,/^}/p' "$HELPER")"
[[ -n "$sweep_ns_block" ]] \
    || { echo 'FAIL: the namespace sweep pass is missing' >&2; exit 1; }
grep -Fq 'session_owner_alive "$STATE_ROOT/$sess_name" && continue' <<<"$sweep_ns_block" \
    || { echo 'FAIL: the namespace pass lost the live-session owner skip' >&2; exit 1; }
grep -Fq 'nsenter -t "$pid" -m -- umount "$target"' <<<"$sweep_ns_block" \
    || { echo 'FAIL: the namespace pass lost its plain-umount detach' >&2; exit 1; }


# ---------------------------------------------------------------------------
# A1-04/A2-06 (static): per-target-disk mutual exclusion wiring.  The broker
# must canonicalize the request disk, lock every modifying request through a
# non-blocking flock, refuse a busy disk with the named error, release the
# lock at request end and skip read-only verbs.
# ---------------------------------------------------------------------------
grep -q '^disk_lock_file()' "$HELPER" \
    || { echo 'FAIL: the per-disk lock file helper is missing' >&2; exit 1; }
grep -q '^acquire_disk_lock()' "$HELPER" \
    || { echo 'FAIL: the per-disk lock acquisition helper is missing' >&2; exit 1; }
grep -q '^release_disk_lock()' "$HELPER" \
    || { echo 'FAIL: the per-disk lock release helper is missing' >&2; exit 1; }
server_block="$(sed -n '/^session_server()/,/^}/p' "$HELPER")"
grep -Fq 'canonical_block "${op_args[0]:-}"' <<<"$server_block" \
    || { echo 'FAIL: the broker does not canonicalize the request disk before locking' >&2; exit 1; }
grep -Fq 'acquire_disk_lock "$request_disk" request_lock_fd' <<<"$server_block" \
    || { echo 'FAIL: the broker does not take the per-disk lock for modifying requests' >&2; exit 1; }
grep -Fq 'Another Boot Bitch request is already working on $request_disk.' <<<"$server_block" \
    || { echo 'FAIL: the disk-busy refusal does not name the busy disk' >&2; exit 1; }
grep -Fq 'release_disk_lock "$request_lock_fd"' <<<"$server_block" \
    || { echo 'FAIL: the broker does not release the per-disk lock at request end' >&2; exit 1; }
grep -Fq 'list|inspect|plan) request_lock_required=0' <<<"$server_block" \
    || { echo 'FAIL: read-only snapshot verbs do not skip the per-disk lock' >&2; exit 1; }
grep -Fq 'diagnose|validate|diagnostic-fingerprint|config-read|fs-inspect|browse-target|browse-session|host-diagnose|host-validate|host-fs-inspect' <<<"$server_block" \
    || { echo 'FAIL: read-only request verbs do not skip the per-disk lock' >&2; exit 1; }
grep -Fq 'command -v setsid >/dev/null 2>&1 && dispatch_setsid=setsid' <<<"$server_block" \
    || { echo 'FAIL: the broker does not prepare the setsid dispatch' >&2; exit 1; }
grep -Fq 'dispatch_cmd=(setsid bash "$SESSION_HELPER_COPY" "$command")' <<<"$server_block" \
    || { echo 'FAIL: the broker dispatch is not wrapped in setsid' >&2; exit 1; }
grep -Fq 'rc=${PIPESTATUS[1]}' <<<"$server_block" \
    || { echo 'FAIL: the secret-pipe exit-code indexing changed' >&2; exit 1; }
grep -Fq 'rc=${PIPESTATUS[0]}' <<<"$server_block" \
    || { echo 'FAIL: the plain-pipe exit-code indexing changed' >&2; exit 1; }

# ---------------------------------------------------------------------------
# A1-04/A2-06 (behavioural): flock refusal of a second holder on the same
# disk.  A lock held by one holder refuses a second acquire (rc 2) and the
# broker reports the named SESSION_ERROR/DONE without dispatching; releasing
# the holder lets the next acquire through; read-only verbs skip the lock.
# ---------------------------------------------------------------------------
lock_root="$(mktemp -d)"
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    STATE_ROOT="$lock_root/state"
    mkdir -p "$STATE_ROOT"
    # Unit: second holder refused, release lets a re-acquire through.
    exec {lock_test_fd}>"$STATE_ROOT/disk-lock._dev_test-disk"
    flock -n "$lock_test_fd"
    acquire_disk_lock "/dev/test-disk" lock_fd_a
    lock_unit_rc=$?
    [[ "$lock_unit_rc" == "2" ]] \
        || { echo 'FAIL: a second holder acquired the per-disk lock (rc '"$lock_unit_rc"')' >&2; exit 1; }
    flock -u "$lock_test_fd"
    acquire_disk_lock "/dev/test-disk" lock_fd_b \
        || { echo 'FAIL: the released per-disk lock could not be re-acquired' >&2; exit 1; }
    release_disk_lock "$lock_fd_b"
    exit 0
) || { rm -rf -- "$lock_root"; exit 1; }

# Broker level: with the lock held the modifying request is refused by name
# and the dispatch never runs; a read-only verb still runs.
# The redirect opens in the outer shell, so the broker state directory must
# exist before the subshell runs (the subshell cannot create the directory
# the redirect already needs).
mkdir -p "$lock_root/broker"
(
    reset_helper_state
    # This fixture drives a REAL read-only diagnostic dispatch: its output
    # forwarder and protocol input pump are background readers. Reap any
    # survivor (and every descendant) on every subshell exit path.
    trap reap_contract_jobs EXIT
    trap - INT TERM HUP
    STATE_ROOT="$lock_root/broker"
    mkdir -p "$STATE_ROOT"
    ensure_state_root() { :; }
    mktemp() { printf '%s\n' "$STATE_ROOT/session-helper.stub"; }
    cp() { :; }
    chown() { :; }
    chmod() { :; }
    canonical_block() { printf '%s\n' "$1"; }
    : > "$STATE_ROOT/dispatched"
    setsid() { "$@"; }
    bash()
    {
        if [[ "${3:-}" == repair ]]; then
            printf 'dispatched\n' >> "$STATE_ROOT/dispatched"
        fi
        return 0
    }
    exec {lock_broker_fd}>"$STATE_ROOT/disk-lock._dev_test-disk"
    flock -n "$lock_broker_fd"
    {
        printf 'BEGIN\t1\t3\t0\n'
        printf 'ARG\t1\t%s\n' "$(printf 'repair' | base64 | tr -d '\n')"
        printf 'ARG\t1\t%s\n' "$(printf '/dev/test-disk' | base64 | tr -d '\n')"
        printf 'ARG\t1\t%s\n' "$(printf '/dev/test-root' | base64 | tr -d '\n')"
        printf 'END\t1\n'
        printf 'BEGIN\t2\t3\t0\n'
        printf 'ARG\t2\t%s\n' "$(printf 'diagnose' | base64 | tr -d '\n')"
        printf 'ARG\t2\t%s\n' "$(printf '/dev/test-disk' | base64 | tr -d '\n')"
        printf 'ARG\t2\t%s\n' "$(printf '/dev/test-root' | base64 | tr -d '\n')"
        printf 'END\t2\n'
        printf 'QUIT\n'
    } | session_server
) > "$lock_root/broker/output" 2>&1
grep -Fq 'SESSION_ERROR	1	Another Boot Bitch request is already working on /dev/test-disk.' "$lock_root/broker/output" \
    || { echo 'FAIL: the busy disk was not refused with the named error' >&2; cat "$lock_root/broker/output" >&2; exit 1; }
grep -Fq 'DONE	1	2' "$lock_root/broker/output" \
    || { echo 'FAIL: the refused request did not finish with DONE 2' >&2; exit 1; }
[[ -s "$lock_root/broker/dispatched" ]] \
    && { echo 'FAIL: the modifying request was dispatched while the disk lock was held' >&2; exit 1; }
grep -Fq 'DONE	2	0' "$lock_root/broker/output" \
    || { echo 'FAIL: the read-only verb did not run with the lock held' >&2; cat "$lock_root/broker/output" >&2; exit 1; }
rm -rf -- "$lock_root"

# ---------------------------------------------------------------------------
# A5-02 (pump): the interactive pump teardown kills the runner's whole group.
# Static: the rc 124/125 teardown and the EOF death path route through the
# shared tree teardown, which group-kills proven leaders and scans /proc for
# child groups.
# ---------------------------------------------------------------------------
interactive_body="$(sed -n '/^shell_run_interactive()/,/^}/p' "$HELPER")"
grep -Fq 'terminate_helper_tree "$runner_pid"' <<<"$interactive_body" \
    || { echo 'FAIL: the interactive pump teardown does not use the shared tree teardown' >&2; exit 1; }
[[ "$(grep -c 'terminate_helper_tree "$runner_pid"' <<<"$interactive_body")" -ge 2 ]] \
    || { echo 'FAIL: the interactive pump does not tear the tree down on both the EOF and the 124/125 paths' >&2; exit 1; }
grep -Fq 'shell_runner_is_zombie' <<<"$interactive_body" \
    || { echo 'FAIL: the interactive pump teardown lost the zombie guard' >&2; exit 1; }


# ---------------------------------------------------------------------------
# A5-02 (host shell): the non-interactive running-host runner must mirror the
# chroot-shell bounded runtime (timeout --foreground --kill-after=10).
# ---------------------------------------------------------------------------
grep -Fq 'timeout --foreground --kill-after=10 300' <<<"$host_shell_body" \
    || { echo 'FAIL: the host-shell non-interactive runner lost --kill-after=10' >&2; exit 1; }

# ---------------------------------------------------------------------------
# A9-01 (config-write content-file transport, behavioural): run_target_config
# accepts the --content-file/--content-owner form and writes the target file
# atomically byte-identically; a wrong/unprovable owner, an oversized file and
# a symlinked content file are all refused without deleting the content file;
# the deprecated argv form still works; the content never appears in the
# output or the session log.
# ---------------------------------------------------------------------------
cfg_root="$(mktemp -d)"
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    unset PKEXEC_UID SUDO_UID
    # The contract test never mounts a real target: stub the two mount entry
    # points run_target_config depends on.
    prepare_target() { :; }
    maybe_mount_target_path() { :; }
    cfg_uid="$(id -u)"
    SESSION_DIR="$cfg_root/session"
    mkdir -p "$SESSION_DIR"
    SESSION_LOG="$cfg_root/session.log"
    : > "$SESSION_LOG"
    TARGET_ROOT="$cfg_root/target"
    mkdir -p "$TARGET_ROOT/etc"
    printf 'original-fstab\n' > "$TARGET_ROOT/etc/fstab"
    chmod 0640 "$TARGET_ROOT/etc/fstab"
    printf 'original-crypttab\n' > "$TARGET_ROOT/etc/crypttab"
    chmod 0640 "$TARGET_ROOT/etc/crypttab"

    # Fixture content file: private, regular, caller-owned, byte-exact payload.
    content_file="$cfg_root/content"
    printf 'crypttab-secret-marker-90125\nsecond line\twith tab and  spaces\n' > "$content_file"
    chmod 0600 "$content_file"

    # (1) Content-file transport accepted: the payload round-trips
    # byte-identically into the target, mode/owner are preserved atomically,
    # the helper never deletes the content file, and the content never
    # appears in the output or the session log.
    out="$(PKEXEC_UID="$cfg_uid" run_target_config write crypttab --content-file "$content_file" --content-owner "$cfg_uid")"
    cmp -s "$content_file" "$TARGET_ROOT/etc/crypttab" \
        || { echo 'FAIL: the content-file transport did not write byte-identical content' >&2; exit 1; }
    [[ "$(stat -c '%a' -- "$TARGET_ROOT/etc/crypttab")" == "640" ]] \
        || { echo 'FAIL: the content-file write did not preserve the target mode' >&2; exit 1; }
    [[ "$(stat -c '%u:%g' -- "$TARGET_ROOT/etc/crypttab")" == "$cfg_uid:$(id -g)" ]] \
        || { echo 'FAIL: the content-file write did not preserve the target owner' >&2; exit 1; }
    grep -Fq 'Target configuration updated: /etc/crypttab' <<<"$out" \
        || { echo 'FAIL: the content-file write did not report success' >&2; exit 1; }
    [[ -f "$content_file" ]] \
        || { echo 'FAIL: the helper deleted the caller-supplied content file' >&2; exit 1; }
    if grep -q 'crypttab-secret-marker-90125' "$SESSION_LOG" 2>/dev/null; then
        echo 'FAIL: the content appeared in the session log' >&2
        exit 1
    fi
    if grep -q 'crypttab-secret-marker-90125' <<<"$out"; then
        echo 'FAIL: the content appeared in the helper output' >&2
        exit 1
    fi

    # (2) A recorded sudo invoker is honoured the same way.
    SUDO_UID="$cfg_uid" run_target_config write crypttab --content-file "$content_file" --content-owner "$cfg_uid" >/dev/null \
        || { echo 'FAIL: the SUDO_UID owner proof refused a matching owner' >&2; exit 1; }

    # (3) Wrong owner refused: the recorded invoker does not own the file.
    # The helper's fail() exits, so every expected-failure call runs in its
    # own subshell.
    printf 'original-crypttab\n' > "$TARGET_ROOT/etc/crypttab"
    if ( PKEXEC_UID=12345 run_target_config write crypttab --content-file "$content_file" --content-owner 12345 ) >"$cfg_root/refuse-owner.out" 2>&1; then
        echo 'FAIL: a mismatched PKEXEC_UID owner was accepted' >&2
        exit 1
    fi
    grep -Fq 'owner cannot be proven' "$cfg_root/refuse-owner.out" \
        || { echo 'FAIL: the mismatched-owner refusal does not name the reason' >&2; cat "$cfg_root/refuse-owner.out" >&2; exit 1; }
    [[ "$(cat "$TARGET_ROOT/etc/crypttab")" == "original-crypttab" ]] \
        || { echo 'FAIL: a refused write still modified the target' >&2; exit 1; }
    [[ -f "$content_file" ]] \
        || { echo 'FAIL: a refused write deleted the content file' >&2; exit 1; }

    # (4) Unprovable owner refused: no recorded invoker and a zero uid.
    if ( run_target_config write crypttab --content-file "$content_file" --content-owner 0 ) >"$cfg_root/refuse-zero.out" 2>&1; then
        echo 'FAIL: a zero --content-owner without a recorded invoker was accepted' >&2
        exit 1
    fi
    grep -Fq 'owner cannot be proven' "$cfg_root/refuse-zero.out" \
        || { echo 'FAIL: the unprovable-owner refusal does not name the reason' >&2; cat "$cfg_root/refuse-zero.out" >&2; exit 1; }

    # (5) Oversized content file refused before the target is touched.
    big_file="$cfg_root/oversized"
    dd if=/dev/zero of="$big_file" bs=1048576 count=1 status=none
    printf 'x' >> "$big_file"
    chmod 0600 "$big_file"
    if ( PKEXEC_UID="$cfg_uid" run_target_config write crypttab --content-file "$big_file" --content-owner "$cfg_uid" ) >"$cfg_root/refuse-big.out" 2>&1; then
        echo 'FAIL: an oversized content file was accepted' >&2
        exit 1
    fi
    grep -Fq '1 MiB' "$cfg_root/refuse-big.out" \
        || { echo 'FAIL: the oversized refusal does not name the cap' >&2; cat "$cfg_root/refuse-big.out" >&2; exit 1; }
    [[ "$(cat "$TARGET_ROOT/etc/crypttab")" == "original-crypttab" ]] \
        || { echo 'FAIL: an oversized refusal still modified the target' >&2; exit 1; }

    # (6) A symlinked content file is refused.
    ln -s "$content_file" "$cfg_root/content-link"
    if ( PKEXEC_UID="$cfg_uid" run_target_config write crypttab --content-file "$cfg_root/content-link" --content-owner "$cfg_uid" ) >"$cfg_root/refuse-link.out" 2>&1; then
        echo 'FAIL: a symlinked content file was accepted' >&2
        exit 1
    fi
    grep -Fq 'symlink-free regular file' "$cfg_root/refuse-link.out" \
        || { echo 'FAIL: the symlink refusal does not name the reason' >&2; cat "$cfg_root/refuse-link.out" >&2; exit 1; }

    # (7) The deprecated argv transport still works (legacy Qt3 GUI fallback).
    run_target_config write fstab $'line1\nline2\targv-fallback' >/dev/null \
        || { echo 'FAIL: the deprecated argv transport was refused' >&2; exit 1; }
    [[ "$(cat "$TARGET_ROOT/etc/fstab")" == $'line1\nline2\targv-fallback' ]] \
        || { echo 'FAIL: the deprecated argv transport did not write the content' >&2; exit 1; }

    # (8) Malformed option shapes are refused.
    if ( run_target_config write crypttab --content-file "$content_file" ) >"$cfg_root/refuse-argc.out" 2>&1; then
        echo 'FAIL: a truncated --content-file form was accepted' >&2
        exit 1
    fi
    grep -Fq 'invalid argument count' "$cfg_root/refuse-argc.out" \
        || { echo 'FAIL: the truncated-form refusal does not name the reason' >&2; cat "$cfg_root/refuse-argc.out" >&2; exit 1; }
    if ( run_target_config write crypttab --content-file "$content_file" --content-file-extra "$cfg_uid" ) >"$cfg_root/refuse-shape.out" 2>&1; then
        echo 'FAIL: a malformed --content-file option shape was accepted' >&2
        exit 1
    fi
    grep -Fq 'requires --content-owner' "$cfg_root/refuse-shape.out" \
        || { echo 'FAIL: the malformed-shape refusal does not name the reason' >&2; cat "$cfg_root/refuse-shape.out" >&2; exit 1; }
) || { echo 'FAIL: config-write content-file transport contract failed' >&2; exit 1; }
rm -rf -- "$cfg_root"

# Change-aware shell invalidation: the reviewed shell reports whether the
# command actually changed diagnostic-relevant files (a single ctime scan
# against a session marker), so the GUI invalidates only on that verdict.
# Three behavioural cases prove the contract: (a) a write under /etc ->
# changed; (b) a write only under /var/lib/apt (apt lists, not a scanned
# root) -> unchanged; (c) a chmod on a scanned file -> changed (chmod updates
# ctime, never mtime, so this proves ctime is the signal).
shell_change_root="$shell_stub_root/change-detect"
mkdir -p "$shell_change_root"
run_change_detect_case()
{
    local name="$1" mutate="$2"
    local root="$shell_change_root/$name"
    mkdir -p "$root/target/etc" "$root/target/var/lib/apt/lists" "$root/target/boot"
    printf 'base\n' > "$root/target/etc/hostname"
    (
        reset_helper_state
        trap - EXIT INT TERM HUP
        SESSION_DIR="$root/session"
        mkdir -p "$SESSION_DIR"
        SESSION_LOG="$SESSION_DIR/session.log"
        TARGET_ROOT="$root/target"
        prepare_target() { :; }
        log() { printf '%s\n' "$*" | tee -a "$SESSION_LOG" >&2; }
        timeout()
        {
            while (( $# )) && [[ "$1" == -* || "$1" =~ ^[0-9]+$ ]]; do
                if [[ "$1" == "--kill-after" ]]; then shift 2; else shift; fi
            done
            "$@"
        }
        chroot() { eval "$mutate"; }
        ( run_chroot_shell 'change-probe' ) > "$root/output" 2>&1 || true
    )
}
run_change_detect_case etc-write 'printf "changed\\n" >> "$TARGET_ROOT/etc/hostname"'
grep -Fqx 'Repair change status shell: changed' "$shell_change_root/etc-write/output" \
    || { echo 'FAIL: a write under /etc was not reported as a filesystem change' >&2; cat "$shell_change_root/etc-write/output" >&2; exit 1; }
grep -Fq 'msg:shell-filesystem-changed' "$shell_change_root/etc-write/output" \
    || { echo 'FAIL: the /etc write did not emit the changed message key' >&2; exit 1; }

run_change_detect_case apt-lists-write 'printf "changed\\n" >> "$TARGET_ROOT/var/lib/apt/lists/foo"'
grep -Fqx 'Repair change status shell: unchanged|reason:shell-no-filesystem-change' \
    "$shell_change_root/apt-lists-write/output" \
    || { echo 'FAIL: an apt-lists-only write was not reported as unchanged' >&2; cat "$shell_change_root/apt-lists-write/output" >&2; exit 1; }
grep -Fq 'msg:shell-filesystem-unchanged' "$shell_change_root/apt-lists-write/output" \
    || { echo 'FAIL: the apt-lists write did not emit the unchanged message key' >&2; exit 1; }

run_change_detect_case chmod-file 'chmod 600 "$TARGET_ROOT/etc/hostname"'
grep -Fqx 'Repair change status shell: changed' "$shell_change_root/chmod-file/output" \
    || { echo 'FAIL: a chmod on a scanned file was not reported as a filesystem change (ctime signal lost)' >&2; cat "$shell_change_root/chmod-file/output" >&2; exit 1; }
# chmod never updates mtime, so a mtime-based scan (-newer) over the same
# root must NOT see the chmoded file. The helper reported `changed` anyway,
# which proves its scan keys on ctime (-cnewer), not mtime.
[[ -z "$(find "$shell_change_root/chmod-file/target/etc" \
        -newer "$shell_change_root/chmod-file/session/shell-change-marker" \
        -print -quit 2>/dev/null || true)" ]] \
    || { echo 'FAIL: a mtime-based scan found the chmoded file; the change verdict is not ctime-driven' >&2; exit 1; }

# Change-aware File Copy invalidation: the verified File Copy reuses the same
# ctime-scan verdict as the reviewed shell through the `filecopy` status key.
# Three cases prove the contract: (a) a copy landing under /etc -> changed;
# (b) a copy landing under /home (user space, not a scanned root) -> unchanged;
# (c) a no-op copy (byte-identical files) into /etc -> unchanged.
run_filecopy_change_detect_case()
{
    local name="$1" mutate="$2"
    local root="$shell_change_root/$name"
    mkdir -p "$root/target/etc" "$root/target/home/user" "$root/target/boot"
    printf 'base\n' > "$root/target/etc/hostname"
    (
        reset_helper_state
        trap - EXIT INT TERM HUP
        SESSION_DIR="$root/session"
        mkdir -p "$SESSION_DIR"
        SESSION_LOG="$SESSION_DIR/session.log"
        TARGET_ROOT="$root/target"
        # run_file_copy touches the marker right before the transfer loop; a
        # preview never touches it.  Model the real-copy marker placement.  A
        # real copy's rsync startup guarantees the transfer lands in a later
        # timestamp tick than the marker; sleep reproduces that gap so the
        # strict `-cnewer` (>) comparison behaves deterministically here.
        touch "$SESSION_DIR/shell-change-marker"
        sleep 1
        eval "$mutate"
        filesystem_change_verdict "$TARGET_ROOT" filecopy
    ) > "$root/output" 2>&1 || true
}

run_filecopy_change_detect_case filecopy-etc-write 'printf "changed\\n" >> "$TARGET_ROOT/etc/hostname"'
grep -Fqx 'Repair change status filecopy: changed' "$shell_change_root/filecopy-etc-write/output" \
    || { echo 'FAIL: a File Copy landing under /etc was not reported as a filesystem change' >&2; cat "$shell_change_root/filecopy-etc-write/output" >&2; exit 1; }
grep -Fq 'msg:filecopy-filesystem-changed' "$shell_change_root/filecopy-etc-write/output" \
    || { echo 'FAIL: the /etc File Copy did not emit the changed message key' >&2; exit 1; }

run_filecopy_change_detect_case filecopy-home-write 'printf "changed\\n" >> "$TARGET_ROOT/home/user/foo"'
grep -Fqx 'Repair change status filecopy: unchanged|reason:filecopy-no-filesystem-change' \
    "$shell_change_root/filecopy-home-write/output" \
    || { echo 'FAIL: a File Copy landing under /home was not reported as unchanged' >&2; cat "$shell_change_root/filecopy-home-write/output" >&2; exit 1; }
grep -Fq 'msg:filecopy-filesystem-unchanged' "$shell_change_root/filecopy-home-write/output" \
    || { echo 'FAIL: the /home File Copy did not emit the unchanged message key' >&2; exit 1; }

run_filecopy_change_detect_case filecopy-noop ':'
grep -Fqx 'Repair change status filecopy: unchanged|reason:filecopy-no-filesystem-change' \
    "$shell_change_root/filecopy-noop/output" \
    || { echo 'FAIL: a no-op File Copy into /etc was not reported as unchanged' >&2; cat "$shell_change_root/filecopy-noop/output" >&2; exit 1; }
grep -Fq 'msg:filecopy-filesystem-unchanged' "$shell_change_root/filecopy-noop/output" \
    || { echo 'FAIL: the no-op File Copy did not emit the unchanged message key' >&2; exit 1; }

# ---------------------------------------------------------------------------
# U7@home: the browse-session layout regression guards — the @home-subvolume
# layout AND the plain-root layout must both list their /home correctly, the
# failed subvolume mount must never list as a silently empty folder, and the
# foreign-mount adoption prefers the installed-root view.  The fixtures drive
# the REAL emit/subvolume/adoption functions with stubbed mounts.
# ---------------------------------------------------------------------------
browse_layout_root="$(mktemp -d)"
cleanup_browse_layout() { rm -rf -- "$browse_layout_root"; }
trap cleanup_browse_layout EXIT

# --- the @home-subvolume fixture: the mounted content lists (never the ---
# --- empty mountpoint) + the failed-mount honest error (the A/B pin)    ---
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    TARGET_ROOT="$browse_layout_root/athome"
    ROOT_CANONICAL="/dev/fake-loop"
    SESSION_DIR="$browse_layout_root/session"
    mkdir -p "$TARGET_ROOT/etc" "$TARGET_ROOT/home" "$TARGET_ROOT/home/user/restore-home" \
        "$TARGET_ROOT/home/user/second-home" "$TARGET_ROOT/usr" "$SESSION_DIR"
    printf 'PRETTY_NAME="athome"\n' > "$TARGET_ROOT/etc/os-release"
    # The FULL TUXEDO fstab shape (the user's layout class): FIVE btrfs
    # subvolumes — /.snapshots, /home, /root, /var/log and /swap — plus the
    # mountpoint dirs the @ view carries (the empty-mountpoint shape).
    printf '/dev/fake-loop /.snapshots btrfs subvol=/@.snapshots,defaults 0 0\n' > "$TARGET_ROOT/etc/fstab"
    printf '/dev/fake-loop /home btrfs subvol=/@home,defaults 0 0\n' >> "$TARGET_ROOT/etc/fstab"
    printf '/dev/fake-loop /root btrfs subvol=/@root,defaults 0 0\n' >> "$TARGET_ROOT/etc/fstab"
    printf '/dev/fake-loop /var/log btrfs subvol=/@var@log,defaults 0 0\n' >> "$TARGET_ROOT/etc/fstab"
    printf '/dev/fake-loop /swap btrfs subvol=/@swap,defaults 0 0\n' >> "$TARGET_ROOT/etc/fstab"
    mkdir -p "$TARGET_ROOT/.snapshots" "$TARGET_ROOT/root" "$TARGET_ROOT/var/log" "$TARGET_ROOT/swap"
    # The @-side mountpoint is EMPTY; the @home content arrives via the
    # stubbed mount (the post-mount state the emit must list).
    resolve_fstab_source() { printf '/dev/fake-loop\n'; }
    is_block_device() { return 0; }
    canonical_block() { printf '/dev/fake-loop\n'; }
    lsblk() { printf 'btrfs\n'; }
    mount_recorded() { return 0; }
    mountpoint() { return 1; }
    # 1a. the mounted-success listing: every subvolume mount fires and /home
    # lists the SUBVOLUME content (the empty-mountpoint pin, the full shape).
    mount_attempts=0
    mount_attempt_count() { printf '%s\n' "$mount_attempts"; }
    mount_recorded() {
        mount_attempts=$((mount_attempts + 1))
        [[ "$2" == "$TARGET_ROOT/home" ]] \
            && { mkdir -p "$TARGET_ROOT/home/user/restore-home/Documents"; :; }
        return 0
    }
    mount_target_btrfs_subvolumes ro
    [[ "$(mount_attempt_count)" == 5 ]] \
        || { echo "FAIL: the full TUXEDO fstab must drive all five subvolume mounts (got $(mount_attempt_count))" >&2; exit 1; }
    out="$(browse_target_directory_emit /)"
    root_decoded="$(printf '%s\n' "$out" | while IFS= read -r l; do
        [[ "$l" == $'BROWSE_ENTRY\t'* ]] || continue
        printf '%s\n' "$(printf '%s' "${l#$'BROWSE_ENTRY\t'}" | base64 -d 2>/dev/null || true)"
    done)"
    grep -qx 'home' <<<"$root_decoded" \
        || { echo 'FAIL: the @home root listing must include home' >&2; exit 1; }
    out="$(browse_target_directory_emit /home)"
    [[ -n "$out" ]] || { echo 'FAIL: the @home /home listing must not be empty' >&2; exit 1; }
    decoded="$(printf '%s\n' "$out" | while IFS= read -r l; do
        [[ "$l" == $'BROWSE_ENTRY\t'* ]] || continue
        printf '%s\n' "$(printf '%s' "${l#$'BROWSE_ENTRY\t'}" | base64 -d 2>/dev/null || true)"
    done)"
    grep -qx 'user' <<<"$decoded" \
        || { echo 'FAIL: the @home /home listing must carry user (the subvolume content), not the empty mountpoint' >&2; exit 1; }
    grep -qx 'user' <<<"$decoded" \
        || { echo 'FAIL: the @home /home listing must carry the mounted subvolume entries' >&2; exit 1; }

    # 1b. the failed-mount honest error (the A/B discriminator): a stub that
    # FAILS the /home mount must record the failure and the emit must name it
    # — never a silent empty listing (the pre-fix shape).  The OTHER four
    # subvolumes stay mounted (the asymmetry guard: one failure must not
    # blank the siblings).
    BROWSE_SUBVOL_MOUNT_FAILURES=""
    mount_attempts=0
    mount_recorded() {
        mount_attempts=$((mount_attempts + 1))
        [[ "$2" == "$TARGET_ROOT/home" ]] && return 1
        return 0
    }
    mount_target_btrfs_subvolumes ro
    if browse_target_directory_emit /home; then
        echo 'FAIL: the failed-mount /home must not list as a success' >&2
        exit 1
    fi
    grep -q "could not be mounted read-only" <<<"$BROWSE_EMIT_ERROR" \
        || { echo "FAIL: the failed-mount error must name the mount failure (got: $BROWSE_EMIT_ERROR)" >&2; exit 1; }
    # The sibling subvolume /root still lists (the asymmetry must never be a
    # silent blank for the siblings either — the failure is per mountpoint).
    grep -q '^/root$' <<<"$BROWSE_SUBVOL_MOUNT_FAILURES" \
        && { echo 'FAIL: a healthy sibling subvolume must not be recorded as failed' >&2; exit 1; }

    # 1c. the absent-mountpoint guard: a failing mkdir must skip the
    # subvolume mount (the recorded failure + the continue), never die the
    # whole session (the pre-fix EROFS death).
    BROWSE_SUBVOL_MOUNT_FAILURES=""
    rm -rf "${TARGET_ROOT:?}/home"
    mkdir() {
        [[ "$2" == "$TARGET_ROOT/home" ]] && { printf 'mkdir: cannot create directory: Read-only file system\n' >&2; return 1; }
        command mkdir "$@"
    }
    mount_target_btrfs_subvolumes ro
    grep -q '/home' <<<"$BROWSE_SUBVOL_MOUNT_FAILURES" \
        || { echo 'FAIL: the absent-mountpoint /home must be recorded as a failed subvolume mount' >&2; exit 1; }
    unset -f mkdir
) || exit 1

# --- the bounded-retry recovery branch (the round-5 retry pin): a /home  ---
# --- mount that FAILS once then succeeds is retried exactly once (one    ---
# --- settle), the dest is registered in TARGET_DATA_MOUNTS exactly ONCE, ---
# --- and no failure is recorded.  A/B: against the pre-round-5 single-   ---
# --- attempt shape (fail -> record failure -> continue, no retry) every  ---
# --- assertion fails: 1 attempt (not 2), 0 settles, the /home dest never ---
# --- registers, and BROWSE_SUBVOL_MOUNT_FAILURES carries /home.          ---
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    retry_root="$(mktemp -d)"
    trap 'rm -rf -- "$retry_root"' EXIT
    TARGET_ROOT="$retry_root/retry"
    ROOT_CANONICAL="/dev/fake-loop"
    mkdir -p "$TARGET_ROOT/etc" "$TARGET_ROOT/home" "$TARGET_ROOT/root"
    printf 'PRETTY_NAME="retry"\n' > "$TARGET_ROOT/etc/os-release"
    printf '/dev/fake-loop /home btrfs subvol=/@home,defaults 0 0\n' > "$TARGET_ROOT/etc/fstab"
    printf '/dev/fake-loop /root btrfs subvol=/@root,defaults 0 0\n' >> "$TARGET_ROOT/etc/fstab"
    resolve_fstab_source() { printf '/dev/fake-loop\n'; }
    is_block_device() { return 0; }
    canonical_block() { printf '/dev/fake-loop\n'; }
    lsblk() { printf 'btrfs\n'; }
    mountpoint() { return 1; }
    BROWSE_SUBVOL_MOUNT_FAILURES=""
    TARGET_DATA_MOUNTS=()
    home_attempts=0
    settle_calls=0
    sleep() { settle_calls=$((settle_calls + 1)); }
    mount_recorded() {
        if [[ "$2" == "$TARGET_ROOT/home" ]]; then
            home_attempts=$((home_attempts + 1))
            [[ "$home_attempts" -ge 2 ]] && return 0
            return 1
        fi
        return 0
    }
    mount_target_btrfs_subvolumes ro
    [[ "$home_attempts" == 2 ]] \
        || { echo "FAIL: a once-failing /home mount must be retried exactly once (attempts=$home_attempts)" >&2; exit 1; }
    [[ "$settle_calls" == 1 ]] \
        || { echo "FAIL: the retry must settle exactly once between the attempts (settles=$settle_calls)" >&2; exit 1; }
    [[ "$(grep -Fxc "$TARGET_ROOT/home" <<<"$(printf '%s\n' "${TARGET_DATA_MOUNTS[@]:-}")")" == 1 ]] \
        || { echo 'FAIL: the recovered /home dest must be registered in TARGET_DATA_MOUNTS exactly once' >&2; exit 1; }
    [[ "${#TARGET_DATA_MOUNTS[@]}" == 2 ]] \
        || { echo "FAIL: both dests must register after the recovery (${#TARGET_DATA_MOUNTS[@]})" >&2; exit 1; }
    grep -q '/home' <<<"$BROWSE_SUBVOL_MOUNT_FAILURES" \
        && { echo 'FAIL: a recovered mount must not be recorded as a failure' >&2; exit 1; }
    unset -f sleep
) || exit 1

# --- the REAL prepare_target skip-fstab guard (the round-5 Finding B pin): ---
# --- the skip-fstab invocation mounts the root WITHOUT the fstab subvolume  ---
# --- /data mounts (the read-only boot-inventory fast path) and the plain    ---
# --- invocation (the 20-strong call-site class) mounts the FULL set.  The   ---
# --- recorder stubs observe the guard's dispatch — behavioral, not a grep.  ---
# --- A/B: against the round-5 arithmetic guard (`if (( skip_fstab_mounts == ---
# --- 0 ))`) the FIRST call dies under the helper's set -Eeuo pipefail with  ---
# --- `skip: unbound variable` (rc 1, the lethal guard), and under non-fatal ---
# --- semantics the guard is inert so the subvol_calls==0 assertion fails;   ---
# --- a removed guard fails the same assertion (the mounts always run).      ---
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    STATE_ROOT="$browse_layout_root/state"
    mkdir -p "$STATE_ROOT"
    TARGET_DISK="/dev/fake-disk"
    ROOT_DEVICE="/dev/fake-loop"
    canonical_block() { printf '/dev/fake-loop\n'; }
    preferred_block_path() { printf '/dev/fake-loop\n'; }
    assert_target_not_host() { return 0; }
    same_single_top_disk() { return 0; }
    sweep_stale_target_mounts() { return 0; }
    isolate_session_mount_tree() { return 0; }
    device_external_mount_target() { return 1; }
    lsblk() { printf 'ext4\n'; }
    # The root mount "succeeds" by exposing the installed-root evidence; the
    # prepare_target OS detection then confirms it (the real read_target_os).
    mount_recorded() {
        mkdir -p "$2/etc"
        printf 'PRETTY_NAME="guard-fixture"\n' > "$2/etc/os-release"
        return 0
    }
    subvol_calls=0
    data_calls=0
    mount_target_btrfs_subvolumes() { subvol_calls=$((subvol_calls + 1)); }
    mount_target_data_partitions() { data_calls=$((data_calls + 1)); }

    # the skip-fstab invocation: the root mounts, the fstab mounts do NOT.
    prepare_target ro skip-fstab
    skip_root="$TARGET_ROOT"
    [[ -f "$skip_root/etc/os-release" ]] \
        || { echo 'FAIL: the skip-fstab invocation did not mount the target root' >&2; exit 1; }
    [[ "$subvol_calls" == 0 && "$data_calls" == 0 ]] \
        || { echo "FAIL: the skip-fstab invocation must mount only the root (subvol=$subvol_calls data=$data_calls)" >&2; exit 1; }

    # the plain invocation (the 20-strong call-site class): the FULL set runs.
    TARGET_DISK="/dev/fake-disk"
    ROOT_DEVICE="/dev/fake-loop"
    prepare_target ro
    plain_root="$TARGET_ROOT"
    [[ -f "$plain_root/etc/os-release" ]] \
        || { echo 'FAIL: the plain invocation did not mount the target root' >&2; exit 1; }
    [[ "$subvol_calls" == 1 && "$data_calls" == 1 ]] \
        || { echo "FAIL: the plain invocation must mount the full set (subvol=$subvol_calls data=$data_calls)" >&2; exit 1; }
) || exit 1

# --- the foreign-mount adoption preference: the os-release view wins --------
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    browse_adopt_root="$(mktemp -d)"
    trap 'rm -rf -- "$browse_adopt_root"' EXIT
    mkdir -p "$browse_adopt_root/top" "$browse_adopt_root/rootview/etc"
    printf 'PRETTY_NAME="rootview"\n' > "$browse_adopt_root/rootview/etc/os-release"
    STATE_ROOT=""
    canonical_block() { printf '/dev/dm-0\n'; }
    # The desktop's multi-mount table: the TOP-LEVEL first, the @ view second
    # (findmnt lists them bottom-up; the pre-fix code adopted the first hit).
    findmnt() {
        printf '%s %s\n' '/dev/mapper/luks-x[/@]' "$browse_adopt_root/rootview"
        printf '%s %s\n' '/dev/mapper/luks-x' "$browse_adopt_root/top"
    }
    adopted="$(device_external_mount_target /dev/mapper/luks-x)"
    [[ "$adopted" == "$browse_adopt_root/rootview" ]] \
        || { echo "FAIL: the adoption must prefer the installed-root view (got: $adopted)" >&2; exit 1; }
) || exit 1

# --- the plain-root fixture (the Debian-modern class): /home is an --------
# --- ordinary directory inside the single root — the listing unchanged. ----
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    TARGET_ROOT="$browse_layout_root/plain"
    mkdir -p "$TARGET_ROOT/home/user" "$TARGET_ROOT/etc" "$TARGET_ROOT/usr"
    out="$(browse_target_directory_emit /home)"
    decoded="$(printf '%s\n' "$out" | while IFS= read -r l; do
        [[ "$l" == $'BROWSE_ENTRY\t'* ]] || continue
        printf '%s\n' "$(printf '%s' "${l#$'BROWSE_ENTRY\t'}" | base64 -d 2>/dev/null || true)"
    done)"
    grep -qx 'user' <<<"$decoded" \
        || { echo 'FAIL: the plain-root /home must list its ordinary directory content' >&2; exit 1; }
) || exit 1

# --- the responsiveness fixtures: plain-umount-first cleanup, one initrd ---
# --- listing per unique image, and one-preparation EFI+GRUB inventory.   ---
# --- These are behavioral A/B pins: a pre-change helper pays the holder ---
# --- sweep on the clean path, calls the initrd reader for every regex, and ---
# --- prepares the target separately for efi-list and grub-list.          ---
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    mount_root="$browse_layout_root/mount-clean"
    mkdir -p "$mount_root/session/mount"
    STATE_ROOT="$mount_root/state"
    SESSION_DIR="$mount_root/session"
    SESSION_HELPER_COPY="" SESSION_LOG="" TARGET_ROOT="" TARGET_WRITE_INTENT=0
    TEMP_TARGET_PATHS=() SESSION_OWNED_MAPPERS=() TEMP_MAPPER_ALIASES=()
    MOUNTS=("$SESSION_DIR/mount")
    kill_registered_children() { :; }
    unregister_active_child() { :; }
    sweep_own_descendants() { :; }
    umount() {
        printf 'umount:%s\n' "$*" >> "$mount_root/calls"
        : > "$mount_root/detached"
        return 0
    }
    mountpoint() {
        [[ "${2:-}" == "$SESSION_DIR/mount" && ! -e "$mount_root/detached" ]] && return 0
        return 1
    }
    sweep_mount_holders() { printf 'sweep:%s\n' "${1:-}" >> "$mount_root/calls"; }
    (cleanup) > "$mount_root/output" 2>&1 || true
    grep -Fxq 'umount:'"$SESSION_DIR/mount" "$mount_root/calls" \
        || { echo 'FAIL: the clean release must attempt the plain umount first' >&2; cat "$mount_root/calls" >&2; exit 1; }
    if grep -q '^sweep:' "$mount_root/calls"; then
        echo 'FAIL: a cleanly detached mount paid for the holder sweep' >&2
        cat "$mount_root/calls" >&2
        exit 1
    fi
    [[ ! -d "$SESSION_DIR" ]] \
        || { echo 'FAIL: the cleanly detached session directory was not removed' >&2; exit 1; }
) || exit 1

(
    reset_helper_state
    trap - EXIT INT TERM HUP
    mount_root="$browse_layout_root/mount-busy"
    mkdir -p "$mount_root/session/mount"
    STATE_ROOT="$mount_root/state"
    SESSION_DIR="$mount_root/session"
    SESSION_HELPER_COPY="" SESSION_LOG="" TARGET_ROOT="" TARGET_WRITE_INTENT=0
    TEMP_TARGET_PATHS=() SESSION_OWNED_MAPPERS=() TEMP_MAPPER_ALIASES=()
    MOUNTS=("$SESSION_DIR/mount")
    kill_registered_children() { :; }
    unregister_active_child() { :; }
    sweep_own_descendants() { :; }
    sleep() { return 0; }
    umount_calls=0
    umount() {
        umount_calls=$((umount_calls + 1))
        printf 'umount:%s\n' "$*" >> "$mount_root/calls"
        if (( umount_calls == 1 )); then return 1; fi
        : > "$mount_root/detached"
        return 0
    }
    mountpoint() {
        [[ "${2:-}" == "$SESSION_DIR/mount" && ! -e "$mount_root/detached" ]] && return 0
        return 1
    }
    sweep_mount_holders() {
        printf 'sweep:%s\n' "${1:-}" >> "$mount_root/calls"
        : > "$mount_root/holder-killed"
    }
    (cleanup) > "$mount_root/output" 2>&1 || true
    [[ "$(grep -c '^umount:' "$mount_root/calls")" == 2 ]] \
        || { echo 'FAIL: a busy mount must fail the first plain umount then detach after the holder sweep' >&2; cat "$mount_root/calls" >&2; exit 1; }
    grep -Fxq 'sweep:'"$SESSION_DIR/mount" "$mount_root/calls" \
        || { echo 'FAIL: the fallback sweep was not scoped to the exact busy mount' >&2; cat "$mount_root/calls" >&2; exit 1; }
    [[ -e "$mount_root/holder-killed" && -e "$mount_root/detached" && ! -d "$SESSION_DIR" ]] \
        || { echo 'FAIL: the exact-holder fallback did not release the mount and finish target-clean' >&2; exit 1; }
    if grep -q 'MOUNT_LEAK' "$mount_root/output"; then
        echo 'FAIL: the successfully recovered busy mount emitted a leak' >&2
        cat "$mount_root/output" >&2
        exit 1
    fi
    # The holder matcher has the same exact-mount containment: no same-device
    # or sibling mount is ever selected by the fallback.
    MOUNTS=("$SESSION_DIR/mount" "$SESSION_DIR/other")
    mount_holder_target_matches "$SESSION_DIR/mount/etc/fstab" "$SESSION_DIR/mount" \
        || { echo 'FAIL: the exact busy mount did not match its own holder' >&2; exit 1; }
    if mount_holder_target_matches "$SESSION_DIR/other/etc/fstab" "$SESSION_DIR/mount"; then
        echo 'FAIL: the fallback matched a sibling mount holder' >&2
        exit 1
    fi
) || exit 1

(
    reset_helper_state
    trap - EXIT INT TERM HUP
    mount_root="$browse_layout_root/mount-leak"
    mkdir -p "$mount_root/session/mount"
    printf 'precious\n' > "$mount_root/session/mount/must-survive"
    STATE_ROOT="$mount_root/state"
    SESSION_DIR="$mount_root/session"
    SESSION_HELPER_COPY="" SESSION_LOG="" TARGET_ROOT="" TARGET_WRITE_INTENT=0
    TEMP_TARGET_PATHS=() SESSION_OWNED_MAPPERS=() TEMP_MAPPER_ALIASES=()
    MOUNTS=("$SESSION_DIR/mount")
    kill_registered_children() { :; }
    unregister_active_child() { :; }
    sweep_own_descendants() { :; }
    sweep_mount_holders() { return 0; }
    sleep() { return 0; }
    umount_calls=0
    umount() { umount_calls=$((umount_calls + 1)); printf 'umount:%s\n' "$*" >> "$mount_root/calls"; return 1; }
    mountpoint() { [[ "${2:-}" == "$SESSION_DIR/mount" ]] && return 0; return 1; }
    (cleanup) > "$mount_root/output" 2>&1 || true
    # Round 234 (the coordinator's peel-until-none ruling — the user's
    # MOUNT_LEAK finding): the persistent-busy path keeps the cheap initial
    # attempt, the holder sweep, and then the shared peel runs until the
    # path holds NO mount, capped ONLY by the far-above-realistic guard cap
    # (MOUNT_RELEASE_PEEL_CAP).  The pre-round-234 pin (the initial attempt
    # plus four bounded retries) was the silent 5-cap the ruling replaced:
    # a persistent-busy mount must now retry the plain umount to the guard
    # cap and then FAIL LOUD with the MOUNT_LEAK evidence — never a small
    # silent retry limit.
    [[ "$(grep -c '^umount:' "$mount_root/calls")" == "$((MOUNT_RELEASE_PEEL_CAP + 1))" ]] \
        || { echo 'FAIL: the persistent-busy path must retry the plain umount to the guard cap and fail loud' >&2; cat "$mount_root/calls" >&2; exit 1; }
    grep -q 'MOUNT_LEAK path='"$SESSION_DIR/mount" "$mount_root/output" \
        || { echo 'FAIL: a permanently busy mount lost its MOUNT_LEAK evidence' >&2; cat "$mount_root/output" >&2; exit 1; }
    [[ -f "$SESSION_DIR/mount/must-survive" ]] \
        || { echo 'FAIL: cleanup recursively deleted through a still-mounted target' >&2; exit 1; }
    if grep -Eq 'umount:.* -l([[:space:]]|$)' "$mount_root/calls"; then
        echo 'FAIL: cleanup attempted a lazy detach' >&2
        cat "$mount_root/calls" >&2
        exit 1
    fi
) || exit 1

(
    reset_helper_state
    trap - EXIT INT TERM HUP
    mount_index_root="$browse_layout_root/mount-index"
    mkdir -p "$mount_index_root/session" "$mount_index_root/mount/home"
    SESSION_DIR="$mount_index_root/session"
    TARGET_ROOT="$mount_index_root/mount"
    RUNNING_HOST_MODE=0
    findmnt_calls=0
    canonical_calls=0
    released=0
    foreign_mounted=0
    findmnt_fail=0
    : > "$mount_index_root/canonical-calls"
    : > "$mount_index_root/findmnt-calls"
    findmnt() {
        printf 'findmnt\n' >> "$mount_index_root/findmnt-calls"
        (( findmnt_fail == 0 )) || return 9
        printf '%s %s\n' /dev/fake-a /host-a
        if (( released == 0 )); then
            printf '%s %s\n' '/dev/fake-a[/@]' "$TARGET_ROOT"
        fi
        printf '%s %s\n' /dev/fake-b /host-b
        if (( released == 0 )); then
            printf '%s %s\n' /dev/fake-b "$TARGET_ROOT/home"
            printf '%s %s\n' /dev/fake-c "$TARGET_ROOT/only-target"
        fi
        if (( foreign_mounted == 1 )); then
            printf '%s %s\n' /dev/foreign /foreign
        fi
    }
    canonical_block() {
        if [[ "${CANONICAL_SCAN:-0}" == 1 ]]; then
            printf '%s\n' "$1" >> "$mount_index_root/canonical-calls"
        fi
        printf '%s\n' "$1"
    }
    lsblk() { printf 'ext4\n'; }
    blkid() { printf 'fixture-uuid\n'; }
    mountpoint() { [[ "${2:-}" == "$TARGET_ROOT" && "$released" == 0 ]]; }
    umount() {
        [[ "$*" != *"-l"* ]] || return 1
        released=1
        printf '%s\n' "$*" >> "$mount_index_root/umount-calls"
    }

    CANONICAL_SCAN=1
    filesystem_mount_index_refresh
    CANONICAL_SCAN=0
    [[ "$(wc -l < "$mount_index_root/findmnt-calls")" == 1 && "$(wc -l < "$mount_index_root/canonical-calls")" == 3 ]] \
        || { echo 'FAIL: the canonical mount index did not read/canonicalize once per unique source' >&2; exit 1; }
    [[ "$(filesystem_mountpoint_for_device /dev/fake-a)" == /host-a \
        && "$(filesystem_mountpoint_for_device /dev/fake-b)" == /host-b \
        && -z "$(filesystem_mountpoint_for_device /dev/fake-c)" ]] \
        || { echo 'FAIL: the canonical mount index changed the normal target-root skip mappings' >&2; exit 1; }
    before_still_calls="$(wc -l < "$mount_index_root/findmnt-calls")"
    [[ "$(filesystem_device_still_mounted /dev/fake-c)" == "$TARGET_ROOT/only-target" ]] \
        || { echo 'FAIL: the still-mounted probe lost a target-tree mount' >&2; exit 1; }
    [[ "$(wc -l < "$mount_index_root/findmnt-calls")" -eq $((before_still_calls + 1)) ]] \
        || { echo 'FAIL: the still-mounted probe did not perform a fresh scan' >&2; exit 1; }

    FS_SCOPE_DEVICES=() FS_SCOPE_MOUNTS=() FS_SCOPE_FSTYPES=() FS_SCOPE_UUIDS=() FS_SCOPE_TOOLS=() FS_SCOPE_DEVICE_INDEX=()
    before_record_calls="$(wc -l < "$mount_index_root/findmnt-calls")"
    filesystem_device_record /dev/fake-a ""
    filesystem_device_record /dev/fake-b ""
    filesystem_device_record /dev/fake-c ""
    [[ "${FS_SCOPE_DEVICE_INDEX[/dev/fake-a]}" == 0 \
        && "${FS_SCOPE_DEVICE_INDEX[/dev/fake-b]}" == 1 \
        && "${FS_SCOPE_DEVICE_INDEX[/dev/fake-c]}" == 2 \
        && "${FS_SCOPE_MOUNTS[0]}" == /host-a && "${FS_SCOPE_MOUNTS[1]}" == /host-b \
        && -z "${FS_SCOPE_MOUNTS[2]}" && "$(wc -l < "$mount_index_root/findmnt-calls")" == "$before_record_calls" ]] \
        || { echo 'FAIL: mountpoints were not mapped onto FS_SCOPE_DEVICE_INDEX from the one-pass index' >&2; exit 1; }

    # A foreign mount appears after the canonical index is warm.  The normal
    # lookup may reuse that index, but the safety-critical still-mounted probe
    # must see the new mount through a fresh all-mount scan.
    foreign_mounted=1
    before_foreign_calls="$(wc -l < "$mount_index_root/findmnt-calls")"
    [[ "$(filesystem_device_still_mounted /dev/foreign)" == /foreign ]] \
        || { echo 'FAIL: a foreign mount added after warmup was missed by the still-mounted probe' >&2; exit 1; }
    after_foreign_calls="$(wc -l < "$mount_index_root/findmnt-calls")"
    [[ "$after_foreign_calls" -eq $((before_foreign_calls + 1)) ]] \
        || { echo 'FAIL: the foreign-mount safety check did not perform a new findmnt scan' >&2; exit 1; }
    [[ -z "$(filesystem_mountpoint_for_device /dev/foreign)" \
        && "$(wc -l < "$mount_index_root/findmnt-calls")" == "$after_foreign_calls" ]] \
        || { echo 'FAIL: the normal mountpoint lookup did not retain its canonical cache' >&2; exit 1; }

    # A failed/empty live scan is uncertain, never an "unmounted" verdict.
    findmnt_fail=1
    before_failed_calls="$(wc -l < "$mount_index_root/findmnt-calls")"
    if filesystem_device_still_mounted /dev/fake-a > "$mount_index_root/still-failed.out"; then
        echo 'FAIL: a failed live mount scan reported success' >&2
        exit 1
    fi
    [[ ! -s "$mount_index_root/still-failed.out" \
        && "$(wc -l < "$mount_index_root/findmnt-calls")" -eq $((before_failed_calls + 1)) ]] \
        || { echo 'FAIL: a failed live mount scan produced an unmounted verdict or skipped the scan' >&2; exit 1; }
    findmnt_fail=0

    MOUNTS=("$TARGET_ROOT")
    filesystem_release_all_mounts
    [[ "$released" == 1 && "$(cat "$mount_index_root/umount-calls")" == "$TARGET_ROOT" ]] \
        || { echo 'FAIL: the release fixture did not plainly umount the target root' >&2; exit 1; }
    before_post_release_calls="$(wc -l < "$mount_index_root/findmnt-calls")"
    [[ "$(filesystem_device_still_mounted /dev/fake-c)" == '' ]] \
        || { echo 'FAIL: the post-release still-mounted check retained a released target mount' >&2; exit 1; }
    [[ "$(wc -l < "$mount_index_root/findmnt-calls")" -eq $((before_post_release_calls + 1)) ]] \
        || { echo 'FAIL: the post-release still-mounted check did not scan the live table' >&2; exit 1; }
    before_host_calls="$(wc -l < "$mount_index_root/findmnt-calls")"
    [[ "$(filesystem_device_still_mounted /dev/fake-a)" == /host-a ]] \
        || { echo 'FAIL: the post-release still-mounted check lost a host mount' >&2; exit 1; }
    [[ "$(wc -l < "$mount_index_root/findmnt-calls")" -eq $((before_host_calls + 1)) ]] \
        || { echo 'FAIL: the second post-release safety check reused a stale snapshot' >&2; exit 1; }
) || exit 1

(
    reset_helper_state
    trap - EXIT INT TERM HUP
    TARGET_ROOT="$browse_layout_root/numlock"
    mkdir -p "$TARGET_ROOT/boot" "$TARGET_ROOT/usr/bin" "$TARGET_ROOT/session"
    : > "$TARGET_ROOT/boot/initrd.img-a"
    : > "$TARGET_ROOT/boot/initramfs-b.img"
    : > "$TARGET_ROOT/boot/initramfs-c.img"
    : > "$TARGET_ROOT/usr/bin/lsinitramfs"
    chmod +x "$TARGET_ROOT/usr/bin/lsinitramfs"
    SESSION_DIR="$TARGET_ROOT/session"
    SESSION_LOG="$SESSION_DIR/session.log"
    : > "$SESSION_LOG"
    TARGET_INITRAMFS_BACKEND=initramfs-tools
    TARGET_DISPLAY_BACKEND=lightdm.service
    RUNNING_HOST_MODE=0
    INPUT_WATCH_MODULES=usbhid
    NETWORK_WATCH_MODULES=virtio_net
    NETWORK_BOUND_MODULES=""
    # Stub only the low-level bounded chroot reader (the contract is
    # unprivileged); the resolver, freshness key and shared cache are real.
    input_bounded_initrd_reader() {
        printf '%s\n' "$4" >> "$TARGET_ROOT/calls"
        # Early matches used to make the producer take SIGPIPE under pipefail;
        # all three proofs must still be evaluated from this one full listing.
        printf 'usr/libexec/boot-bitch/numlock-on\nusr/bin/setleds\nusr/bin/kbd_mode\nlib/modules/a/usbhid.ko\nlib/modules/a/virtio_net.ko\n' > "$2"
        seq 1 4000 >> "$2"
        : > "$5"
    }
    initramfs_bounded_host_listing() { input_bounded_initrd_reader "$@"; }
    numlock_boot_decrypt_prompt() { return 0; }
    numlock_openrc_enabled() { return 1; }

    input_initramfs_proof_collect
    network_initramfs_proof_collect
    out="$(diagnostic_numlock)"
    [[ "$(wc -l < "$TARGET_ROOT/calls")" == 3 ]] \
        || { echo 'FAIL: the three collectors did not share one listing per unique image' >&2; cat "$TARGET_ROOT/calls" >&2; exit 1; }
    for img in "$TARGET_ROOT/boot/initrd.img-a" "$TARGET_ROOT/boot/initramfs-b.img" "$TARGET_ROOT/boot/initramfs-c.img"; do
        [[ "$(grep -Fxc "$img" "$TARGET_ROOT/calls")" == 1 ]] \
            || { echo "FAIL: image was not listed exactly once across all collectors: $img" >&2; cat "$TARGET_ROOT/calls" >&2; exit 1; }
    done
    grep -Fq 'a=usbhid' <<<"$INPUT_INITRAMFS_PROOF" \
        || { echo 'FAIL: the shared listing lost the input proof' >&2; exit 1; }
    grep -Fq 'a=virtio_net' <<<"$NETWORK_INITRAMFS_PROOF" \
        || { echo 'FAIL: the shared listing lost the network proof' >&2; exit 1; }
    grep -Fq 'Num Lock early mechanism: initrd-numlock=present initrd-setleds=present initrd-kbd-mode=present hook=absent' <<<"$out" \
        || { echo 'FAIL: the shared initrd listing lost one or more early-match proofs' >&2; printf '%s\n' "$out" >&2; exit 1; }
    for verdict in 'Num Lock at the drive-decryption prompt: enabled' \
                   'Num Lock at the graphical login: enabled' \
                   'Num Lock at the console login: enabled'; do
        grep -Fqx "$verdict" <<<"$out" \
            || { echo "FAIL: the shared evidence changed the verdict: $verdict" >&2; printf '%s\n' "$out" >&2; exit 1; }
    done

    # A changed image key refreshes only that image; a changed repair status
    # invalidates the whole request-scoped listing cache.
    printf 'changed\n' >> "$TARGET_ROOT/boot/initrd.img-a"
    input_initramfs_proof_collect
    [[ "$(wc -l < "$TARGET_ROOT/calls")" == 4 ]] \
        || { echo 'FAIL: a changed image did not refresh exactly one cached listing' >&2; cat "$TARGET_ROOT/calls" >&2; exit 1; }
    repair_change_status initramfs changed
    input_initramfs_proof_collect
    [[ "$(wc -l < "$TARGET_ROOT/calls")" == 7 ]] \
        || { echo 'FAIL: changed repair status did not invalidate every cached listing' >&2; cat "$TARGET_ROOT/calls" >&2; exit 1; }
) || exit 1

# HOLD-4: a reader that writes a partial listing and then requests cancellation
# must not publish input, network or Num Lock proof from that partial file.
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    TARGET_ROOT="$browse_layout_root/initramfs-cancel"
    mkdir -p "$TARGET_ROOT/boot" "$TARGET_ROOT/session"
    : > "$TARGET_ROOT/boot/initrd.img-a"
    SESSION_DIR="$TARGET_ROOT/session"
    SESSION_LOG="$SESSION_DIR/session.log"
    : > "$SESSION_LOG"
    STATE_ROOT=""
    TARGET_INITRAMFS_BACKEND=initramfs-tools
    TARGET_DISPLAY_BACKEND=lightdm.service
    RUNNING_HOST_MODE=0
    EVIDENCE_CACHE_DIR=""
    JOURNAL_CACHE_DIR=""
    INPUT_WATCH_MODULES=usbhid
    INPUT_KEYBOARD_MODULES=""
    NETWORK_WATCH_MODULES=virtio_net
    NETWORK_BOUND_MODULES=""
    initramfs_reader_for_backend() { printf 'host:/bin/false\n'; }
    input_module_alternation() { printf '%s' "$1"; }
    network_module_alternation() { printf '%s' "$1"; }
    input_module_owner() { printf 'fixture'; }
    numlock_boot_decrypt_prompt() { return 0; }
    numlock_openrc_enabled() { return 1; }
    initramfs_listing_read_chain() {
        printf '%s\n' 'usr/libexec/boot-bitch/numlock-on' 'usr/bin/setleds' 'usr/bin/kbd_mode' \
            'lib/modules/a/usbhid.ko' 'lib/modules/a/virtio_net.ko' > "$3"
        : > "$4"
        : > "$SESSION_DIR/cancel-requested"
        return 1
    }

    input_initramfs_proof_collect
    [[ -e "$SESSION_DIR/cancel-requested" && -z "$INPUT_INITRAMFS_PROOF" \
        && ! -s "$SESSION_DIR/initramfs-proof.out" ]] \
        || { echo 'FAIL: cancelled input initramfs read published partial proof' >&2; exit 1; }

    rm -f -- "$SESSION_DIR/cancel-requested"
    network_initramfs_proof_collect
    [[ -e "$SESSION_DIR/cancel-requested" && -z "$NETWORK_INITRAMFS_PROOF" \
        && ! -s "$SESSION_DIR/network-initramfs-proof.out" ]] \
        || { echo 'FAIL: cancelled network initramfs read published partial proof' >&2; exit 1; }

    rm -f -- "$SESSION_DIR/cancel-requested"
    cancel_numlock_out="$(diagnostic_numlock)"
    [[ -e "$SESSION_DIR/cancel-requested" && -z "$cancel_numlock_out" \
        && ! -s "$SESSION_DIR/numlock-initramfs-proof.out" ]] \
        || { echo 'FAIL: cancelled Num Lock initramfs read published partial proof' >&2; printf '%s\n' "$cancel_numlock_out" >&2; exit 1; }
) || exit 1

(
    reset_helper_state
    trap - EXIT INT TERM HUP
    TARGET_ROOT="$browse_layout_root/compound"
    mkdir -p "$TARGET_ROOT/boot/grub"
    cat > "$TARGET_ROOT/boot/grub/grub.cfg" <<'EOF'
menuentry 'Ubuntu' --class ubuntu $menuentry_id_option 'gnulinux-simple-abc' {
    linux /vmlinuz-linux
}
EOF
    RUNNING_HOST_MODE=0
    EFI_ESP_SOURCE=""
    compound_esp="/dev/fake-esp"
    compound_partuuid="aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
    prepare_calls=0
    boot_mount_calls=0
    detect_calls=0
    is_running_host_target() { return 1; }
    prepare_target() { prepare_calls=$((prepare_calls + 1)); }
    prepare_running_host() { prepare_calls=$((prepare_calls + 1)); }
    mount_target_boot_entry() { boot_mount_calls=$((boot_mount_calls + 1)); }
    mount_target_esp_by_type() { return 0; }
    profile_target_backends() { return 0; }
    detect_mounted_esp() {
        detect_calls=$((detect_calls + 1))
        EFI_ESP_SOURCE="$compound_esp"
        EFI_ESP_FSTYPE=vfat
        return 0
    }
    grub_config_path() { printf '/boot/grub/grub.cfg\n'; }
    grub_env_path() { printf '/boot/grub/grubenv\n'; }
    efi_set_inventory_esp_ids() { EFI_HOST_ESP_PARTUUID=""; EFI_TARGET_ESP_PARTUUID=""; }
    efibootmgr() { printf 'BootCurrent: \nBootOrder: \n'; }
    blkid() {
        if [[ "$*" == *PARTUUID* && "$*" == *"$compound_esp"* ]]; then
            printf '%s\n' "$compound_partuuid"
            return 0
        fi
        return 1
    }
    # Standalone grub-list starts in a fresh helper process with no prepared ESP.
    # Run it first so the sequential transcript cannot inherit efi-list's ESP.
    run_grub_list /dev/fake /dev/fake1 > "$TARGET_ROOT/grub-only"
    run_efi_list /dev/fake /dev/fake1 > "$TARGET_ROOT/sequential"
    cat "$TARGET_ROOT/grub-only" >> "$TARGET_ROOT/sequential"
    [[ "$prepare_calls" == 2 && "$boot_mount_calls" == 4 ]] \
        || { echo 'FAIL: the sequential compatibility path did not perform its original two preparations' >&2; exit 1; }
    prepare_calls=0
    boot_mount_calls=0
    detect_calls=0
    EFI_ESP_SOURCE=""
    run_efi_list /dev/fake /dev/fake1 --include-grub > "$TARGET_ROOT/compound"
    cmp -s "$TARGET_ROOT/sequential" "$TARGET_ROOT/compound" \
        || { echo 'FAIL: compound EFI+GRUB output differs from the sequential protocol' >&2; diff -u "$TARGET_ROOT/sequential" "$TARGET_ROOT/compound" >&2 || true; exit 1; }
    [[ "$prepare_calls" == 1 && "$boot_mount_calls" == 3 && "$detect_calls" == 1 ]] \
        || { echo "FAIL: the compound inventory must prepare once (prepare=$prepare_calls boot-mounts=$boot_mount_calls detect=$detect_calls)" >&2; exit 1; }
    grep -Fqx 'GRUB esp: ' "$TARGET_ROOT/grub-only" \
        || { echo 'FAIL: standalone GRUB must keep its empty ESP field on a fresh target invocation' >&2; cat "$TARGET_ROOT/grub-only" >&2; exit 1; }
    grep -Fqx 'GRUB esp: ' "$TARGET_ROOT/compound" \
        || { echo 'FAIL: compound GRUB inherited the prepared ESP PARTUUID instead of the standalone protocol' >&2; cat "$TARGET_ROOT/compound" >&2; exit 1; }
    if (run_efi_list /dev/fake /dev/fake1 --invalid-mode >/dev/null 2>&1); then
        echo 'FAIL: an unknown efi-list mode was accepted' >&2
        exit 1
    fi
) || exit 1

# --- the round-6 released-mount honest-error fixture (the browse side of ---
# --- the live-session fix): when the session's own mount anchor is no     ---
# --- longer attached (the mount was released mid-session), the emit must  ---
# --- report the honest released-mount error — never a silently empty      ---
# --- listing (the pre-fix "0 subfolders" shape).  The find below would    ---
# --- otherwise list the detached plain-directory mountpoint's content.    ---
# --- A/B: against the pre-round-6 emit (no MOUNT_BASE mountpoint guard)   ---
# --- the listing SUCCEEDS with the subfolder entry, so the rc!=0 and the  ---
# --- 'released' assertions both fail — exactly which shape this pins.     ---
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    TARGET_ROOT="$browse_layout_root/released/mount"
    MOUNT_BASE="$TARGET_ROOT"
    mkdir -p "$TARGET_ROOT/still-present/subfolder"
    # The plain directory is NOT a mountpoint (no mount exists in the
    # harness): the guard must fire with the honest error, not list it.
    if browse_target_directory_emit /; then
        echo 'FAIL: a released (non-mount) browse anchor must not list as a success' >&2
        exit 1
    fi
    grep -q 'released' <<<"$BROWSE_EMIT_ERROR" \
        || { echo "FAIL: the released-mount error must name the release class (got: $BROWSE_EMIT_ERROR)" >&2; exit 1; }
    # The detached content must NOT have been listed (no BROWSE_ENTRY leak).
    [[ -z "$(browse_target_directory_emit / 2>/dev/null || true)" ]] \
        || { echo 'FAIL: the released mountpoint must not emit BROWSE_ENTRY records' >&2; exit 1; }
) || exit 1

# ---------------------------------------------------------------------------
# Round 6 (the live-session fix): the sweep-skips-live-session fixture — the
# stale-mount sweep must NEVER detach a LIVE session's mounts (its recorded
# owning helper is still running), while a DEAD session's mounts must still be
# detached (the forced-kill self-heal stays intact) — the A/B both directions.
# Also pinned: a recycled pid carrying a NON-helper cmdline proves nothing and
# the session is swept (the recycle guard), and a session with NO owner record
# (a pre-fix dir) keeps the dead-session default.
# A/B: against the pre-round-6 sweep (no session_owner_alive skip) the live
# session's mount paths appear in the detached set (the A-side assertions
# fail); against a sweep that skips DEAD sessions too, the dead-session
# assertions fail.  The real sweep body (identification, findmnt collection,
# deepest-first detach) runs with stubbed mount-table tools.
# ---------------------------------------------------------------------------
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    sweep_root="$(mktemp -d)"
    trap 'rm -rf -- "$sweep_root"' EXIT
    STATE_ROOT="$sweep_root/state"
    SESSION_DIR=""
    mkdir -p "$STATE_ROOT"
    for sdir in session.LIVE01 session.DEAD02 session.RECY03; do
        mkdir -p "$STATE_ROOT/$sdir/mount/home"
    done

    # The live owner: a genuinely running process whose cmdline carries the
    # helper shape (a real session-helper.* script on disk).
    printf '#!/bin/bash\nsleep 300\nexit 0\n' > "$sweep_root/session-helper.LIVE01"
    chmod +x "$sweep_root/session-helper.LIVE01"
    bash "$sweep_root/session-helper.LIVE01" &
    live_pid=$!
    printf '%s\n' "$live_pid" > "$STATE_ROOT/session.LIVE01/owner.pid"
    # The dead owner: a pid that has already exited (reaped before the sweep).
    sleep 0.05 &
    dead_pid=$!
    wait "$dead_pid"
    printf '%s\n' "$dead_pid" > "$STATE_ROOT/session.DEAD02/owner.pid"
    # The recycled-pid owner: a LIVE process whose cmdline is NOT a helper
    # (the recycle guard must treat the session as dead, never skip it).
    sleep 300 &
    recycled_pid=$!
    printf '%s\n' "$recycled_pid" > "$STATE_ROOT/session.RECY03/owner.pid"
    cleanup_live() {
        # session-helper.LIVE01 forks `sleep 300`; killing only its Bash parent
        # strands that grandchild with the CTest output pipe open. Snapshot and
        # terminate BOTH complete fixture trees before waiting for the jobs.
        terminate_helper_tree "$live_pid"
        terminate_helper_tree "$recycled_pid"
        reap_contract_jobs
    }
    trap 'cleanup_live; rm -rf -- "$sweep_root"' EXIT

    # The liveness probe itself (the guard the sweep consumes): live helper
    # pid -> true; dead pid -> false; live non-helper pid -> false; missing
    # owner record -> false.
    session_owner_alive "$STATE_ROOT/session.LIVE01" \
        || { echo 'FAIL: a live helper-owned session must read as alive' >&2; exit 1; }
    session_owner_alive "$STATE_ROOT/session.DEAD02" \
        && { echo 'FAIL: a dead owner pid must not read as alive' >&2; exit 1; }
    session_owner_alive "$STATE_ROOT/session.RECY03" \
        && { echo 'FAIL: a recycled pid with a non-helper cmdline must not read as alive' >&2; exit 1; }
    rm -f -- "$STATE_ROOT/session.LIVE01/owner.pid"
    session_owner_alive "$STATE_ROOT/session.LIVE01" \
        && { echo 'FAIL: a session without an owner record must not read as alive' >&2; exit 1; }
    printf '%s\n' "$live_pid" > "$STATE_ROOT/session.LIVE01/owner.pid"

    # The mount-table stubs: three sessions on the same selected target disk.
    mountpoint() {
        local p="${2:-}"
        [[ "$p" == "$STATE_ROOT"/session.LIVE01/mount || "$p" == "$STATE_ROOT"/session.LIVE01/mount/home \
            || "$p" == "$STATE_ROOT"/session.DEAD02/mount || "$p" == "$STATE_ROOT"/session.DEAD02/mount/home \
            || "$p" == "$STATE_ROOT"/session.RECY03/mount || "$p" == "$STATE_ROOT"/session.RECY03/mount/home ]] \
            && return 0
        return 1
    }
    findmnt() {
        case "${*:-}" in
            *"--target"*)
                for tgt in "$STATE_ROOT/session.LIVE01/mount" "$STATE_ROOT/session.DEAD02/mount" "$STATE_ROOT/session.RECY03/mount"; do
                    [[ "${*:-}" == *"$tgt"* ]] && { printf '/dev/fake-loop\n'; return 0; }
                done
                return 1
                ;;
            *)
                printf '%s %s\n' '/dev/fake-loop' "$STATE_ROOT/session.LIVE01/mount"
                printf '%s %s\n' '/dev/fake-loop' "$STATE_ROOT/session.LIVE01/mount/home"
                printf '%s %s\n' '/dev/fake-loop' "$STATE_ROOT/session.DEAD02/mount"
                printf '%s %s\n' '/dev/fake-loop' "$STATE_ROOT/session.DEAD02/mount/home"
                printf '%s %s\n' '/dev/fake-loop' "$STATE_ROOT/session.RECY03/mount"
                printf '%s %s\n' '/dev/fake-loop' "$STATE_ROOT/session.RECY03/mount/home"
                ;;
        esac
    }
    top_disks_for() { printf '/dev/fake-disk\n'; }
    canonical_block() { printf '/dev/fake-loop\n'; }
    umount() { detached+=("$1"); return 0; }
    sweep_stale_target_mounts_namespaces() { return 0; }
    detached=()

    sweep_stale_target_mounts /dev/fake-disk

    # A (the live direction): the LIVE session's mounts SURVIVE the sweep —
    # not a single path under session.LIVE01 may be detached.
    for d in "${detached[@]:-}"; do
        [[ "$d" == "$STATE_ROOT"/session.LIVE01/* ]] \
            && { echo "FAIL: a live session's mount was detached by the sweep: $d" >&2; exit 1; }
    done
    # B (the dead direction): the DEAD session's mounts ARE detached,
    # deepest-first (home before its parent mount).
    [[ "$(grep -Fxc "$STATE_ROOT/session.DEAD02/mount/home" <<<"$(printf '%s\n' "${detached[@]:-}")")" == 1 ]] \
        || { echo 'FAIL: the dead session child mount must be detached exactly once' >&2; exit 1; }
    [[ "$(grep -Fxc "$STATE_ROOT/session.DEAD02/mount" <<<"$(printf '%s\n' "${detached[@]:-}")")" == 1 ]] \
        || { echo 'FAIL: the dead session root mount must be detached exactly once' >&2; exit 1; }
    idx_home="$(printf '%s\n' "${detached[@]:-}" | grep -Fnx "$STATE_ROOT/session.DEAD02/mount/home" | cut -d: -f1)"
    idx_mount="$(printf '%s\n' "${detached[@]:-}" | grep -Fnx "$STATE_ROOT/session.DEAD02/mount" | cut -d: -f1)"
    [[ "$idx_home" -lt "$idx_mount" ]] \
        || { echo 'FAIL: the dead session must detach deepest-first (child before parent)' >&2; exit 1; }
    # The recycled-pid session is swept exactly like a dead session (the
    # non-helper cmdline proves nothing — the recycle guard keeps the sweep).
    grep -Fxq "$STATE_ROOT/session.RECY03/mount" <<<"$(printf '%s\n' "${detached[@]:-}")" \
        || { echo 'FAIL: a recycled-pid session must still be swept' >&2; exit 1; }

    cleanup_live
    trap 'rm -rf -- "$sweep_root"' EXIT
) || exit 1

# ---------------------------------------------------------------------------
# D-C7 (behavioural): the dead-artifact sweep — the tool reaps ONLY what it
# can prove belongs to a dead Boot Bitch process:
#   - a dead-owner, mount-free session directory is removed;
#   - a recycled-pid (non-helper cmdline) session directory is removed;
#   - a LIVE session's directory SURVIVES (the round-6 rule);
#   - a busy-mount dead session directory is KEPT with the `mounted`
#     evidence (the never-rm-rf-through-a-mount incident invariant — the
#     sweep never forces a stuck mount);
#   - an owner-record-less directory is KEPT (the fail-closed boundary);
#   - a dead-owner helper snapshot is removed, a live-owner snapshot is
#     KEPT, a pid-less pre-format snapshot is KEPT (the boundary).
# A/B: dropping the owner-alive skip removes the live dir (the A-side
# assertions fail); dropping the mount refusal removes the busy dir through
# its mount (the incident class the guard exists for).
# ---------------------------------------------------------------------------
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    sweep_root="$(mktemp -d)"
    trap 'rm -rf -- "$sweep_root"' EXIT
    STATE_ROOT="$sweep_root/state"
    SESSION_DIR=""
    mkdir -p "$STATE_ROOT"
    for sdir in session.LIVE01 session.DEAD02 session.RECY03 session.BUSY04 session.NOOWN05; do
        mkdir -p "$STATE_ROOT/$sdir"
    done

    # The live owner: a genuinely running helper-shaped process (a real
    # session-helper.* script on disk).
    printf '#!/bin/bash\nsleep 300\nexit 0\n' > "$sweep_root/session-helper.LIVE01"
    chmod +x "$sweep_root/session-helper.LIVE01"
    bash "$sweep_root/session-helper.LIVE01" &
    live_pid=$!
    printf '%s\n' "$live_pid" > "$STATE_ROOT/session.LIVE01/owner.pid"
    # The dead owner: a pid that has already exited (reaped before the sweep).
    sleep 0.05 &
    dead_pid=$!
    wait "$dead_pid"
    printf '%s\n' "$dead_pid" > "$STATE_ROOT/session.DEAD02/owner.pid"
    # The recycled-pid owner: a LIVE process whose cmdline is NOT a helper
    # (the recycle guard must treat the session as dead, never skip it).
    sleep 300 &
    recycled_pid=$!
    printf '%s\n' "$recycled_pid" > "$STATE_ROOT/session.RECY03/owner.pid"
    # The busy-mount dead session: same dead pid, with a mount reported
    # under it by the stubbed mount table.
    printf '%s\n' "$dead_pid" > "$STATE_ROOT/session.BUSY04/owner.pid"
    # session.NOOWN05: no owner record at all (the boundary).
    # Snapshots: live-owner (kept), dead-owner (reaped), pid-less (kept).
    : > "$STATE_ROOT/session-helper.$live_pid.XYZ"
    : > "$STATE_ROOT/session-helper.$dead_pid.XYZ"
    : > "$STATE_ROOT/session-helper.ABCDEF"
    cleanup_live() {
        # session-helper.LIVE01 forks `sleep 300`; snapshot and terminate
        # BOTH complete fixture trees before waiting for the jobs.
        terminate_helper_tree "$live_pid"
        terminate_helper_tree "$recycled_pid"
        reap_contract_jobs
    }
    trap 'cleanup_live; rm -rf -- "$sweep_root"' EXIT

    findmnt() {
        case "${*:-}" in
            *"-o TARGET"*)
                printf '%s\n' "$STATE_ROOT/session.BUSY04/mount"
                printf '%s\n' "$STATE_ROOT/session.BUSY04/mount/home"
                ;;
            *)
                printf '%s %s\n' '/dev/fake-loop' "$STATE_ROOT/session.BUSY04/mount"
                printf '%s %s\n' '/dev/fake-loop' "$STATE_ROOT/session.BUSY04/mount/home"
                ;;
        esac
    }

    sweep_orphaned_session_artifacts > "$sweep_root/sweep.out"

    # A (the live direction): the LIVE session's directory SURVIVES.
    [[ -d "$STATE_ROOT/session.LIVE01" ]] \
        || { echo 'FAIL: a live session directory was removed by the artifact sweep' >&2; exit 1; }
    # B (the dead directions): DEAD and RECY are reaped.
    [[ ! -e "$STATE_ROOT/session.DEAD02" ]] \
        || { echo 'FAIL: a dead-owner mount-free session directory was not reaped' >&2; exit 1; }
    [[ ! -e "$STATE_ROOT/session.RECY03" ]] \
        || { echo 'FAIL: a recycled-pid session directory was not reaped' >&2; exit 1; }
    # The incident invariant: the busy-mount directory is KEPT, never
    # deleted through its mount.
    [[ -d "$STATE_ROOT/session.BUSY04" ]] \
        || { echo 'FAIL: a busy-mount session directory was removed through its mount (the incident invariant)' >&2; exit 1; }
    # The fail-closed boundary: no owner record, no removal.
    [[ -d "$STATE_ROOT/session.NOOWN05" ]] \
        || { echo 'FAIL: an owner-record-less session directory must be kept (fail-closed boundary)' >&2; exit 1; }
    # The snapshot proofs: live kept, dead reaped, pid-less kept.
    [[ -e "$STATE_ROOT/session-helper.$live_pid.XYZ" ]] \
        || { echo 'FAIL: a live broker snapshot was removed' >&2; exit 1; }
    [[ ! -e "$STATE_ROOT/session-helper.$dead_pid.XYZ" ]] \
        || { echo 'FAIL: a dead-owner helper snapshot was not reaped' >&2; exit 1; }
    [[ -e "$STATE_ROOT/session-helper.ABCDEF" ]] \
        || { echo 'FAIL: a pid-less snapshot must be kept (fail-closed boundary)' >&2; exit 1; }

    # The evidence lines: reaped DEAD02/RECY03 + the dead snapshot; kept
    # BUSY04 (mounted), NOOWN05 (session-without-owner) and ABCDEF
    # (snapshot-without-owner).
    grep -Fq "msg:session-artifact-reaped|param:$STATE_ROOT/session.DEAD02|param:dead-session-dir" "$sweep_root/sweep.out" \
        || { echo 'FAIL: the dead-session-dir reap evidence is missing' >&2; cat "$sweep_root/sweep.out" >&2; exit 1; }
    grep -Fq "msg:session-artifact-reaped|param:$STATE_ROOT/session.RECY03|param:dead-session-dir" "$sweep_root/sweep.out" \
        || { echo 'FAIL: the recycled-pid reap evidence is missing' >&2; exit 1; }
    grep -Fq "msg:session-artifact-kept|param:$STATE_ROOT/session.BUSY04|param:mounted" "$sweep_root/sweep.out" \
        || { echo 'FAIL: the busy-mount keep evidence is missing' >&2; exit 1; }
    grep -Fq "msg:session-artifact-kept|param:$STATE_ROOT/session.NOOWN05|param:session-without-owner" "$sweep_root/sweep.out" \
        || { echo 'FAIL: the owner-less keep evidence is missing' >&2; exit 1; }
    grep -Fq "msg:session-artifact-reaped|param:$STATE_ROOT/session-helper.$dead_pid.XYZ|param:dead-helper-snapshot" "$sweep_root/sweep.out" \
        || { echo 'FAIL: the dead-snapshot reap evidence is missing' >&2; exit 1; }
    grep -Fq "msg:session-artifact-kept|param:$STATE_ROOT/session-helper.ABCDEF|param:snapshot-without-owner" "$sweep_root/sweep.out" \
        || { echo 'FAIL: the pid-less snapshot keep evidence is missing' >&2; exit 1; }

    cleanup_live
    trap 'rm -rf -- "$sweep_root"' EXIT
) || exit 1

# ---------------------------------------------------------------------------
# Responsiveness batch 2: cheap network classification vs lazy initramfs proof,
# and read-only interactive repair menus vs post-selection rw promotion.
# ---------------------------------------------------------------------------
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    proof_root="$browse_layout_root/network-proof"
    mkdir -p "$proof_root/session" "$proof_root/boot"
    SESSION_DIR="$proof_root/session"
    TARGET_ROOT="$proof_root"
    RUNNING_HOST_MODE=0
    TARGET_INITRAMFS_BACKEND=mkinitcpio
    NETWORK_EVIDENCE_COLLECTED=0
    proof_calls=0
    profile_target_backends() { :; }
    network_config_backend_collect() { NETWORK_CONFIG_BACKEND=none; }
    network_adapter_collect() { :; }
    network_adapter_hardware_collect() { :; }
    network_bootlog_adapters_collect() { :; }
    network_probe_failures_collect() { :; }
    network_module_evidence_collect() { :; }
    network_initramfs_inclusion_collect() { :; }
    network_firmware_collect() { :; }
    network_live_collect() { :; }
    network_candidate_modules_collect() { :; }
    network_driver_rebuild_evidence_collect() { :; }
    network_package_versions_collect() { :; }
    network_conflict_collect() { :; }
    network_failure_classification() { NETWORK_FAILURE_CLASS=no-adapter; }
    network_initramfs_proof_collect() {
        proof_calls=$((proof_calls + 1))
        NETWORK_INITRAMFS_PROOF="fixture=present"
    }
    if network_unavailable_reason >/dev/null; then
        echo 'FAIL: the no-adapter fixture must remain unavailable' >&2
        exit 1
    fi
    [[ "$proof_calls" == 0 ]] \
        || { echo 'FAIL: capability classification paid for the lazy initramfs proof' >&2; exit 1; }
    NETWORK_EVIDENCE_COLLECTED=0
    diagnostic_network > "$proof_root/output"
    [[ "$proof_calls" == 1 ]] \
        || { echo 'FAIL: diagnostic_network did not collect the lazy proof exactly once' >&2; exit 1; }
    grep -Fqx 'Network initramfs driver proof: fixture=present' "$proof_root/output" \
        || { echo 'FAIL: the lazy network proof changed its diagnostic line' >&2; exit 1; }
) || exit 1

(
    reset_helper_state
    trap - EXIT INT TERM HUP
    fingerprint_root="$browse_layout_root/freshness-proof"
    mkdir -p "$fingerprint_root/session" "$fingerprint_root/var/lib/dpkg" \
        "$fingerprint_root/var/lib/pacman/local" "$fingerprint_root/boot/grub" "$fingerprint_root/etc"
    SESSION_DIR="$fingerprint_root/session"
    TARGET_ROOT="$fingerprint_root"
    TARGET_DISK=/dev/fake-disk
    ROOT_CANONICAL=/dev/fake-root
    TARGET_SUBVOL=""
    RUNNING_HOST_MODE=0
    STATE_ROOT=""
    printf 'Package: base\nStatus: install ok installed\n' > "$TARGET_ROOT/var/lib/dpkg/status"
    printf 'fixture\n' > "$TARGET_ROOT/var/lib/pacman/local/fixture-desc"
    printf 'menuentry fixture\n' > "$TARGET_ROOT/boot/grub/grub.cfg"
    printf 'UUID=fixture / ext4 defaults 0 1\n' > "$TARGET_ROOT/etc/fstab"
    printf 'ID=arch\n' > "$TARGET_ROOT/etc/os-release"
    lsblk() {
        printf '/dev/fake-disk disk ext4 fake - -\n/dev/fake-root part ext4 fake - /dev/fake-disk\n'
    }
    findmnt() { printf '/dev/fake-root / ext4 rw\n'; }
    first="$(diagnostic_evidence_fingerprint)"
    second="$(diagnostic_evidence_fingerprint)"
    [[ "$first" == "$second" && "$first" =~ ^Diagnostic\ evidence\ fingerprint:\ [0-9a-f]{64}$ ]] \
        || { echo 'FAIL: the freshness proof is not deterministic sha256 evidence' >&2; exit 1; }
    sleep 0.02
    printf '# changed\n' >> "$TARGET_ROOT/etc/fstab"
    changed="$(diagnostic_evidence_fingerprint)"
    [[ "$changed" != "$first" ]] \
        || { echo 'FAIL: the freshness proof ignored a boot-config change' >&2; exit 1; }
    prepare_calls=0
    is_running_host_target() { return 0; }
    prepare_running_host() { prepare_calls=$((prepare_calls + 1)); }
    run_diagnostic_fingerprint > "$fingerprint_root/command-output"
    command_output="$(cat "$fingerprint_root/command-output")"
    [[ "$prepare_calls" == 1 && "$command_output" =~ ^Diagnostic\ evidence\ fingerprint:\ [0-9a-f]{64}$ ]] \
        || { echo 'FAIL: diagnostic-fingerprint did not drive the read-only host preparation path' >&2; exit 1; }

    # Arch ESP-at-/boot regression: the full report and the standalone proof
    # must mount the same set.  Model the old extra GPT discovery mount as a
    # nested /boot/efi mount that makes the /boot find fail; a proof-only GPT
    # mount therefore cannot produce the report's token.
    is_running_host_target() { return 1; }
    prepare_target() { prepare_calls=$((prepare_calls + 1)); }
    mount_calls=""
    nested_esp_mounted=0
    fail_manifest_path=""
    mount_target_boot_entry() { mount_calls+="$1"$'\n'; }
    mount_target_esp_by_type() {
        mount_calls+="/boot/efi:gpt"$'\n'
        nested_esp_mounted=1
    }
    detect_mounted_esp() { :; }
    find() {
        if [[ -n "$fail_manifest_path" && "$PWD" == "$TARGET_ROOT$fail_manifest_path" ]]; then
            return 1
        fi
        if (( nested_esp_mounted == 1 )) && [[ "$PWD" == "$TARGET_ROOT/boot" ]]; then
            return 1
        fi
        command find "$@"
    }
    stat() {
        local stat_arg
        if [[ -n "$fail_manifest_path" ]]; then
            for stat_arg in "$@"; do
                [[ "$stat_arg" != "$TARGET_ROOT$fail_manifest_path"* ]] || return 1
            done
        fi
        command stat "$@"
    }
    target_root_needs_snapshot_recovery() { return 1; }
    input_collect_evidence() { :; }
    network_collect_evidence() { :; }
    kernel_inventory_collect() { :; }
    diagnostic_repair_capabilities() { :; }
    run_one_target_diagnostic() { :; }

    RUNNING_HOST_MODE=0
    report_output="$(run_target_diagnostic all)"
    report_token="${report_output%%$'\n'*}"
    [[ "$report_token" =~ ^Diagnostic\ evidence\ fingerprint:\ [0-9a-f]{64}$ ]] \
        || { echo 'FAIL: the Arch-shaped full report did not produce a freshness token' >&2; exit 1; }
    run_diagnostic_fingerprint > "$fingerprint_root/proof-output"
    command_output="$(cat "$fingerprint_root/proof-output")"
    [[ "$command_output" == "$report_token" ]] \
        || { echo "FAIL: Arch ESP-at-/boot full-report and proof-only freshness tokens differ: $report_token != $command_output" >&2; exit 1; }
    [[ "$mount_calls" == $'/boot\n/boot/efi\n/efi\n' ]] \
        || { echo 'FAIL: the freshness proof did not match the full report mount set' >&2; exit 1; }

    # Every manifest component is all-or-nothing.  In each case a later
    # component still succeeds, proving an earlier find failure cannot be
    # masked into a partial token by the manifest group.
    for failed_path in /var/lib/dpkg /boot; do
        fail_manifest_path="$failed_path"
        failed_output="$(diagnostic_evidence_fingerprint)"
        [[ "$failed_output" == 'Diagnostic evidence fingerprint: unavailable' ]] \
            || { echo "FAIL: a failed $failed_path manifest produced a partial freshness token" >&2; exit 1; }
    done
) || exit 1

(
    reset_helper_state
    trap - EXIT INT TERM HUP
    menu_root="$browse_layout_root/readonly-menu"
    mkdir -p "$menu_root/session" "$menu_root/mount"
    SESSION_DIR="$menu_root/session"
    MOUNT_BASE="$menu_root/mount"
    TARGET_ROOT="$MOUNT_BASE"
    TARGET_WRITE_INTENT=0
    TARGET_RW_PROMOTED=0
    RUNNING_HOST_MODE=0
    calls="$menu_root/calls"
    : > "$calls"
    prepare_target() { printf 'prepare:%s\n' "$1" >> "$calls"; }
    mount_target_boot_entry() { :; }
    mount_target_esp_by_type() { :; }
    profile_target_backends() { printf 'profile\n' >> "$calls"; }
    validate_repair_stages_against_backends() { printf 'validate\n' >> "$calls"; }
    mutating_cancel_checkpoint() { :; }
    need() { printf 'need:%s\n' "$1" >> "$calls"; }
    promote_target_rw() {
        printf 'promote\n' >> "$calls"
        TARGET_WRITE_INTENT=1
    }
    msg_log() { printf 'msg:%s\n' "$1" >> "$calls"; }
    sync() { :; }
    repair_change_status() { REPAIR_CHANGE_STATUS_LAST_STATE="${2%%|*}"; }
    shell_interactive_enabled() { return 0; }
    parse_cached_network_inventory() {
        NETWORK_FAILURE_CLASS=verified
        NETWORK_BOUND_MODULES=virtio_net
        NETWORK_AVAILABLE_MODULES=virtio_net
        NETWORK_BUILTIN_MODULES=none
        NETWORK_LOADED_MODULES=none
        NETWORK_INITRAMFS_INCLUSION=none-detected
        NETWORK_INITRAMFS_PROOF=""
    }
    network_collect_evidence() { :; }
    network_include_initramfs_delta() { printf 'virtio_net'; }
    network_menu_inclusion_evidence() { :; }
    network_repair_include_initramfs() {
        printf 'action\n' >> "$calls"
        repair_change_status network:include-initramfs changed
    }
    network_reverify() { :; }
    interactive_menu_scoped_regen() { :; }
    repair_reboot_required_emit() { :; }
    menu_prompts="$menu_root/prompts"
    : > "$menu_prompts"
    menu_calls=0
    helper_menu_prompt() {
        menu_calls=$((menu_calls + 1))
        printf '%s\n' "$1" >> "$menu_prompts"
        if (( menu_calls == 1 )); then
            HELPER_MENU_ANSWER=1
        else
            HELPER_MENU_ANSWER=0
        fi
        return 0
    }

    # Abort at the first menu: the target was prepared read-only and never
    # promoted, so no write boundary or final rw verification was crossed.
    : > "$calls"
    : > "$menu_prompts"
    menu_calls=0
    helper_menu_prompt() { HELPER_MENU_ANSWER=0; return 0; }
    run_repair network --network-baseline fixture
    grep -Fxq 'prepare:ro' "$calls" \
        || { echo 'FAIL: the menu path did not prepare the target read-only' >&2; exit 1; }
    if grep -Eq '^(promote|need:chroot|action)$' "$calls"; then
        echo 'FAIL: aborting the first menu promoted or mutated the target' >&2
        cat "$calls" >&2
        exit 1
    fi

    # A real selection fires the dispatch-level CONFIRM (round 3/G1) BEFORE
    # the promotion, promotes only after the accepted CONFIRM, then re-runs
    # the final applicability verification before the mutating action.
    : > "$calls"
    : > "$menu_prompts"
    menu_calls=0
    helper_menu_prompt() {
        menu_calls=$((menu_calls + 1))
        printf '%s\n' "$1" >> "$menu_prompts"
        if (( menu_calls == 1 )); then
            HELPER_MENU_ANSWER=1      # the menu: include the missing NIC drivers
        elif (( menu_calls == 2 )); then
            HELPER_MENU_ANSWER=y      # accept the dispatch-level CONFIRM
        else
            HELPER_MENU_ANSWER=0      # abort the re-display
        fi
        return 0
    }
    run_repair network --network-baseline fixture
    grep -Fq 'Include missing NIC drivers in the initramfs and rebuild: virtio_net?' "$menu_prompts" \
        || { echo 'FAIL: the network-menu dispatch did not fire the include-initramfs CONFIRM' >&2; cat "$menu_prompts" >&2; exit 1; }
    prepare_line="$(grep -n '^prepare:ro$' "$calls" | head -n1 | cut -d: -f1)"
    promote_line="$(grep -n '^promote$' "$calls" | head -n1 | cut -d: -f1)"
    validate_line="$(grep -n '^validate$' "$calls" | tail -n1 | cut -d: -f1)"
    pass_line="$(grep -n '^msg:mandatory-safety-preflight-pass$' "$calls" | head -n1 | cut -d: -f1)"
    action_line="$(grep -n '^action$' "$calls" | head -n1 | cut -d: -f1)"
    [[ -n "$prepare_line" && -n "$promote_line" && -n "$validate_line" && -n "$pass_line" && -n "$action_line" \
        && "$prepare_line" -lt "$promote_line" && "$promote_line" -lt "$validate_line" \
        && "$validate_line" -lt "$pass_line" && "$pass_line" -lt "$action_line" ]] \
        || { echo 'FAIL: post-selection promotion/final-verification/action ordering is wrong' >&2; cat "$calls" >&2; exit 1; }

    # The decline shape: declining the dispatch-level CONFIRM never promotes
    # and never runs the action — the menu re-prompts (never a session
    # abort) and the unchanged|reason:user-declined verdict is reported.
    : > "$calls"
    : > "$menu_prompts"
    menu_calls=0
    helper_menu_prompt() {
        menu_calls=$((menu_calls + 1))
        printf '%s\n' "$1" >> "$menu_prompts"
        if (( menu_calls == 1 )); then
            HELPER_MENU_ANSWER=1      # the menu
        elif (( menu_calls == 2 )); then
            HELPER_MENU_ANSWER=n      # decline the dispatch-level CONFIRM
        else
            HELPER_MENU_ANSWER=0      # abort the re-prompted menu
        fi
        return 0
    }
    run_repair network --network-baseline fixture
    [[ "$menu_calls" -eq 3 ]] \
        || { echo "FAIL: the declined network action must re-prompt the menu (3 records), got $menu_calls" >&2; exit 1; }
    if grep -Eq '^(promote|action)$' "$calls"; then
        echo 'FAIL: a declined dispatch CONFIRM promoted or mutated the target' >&2
        cat "$calls" >&2
        exit 1
    fi
) || exit 1

# ---------------------------------------------------------------------------
# F6 chunk A (plan-missing-home-repair §7, fixture extension 1): the account
# census A/B shapes — the §1.1 filter (uid range, login shell, /home prefix)
# driven through the REAL accounts_missing_home_census body (the round-5
# behavioral rule: flag-on vs flag-off shapes, never a grep-only assertion).
# ---------------------------------------------------------------------------
f6_census_root="$(mktemp -d "${TMPDIR:-/tmp}/f6-census.XXXXXX")"
cleanup_f6_census()
{
    rm -rf -- "$f6_census_root"
}
trap cleanup_f6_census EXIT
write_f6_passwd()
{
    local variant="$1"
    cat > "$f6_census_root/etc/passwd"
    if [[ "$variant" == with-missing ]]; then
        :
    fi
}
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    mkdir -p "$f6_census_root/etc" "$f6_census_root/home/example"
    # The discriminating passwd shapes (hygiene-safe generic home names):
    # `user` (missing home) and `example` (present home) pass every §1.1
    # filter; lowuid is excluded by the uid range, nologinuser/falseuser/
    # emptyshell by the login shell (their home fields use the generic
    # /home/user placeholder), offhome by the /home prefix, nobody by both
    # the uid range and its shell.
    cat > "$f6_census_root/etc/passwd" <<'PASSWD'
root:x:0:0:root:/root:/bin/bash
daemon:x:1:1:daemon:/usr/sbin:/usr/sbin/nologin
user:x:1000:1000:user:/home/user:/bin/bash
example:x:1001:1001:example:/home/example:/bin/bash
lowuid:x:999:999:lowuid:/home/user:/bin/bash
nologinuser:x:1002:1002:nologin user:/home/user:/usr/sbin/nologin
falseuser:x:1003:1003:false user:/home/user:/bin/false
offhome:x:1004:1004:off:/var/lib/offhome:/bin/bash
emptyshell:x:1005:1005:es:/home/user:
nobody:x:65534:65534:nobody:/nonexistent:/usr/sbin/nologin
PASSWD
    RUNNING_HOST_MODE=0
    TARGET_ROOT="$f6_census_root"
    ROOT_CANONICAL=/dev/fixture-disk
    SNAPSHOT_TOP=""
    SNAPSHOT_HOME_NAME=""
    lsblk() { printf 'ext4\n'; }
    census_out="$(accounts_missing_home_census)"
    summary="$(grep -E '^User account summary: ' <<<"$census_out" | head -n1)"
    [[ "$summary" == 'User account summary: 2|1|1' ]] \
        || { echo 'FAIL: F6 census did not classify the discriminating passwd shapes (uid range/shell/home prefix)' >&2
             printf '%s\n' "$summary" >&2; exit 1; }
    missing_lines="$(grep -E '^Missing user home: ' <<<"$census_out" || true)"
    [[ "$missing_lines" == "Missing user home: user|1000|/home/user|history-unavailable" ]] \
        || { echo 'FAIL: F6 census missing-home line set is wrong' >&2
             printf '%s\n' "$missing_lines" >&2; exit 1; }
    if grep -E '^Missing user home: ' <<<"$census_out" | grep -Eq 'lowuid|nologinuser|falseuser|offhome|emptyshell|nobody'; then
        echo 'FAIL: F6 census admitted a system/nologin/false/non-home/empty-shell account' >&2
        exit 1
    fi

    # The flag-off shape: no missing homes -> no Missing lines, the honest
    # zero summary.
    mkdir -p "$f6_census_root/home/user"
    census_out="$(accounts_missing_home_census)"
    summary="$(grep -E '^User account summary: ' <<<"$census_out" | head -n1)"
    [[ "$summary" == 'User account summary: 2|2|0' ]] \
        || { echo 'FAIL: F6 census with-home shape is wrong' >&2; printf '%s\n' "$summary" >&2; exit 1; }
    if grep -qE '^Missing user home: ' <<<"$census_out"; then
        echo 'FAIL: F6 census emitted a missing-home line with no missing home' >&2
        exit 1
    fi
) || exit 1

# ---------------------------------------------------------------------------
# F6 chunk A (fixture extension 2): the missing-home + forensic verdict
# emission per class (bb-rollback-implicated via rung 1 and via rung 2,
# no-bb-evidence, history-unavailable on the non-Btrfs fixture) + the
# session-log scan read-only proof (the write-intent append discipline:
# assert no mutation).
# ---------------------------------------------------------------------------
f6_verdict_root="$(mktemp -d "${TMPDIR:-/tmp}/f6-verdict.XXXXXX")"
f6_top_root="$(mktemp -d "${TMPDIR:-/tmp}/f6-top.XXXXXX")"
cleanup_f6_verdict()
{
    rm -rf -- "$f6_verdict_root" "$f6_top_root"
}
# The chained cleanup: each F6 block's trap REPLACES the previous one, so the
# chain must run every earlier cleanup (a plain `trap X EXIT` here would leak
# the chunk-A fixtures' temp dirs).
trap 'cleanup_f6_census; cleanup_f6_verdict' EXIT
run_f6_verdict_case()
{
    local label="$1" fstype="$2" top_content="$3" home_name="$4" log_content="$5"
    local root="$f6_verdict_root/$label" top="$f6_top_root/$label"
    local out summary missing_line verdict detail f6_case_fstype="$fstype"
    mkdir -p "$root/etc" "$root/home" "$root/var/log" "$top/@home/.snapshots/7/snapshot/user"
    [[ -n "$top_content" ]] && mkdir -p "$top/$top_content/user"
    cat > "$root/etc/passwd" <<'PASSWD'
root:x:0:0:root:/root:/bin/bash
user:x:1000:1000:user:/home/user:/bin/bash
PASSWD
    if [[ -n "$log_content" ]]; then
        printf '%s\n' "$log_content" > "$root/var/log/boot-bitch-session.log"
    fi
    (
        reset_helper_state
        trap - EXIT INT TERM HUP
        RUNNING_HOST_MODE=0
        TARGET_ROOT="$root"
        ROOT_CANONICAL=/dev/fixture-disk
        SNAPSHOT_TOP="$top"
        SNAPSHOT_HOME_NAME="$home_name"
        # The fixture fstype travels in its own name — a stub variable that
        # collides with a helper local (e.g. `fstype`) resolves dynamically
        # to the CALLING function's empty local and silently probes the
        # wrong shape (the fixture-environment trap class, §51 item 6).
        lsblk() { printf '%s\n' "$f6_case_fstype"; }
        mountpoint() { return 0; }
        btrfs()
        {
            case "${1:-}" in
                subvolume)
                    case "${2:-}" in
                        list)
                            [[ -n "$top_content" ]] && printf 'ID 999 gen 1 top level 5 path %s\n' "$top_content"
                            printf 'ID 256 gen 1 top level 5 path @\nID 257 gen 1 top level 5 path @home\nID 258 gen 1 top level 5 path timeshift-btrfs\n'
                            ;;
                        show) printf 'Creation time:\t\t2026-01-01 00:00:00 +0100\n' ;;
                    esac
                    ;;
            esac
        }
        out="$(accounts_missing_home_census)"
        printf '%s' "$out"
    )
}
# (a) rung 1: the home-scope undo point implicates the rollback.
out="$(run_f6_verdict_case rung1 btrfs '@home-rollback-before-20261203-101010' '@home' '')"
missing_line="$(grep -E '^Missing user home: ' <<<"$out" | head -n1)"
verdict_line="$(grep -E '^Missing home forensic verdict: ' <<<"$out" | head -n1)"
[[ "$missing_line" == "Missing user home: user|1000|/home/user|bb-rollback-implicated" ]] \
    || { echo 'FAIL: F6 rung-1 undo point did not implicate the rollback' >&2; printf '%s\n' "$missing_line" >&2; exit 1; }
detail="$(cut -d'|' -f2 <<<"$verdict_line" | base64 -d 2>/dev/null || true)"
grep -Fqx 'Rollback trail: found; home rollback artifacts: @home-rollback-before-20261203-101010' <<<"$detail" \
    || { echo 'FAIL: F6 rung-1 detail did not name the home rollback artifact (three-state honesty)' >&2; printf '%s\n' "$detail" >&2; exit 1; }
grep -Fxq 'Backup sources: home snapshot 7; undo point @home-rollback-before-20261203-101010' <<<"$detail" \
    || { echo 'FAIL: F6 rung-3 backup-existence facts did not list the proven sources' >&2; printf '%s\n' "$detail" >&2; exit 1; }
if grep -Fq 'timeshift-btrfs' <<<"$detail"; then
    echo 'FAIL: F6 rung-1 admitted a foreign sibling (timeshift-btrfs)' >&2
    exit 1
fi
# (b) rung 2: the /home-touching session block implicates; the benign block
# stays clean (the same scan, the flag-off control).
out="$(run_f6_verdict_case rung2 btrfs '' '@home' $'===== Boot Bitch session 2026-12-03T10:00:00+01:00 =====\n[10:00:01] msg:snapshot-home-swapped|param:@home')"
missing_line="$(grep -E '^Missing user home: ' <<<"$out" | head -n1)"
verdict_line="$(grep -E '^Missing home forensic verdict: ' <<<"$out" | head -n1)"
[[ "$missing_line" == "Missing user home: user|1000|/home/user|bb-rollback-implicated" ]] \
    || { echo 'FAIL: F6 rung-2 /home vocabulary did not implicate the session' >&2; printf '%s\n' "$missing_line" >&2; exit 1; }
detail="$(cut -d'|' -f2 <<<"$verdict_line" | base64 -d 2>/dev/null || true)"
grep -Eq '^Boot Bitch history: 1 session block\(s\), /home action found in block 2026-12-03T10:00:00\+01:00$' <<<"$detail" \
    || { echo 'FAIL: F6 rung-2 detail did not quote the flagged block stamp' >&2; printf '%s\n' "$detail" >&2; exit 1; }
# (c) no-bb-evidence: every available rung read, none implicates.
out="$(run_f6_verdict_case clean btrfs '' '@home' '===== Boot Bitch session 2026-12-03T10:00:00+01:00 =====')"
missing_line="$(grep -E '^Missing user home: ' <<<"$out" | head -n1)"
verdict_line="$(grep -E '^Missing home forensic verdict: ' <<<"$out" | head -n1)"
[[ "$missing_line" == "Missing user home: user|1000|/home/user|no-bb-evidence" ]] \
    || { echo 'FAIL: F6 clean reads did not derive no-bb-evidence' >&2; printf '%s\n' "$missing_line" >&2; exit 1; }
detail="$(cut -d'|' -f2 <<<"$verdict_line" | base64 -d 2>/dev/null || true)"
grep -Fqx 'Rollback trail: none' <<<"$detail" \
    && grep -Fqx 'Boot Bitch history: 1 session block(s)' <<<"$detail" \
    || { echo 'FAIL: F6 no-bb-evidence detail lost the per-rung none states' >&2; printf '%s\n' "$detail" >&2; exit 1; }
# (d) history-unavailable: the non-Btrfs fixture + no session log — nothing
# is asserted about the cause.
out="$(run_f6_verdict_case history ext4 '' '' '')"
missing_line="$(grep -E '^Missing user home: ' <<<"$out" | head -n1)"
verdict_line="$(grep -E '^Missing home forensic verdict: ' <<<"$out" | head -n1)"
[[ "$missing_line" == "Missing user home: user|1000|/home/user|history-unavailable" ]] \
    || { echo 'FAIL: F6 unreadable central rungs did not derive history-unavailable' >&2; printf '%s\n' "$missing_line" >&2; exit 1; }
detail="$(cut -d'|' -f2 <<<"$verdict_line" | base64 -d 2>/dev/null || true)"
grep -Fqx 'Rollback trail: unavailable(non-Btrfs scope)' <<<"$detail" \
    && grep -Fqx 'Boot Bitch history: unavailable(no session log yet)' <<<"$detail" \
    || { echo 'FAIL: F6 history-unavailable detail did not name the unavailable sources' >&2; printf '%s\n' "$detail" >&2; exit 1; }
# (e) the session-log scan is READ-ONLY (the write-intent append discipline):
# the census must never mutate the scope's own log.
f6_log_root="$(mktemp -d "${TMPDIR:-/tmp}/f6-rolog.XXXXXX")"
mkdir -p "$f6_log_root/etc" "$f6_log_root/home" "$f6_log_root/var/log"
cat > "$f6_log_root/etc/passwd" <<'PASSWD'
root:x:0:0:root:/root:/bin/bash
user:x:1000:1000:user:/home/user:/bin/bash
PASSWD
printf '%s\n' '===== Boot Bitch session 2026-12-03T10:00:00+01:00 =====' '[10:00:01] msg:snapshot-home-swapped|param:@home' \
    > "$f6_log_root/var/log/boot-bitch-session.log"
f6_log_before="$(sha256sum "$f6_log_root/var/log/boot-bitch-session.log")"
f6_log_stat_before="$(stat -c '%i %Y %a' "$f6_log_root/var/log/boot-bitch-session.log")"
f6_tree_before="$(find "$f6_log_root" -printf '%P %y\n' | LC_ALL=C sort)"
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    RUNNING_HOST_MODE=0
    TARGET_ROOT="$f6_log_root"
    ROOT_CANONICAL=/dev/fixture-disk
    SNAPSHOT_TOP=""
    SNAPSHOT_HOME_NAME=""
    lsblk() { printf 'ext4\n'; }
    accounts_missing_home_census >/dev/null
)
f6_log_after="$(sha256sum "$f6_log_root/var/log/boot-bitch-session.log")"
f6_log_stat_after="$(stat -c '%i %Y %a' "$f6_log_root/var/log/boot-bitch-session.log")"
f6_tree_after="$(find "$f6_log_root" -printf '%P %y\n' | LC_ALL=C sort)"
[[ "$f6_log_before" == "$f6_log_after" && "$f6_log_stat_before" == "$f6_log_stat_after" \
    && "$f6_tree_before" == "$f6_tree_after" ]] \
    || { echo 'FAIL: F6 session-log scan mutated the scope (the write-intent append discipline broke)' >&2; exit 1; }
rm -rf -- "$f6_log_root"

# ---------------------------------------------------------------------------
# F6 chunk A (fixture extension 2 tail): the environment-section wiring A/B —
# the REAL diagnostic_environment emits the census + verdict lines, and the
# accounts capability gate refuses with the honest named reasons.
# ---------------------------------------------------------------------------
(
    reset_helper_state
    trap - EXIT INT TERM HUP
    mkdir -p "$f6_census_root/etc"
    rm -rf -- "${f6_census_root:?}/home"
    mkdir -p "$f6_census_root/home"
    cat > "$f6_census_root/etc/passwd" <<'PASSWD'
root:x:0:0:root:/root:/bin/bash
user:x:1000:1000:user:/home/user:/bin/bash
PASSWD
    RUNNING_HOST_MODE=0
    TARGET_ROOT="$f6_census_root"
    ROOT_DEVICE=/dev/fixture-disk
    ROOT_CANONICAL=/dev/fixture-disk
    TARGET_DISK=/dev/fixture-disk
    SNAPSHOT_TOP=""
    SNAPSHOT_HOME_NAME=""
    lsblk() { printf 'ext4\n'; }
    env_out="$(diagnostic_environment || true)"
    grep -Fq 'User account summary: 1|0|1' <<<"$env_out" \
        && grep -Fq 'Missing user home: user|1000|/home/user|' <<<"$env_out" \
        && grep -Fq 'Missing home forensic verdict: ' <<<"$env_out" \
        || { echo 'FAIL: the environment section does not emit the F6 census + verdict lines' >&2; exit 1; }

    # The capability gate: available on readable passwd without a fstab /home
    # entry; accounts-no-passwd when the passwd is gone; the named
    # accounts-home-unresolvable refusal when the fstab-referenced /home is
    # not mounted (the round-4 layout-class honesty).
    accounts_unavailable_reason \
        || { echo 'FAIL: F6 accounts capability refused a readable passwd with no /home fstab entry' >&2; exit 1; }
    mv "$f6_census_root/etc/passwd" "$f6_census_root/etc/passwd.hidden"
    reason_out="$(accounts_unavailable_reason || true)"
    [[ "$reason_out" == "reason:accounts-no-passwd" ]] \
        || { echo 'FAIL: F6 accounts capability did not name accounts-no-passwd' >&2; exit 1; }
    mv "$f6_census_root/etc/passwd.hidden" "$f6_census_root/etc/passwd"
    printf 'UUID=fixture /home ext4 defaults 0 0\n' > "$f6_census_root/etc/fstab"
    mountpoint() { return 1; }
    reason_out="$(accounts_unavailable_reason || true)"
    [[ "$reason_out" == "reason:accounts-home-unresolvable" ]] \
        || { echo 'FAIL: F6 accounts capability did not name accounts-home-unresolvable for an unmounted fstab /home' >&2
             printf '%s\n' "$reason_out" >&2; exit 1; }
    rm -f -- "$f6_census_root/etc/fstab"
) || exit 1

# ---------------------------------------------------------------------------
# F6 chunk B (plan-missing-home-repair §7, fixture extensions 3-5): the
# re-create + backup-recovery walk-through — the REAL accounts_interactive_menu
# body driven through a scripted PROMPT/MENU answer transport (the round-5
# behavioral rule: the flag-on vs flag-off shapes, never a grep-only
# assertion).  The helper's own pre-apply change evidence, the scoped-regen
# markers, the decline/abort no-invalidation shapes and the both-layout
# write path are asserted from the captured transcripts.
# ---------------------------------------------------------------------------
f6b_root="$(mktemp -d "${TMPDIR:-/tmp}/f6b-walk.XXXXXX")"
f6b_top="$(mktemp -d "${TMPDIR:-/tmp}/f6b-top.XXXXXX")"
# The chown transport capture: the apply records its intended ownership here
# (one line per invocation).  It lives OUTSIDE $f6b_root so the re-created
# fixture tree stays clean and the backup-store byte-identity check (3c)
# never sees it; f6b_setup_root truncates it per scenario.
f6b_chown_log="${f6b_root}.chown.log"
cleanup_f6b()
{
    rm -rf -- "$f6b_root" "$f6b_top"
    rm -f -- "$f6b_chown_log"
}
trap 'cleanup_f6_census; cleanup_f6_verdict; cleanup_f6b' EXIT
f6b_setup_root()
{
    local variant="$1"   # plain | with-skel
    rm -rf -- "$f6b_root"
    mkdir -p "$f6b_root/etc" "$f6b_root/home" "$f6b_root/var/log"
    : > "$f6b_chown_log"
    [[ "$variant" == with-skel ]] && {
        mkdir -p "$f6b_root/etc/skel"
        printf 'skel bashrc\n' > "$f6b_root/etc/skel/.bashrc"
        chmod 0644 "$f6b_root/etc/skel/.bashrc"
    }
    cat > "$f6b_root/etc/passwd" <<'PASSWD'
root:x:0:0:root:/root:/bin/bash
user:x:1000:1000:user:/home/user:/bin/bash
PASSWD
    printf 'user:x:1000:\n' > "$f6b_root/etc/group"
}
f6b_answers=()
f6b_prompt_log="$f6b_root/prompts.log"
f6b_answers_feed()
{
    f6b_answers=()
    local a
    for a in "$@"; do
        f6b_answers+=("$a")
    done
}
# The transport stand-in (the prompt channel is the broker's business — the
# walk-through body under test is the menu derivation, the CONFIRM handling
# and the apply).
helper_menu_prompt()
{
    printf 'PROMPT(%s):\n%s\n' "${3:-PROMPT}" "$1" >> "$f6b_prompt_log"
    if ((${#f6b_answers[@]} == 0)); then
        HELPER_MENU_ANSWER=""
        return 1
    fi
    HELPER_MENU_ANSWER="${f6b_answers[0]}"
    f6b_answers=("${f6b_answers[@]:1}")
    [[ -n "$HELPER_MENU_ANSWER" ]]
}
shell_interactive_enabled() { return 0; }
f6b_prologue()
{
    local fstype="${1:-ext4}"
    RUNNING_HOST_MODE=0
    TARGET_ROOT="$f6b_root"
    ROOT_DEVICE=/dev/fixture-disk
    ROOT_CANONICAL=/dev/fixture-disk
    TARGET_PRETTY="Fixture OS"
    TARGET_DISK=/dev/fixture-disk
    TARGET_SUBVOL="@"
    SESSION_DIR="$f6b_root/session"
    mkdir -p "$SESSION_DIR"
    F6B_FSTYPE="$fstype"
    lsblk() { printf '%s\n' "$F6B_FSTYPE"; }
    mountpoint() { return 0; }
    # The ownership transport stand-in: the abuild builder (uid 1001) cannot
    # execute the real chown(2) to the passwd-derived uid (EPERM), so the
    # walk-through captures the intended invocation instead of the syscall.
    # The fixture asserts the captured VALUES below (the stub, never the
    # check, absorbs the unprivileged-runner limitation).
    chown()
    {
        printf '%s\n' "$*" >> "$f6b_chown_log"
        return 0
    }
    snapshot_resolve_home_scope()
    {
        SNAPSHOT_HOME_NAME="@home"
        SNAPSHOT_HOME_STATE="ok"
        return 0
    }
    btrfs()
    {
        case "${1:-}" in
            subvolume)
                case "${2:-}" in
                    list) printf 'ID 256 gen 1 top level 5 path @\nID 257 gen 1 top level 5 path @home\n' ;;
                    show) printf 'Creation time:\t\t2026-12-01 12:00:00 +0100\n' ;;
                esac
                ;;
        esac
    }
}
f6b_baseline()
{
    # The scenario-scoped overrides (F6B_BASELINE_FSTYPE /
    # F6B_BASELINE_SNAP_TOP) let the no-bb-evidence wording pin run the
    # baseline against the btrfs scope with the snapshot top mounted;
    # every other scenario keeps the plain ext4 default.
    (   f6b_prologue "${F6B_BASELINE_FSTYPE:-ext4}"
        SNAPSHOT_TOP="${F6B_BASELINE_SNAP_TOP:-}"
        SNAPSHOT_HOME_NAME=""
        accounts_missing_home_census | base64 | tr -d '\n'
    )
}
f6b_run_walkthrough()
{
    (   f6b_prologue "${1:-ext4}"
        trap - EXIT INT TERM HUP
        ENVIRONMENT_BASELINE_B64="$(f6b_baseline)"
        accounts_interactive_menu
    )
}

# (3a) The re-create apply: skel copy + numeric ownership + the top-level
# 0750 mode; the pre-apply force line, the terminal changed verdict, the
# scoped-regen markers and the all-repaired re-derivation.
f6b_setup_root with-skel
f6b_answers_feed 1 y
f6b_walk_out="$(f6b_run_walkthrough || true)"
grep -Fq 'Repair change status accounts: changed' <<<"$f6b_walk_out" \
    || { echo 'FAIL: F6 re-create did not report the changed verdict' >&2; printf '%s\n' "$f6b_walk_out" >&2; exit 1; }
[[ "$(grep -c 'Repair change status accounts: changed' <<<"$f6b_walk_out")" -ge 2 ]] \
    || { echo 'FAIL: F6 re-create lost the pre-apply + terminal change evidence pair' >&2; exit 1; }
grep -Fq 'msg:scoped-regen-begin' <<<"$f6b_walk_out" \
    && grep -Fq 'msg:scoped-regen-end' <<<"$f6b_walk_out" \
    || { echo 'FAIL: F6 re-create did not re-emit the scoped environment/usage block at the marker' >&2; exit 1; }
grep -Fq 'msg:accounts-recreated' <<<"$f6b_walk_out" \
    || { echo 'FAIL: F6 re-create outcome line missing' >&2; exit 1; }
[[ -f "$f6b_root/home/user/.bashrc" && "$(cat "$f6b_root/home/user/.bashrc")" == 'skel bashrc' ]] \
    || { echo 'FAIL: F6 re-create did not copy the skel content' >&2; exit 1; }
[[ "$(stat -c '%a' "$f6b_root/home/user")" == 750 ]] \
    || { echo 'FAIL: F6 re-create top-level home mode is not 0750' >&2; exit 1; }
# The ownership VALUES are pinned from the chown transport capture: the
# recursive call must pass the passwd-derived numeric uid:gid exactly to the
# re-created home tree (the directory AND the copied skel files — one
# recursive chown covers both).
grep -Fqx -- "-R 1000:1000 $f6b_root/home/user" "$f6b_chown_log" \
    || { echo 'FAIL: F6 re-create did not pass the numeric uid:gid ownership' >&2; cat "$f6b_chown_log" >&2; exit 1; }
# The CONFIRM Source line (the plain wording): the skel-present shape names
# the skeleton template plainly — the modes/ownership correction is implied
# by the action, never spelled out in the CONFIRM.
grep -Fq 'Source: the skeleton template (a fresh, empty home directory)' "$f6b_prompt_log" \
    || { echo 'FAIL: F6 re-create CONFIRM Source line is not the plain template wording' >&2; cat "$f6b_prompt_log" >&2; exit 1; }

# (3b) The skel-missing honest state: the CONFIRM names the empty creation,
# the home is still created empty with 0750 (the .Xauthority/pam fix).
f6b_setup_root plain
f6b_answers_feed 1 y
f6b_walk_out="$(f6b_run_walkthrough || true)"
grep -Fq 'no /etc/skel template was found in the scope' "$f6b_prompt_log" \
    || { echo 'FAIL: F6 skel-missing CONFIRM does not name the empty creation' >&2; cat "$f6b_prompt_log" >&2; exit 1; }
grep -Fq 'msg:accounts-skel-missing' <<<"$f6b_walk_out" \
    || { echo 'FAIL: F6 skel-missing outcome line missing' >&2; exit 1; }
[[ -d "$f6b_root/home/user" && "$(stat -c '%a' "$f6b_root/home/user")" == 750 ]] \
    || { echo 'FAIL: F6 skel-missing re-create did not create the empty 0750 home' >&2; exit 1; }

# (3c) The backup-restore: a directory-level copy from a fixture home-store
# snapshot; the source tree and the sibling /home content stay untouched.
# The walk-through needs the Btrfs top level (the walk-through's own ro mount
# of the fixture top via the session-dir path) so the backup sources resolve.
f6b_setup_root with-skel
mkdir -p "$f6b_top/@home/.snapshots/7/snapshot/user" \
         "$f6b_top/@home/.snapshots/7/snapshot/example"
printf 'backup content\n' > "$f6b_top/@home/.snapshots/7/snapshot/user/.bashrc"
chmod 0640 "$f6b_top/@home/.snapshots/7/snapshot/user/.bashrc"
mkdir -p "$f6b_root/home/example"
printf 'keep me\n' > "$f6b_root/home/example/sibling.txt"
rm -rf -- "$f6b_root/session"
mkdir -p "$f6b_root/session"
ln -s "$f6b_top" "$f6b_root/session/snapshot-top"
# The clean session history (one benign block) + the baseline riding the
# btrfs scope with the snapshot top mounted: every read rung clean -> the
# no-bb-evidence verdict -> the backup CONFIRM renders the plain safety
# line (the wording pins below).
printf '%s\n' '===== Boot Bitch session 2026-12-03T09:00:00+01:00 =====' '[09:00:01] msg:fixbroken-stage|status:ok' \
    > "$f6b_root/var/log/boot-bitch-session.log"
F6B_BASELINE_FSTYPE=btrfs
F6B_BASELINE_SNAP_TOP="$f6b_root/session/snapshot-top"
f6b_src_before="$(find "$f6b_top" -type f -printf '%P %s\n' | LC_ALL=C sort)"
f6b_answers_feed 1 y
f6b_walk_out="$(f6b_run_walkthrough btrfs || true)"
grep -Fq 'msg:accounts-recovered-from-backup' <<<"$f6b_walk_out" \
    || { echo 'FAIL: F6 backup restore outcome line missing' >&2; printf '%s\n' "$f6b_walk_out" >&2; exit 1; }
[[ -f "$f6b_root/home/user/.bashrc" && "$(cat "$f6b_root/home/user/.bashrc")" == 'backup content' ]] \
    || { echo 'FAIL: F6 backup restore did not copy the source tree' >&2; exit 1; }
# The corrected-ownership VALUE is pinned from the chown transport capture
# (the recursive call must pass the passwd-derived numeric uid:gid to the
# restored home tree).
grep -Fqx -- "-R 1000:1000 $f6b_root/home/user" "$f6b_chown_log" \
    || { echo 'FAIL: F6 backup restore did not pass the corrected numeric ownership' >&2; cat "$f6b_chown_log" >&2; exit 1; }
[[ -f "$f6b_root/home/example/sibling.txt" && "$(cat "$f6b_root/home/example/sibling.txt")" == 'keep me' ]] \
    || { echo 'FAIL: F6 backup restore touched a sibling /home entry' >&2; exit 1; }
f6b_src_after="$(find "$f6b_top" -type f -printf '%P %s\n' | LC_ALL=C sort)"
[[ "$f6b_src_before" == "$f6b_src_after" ]] \
    || { echo 'FAIL: F6 backup restore mutated the read-only source store' >&2; exit 1; }
# The backup CONFIRM wording (the plain safety line + the honest source
# naming): the no-bb-evidence verdict renders exactly the single safety
# line — no empty parens, no forensic sentence — and the Source line keeps
# naming the backup source with its creation date.
grep -Fq 'Safety check: nothing found to explain how this home was removed, and nothing indicates Boot Bitch removed it.' "$f6b_prompt_log" \
    || { echo 'FAIL: F6 backup CONFIRM does not render the plain safety line' >&2; cat "$f6b_prompt_log" >&2; exit 1; }
grep -Fq 'Source: home snapshot 7 (created 2026-12-01 12:00:00 +0100)' "$f6b_prompt_log" \
    || { echo 'FAIL: F6 backup CONFIRM Source line does not name the backup source' >&2; cat "$f6b_prompt_log" >&2; exit 1; }
unset F6B_BASELINE_FSTYPE F6B_BASELINE_SNAP_TOP

# (4) The both-layout write path (the round-4 §65 contract): the plain-root
# class writes the root's own /home directory (asserted above — the re-create
# landed in $TARGET_ROOT/home), and the @home class writes THROUGH the mounted
# subvolume path — the same $TARGET_ROOT/home target, never the snapshot-top
# tree.  The two assertions pin the write lands on the mounted layout only.
[[ -e "$f6b_top/@home/user" || -e "$f6b_top/user" ]] \
    && { echo 'FAIL: F6 write landed on the snapshot-top tree instead of the mounted layout' >&2; exit 1; }

# (5a) The route terminal: an implicated verdict's option 1 ends the session
# unchanged and hands off to the home rollback — no mutation, no regen.
f6b_setup_root with-skel
printf '%s\n' '===== Boot Bitch session 2026-12-03T10:00:00+01:00 =====' '[10:00:01] msg:snapshot-home-swapped|param:@home' \
    > "$f6b_root/var/log/boot-bitch-session.log"
f6b_answers_feed 1
f6b_walk_out="$(f6b_run_walkthrough || true)"
grep -Fq 'Repair change status accounts: unchanged|reason:routes-to-home-rollback' <<<"$f6b_walk_out" \
    || { echo 'FAIL: F6 route terminal missing' >&2; printf '%s\n' "$f6b_walk_out" >&2; exit 1; }
[[ ! -e "$f6b_root/home/user" ]] \
    || { echo 'FAIL: F6 route created a home (it must end unchanged)' >&2; exit 1; }
grep -Fq 'Restore /home from the Boot Bitch rollback (the home rollback)' "$f6b_prompt_log" \
    || { echo 'FAIL: F6 implicated menu does not lead with the rollback route' >&2; exit 1; }

# (5b) The decline + abort no-invalidation shapes: a declined CONFIRM
# re-prompts the menu (two MENU records in the prompt log) and the 0-abort
# emits the honest unchanged verdict (no changed, no regen markers — the
# no-change-invalidates-nothing rule).
f6b_setup_root with-skel
f6b_answers_feed 1 n 0
f6b_walk_out="$(f6b_run_walkthrough ext4 || true)"
grep -Fq 'CONFIRM RE-CREATE MISSING HOME' "$f6b_prompt_log" \
    || { echo 'FAIL: F6 decline shape never reached the CONFIRM' >&2; cat "$f6b_prompt_log" >&2; exit 1; }
[[ "$(grep -c 'PROMPT(MENU):' "$f6b_prompt_log")" -ge 2 ]] \
    || { echo 'FAIL: F6 decline did not re-prompt the menu' >&2; cat "$f6b_prompt_log" >&2; exit 1; }
grep -Fq 'Repair change status accounts: unchanged|reason:accounts-aborted' <<<"$f6b_walk_out" \
    || { echo 'FAIL: F6 abort terminal verdict missing' >&2; printf '%s\n' "$f6b_walk_out" >&2; exit 1; }
if grep -Fq 'Repair change status accounts: changed' <<<"$f6b_walk_out"; then
    echo 'FAIL: F6 decline/abort session reported a change' >&2
    exit 1
fi
if grep -Fq 'msg:scoped-regen-begin' <<<"$f6b_walk_out"; then
    echo 'FAIL: F6 decline/abort session regenerated the scoped set (nothing changed)' >&2
    exit 1
fi
[[ ! -e "$f6b_root/home/user" ]] \
    || { echo 'FAIL: F6 declined session created a home' >&2; exit 1; }

# (5c) The failed mid-apply mutation still carries the pre-apply change
# evidence (the round-194/195 rule): a copy that fails after the force line
# leaves the changed status in the transcript for the GUI's scoped failure
# invalidation.
f6b_setup_root with-skel
chmod 0555 "$f6b_root/home"
f6b_answers_feed 1 y
f6b_walk_out="$(f6b_run_walkthrough || true)"
chmod 0755 "$f6b_root/home"
grep -Fq 'Repair change status accounts: changed' <<<"$f6b_walk_out" \
    || { echo 'FAIL: F6 failed mid-apply lost the pre-apply change evidence' >&2; printf '%s\n' "$f6b_walk_out" >&2; exit 1; }

# ---------------------------------------------------------------------------
# D10 (the home Enable, target scope) + D7 (the home cancel, target scope) +
# the F6 sibling-store content-recovery wiring (the 2026-12-05 round).  The
# store-location ruling: the enable creates the top-level SIBLING store
# (<home>-snapshots, OUTSIDE /home) so the home snapshots SURVIVE a home
# deletion — the F6 backup-source resolution lists them as the backup-first
# source while the HOME SUBVOLUME IS ABSENT (the deletion-then-recover
# string the user asked for).
# ---------------------------------------------------------------------------
d10_top_root=""
cleanup_d10() { [[ -n "$d10_top_root" ]] && rm -rf -- "$d10_top_root"; }
trap 'cleanup_f6_census; cleanup_f6_verdict; cleanup_f6b; cleanup_d10' EXIT
d10_top_root="$(mktemp -d)"
d10_root="$d10_top_root/root"
d10_top="$d10_top_root/top"
d10_home_store_rel="home/.snapshots"

# The shared target-scope stub environment for the enable/cancel verbs (the
# chroot transport is the F6 prologue pattern: run_selected_chroot dispatches
# the mocked snapper; the mount family logs to the sandbox command log).
d10_env()
{
    reset_helper_state
    trap - EXIT INT TERM HUP
    RUNNING_HOST_MODE=0
    TARGET_DISK=/dev/fixture-disk
    ROOT_DEVICE=/dev/fixture-disk
    ROOT_CANONICAL=/dev/fixture-disk
    TARGET_ROOT="$d10_root"
    SESSION_DIR="$d10_top_root/session"
    mkdir -p "$SESSION_DIR"
    SESSION_LOG="$SESSION_DIR/session.log"
    : > "$SESSION_LOG"
    STATE_ROOT="$d10_top_root/state"
    MOUNTS=()
    TARGET_DATA_MOUNTS=()
    TARGET_PACKAGE_MANAGERS=()
    lsblk() { printf '%s\n' "${D10_FSTYPE:-btrfs}"; }
    mountpoint() { return 1; }
    pgrep() { return 1; }
    # The no-channel shape: the CLI verb is itself the explicit intent (the
    # round-134 no-channel rule — the read-only preflights stay the gate).
    shell_interactive_ready() { return 1; }
    prepare_target() { :; }
    profile_target_backends() { :; }
    promote_target_rw() { :; }
    prepare_host_command_guard() { :; }
    snapshot_detect_target_root_name() { SNAPSHOT_ROOT_NAME="@"; return 0; }
    mount_snapshot_top() { SNAPSHOT_TOP="$d10_top"; mkdir -p "$SNAPSHOT_TOP"; }
    snapshot_home_name_from_fstab() { [[ -n "${D10_HOME_FSTAB:-}" ]] && printf '%s\n' "$D10_HOME_FSTAB"; return "${D10_HOME_FSTAB_RC:-1}"; }
    home_scope_fstab() { [[ -n "${D10_SCOPE_FSTAB:-}" ]] && printf '%s\n' "$D10_SCOPE_FSTAB"; return "${D10_SCOPE_FSTAB_RC:-1}"; }
    home_enable_fstab_file() { printf '%s\n' "$d10_root/etc/fstab"; }
    home_enable_config_file() { printf '%s\n' "$d10_root/etc/snapper/configs/home"; }
    home_enable_store_mount_path() { printf '%s\n' "$d10_root/$d10_home_store_rel"; }
    home_snapshot_snapper_config_ok() {
        if [[ -n "${D10_HOME_CONFIG_RC:-}" && "$D10_HOME_CONFIG_RC" != 0 ]]; then
            [[ -f "$d10_root/etc/snapper/configs/home" ]] && return 0
            return 1
        fi
        return 0
    }
    snapshot_home_fstab_subvol() { [[ -n "${D10_FSTAB_SUBVOL:-}" ]] && printf '%s\n' "$D10_FSTAB_SUBVOL"; return "${D10_FSTAB_SUBVOL_RC:-1}"; }
    snapshot_enable_missing_packages() { printf '%s' "${D10_MISSING:-}"; }
    guarded_install_one_package() { return 0; }
    target_has_executable() { return 0; }
    mount_recorded() { printf 'mount-recorded %s\n' "$*" >> "$d10_top_root/commands.log"; return 0; }
    mount() { printf 'mount %s\n' "$*" >> "$d10_top_root/commands.log"; return 0; }
    umount() { printf 'umount %s\n' "$*" >> "$d10_top_root/commands.log"; return 0; }
    run_selected_chroot() { shift 4; snapper "$@"; }
    # Round 230 (F2b): the chrooted snapper create runs through the
    # mount-info-isolated runner — the fixture pins it to the same mocked
    # snapper transport (the real runner needs a root mount namespace the
    # unprivileged harness cannot build; its pivot/unshare seam is driven
    # behaviorally in test-host-snapshot-contract.sh section 2k-6).
    run_chroot_snapper_isolated() { shift 4; snapper "$@"; }
    snapper() {
        if [[ "${*}" == *"-c home create-config"* ]]; then
            local cfg="$d10_root/etc/snapper/configs/home"
            mkdir -p "$(dirname -- "$cfg")" "$d10_root/$d10_home_store_rel"
            {
                printf 'SUBVOLUME="/home"\n'
                printf 'FSTYPE="btrfs"\n'
            } > "$cfg"
            printf 'UUID=test  %s  btrfs  subvol=@home/.snapshots  0  0\n' "/home"/.snapshots >> "$d10_root/etc/fstab"
            return "${D10_CREATE_CONFIG_RC:-0}"
        fi
        if [[ "${*}" == *"-c home create"* ]]; then
            local store="$d10_root/$d10_home_store_rel"
            [[ -d "$d10_top/@home-snapshots" ]] && store="$d10_top/@home-snapshots"
            local max=0 next
            mkdir -p "$store"
            max="$(find "$store" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' 2>/dev/null | grep -E '^[0-9]+$' | sort -n | tail -n1 || true)"
            [[ -z "$max" ]] && max=0
            next=$((max + 1))
            mkdir -p "$store/$next/snapshot"
            {
                printf '%s\n' '<?xml version="1.0"?>'
                printf '%s\n' '<snapshot>'
                printf '%s\n' '  <type>single</type>'
                printf '%s\n' '</snapshot>'
            } > "$store/$next/info.xml"
            return "${D10_SNAPPER_CREATE_RC:-0}"
        fi
        return 0
    }
    btrfs() {
        case "${1:-}" in
            subvolume)
                case "${2:-}" in
                    show) [[ -d "${3:-}" ]] || return 1
                        printf '        Creation time: 2026-09-20 12:00:00 +0000\n' ;;
                    list) : ;;
                    create) shift 2; mkdir -p -- "${1:-}" ;;
                    delete) rm -rf -- "${3:-}" ;;
                esac
                ;;
            inspect-internal) printf '256\n' ;;
            property) printf 'ro=false\n' ;;
        esac
        return 0
    }
}
# The fixture dispatch evaluates the caller's compound command string
# (env-prefixed function calls); arrays cannot carry that shell syntax.
# shellcheck disable=SC2294
d10_run() { ( d10_env; eval "$@" ); }
build_d10_enable_fixture() {
    rm -rf -- "$d10_root" "$d10_top" "$d10_top_root/commands.log" "$d10_top_root/state"
    mkdir -p "$d10_root/etc" "$d10_root/home" "$d10_top/@/etc" "$d10_top/@home"
    printf '/dev/test-root / btrfs subvol=@ 0 1\n/dev/test-root /home btrfs subvol=@home 0 0\n' > "$d10_root/etc/fstab"
}

# D10-1: the target home ENABLE happy path — the chroot snapper create-config
# + the sibling-store relocation + the fstab rewrite + the first snapshot.
build_d10_enable_fixture
d10_enable="$(d10_run 'D10_HOME_FSTAB=@home; D10_HOME_CONFIG_RC=1; enable_home_snapshot_config')"
grep -Fq 'Repair change status enable-home-snapshot-config: changed' <<<"$d10_enable" \
    || { echo 'FAIL: the target home enable did not report changed' >&2; printf '%s\n' "$d10_enable" >&2; exit 1; }
grep -Fq 'SUBVOLUME="/home"' "$d10_root/etc/snapper/configs/home" \
    || { echo 'FAIL: the target home enable did not write the home config' >&2; exit 1; }
[[ -f "$d10_top/@home-snapshots/1/info.xml" && -d "$d10_top/@home-snapshots/1/snapshot" ]] \
    || { echo 'FAIL: the target home enable did not create the sibling store with the first snapshot' >&2; exit 1; }
[[ ! -e "$d10_root/$d10_home_store_rel"/1 ]] \
    || { echo 'FAIL: the target home enable left the nested store populated' >&2; exit 1; }
grep -Fq 'subvol=@home-snapshots' "$d10_root/etc/fstab" \
    || { echo 'FAIL: the target home enable fstab entry does not name the sibling store' >&2; exit 1; }
if grep -Fq 'subvol=@home/.snapshots' "$d10_root/etc/fstab"; then
    echo 'FAIL: the target home enable left the nested-store fstab name' >&2
    exit 1
fi
grep -Fq 'subvol=@home-snapshots' "$d10_top_root/commands.log" \
    || { echo 'FAIL: the target home enable did not mount the sibling store' >&2; exit 1; }

# D10-2: the target refusal (the ext4-/home class) + the store-creation
# revert contract (the no-silent-partial bar).
build_d10_enable_fixture
printf '/dev/test-root /home ext4 defaults 0 0\n' > "$d10_root/etc/fstab-ext4"
if d10_refuse="$(d10_run "D10_HOME_FSTAB_RC=1; D10_SCOPE_FSTAB=\"$d10_root/etc/fstab-ext4\"; enable_home_snapshot_config" 2>&1)"; then
    echo 'FAIL: the target home enable on an ext4 /home was accepted' >&2
    exit 1
fi
grep -Fq 'reason:home-not-btrfs' <<<"$d10_refuse" \
    || { echo 'FAIL: the target ext4-/home enable refusal reason is missing' >&2; printf '%s\n' "$d10_refuse" >&2; exit 1; }
build_d10_enable_fixture
cp -- "$d10_root/etc/fstab" "$d10_top_root/fstab.before"
d10_revert="$(d10_run '
    D10_HOME_FSTAB=@home
    D10_HOME_CONFIG_RC=1
    btrfs() {
        case "${2:-}" in
            show) [[ -d "${3:-}" ]] || return 1 ;;
            create) return 1 ;;
            delete) rm -rf -- "${3:-}" ;;
        esac
        return 0
    }
    enable_home_snapshot_config
' 2>&1 || true)"
grep -Fq 'Creating the home snapshot store @home-snapshots failed' <<<"$d10_revert" \
    || { echo 'FAIL: the target store-creation failure was not reported' >&2; printf '%s\n' "$d10_revert" >&2; exit 1; }
diff -q "$d10_top_root/fstab.before" "$d10_root/etc/fstab" >/dev/null \
    || { echo 'FAIL: the target store-creation failure did not restore the fstab' >&2; exit 1; }
[[ ! -e "$d10_root/etc/snapper/configs/home" ]] \
    || { echo 'FAIL: the target store-creation failure left the created config behind' >&2; exit 1; }

# D7-1: the target home CANCEL un-stage — the staged preserved home undo →
# the preserved-home restore through the REAL restore body, the tombstone,
# the record clear and the reboot-required clear.
build_d10_cancel_fixture() {
    build_d10_enable_fixture
    rm -rf -- "$d10_top/@home"
    mkdir -p "$d10_top/@home/.snapshots/7/snapshot" \
        "$d10_top/@home-rollback-before-20260920-120000" \
        "$d10_root/etc/snapper/configs"
    printf 'STAGED\n' > "$d10_top/@home/staged-marker"
    printf 'PRESERVED\n' > "$d10_top/@home-rollback-before-20260920-120000/preserved-marker"
    printf 'SUBVOLUME="/home"\nFSTYPE="btrfs"\n' > "$d10_root/etc/snapper/configs/home"
    mkdir -p "$d10_top_root/state"
    printf '2\n' > "$d10_top_root/state/staged-rollback-source._dev_fixture-disk.home"
}
d10_cancel_env()
{
    d10_env
    snapshot_resolve_home_scope() { SNAPSHOT_HOME_NAME="@home"; SNAPSHOT_HOME_STATE="ok"; return 0; }
}
# Same rationale as d10_run.
# shellcheck disable=SC2294
d10_cancel_run() { ( d10_cancel_env; eval "$@" ); }
build_d10_cancel_fixture
d10_cancel="$(d10_cancel_run 'D10_FSTAB_SUBVOL=@home; run_snapshots cancel --scope home')"
grep -Fq 'HOME_ROLLBACK_CANCEL_RESULT=SUCCESS' <<<"$d10_cancel" \
    || { echo 'FAIL: the target home cancel did not succeed' >&2; printf '%s\n' "$d10_cancel" >&2; exit 1; }
grep -Fq 'Repair change status snapshot-rollback-home: changed' <<<"$d10_cancel" \
    || { echo 'FAIL: the target home cancel lacks the pre-apply change evidence' >&2; printf '%s\n' "$d10_cancel" >&2; exit 1; }
[[ "$(cat "$d10_top/@home/preserved-marker" 2>/dev/null || true)" == "PRESERVED" ]] \
    || { echo 'FAIL: the target home cancel did not restore the preserved home' >&2; exit 1; }
if find "$d10_top" -maxdepth 1 -type d -name '@home-rollback-failed-*' | grep -q .; then
    d10_tomb="$(find "$d10_top" -maxdepth 1 -type d -name '@home-rollback-failed-*' | head -n1)"
    [[ "$(cat "$d10_tomb/staged-marker" 2>/dev/null || true)" == "STAGED" ]] \
        || { echo 'FAIL: the target home cancel tombstone does not carry the staged home' >&2; exit 1; }
else
    echo 'FAIL: the target home cancel did not tombstone the staged home' >&2
    exit 1
fi
[[ ! -e "$d10_top_root/state/staged-rollback-source._dev_fixture-disk.home" ]] \
    || { echo 'FAIL: the target home cancel did not clear the staged home source record' >&2; exit 1; }
grep -Fq 'Repair reboot required clear: home-rollback' <<<"$d10_cancel" \
    || { echo 'FAIL: the target home cancel lacks the reboot-required clear' >&2; exit 1; }

# D7-2: the honest ALREADY_UNSTAGED + NOT_STAGED shapes.
build_d10_cancel_fixture
rm -rf -- "$d10_top/@home-rollback-before-20260920-120000"
d10_cancel_already="$(d10_cancel_run 'D10_FSTAB_SUBVOL=@home; run_snapshots cancel --scope home 2')"
grep -Fq 'HOME_ROLLBACK_CANCEL_RESULT=ALREADY_UNSTAGED' <<<"$d10_cancel_already" \
    || { echo 'FAIL: the already-unstaged target home cancel was not reported' >&2; printf '%s\n' "$d10_cancel_already" >&2; exit 1; }
[[ "$(cat "$d10_top/@home/staged-marker" 2>/dev/null || true)" == "STAGED" ]] \
    || { echo 'FAIL: the already-unstaged target home cancel mutated the home' >&2; exit 1; }
build_d10_cancel_fixture
rm -rf -- "$d10_top/@home-rollback-before-20260920-120000" "$d10_top_root/state/staged-rollback-source._dev_fixture-disk.home"
d10_cancel_notstaged="$(d10_cancel_run 'D10_FSTAB_SUBVOL=@home; run_snapshots cancel --scope home')"
grep -Fq 'HOME_ROLLBACK_CANCEL_RESULT=NOT_STAGED' <<<"$d10_cancel_notstaged" \
    || { echo 'FAIL: the not-staged target home cancel was not reported honestly' >&2; printf '%s\n' "$d10_cancel_notstaged" >&2; exit 1; }

# D10-3 (the F6 content-recovery wiring): the rung-3 backup-existence facts
# list the SIBLING store's snapshots while the HOME SUBVOLUME IS ABSENT
# (the deletion-then-recover model — the store survives the home).
d10_verdict_root="$d10_top_root/verdict-root"
d10_verdict_top="$d10_top_root/verdict-top"
mkdir -p "$d10_verdict_root/etc" "$d10_verdict_root/home" "$d10_verdict_root/var/log" \
    "$d10_verdict_top/@home-snapshots/9/snapshot/user"
cat > "$d10_verdict_root/etc/passwd" <<'PASSWD'
root:x:0:0:root:/root:/bin/bash
user:x:1000:1000:user:/home/user:/bin/bash
PASSWD
d10_verdict_out="$(
    (
        reset_helper_state
        trap - EXIT INT TERM HUP
        RUNNING_HOST_MODE=0
        TARGET_ROOT="$d10_verdict_root"
        ROOT_CANONICAL=/dev/fixture-disk
        SNAPSHOT_TOP="$d10_verdict_top"
        SNAPSHOT_HOME_NAME="@home"
        lsblk() { printf 'btrfs\n'; }
        mountpoint() { return 0; }
        btrfs()
        {
            case "${1:-}" in
                subvolume)
                    case "${2:-}" in
                        list) printf 'ID 256 gen 1 top level 5 path @\nID 257 gen 1 top level 5 path @home-snapshots\n' ;;
                        show) printf 'Creation time:\t\t2026-01-01 00:00:00 +0100\n' ;;
                    esac
                    ;;
            esac
        }
        accounts_missing_home_census
    )
)"
d10_missing_line="$(grep -E '^Missing user home: ' <<<"$d10_verdict_out" | head -n1)"
d10_verdict_line="$(grep -E '^Missing home forensic verdict: ' <<<"$d10_verdict_out" | head -n1)"
d10_detail="$(cut -d'|' -f2 <<<"$d10_verdict_line" | base64 -d 2>/dev/null || true)"
grep -Fq 'Backup sources: home snapshot 9' <<<"$d10_detail" \
    || { echo 'FAIL: the F6 rung-3 sibling-store backup facts did not list the surviving home snapshot' >&2; printf '%s\n' "$d10_detail" >&2; exit 1; }

# D10-4 (the F6 walk-through): the backup-first recovery restores the
# content from the SIBLING store while the home subvolume is absent.
f6b_setup_root with-skel
rm -rf -- "$f6b_top"
mkdir -p "$f6b_top/@home-snapshots/9/snapshot/user"
printf 'backup content\n' > "$f6b_top/@home-snapshots/9/snapshot/user/.bashrc"
rm -rf -- "$f6b_root/session"
mkdir -p "$f6b_root/session"
ln -s "$f6b_top" "$f6b_root/session/snapshot-top"
printf '%s\n' '===== Boot Bitch session 2026-12-03T09:00:00+01:00 =====' '[09:00:01] msg:fixbroken-stage|status:ok' \
    > "$f6b_root/var/log/boot-bitch-session.log"
F6B_BASELINE_FSTYPE=btrfs
F6B_BASELINE_SNAP_TOP="$f6b_root/session/snapshot-top"
f6b_answers_feed 1 y
f6b_walk_out="$(f6b_run_walkthrough btrfs || true)"
grep -Fq 'msg:accounts-recovered-from-backup' <<<"$f6b_walk_out" \
    || { echo 'FAIL: F6 sibling-store backup restore outcome line missing' >&2; printf '%s\n' "$f6b_walk_out" >&2; exit 1; }
[[ -f "$f6b_root/home/user/.bashrc" && "$(cat "$f6b_root/home/user/.bashrc")" == 'backup content' ]] \
    || { echo 'FAIL: F6 sibling-store backup restore did not recover the content from the surviving store' >&2; exit 1; }
grep -Fq 'Source: home snapshot 9 (created' "$f6b_prompt_log" \
    || { echo 'FAIL: F6 sibling-store CONFIRM does not name the surviving home-store snapshot' >&2; cat "$f6b_prompt_log" >&2; exit 1; }
unset F6B_BASELINE_FSTYPE F6B_BASELINE_SNAP_TOP

echo "PASS: chroot shell helper contract is wired and ordinary commands are accepted."
