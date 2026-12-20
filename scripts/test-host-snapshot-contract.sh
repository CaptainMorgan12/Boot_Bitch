#!/usr/bin/env bash
# Running-host Btrfs snapshot rollback helper contract.
#
# Static wiring plus a behavioural harness that sources the helper without main
# and replaces only mount/topology plumbing, the Snapper config probe and the
# boot-stack reconciler.  No real block device, mount, subvolume or reboot is
# ever touched.
# shellcheck disable=SC1090,SC2034
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
HELPER="$ROOT_DIR/scripts/boot-bitch-helper.sh"

[[ -x "$HELPER" ]] || { echo "FAIL: helper is not executable" >&2; exit 1; }
bash -n "$HELPER"

# ---------------------------------------------------------------------------
# Static wiring contracts
# ---------------------------------------------------------------------------
grep -q '^  \$PROGRAM_NAME host-snapshots' "$HELPER" \
    || { echo 'FAIL: usage is missing host-snapshots' >&2; exit 1; }
grep -q '^  \$PROGRAM_NAME host-reboot' "$HELPER" \
    || { echo 'FAIL: usage is missing host-reboot' >&2; exit 1; }
grep -q 'host-fs-repair|host-snapshots|host-reboot' "$HELPER" \
    || { echo 'FAIL: the broker host allowlist is missing host-snapshots/host-reboot' >&2; exit 1; }
grep -q '^        host-snapshots)' "$HELPER" \
    || { echo 'FAIL: main() has no host-snapshots dispatch' >&2; exit 1; }
grep -q '^        host-reboot)' "$HELPER" \
    || { echo 'FAIL: main() has no host-reboot dispatch' >&2; exit 1; }
grep -q '^run_host_snapshots()' "$HELPER"
grep -q '^run_host_reboot()' "$HELPER"
grep -q '^host_snapshot_rollback_plan()' "$HELPER"
grep -q '^host_rollback_snapshot()' "$HELPER"
grep -q '^host_snapshot_restore_preserved_root()' "$HELPER"
grep -q '^host_snapshot_nested_snapshots_child()' "$HELPER"
grep -q '^host_snapshot_other_nested_children()' "$HELPER"
grep -q '^host_snapshot_resolve_target()' "$HELPER"
grep -q '^host_snapshot_rollback_unavailable_reason()' "$HELPER"
grep -q '^host_reboot_unavailable_reason()' "$HELPER"
# F5 B1 (P3+P4, D9): the home action set + the scope-qualified capability
# lines must exist in the helper.
grep -q '^inspect_snapshot_home()' "$HELPER"
grep -q '^host_inspect_snapshot_home()' "$HELPER"
grep -q '^snapshot_find_home_path()' "$HELPER"
grep -q '^create_snapshot_target_home()' "$HELPER"
grep -q '^create_snapshot_host_home()' "$HELPER"
grep -q '^delete_snapshot_target_home()' "$HELPER"
grep -q '^delete_snapshot_host_home()' "$HELPER"
grep -q '^target_home_snapshot_rollback_unavailable_reason()' "$HELPER"
grep -q '^host_home_snapshot_rollback_unavailable_reason()' "$HELPER"
grep -Fq 'Home snapshot rollback: available' "$HELPER"
grep -Fq 'Home snapshot rollback: unavailable|%s' "$HELPER"
grep -Fq 'Host home snapshot rollback: available' "$HELPER"
grep -Fq 'Host home snapshot rollback: unavailable|%s' "$HELPER"
grep -Fq 'SNAPSHOT_CREATE_RESULT_HOME=SUCCESS' "$HELPER"
grep -Fq 'SNAPSHOT_CREATE_RESULT_HOME=DECLINED' "$HELPER"
grep -Fq 'result_marker="SNAPSHOT_DELETE_RESULT_HOME"' "$HELPER"
grep -Fq "snapper --no-dbus -c home create" "$HELPER"
grep -Fq 'snapper --no-dbus -c "$config" delete "$id"' "$HELPER"
# The root resolver must skip home rows (the same-id cross-store hazard).
snapshot_find_body="$(sed -n '/^snapshot_find_path()/,/^}/p' "$HELPER")"
grep -Fq '[[ "$scope" == "home" ]] && continue' <<<"$snapshot_find_body" \
    || { echo 'FAIL: snapshot_find_path does not skip home rows' >&2; exit 1; }
# F5 B2 (P5): the home rollback machinery + the D8 classification ladder +
# the pin/fstab gates must exist in the helper.
grep -q '^home_snapshot_rollback_plan_target()' "$HELPER"
grep -q '^host_home_snapshot_rollback_plan()' "$HELPER"
grep -q '^home_rollback_snapshot_target()' "$HELPER"
grep -q '^host_home_rollback_snapshot()' "$HELPER"
grep -q '^snapshot_restore_preserved_home()' "$HELPER"
grep -q '^host_snapshot_restore_preserved_home()' "$HELPER"
grep -q '^confirm_home_snapshot_rollback()' "$HELPER"
grep -q '^home_snapshot_subvolid_pinned()' "$HELPER"
grep -q '^snapshot_home_fstab_subvol()' "$HELPER"
grep -q '^snapshot_undo_name_belongs_to_home()' "$HELPER"
grep -q '^home_snapshot_rollback_plan_body()' "$HELPER"
grep -q '^home_fstab_entry_subvol_of_file()' "$HELPER"
grep -q '^home_fstab_entry_pins_subvolid_of_file()' "$HELPER"
grep -Fq 'HOME_ROLLBACK_RESULT=SUCCESS' "$HELPER"
grep -Fq 'HOME_ROLLBACK_RESULT=DECLINED' "$HELPER"
grep -Fq 'HOME_ROLLBACK_REBOOT_REQUIRED=1' "$HELPER"
grep -Fq 'repair_change_status_force snapshot-rollback-home changed' "$HELPER"
grep -Fq 'repair_reboot_required_emit home-rollback' "$HELPER"
grep -Fq 'the boot stack and the root subvolume are NOT touched' "$HELPER"
grep -Fq 'the root subvolume is NOT touched' "$HELPER"
grep -Fq 'Home rollback backup (undo point)' "$HELPER"
grep -Fq 'snapshot_staged_source_record "${ROOT_CANONICAL:-}" "$requested" home' "$HELPER"
# Round 232 (the stale-record lifecycle): the delete's staged guard resolves
# through the LIVE-state-aware resolver (the record alone never refuses).
grep -Fq 'snapshot_staged_source_resolve_live "$canonical" home' "$HELPER"
grep -Fq 'snapshot_staged_source_resolve_live "$canonical")' "$HELPER"

# Round 230 (the create auto-enable + the store-state single truth): the
# shared cores, the store-state probes and the diagnostic evidence lines
# must exist in the helper.
grep -q '^snapshot_root_store_state()' "$HELPER"
grep -q '^snapshot_home_store_state()' "$HELPER"
grep -q '^snapshot_config_mutation_core()' "$HELPER"
grep -q '^home_snapshot_enable_preflight()' "$HELPER"
grep -q '^home_snapshot_enable_mutate()' "$HELPER"
grep -Fq 'Host snapshot root store state:' "$HELPER"
grep -Fq 'Host snapshot home store state:' "$HELPER"
grep -Fq 'Snapshot root store state:' "$HELPER"
grep -Fq 'Snapshot home store state:' "$HELPER"

# Host-only capability lines never become a Repair tool key; the storage-stack
# markers are scope-neutral and must be present for every scope.
grep -Fq 'Host snapshot rollback: available' "$HELPER"
grep -Fq 'Host snapshot rollback: unavailable|%s' "$HELPER"
grep -Fq 'Host reboot: available' "$HELPER"
grep -Fq 'Storage lvm inspection: available' "$HELPER"
grep -Fq 'Storage software raid: available' "$HELPER"
grep -Fq 'if (( RUNNING_HOST_MODE == 1 )); then' "$HELPER"
grep -q 'local -a keys=(validate filesystem dpkg fixbroken aptupdate upgrade dkms display gpu input-devices network initramfs efi grub extlinux bootstack kernels numlock accounts)' "$HELPER"

# The host mechanism is the name-preserving transaction, never snapper
# rollback or a bare set-default.
if grep -v '^[[:space:]]*#' "$HELPER" | grep -Eq 'snapper[^|]*rollback|snapper.*--ambit'; then
    echo 'FAIL: the helper must not delegate host rollback to snapper rollback' >&2
    exit 1
fi
grep -Fq 'HOST_ROLLBACK_RESULT=SUCCESS' "$HELPER"
grep -Fq 'HOST_ROLLBACK_REBOOT_REQUIRED=1' "$HELPER"
grep -Fq 'HOST_ROLLBACK_RECOVERY=ok' "$HELPER"
grep -Fq 'HOST_ROLLBACK_BACKUP_ROOT=%s' "$HELPER"
grep -Fq 'HOST_REBOOT_SCHEDULED=1' "$HELPER"
grep -Fq 'repair_change_status snapshots changed' "$HELPER"
# ROLLBACK_RESULT=SUCCESS stays target-only so host rollback never triggers
# the target invalidation path.
host_rollback_body="$(sed -n '/^host_rollback_snapshot()/,/^}/p' "$HELPER")"
if grep -Fq "printf 'ROLLBACK_RESULT=SUCCESS" <<<"$host_rollback_body"; then
    echo 'FAIL: host rollback must emit HOST_ROLLBACK_RESULT, not ROLLBACK_RESULT' >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# Behavioural harness
# ---------------------------------------------------------------------------
sandbox="$(mktemp -d)"
cleanup_sandbox() { rm -rf -- "$sandbox"; }
trap cleanup_sandbox EXIT

mkdir -p "$sandbox/mockbin" "$sandbox/session" "$sandbox/top"
: > "$sandbox/commands.log"

cat > "$sandbox/mockbin/btrfs" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
printf 'btrfs %s\n' "$*" >> "${FAKE_COMMAND_LOG:-/dev/null}"
case "${1:-}" in
    inspect-internal)
        # rootid <path>
        printf '%s\n' "${FAKE_ROOTID:-375}"
        ;;
    subvolume)
        case "${2:-}" in
            show)
                # Y1/Y2 extended (the degraded-show seam, the script twin of
                # the preserved-root harness's): a pinned path models the
                # DEGRADED tool — exit 126 for an absent OR existing path
                # (the cannot-verify class), never the proven-absent rc 1.
                if [[ -n "${FAKE_SUBVOL_SHOW_DEGRADED_PATHS:-}" ]] \
                    && grep -Fxq -- "${3:-}" <<<"$FAKE_SUBVOL_SHOW_DEGRADED_PATHS"; then
                    exit 126
                fi
                # Round 230 (F1): the subvolume-proof probe seam — the pinned
                # path models a PLAIN DIRECTORY (show fails); every other
                # existing directory keeps the historical subvolume stand-in.
                if [[ -n "${FAKE_SUBVOL_SHOW_FAIL_PATH:-}" && "${3:-}" == "$FAKE_SUBVOL_SHOW_FAIL_PATH" ]]; then
                    exit 1
                fi
                [[ -d "${3:-}" ]] || exit 1
                printf '        Creation time: 2026-09-20 12:00:00 +0000\n'
                ;;
            list)
                # F15-R (the degraded-list seam): a pinned list path models
                # the DEGRADED enumeration — exit 126 (the cannot-verify
                # class), never a proven-empty rc 0.
                if [[ -n "${FAKE_SUBVOL_LIST_DEGRADED_PATHS:-}" ]] \
                    && grep -Fxq -- "${3:-}" <<<"$FAKE_SUBVOL_LIST_DEGRADED_PATHS"; then
                    exit 126
                fi
                if [[ -n "${FAKE_SUBVOLUME_LIST:-}" ]]; then
                    printf '%s\n' "$FAKE_SUBVOLUME_LIST"
                fi
                ;;
            get-default)
                # S16-1b (the degraded get-default seam): a nonzero pin
                # models the exec-failing default resolution (126, the
                # cannot-verify class), never a proven not-staged answer.
                [[ "${FAKE_GET_DEFAULT_DEGRADED:-0}" == 0 ]] || exit 126
                printf '%s\n' "${FAKE_DEFAULT_LINE:-ID 5 gen 1 top level 5 path <FS_TREE>}"
                ;;
            snapshot)
                # shift past `subvolume snapshot`; skip an optional -r flag
                shift 2
                [[ "${1:-}" == "-r" ]] && shift
                mkdir -p "${2:-}"
                cp -a "${1:-}"/. "${2:-}/" 2>/dev/null || true
                ;;
            set-default)
                printf 'set-default %s\n' "${3:-}" >> "${FAKE_COMMAND_LOG:-/dev/null}"
                ;;
            delete)
                # Y6 (the do-not-reboot leftover): the delete-failure seam —
                # a nonzero pin models a delete that cannot run (the leftover
                # naming arm), never a silent delete swallow.
                [[ "${FAKE_BTRFS_DELETE_RC:-0}" == 0 ]] || exit "${FAKE_BTRFS_DELETE_RC}"
                # Round 235 (the stale rollback-staging cleanup): the residue
                # seam — a keep pin models a delete that REPORTS success but
                # leaves the subvolume behind (the ABSENT re-enumeration then
                # fails closed), never a silent drop.
                [[ "${FAKE_BTRFS_DELETE_KEEP:-0}" == 1 ]] && exit 0
                rm -rf -- "${3:-}"
                ;;
            create)
                # D10: the home-enable store creation (the real tool creates
                # a subvolume; the sandbox stands in with a directory).
                # Round 230 (F1): the chroot-absolute /.snapshots creation is
                # pinned to the fixture's sandbox store path (the real chroot
                # would land it inside the mounted target root).
                shift 2
                if [[ "${1:-}" == /.snapshots && -n "${FAKE_ROOT_SNAPSHOTS_DIR:-}" ]]; then
                    mkdir -p -- "$FAKE_ROOT_SNAPSHOTS_DIR"
                    exit 0
                fi
                mkdir -p -- "${1:-}"
                ;;
        esac
        ;;
    property)
        printf '%s\n' "${FAKE_RO_PROP:-ro=false}"
        ;;
esac
exit 0
MOCK
chmod +x "$sandbox/mockbin/btrfs"

# Round 230 (F2b): the mount-info isolation wrapper's tool seams — the mock
# `unshare` logs its argv and simulates the private namespace by running the
# inner script directly (the pivot/umount mocks then stand in for the real
# namespace operations); FAKE_UNSHARE_RC fails the invocation instead.
cat > "$sandbox/mockbin/unshare" <<'MOCK'
#!/usr/bin/env bash
printf 'unshare %s\n' "$*" >> "${FAKE_COMMAND_LOG:-/dev/null}"
[[ "${FAKE_UNSHARE_RC:-0}" != 0 ]] && exit "${FAKE_UNSHARE_RC}"
exec "$4" "$5" "$6" "$7" "$8" "${@:9}"
MOCK
chmod +x "$sandbox/mockbin/unshare"

# Y6 (the do-not-reboot leftover): the shared mv blocker for the four Y6
# fixtures — the promote (candidate -> canonical name) and the restore-back
# (undo -> canonical name) renames fail, everything else passes through.
y6_mv_blocker='mv() {
    local _mv_src _mv_dst
    [[ "${1:-}" == -- ]] || { command mv "$@"; return; }
    _mv_src="${2##*/}"
    _mv_dst="${3##*/}"
    case "$_mv_src" in
        @rollback-new-*|@rollback-before-*|@home-rollback-new-*|@home-rollback-before-*)
            if [[ "$_mv_dst" == @ || "$_mv_dst" == @home ]]; then
                printf "mv-blocked %s -> %s\n" "$2" "$3" >> "${FAKE_COMMAND_LOG:-/dev/null}"
                return 1
            fi
            ;;
    esac
    command mv "$@"
}'

cat > "$sandbox/mockbin/pivot_root" <<'MOCK'
#!/usr/bin/env bash
printf 'pivot-root %s\n' "$*" >> "${FAKE_COMMAND_LOG:-/dev/null}"
exit "${FAKE_PIVOT_RC:-0}"
MOCK
chmod +x "$sandbox/mockbin/pivot_root"

# The umount mock logs the stacked-old-root detach (fresh /bin/sh children
# only — the harness's umount() shell function still shadows it in-shell).
cat > "$sandbox/mockbin/umount" <<'MOCK'
#!/usr/bin/env bash
printf 'umount %s\n' "$*" >> "${FAKE_COMMAND_LOG:-/dev/null}"
exit "${FAKE_UMOUNT_RC:-0}"
MOCK
chmod +x "$sandbox/mockbin/umount"

# The snapper binary mock (fresh-process invocations only — the harness's
# snapper() shell function still shadows it in-shell): the isolation wrapper's
# inner /bin/sh child reaches THIS one.
cat > "$sandbox/mockbin/snapper" <<'MOCK'
#!/usr/bin/env bash
printf 'snapper %s\n' "$*" >> "${FAKE_COMMAND_LOG:-/dev/null}"
exit "${FAKE_SNAPPER_BIN_RC:-0}"
MOCK
chmod +x "$sandbox/mockbin/snapper"

cat > "$sandbox/harness.sh" <<HARNESS
#!/usr/bin/env bash
set -euo pipefail
source <(sed '/^main "\$@"/d' "$HELPER")
trap - EXIT INT TERM HUP
PATH="$sandbox/mockbin:\$PATH"; export PATH
export FAKE_COMMAND_LOG="$sandbox/commands.log"

prepare_running_host() {
    TARGET_DISK=/dev/test-disk
    ROOT_CANONICAL=/dev/test-root
    ROOT_DEVICE=/dev/test-root
    MOUNT_BASE=/
    TARGET_ROOT=/
    TARGET_SUBVOL="@"
    RUNNING_HOST_MODE=1
    EFI_ESP_SOURCE=""
    EFI_ESP_FSTYPE=""
    SESSION_DIR="$sandbox/session"
    SESSION_LOG="$sandbox/session/session.log"
    mkdir -p "\$SESSION_DIR"
    : > "\$SESSION_LOG"
}
mount_snapshot_top() {
    SNAPSHOT_TOP="$sandbox/top"
    mkdir -p "\$SNAPSHOT_TOP"
}
mount() { printf 'mount %s\n' "\$*" >> "$sandbox/commands.log"; }
umount() { :; }
mountpoint() {
    local target="\${2:-\$1}"
    [[ "\$target" == /boot ]] && return "\${FAKE_BOOT_MOUNTED_RC:-1}"
    return 1
}
need() { :; }
lsblk() { printf '%s\n' "\${FAKE_HOST_FSTYPE:-btrfs}"; }
snapper() {
    [[ -n "\${FAKE_LOG_SNAPPER:-}" ]] \
        && printf 'snapper %s\n' "\$*" >> "\${FAKE_COMMAND_LOG:-/dev/null}"
    if [[ "\${1:-}" == --version ]]; then printf 'snapper 0.10.6\n'; return 0; fi
    if [[ "\${*}" == *--no-dbus*list* && "\${FAKE_SNAPPER_LIST_RC:-0}" != 0 ]]; then
        return "\$FAKE_SNAPPER_LIST_RC"
    fi
    # Round 230 (F2a): the root create-config mock — logs the registry state
    # it sees at that moment (the reconciliation-ordering proof), then writes
    # the fixture config + store into the pinned sandbox paths.
    if [[ "\${*}" == *"-c root create-config"* ]]; then
        if [[ -n "\${FAKE_ROOT_REGISTRY_FILE:-}" && -f "\$FAKE_ROOT_REGISTRY_FILE" ]]; then
            printf 'snapper-root-create-config registry=[%s]\n' \
                "\$(tr -d '\n' < "\$FAKE_ROOT_REGISTRY_FILE")" >> "\${FAKE_COMMAND_LOG:-/dev/null}"
        fi
        local rcfg="\${FAKE_ROOT_CONFIGS_FILE:?}"
        mkdir -p -- "\$(dirname -- "\$rcfg")" "\${FAKE_ROOT_SNAPSHOTS_DIR:?}"
        {
            printf 'SUBVOLUME="/"\n'
            printf 'FSTYPE="btrfs"\n'
        } > "\$rcfg"
        return "\${FAKE_ROOT_CREATE_CONFIG_RC:-0}"
    fi
    # D10: the home-enable create-config mock — writes the fixture config
    # file, creates the NESTED home store (the real tool's placement) and
    # appends the nested-store fstab entry (the relocation step rewrites
    # it).
    if [[ "\${*}" == *"-c home create-config"* ]]; then
        local cfg="$sandbox/etc-snapper/home"
        mkdir -p "\$(dirname -- "\$cfg")" "$sandbox/home"/.snapshots
        {
            printf 'SUBVOLUME="/home"\n'
            printf 'FSTYPE="btrfs"\n'
        } > "\$cfg"
        printf 'UUID=test  %s  btrfs  subvol=@home/.snapshots  0  0\n' "/home"/.snapshots >> "$sandbox/fstab"
        return "\${FAKE_HOME_CREATE_CONFIG_RC:-0}"
    fi
    # F5 B1 (P4): the home create/delete mock — writes/removes the fixture
    # fixture home store (the sandbox home directory's .snapshots) the way
    # the real snapper would.
    if [[ "\${*}" == *"-c home create"* ]]; then
        # D10: when the sibling store exists (the enable's location) the mock
        # writes there (the real snapper writes through the /home store
        # mountpoint); otherwise the sandbox home store (the F5 shape).
        local store="$sandbox/home"/.snapshots
        [[ -d "$sandbox/top/@home-snapshots" ]] && store="$sandbox/top/@home-snapshots"
        local max=0 next
        mkdir -p "\$store"
        max="\$(find "\$store" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' 2>/dev/null | grep -E '^[0-9]+$' | sort -n | tail -n1 || true)"
        [[ -z "\$max" ]] && max=0
        next=\$((max + 1))
        mkdir -p "\$store/\$next/snapshot"
        {
            printf '%s\n' '<?xml version="1.0"?>'
            printf '%s\n' '<snapshot>'
            printf '%s\n' '  <type>single</type>'
            printf '%s\n' '  <description>Boot Bitch manual home snapshot</description>'
            printf '%s\n' '</snapshot>'
        } > "\$store/\$next/info.xml"
        return "\${FAKE_HOME_SNAPPER_CREATE_RC:-0}"
    fi
    if [[ "\${*}" == *"-c home delete"* ]]; then
        local id
        id="\$(sed -n 's/.*delete[[:space:]]\\+\\([0-9][0-9]*\\)[[:space:]]*$/\\1/p' <<<"\${*}")"
        if [[ -n "\$id" ]]; then
            rm -rf -- "$sandbox/home"/.snapshots/"\$id" 2>/dev/null || true
        fi
        return "\${FAKE_HOME_SNAPPER_DELETE_RC:-0}"
    fi
    # Round 230 (F2b follow-up): the root delete mock (the target-mode delete
    # routes through the mount-info-isolated runner; the mock removes the
    # entry from the pinned fixture store).
    if [[ "\${*}" == *"-c root delete"* ]]; then
        local id
        id="\$(sed -n 's/.*delete[[:space:]]\\+\\([0-9][0-9]*\\)[[:space:]]*$/\\1/p' <<<"\${*}")"
        if [[ -n "\$id" && -n "\${FAKE_ROOT_SNAPSHOTS_DIR:-}" ]]; then
            rm -rf -- "\$FAKE_ROOT_SNAPSHOTS_DIR/\$id" 2>/dev/null || true
        fi
        return "\${FAKE_ROOT_SNAPPER_DELETE_RC:-0}"
    fi
    return 0
}
pgrep() { return "\${FAKE_SNAPPER_PROC_RC:-1}"; }
host_package_manager_gate() { return "\${FAKE_PKG_GATE_RC:-0}"; }
validate_snapshot_fstab_for_rollback() { return "\${FAKE_FSTAB_RC:-0}"; }
validate_snapshot_crypttab_for_rollback() { return 0; }
snapshot_has_separate_boot() { return "\${FAKE_SNAP_BOOT_RC:-1}"; }
snapshot_kernel_pair_audit() { return 0; }
snapshot_separate_subvolumes() { :; }
# Round 149 (ITEM 1): the separate /boot capture surface is stubbed here (the
# real capture/restore is exercised by the Fedora rig drills); the contract
# asserts the ORDER (capture before the transaction, restore before the
# reconcile) and the fail-closed gates through the commands.log evidence.
snapshot_boot_capture_feasible() {
    [[ -n "\${FAKE_BOOT_FEASIBLE_REASON:-}" ]] && printf '%s\n' "\$FAKE_BOOT_FEASIBLE_REASON"
    return "\${FAKE_BOOT_FEASIBLE_RC:-0}"
}
snapshot_boot_capture() { printf 'boot-capture %s\n' "\$1" >> "$sandbox/commands.log"; }
snapshot_boot_restore_capture() { printf 'boot-restore %s\n' "\$1" >> "$sandbox/commands.log"; }
snapshot_boot_capture_present() { [[ "\${FAKE_CAPTURE_PRESENT:-0}" == 1 ]]; }
snapshot_separate_boot_device() {
    [[ -n "\${FAKE_BOOT_DEVICE:-}" ]] && printf '%s\n' "\$FAKE_BOOT_DEVICE" && return 0
    return 1
}
host_snapshot_snapper_config_ok() { return "\${FAKE_SNAPPER_CONFIG_RC:-0}"; }
# Round 230 (F2a): the SNAPPER_CONFIGS registry seams pin to the sandbox (the
# real bodies would read/write the LIVE /etc/sysconfig/snapper + the live
# /etc/snapper/configs, which the contract must never touch).  A target-mode
# scope root already points at the sandbox; the HOST-mode "" root pins to the
# sandbox defaults below; FAKE_ROOT_REGISTRY_FILE / FAKE_ROOT_CONFIGS_DIR pin
# explicit fixture paths.
snapper_registry_file() {
    if [[ -z "\${1:-}" ]]; then
        printf '%s\n' "\${FAKE_ROOT_REGISTRY_FILE:-$sandbox/etc-sysconfig/snapper}"
    else
        printf '%s\n' "\${FAKE_ROOT_REGISTRY_FILE:-\${1:-}/etc/sysconfig/snapper}"
    fi
}
snapper_configs_dir() {
    if [[ -z "\${1:-}" ]]; then
        printf '%s\n' "\${FAKE_ROOT_CONFIGS_DIR:-$sandbox/etc-snapper/configs}"
    else
        printf '%s\n' "\${FAKE_ROOT_CONFIGS_DIR:-\${1:-}/etc/snapper/configs}"
    fi
}
# The config PROOF seam (the F2a sibling pattern): the "" scope root pins to
# the sandbox fixture config (FAKE_ROOT_CONFIGS_FILE or the sandbox default)
# instead of the LIVE /etc/snapper/configs/root, whose presence must never
# decide a fixture — it exists on the TUXEDO host and is absent on Alpine,
# which broke the 2f-4 config-without-store premise at the abuild check.
# A non-empty scope root still resolves under that root (the 2j/2h fixture
# files drive the REAL body unchanged — the round-5 rule: behavioral
# fixtures, never a stub where the body is driveable).
snapshot_config_file_ok() {
    local root="\${1:-}" cfg
    if [[ -z "\$root" ]]; then
        cfg="\${FAKE_ROOT_CONFIGS_FILE:-$sandbox/etc-snapper/configs/root}"
    else
        cfg="\$root/etc/snapper/configs/root"
    fi
    [[ -f "\$cfg" ]] || return 1
    grep -Eq '^[[:space:]]*SUBVOLUME[[:space:]]*=[[:space:]]*"/"' "\$cfg" || return 1
    grep -Eq '^[[:space:]]*FSTYPE[[:space:]]*=[[:space:]]*"btrfs"' "\$cfg" || return 1
    return 0
}
# F5 P1: the home-scope detection seams.  The real bodies read the live
# /etc/snapper/configs/home, /etc/fstab and findmnt — the contract fixture
# pins them (the store-path ladder step runs for real against the fixture).
home_snapshot_snapper_config_ok() {
    if [[ -n "\${FAKE_HOME_CONFIG_RC:-}" && "\${FAKE_HOME_CONFIG_RC:-}" != 0 ]]; then
        # D10: the enable's create-config lands the fixture config — the
        # post-proof then reads the REAL gate state (the stub flips when the
        # config file exists).
        [[ -f "$sandbox/etc-snapper/home" ]] && return 0
        return 1
    fi
    return 0
}
snapshot_home_name_from_fstab() {
    [[ -n "\${FAKE_HOME_FSTAB:-}" ]] && printf '%s\n' "\$FAKE_HOME_FSTAB"
    return "\${FAKE_HOME_FSTAB_RC:-1}"
}
snapshot_home_name_from_live_mount() {
    [[ -n "\${FAKE_HOME_MOUNT:-}" ]] && printf '%s\n' "\$FAKE_HOME_MOUNT"
    return "\${FAKE_HOME_MOUNT_RC:-1}"
}
# D10: the home enable's scope-side path seams — the real bodies read/write
# the LIVE /etc/fstab + /etc/snapper/configs/home, which the contract must
# never touch; the fixture pins them to the sandbox.
home_enable_fstab_file() { printf '%s\n' "$sandbox/fstab"; }
home_enable_config_file() { printf '%s\n' "$sandbox/etc-snapper/home"; }
home_enable_store_mount_path() { printf '%s\n' "$sandbox/home"/.snapshots; }
# D10: the /home-subvolume feasibility probe's fstab-file seam — the real
# home_scope_fstab prints the scope's fstab FILE PATH (the probe reads the
# file); the fixture pins it to a sandbox file.
home_scope_fstab() {
    [[ -n "\${FAKE_HOME_SCOPE_FSTAB:-}" ]] && printf '%s\n' "\$FAKE_HOME_SCOPE_FSTAB"
    return "\${FAKE_HOME_SCOPE_FSTAB_RC:-1}"
}
profile_target_backends() { :; }
# F5 B1 (P4): the live home store path seam — the sandbox store stands in
# for the live home store path (the real body probes the live /home, which the
# contract must never touch).
host_home_store_path() {
    [[ -n "\${FAKE_NO_RUNNING_HOME_STORE:-}" ]] && return 1
    printf '%s\n' "$sandbox/home"/.snapshots
    return 0
}
# Round 230 (F1, the pair completion): the home store MOUNTPOINT path seam —
# the plain-directory-vs-missing discrimination for the store-state line,
# pinned to the sandbox (the real body reads the live /home, which the
# contract must never touch).  FAKE_HOME_STORE_MOUNT_PRESENT=1 models the
# plain-directory placeholder at the mountpoint.
host_home_store_mount_path() {
    if [[ -n "\${FAKE_HOME_STORE_MOUNT_PRESENT:-}" ]]; then
        printf '%s\n' "$sandbox/home"/.snapshots
    else
        printf '%s\n' "$sandbox/home-missing"/.snapshots
    fi
}
# F5 B2 (P5): the home plan/rollback gate seams — the pin check and the
# /home fstab entry resolve from the host's LIVE /proc/cmdline and /etc/fstab
# in the real bodies, which the contract must never depend on.  The file-
# scoped cores (home_fstab_entry_*_of_file) are driven behaviorally against
# fixture files below; the scope wrappers are stubbed for the flow fixtures.
home_snapshot_subvolid_pinned() { return "\${FAKE_HOME_SUBVOLID_RC:-1}"; }
snapshot_home_fstab_subvol() {
    [[ -n "\${FAKE_HOME_FSTAB_SUBVOL:-}" ]] && printf '%s\n' "\$FAKE_HOME_FSTAB_SUBVOL"
    return "\${FAKE_HOME_FSTAB_SUBVOL_RC:-1}"
}
host_snapshot_running_path() { printf '%s\n' "\${FAKE_RUNNING_PATH:-@}"; }
host_snapshot_subvolid_pinned() { return "\${FAKE_SUBVOLID_RC:-1}"; }
host_snapshot_has_separate_boot() { return "\${FAKE_BOOT_RC:-1}"; }
host_snapshot_timeshift_managed() { return "\${FAKE_TIMESHIFT_RC:-1}"; }
host_snapshot_other_nested_children() {
    # F15-R (the consumer-arm seam): FAKE_NESTED_CHILD_RC=2 models the
    # degraded other-children enumeration (the real function's
    # discrimination is driven by the safe-set fixtures in 4n).
    [[ "\${FAKE_NESTED_CHILD_RC:-0}" == 0 ]] || return "\${FAKE_NESTED_CHILD_RC}"
    [[ -n "\${FAKE_NESTED_CHILD:-}" ]] && printf '%s\n' "\$FAKE_NESTED_CHILD"
    return 0
}
host_snapshot_nested_snapshots_child() {
    if [[ "\${FAKE_NESTED_SNAPSHOTS_RC:-auto}" == "auto" ]]; then
        [[ -n "\${SNAPSHOT_TOP:-}" && -d "\$SNAPSHOT_TOP/@/.snapshots" ]]
    else
        return "\$FAKE_NESTED_SNAPSHOTS_RC"
    fi
}
host_snapshot_free_space_ok() { return "\${FAKE_SPACE_RC:-0}"; }
target_path_is_mounted_rw() { return "\${FAKE_RW_RC:-0}"; }
btrfs_subvol_id() {
    case "\${1:-}" in
        /) printf '%s\n' "\${FAKE_RUNNING_ID:-375}" ;;
        "\$SNAPSHOT_TOP/@") printf '%s\n' "\${FAKE_AT_ID:-256}" ;;
        */snapshot) printf '%s\n' "\${FAKE_SNAP_ID:-101}" ;;
        *) printf '200\n' ;;
    esac
}
prepare_host_command_guard() { printf 'guard\n' >> "$sandbox/commands.log"; }
host_snapshot_mount_promoted_root_rw() {
    TARGET_ROOT="$sandbox/promoted"
    mkdir -p "\$TARGET_ROOT"
    printf 'mount-promoted\n' >> "$sandbox/commands.log"
}
snapshot_post_switch_reconcile() {
    local count=0
    [[ -f "$sandbox/reconcile-count" ]] && count="\$(cat "$sandbox/reconcile-count")"
    count=\$((count + 1))
    printf '%s\n' "\$count" > "$sandbox/reconcile-count"
    if (( count == 1 )); then
        return "\${FAKE_RECONCILE_RC:-0}"
    fi
    return 0
}
rm -f "$sandbox/reconcile-count"
eval "\${HARNESS_CODE:?missing HARNESS_CODE}"
HARNESS

run_harness() {
    PATH="$sandbox/mockbin:$PATH" HARNESS_CODE="$1" BOOT_BITCH_STATE_ROOT="$sandbox/state" \
        bash --noprofile --norc "$sandbox/harness.sh"
}

# Round ... (the fifth-pass host-btrfs seam): the mutation core's step-2
# re-verification reads the SCOPE's btrfs in target mode — a sandbox target
# root carries its own /usr/sbin/btrfs stub forwarding to the mockbin tool
# (so the subvolume-show pins stay effective) exactly like a real target
# whose btrfs-progs the enable just installed.
install_target_btrfs_stub() {
    local root="$1"
    mkdir -p "$root/usr/sbin"
    printf '#!/bin/sh\nexec %s "$@"\n' "$sandbox/mockbin/btrfs" > "$root/usr/sbin/btrfs"
    chmod +x "$root/usr/sbin/btrfs"
}

# Build one complete nested Snapper @ fixture: running @ with a nested
# @/.snapshots child holding snapshot 1.
build_nested_fixture() {
    local top="$sandbox/top"
    rm -rf -- "$top"
    mkdir -p "$top/@/etc" "$top/@/.snapshots/1/snapshot/etc"
    printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$top/@/etc/os-release"
    printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$top/@/etc/fstab"
    printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$top/@/.snapshots/1/snapshot/etc/os-release"
    printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$top/@/.snapshots/1/snapshot/etc/fstab"
    cat > "$top/@/.snapshots/1/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>contract test snapshot</description>
</snapshot>
XML
}

# ---------------------------------------------------------------------------
# 1. Non-Btrfs host list is informational and exits 0.
# ---------------------------------------------------------------------------
non_btrfs="$(FAKE_HOST_FSTYPE=ext4 run_harness 'run_host_snapshots list')"
grep -Fq 'SNAPSHOT_INVENTORY_NOT_APPLICABLE=1' <<<"$non_btrfs" \
    || { echo 'FAIL: non-Btrfs host list did not emit the informational marker' >&2; printf '%s\n' "$non_btrfs" >&2; exit 1; }
if FAKE_HOST_FSTYPE=ext4 run_harness 'run_host_snapshots plan 1' >/dev/null 2>&1; then
    echo 'FAIL: host plan must fail on a non-Btrfs root' >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# 2. Refusal matrix.  Every check fails closed with a stable reason and no
#    PLAN_OK marker.
# ---------------------------------------------------------------------------
expect_refusal() {
    local label="$1" code="$2" needle="$3" output
    build_nested_fixture
    if output="$(run_harness "$code" 2>&1)"; then
        echo "FAIL: $label was accepted" >&2
        printf '%s\n' "$output" >&2
        exit 1
    fi
    grep -Fq "$needle" <<<"$output" \
        || { echo "FAIL: $label refusal reason is missing '$needle'" >&2; printf '%s\n' "$output" >&2; exit 1; }
    if grep -Fq 'PLAN_OK=1' <<<"$output"; then
        echo "FAIL: $label emitted PLAN_OK=1 on refusal" >&2
        exit 1
    fi
}

plan_code='run_host_snapshots plan 1'
expect_refusal 'missing snapper config' 'FAKE_SNAPPER_CONFIG_RC=1; run_host_snapshots plan 1' \
    'No Snapper root configuration'
expect_refusal 'running from a snapshot' "FAKE_RUNNING_PATH='@/.snapshots/1/snapshot'; run_host_snapshots plan 1" \
    'not a top-level root subvolume name'
expect_refusal 'subvolid pin' 'FAKE_SUBVOLID_RC=0; run_host_snapshots plan 1' \
    'pins subvolid='
# Round 149 (ITEM 1): a separate /boot is no longer refused — the plan must
# name the bounded capture and pass when the capture is feasible.
build_nested_fixture
separate_boot_plan="$(run_harness 'FAKE_BOOT_RC=0; FAKE_SNAP_BOOT_RC=0; FAKE_BOOT_MOUNTED_RC=0; FAKE_BOOT_DEVICE=/dev/test-boot; run_host_snapshots plan 1' 2>&1 || true)"
grep -Fq 'PLAN_OK=1' <<<"$separate_boot_plan" \
    || { echo 'FAIL: a feasible separate /boot plan did not emit PLAN_OK=1' >&2; printf '%s\n' "$separate_boot_plan" >&2; exit 1; }
grep -Fq 'Separate /boot capture: the filesystem is captured file-level' <<<"$separate_boot_plan" \
    || { echo 'FAIL: the separate /boot plan does not name the bounded capture' >&2; printf '%s\n' "$separate_boot_plan" >&2; exit 1; }
grep -Fq 'restored over the live /boot' <<<"$separate_boot_plan" \
    || { echo 'FAIL: the separate /boot plan does not name the promote-step restore' >&2; printf '%s\n' "$separate_boot_plan" >&2; exit 1; }
grep -Fq '/home is retained BY DESIGN' <<<"$separate_boot_plan" \
    || { echo 'FAIL: the plan does not state the /home retention rationale' >&2; printf '%s\n' "$separate_boot_plan" >&2; exit 1; }
# An infeasible capture (too large) is refused with the honest gate reason,
# never the old blanket separate-boot refusal.
expect_refusal 'separate /boot capture infeasible' \
    'FAKE_BOOT_RC=0; FAKE_BOOT_MOUNTED_RC=0; FAKE_BOOT_FEASIBLE_RC=1; FAKE_BOOT_FEASIBLE_REASON="reason:boot-capture-too-large|param:5|param:1"; run_host_snapshots plan 1' \
    'separate /boot capture is not feasible'
# An unmounted /boot refuses the capture (the capture must read the mounted
# filesystem).
expect_refusal 'separate /boot not mounted' \
    'FAKE_BOOT_RC=0; FAKE_BOOT_MOUNTED_RC=1; run_host_snapshots plan 1' \
    'not currently mounted'
# Round 193 DECISION (b) (the coexist-safe ruling, plan-0.2.31-cycle §8 item
# 2): a real timeshift-btrfs store is a top-level SIBLING the rollback never
# touches, so the plan PROCEEDS and names the untouched store — the refusal
# became the plan note (the positive-evidence detection is unchanged).
build_nested_fixture
timeshift_plan="$(run_harness 'FAKE_TIMESHIFT_RC=0; run_host_snapshots plan 1' 2>&1 || true)"
grep -Fq 'PLAN_OK=1' <<<"$timeshift_plan" \
    || { echo 'FAIL: a timeshift-managed host plan must proceed (coexist-safe)' >&2; printf '%s\n' "$timeshift_plan" >&2; exit 1; }
grep -Fq 'Timeshift btrfs snapshot store: present' <<<"$timeshift_plan" \
    || { echo 'FAIL: the coexisting timeshift store is not named in the plan' >&2; printf '%s\n' "$timeshift_plan" >&2; exit 1; }
grep -Fq 'this rollback never touches' <<<"$timeshift_plan" \
    || { echo 'FAIL: the timeshift plan note does not state the store is untouched' >&2; printf '%s\n' "$timeshift_plan" >&2; exit 1; }
expect_refusal 'other nested child' 'FAKE_NESTED_CHILD="@/data"; run_host_snapshots plan 1' \
    'nested subvolume'
expect_refusal 'read-only root' 'FAKE_RW_RC=1; run_host_snapshots plan 1' \
    'read-only'
expect_refusal 'insufficient free space' 'FAKE_SPACE_RC=1; run_host_snapshots plan 1' \
    'Less than 1 GiB'
expect_refusal 'snapshot fstab incompatibility' 'FAKE_FSTAB_RC=1; run_host_snapshots plan 1' \
    'fstab is not compatible'
# Round 149 (ITEM 1): the snapshot-side separate /boot entry is supported when
# its device resolves; an unresolvable device stays refused fail-closed.
build_nested_fixture
snap_boot_unresolved="$(run_harness 'FAKE_SNAP_BOOT_RC=0; FAKE_BOOT_RC=1; run_host_snapshots plan 1' 2>&1 || true)"
grep -Fq 'cannot be resolved for the bounded capture' <<<"$snap_boot_unresolved" \
    || { echo 'FAIL: an unresolvable snapshot /boot entry was not refused fail-closed' >&2; printf '%s\n' "$snap_boot_unresolved" >&2; exit 1; }
if grep -Fq 'PLAN_OK=1' <<<"$snap_boot_unresolved"; then
    echo 'FAIL: an unresolvable snapshot /boot entry emitted PLAN_OK=1' >&2
    exit 1
fi
expect_refusal 'active snapshot' 'FAKE_RUNNING_ID=101; FAKE_SNAP_ID=101; run_host_snapshots plan 1' \
    'currently running root'
expect_refusal 'snapper list query failure' 'FAKE_SNAPPER_LIST_RC=1; run_host_snapshots plan 1' \
    'could not be queried'
expect_refusal 'concurrent snapper process' 'FAKE_SNAPPER_PROC_RC=0; run_host_snapshots plan 1' \
    'Another snapper command is running'
expect_refusal 'active package-manager lock' 'FAKE_PKG_GATE_RC=1; run_host_snapshots plan 1' \
    'package manager or package-manager lock is active'
expect_refusal 'missing snapshot' 'run_host_snapshots plan 999' \
    'was not found'
expect_refusal 'missing Snapper info.xml' \
    "rm -f '$sandbox/top/@/.snapshots/1/info.xml'; run_host_snapshots plan 1" \
    'has no Snapper info.xml metadata'
expect_refusal 'invalid snapshot root' \
    "rm -f '$sandbox/top/@/.snapshots/1/snapshot/etc/os-release'; run_host_snapshots plan 1" \
    'not a valid Linux root snapshot'
expect_refusal 'snapshot is the default subvolume' \
    "export FAKE_DEFAULT_LINE='ID 101 gen 1 top level 5 path @/.snapshots/1/snapshot'; run_host_snapshots plan 1" \
    'current Btrfs default subvolume'

# Round 146 (ITEM 1): a pre or post snapshot is a complete read-only root
# snapshot and a legitimate rollback target — the plan accepts it and names
# the type truthfully (the round-134 confirm names the type too).
for snapshot_type in pre post; do
    build_nested_fixture
    sed -i "s#<type>single</type>#<type>$snapshot_type</type>#" "$sandbox/top/@/.snapshots/1/info.xml"
    type_output="$(run_harness 'run_host_snapshots plan 1' 2>&1 || true)"
    grep -Fq 'PLAN_OK=1' <<<"$type_output" \
        || { echo "FAIL: $snapshot_type snapshot plan did not emit PLAN_OK=1" >&2; printf '%s\n' "$type_output" >&2; exit 1; }
    grep -Fq "Snapper type: $snapshot_type" <<<"$type_output" \
        || { echo "FAIL: $snapshot_type snapshot plan does not name the type truthfully" >&2; printf '%s\n' "$type_output" >&2; exit 1; }
done
# A Snapper type outside the supported set (e.g. timeline) stays refused with
# the honest reason naming the supported set.
build_nested_fixture
sed -i "s#<type>single</type>#<type>timeline</type>#" "$sandbox/top/@/.snapshots/1/info.xml"
timeline_output="$(run_harness 'run_host_snapshots plan 1' 2>&1 || true)"
grep -Fq "only single, pre and post snapshots" <<<"$timeline_output" \
    || { echo 'FAIL: non-rollback snapshot type refusal reason is missing' >&2; printf '%s\n' "$timeline_output" >&2; exit 1; }

# Capability reasons are probe-based too: a non-Btrfs root and an active
# package-manager lock each name their own missing prerequisite.
non_btrfs_reason="$(run_harness 'FAKE_HOST_FSTYPE=ext4; host_snapshot_rollback_unavailable_reason' 2>&1 || true)"
grep -Fq 'reason:not-btrfs-root' <<<"$non_btrfs_reason" \
    || { echo 'FAIL: non-Btrfs capability reason is missing' >&2; printf '%s\n' "$non_btrfs_reason" >&2; exit 1; }
lock_reason="$(run_harness 'FAKE_PKG_GATE_RC=1; host_snapshot_rollback_unavailable_reason' 2>&1 || true)"
grep -Fq 'reason:package-lock-active' <<<"$lock_reason" \
    || { echo 'FAIL: package-lock capability reason is missing' >&2; printf '%s\n' "$lock_reason" >&2; exit 1; }

# A foreign (home) configuration alone is not a root configuration: the
# capability probe reports the missing root configuration.
build_nested_fixture
home_only="$(run_harness 'FAKE_SNAPPER_CONFIG_RC=1; host_snapshot_rollback_unavailable_reason' 2>&1 || true)"
grep -Fq 'reason:no-snapper-root-config' <<<"$home_only" \
    || { echo 'FAIL: missing root configuration reason is missing' >&2; printf '%s\n' "$home_only" >&2; exit 1; }

# Round 149 (ITEM 1): a separate /boot no longer refuses the capability — a
# feasible capture reports available (exit 0, no reason); an infeasible
# capture reports the honest gate reason (never the blanket separate-boot).
if ! run_harness 'FAKE_BOOT_RC=0; FAKE_BOOT_MOUNTED_RC=0; host_snapshot_rollback_unavailable_reason' >/dev/null 2>&1; then
    echo 'FAIL: a feasible separate /boot capture must report rollback available' >&2
    exit 1
fi
sep_boot_too_large="$(run_harness 'FAKE_BOOT_RC=0; FAKE_BOOT_MOUNTED_RC=0; FAKE_BOOT_FEASIBLE_RC=1; FAKE_BOOT_FEASIBLE_REASON="reason:boot-capture-too-large|param:5|param:1"; host_snapshot_rollback_unavailable_reason' 2>&1 || true)"
grep -Fq 'reason:boot-capture-too-large' <<<"$sep_boot_too_large" \
    || { echo 'FAIL: an infeasible separate /boot capture must name the gate reason' >&2; printf '%s\n' "$sep_boot_too_large" >&2; exit 1; }
if grep -Fq 'reason:separate-boot' <<<"$sep_boot_too_large"; then
    echo 'FAIL: the blanket separate-boot refusal must be gone' >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# 2b. Round 147 (ITEM 3) + F5 P1: the ROOT-scope store filter and the home
#     admission.  The host list enumerates the root-scope stores (the
#     top-level .snapshots / @.snapshots store and the detected root's own
#     nested @/.snapshots) AND — F5 — the resolved home store (@home/.snapshots,
#     the /home subvolume's own Snapper configuration) with the scope=home
#     tag.  A store that is NEITHER the root store NOR the resolved home
#     store (@opt/.snapshots) is a foreign rollback scope and stays skipped,
#     so a root-list row never shows the "Incomplete/non-root snapshot"
#     validation for a foreign store and a home row carries the honest
#     "Home snapshot" status.
# ---------------------------------------------------------------------------
build_nested_fixture
mkdir -p "$sandbox/top/@home/.snapshots/2/snapshot/etc" \
         "$sandbox/top/@opt/.snapshots/3/snapshot/etc"
cat > "$sandbox/top/@home/.snapshots/2/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>home store snapshot (home scope)</description>
</snapshot>
XML
cat > "$sandbox/top/@opt/.snapshots/3/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>opt store snapshot (foreign scope)</description>
</snapshot>
XML
filtered_host_list="$(run_harness 'run_host_snapshots list')"
grep -Fq $'SNAPSHOT\t1\t' <<<"$filtered_host_list" \
    || { echo 'FAIL: the host list dropped the root-store snapshot 1' >&2; printf '%s\n' "$filtered_host_list" >&2; exit 1; }
# F5 P1: the additive scope column — the root row carries scope=root and the
# home row scope=home (the base64 tags).
if ! awk -F'\t' '$1=="SNAPSHOT" && $2=="1" && $NF=="cm9vdA=="' <<<"$filtered_host_list" | grep -q .; then
    echo 'FAIL: the host list root row 1 lacks the scope=root tag' >&2
    printf '%s\n' "$filtered_host_list" >&2
    exit 1
fi
if ! awk -F'\t' '$1=="SNAPSHOT" && $2=="2" && $8=="aG9tZQ=="' <<<"$filtered_host_list" | grep -q .; then
    echo 'FAIL: the host list did not list the @home/.snapshots store with the scope=home tag' >&2
    printf '%s\n' "$filtered_host_list" >&2
    exit 1
fi
if grep -Fq $'SNAPSHOT\t3\t' <<<"$filtered_host_list"; then
    echo 'FAIL: the host list listed a @opt/.snapshots (residual foreign-store) snapshot' >&2
    printf '%s\n' "$filtered_host_list" >&2
    exit 1
fi
grep -Fq 'SNAPSHOT_HOME_INVENTORY_STATE=ok' <<<"$filtered_host_list" \
    || { echo 'FAIL: the host list did not report the ok home-store state' >&2; printf '%s\n' "$filtered_host_list" >&2; exit 1; }
if grep -Fq 'Incomplete/non-root snapshot' <<<"$filtered_host_list"; then
    echo 'FAIL: the filtered host list still carries a foreign-store incomplete validation' >&2
    printf '%s\n' "$filtered_host_list" >&2
    exit 1
fi

# F5 P1 (D5): the honest no-config state.  Without a home configuration the
# home name never resolves, so the @home store stays SKIPPED (the historical
# round-147/176 shape) and the state line names the honest reason.
build_nested_fixture
mkdir -p "$sandbox/top/@home/.snapshots/2/snapshot/etc"
cat > "$sandbox/top/@home/.snapshots/2/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>home store snapshot (foreign scope)</description>
</snapshot>
XML
no_home_config_list="$(run_harness 'FAKE_HOME_CONFIG_RC=1; run_host_snapshots list')"
grep -Fq 'SNAPSHOT_HOME_INVENTORY_STATE=reason:no-snapper-home-config' <<<"$no_home_config_list" \
    || { echo 'FAIL: the no-home-config list did not report the honest no-snapper-home-config state' >&2; printf '%s\n' "$no_home_config_list" >&2; exit 1; }
if grep -Fq $'SNAPSHOT\t2\t' <<<"$no_home_config_list"; then
    echo 'FAIL: the no-home-config list listed the @home store (the name never resolved)' >&2
    printf '%s\n' "$no_home_config_list" >&2
    exit 1
fi

# F5 P1 (D5): the honest name-unknown state.  A home config that resolves no
# usable name (no fstab/live-mount name, no home-shaped store) reports
# home-config-name-unknown.
build_nested_fixture
home_name_unknown_list="$(run_harness 'FAKE_HOME_FSTAB_RC=1; FAKE_HOME_MOUNT_RC=1; run_host_snapshots list')"
grep -Fq 'SNAPSHOT_HOME_INVENTORY_STATE=reason:home-config-name-unknown' <<<"$home_name_unknown_list" \
    || { echo 'FAIL: the unresolved-name list did not report the honest home-config-name-unknown state' >&2; printf '%s\n' "$home_name_unknown_list" >&2; exit 1; }

# F5 P1: the fstab/store contradiction fails closed.  The fstab names @home
# while the only non-root store lives under a different name — never a
# tie-break, never a guessed admission.
build_nested_fixture
mkdir -p "$sandbox/top/@opt/.snapshots/3/snapshot/etc"
cat > "$sandbox/top/@opt/.snapshots/3/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>opt store snapshot (foreign scope)</description>
</snapshot>
XML
contradict_list="$(run_harness 'FAKE_HOME_FSTAB="@home"; run_host_snapshots list')"
grep -Fq 'SNAPSHOT_HOME_INVENTORY_STATE=reason:home-config-name-unknown' <<<"$contradict_list" \
    || { echo 'FAIL: the contradictory fstab/store list did not report the honest home-config-name-unknown state' >&2; printf '%s\n' "$contradict_list" >&2; exit 1; }
if grep -Fq $'SNAPSHOT\t3\t' <<<"$contradict_list"; then
    echo 'FAIL: the contradictory-state list admitted the @opt store' >&2
    printf '%s\n' "$contradict_list" >&2
    exit 1
fi

# F5 P1 (D4, the round-5 A/B): the --scope flag on the real list body.
# Flag-on (--scope home) narrows to the home rows; flag-off lists every
# tagged row; --scope root keeps the root rows + the undo points; an
# invalid scope value fails.
build_nested_fixture
mkdir -p "$sandbox/top/@home/.snapshots/2/snapshot/etc"
cat > "$sandbox/top/@home/.snapshots/2/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>home store snapshot (home scope)</description>
</snapshot>
XML
mkdir -p "$sandbox/top/@rollback-before-20260920-120000/etc"
printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$sandbox/top/@rollback-before-20260920-120000/etc/os-release"
printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$sandbox/top/@rollback-before-20260920-120000/etc/fstab"
scope_home_list="$(run_harness 'run_host_snapshots list --scope home')"
awk -F'\t' '$1=="SNAPSHOT"' <<<"$scope_home_list" | grep -q . \
    || { echo 'FAIL: --scope home listed no rows' >&2; printf '%s\n' "$scope_home_list" >&2; exit 1; }
if awk -F'\t' '$1=="SNAPSHOT" && $8!="aG9tZQ=="' <<<"$scope_home_list" | grep -q .; then
    echo 'FAIL: --scope home emitted non-home rows' >&2
    printf '%s\n' "$scope_home_list" >&2
    exit 1
fi
if ! awk -F'\t' '$1=="SNAPSHOT" && $2=="2" && $8=="aG9tZQ=="' <<<"$scope_home_list" | grep -q .; then
    echo 'FAIL: --scope home did not list the home row 2' >&2; printf '%s\n' "$scope_home_list" >&2; exit 1
fi
scope_root_list="$(run_harness 'run_host_snapshots list --scope root')"
if awk -F'\t' '$1=="SNAPSHOT" && $8=="aG9tZQ=="' <<<"$scope_root_list" | grep -q .; then
    echo 'FAIL: --scope root emitted home rows' >&2
    printf '%s\n' "$scope_root_list" >&2
    exit 1
fi
grep -Fq $'SNAPSHOT\t@rollback-before-20260920-120000\t' <<<"$scope_root_list" \
    || { echo 'FAIL: --scope root dropped the rollback undo point' >&2; printf '%s\n' "$scope_root_list" >&2; exit 1; }
scope_all_list="$(run_harness 'run_host_snapshots list')"
grep -Fq $'SNAPSHOT\t1\t' <<<"$scope_all_list" \
    && grep -Fq $'SNAPSHOT\t2\t' <<<"$scope_all_list" \
    || { echo 'FAIL: the flag-off list did not carry the root AND home rows' >&2; printf '%s\n' "$scope_all_list" >&2; exit 1; }
if run_harness 'run_host_snapshots list --scope var' >/dev/null 2>&1; then
    echo 'FAIL: an invalid --scope value was accepted' >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# 2c. Round 152.3 (the chained replacement rollback): the STAGED state.
#     After a first rollback the running root carries a
#     @rollback-before-<stamp> name, the promoted root owns the canonical
#     name AND the migrated .snapshots store, and the Btrfs default points at
#     the promoted root.  The host list must show the migrated store's
#     snapshots (the catalogue stays listed) and STILL never admit a foreign
#     store; the plan must name both subvolumes truthfully; and a second
#     rollback must re-preserve the RUNNING root under the fresh stamp,
#     demote the earlier staged root to the vacated name (kept on disk, no
#     longer the recorded undo point), promote the candidate and migrate the
#     store — with the chained restore on failure.
# ---------------------------------------------------------------------------
build_staged_fixture() {
    local top="$sandbox/top"
    rm -rf -- "$top"
    mkdir -p "$top/@/etc" "$top/@/.snapshots/1/snapshot/etc" \
        "$top/@/.snapshots/2/snapshot/etc" \
        "$top/@rollback-before-20260920-120000/etc" \
        "$top/@home/.snapshots/9/snapshot/etc"
    printf 'ID=test\nPRETTY_NAME="PROMOTED-A"\n' > "$top/@/etc/os-release"
    printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$top/@/etc/fstab"
    printf 'ID=test\nPRETTY_NAME="PROMOTED-A"\n' > "$top/@/.snapshots/1/snapshot/etc/os-release"
    printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$top/@/.snapshots/1/snapshot/etc/fstab"
    cat > "$top/@/.snapshots/1/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>contract test snapshot</description>
</snapshot>
XML
    printf 'ID=test\nPRETTY_NAME="SNAP-TWO"\n' > "$top/@/.snapshots/2/snapshot/etc/os-release"
    printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$top/@/.snapshots/2/snapshot/etc/fstab"
    cat > "$top/@/.snapshots/2/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>contract test snapshot two</description>
</snapshot>
XML
    printf 'ID=test\nPRETTY_NAME="RUNNING-ORIG"\n' > "$top/@rollback-before-20260920-120000/etc/os-release"
    printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$top/@rollback-before-20260920-120000/etc/fstab"
    cat > "$top/@home/.snapshots/9/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>home store snapshot (foreign scope)</description>
</snapshot>
XML
}

staged_env() {
    printf 'export FAKE_RUNNING_PATH=%q; ' "$1"
    printf 'export FAKE_DEFAULT_LINE=%q; ' "$2"
    printf 'export FAKE_SUBVOLUME_LIST=%q; ' "$3"
}

staged_subvol_list='ID 295 gen 1223 top level 5 path @
ID 999 gen 800 top level 5 path @rollback-before-20260920-120000
ID 256 gen 90 top level 5 path @/.snapshots
ID 101 gen 91 top level 5 path @/.snapshots/1/snapshot
ID 102 gen 92 top level 5 path @/.snapshots/2/snapshot'

# 2c-1: the staged list shows the migrated store's catalogue; F5 P1: the
# home store stays listed + tagged in the STAGED state (the home detection
# resolves against the fixture's on-disk @home store, the round-176 skip
# narrowed — only a genuinely foreign store stays skipped).
build_staged_fixture
staged_list_code="$(staged_env '@rollback-before-20260920-120000' \
    'ID 295 gen 1 top level 5 path @' "$staged_subvol_list")run_host_snapshots list"
staged_list="$(run_harness "$staged_list_code")"
grep -Fq $'SNAPSHOT\t1\t' <<<"$staged_list" \
    || { echo 'FAIL: the staged host list dropped the migrated store snapshot 1' >&2; printf '%s\n' "$staged_list" >&2; exit 1; }
grep -Fq $'SNAPSHOT\t2\t' <<<"$staged_list" \
    || { echo 'FAIL: the staged host list dropped the migrated store snapshot 2' >&2; printf '%s\n' "$staged_list" >&2; exit 1; }
if ! awk -F'\t' '$1=="SNAPSHOT" && $2=="9" && $8=="aG9tZQ=="' <<<"$staged_list" | grep -q .; then
    echo 'FAIL: the staged host list did not keep the @home/.snapshots store with the scope=home tag' >&2
    printf '%s\n' "$staged_list" >&2
    exit 1
fi

# 2c-2: the staged plan names BOTH subvolumes truthfully and still passes.
build_staged_fixture
staged_plan_code="$(staged_env '@rollback-before-20260920-120000' \
    'ID 295 gen 1 top level 5 path @' "$staged_subvol_list")run_host_snapshots plan 2"
staged_plan="$(run_harness "$staged_plan_code")"
grep -Fq 'PLAN_OK=1' <<<"$staged_plan" \
    || { echo 'FAIL: the staged plan did not emit PLAN_OK=1' >&2; printf '%s\n' "$staged_plan" >&2; exit 1; }
grep -Fq 'Running root subvolume: @rollback-before-20260920-120000 (staged state' <<<"$staged_plan" \
    || { echo 'FAIL: the staged plan does not name the running staging root' >&2; printf '%s\n' "$staged_plan" >&2; exit 1; }
grep -Fq 'Promoted root subvolume: @' <<<"$staged_plan" \
    || { echo 'FAIL: the staged plan does not name the promoted root' >&2; printf '%s\n' "$staged_plan" >&2; exit 1; }
grep -Fq 'Re-preserve the running @rollback-before-20260920-120000 root' <<<"$staged_plan" \
    || { echo 'FAIL: the staged plan does not describe the chained re-preserve step' >&2; printf '%s\n' "$staged_plan" >&2; exit 1; }
grep -Fq 'Move the earlier staged root @ aside to the vacated @rollback-before-20260920-120000 name' <<<"$staged_plan" \
    || { echo 'FAIL: the staged plan does not describe the demote step' >&2; printf '%s\n' "$staged_plan" >&2; exit 1; }

# 2c-3: the chained rollback transaction — the running root re-preserved
# under the fresh stamp, the earlier staged root demoted to the vacated name
# (on disk, no longer the undo point), the candidate promoted and the store
# migrated into it.
build_staged_fixture
: > "$sandbox/commands.log"
rm -f "$sandbox/reconcile-count"
chained_code="$(staged_env '@rollback-before-20260920-120000' \
    'ID 295 gen 1 top level 5 path @' "$staged_subvol_list")run_host_snapshots rollback 2"
chained_output="$(run_harness "$chained_code")"
grep -Fq 'HOST_ROLLBACK_RESULT=SUCCESS' <<<"$chained_output" \
    || { echo 'FAIL: the chained rollback did not succeed' >&2; printf '%s\n' "$chained_output" >&2; exit 1; }
grep -Fq 'SNAP-TWO' "$sandbox/top/@/etc/os-release" \
    || { echo 'FAIL: the chained rollback did not promote snapshot 2 as @' >&2; exit 1; }
[[ -f "$sandbox/top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the migrated store was not moved into the newly promoted @' >&2; exit 1; }
[[ -f "$sandbox/top/@rollback-before-20260920-120000/etc/os-release" ]] \
    || { echo 'FAIL: the earlier staged root was not kept on disk at the vacated name' >&2; exit 1; }
grep -Fq 'PROMOTED-A' "$sandbox/top/@rollback-before-20260920-120000/etc/os-release" \
    || { echo 'FAIL: the vacated name does not hold the earlier staged root (PROMOTED-A)' >&2; exit 1; }
new_undo="$(find "$sandbox/top" -mindepth 1 -maxdepth 1 -type d -name '@rollback-before-*' \
    ! -name '@rollback-before-20260920-120000' | head -n1)"
[[ -n "$new_undo" ]] \
    || { echo 'FAIL: the running root was not re-preserved under a fresh @rollback-before-* stamp' >&2; exit 1; }
grep -Fq 'RUNNING-ORIG' "$new_undo/etc/os-release" \
    || { echo 'FAIL: the fresh stamp does not hold the running root (RUNNING-ORIG)' >&2; exit 1; }
backup_count="$(find "$sandbox/top" -mindepth 1 -maxdepth 1 -type d -name '@rollback-before-*' | wc -l)"
[[ "$backup_count" == 2 ]] \
    || { echo 'FAIL: the chained rollback must leave exactly two @rollback-before-* roots' >&2; exit 1; }
if find "$sandbox/top" -mindepth 1 -maxdepth 1 -type d -name '@rollback-new-*' | grep -q .; then
    echo 'FAIL: a rollback candidate was left behind after the chained success' >&2
    exit 1
fi

# 2c-4: a failing reconcile in the chained transaction restores the STAGED
# pre-transaction state through the chained restore (the earlier staged root
# back at @ with the store, the running root back at its staging name, the
# failed candidate tombstoned) and reports recovery.
build_staged_fixture
: > "$sandbox/commands.log"
rm -f "$sandbox/reconcile-count"
chained_fail_code="$(staged_env '@rollback-before-20260920-120000' \
    'ID 295 gen 1 top level 5 path @' "$staged_subvol_list")FAKE_RECONCILE_RC=1; run_host_snapshots rollback 2"
if chained_fail_output="$(run_harness "$chained_fail_code" 2>&1)"; then
    echo 'FAIL: a failing reconcile must fail the chained rollback' >&2
    exit 1
fi
grep -Fq 'HOST_ROLLBACK_RECOVERY=ok' <<<"$chained_fail_output" \
    || { echo 'FAIL: the chained failure did not report recovery ok' >&2; printf '%s\n' "$chained_fail_output" >&2; exit 1; }
grep -Fq 'PROMOTED-A' "$sandbox/top/@/etc/os-release" \
    || { echo 'FAIL: the chained restore did not put the earlier staged root back at @' >&2; exit 1; }
[[ -f "$sandbox/top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the chained restore did not move the store back into the restored @' >&2; exit 1; }
grep -Fq 'RUNNING-ORIG' "$sandbox/top/@rollback-before-20260920-120000/etc/os-release" \
    || { echo 'FAIL: the chained restore did not put the running root back at its staging name' >&2; exit 1; }
if find "$sandbox/top" -mindepth 1 -maxdepth 1 -type d -name '@rollback-failed-*' | grep -q .; then
    failed_hold="$(find "$sandbox/top" -mindepth 1 -maxdepth 1 -type d -name '@rollback-failed-*' | head -n1)"
    grep -Fq 'SNAP-TWO' "$failed_hold/etc/os-release" \
        || { echo 'FAIL: the chained failure tombstone does not hold the failed candidate' >&2; exit 1; }
else
    echo 'FAIL: the chained failure left no failed-candidate tombstone' >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# 2d. Round 152.4 (ITEM 1): the STAGED-state manual snapshot creation.  The
#     create verb writes the new snapshot into the ACTIVE store (the promoted
#     root's migrated .snapshots): a read-only btrfs snapshot of the RUNNING
#     root under <promoted>/.snapshots/<max+1>/snapshot plus the Snapper-
#     format info.xml, the top level remounted rw for the verb's window, the
#     count proven after, and the CONFIRM/decline outcomes identical to the
#     non-staged path.
# ---------------------------------------------------------------------------
build_staged_fixture
: > "$sandbox/commands.log"
staged_create_code="$(staged_env '@rollback-before-20260920-120000' \
    'ID 295 gen 1 top level 5 path @' "$staged_subvol_list")FAKE_NO_RUNNING_STORE=1; run_host_snapshots create"
staged_create="$(run_harness "$staged_create_code")"
grep -Fq 'SNAPSHOT_CREATE_RESULT=SUCCESS' <<<"$staged_create" \
    || { echo 'FAIL: the staged create did not succeed' >&2; printf '%s\n' "$staged_create" >&2; exit 1; }
[[ -d "$sandbox/top/@/.snapshots/3/snapshot" ]] \
    || { echo 'FAIL: the staged create did not write snapshot dir 3 (max+1)' >&2; exit 1; }
grep -Fq 'RUNNING-ORIG' "$sandbox/top/@/.snapshots/3/snapshot/etc/os-release" \
    || { echo 'FAIL: the staged create snapshot is not the RUNNING root' >&2; exit 1; }
[[ -f "$sandbox/top/@/.snapshots/3/info.xml" ]] \
    || { echo 'FAIL: the staged create did not write the info.xml' >&2; exit 1; }
grep -Fq '<type>single</type>' "$sandbox/top/@/.snapshots/3/info.xml" \
    || { echo 'FAIL: the staged info.xml lacks the single type' >&2; exit 1; }
grep -Fq '<num>3</num>' "$sandbox/top/@/.snapshots/3/info.xml" \
    || { echo 'FAIL: the staged info.xml lacks the correct num' >&2; exit 1; }
grep -Fq '<description>Boot Bitch manual snapshot</description>' "$sandbox/top/@/.snapshots/3/info.xml" \
    || { echo 'FAIL: the staged info.xml lacks the manual-snapshot description' >&2; exit 1; }
grep -Fq '<date>' "$sandbox/top/@/.snapshots/3/info.xml" \
    || { echo 'FAIL: the staged info.xml lacks the created date' >&2; exit 1; }
grep -Fq 'mount -o remount,rw' "$sandbox/commands.log" \
    || { echo 'FAIL: the staged create never remounted the top level rw' >&2; exit 1; }
if find "$sandbox/top/@/.snapshots/3/snapshot" -mindepth 1 -name 'fstab-*' -o -name '*outside*' | grep -q .; then
    echo 'FAIL: the staged create touched files outside the store' >&2
    exit 1
fi

# The decline path: a declined CONFIRM leaves the store untouched.
build_staged_fixture
staged_decline_code="$(staged_env '@rollback-before-20260920-120000' \
    'ID 295 gen 1 top level 5 path @' "$staged_subvol_list")FAKE_NO_RUNNING_STORE=1; confirm_snapshot_create() { return 1; }; run_host_snapshots create"
staged_decline="$(run_harness "$staged_decline_code")"
grep -Fq 'SNAPSHOT_CREATE_RESULT=DECLINED' <<<"$staged_decline" \
    || { echo 'FAIL: the staged decline was not reported' >&2; printf '%s\n' "$staged_decline" >&2; exit 1; }
[[ ! -e "$sandbox/top/@/.snapshots/3" ]] \
    || { echo 'FAIL: the staged decline still created snapshot 3' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 2e. F5 B1 (P3): the HOME-scope inspect + the D9 capability probes.  The
#     home row resolves through the home config's own store — scope-qualified,
#     never the root verb resolving a home row (the same numeric id exists in
#     BOTH stores) — the output shows the home context (no ROOT validation
#     verdict), and the missing-config/name-unknown states fail closed with
#     the honest reason.
# ---------------------------------------------------------------------------
build_home_host_fixture() {
    local top="$sandbox/top"
    rm -rf -- "$top" "${sandbox:?}/home"
    mkdir -p "$top/@/etc" "$top/@/.snapshots/1/snapshot/etc" \
        "$top/@home/.snapshots/2/snapshot/etc" \
        "$sandbox/home"/.snapshots/7/snapshot
    printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$top/@/etc/os-release"
    printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$top/@/etc/fstab"
    printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$top/@/.snapshots/1/snapshot/etc/os-release"
    printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$top/@/.snapshots/1/snapshot/etc/fstab"
    cat > "$top/@/.snapshots/1/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>root store snapshot</description>
</snapshot>
XML
    cat > "$top/@home/.snapshots/2/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>home store snapshot (home scope)</description>
</snapshot>
XML
    cat > "$sandbox/home"/.snapshots/7/info.xml <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>home store snapshot (home scope)</description>
</snapshot>
XML
}

# Round 230: defined here (before the 2f create fixtures drive it); the
# 2h enable fixtures reuse the same builder + env.  The missing-packages
# probe is stubbed (the sibling enable-verb fixtures' shape): the
# auto-enable flows never install through the guarded backends, whose
# profile the harness stubs, so a host without a real snapper binary
# must not fail them with "No detected guarded package-manager backend
# can install 'snapper'" (the Arch-rig test-side defect).
home_enable_env='FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; FAKE_HOME_CONFIG_RC=1; snapshot_enable_missing_packages() { :; }; run_host_command_isolated() { shift 4; snapper "$@"; }'
build_home_enable_fixture() {
    build_home_host_fixture
    # The fresh pre-enable state: NO home config/store (the F5 fixture's
    # store-rides-home shape is removed — the enable creates the sibling).
    rm -rf -- "$sandbox/top/@home/.snapshots" "$sandbox/home"/.snapshots
    printf '/dev/test-root / btrfs subvol=@ 0 1\n/dev/test-root /home btrfs subvol=@home 0 0\n' > "$sandbox/fstab"
    rm -rf -- "$sandbox/etc-snapper"
    rm -rf -- "$sandbox/top/@home-snapshots"
}

# 2e-1 (host): the home inspect body + the A/B discrimination.  Flag-on
# resolves the home row with the home context; flag-off routes the ROOT verb,
# which must NEVER resolve the home row (the same-id cross-store hazard).
build_home_host_fixture
home_inspect="$(run_harness 'FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; run_host_snapshots inspect --scope home 2')"
grep -Fq 'Home snapshot: 2' <<<"$home_inspect" \
    || { echo 'FAIL: the host home inspect did not anchor on the home snapshot' >&2; printf '%s\n' "$home_inspect" >&2; exit 1; }
grep -Fq 'OK: a /home subvolume snapshot' <<<"$home_inspect" \
    || { echo 'FAIL: the host home inspect lacks the home-scope validation' >&2; printf '%s\n' "$home_inspect" >&2; exit 1; }
if grep -Fq 'Root validation:' <<<"$home_inspect"; then
    echo 'FAIL: the home inspect emitted the ROOT validation verdict' >&2
    exit 1
fi
if root_inspect="$(run_harness 'FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; run_host_snapshots inspect 2' 2>&1)"; then
    echo 'FAIL: the root inspect resolved the home row (same-id cross-store hazard)' >&2
    printf '%s\n' "$root_inspect" >&2
    exit 1
fi
grep -Fq 'was not found' <<<"$root_inspect" \
    || { echo 'FAIL: the root inspect refusal is missing' >&2; printf '%s\n' "$root_inspect" >&2; exit 1; }

# 2e-2 (host): the fail-closed preflight reasons stay honest.
build_home_host_fixture
home_inspect_noconfig="$(run_harness 'FAKE_HOME_CONFIG_RC=1; run_host_snapshots inspect --scope home 2' 2>&1 || true)"
grep -Fq 'reason:no-snapper-home-config' <<<"$home_inspect_noconfig" \
    || { echo 'FAIL: the no-config home inspect did not name the honest reason' >&2; printf '%s\n' "$home_inspect_noconfig" >&2; exit 1; }
build_home_host_fixture
rm -rf -- "$sandbox/top/@home"
home_inspect_nameless="$(run_harness 'FAKE_HOME_FSTAB_RC=1; FAKE_HOME_MOUNT_RC=1; run_host_snapshots inspect --scope home 2' 2>&1 || true)"
grep -Fq 'reason:home-config-name-unknown' <<<"$home_inspect_nameless" \
    || { echo 'FAIL: the unknown-name home inspect did not name the honest reason' >&2; printf '%s\n' "$home_inspect_nameless" >&2; exit 1; }
build_home_host_fixture
home_inspect_nonnum="$(run_harness 'FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; run_host_snapshots inspect --scope home @home' 2>&1 || true)"
grep -Fq 'Only numeric Snapper snapshot ids' <<<"$home_inspect_nonnum" \
    || { echo 'FAIL: the non-numeric home inspect was not refused' >&2; printf '%s\n' "$home_inspect_nonnum" >&2; exit 1; }

# 2e-4 (D9, host): the home capability probe fails closed with the honest
# reasons and reports available only with the full ladder resolved (F5 B2:
# the pin check + the §8 /home-entry gate joined the probe).
build_home_host_fixture
home_probe_avail="$(run_harness 'RUNNING_HOST_MODE=1; FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; FAKE_HOME_FSTAB_SUBVOL=@home; host_home_snapshot_rollback_unavailable_reason && printf "AVAILABLE\n"')"
grep -Fq 'AVAILABLE' <<<"$home_probe_avail" \
    || { echo 'FAIL: the host home probe did not report available' >&2; printf '%s\n' "$home_probe_avail" >&2; exit 1; }
if grep -q '^reason:' <<<"$home_probe_avail"; then
    echo 'FAIL: the host home probe printed a reason while available' >&2
    exit 1
fi
# Round 236 (M4-2): the probe publishes the reason through the
# HOST_HOME_SNAPSHOT_ROLLBACK_REASON global (the target twin's pattern), so
# the harness code strings print the global after the call.
build_home_host_fixture
home_probe_noconfig="$(run_harness 'RUNNING_HOST_MODE=1; FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; FAKE_HOME_CONFIG_RC=1; host_home_snapshot_rollback_unavailable_reason || true; printf "%s\n" "${HOST_HOME_SNAPSHOT_ROLLBACK_REASON:-}"' 2>&1 || true)"
grep -Fq 'reason:no-snapper-home-config' <<<"$home_probe_noconfig" \
    || { echo 'FAIL: the no-config host home probe reason is missing' >&2; printf '%s\n' "$home_probe_noconfig" >&2; exit 1; }
build_home_host_fixture
rm -rf -- "$sandbox/top/@home"
home_probe_nameless="$(run_harness 'RUNNING_HOST_MODE=1; FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=home; host_home_snapshot_rollback_unavailable_reason || true; printf "%s\n" "${HOST_HOME_SNAPSHOT_ROLLBACK_REASON:-}"' 2>&1 || true)"
grep -Fq 'reason:home-config-name-unknown' <<<"$home_probe_nameless" \
    || { echo 'FAIL: the contradicting-name host home probe reason is missing' >&2; printf '%s\n' "$home_probe_nameless" >&2; exit 1; }
# D10 (the Sparky ext4-home honesty): a /home entry that resolves no Btrfs
# subvolume names the honest non-enable-able reason, never the misleading
# no-snapper-home-config.
build_home_host_fixture
printf '/dev/test-root /home ext4 defaults 0 0\n' > "$sandbox/home-fstab-ext4"
home_probe_ext4="$(run_harness "RUNNING_HOST_MODE=1; FAKE_HOME_FSTAB_RC=1; FAKE_HOME_MOUNT_RC=1; FAKE_HOME_SCOPE_FSTAB=\"$sandbox/home-fstab-ext4\"; host_home_snapshot_rollback_unavailable_reason || true; printf '%s\n' \"\${HOST_HOME_SNAPSHOT_ROLLBACK_REASON:-}\"" 2>&1 || true)"
grep -Fq 'reason:home-not-btrfs' <<<"$home_probe_ext4" \
    || { echo 'FAIL: the ext4-/home host home probe did not name the honest reason' >&2; printf '%s\n' "$home_probe_ext4" >&2; exit 1; }
build_home_host_fixture
home_probe_nostore="$(run_harness 'RUNNING_HOST_MODE=1; FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; FAKE_NO_RUNNING_HOME_STORE=1; host_home_snapshot_rollback_unavailable_reason || true; printf "%s\n" "${HOST_HOME_SNAPSHOT_ROLLBACK_REASON:-}"' 2>&1 || true)"
grep -Fq 'reason:no-home-snapshot-store' <<<"$home_probe_nostore" \
    || { echo 'FAIL: the missing-store host home probe reason is missing' >&2; printf '%s\n' "$home_probe_nostore" >&2; exit 1; }
# F5 B2 (P5): the pin failure + the §8 missing-entry gate (the honest
# rollback-only refusals the create/delete verbs never consume).
build_home_host_fixture
home_probe_pinned="$(run_harness 'RUNNING_HOST_MODE=1; FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; FAKE_HOME_SUBVOLID_RC=0; host_home_snapshot_rollback_unavailable_reason || true; printf "%s\n" "${HOST_HOME_SNAPSHOT_ROLLBACK_REASON:-}"' 2>&1 || true)"
grep -Fq 'reason:home-subvolid-pinned' <<<"$home_probe_pinned" \
    || { echo 'FAIL: the pinned host home probe reason is missing' >&2; printf '%s\n' "$home_probe_pinned" >&2; exit 1; }
build_home_host_fixture
home_probe_nofstab="$(run_harness 'RUNNING_HOST_MODE=1; FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; FAKE_HOME_FSTAB_SUBVOL_RC=1; host_home_snapshot_rollback_unavailable_reason || true; printf "%s\n" "${HOST_HOME_SNAPSHOT_ROLLBACK_REASON:-}"' 2>&1 || true)"
grep -Fq 'reason:home-fstab-entry-missing' <<<"$home_probe_nofstab" \
    || { echo 'FAIL: the missing-/home-entry host home probe reason is missing' >&2; printf '%s\n' "$home_probe_nofstab" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 2f. F5 B1 (P4): the HOME create/delete verbs.  The verbs run the home
#     Snapper configuration's own semantics (snapper -c home) natively, the
#     preflights fail closed with the home reasons, ONE round-134 CONFIRM
#     names the home scope, the info.xml-count post-proof gates the success,
#     and the scope-qualified result markers carry the outcome.
# ---------------------------------------------------------------------------
home_refuse() {
    local label="$1" code="$2" needle="$3" output
    build_home_host_fixture
    if output="$(run_harness "$code" 2>&1)"; then
        echo "FAIL: $label was accepted" >&2
        printf '%s\n' "$output" >&2
        exit 1
    fi
    grep -Fq "$needle" <<<"$output" \
        || { echo "FAIL: $label refusal reason is missing '$needle'" >&2; printf '%s\n' "$output" >&2; exit 1; }
}

# 2f-1: the home create success — the mock snapper writes the fixture store
# (max+1), the info.xml-count post-proof verifies, and the scope-qualified
# marker + the unchanged map-key change status land.
build_home_host_fixture
home_create="$(run_harness 'FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; run_host_command_isolated() { shift 4; snapper "$@"; }; run_host_snapshots create --scope home')"
grep -Fq 'SNAPSHOT_CREATE_RESULT_HOME=SUCCESS' <<<"$home_create" \
    || { echo 'FAIL: the home create did not succeed' >&2; printf '%s\n' "$home_create" >&2; exit 1; }
[[ -f "$sandbox/home"/.snapshots/8/info.xml ]] \
    || { echo 'FAIL: the home create did not write snapshot 8 (max+1)' >&2; exit 1; }
grep -Fq '<description>Boot Bitch manual home snapshot</description>' "$sandbox/home"/.snapshots/8/info.xml \
    || { echo 'FAIL: the home info.xml lacks the home description' >&2; exit 1; }
grep -Fq 'Repair change status snapshots-create: changed' <<<"$home_create" \
    || { echo 'FAIL: the home create change status is missing' >&2; printf '%s\n' "$home_create" >&2; exit 1; }
if grep -Fq 'SNAPSHOT_CREATE_RESULT=SUCCESS' <<<"$home_create"; then
    echo 'FAIL: the home create emitted the ROOT result marker' >&2
    exit 1
fi
[[ -f "$sandbox/top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the home create disturbed the root store' >&2; exit 1; }

# 2f-2: the home create decline (the round-134 channel) — the HOME marker,
# nothing created.
build_home_host_fixture
home_create_decline="$(run_harness 'FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; confirm_home_snapshot_create() { return 1; }; run_host_snapshots create --scope home')"
grep -Fq 'SNAPSHOT_CREATE_RESULT_HOME=DECLINED' <<<"$home_create_decline" \
    || { echo 'FAIL: the home create decline was not reported' >&2; printf '%s\n' "$home_create_decline" >&2; exit 1; }
[[ ! -e "$sandbox/home"/.snapshots/8 ]] \
    || { echo 'FAIL: the home create decline still created snapshot 8' >&2; exit 1; }

# 2f-3: the home create preflight refusals (the honest reasons).  Round 230
# (the auto-enable ruling): a proven-missing home config or home store
# auto-provisions through the D10 machinery (2f-1b/2f-1c below), so the
# refusals name only the unenableable shapes — an unresolvable home scope,
# a scope whose /home has no usable btrfs entry, the concurrent-snapper
# gate and the package lock.
home_refuse 'home create with unknown name' \
    "rm -rf \"$sandbox/top/@home\"; FAKE_HOME_FSTAB_RC=1; FAKE_HOME_MOUNT_RC=1; run_host_snapshots create --scope home" \
    'reason:home-config-name-unknown'
home_refuse 'home create auto-enable without a usable btrfs /home entry' \
    'FAKE_HOME_CONFIG_RC=1; run_host_snapshots create --scope home' \
    'reason:home-fstab-entry-missing'
home_refuse 'home create with concurrent snapper' \
    'FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; FAKE_SNAPPER_PROC_RC=0; run_host_snapshots create --scope home' \
    'reason:snapper-running'
home_refuse 'home create with package lock' \
    'FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; FAKE_PKG_GATE_RC=1; run_host_snapshots create --scope home' \
    'package manager'
home_refuse 'home delete without config' \
    'FAKE_HOME_CONFIG_RC=1; run_host_snapshots delete --scope home 7' \
    'reason:no-snapper-home-config'
# Round 236 (the home-undo cleanup): a `/home` rollback-backup name is now a
# valid deletable id (routed to the top-level undo arm), so the refusal checks
# a name that is NEITHER numeric NOR a rollback-backup name — the -failed-
# tombstone (never a deletable undo point).
home_refuse 'home delete of a non-deletable id' \
    'FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; run_host_snapshots delete --scope home @home-rollback-failed-20260101-000000' \
    'reason:snapshot-delete-invalid-id'

# 2f-1b (round 230, the auto-enable): a scope with NO home config and NO
# home store auto-provisions through the D10 machinery inside the SAME
# create request (ONE CONFIRM names the combined flow) — the config, the
# top-level sibling store and the manual snapshot all land, and the root
# store stays untouched.
build_home_enable_fixture
home_create_autoenable="$(run_harness "$home_enable_env; run_host_snapshots create --scope home")"
grep -Fq 'SNAPSHOT_CREATE_RESULT_HOME=SUCCESS' <<<"$home_create_autoenable" \
    || { echo 'FAIL: the home create auto-enable did not succeed' >&2; printf '%s\n' "$home_create_autoenable" >&2; exit 1; }
grep -Fq 'SUBVOLUME="/home"' "$sandbox/etc-snapper/home" \
    || { echo 'FAIL: the home create auto-enable did not create the home config' >&2; exit 1; }
[[ -f "$sandbox/top/@home-snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the home create auto-enable did not write the manual snapshot into the sibling store' >&2; exit 1; }
grep -Fq '<description>Boot Bitch manual home snapshot</description>' "$sandbox/top/@home-snapshots/1/info.xml" \
    || { echo 'FAIL: the home create auto-enable snapshot lacks the manual description' >&2; exit 1; }
grep -Fq 'subvol=@home-snapshots' "$sandbox/fstab" \
    || { echo 'FAIL: the home create auto-enable did not write the sibling-store fstab entry' >&2; exit 1; }
grep -Fq 'Repair change status snapshots-create: changed' <<<"$home_create_autoenable" \
    || { echo 'FAIL: the home create auto-enable change status is missing' >&2; printf '%s\n' "$home_create_autoenable" >&2; exit 1; }
if grep -Fq 'SNAPSHOT_CREATE_RESULT=SUCCESS' <<<"$home_create_autoenable"; then
    echo 'FAIL: the home create auto-enable emitted the ROOT result marker' >&2
    exit 1
fi
[[ -f "$sandbox/top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the home create auto-enable disturbed the root store' >&2; exit 1; }

# 2f-1c (round 230, the auto-enable decline): the ONE CONFIRM declined —
# the config/store/snapshot are all left uncreated (the combined flow is
# one transaction).
build_home_enable_fixture
home_create_autoenable_decline="$(run_harness "$home_enable_env; confirm_home_snapshot_create() { return 1; }; run_host_snapshots create --scope home")"
grep -Fq 'SNAPSHOT_CREATE_RESULT_HOME=DECLINED' <<<"$home_create_autoenable_decline" \
    || { echo 'FAIL: the home create auto-enable decline was not reported' >&2; printf '%s\n' "$home_create_autoenable_decline" >&2; exit 1; }
[[ ! -e "$sandbox/etc-snapper/home" && ! -e "$sandbox/top/@home-snapshots" ]] \
    || { echo 'FAIL: the home create auto-enable decline still created the config/store' >&2; exit 1; }
if grep -Fq "/home"/.snapshots "$sandbox/fstab"; then
    echo 'FAIL: the home create auto-enable decline still touched the fstab' >&2
    exit 1
fi

# 2f-1d (round 230, the auto-enable failure revert): the manual snapshot
# fails after the auto-enable — the no-silent-partial contract reverts the
# fstab, the sibling store and the created config.
build_home_enable_fixture
cp -- "$sandbox/fstab" "$sandbox/fstab.before"
home_create_autoenable_countfail="$(run_harness "$home_enable_env; FAKE_HOME_SNAPPER_CREATE_RC=1; run_host_snapshots create --scope home" 2>&1 || true)"
grep -Fq 'snapper failed to create the manual home snapshot' <<<"$home_create_autoenable_countfail" \
    || { echo 'FAIL: the home create auto-enable snapshot failure was not reported' >&2; printf '%s\n' "$home_create_autoenable_countfail" >&2; exit 1; }
diff -q "$sandbox/fstab.before" "$sandbox/fstab" >/dev/null \
    || { echo 'FAIL: the home create auto-enable snapshot failure did not restore the fstab' >&2; exit 1; }
[[ ! -e "$sandbox/top/@home-snapshots" && ! -e "$sandbox/etc-snapper/home" ]] \
    || { echo 'FAIL: the home create auto-enable snapshot failure left the created store/config behind' >&2; exit 1; }

# 2f-4: the A/B (round 5) — flag-off routes the ROOT verb's own
# auto-enable (the root store-only machinery), flag-on routes the HOME
# verb's auto-enable (the home machinery).  The flag-off shape drives the
# config-without-store state with a failing store creation: the NAMED
# store-creation failure fires and snapper never runs — the raw snapper
# IO error can never reach the user.  The config side of the premise is
# PINNED by the fake-snapper fixture env (the config-proof seam + the
# sandbox config file) — never the host's real /etc/snapper/configs/root,
# which exists on the TUXEDO host and is absent on Alpine (the abuild
# check's 2f-4 premise gap: without the pin the guest routed into the
# create-config branch and died on the unset FAKE_ROOT_CONFIGS_FILE).
build_home_host_fixture
mkdir -p "$sandbox/etc-snapper/configs"
printf 'SUBVOLUME="/"\nFSTYPE="btrfs"\n' > "$sandbox/etc-snapper/configs/root"
: > "$sandbox/commands.log"
root_create_route="$(run_harness 'FAKE_NO_RUNNING_STORE=1; FAKE_HOME_CONFIG_RC=1; snapshot_enable_missing_packages() { :; }; run_host_command_isolated() { shift 4; "$@"; }; btrfs() { case "${2:-}" in create) return 1 ;; esac; return 0; }; run_host_snapshots create' 2>&1 || true)"
grep -Fq 'Creating the missing .snapshots store failed' <<<"$root_create_route" \
    || { echo 'FAIL: the flag-off create did not route the ROOT verb auto-enable' >&2; printf '%s\n' "$root_create_route" >&2; exit 1; }
if grep -Fq 'SNAPSHOT_CREATE_RESULT_HOME' <<<"$root_create_route"; then
    echo 'FAIL: the flag-off create emitted the HOME marker' >&2
    exit 1
fi
if grep -Fq 'is not a btrfs subvolume' <<<"$root_create_route"; then
    echo 'FAIL: the flag-off create leaked the raw snapper IO error' >&2
    exit 1
fi
build_home_host_fixture
printf '/dev/test-root / btrfs subvol=@ 0 1\n/dev/test-root /home btrfs subvol=@home 0 0\n' > "$sandbox/fstab"
home_create_route="$(run_harness 'FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; FAKE_NO_RUNNING_HOME_STORE=1; snapshot_enable_missing_packages() { :; }; run_host_command_isolated() { shift 4; snapper "$@"; }; run_host_snapshots create --scope home' 2>&1 || true)"
grep -Fq 'SNAPSHOT_CREATE_RESULT_HOME=SUCCESS' <<<"$home_create_route" \
    || { echo 'FAIL: the flag-on create did not route the HOME verb auto-enable' >&2; printf '%s\n' "$home_create_route" >&2; exit 1; }
build_home_host_fixture
root_delete_route="$(run_harness 'FAKE_NO_RUNNING_STORE=1; FAKE_HOME_CONFIG_RC=1; run_host_snapshots delete 7' 2>&1 || true)"
grep -Fq 'reason:no-snapshot-store' <<<"$root_delete_route" \
    || { echo 'FAIL: the flag-off delete did not route the ROOT verb' >&2; printf '%s\n' "$root_delete_route" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 2j. Round 230 (the store-state single truth): the ROOT/HOME store-state
#     probes the create gates consume — the config/store facts per scope,
#     probed read-only (the diagnostics' evidence lines use the same
#     probes).  The root probe reads the scope root prefix (a sandbox
#     fixture here, the mounted target root / the live host root in the
#     real flows); the home probe reads the config gate + the live store
#     path seams.
# ---------------------------------------------------------------------------
build_home_host_fixture
mkdir -p "$sandbox/root-fixture/etc/snapper/configs" "$sandbox/root-fixture/.snapshots"
printf 'SUBVOLUME="/"\nFSTYPE="btrfs"\n' > "$sandbox/root-fixture/etc/snapper/configs/root"
root_state_ok="$(run_harness "RUNNING_HOST_MODE=1; snapshot_root_store_state \"$sandbox/root-fixture\"")"
grep -Fqx 'ok' <<<"$root_state_ok" \
    || { echo 'FAIL: the root store-state probe did not report ok for a config+store' >&2; printf '%s\n' "$root_state_ok" >&2; exit 1; }
rm -rf -- "$sandbox/root-fixture/.snapshots"
root_state_nostore="$(run_harness "RUNNING_HOST_MODE=1; snapshot_root_store_state \"$sandbox/root-fixture\"")"
grep -Fqx 'reason:no-snapshot-store' <<<"$root_state_nostore" \
    || { echo 'FAIL: the root store-state probe did not name the missing store' >&2; printf '%s\n' "$root_state_nostore" >&2; exit 1; }
rm -f -- "$sandbox/root-fixture/etc/snapper/configs/root"
root_state_noconfig="$(run_harness "RUNNING_HOST_MODE=1; snapshot_root_store_state \"$sandbox/root-fixture\"")"
grep -Fqx 'reason:no-snapper-root-config' <<<"$root_state_noconfig" \
    || { echo 'FAIL: the root store-state probe did not name the missing config' >&2; printf '%s\n' "$root_state_noconfig" >&2; exit 1; }
# The target-mode probe fails closed (unknown) with no mounted root — never
# a recovery-host read.
root_state_unmounted="$(run_harness 'RUNNING_HOST_MODE=0; TARGET_ROOT=""; snapshot_root_store_state ""')"
grep -Fqx 'unknown' <<<"$root_state_unmounted" \
    || { echo 'FAIL: the unmounted-root store-state probe did not fail closed with unknown' >&2; printf '%s\n' "$root_state_unmounted" >&2; exit 1; }
# The home twin: ok / missing-config / missing-store through the seams.
build_home_host_fixture
home_state_ok="$(run_harness 'RUNNING_HOST_MODE=1; FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; snapshot_home_store_state')"
grep -Fqx 'ok' <<<"$home_state_ok" \
    || { echo 'FAIL: the home store-state probe did not report ok' >&2; printf '%s\n' "$home_state_ok" >&2; exit 1; }
home_state_noconfig="$(run_harness 'RUNNING_HOST_MODE=1; FAKE_HOME_CONFIG_RC=1; snapshot_home_store_state')"
grep -Fqx 'reason:no-snapper-home-config' <<<"$home_state_noconfig" \
    || { echo 'FAIL: the home store-state probe did not name the missing config' >&2; printf '%s\n' "$home_state_noconfig" >&2; exit 1; }
home_state_nostore="$(run_harness 'RUNNING_HOST_MODE=1; FAKE_HOME_CONFIG_RC=0; FAKE_NO_RUNNING_HOME_STORE=1; snapshot_home_store_state')"
grep -Fqx 'reason:no-home-snapshot-store' <<<"$home_state_nostore" \
    || { echo 'FAIL: the home store-state probe did not name the missing store' >&2; printf '%s\n' "$home_state_nostore" >&2; exit 1; }
# Round 230 (F1, the pair completion): a PLAIN-DIRECTORY home store
# mountpoint (the config present, the store path not a subvolume) reports
# the honest plain-dir state, never a lying ok.  The mountpoint's own
# three-way proof is pinned to the not-a-subvolume answer (the same
# FAKE_SUBVOL_SHOW_FAIL_PATH seam the root fixture uses) so the REAL
# re-proof runs behaviorally.
build_home_host_fixture
mkdir -p "$sandbox/home"/.snapshots
home_state_plain="$(FAKE_SUBVOL_SHOW_FAIL_PATH="$sandbox/home"/.snapshots \
    run_harness 'RUNNING_HOST_MODE=1; FAKE_HOME_CONFIG_RC=0; FAKE_NO_RUNNING_HOME_STORE=1; FAKE_HOME_STORE_MOUNT_PRESENT=1; snapshot_home_store_state')"
grep -Fqx 'reason:snapshot-store-plain-dir' <<<"$home_state_plain" \
    || { echo 'FAIL: the plain-directory home store did not report the honest plain-dir state' >&2; printf '%s\n' "$home_state_plain" >&2; exit 1; }
# S7-1 (the seventh-pass boundary): the home twin's three-way proof — a
# host btrfs that RESOLVES but cannot EXECUTE (exit 126, the
# foreign/non-executable class) reports the honest `unknown`, never a
# plain-dir verdict on an unprovable store.  The A/B control proves the
# discriminator is the exec-failing tool alone (the pinned not-a-subvolume
# above stays plain-dir; the executable tool keeps the subvolume ok).
mkdir -p "$sandbox/brokenbin"
cat > "$sandbox/brokenbin/btrfs" <<'MOCK'
#!/usr/bin/env bash
exit 126
MOCK
chmod +x "$sandbox/brokenbin/btrfs"
home_state_execfail="$(FAKE_SUBVOL_SHOW_FAIL_PATH="$sandbox/home"/.snapshots \
    run_harness 'RUNNING_HOST_MODE=1; PATH="'"$sandbox/brokenbin"':$PATH"; export PATH; FAKE_HOME_CONFIG_RC=0; FAKE_NO_RUNNING_HOME_STORE=1; FAKE_HOME_STORE_MOUNT_PRESENT=1; snapshot_home_store_state')"
grep -Fqx 'unknown' <<<"$home_state_execfail" \
    || { echo 'FAIL: S7-1 — the home store-state twin reported a plain-dir verdict through the exec-failing tool' >&2; printf '%s\n' "$home_state_execfail" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 2k. Round 230 (F1/F2 — the adversarial follow-up): the SUBVOLUME-PROOF
#     store truth (the plain-directory placeholder is the missing-store
#     class, never a lying ok), the plain-directory replacement + the
#     named refusal, the stale SNAPPER_CONFIGS registry reconciliation +
#     revert, and the mount-info isolation wrapper A/B (the recovery host's
#     mount table can never leak into the chrooted snapper).
# ---------------------------------------------------------------------------
# 2k-1 (F1, the truth line): a plain-directory .snapshots next to a shipped
# config reports the honest plain-dir state, never ok.
mkdir -p "$sandbox/root-fixture/.snapshots" "$sandbox/root-fixture/etc/snapper/configs"
printf 'SUBVOLUME="/"\nFSTYPE="btrfs"\n' > "$sandbox/root-fixture/etc/snapper/configs/root"
root_state_plain="$(FAKE_SUBVOL_SHOW_FAIL_PATH="$sandbox/root-fixture/.snapshots" \
    run_harness "RUNNING_HOST_MODE=1; snapshot_root_store_state \"$sandbox/root-fixture\"")"
grep -Fqx 'reason:snapshot-store-plain-dir' <<<"$root_state_plain" \
    || { echo 'FAIL: the plain-directory store did not report the honest plain-dir state' >&2; printf '%s\n' "$root_state_plain" >&2; exit 1; }
# The same fixture WITHOUT the plain-dir pin stays ok (the subvolume model).
root_state_ok_2="$(run_harness "RUNNING_HOST_MODE=1; snapshot_root_store_state \"$sandbox/root-fixture\"")"
grep -Fqx 'ok' <<<"$root_state_ok_2" \
    || { echo 'FAIL: the subvolume store shape no longer reports ok' >&2; printf '%s\n' "$root_state_ok_2" >&2; exit 1; }

# 2k-1b (S7-1, the seventh-pass boundary): the THREE-way proof on the
# pre-CONFIRM shape + the diagnostic store-state — a scope btrfs that
# RESOLVES but cannot EXECUTE (exit 126, the foreign/non-executable class)
# on a REAL store yields dir-unverified / unknown, never a plain-dir
# verdict.  The A/B controls prove the discriminator is the exec-failing
# tool alone: the tool-less shape is dir-unverified, the executable tool
# proves the subvolume.
rm -rf -- "$sandbox/s71-root"
mkdir -p "$sandbox/s71-root/etc/snapper/configs" "$sandbox/s71-root/.snapshots/1/snapshot"
printf 'SUBVOLUME="/"\nFSTYPE="btrfs"\n' > "$sandbox/s71-root/etc/snapper/configs/root"
printf '<snapshot><type>single</type></snapshot>\n' > "$sandbox/s71-root/.snapshots/1/info.xml"
printf 'user data\n' > "$sandbox/s71-root/.snapshots/1/snapshot/keep-me"
mkdir -p "$sandbox/s71-root/usr/sbin"
printf '#!/bin/sh\nexit 126\n' > "$sandbox/s71-root/usr/sbin/btrfs"
chmod +x "$sandbox/s71-root/usr/sbin/btrfs"
s71_env='RUNNING_HOST_MODE=0; TARGET_ROOT="'"$sandbox/s71-root"'";'
s71_shape="$(run_harness "$s71_env snapshot_store_shape \"\$TARGET_ROOT/.snapshots\"")"
grep -Fqx 'dir-unverified' <<<"$s71_shape" \
    || { echo 'FAIL: S7-1 — the shape verdict on a real store + exec-failing scope tool is not dir-unverified' >&2; printf '%s\n' "$s71_shape" >&2; exit 1; }
s71_preflight="$(run_harness "$s71_env snapshot_store_plain_dir_preflight \"\$TARGET_ROOT\"; echo preflight-rc=\$?")"
grep -Fqx 'preflight-rc=0' <<<"$s71_preflight" \
    || { echo 'FAIL: S7-1 — the pre-CONFIRM preflight refused a real store through the exec-failing tool' >&2; printf '%s\n' "$s71_preflight" >&2; exit 1; }
grep -Fqx 'SNAPSHOT_STORE_SHAPE=dir-unverified' < <(run_harness "$s71_env snapshot_store_plain_dir_preflight \"\$TARGET_ROOT\"; printf 'SNAPSHOT_STORE_SHAPE=%s\n' \"\$SNAPSHOT_STORE_SHAPE\"") \
    || { echo 'FAIL: S7-1 — the preflight did not publish the dir-unverified verdict' >&2; exit 1; }
if grep -Fq 'reason:snapshot-store-plain-dir' <<<"$s71_preflight"; then
    echo 'FAIL: S7-1 — the preflight emitted the plain-dir refusal through the exec-failing tool' >&2
    printf '%s\n' "$s71_preflight" >&2
    exit 1
fi
s71_state="$(run_harness "$s71_env snapshot_root_store_state \"\$TARGET_ROOT\"")"
grep -Fqx 'unknown' <<<"$s71_state" \
    || { echo 'FAIL: S7-1 — the diagnostic store-state is not the honest unknown on the exec-failing tool' >&2; printf '%s\n' "$s71_state" >&2; exit 1; }
# Control A: the tool-less target keeps dir-unverified (the shape does not
# regress to a plain-dir verdict without the tool).
rm -f -- "$sandbox/s71-root/usr/sbin/btrfs"
s71_tool_less="$(run_harness "$s71_env snapshot_store_shape \"\$TARGET_ROOT/.snapshots\"")"
grep -Fqx 'dir-unverified' <<<"$s71_tool_less" \
    || { echo 'FAIL: S7-1 control — the tool-less shape is not dir-unverified' >&2; printf '%s\n' "$s71_tool_less" >&2; exit 1; }
# Control B: the executable target tool proves the subvolume.
install_target_btrfs_stub "$sandbox/s71-root"
s71_exec="$(run_harness "$s71_env snapshot_store_shape \"\$TARGET_ROOT/.snapshots\"")"
grep -Fqx 'subvolume' <<<"$s71_exec" \
    || { echo 'FAIL: S7-1 control — the executable-tool shape is not subvolume' >&2; printf '%s\n' "$s71_exec" >&2; exit 1; }
[[ -f "$sandbox/s71-root/.snapshots/1/snapshot/keep-me" ]] \
    || { echo 'FAIL: S7-1 — the real store was disturbed by the shape probes' >&2; exit 1; }

# 2k-2 (F1, the auto-enable replacement): a config with an EMPTY
# plain-directory store routes the mutation core through the replacement —
# the placeholder is moved aside (preserved, never deleted), the real store
# lands at the path, and no raw snapper IO error can appear.  The target
# root carries its own btrfs stub (the step-2 verification reads the SCOPE's
# tool).
mkdir -p "$sandbox/target-root/etc/snapper/configs" "$sandbox/target-root/.snapshots"
printf 'SUBVOLUME="/"\nFSTYPE="btrfs"\n' > "$sandbox/target-root/etc/snapper/configs/root"
install_target_btrfs_stub "$sandbox/target-root"
: > "$sandbox/commands.log"
plain_replace_out="$(FAKE_SUBVOL_SHOW_FAIL_PATH="$sandbox/target-root/.snapshots" \
    FAKE_ROOT_SNAPSHOTS_DIR="$sandbox/target-root/.snapshots" \
    run_harness "RUNNING_HOST_MODE=0; TARGET_ROOT=\"$sandbox/target-root\"; SESSION_DIR=\"$sandbox/session\"; mkdir -p \"\$SESSION_DIR\"; SESSION_LOG=\"\$SESSION_DIR/session.log\"; : > \"\$SESSION_LOG\"; run_selected_chroot() { shift 4; \"\$@\"; }; run_chroot_snapper_isolated() { shift 4; \"\$@\"; }; snapshot_enable_missing_packages() { :; }; snapshot_config_mutation_core \"\$TARGET_ROOT\"")"
[[ -d "$sandbox/target-root/.snapshots" ]] \
    || { echo 'FAIL: the plain-dir auto-enable did not create the store' >&2; printf '%s\n' "$plain_replace_out" >&2; exit 1; }
compgen -G "$sandbox/target-root/.snapshots.plain-backup-*" >/dev/null \
    || { echo 'FAIL: the empty plain-directory placeholder was not moved aside (preserved)' >&2; printf '%s\n' "$plain_replace_out" >&2; exit 1; }
grep -Fq 'msg:snapshot-store-plain-dir-moved-aside' <<<"$plain_replace_out" \
    || { echo 'FAIL: the moved-aside replacement was not reported' >&2; printf '%s\n' "$plain_replace_out" >&2; exit 1; }
if grep -Fq 'is not a btrfs subvolume' <<<"$plain_replace_out"; then
    echo 'FAIL: the plain-dir auto-enable leaked the raw snapper IO error' >&2
    exit 1
fi

# 2k-3 (F1, the named refusal): a NON-EMPTY plain-directory store is the
# user's data — the refusal names it and nothing is moved or deleted.
rm -rf -- "$sandbox/target-root"
mkdir -p "$sandbox/target-root/etc/snapper/configs" "$sandbox/target-root/.snapshots"
printf 'SUBVOLUME="/"\nFSTYPE="btrfs"\n' > "$sandbox/target-root/etc/snapper/configs/root"
install_target_btrfs_stub "$sandbox/target-root"
printf 'user data\n' > "$sandbox/target-root/.snapshots/keep-me"
plain_refuse_out="$(FAKE_SUBVOL_SHOW_FAIL_PATH="$sandbox/target-root/.snapshots" \
    run_harness "RUNNING_HOST_MODE=0; TARGET_ROOT=\"$sandbox/target-root\"; SESSION_DIR=\"$sandbox/session\"; mkdir -p \"\$SESSION_DIR\"; SESSION_LOG=\"\$SESSION_DIR/session.log\"; : > \"\$SESSION_LOG\"; run_selected_chroot() { shift 4; \"\$@\"; }; run_chroot_snapper_isolated() { shift 4; \"\$@\"; }; snapshot_enable_missing_packages() { :; }; snapshot_config_mutation_core \"\$TARGET_ROOT\"" 2>&1 || true)"
grep -Fq 'reason:snapshot-store-plain-dir' <<<"$plain_refuse_out" \
    || { echo 'FAIL: the non-empty plain-directory store was not refused with the named reason' >&2; printf '%s\n' "$plain_refuse_out" >&2; exit 1; }
[[ -f "$sandbox/target-root/.snapshots/keep-me" ]] \
    || { echo 'FAIL: the non-empty plain-directory store was disturbed' >&2; exit 1; }
if compgen -G "$sandbox/target-root/.snapshots.plain-backup-*" >/dev/null; then
    echo 'FAIL: the non-empty plain-directory store was moved aside' >&2
    exit 1
fi

# 2k-4 (F2a, the registry reconciliation): a stale SNAPPER_CONFIGS="root home"
# registry with the root config FILE absent is reconciled BEFORE create-config
# (the mock snapper logs the registry state it sees — the ordering proof), the
# root entry is removed, and the enable completes.
rm -rf -- "$sandbox/target-root"
mkdir -p "$sandbox/target-root/etc/snapper/configs" "$sandbox/target-root/etc/sysconfig"
printf 'SUBVOLUME="/home"\nFSTYPE="btrfs"\n' > "$sandbox/target-root/etc/snapper/configs/home"
printf 'SNAPPER_CONFIGS="root home"\n' > "$sandbox/target-root/etc/sysconfig/snapper"
: > "$sandbox/commands.log"
registry_out="$(FAKE_ROOT_CONFIGS_FILE="$sandbox/target-root/etc/snapper/configs/root" \
    FAKE_ROOT_SNAPSHOTS_DIR="$sandbox/target-root/.snapshots" \
    FAKE_ROOT_REGISTRY_FILE="$sandbox/target-root/etc/sysconfig/snapper" \
    run_harness "RUNNING_HOST_MODE=0; TARGET_ROOT=\"$sandbox/target-root\"; SESSION_DIR=\"$sandbox/session\"; mkdir -p \"\$SESSION_DIR\"; SESSION_LOG=\"\$SESSION_DIR/session.log\"; : > \"\$SESSION_LOG\"; run_selected_chroot() { shift 4; \"\$@\"; }; run_chroot_snapper_isolated() { shift 4; \"\$@\"; }; snapshot_enable_missing_packages() { :; }; snapshot_config_mutation_core \"\$TARGET_ROOT\"")"
grep -Fq 'msg:snapshot-config-registry-reconciled' <<<"$registry_out" \
    || { echo 'FAIL: the stale registry reconciliation was not reported' >&2; printf '%s\n' "$registry_out" >&2; exit 1; }
grep -Fqx 'SNAPPER_CONFIGS="home"' "$sandbox/target-root/etc/sysconfig/snapper" \
    || { echo 'FAIL: the stale root registry entry was not removed' >&2; cat "$sandbox/target-root/etc/sysconfig/snapper" >&2; exit 1; }
grep -Fq 'snapper-root-create-config registry=[SNAPPER_CONFIGS="home"]' "$sandbox/commands.log" \
    || { echo 'FAIL: create-config saw the stale registry (the reconciliation did not precede it)' >&2; cat "$sandbox/commands.log" >&2; exit 1; }
[[ -f "$sandbox/target-root/etc/snapper/configs/root" && -d "$sandbox/target-root/.snapshots" ]] \
    || { echo 'FAIL: the enable did not complete after the reconciliation' >&2; exit 1; }

# 2k-5 (F2a, the revert): a create-config FAILURE restores the reconciled
# registry byte-identically (the no-silent-partial contract).
rm -rf -- "$sandbox/target-root"
mkdir -p "$sandbox/target-root/etc/snapper/configs" "$sandbox/target-root/etc/sysconfig"
printf 'SUBVOLUME="/home"\nFSTYPE="btrfs"\n' > "$sandbox/target-root/etc/snapper/configs/home"
printf 'SNAPPER_CONFIGS="root home"\n' > "$sandbox/target-root/etc/sysconfig/snapper"
registry_revert_out="$(FAKE_ROOT_CONFIGS_FILE="$sandbox/target-root/etc/snapper/configs/root" \
    FAKE_ROOT_SNAPSHOTS_DIR="$sandbox/target-root/.snapshots" \
    FAKE_ROOT_REGISTRY_FILE="$sandbox/target-root/etc/sysconfig/snapper" \
    FAKE_ROOT_CREATE_CONFIG_RC=1 \
    run_harness "RUNNING_HOST_MODE=0; TARGET_ROOT=\"$sandbox/target-root\"; SESSION_DIR=\"$sandbox/session\"; mkdir -p \"\$SESSION_DIR\"; SESSION_LOG=\"\$SESSION_DIR/session.log\"; : > \"\$SESSION_LOG\"; run_selected_chroot() { shift 4; \"\$@\"; }; run_chroot_snapper_isolated() { shift 4; \"\$@\"; }; snapshot_enable_missing_packages() { :; }; snapshot_config_mutation_core \"\$TARGET_ROOT\"" 2>&1 || true)"
grep -Fq 'create-config failed with exit code 1' <<<"$registry_revert_out" \
    || { echo 'FAIL: the create-config failure was not reported' >&2; printf '%s\n' "$registry_revert_out" >&2; exit 1; }
grep -Fqx 'SNAPPER_CONFIGS="root home"' "$sandbox/target-root/etc/sysconfig/snapper" \
    || { echo 'FAIL: the reconciled registry was not restored on the create-config failure' >&2; cat "$sandbox/target-root/etc/sysconfig/snapper" >&2; exit 1; }

# 2k-6 (F2b, the isolation wrapper A/B): the chrooted snapper runs through
# the throwaway private mount namespace (unshare -> pivot_root -> the lazy
# stacked-old-root umount -> the command); the isolation failure shapes fail
# closed BEFORE the snapper can see the poisoned mount table.
mkdir -p "$sandbox/target-root"
: > "$sandbox/commands.log"
isolation_ok="$(run_harness "RUNNING_HOST_MODE=0; TARGET_ROOT=\"$sandbox/target-root\"; SESSION_DIR=\"$sandbox/session\"; mkdir -p \"\$SESSION_DIR\"; SESSION_LOG=\"\$SESSION_DIR/session.log\"; : > \"\$SESSION_LOG\"; run_chroot_snapper_isolated snapper --no-dbus -c root list")"
grep -Fq 'unshare --mount --propagation private' "$sandbox/commands.log" \
    || { echo 'FAIL: the isolation wrapper did not unshare the private mount namespace' >&2; cat "$sandbox/commands.log" >&2; exit 1; }
grep -Fq 'pivot-root . .' "$sandbox/commands.log" \
    || { echo 'FAIL: the isolation wrapper did not pivot its root into the repair chroot' >&2; cat "$sandbox/commands.log" >&2; exit 1; }
grep -Fq 'umount -l .' "$sandbox/commands.log" \
    || { echo 'FAIL: the isolation wrapper did not detach the stacked recovery-host root view' >&2; cat "$sandbox/commands.log" >&2; exit 1; }
grep -q '^snapper --no-dbus -c root list$' "$sandbox/commands.log" \
    || { echo 'FAIL: the snapper command did not run through the isolated path' >&2; cat "$sandbox/commands.log" >&2; exit 1; }
# The fail-closed shapes: the isolation itself failing (or being unavailable)
# must never run snapper against the leaked mount table.
: > "$sandbox/commands.log"
isolation_fail="$(FAKE_PIVOT_RC=1 run_harness "RUNNING_HOST_MODE=0; TARGET_ROOT=\"$sandbox/target-root\"; SESSION_DIR=\"$sandbox/session\"; mkdir -p \"\$SESSION_DIR\"; SESSION_LOG=\"\$SESSION_DIR/session.log\"; : > \"\$SESSION_LOG\"; run_chroot_snapper_isolated snapper --no-dbus -c root list" 2>&1 || true)"
grep -Fq 'pivot_root into the repair root failed' <<<"$isolation_fail" \
    || { echo 'FAIL: the failed pivot_root did not fail closed with the named error' >&2; printf '%s\n' "$isolation_fail" >&2; exit 1; }
if grep -q '^snapper ' "$sandbox/commands.log"; then
    echo 'FAIL: the failed isolation still ran the snapper command' >&2
    exit 1
fi
: > "$sandbox/commands.log"
isolation_missing="$(run_harness "RUNNING_HOST_MODE=0; TARGET_ROOT=\"$sandbox/target-root\"; SESSION_DIR=\"$sandbox/session\"; mkdir -p \"\$SESSION_DIR\"; SESSION_LOG=\"\$SESSION_DIR/session.log\"; : > \"\$SESSION_LOG\"; PATH=/nonexistent run_chroot_snapper_isolated snapper --no-dbus -c root list" 2>&1 || true)"
grep -Fq 'mount-namespace isolation for the chrooted snapshot tooling is unavailable' <<<"$isolation_missing" \
    || { echo 'FAIL: the unavailable isolation did not fail closed with the named error' >&2; printf '%s\n' "$isolation_missing" >&2; exit 1; }
if grep -q '^snapper ' "$sandbox/commands.log"; then
    echo 'FAIL: the unavailable isolation still ran the snapper command' >&2
    exit 1
fi

# 2k-7 (F2b follow-up): the TARGET-side snapshot delete routes through the
# mount-info-isolated runner.  run_selected_chroot is deliberately NOT
# stubbed here — a plain-chroot delete would fail on the sandbox, so SUCCESS
# proves the delete went through the isolated path (the pinned stub).
rm -rf -- "$sandbox/target-root"
mkdir -p "$sandbox/target-root/.snapshots/7/snapshot"
cat > "$sandbox/target-root/.snapshots/7/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>deletable target snapshot</description>
</snapshot>
XML
delete_isolated="$(FAKE_ROOT_SNAPSHOTS_DIR="$sandbox/target-root/.snapshots" \
    run_harness "RUNNING_HOST_MODE=0; TARGET_ROOT=\"$sandbox/target-root\"; SESSION_DIR=\"$sandbox/session\"; mkdir -p \"\$SESSION_DIR\"; SESSION_LOG=\"\$SESSION_DIR/session.log\"; : > \"\$SESSION_LOG\"; run_chroot_snapper_isolated() { shift 4; snapper \"\$@\"; }; promote_target_rw() { :; }; snapshot_delete_batch \"\$TARGET_ROOT\" \"the selected repair target\" \"/dev/fixture-disk\" root 7")"
grep -Fq 'SNAPSHOT_DELETE_RESULT=SUCCESS' <<<"$delete_isolated" \
    || { echo 'FAIL: the target delete did not succeed through the isolated runner' >&2; printf '%s\n' "$delete_isolated" >&2; exit 1; }
grep -Fq 'SNAPSHOT_DELETE_OUTCOME=7:deleted' <<<"$delete_isolated" \
    || { echo 'FAIL: the target delete per-id outcome is missing' >&2; printf '%s\n' "$delete_isolated" >&2; exit 1; }
[[ ! -e "$sandbox/target-root/.snapshots/7" ]] \
    || { echo 'FAIL: the target delete left snapshot 7 in the store' >&2; exit 1; }

# 2k-8 (F1, the pair completion): the HOME create on a plain-directory
# store mountpoint (the home config PRESENT) auto-enables through the D10
# machinery — the sibling store is created/mounted and the manual snapshot
# lands in it, never in the plain directory.  The missing-tools probe is
# stubbed (the sibling auto-enable shape): the real derivation reads the
# HOST's snapper/btrfs tools — present on TUXEDO, absent on Alpine — and a
# derived non-empty set would run the install leg (no sandbox backend) and
# kill the unguarded fixture substitution.
build_home_host_fixture
printf 'SUBVOLUME="/home"\nFSTYPE="btrfs"\n' > "$sandbox/etc-snapper/home"
home_create_plain="$(run_harness 'FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; FAKE_NO_RUNNING_HOME_STORE=1; FAKE_HOME_STORE_MOUNT_PRESENT=1; snapshot_enable_missing_packages() { :; }; run_host_command_isolated() { shift 4; snapper "$@"; }; run_host_snapshots create --scope home')"
grep -Fq 'SNAPSHOT_CREATE_RESULT_HOME=SUCCESS' <<<"$home_create_plain" \
    || { echo 'FAIL: the plain-dir home create auto-enable did not succeed' >&2; printf '%s\n' "$home_create_plain" >&2; exit 1; }
[[ -f "$sandbox/top/@home-snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the plain-dir home create did not land the sibling store snapshot' >&2; exit 1; }
# The fixture owns its sandbox state: the pinned home config must not leak
# into the later 2g refusal matrix (which proves the no-config refusal).
rm -f -- "$sandbox/etc-snapper/home"

# ---------------------------------------------------------------------------
# 2m. Round 231 (P1/P2/P4 — the adversarial re-verification findings):
#     P1 the absent-btrfs-tool fallback lie (the state reports the honest
#     unknown, never a lying ok), P2 the reconcile-failure silent death (the
#     named ERROR, never a bare-call rc-1 exit), P4 the mutation-before-
#     refusal ordering (the non-empty plain-dir refusal is a READ-ONLY
#     pre-CONFIRM preflight — no package ever installs before it).
#     N1 (the third-pass finding) the file-at-.snapshots blind spot.
#     W5 (the fourth-pass findings) the single-moment shape read: the
#     CONFIRM wording derives from the preflight's OWN verdict (2m-7), the
#     honest config-exists+store-exists branches (2m-5/2m-9), the tool-less
#     wording never promising the unverifiable placeholder move (2m-6) and
#     the home mountpoint preflight (2m-8).
#     The fifth-pass seams (2m-10/2m-11/2m-12): the config-missing arms
#     carry the shape verdict too (the move-aside mention + the tool-less
#     hedge — the one published shape feeds every arm), and the step-2
#     re-verification reads the SCOPE's btrfs (the target's installed tool,
#     never the recovery host's `command -v btrfs`).
# ---------------------------------------------------------------------------
# The absent-tool PATH: a symlink farm of the core tools WITHOUT btrfs (the
# harness's mockbin PATH always carries the btrfs mock — the state probe must
# see the honest tool-less environment).
mkdir -p "$sandbox/nobtrfs"
for t in bash env grep sed find head cut sort tr date cp mv rm mkdir printf dirname basename uname cat echo true false id wc sleep tee awk base64 touch; do
    r=$(command -v "$t") && ln -sf "$r" "$sandbox/nobtrfs/$t"
done

# 2k-1c (S7-2, the seventh-pass inventory boundary): the inventory bodies
# resolve the TOP-LEVEL scope tool — a host-tool-less session with a
# target tool present still enumerates the root store, the home sibling
# store and the rollback undo point (3 rows), the sibling authority
# resolves, and the undo row keeps the proven-root status (the
# classification never degrades through a missing bare host btrfs).  The
# A/B control proves the host-tool-present shape stays identical.
rm -rf -- "$sandbox/s72-top" "$sandbox/s72-root"
mkdir -p "$sandbox/s72-top/@.snapshots/7/snapshot/etc" \
         "$sandbox/s72-top/@home-snapshots/3/snapshot" \
         "$sandbox/s72-top/@rollback-before-20261203-101010/etc"
printf '<snapshot><type>single</type></snapshot>\n' > "$sandbox/s72-top/@.snapshots/7/info.xml"
printf '<snapshot><type>single</type></snapshot>\n' > "$sandbox/s72-top/@home-snapshots/3/info.xml"
printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$sandbox/s72-top/@.snapshots/7/snapshot/etc/os-release"
printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$sandbox/s72-top/@.snapshots/7/snapshot/etc/fstab"
printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$sandbox/s72-top/@rollback-before-20261203-101010/etc/os-release"
printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$sandbox/s72-top/@rollback-before-20261203-101010/etc/fstab"
install_target_btrfs_stub "$sandbox/s72-root"
s72_env="RUNNING_HOST_MODE=0; TARGET_ROOT=\"$sandbox/s72-root\"; SNAPSHOT_TOP=\"$sandbox/s72-top\"; SNAPSHOT_ROOT_NAME=@; SNAPSHOT_HOME_NAME=@home;"
s72_code="$s72_env out=\"\$(list_snapshots)\"; undo=\"\$(list_rollback_undo_points)\"; printf 'ROWS=%s\n' \"\$(( \$(printf '%s\n%s\n' \"\$out\" \"\$undo\" | grep -c '^SNAPSHOT' || true) ))\"; printf '%s\n%s\n' \"\$out\" \"\$undo\"; if snapshot_home_store_sibling_exists \"\$SNAPSHOT_HOME_NAME\"; then echo SIBLING-AUTHORITATIVE; else echo SIBLING-MISREAD; fi"
s72_no_host="$(run_harness "PATH=\"$sandbox/nobtrfs\"; export PATH; $s72_code")"
s72_rows="$(grep -o 'ROWS=[0-9]*' <<<"$s72_no_host" | cut -d= -f2 | head -1)"
[[ "$s72_rows" == "3" ]] \
    || { echo 'FAIL: S7-2 — the host-tool-less inventory emitted no rows (the silent-empty trap)' >&2; printf '%s\n' "$s72_no_host" >&2; exit 1; }
grep -Fq 'SIBLING-AUTHORITATIVE' <<<"$s72_no_host" \
    || { echo 'FAIL: S7-2 — the sibling authority misread the real store without the host tool' >&2; printf '%s\n' "$s72_no_host" >&2; exit 1; }
undo_status="$(awk -F'\t' '$1=="SNAPSHOT" && $2=="@rollback-before-20261203-101010" {print $6; exit}' <<<"$s72_no_host")"
if [[ "$(printf '%s' "$undo_status" | base64 -d 2>/dev/null || true)" != "Linux root snapshot; Boot Bitch rollback backup (undo point)"* ]]; then
    echo 'FAIL: S7-2 — the undo row lost the proven-root status without the host tool' >&2
    printf '%s\n' "$s72_no_host" >&2
    exit 1
fi
# Control: the host tool present -> the same 3 rows + the sibling authority.
s72_ctl="$(run_harness "$s72_code")"
s72_ctl_rows="$(grep -o 'ROWS=[0-9]*' <<<"$s72_ctl" | cut -d= -f2 | head -1)"
[[ "$s72_ctl_rows" == "3" ]] \
    || { echo 'FAIL: S7-2 control — the host-tool-present inventory emitted '"$s72_ctl_rows"' rows, expected 3' >&2; printf '%s\n' "$s72_ctl" >&2; exit 1; }
grep -Fq 'SIBLING-AUTHORITATIVE' <<<"$s72_ctl" \
    || { echo 'FAIL: S7-2 control — the sibling authority did not resolve with the host tool' >&2; printf '%s\n' "$s72_ctl" >&2; exit 1; }

# 2m-1 (P1, the absent-tool honesty): with NO btrfs tool the ROOT store state
# reports `unknown` — never the removed inode-256 "ok" lie, never a guessed
# plain-dir.  The A/B control proves the discrimination is the TOOL (the same
# fixture reports ok once the tool is present).
rm -rf -- "$sandbox/p1-root"
mkdir -p "$sandbox/p1-root/etc/snapper/configs" "$sandbox/p1-root/.snapshots"
printf 'SUBVOLUME="/"\nFSTYPE="btrfs"\n' > "$sandbox/p1-root/etc/snapper/configs/root"
p1_root_absent="$(run_harness "RUNNING_HOST_MODE=1; PATH=\"$sandbox/nobtrfs\"; export PATH; snapshot_root_store_state \"$sandbox/p1-root\"")"
grep -Fqx 'unknown' <<<"$p1_root_absent" \
    || { echo 'FAIL: P1 — the absent btrfs tool did not report the honest unknown store state' >&2; printf '%s\n' "$p1_root_absent" >&2; exit 1; }
p1_root_present="$(run_harness "RUNNING_HOST_MODE=1; snapshot_root_store_state \"$sandbox/p1-root\"")"
grep -Fqx 'ok' <<<"$p1_root_present" \
    || { echo 'FAIL: P1 A/B — the same fixture with the tool present no longer reports ok' >&2; printf '%s\n' "$p1_root_present" >&2; exit 1; }
# The HOME store-state twin: the config present + the mountpoint placeholder
# present + the tool absent -> unknown, never a guessed plain-dir.
mkdir -p "$sandbox/home"/.snapshots
p1_home_absent="$(run_harness 'RUNNING_HOST_MODE=1; FAKE_HOME_CONFIG_RC=0; FAKE_NO_RUNNING_HOME_STORE=1; FAKE_HOME_STORE_MOUNT_PRESENT=1; PATH="'"$sandbox/nobtrfs"'"; export PATH; snapshot_home_store_state')"
grep -Fqx 'unknown' <<<"$p1_home_absent" \
    || { echo 'FAIL: P1 — the home store-state twin did not report the honest unknown with the tool absent' >&2; printf '%s\n' "$p1_home_absent" >&2; exit 1; }

# 2m-2 (P2, the named failure): a reconcile failure (the registry directory
# read-only — cp works, sed -i's rename fails) is the NAMED ERROR with rc 1,
# never the round-201 bare-call silent death, and create-config never runs.
rm -rf -- "$sandbox/p2-root"
mkdir -p "$sandbox/p2-root/etc/snapper/configs" "$sandbox/p2-root/etc/sysconfig" "$sandbox/p2-root/.snapshots"
printf 'SUBVOLUME="/home"\nFSTYPE="btrfs"\n' > "$sandbox/p2-root/etc/snapper/configs/home"
printf 'SNAPPER_CONFIGS="root home"\n' > "$sandbox/p2-root/etc/sysconfig/snapper"
install_target_btrfs_stub "$sandbox/p2-root"
chmod 555 "$sandbox/p2-root/etc/sysconfig"
: > "$sandbox/commands.log"
# A1 (the post-install store-exists refusal): the fixture store must prove a
# PLAIN directory (the pinned subvolume-show failure) — a subvolume-proven
# store would refuse snapshot-store-exists before the reconcile gate.
p2_root_out="$(FAKE_ROOT_REGISTRY_FILE="$sandbox/p2-root/etc/sysconfig/snapper" \
    FAKE_SUBVOL_SHOW_FAIL_PATH="$sandbox/p2-root/.snapshots" \
    run_harness 'RUNNING_HOST_MODE=0; TARGET_ROOT="'"$sandbox/p2-root"'"; SESSION_DIR="'"$sandbox/session"'"; mkdir -p "$SESSION_DIR"; SESSION_LOG="$SESSION_DIR/session.log"; : > "$SESSION_LOG"; run_selected_chroot() { shift 4; "$@"; }; run_chroot_snapper_isolated() { shift 4; "$@"; }; snapshot_enable_missing_packages() { :; }; snapshot_config_mutation_core "$TARGET_ROOT"; echo core-completed' 2>&1 || true)"
chmod 755 "$sandbox/p2-root/etc/sysconfig"
grep -Fq 'reason:snapshot-config-registry-reconcile-failed' <<<"$p2_root_out" \
    || { echo 'FAIL: P2 — the reconcile failure was not reported with the named reason' >&2; printf '%s\n' "$p2_root_out" >&2; exit 1; }
grep -Fq 'ERROR' <<<"$p2_root_out" \
    || { echo 'FAIL: P2 — the reconcile failure died without an ERROR line (the silent-death class)' >&2; printf '%s\n' "$p2_root_out" >&2; exit 1; }
if grep -Fq 'core-completed' <<<"$p2_root_out"; then
    echo 'FAIL: P2 — the mutation core continued past the reconcile failure' >&2
    exit 1
fi
if grep -Fq 'snapper-root-create-config' "$sandbox/commands.log"; then
    echo 'FAIL: P2 — create-config ran after the reconcile failure' >&2
    exit 1
fi
# The home mutate twin: the same named failure, create-config never runs and
# the home config file is never created.
rm -rf -- "$sandbox/p2-home-reg"
mkdir -p "$sandbox/p2-home-reg/etc-snapper/configs" "$sandbox/p2-home-reg/etc-sysconfig"
printf 'SUBVOLUME="/home"\nFSTYPE="btrfs"\n' > "$sandbox/p2-home-reg/etc-snapper/configs/home"
printf 'SNAPPER_CONFIGS="root home"\n' > "$sandbox/p2-home-reg/etc-sysconfig/snapper"
chmod 555 "$sandbox/p2-home-reg/etc-sysconfig"
rm -f -- "$sandbox/etc-snapper/home"
p2_home_out="$(FAKE_ROOT_REGISTRY_FILE="$sandbox/p2-home-reg/etc-sysconfig/snapper" \
    FAKE_ROOT_CONFIGS_DIR="$sandbox/p2-home-reg/etc-snapper/configs" \
    run_harness 'prepare_running_host; RUNNING_HOST_MODE=1; HOME_ENABLE_HOME_NAME=@home; HOME_ENABLE_STORE_NAME="@home-snapshots"; HOME_ENABLE_CONFIG_EXISTS=false; HOME_ENABLE_MISSING=""; home_snapshot_enable_mutate; echo mutate-completed' 2>&1 || true)"
chmod 755 "$sandbox/p2-home-reg/etc-sysconfig"
grep -Fq 'reason:snapshot-config-registry-reconcile-failed' <<<"$p2_home_out" \
    || { echo 'FAIL: P2 — the home mutate reconcile failure was not reported with the named reason' >&2; printf '%s\n' "$p2_home_out" >&2; exit 1; }
grep -Fq 'ERROR' <<<"$p2_home_out" \
    || { echo 'FAIL: P2 — the home mutate reconcile failure died without an ERROR line (the silent-death class)' >&2; printf '%s\n' "$p2_home_out" >&2; exit 1; }
if grep -Fq 'mutate-completed' <<<"$p2_home_out"; then
    echo 'FAIL: P2 — the home mutate continued past the reconcile failure' >&2
    exit 1
fi
[[ ! -f "$sandbox/etc-snapper/home" ]] \
    || { echo 'FAIL: P2 — the home create-config ran after the reconcile failure' >&2; exit 1; }

# 2m-3 (P4, the pre-CONFIRM refusal): a NON-EMPTY plain-directory .snapshots
# refuses in the enable verb's READ-ONLY preflight — BEFORE the CONFIRM and
# before any package install (the round-231 P4 finding: the confirmed flow
# installed packages and only THEN refused).
rm -rf -- "$sandbox/p4-root"
mkdir -p "$sandbox/p4-root/etc/snapper/configs" "$sandbox/p4-root/.snapshots"
printf 'SUBVOLUME="/"\nFSTYPE="btrfs"\n' > "$sandbox/p4-root/etc/snapper/configs/root"
printf 'user data\n' > "$sandbox/p4-root/.snapshots/keep-me"
# A1–A4 (the scope-aware boundary): the pre-CONFIRM shape resolves the
# TARGET's own tool — the fixture target carries its btrfs stub (the
# refusal must fire through the scope's tool, never the recovery host's).
install_target_btrfs_stub "$sandbox/p4-root"
p4_out="$(FAKE_SUBVOL_SHOW_FAIL_PATH="$sandbox/p4-root/.snapshots" \
    run_harness 'RUNNING_HOST_MODE=0; prepare_target() { TARGET_ROOT="'"$sandbox/p4-root"'"; ROOT_CANONICAL=/dev/fixture-root; ROOT_DEVICE=/dev/fixture-root; SESSION_DIR="'"$sandbox/session"'"; SESSION_LOG="'"$sandbox/session"'/session.log"; mkdir -p "$SESSION_DIR"; : > "$SESSION_LOG"; }; snapshot_enable_missing_packages() { echo "snapper btrfs-progs"; }; guarded_install_one_package() { echo "INSTALLED-PACKAGE $1"; }; confirm_snapshot_config_enable() { echo "CONFIRM-FIRED"; return 0; }; promote_target_rw() { :; }; enable_snapshot_config' 2>&1 || true)"
grep -Fq 'reason:snapshot-store-plain-dir' <<<"$p4_out" \
    || { echo 'FAIL: P4 — the non-empty plain directory was not refused with the named reason' >&2; printf '%s\n' "$p4_out" >&2; exit 1; }
grep -Fq 'plain directory with content' <<<"$p4_out" \
    || { echo 'FAIL: P4 — the refusal did not name the plain-directory-with-content shape' >&2; printf '%s\n' "$p4_out" >&2; exit 1; }
if grep -Fq 'INSTALLED-PACKAGE' <<<"$p4_out"; then
    echo 'FAIL: P4 — a package was installed before the pre-CONFIRM refusal' >&2
    printf '%s\n' "$p4_out" >&2
    exit 1
fi
if grep -Fq 'CONFIRM-FIRED' <<<"$p4_out"; then
    echo 'FAIL: P4 — the CONFIRM fired despite the pre-CONFIRM refusal' >&2
    printf '%s\n' "$p4_out" >&2
    exit 1
fi
[[ -f "$sandbox/p4-root/.snapshots/keep-me" ]] \
    || { echo 'FAIL: P4 — the non-empty plain directory was disturbed' >&2; exit 1; }
# The preflight's own shape A/B: an EMPTY plain-directory placeholder passes
# (the replacement case), the non-empty shape refuses.
mv -- "$sandbox/p4-root/.snapshots/keep-me" "$sandbox/p4-keep-me" 2>/dev/null || true
p4_empty="$(FAKE_SUBVOL_SHOW_FAIL_PATH="$sandbox/p4-root/.snapshots" \
    run_harness 'RUNNING_HOST_MODE=0; TARGET_ROOT="'"$sandbox/p4-root"'"; snapshot_store_plain_dir_preflight "'"$sandbox/p4-root"'"; echo preflight-rc=$?')"
grep -Fqx 'preflight-rc=0' <<<"$p4_empty" \
    || { echo 'FAIL: P4 — the empty-placeholder preflight did not pass' >&2; printf '%s\n' "$p4_empty" >&2; exit 1; }
mv -- "$sandbox/p4-keep-me" "$sandbox/p4-root/.snapshots/keep-me" 2>/dev/null || true
p4_refuse="$(FAKE_SUBVOL_SHOW_FAIL_PATH="$sandbox/p4-root/.snapshots" \
    run_harness 'RUNNING_HOST_MODE=0; TARGET_ROOT="'"$sandbox/p4-root"'"; snapshot_store_plain_dir_preflight "'"$sandbox/p4-root"'"' 2>&1 || true)"
grep -Fq 'reason:snapshot-store-plain-dir' <<<"$p4_refuse" \
    || { echo 'FAIL: P4 — the preflight itself did not refuse the non-empty plain directory' >&2; printf '%s\n' "$p4_refuse" >&2; exit 1; }

# 2m-4 (N1, the third-pass finding — the file-at-.snapshots blind spot): the
# non-directory shapes (a plain FILE, a SYMLINK, a FIFO) are provably not a
# store even without the btrfs tool, so the enable verb refuses them in the
# READ-ONLY pre-CONFIRM preflight too — no CONFIRM, no package install, the
# path untouched (the round-231 P4 fix's `[[ -d ]] || return 0` let the file
# shape through to the CONFIRM, which promised a "placeholder replacement"
# that can never happen, and only the mutation core's step-2 backstop
# refused after the packages installed).  The EMPTY-directory control stays
# the p4_empty A/B above (unchanged: the placeholder replacement case).
n1_shape_refuse() {
    local label="$1" make="$2" check_path="$3" direct out
    rm -rf -- "$sandbox/n1-root"
    mkdir -p "$sandbox/n1-root/etc/snapper/configs"
    printf 'SUBVOLUME="/"\nFSTYPE="btrfs"\n' > "$sandbox/n1-root/etc/snapper/configs/root"
    eval "$make"
    # The preflight's own shape A/B: the function itself refuses the shape.
    direct="$(FAKE_SUBVOL_SHOW_FAIL_PATH="$sandbox/n1-root/.snapshots" \
        run_harness 'RUNNING_HOST_MODE=0; snapshot_store_plain_dir_preflight "'"$sandbox/n1-root"'"; echo preflight-rc=$?' 2>&1 || true)"
    grep -Fq 'reason:snapshot-store-plain-dir' <<<"$direct" \
        || { echo "FAIL: N1 — the preflight itself did not refuse the $label shape" >&2; printf '%s\n' "$direct" >&2; exit 1; }
    # The enable verb's flow: the refusal lands BEFORE the CONFIRM and before
    # any package install, and the path is untouched.
    out="$(FAKE_SUBVOL_SHOW_FAIL_PATH="$sandbox/n1-root/.snapshots" \
        run_harness 'RUNNING_HOST_MODE=0; prepare_target() { TARGET_ROOT="'"$sandbox/n1-root"'"; ROOT_CANONICAL=/dev/fixture-root; ROOT_DEVICE=/dev/fixture-root; SESSION_DIR="'"$sandbox/session"'"; SESSION_LOG="'"$sandbox/session"'/session.log"; mkdir -p "$SESSION_DIR"; : > "$SESSION_LOG"; }; snapshot_enable_missing_packages() { echo "snapper btrfs-progs"; }; guarded_install_one_package() { echo "INSTALLED-PACKAGE $1"; }; confirm_snapshot_config_enable() { echo "CONFIRM-FIRED"; return 0; }; promote_target_rw() { :; }; enable_snapshot_config' 2>&1 || true)"
    grep -Fq 'reason:snapshot-store-plain-dir' <<<"$out" \
        || { echo "FAIL: N1 — the $label shape was not refused with the named reason" >&2; printf '%s\n' "$out" >&2; exit 1; }
    if grep -Fq 'INSTALLED-PACKAGE' <<<"$out"; then
        echo "FAIL: N1 — a package was installed before the $label pre-CONFIRM refusal" >&2
        printf '%s\n' "$out" >&2
        exit 1
    fi
    if grep -Fq 'CONFIRM-FIRED' <<<"$out"; then
        echo "FAIL: N1 — the CONFIRM fired on the $label shape despite the pre-CONFIRM refusal" >&2
        printf '%s\n' "$out" >&2
        exit 1
    fi
    eval "$check_path" \
        || { echo "FAIL: N1 — the $label shape at .snapshots was disturbed" >&2; exit 1; }
}
n1_shape_refuse 'plain FILE' 'printf "user data\n" > "$sandbox/n1-root/.snapshots"' \
    '[[ -f "$sandbox/n1-root/.snapshots" && "$(cat "$sandbox/n1-root/.snapshots")" == "user data" ]]'
n1_shape_refuse 'SYMLINK' 'ln -s keep-me "$sandbox/n1-root/.snapshots"' \
    '[[ -L "$sandbox/n1-root/.snapshots" && "$(readlink "$sandbox/n1-root/.snapshots")" == "keep-me" ]]'
n1_shape_refuse 'FIFO' 'mkfifo "$sandbox/n1-root/.snapshots"' \
    '[[ -p "$sandbox/n1-root/.snapshots" ]]'
# The home-enable mutate's sibling-store twin (the shared preflight ladder):
# a plain FILE at the top-level <home>-snapshots path refuses the host home
# enable BEFORE the CONFIRM — no install, the file untouched.
build_home_enable_fixture
printf 'user data\n' > "$sandbox/top/@home-snapshots"
n1_sibling_out="$(run_harness "$home_enable_env; snapshot_enable_missing_packages() { echo 'snapper btrfs-progs'; }; guarded_install_one_package() { echo 'INSTALLED-PACKAGE \$1'; }; confirm_home_snapshot_config_enable() { echo 'CONFIRM-FIRED'; return 0; }; enable_host_home_snapshot_config" 2>&1 || true)"
grep -Fq 'reason:snapshot-store-plain-dir' <<<"$n1_sibling_out" \
    || { echo 'FAIL: N1 — the sibling-store FILE shape was not refused with the named reason' >&2; printf '%s\n' "$n1_sibling_out" >&2; exit 1; }
if grep -Fq 'INSTALLED-PACKAGE' <<<"$n1_sibling_out"; then
    echo 'FAIL: N1 — a package was installed before the sibling-store pre-CONFIRM refusal' >&2
    printf '%s\n' "$n1_sibling_out" >&2
    exit 1
fi
if grep -Fq 'CONFIRM-FIRED' <<<"$n1_sibling_out"; then
    echo 'FAIL: N1 — the CONFIRM fired on the sibling-store FILE shape despite the pre-CONFIRM refusal' >&2
    printf '%s\n' "$n1_sibling_out" >&2
    exit 1
fi
[[ -f "$sandbox/top/@home-snapshots" && "$(cat "$sandbox/top/@home-snapshots")" == "user data" ]] \
    || { echo 'FAIL: N1 — the sibling-store FILE shape was disturbed' >&2; exit 1; }

# 2m-5 (W5b, the honest wording): a REAL subvolume store + config-exists +
# ZERO snapshots — the CONFIRM names the FIRST SNAPSHOT only (the store
# exists and is never created), never the old "missing .snapshots store"
# promise (reachable without any race).
rm -rf -- "$sandbox/w5b-root"
mkdir -p "$sandbox/w5b-root/etc/snapper/configs" "$sandbox/w5b-root/.snapshots"
printf 'SUBVOLUME="/"\nFSTYPE="btrfs"\n' > "$sandbox/w5b-root/etc/snapper/configs/root"
install_target_btrfs_stub "$sandbox/w5b-root"
w5b_out="$(run_harness 'RUNNING_HOST_MODE=0; prepare_target() { TARGET_ROOT="'"$sandbox/w5b-root"'"; ROOT_CANONICAL=/dev/fixture-root; ROOT_DEVICE=/dev/fixture-root; SESSION_DIR="'"$sandbox/session"'"; SESSION_LOG="'"$sandbox/session"'/session.log"; mkdir -p "$SESSION_DIR"; : > "$SESSION_LOG"; }; snapshot_enable_missing_packages() { :; }; guarded_install_one_package() { echo "INSTALLED-PACKAGE $1"; }; confirm_snapshot_config_enable() { echo "CONFIRM-FIRED: $1"; return 0; }; promote_target_rw() { :; }; enable_snapshot_config' 2>&1 || true)"
grep -Fq 'CONFIRM-FIRED' <<<"$w5b_out" \
    || { echo 'FAIL: W5b — the real-store enable CONFIRM never fired' >&2; printf '%s\n' "$w5b_out" >&2; exit 1; }
grep -Fq 'the first snapshot (the .snapshots store and the Snapper root configuration already exist)' <<<"$w5b_out" \
    || { echo 'FAIL: W5b — the CONFIRM does not name the existing store honestly' >&2; printf '%s\n' "$w5b_out" >&2; exit 1; }
if grep -Fq 'missing .snapshots store' <<<"$w5b_out"; then
    echo 'FAIL: W5b — the CONFIRM still promises a missing store for a real subvolume store' >&2
    printf '%s\n' "$w5b_out" >&2
    exit 1
fi
[[ -d "$sandbox/w5b-root/.snapshots" ]] \
    || { echo 'FAIL: W5b — the real store was disturbed' >&2; exit 1; }
if ls -d "$sandbox/w5b-root"/.snapshots.plain-backup-* >/dev/null 2>&1; then
    echo 'FAIL: W5b — a placeholder replacement ran despite the real store' >&2
    exit 1
fi

# 2m-6 (W5c, the tool-less honest wording): NO btrfs tool + a NON-EMPTY
# plain directory + config-exists — the CONFIRM never promises the
# unverifiable "empty placeholder is moved aside"; it names the
# verification-first action instead (the preflight's host-tool-less
# dir-unverified verdict), and the post-CONFIRM refusal names the missing
# tool with the data untouched (the step-2 gate reads the SCOPE's tool —
# here the target carries none — so the named refusal is the TARGET's
# missing btrfs-progs; the F6 residual stays a NAMED refusal, never a
# false promise).
rm -rf -- "$sandbox/w5c-root"
mkdir -p "$sandbox/w5c-root/etc/snapper/configs" "$sandbox/w5c-root/.snapshots"
printf 'SUBVOLUME="/"\nFSTYPE="btrfs"\n' > "$sandbox/w5c-root/etc/snapper/configs/root"
printf 'user data\n' > "$sandbox/w5c-root/.snapshots/keep-me"
w5c_out="$(run_harness 'RUNNING_HOST_MODE=0; PATH="'"$sandbox/nobtrfs"'"; export PATH; prepare_target() { TARGET_ROOT="'"$sandbox/w5c-root"'"; ROOT_CANONICAL=/dev/fixture-root; ROOT_DEVICE=/dev/fixture-root; SESSION_DIR="'"$sandbox/session"'"; SESSION_LOG="'"$sandbox/session"'/session.log"; mkdir -p "$SESSION_DIR"; : > "$SESSION_LOG"; }; snapshot_enable_missing_packages() { :; }; guarded_install_one_package() { echo "INSTALLED-PACKAGE $1"; }; confirm_snapshot_config_enable() { echo "CONFIRM-FIRED: $1"; return 0; }; promote_target_rw() { :; }; enable_snapshot_config' 2>&1 || true)"
grep -Fq 'CONFIRM-FIRED' <<<"$w5c_out" \
    || { echo 'FAIL: W5c — the tool-less enable CONFIRM never fired' >&2; printf '%s\n' "$w5c_out" >&2; exit 1; }
grep -Fq 'verified and created' <<<"$w5c_out" \
    || { echo 'FAIL: W5c — the tool-less wording does not name the verification-first action' >&2; printf '%s\n' "$w5c_out" >&2; exit 1; }
if grep -Fq 'an empty placeholder is moved aside' <<<"$w5c_out"; then
    echo 'FAIL: W5c — the tool-less wording still promises the unverifiable placeholder move' >&2
    printf '%s\n' "$w5c_out" >&2
    exit 1
fi
grep -Fq 'reason:missing-btrfs-progs' <<<"$w5c_out" \
    || { echo 'FAIL: W5c — the post-install refusal does not name the missing tool' >&2; printf '%s\n' "$w5c_out" >&2; exit 1; }
[[ -f "$sandbox/w5c-root/.snapshots/keep-me" && "$(cat "$sandbox/w5c-root/.snapshots/keep-me")" == "user data" ]] \
    || { echo 'FAIL: W5c — the non-empty directory was disturbed' >&2; exit 1; }

# 2m-7 (W5a, the single-moment shape read): the shape flips between the
# wording and the action — a counting stub flips the FILE into an EMPTY
# DIRECTORY at the PREFLIGHT's own probe.  The wording derives from the
# preflight's verdict (the placeholder-replacement wording) and the
# mutation moves the empty dir aside EXACTLY as promised — the stale
# "left untouched" file wording never appears.  The step-2 verification
# runs the TARGET's own btrfs stub (the pinned subvolume-show fails → the
# plain-dir replacement path), the scope-aware step-2 shape.
rm -rf -- "$sandbox/w5a-root"
mkdir -p "$sandbox/w5a-root/etc/snapper/configs"
printf 'SUBVOLUME="/"\nFSTYPE="btrfs"\n' > "$sandbox/w5a-root/etc/snapper/configs/root"
install_target_btrfs_stub "$sandbox/w5a-root"
printf 'user data\n' > "$sandbox/w5a-root/.snapshots"
w5a_out="$(FAKE_ROOT_SNAPSHOTS_DIR="$sandbox/w5a-root/.snapshots" \
    FAKE_SUBVOL_SHOW_FAIL_PATH="$sandbox/w5a-root/.snapshots" \
    run_harness 'RUNNING_HOST_MODE=0; prepare_target() { TARGET_ROOT="'"$sandbox/w5a-root"'"; ROOT_CANONICAL=/dev/fixture-root; ROOT_DEVICE=/dev/fixture-root; SESSION_DIR="'"$sandbox/session"'"; SESSION_LOG="'"$sandbox/session"'/session.log"; mkdir -p "$SESSION_DIR"; : > "$SESSION_LOG"; }; snapshot_enable_missing_packages() { :; }; guarded_install_one_package() { echo "INSTALLED-PACKAGE $1"; }; confirm_snapshot_config_enable() { echo "CONFIRM-FIRED: $1"; return 0; }; promote_target_rw() { :; }; n=0; snapshot_store_subvolume_ok() { n=$((n+1)); (( n >= 3 )) && { rm -f -- "'"$sandbox/w5a-root"'/.snapshots"; mkdir -- "'"$sandbox/w5a-root"'/.snapshots"; }; return 1; }; run_selected_chroot() { shift 4; "$@"; }; run_chroot_snapper_isolated() { shift 4; "$@"; }; snapper() { return 0; }; enable_snapshot_config' 2>&1 || true)"
grep -Fq 'CONFIRM-FIRED' <<<"$w5a_out" \
    || { echo 'FAIL: W5a — the CONFIRM never fired' >&2; printf '%s\n' "$w5a_out" >&2; exit 1; }
grep -Fq 'placeholder replacement' <<<"$w5a_out" \
    || { echo 'FAIL: W5a — the CONFIRM does not name the preflight'"'"'s own verdict' >&2; printf '%s\n' "$w5a_out" >&2; exit 1; }
grep -Fq 'moved aside, preserved' <<<"$w5a_out" \
    || { echo 'FAIL: W5a — the CONFIRM does not carry the move-aside action' >&2; printf '%s\n' "$w5a_out" >&2; exit 1; }
if grep -Fq 'left untouched' <<<"$w5a_out"; then
    echo 'FAIL: W5a — the CONFIRM still carries the stale file-shape wording' >&2
    printf '%s\n' "$w5a_out" >&2
    exit 1
fi
if ! ls -d "$sandbox/w5a-root"/.snapshots.plain-backup-* >/dev/null 2>&1; then
    echo 'FAIL: W5a — the empty dir was not moved aside as the wording promised' >&2
    exit 1
fi

# 2m-8 (W5d, the mountpoint preflight): the config-exists home enable with
# a FILE at the nested /home store MOUNTPOINT — the preflight ladder
# refuses the mountpoint shape BEFORE the CONFIRM: no package install, the
# file untouched (the F9 post-install named-failure residual is closed).
build_home_enable_fixture
mkdir -p "$sandbox/etc-snapper"
printf 'SUBVOLUME="/home"\nFSTYPE="btrfs"\n' > "$sandbox/etc-snapper/home"
printf 'user data\n' > "$sandbox/home"/.snapshots
w5d_out="$(run_harness "$home_enable_env; FAKE_HOME_CONFIG_RC=0; snapshot_enable_missing_packages() { echo 'snapper btrfs-progs'; }; guarded_install_one_package() { echo 'INSTALLED-PACKAGE \$1'; }; confirm_home_snapshot_config_enable() { echo 'CONFIRM-FIRED'; return 0; }; enable_host_home_snapshot_config" 2>&1 || true)"
grep -Fq 'reason:snapshot-store-plain-dir' <<<"$w5d_out" \
    || { echo 'FAIL: W5d — the mountpoint-FILE shape was not refused' >&2; printf '%s\n' "$w5d_out" >&2; exit 1; }
grep -Fq 'home snapshot store mountpoint' <<<"$w5d_out" \
    || { echo 'FAIL: W5d — the refusal does not name the mountpoint' >&2; printf '%s\n' "$w5d_out" >&2; exit 1; }
if grep -Fq 'INSTALLED-PACKAGE' <<<"$w5d_out"; then
    echo 'FAIL: W5d — a package was installed before the mountpoint pre-CONFIRM refusal' >&2
    printf '%s\n' "$w5d_out" >&2
    exit 1
fi
if grep -Fq 'CONFIRM-FIRED' <<<"$w5d_out"; then
    echo 'FAIL: W5d — the CONFIRM fired on the mountpoint-FILE shape' >&2
    printf '%s\n' "$w5d_out" >&2
    exit 1
fi
[[ -f "$sandbox/home"/.snapshots && "$(cat "$sandbox/home"/.snapshots)" == "user data" ]] \
    || { echo 'FAIL: W5d — the mountpoint FILE was disturbed' >&2; exit 1; }
rm -f -- "$sandbox/etc-snapper/home"

# 2m-9 (W5b home twin): config-exists + the sibling store EXISTS with zero
# snapshots — the home enable CONFIRM names the existing store, never the
# old "missing home snapshot store" promise, and completes through it.
build_home_enable_fixture
mkdir -p "$sandbox/etc-snapper" "$sandbox/top/@home-snapshots"
printf 'SUBVOLUME="/home"\nFSTYPE="btrfs"\n' > "$sandbox/etc-snapper/home"
w5b_home_out="$(run_harness "$home_enable_env; FAKE_HOME_CONFIG_RC=0; snapshot_enable_missing_packages() { :; }; confirm_home_snapshot_config_enable() { echo \"CONFIRM-FIRED: \$1\"; return 0; }; enable_host_home_snapshot_config" 2>&1 || true)"
grep -Fq 'CONFIRM-FIRED' <<<"$w5b_home_out" \
    || { echo 'FAIL: W5b home — the CONFIRM never fired' >&2; printf '%s\n' "$w5b_home_out" >&2; exit 1; }
grep -Fq 'the first home snapshot (the home snapshot store and the Snapper home configuration already exist)' <<<"$w5b_home_out" \
    || { echo 'FAIL: W5b home — the CONFIRM does not name the existing home store honestly' >&2; printf '%s\n' "$w5b_home_out" >&2; exit 1; }
if grep -Fq 'missing home snapshot store' <<<"$w5b_home_out"; then
    echo 'FAIL: W5b home — the CONFIRM still promises a missing home store for the existing sibling store' >&2
    printf '%s\n' "$w5b_home_out" >&2
    exit 1
fi
grep -Fq 'Repair change status enable-host-home-snapshot-config: changed' <<<"$w5b_home_out" \
    || { echo 'FAIL: W5b home — the enable did not complete through the existing store' >&2; printf '%s\n' "$w5b_home_out" >&2; exit 1; }
rm -f -- "$sandbox/etc-snapper/home"

# 2m-10 (the config-missing shape wording — the fifth-pass seam): a
# config-MISSING enable with an EMPTY plain-directory placeholder — the
# CONFIRM carries the preflight's OWN shape verdict (the move-aside
# mention) alongside the configuration file and the first snapshot; the old
# shape-blind "the .snapshots subvolume," promise never appears.
rm -rf -- "$sandbox/w5e-root"
mkdir -p "$sandbox/w5e-root/etc/snapper" "$sandbox/w5e-root/.snapshots"
# A1–A4 (the scope-aware boundary): the shape verdict resolves the TARGET's
# tool — the fixture target carries its btrfs stub (the placeholder-
# replacement verdict must come from the scope's tool).
install_target_btrfs_stub "$sandbox/w5e-root"
w5e_out="$(FAKE_SUBVOL_SHOW_FAIL_PATH="$sandbox/w5e-root/.snapshots" \
    run_harness 'RUNNING_HOST_MODE=0; prepare_target() { TARGET_ROOT="'"$sandbox/w5e-root"'"; ROOT_CANONICAL=/dev/fixture-root; ROOT_DEVICE=/dev/fixture-root; SESSION_DIR="'"$sandbox/session"'"; SESSION_LOG="'"$sandbox/session"'/session.log"; mkdir -p "$SESSION_DIR"; : > "$SESSION_LOG"; }; snapshot_enable_missing_packages() { :; }; guarded_install_one_package() { echo "INSTALLED-PACKAGE $1"; }; confirm_snapshot_config_enable() { echo "CONFIRM-FIRED: $1"; return 0; }; promote_target_rw() { :; }; run_chroot_snapper_isolated() { shift 4; "$@"; }; snapper() { return 0; }; enable_snapshot_config' 2>&1 || true)"
grep -Fq 'CONFIRM-FIRED' <<<"$w5e_out" \
    || { echo 'FAIL: 2m-10 — the config-missing enable CONFIRM never fired' >&2; printf '%s\n' "$w5e_out" >&2; exit 1; }
grep -Fq 'placeholder replacement' <<<"$w5e_out" \
    || { echo 'FAIL: 2m-10 — the config-missing CONFIRM does not carry the placeholder-replacement verdict' >&2; printf '%s\n' "$w5e_out" >&2; exit 1; }
grep -Fq 'moved aside, preserved' <<<"$w5e_out" \
    || { echo 'FAIL: 2m-10 — the config-missing CONFIRM does not name the move-aside action' >&2; printf '%s\n' "$w5e_out" >&2; exit 1; }
grep -Fq 'the /etc/snapper/configs/root configuration file' <<<"$w5e_out" \
    || { echo 'FAIL: 2m-10 — the config-missing CONFIRM does not name the configuration file' >&2; printf '%s\n' "$w5e_out" >&2; exit 1; }
if grep -Fq 'the .snapshots subvolume,' <<<"$w5e_out"; then
    echo 'FAIL: 2m-10 — the CONFIRM still carries the shape-blind .snapshots-subvolume promise' >&2
    printf '%s\n' "$w5e_out" >&2
    exit 1
fi

# 2m-11 (the config-missing tool-less hedge — the fifth-pass seam): NO btrfs
# tool + a config-MISSING store — the CONFIRM carries the verification-first
# hedge ("the existing directory is replaced only if it proves to be an
# empty placeholder"), never an unconditional promise; the post-CONFIRM
# refusal names the missing tool and the data stays untouched.
rm -rf -- "$sandbox/w5f-root"
mkdir -p "$sandbox/w5f-root/etc/snapper" "$sandbox/w5f-root/.snapshots"
printf 'user data\n' > "$sandbox/w5f-root/.snapshots/keep-me"
w5f_out="$(run_harness 'RUNNING_HOST_MODE=0; PATH="'"$sandbox/nobtrfs"'"; export PATH; prepare_target() { TARGET_ROOT="'"$sandbox/w5f-root"'"; ROOT_CANONICAL=/dev/fixture-root; ROOT_DEVICE=/dev/fixture-root; SESSION_DIR="'"$sandbox/session"'"; SESSION_LOG="'"$sandbox/session"'/session.log"; mkdir -p "$SESSION_DIR"; : > "$SESSION_LOG"; }; snapshot_enable_missing_packages() { :; }; guarded_install_one_package() { echo "INSTALLED-PACKAGE $1"; }; confirm_snapshot_config_enable() { echo "CONFIRM-FIRED: $1"; return 0; }; promote_target_rw() { :; }; enable_snapshot_config' 2>&1 || true)"
grep -Fq 'CONFIRM-FIRED' <<<"$w5f_out" \
    || { echo 'FAIL: 2m-11 — the config-missing tool-less CONFIRM never fired' >&2; printf '%s\n' "$w5f_out" >&2; exit 1; }
grep -Fq 'only if it proves to be an empty placeholder' <<<"$w5f_out" \
    || { echo 'FAIL: 2m-11 — the config-missing tool-less CONFIRM does not carry the verification-first hedge' >&2; printf '%s\n' "$w5f_out" >&2; exit 1; }
if grep -Fq 'an empty placeholder is moved aside' <<<"$w5f_out"; then
    echo 'FAIL: 2m-11 — the config-missing tool-less CONFIRM still promises the unconditional placeholder move' >&2
    printf '%s\n' "$w5f_out" >&2
    exit 1
fi
grep -Fq 'reason:missing-btrfs-progs' <<<"$w5f_out" \
    || { echo 'FAIL: 2m-11 — the post-CONFIRM refusal does not name the missing tool' >&2; printf '%s\n' "$w5f_out" >&2; exit 1; }
[[ -f "$sandbox/w5f-root/.snapshots/keep-me" && "$(cat "$sandbox/w5f-root/.snapshots/keep-me")" == "user data" ]] \
    || { echo 'FAIL: 2m-11 — the non-empty directory was disturbed' >&2; exit 1; }

# 2m-12 (the target-side btrfs re-verification — the fifth-pass seam): the
# mutation core's step-2 store verification reads the SCOPE's btrfs — the
# TARGET's installed tool — never the recovery host's `command -v btrfs`.
# The A/B: (A) a host WITHOUT the btrfs tool + a target WITH its own — the
# replacement proceeds through the target's tool (no spurious refusal); (B)
# the same target WITHOUT its tool + a host WITH one — the named refusal
# fires (the discrimination proves the TARGET's tool is the one consulted).
rm -rf -- "$sandbox/target-btrfs"
mkdir -p "$sandbox/target-btrfs/etc/snapper/configs" "$sandbox/target-btrfs/.snapshots"
printf 'SUBVOLUME="/"\nFSTYPE="btrfs"\n' > "$sandbox/target-btrfs/etc/snapper/configs/root"
install_target_btrfs_stub "$sandbox/target-btrfs"
w12a_out="$(FAKE_SUBVOL_SHOW_FAIL_PATH="$sandbox/target-btrfs/.snapshots" \
    FAKE_ROOT_SNAPSHOTS_DIR="$sandbox/target-btrfs/.snapshots" \
    run_harness 'RUNNING_HOST_MODE=0; PATH="'"$sandbox/nobtrfs"'"; export PATH; TARGET_ROOT="'"$sandbox/target-btrfs"'"; SESSION_DIR="'"$sandbox/session"'"; mkdir -p "$SESSION_DIR"; SESSION_LOG="$SESSION_DIR/session.log"; : > "$SESSION_LOG"; run_selected_chroot() { shift 4; PATH="'"$sandbox/mockbin"':$PATH" "$@"; }; run_chroot_snapper_isolated() { shift 4; "$@"; }; snapshot_enable_missing_packages() { :; }; snapshot_config_mutation_core "$TARGET_ROOT"' 2>&1 || true)"
if grep -Fq 'reason:missing-btrfs-progs' <<<"$w12a_out"; then
    echo 'FAIL: 2m-12 A — the step-2 refusal fired despite the target'"'"'s own btrfs (the host PATH was consulted)' >&2
    printf '%s\n' "$w12a_out" >&2
    exit 1
fi
compgen -G "$sandbox/target-btrfs/.snapshots.plain-backup-*" >/dev/null \
    || { echo 'FAIL: 2m-12 A — the placeholder was not moved aside through the target-side verification' >&2; printf '%s\n' "$w12a_out" >&2; exit 1; }
grep -Fq 'msg:snapshot-store-plain-dir-moved-aside' <<<"$w12a_out" \
    || { echo 'FAIL: 2m-12 A — the moved-aside replacement was not reported' >&2; printf '%s\n' "$w12a_out" >&2; exit 1; }
[[ -d "$sandbox/target-btrfs/.snapshots" ]] \
    || { echo 'FAIL: 2m-12 A — the store was not recreated after the replacement' >&2; printf '%s\n' "$w12a_out" >&2; exit 1; }
# Shape B: the target WITHOUT its own tool — the refusal names the TARGET's
# missing btrfs-progs even though the harness host tool IS present.
rm -rf -- "$sandbox/target-btrfs/usr"
printf 'user data\n' > "$sandbox/target-btrfs/.snapshots/keep-me"
w12b_out="$(FAKE_SUBVOL_SHOW_FAIL_PATH="$sandbox/target-btrfs/.snapshots" \
    run_harness 'RUNNING_HOST_MODE=0; TARGET_ROOT="'"$sandbox/target-btrfs"'"; SESSION_DIR="'"$sandbox/session"'"; mkdir -p "$SESSION_DIR"; SESSION_LOG="$SESSION_DIR/session.log"; : > "$SESSION_LOG"; run_selected_chroot() { shift 4; "$@"; }; run_chroot_snapper_isolated() { shift 4; "$@"; }; snapshot_enable_missing_packages() { :; }; snapshot_config_mutation_core "$TARGET_ROOT"' 2>&1 || true)"
grep -Fq 'reason:missing-btrfs-progs' <<<"$w12b_out" \
    || { echo 'FAIL: 2m-12 B — the target-side missing tool was not refused with the named reason' >&2; printf '%s\n' "$w12b_out" >&2; exit 1; }
[[ -f "$sandbox/target-btrfs/.snapshots/keep-me" && "$(cat "$sandbox/target-btrfs/.snapshots/keep-me")" == "user data" ]] \
    || { echo 'FAIL: 2m-12 B — the store was disturbed before the refusal' >&2; exit 1; }

# 2f-5: the home delete transaction — the batch resolves, the mock snapper
# removes the store entry, the per-id outcome + the scope-qualified marker
# land, and the root store stays untouched.
build_home_host_fixture
home_delete="$(run_harness 'FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; run_host_command_isolated() { shift 4; snapper "$@"; }; run_host_snapshots delete --scope home 7')"
grep -Fq 'SNAPSHOT_DELETE_RESULT_HOME=SUCCESS' <<<"$home_delete" \
    || { echo 'FAIL: the home delete did not succeed' >&2; printf '%s\n' "$home_delete" >&2; exit 1; }
grep -Fq 'SNAPSHOT_DELETE_OUTCOME=7:deleted' <<<"$home_delete" \
    || { echo 'FAIL: the home delete per-id outcome is missing' >&2; printf '%s\n' "$home_delete" >&2; exit 1; }
if grep -Fq 'SNAPSHOT_DELETE_RESULT=SUCCESS' <<<"$home_delete"; then
    echo 'FAIL: the home delete emitted the ROOT result marker' >&2
    exit 1
fi
[[ ! -e "$sandbox/home"/.snapshots/7 ]] \
    || { echo 'FAIL: the home delete left snapshot 7 in the store' >&2; exit 1; }
[[ -f "$sandbox/top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the home delete disturbed the root store' >&2; exit 1; }

# 2f-6: the home delete decline + the proven no-op batch.
build_home_host_fixture
home_delete_decline="$(run_harness 'FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; confirm_home_snapshot_delete() { return 1; }; run_host_snapshots delete --scope home 7')"
grep -Fq 'SNAPSHOT_DELETE_RESULT_HOME=DECLINED' <<<"$home_delete_decline" \
    || { echo 'FAIL: the home delete decline was not reported' >&2; printf '%s\n' "$home_delete_decline" >&2; exit 1; }
[[ -e "$sandbox/home"/.snapshots/7/info.xml ]] \
    || { echo 'FAIL: the home delete decline removed snapshot 7' >&2; exit 1; }
build_home_host_fixture
home_delete_gone="$(run_harness 'FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; run_host_command_isolated() { shift 4; snapper "$@"; }; run_host_snapshots delete --scope home 99')"
grep -Fq 'SNAPSHOT_DELETE_RESULT_HOME=SUCCESS' <<<"$home_delete_gone" \
    || { echo 'FAIL: the already-gone home batch did not report the honest success' >&2; printf '%s\n' "$home_delete_gone" >&2; exit 1; }
grep -Fq 'SNAPSHOT_DELETE_OUTCOME=99:unchanged|already-gone' <<<"$home_delete_gone" \
    || { echo 'FAIL: the already-gone per-id outcome is missing' >&2; printf '%s\n' "$home_delete_gone" >&2; exit 1; }
grep -Fq 'Repair change status snapshot-delete: unchanged|reason:already-gone' <<<"$home_delete_gone" \
    || { echo 'FAIL: the already-gone home batch lacks the honest unchanged status' >&2; printf '%s\n' "$home_delete_gone" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 2g. F5 B2 (P5): the HOME rollback (host scope).  The plan/confirm/execute
#     runs the round-143 preserve/promote/restore machinery parameterized by
#     the DETECTED home name: the <home>-rollback-* staging, the store
#     migration, the bounded post-promote verification, NO boot-chain
#     reconciliation (named N/A in the plan), the decline marker, the
#     pre-apply change evidence, the reboot-required line and the honest
#     refusals.  The D8 re-classification + the home undo resolution + the
#     staged home source guard join the same section.
# ---------------------------------------------------------------------------
home_rollback_env='FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; FAKE_HOME_FSTAB_SUBVOL=@home'

home_plan_refuse() {
    local label="$1" code="$2" needle="$3" output
    build_home_host_fixture
    if output="$(run_harness "$code" 2>&1)"; then
        echo "FAIL: $label was accepted" >&2
        printf '%s\n' "$output" >&2
        exit 1
    fi
    grep -Fq "$needle" <<<"$output" \
        || { echo "FAIL: $label refusal reason is missing '$needle'" >&2; printf '%s\n' "$output" >&2; exit 1; }
    if grep -Fq 'PLAN_OK=1' <<<"$output"; then
        echo "FAIL: $label emitted PLAN_OK=1 on refusal" >&2
        exit 1
    fi
}

# 2g-1: the refusal matrix (the honest home reasons + the pin + the §8 gate).
home_plan_refuse 'home plan without config' \
    'FAKE_HOME_CONFIG_RC=1; run_host_snapshots plan --scope home 2' \
    'reason:no-snapper-home-config'
home_plan_refuse 'home plan with unknown name' \
    "rm -rf \"$sandbox/top/@home\"; FAKE_HOME_FSTAB_RC=1; FAKE_HOME_MOUNT_RC=1; run_host_snapshots plan --scope home 2" \
    'reason:home-config-name-unknown'
home_plan_refuse 'home plan with concurrent snapper' \
    "$home_rollback_env; FAKE_SNAPPER_PROC_RC=0; run_host_snapshots plan --scope home 2" \
    'concurrent Snapper transaction'
home_plan_refuse 'home plan with package lock' \
    "$home_rollback_env; FAKE_PKG_GATE_RC=1; run_host_snapshots plan --scope home 2" \
    'package manager'
home_plan_refuse 'home plan with the subvolid pin' \
    "$home_rollback_env; FAKE_HOME_SUBVOLID_RC=0; run_host_snapshots plan --scope home 2" \
    'reason:home-subvolid-pinned'
home_plan_refuse 'home plan without the /home fstab entry' \
    'FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; FAKE_HOME_FSTAB_SUBVOL_RC=1; run_host_snapshots plan --scope home 2' \
    'reason:home-fstab-entry-missing'
home_plan_refuse 'home plan with a contradicting fstab name' \
    "$home_rollback_env; FAKE_HOME_FSTAB_SUBVOL=home; run_host_snapshots plan --scope home 2" \
    'reason:home-config-name-unknown'

# 2g-1b (round 5 A/B): flag-off routes the ROOT plan, which must NEVER
# resolve the home row (the same-id cross-store hazard); flag-on routes the
# home plan (2g-2 below proves the flag-on body).
build_home_host_fixture
if root_plan="$(run_harness "$home_rollback_env; run_host_snapshots plan 2" 2>&1)"; then
    echo 'FAIL: the flag-off root plan resolved the home row (same-id cross-store hazard)' >&2
    printf '%s\n' "$root_plan" >&2
    exit 1
fi
grep -Fq 'was not found' <<<"$root_plan" \
    || { echo 'FAIL: the root plan refusal is missing' >&2; printf '%s\n' "$root_plan" >&2; exit 1; }

# 2g-2: the plan shape — the from→to lines, the N/A coverage lines and the
# running-host reboot note.
build_home_host_fixture
home_plan="$(run_harness "$home_rollback_env; run_host_snapshots plan --scope home 2")"
grep -Fq 'PLAN_OK=1' <<<"$home_plan" \
    || { echo 'FAIL: the host home plan did not pass' >&2; printf '%s\n' "$home_plan" >&2; exit 1; }
grep -Fq 'Current home subvolume: @home' <<<"$home_plan" \
    || { echo 'FAIL: the home plan does not name the current home subvolume' >&2; printf '%s\n' "$home_plan" >&2; exit 1; }
grep -Fq 'the boot stack and the root subvolume are NOT touched' <<<"$home_plan" \
    || { echo 'FAIL: the home plan does not name the N/A boot-chain reconciliation' >&2; printf '%s\n' "$home_plan" >&2; exit 1; }
grep -Fq 'only the /home subvolume is swapped' <<<"$home_plan" \
    || { echo 'FAIL: the home plan does not name the untouched root' >&2; printf '%s\n' "$home_plan" >&2; exit 1; }
grep -Fq 'A reboot is required and is never performed automatically.' <<<"$home_plan" \
    || { echo 'FAIL: the host home plan lacks the reboot note' >&2; printf '%s\n' "$home_plan" >&2; exit 1; }
grep -Fq 'Preserve the current @home under a timestamped @home-rollback-before-*' <<<"$home_plan" \
    || { echo 'FAIL: the home plan does not name the preserve step' >&2; printf '%s\n' "$home_plan" >&2; exit 1; }

# 2g-3: the transaction success — the preserve/promote/migrate/verify moves,
# the HOME marker (never a ROOT marker), the pre-apply change evidence, the
# reboot-required lines and the staged home source record.
build_home_host_fixture
home_rollback="$(run_harness "$home_rollback_env; run_host_snapshots rollback --scope home 2")"
grep -Fq 'HOME_ROLLBACK_RESULT=SUCCESS' <<<"$home_rollback" \
    || { echo 'FAIL: the host home rollback did not succeed' >&2; printf '%s\n' "$home_rollback" >&2; exit 1; }
if grep -Fq ' ROLLBACK_RESULT=SUCCESS' <<<"$home_rollback"; then
    echo 'FAIL: the home rollback emitted the ROOT result marker' >&2
    exit 1
fi
if grep -Fq ' HOST_ROLLBACK_RESULT=SUCCESS' <<<"$home_rollback"; then
    echo 'FAIL: the home rollback emitted the HOST ROOT result marker' >&2
    exit 1
fi
grep -Fq 'HOME_ROLLBACK_REBOOT_REQUIRED=1' <<<"$home_rollback" \
    || { echo 'FAIL: the host home rollback lacks the reboot-required line' >&2; printf '%s\n' "$home_rollback" >&2; exit 1; }
grep -Fq 'Repair change status snapshot-rollback-home: changed' <<<"$home_rollback" \
    || { echo 'FAIL: the home rollback lacks the pre-apply change evidence' >&2; printf '%s\n' "$home_rollback" >&2; exit 1; }
grep -Fq 'Repair reboot required: home-rollback|' <<<"$home_rollback" \
    || { echo 'FAIL: the host home rollback lacks the home-rollback reboot-required marker' >&2; printf '%s\n' "$home_rollback" >&2; exit 1; }
# The moves: the preserved undo + the promoted home + the migrated store.
if ! find "$sandbox/top" -maxdepth 1 -type d -name '@home-rollback-before-*' | grep -q .; then
    echo 'FAIL: the host home rollback did not preserve the home subvolume' >&2
    exit 1
fi
[[ -f "$sandbox/top/@home/.snapshots/2/info.xml" ]] \
    || { echo 'FAIL: the host home rollback did not migrate the store into the promoted home' >&2; exit 1; }
[[ "$(cat "$sandbox/state/staged-rollback-source._dev_test-root.home" 2>/dev/null || true)" == "2" ]] \
    || { echo 'FAIL: the host home rollback did not record the staged home source' >&2; exit 1; }
# The root store stays untouched.
[[ -f "$sandbox/top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the host home rollback disturbed the root store' >&2; exit 1; }

# 2g-3b. Y6 (the do-not-reboot leftover, the host home): both the promote and
#        the restore-back renames fail -> the -new- home candidate still gets
#        a delete attempt + the named leftover when the delete cannot run.
build_home_host_fixture
: > "$sandbox/commands.log"
if host_home_y6="$(run_harness "$home_rollback_env; $y6_mv_blocker; export FAKE_BTRFS_DELETE_RC=1; run_host_snapshots rollback --scope home 2" 2>&1)"; then
    echo 'FAIL: the do-not-reboot host home rollback reported success' >&2
    printf '%s\n' "$host_home_y6" >&2
    exit 1
fi
grep -Fq 'Do not reboot.' <<<"$host_home_y6" \
    || { echo 'FAIL: the host home do-not-reboot rollback lacks the do-not-reboot wording' >&2; printf '%s\n' "$host_home_y6" >&2; exit 1; }
grep -Fq 'btrfs subvolume delete '"$sandbox/top/@home-rollback-new-" "$sandbox/commands.log" \
    || { echo 'FAIL: the host home do-not-reboot branch made no candidate delete attempt' >&2; cat "$sandbox/commands.log" >&2; exit 1; }
grep -Fq 'msg:rollback-staging-leftover' <<<"$host_home_y6" \
    || { echo 'FAIL: the failed host home candidate delete was not named as a staging leftover' >&2; printf '%s\n' "$host_home_y6" >&2; exit 1; }
if ! find "$sandbox/top" -maxdepth 1 -type d -name '@home-rollback-new-*' | grep -q .; then
    echo 'FAIL: the named leftover home candidate is missing from the host top level' >&2
    exit 1
fi

# 2g-4: the decline — HOME_ROLLBACK_RESULT=DECLINED, nothing moved.
build_home_host_fixture
home_decline="$(run_harness "$home_rollback_env; confirm_home_snapshot_rollback() { return 1; }; run_host_snapshots rollback --scope home 2")"
grep -Fq 'HOME_ROLLBACK_RESULT=DECLINED' <<<"$home_decline" \
    || { echo 'FAIL: the host home rollback decline was not reported' >&2; printf '%s\n' "$home_decline" >&2; exit 1; }
if find "$sandbox/top" -maxdepth 1 -name '@home-rollback-*' | grep -q .; then
    echo 'FAIL: the host home rollback decline still moved the home subvolume' >&2
    exit 1
fi

# 2g-5: the auto-restore A/B — a failing post-promote verification (ro=true)
# routes through the preserved-home restore — FAILED, the undo restored, the
# candidate tombstoned, never a SUCCESS.
build_home_host_fixture
home_failed="$(run_harness "$home_rollback_env; export FAKE_RO_PROP=ro=true; run_host_snapshots rollback --scope home 2" 2>&1 || true)"
if grep -Fq 'HOME_ROLLBACK_RESULT=SUCCESS' <<<"$home_failed"; then
    echo 'FAIL: the failing host home rollback reported SUCCESS' >&2
    printf '%s\n' "$home_failed" >&2
    exit 1
fi
grep -Fq 'Original /home restoration was attempted.' <<<"$home_failed" \
    || { echo 'FAIL: the failing host home rollback lacks the auto-restore evidence' >&2; printf '%s\n' "$home_failed" >&2; exit 1; }
[[ -f "$sandbox/top/@home/.snapshots/2/info.xml" ]] \
    || { echo 'FAIL: the host auto-restore did not move the store back into the restored home' >&2; exit 1; }
if ! find "$sandbox/top" -maxdepth 1 -type d -name '@home-rollback-failed-*' | grep -q .; then
    echo 'FAIL: the host auto-restore did not tombstone the failed candidate' >&2
    exit 1
fi

# 2g-6 (D8): the classification ladder — a home undo tags scope=home with the
# home status; a root undo keeps the undo-point scope; the home undo resolves
# ONLY through the home resolver (flag-off refuses it as an invalid root).
build_home_host_fixture
mkdir -p "$sandbox/top/@rollback-before-20261203-101010" \
         "$sandbox/top/@home-rollback-before-20261203-101010"
d8_list="$(run_harness "$home_rollback_env; run_host_snapshots list")"
if ! awk -F'\t' '$1=="SNAPSHOT" && $2=="@home-rollback-before-20261203-101010" && $8=="aG9tZQ=="' <<<"$d8_list" | grep -q .; then
    echo 'FAIL: the D8 ladder did not tag the home undo with scope=home' >&2
    printf '%s\n' "$d8_list" >&2
    exit 1
fi
if ! awk -F'\t' '$1=="SNAPSHOT" && $2=="@rollback-before-20261203-101010" && $8=="dW5kby1wb2ludA=="' <<<"$d8_list" | grep -q .; then
    echo 'FAIL: the D8 ladder moved the root undo out of the undo-point scope' >&2
    printf '%s\n' "$d8_list" >&2
    exit 1
fi
home_undo_status="$(awk -F'\t' '$1=="SNAPSHOT" && $2=="@home-rollback-before-20261203-101010" {print $6; exit}' <<<"$d8_list")"
if [[ "$(printf '%s' "$home_undo_status" | base64 -d 2>/dev/null || true)" != "Home rollback backup (undo point)"* ]]; then
    echo 'FAIL: the home undo does not carry the honest home status' >&2
    printf '%s\n' "$d8_list" >&2
    exit 1
fi
# The home undo is a legitimate HOME rollback target (type rollback-backup).
build_home_host_fixture
mkdir -p "$sandbox/top/@home-rollback-before-20261203-101010"
home_undo_plan="$(run_harness "$home_rollback_env; run_host_snapshots plan --scope home @home-rollback-before-20261203-101010")"
grep -Fq 'PLAN_OK=1' <<<"$home_undo_plan" \
    || { echo 'FAIL: the home undo did not resolve as a home rollback target' >&2; printf '%s\n' "$home_undo_plan" >&2; exit 1; }
grep -Fq 'Snapper type: rollback-backup' <<<"$home_undo_plan" \
    || { echo 'FAIL: the home undo plan does not name the rollback-backup type' >&2; printf '%s\n' "$home_undo_plan" >&2; exit 1; }
# Flag-off: the ROOT plan accepts the undo shape but refuses the root validity
# (a home undo is never a root target).
build_home_host_fixture
mkdir -p "$sandbox/top/@home-rollback-before-20261203-101010"
if home_undo_root="$(run_harness "$home_rollback_env; run_host_snapshots plan @home-rollback-before-20261203-101010" 2>&1)"; then
    echo 'FAIL: the flag-off root plan accepted the home undo as a root target' >&2
    printf '%s\n' "$home_undo_root" >&2
    exit 1
fi
grep -Fq 'not a valid Linux root' <<<"$home_undo_root" \
    || { echo 'FAIL: the flag-off root plan refusal is missing' >&2; printf '%s\n' "$home_undo_root" >&2; exit 1; }

# F6 chunk B (plan-missing-home-repair §7): the forensic rung-1 consumption —
# the home undo point is a §3.3 backup source ONLY when it CONTAINS
# /home/<user> (the bounded existence proof); the home-store snapshot
# resolution joins it (a snapshot without the user is never listed).
build_home_host_fixture
mkdir -p "$sandbox/top/@home-rollback-before-20261203-101010/user" \
         "$sandbox/top/@home-rollback-before-20261203-111111/home"
f6b_rung1_code='FAKE_SUBVOLUME_LIST="ID 999 gen 1 top level 5 path @home-rollback-before-20261203-101010'$'\n''ID 998 gen 1 top level 5 path @home-rollback-before-20261203-111111"'$'\n''export FAKE_SUBVOLUME_LIST'$'\n'"SNAPSHOT_TOP=\"$sandbox/top\""$'\n''SNAPSHOT_HOME_NAME="@home"'$'\n''RUNNING_HOST_MODE=1'$'\n''mountpoint() { [[ "${2:-$1}" == "$SNAPSHOT_TOP" ]] && return 0; return 1; }'$'\n''accounts_backup_sources_resolve user'
f6b_src_list="$(run_harness "$f6b_rung1_code")"
grep -Fq 'user|undo-point|undo point @home-rollback-before-20261203-101010' <<<"$f6b_src_list" \
    || { echo 'FAIL: the containing home undo point was not listed as a backup source' >&2; printf '%s\n' "$f6b_src_list" >&2; exit 1; }
if grep -Fq '20261203-111111' <<<"$f6b_src_list"; then
    echo 'FAIL: a home undo point WITHOUT /home/user was listed as a backup source' >&2
    exit 1
fi
if grep -Fq 'home snapshot' <<<"$f6b_src_list"; then
    echo 'FAIL: a home-store snapshot without /home/user was listed as a backup source' >&2
    exit 1
fi
mkdir -p "$sandbox/top/@home/.snapshots/2/snapshot/user"
f6b_src_list="$(run_harness "$f6b_rung1_code")"
grep -Fq 'user|home-snapshot|home snapshot 2' <<<"$f6b_src_list" \
    || { echo 'FAIL: the containing home-store snapshot was not listed as a backup source' >&2; printf '%s\n' "$f6b_src_list" >&2; exit 1; }

# 2g-7: the staged home source delete guard — the LIVE-state gate (round
# 232, the user's live TUXEDO finding).  After a successful home rollback
# the record names the source id; a STALE record on the canonical running
# home never refuses (the delete proceeds and the record clears — the
# reboot-completed truth), while the genuinely-staged state (the running
# home on the undo name, the promoted home owning the canonical name) keeps
# the refusal (the ROOT batch is unaffected: the same id is a different
# store).
build_home_host_fixture
run_harness "$home_rollback_env; run_host_snapshots rollback --scope home 2" >/dev/null
home_delete_stale="$(run_harness "$home_rollback_env; run_host_command_isolated() { shift 4; snapper \"\$@\"; }; run_host_snapshots delete --scope home 2")"
grep -Fq 'SNAPSHOT_DELETE_RESULT_HOME=SUCCESS' <<<"$home_delete_stale" \
    || { echo 'FAIL: a stale staged-source record on the canonical running home must not refuse the home delete' >&2; printf '%s\n' "$home_delete_stale" >&2; exit 1; }
if grep -Fq 'reason:snapshot-delete-staged' <<<"$home_delete_stale"; then
    echo 'FAIL: a stale staged-source record refused the home delete' >&2
    exit 1
fi
[[ ! -e "$sandbox/state/staged-rollback-source._dev_test-root.home" ]] \
    || { echo 'FAIL: the stale staged-source record was not cleared by the delete' >&2; exit 1; }
build_home_host_fixture
run_harness "$home_rollback_env; run_host_snapshots rollback --scope home 2" >/dev/null
home_undo_name="$(find "$sandbox/top" -mindepth 1 -maxdepth 1 -type d -name '@home-rollback-before-*' -printf '%f\n' | head -n1)"
[[ -n "$home_undo_name" ]] \
    || { echo 'FAIL: the home rollback left no preserved undo point for the staged guard' >&2; exit 1; }
home_delete_guard="$(run_harness "FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=$home_undo_name; export FAKE_SUBVOLUME_LIST='ID 999 gen 1 top level 5 path @home
ID 998 gen 1 top level 5 path $home_undo_name'; run_host_command_isolated() { shift 4; snapper \"\$@\"; }; run_host_snapshots delete --scope home 2" 2>&1 || true)"
grep -Fq 'SNAPSHOT_DELETE_OUTCOME=2:failed|reason:snapshot-delete-staged' <<<"$home_delete_guard" \
    || { echo 'FAIL: the home delete did not refuse the genuinely-staged home source' >&2; printf '%s\n' "$home_delete_guard" >&2; exit 1; }
grep -Fq 'SNAPSHOT_DELETE_RESULT_HOME=FAILED' <<<"$home_delete_guard" \
    || { echo 'FAIL: the home delete staged-source refusal lacks the batch verdict' >&2; printf '%s\n' "$home_delete_guard" >&2; exit 1; }

# 2g-8: the file-scoped pin/fstab cores A/B (the round-5 behavioral shape —
# the real awk arms against fixture fstab files).
scratch_fstab="$sandbox/fstab-fixture"
printf '/dev/test-root /home btrfs subvol=@home,compress=zstd 0 0\n' > "$scratch_fstab"
home_subvol="$(run_harness "home_fstab_entry_subvol_of_file '$scratch_fstab'")"
[[ "$home_subvol" == "@home" ]] \
    || { echo "FAIL: the /home subvol extraction returned '$home_subvol'" >&2; exit 1; }
run_harness "home_fstab_entry_pins_subvolid_of_file '$scratch_fstab'" \
    && { echo 'FAIL: the unpinned /home entry read as pinned' >&2; exit 1; }
printf '/dev/test-root /home btrfs subvol=@home,subvolid=301 0 0\n' > "$scratch_fstab"
run_harness "home_fstab_entry_pins_subvolid_of_file '$scratch_fstab'" \
    || { echo 'FAIL: the subvolid-pinned /home entry read as unpinned' >&2; exit 1; }
printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$scratch_fstab"
[[ -z "$(run_harness "home_fstab_entry_subvol_of_file '$scratch_fstab'" || true)" ]] \
    || { echo 'FAIL: a missing /home entry resolved a subvolume name' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 2h. D10 (the home Enable, the 2026-12-05 store-location ruling): the
#     guarded enable-host-home-snapshot-config flow drives the REAL body —
#     the config, the top-level SIBLING store (<home>-snapshots, OUTSIDE
#     /home), the fstab rewrite (backup-first), the transaction mount and
#     the FIRST snapshot with the info.xml-count post-proof.  The round-5
#     behavioral shapes: the happy path vs the refusals vs the revert
#     contract, plus the store-location A/B (the sibling store admitted;
#     the historical nested store stays the B control).
# ---------------------------------------------------------------------------
# (build_home_enable_fixture + home_enable_env are defined in section 2f,
# before the create auto-enable fixtures that also drive them.)

# 2h-1: the happy path — the complete enablement lands: the config, the
# sibling store with the first snapshot, the rewritten fstab entry (never
# the nested shape), the transaction mount and the changed status.  The
# A/B store-location shape: the sibling store EXISTS and the nested store is
# gone (the relocation).
build_home_enable_fixture
home_enable="$(run_harness "$home_enable_env; enable_host_home_snapshot_config")"
grep -Fq 'Repair change status enable-host-home-snapshot-config: changed' <<<"$home_enable" \
    || { echo 'FAIL: the host home enable did not report changed' >&2; printf '%s\n' "$home_enable" >&2; exit 1; }
grep -Fq 'SUBVOLUME="/home"' "$sandbox/etc-snapper/home" \
    || { echo 'FAIL: the host home enable did not write the home config' >&2; exit 1; }
grep -Fq 'FSTYPE="btrfs"' "$sandbox/etc-snapper/home" \
    || { echo 'FAIL: the host home enable config lacks the btrfs FSTYPE' >&2; exit 1; }
[[ -f "$sandbox/top/@home-snapshots/1/info.xml" && -d "$sandbox/top/@home-snapshots/1/snapshot" ]] \
    || { echo 'FAIL: the host home enable did not create the sibling store with the first snapshot' >&2; exit 1; }
[[ ! -e "$sandbox/home"/.snapshots/1 ]] \
    || { echo 'FAIL: the host home enable left the nested store populated (the relocation must empty it)' >&2; exit 1; }
grep -Fq "/home"/.snapshots "$sandbox/fstab" \
    || { echo 'FAIL: the host home enable did not write the home-store fstab entry' >&2; exit 1; }
grep -Fq 'subvol=@home-snapshots' "$sandbox/fstab" \
    || { echo 'FAIL: the host home enable fstab entry does not name the sibling store' >&2; exit 1; }
if grep -Fq 'subvol=@home/.snapshots' "$sandbox/fstab"; then
    echo 'FAIL: the host home enable left the nested-store fstab name (the relocation did not rewrite it)' >&2
    exit 1
fi
grep -Fq 'subvol=@home-snapshots' "$sandbox/commands.log" \
    || { echo 'FAIL: the host home enable did not mount the sibling store at the home-store mountpoint' >&2; exit 1; }
# The root store stays untouched.
[[ -f "$sandbox/top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the host home enable disturbed the root store' >&2; exit 1; }

# 2h-1b (the store-location A/B, round 5): the sibling-store ENUMERATION arm
# — a scope whose home store is the D10 sibling store lists the home rows
# through the REAL bodies (the B control — the historical nested-store
# enumeration — is the 2e coverage).
build_home_host_fixture
mkdir -p "$sandbox/top/@home-snapshots/9/snapshot/etc"
cat > "$sandbox/top/@home-snapshots/9/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>home store snapshot (sibling store)</description>
</snapshot>
XML
rm -rf -- "$sandbox/top/@home/.snapshots" "$sandbox/home"/.snapshots
sibling_list="$(run_harness 'FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; FAKE_HOME_FSTAB_SUBVOL=@home; run_host_snapshots list')"
sibling_rows="$(grep -c 'SNAPSHOT' <<<"$sibling_list" || true)"
[[ "$sibling_rows" -ge 1 ]] \
    || { echo 'FAIL: the sibling-store home list emitted no rows' >&2; printf '%s\n' "$sibling_list" >&2; exit 1; }
grep -Fq 'aG9tZQ==' <<<"$sibling_list" \
    || { echo 'FAIL: the sibling-store home rows are not scope-tagged home' >&2; printf '%s\n' "$sibling_list" >&2; exit 1; }
grep -Fq "$(printf '%s' '@home-snapshots/9/snapshot' | base64)" <<<"$sibling_list" \
    || { echo 'FAIL: the sibling-store home row does not resolve the sibling path' >&2; printf '%s\n' "$sibling_list" >&2; exit 1; }

# 2h-2: the decline — nothing is created or changed (the round-134 honest
# skipped shape).
build_home_enable_fixture
home_enable_decline="$(run_harness "$home_enable_env; confirm_home_snapshot_config_enable() { return 1; }; enable_host_home_snapshot_config")"
grep -Fq 'Repair change status enable-host-home-snapshot-config: unchanged|reason:snapshot-config-declined' <<<"$home_enable_decline" \
    || { echo 'FAIL: the host home enable decline was not reported honestly' >&2; printf '%s\n' "$home_enable_decline" >&2; exit 1; }
[[ ! -e "$sandbox/etc-snapper/home" ]] \
    || { echo 'FAIL: the host home enable decline still wrote the config' >&2; exit 1; }
[[ ! -e "$sandbox/top/@home-snapshots" ]] \
    || { echo 'FAIL: the host home enable decline still created the sibling store' >&2; exit 1; }
if grep -Fq "/home"/.snapshots "$sandbox/fstab"; then
    echo 'FAIL: the host home enable decline still touched the fstab' >&2
    exit 1
fi

# 2h-3: the honest refusals (the Sparky ext4-home class + the
# no-separate-subvolume class + the pre-existing store never merged).
home_enable_refuse() {
    local label="$1" code="$2" needle="$3" output
    build_home_enable_fixture
    if output="$(run_harness "$code" 2>&1)"; then
        echo "FAIL: $label was accepted" >&2
        printf '%s\n' "$output" >&2
        exit 1
    fi
    grep -Fq "$needle" <<<"$output" \
        || { echo "FAIL: $label refusal reason is missing '$needle'" >&2; printf '%s\n' "$output" >&2; exit 1; }
}
home_enable_refuse 'the home enable on a non-Btrfs /home' \
    "printf '/dev/test-root /home ext4 defaults 0 0\n' > \"$sandbox/home-fstab-ext4\"; FAKE_HOME_FSTAB_RC=1; FAKE_HOME_MOUNT_RC=1; FAKE_HOME_SCOPE_FSTAB=\"$sandbox/home-fstab-ext4\"; enable_host_home_snapshot_config" \
    'reason:home-not-btrfs'
home_enable_refuse 'the home enable without a separate home subvolume' \
    "rm -rf \"$sandbox/top/@home\"; FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; enable_host_home_snapshot_config" \
    'reason:home-not-a-subvolume'
home_enable_refuse 'the home enable with a pre-existing store and no config' \
    "mkdir -p \"$sandbox/top/@home/.snapshots\"; FAKE_HOME_CONFIG_RC=1; FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; enable_host_home_snapshot_config" \
    'reason:snapshot-store-exists'

# 2h-4: the already-enabled unchanged state — a proven config + sibling
# store + snapshot reports the honest unchanged status with no mutation.
build_home_enable_fixture
mkdir -p "$sandbox/top/@home-snapshots/5/snapshot"
cat > "$sandbox/top/@home-snapshots/5/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>initial snapshot</description>
</snapshot>
XML
home_enable_unchanged="$(run_harness "$home_enable_env; FAKE_HOME_CONFIG_RC=0; enable_host_home_snapshot_config")"
grep -Fq 'Repair change status enable-host-home-snapshot-config: unchanged|reason:config-already-exists' <<<"$home_enable_unchanged" \
    || { echo 'FAIL: the already-enabled host home state did not report the honest unchanged status' >&2; printf '%s\n' "$home_enable_unchanged" >&2; exit 1; }
[[ ! -e "$sandbox/top/@home-snapshots/6" ]] \
    || { echo 'FAIL: the already-enabled host home enable still created a snapshot' >&2; exit 1; }

# 2h-5: the revert contract (the no-silent-partial bar) — a store-creation
# failure restores the fstab and removes what THIS verb created.
build_home_enable_fixture
cp -- "$sandbox/fstab" "$sandbox/fstab.before"
home_enable_revert="$(run_harness "$home_enable_env; btrfs() { case \"\${2:-}\" in show) [[ -d \"\${3:-}\" ]] || return 1 ;; create) return \"\${FAKE_BTRFS_CREATE_RC:-1}\" ;; delete) rm -rf -- \"\${3:-}\" ;; esac; return 0; }; FAKE_BTRFS_CREATE_RC=1; enable_host_home_snapshot_config" 2>&1 || true)"
grep -Fq 'Creating the home snapshot store @home-snapshots failed' <<<"$home_enable_revert" \
    || { echo 'FAIL: the store-creation failure was not reported' >&2; printf '%s\n' "$home_enable_revert" >&2; exit 1; }
diff -q "$sandbox/fstab.before" "$sandbox/fstab" >/dev/null \
    || { echo 'FAIL: the store-creation failure did not restore the fstab' >&2; exit 1; }
[[ ! -e "$sandbox/etc-snapper/home" ]] \
    || { echo 'FAIL: the store-creation failure left the created config behind' >&2; exit 1; }

# 2h-6: the first-snapshot post-proof failure (the info.xml-count gate) —
# the revert restores the fstab + removes the store/config.
build_home_enable_fixture
cp -- "$sandbox/fstab" "$sandbox/fstab.before"
home_enable_countfail="$(run_harness "$home_enable_env; FAKE_HOME_SNAPPER_CREATE_RC=1; enable_host_home_snapshot_config" 2>&1 || true)"
grep -Fq 'snapper failed to create the first home snapshot' <<<"$home_enable_countfail" \
    || { echo 'FAIL: the first-snapshot failure was not reported' >&2; printf '%s\n' "$home_enable_countfail" >&2; exit 1; }
diff -q "$sandbox/fstab.before" "$sandbox/fstab" >/dev/null \
    || { echo 'FAIL: the first-snapshot failure did not restore the fstab' >&2; exit 1; }
[[ ! -e "$sandbox/top/@home-snapshots" && ! -e "$sandbox/etc-snapper/home" ]] \
    || { echo 'FAIL: the first-snapshot failure left the created store/config behind' >&2; exit 1; }

# 2h-7: the config-write failure (the create-config refuses) — the revert
# contract with no partial config.
build_home_enable_fixture
home_enable_cfgfail="$(run_harness "$home_enable_env; FAKE_HOME_CREATE_CONFIG_RC=1; enable_host_home_snapshot_config" 2>&1 || true)"
grep -Fq 'create-config -c home failed' <<<"$home_enable_cfgfail" \
    || { echo 'FAIL: the create-config failure was not reported' >&2; printf '%s\n' "$home_enable_cfgfail" >&2; exit 1; }
[[ ! -e "$sandbox/top/@home-snapshots" ]] \
    || { echo 'FAIL: the create-config failure left the sibling store behind' >&2; exit 1; }

# 2h-8: the config-exists-without-store shape — the enable skips the
# create-config and APPENDS the store fstab entry (the pre-D10 config with a
# deleted store), then completes.
build_home_enable_fixture
mkdir -p "$sandbox/etc-snapper"
printf 'SUBVOLUME="/home"\nFSTYPE="btrfs"\n' > "$sandbox/etc-snapper/home"
home_enable_append="$(run_harness "$home_enable_env; FAKE_HOME_CONFIG_RC=0; enable_host_home_snapshot_config")"
grep -Fq 'Repair change status enable-host-home-snapshot-config: changed' <<<"$home_enable_append" \
    || { echo 'FAIL: the config-exists home enable did not complete via the append path' >&2; printf '%s\n' "$home_enable_append" >&2; exit 1; }
grep -Fq 'subvol=@home-snapshots' "$sandbox/fstab" \
    || { echo 'FAIL: the append path did not write the sibling-store fstab entry' >&2; exit 1; }
[[ -f "$sandbox/top/@home-snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the append path did not create the first snapshot' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 2i. D7 (the home cancel): the guarded host-snapshots cancel --scope home
#     un-stage — the staged <home>-rollback-before-* state → the preserved
#     home restored through the REAL preserved-home restore body, the
#     tombstone, the record clear and the honest ALREADY_UNSTAGED /
#     NOT_STAGED / DECLINED shapes.
# ---------------------------------------------------------------------------
build_home_cancel_fixture() {
    local top="$sandbox/top"
    build_home_host_fixture
    rm -rf -- "$top/@home"
    mkdir -p "$top/@home/.snapshots/2/snapshot/etc" \
        "$top/@home-rollback-before-20260920-120000"
    printf 'STAGED\n' > "$top/@home/staged-marker"
    printf 'PRESERVED\n' > "$top/@home-rollback-before-20260920-120000/preserved-marker"
    mkdir -p "$sandbox/state"
    printf '2\n' > "$sandbox/state/staged-rollback-source._dev_test-root.home"
}
home_cancel_env='FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home; FAKE_HOME_FSTAB_SUBVOL=@home'
# F1 (the non-pending misclassification close-out): the genuinely STAGED
# shape models the FULL staged signature — the live /home mount resolves
# the preserved undo name AND the promoted home owns the canonical name on
# the top level (the round-152.3 discriminator the cancel now consults).
home_cancel_staged_env='FAKE_HOME_FSTAB=@home; FAKE_HOME_MOUNT=@home-rollback-before-20260920-120000; FAKE_HOME_FSTAB_SUBVOL=@home; export FAKE_SUBVOLUME_LIST="ID 295 gen 1 top level 5 path @home
ID 999 gen 800 top level 5 path @home-rollback-before-20260920-120000"'

# 2i-1: the staged un-stage — the CONFIRM (no channel -> proceed), the
# pre-apply change evidence, the restored preserved home, the tombstone,
# the record clear + the reboot-required clear.
build_home_cancel_fixture
home_cancel="$(run_harness "$home_cancel_staged_env; run_host_snapshots cancel --scope home")"
grep -Fq 'HOME_ROLLBACK_CANCEL_RESULT=SUCCESS' <<<"$home_cancel" \
    || { echo 'FAIL: the host home cancel did not succeed' >&2; printf '%s\n' "$home_cancel" >&2; exit 1; }
grep -Fq 'Repair change status snapshot-rollback-home: changed' <<<"$home_cancel" \
    || { echo 'FAIL: the host home cancel lacks the pre-apply change evidence' >&2; printf '%s\n' "$home_cancel" >&2; exit 1; }
grep -Fq 'Repair reboot required clear: home-rollback' <<<"$home_cancel" \
    || { echo 'FAIL: the host home cancel lacks the reboot-required clear' >&2; printf '%s\n' "$home_cancel" >&2; exit 1; }
[[ "$(cat "$sandbox/top/@home/preserved-marker" 2>/dev/null || true)" == "PRESERVED" ]] \
    || { echo 'FAIL: the host home cancel did not restore the preserved home' >&2; exit 1; }
if find "$sandbox/top" -maxdepth 1 -type d -name '@home-rollback-failed-*' | grep -q .; then
    tombstone="$(find "$sandbox/top" -maxdepth 1 -type d -name '@home-rollback-failed-*' | head -n1)"
    [[ "$(cat "$tombstone/staged-marker" 2>/dev/null || true)" == "STAGED" ]] \
        || { echo 'FAIL: the host home cancel tombstone does not carry the staged home' >&2; exit 1; }
else
    echo 'FAIL: the host home cancel did not tombstone the staged home' >&2
    exit 1
fi
[[ ! -e "$sandbox/state/staged-rollback-source._dev_test-root.home" ]] \
    || { echo 'FAIL: the host home cancel did not clear the staged home source record' >&2; exit 1; }

# 2i-2: the decline — the staging stays in effect, nothing moved.
build_home_cancel_fixture
home_cancel_decline="$(run_harness "$home_cancel_staged_env; confirm_home_rollback_cancel() { return 1; }; run_host_snapshots cancel --scope home")"
grep -Fq 'HOME_ROLLBACK_CANCEL_RESULT=DECLINED' <<<"$home_cancel_decline" \
    || { echo 'FAIL: the host home cancel decline was not reported' >&2; printf '%s\n' "$home_cancel_decline" >&2; exit 1; }
[[ -d "$sandbox/top/@home-rollback-before-20260920-120000" ]] \
    || { echo 'FAIL: the host home cancel decline consumed the preserved home undo' >&2; exit 1; }
[[ "$(cat "$sandbox/top/@home/staged-marker" 2>/dev/null || true)" == "STAGED" ]] \
    || { echo 'FAIL: the host home cancel decline moved the staged home' >&2; exit 1; }

# 2i-3: the idempotent ALREADY_UNSTAGED truth — the record + a canonical
# home + no preserved undo reports success with NO mutation.
build_home_cancel_fixture
rm -rf -- "$sandbox/top/@home-rollback-before-20260920-120000"
home_cancel_already="$(run_harness "$home_cancel_env; run_host_snapshots cancel --scope home 2")"
grep -Fq 'HOME_ROLLBACK_CANCEL_RESULT=ALREADY_UNSTAGED' <<<"$home_cancel_already" \
    || { echo 'FAIL: the already-unstaged home cancel was not reported' >&2; printf '%s\n' "$home_cancel_already" >&2; exit 1; }
[[ "$(cat "$sandbox/top/@home/staged-marker" 2>/dev/null || true)" == "STAGED" ]] \
    || { echo 'FAIL: the already-unstaged home cancel mutated the home' >&2; exit 1; }
[[ ! -e "$sandbox/state/staged-rollback-source._dev_test-root.home" ]] \
    || { echo 'FAIL: the already-unstaged home cancel did not clear the stale record' >&2; exit 1; }

# 2i-4: the genuinely unknown state — no undo, no record, no artifact: the
# honest NOT_STAGED refusal.
build_home_cancel_fixture
rm -rf -- "$sandbox/top/@home-rollback-before-20260920-120000" "$sandbox/state/staged-rollback-source._dev_test-root.home"
home_cancel_notstaged="$(run_harness "$home_cancel_env; run_host_snapshots cancel --scope home")"
grep -Fq 'HOME_ROLLBACK_CANCEL_RESULT=NOT_STAGED' <<<"$home_cancel_notstaged" \
    || { echo 'FAIL: the not-staged home cancel was not reported honestly' >&2; printf '%s\n' "$home_cancel_notstaged" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 3. Plan succeeds only after every check and creates nothing.
# ---------------------------------------------------------------------------
build_nested_fixture
top_before="$(find "$sandbox/top" -printf '%P %y\n' | LC_ALL=C sort)"
plan_output="$(run_harness "$plan_code")"
grep -Fq 'PLAN_OK=1' <<<"$plan_output" \
    || { echo 'FAIL: plan did not emit PLAN_OK=1' >&2; printf '%s\n' "$plan_output" >&2; exit 1; }
grep -Fq 'RUNNING-HOST BTRFS ROLLBACK PLAN' <<<"$plan_output" \
    || { echo 'FAIL: plan header is missing' >&2; exit 1; }
grep -Fq 'A reboot is required and is never performed automatically.' <<<"$plan_output" \
    || { echo 'FAIL: plan must state the reboot requirement' >&2; exit 1; }
grep -Fq 'Nested @/.snapshots child subvolume: will be migrated' <<<"$plan_output" \
    || { echo 'FAIL: nested migration evidence is missing' >&2; exit 1; }
# Round 149 (ITEM 1): the in-Btrfs /boot coverage is stated explicitly.
grep -Fq '/boot is part of the root snapshot' <<<"$plan_output" \
    || { echo 'FAIL: the in-Btrfs /boot coverage line is missing' >&2; exit 1; }
grep -Fq '/home is retained BY DESIGN' <<<"$plan_output" \
    || { echo 'FAIL: the /home retention rationale is missing' >&2; exit 1; }
top_after="$(find "$sandbox/top" -printf '%P %y\n' | LC_ALL=C sort)"
[[ "$top_before" == "$top_after" ]] \
    || { echo 'FAIL: the host plan modified the snapshot tree' >&2; diff <(printf '%s\n' "$top_before") <(printf '%s\n' "$top_after") >&2; exit 1; }

# ---------------------------------------------------------------------------
# 4. Rollback transaction: candidate -> preserve -> promote -> migrate ->
#    set-default -> reconcile -> success evidence.
# ---------------------------------------------------------------------------
build_nested_fixture
: > "$sandbox/commands.log"
rollback_output="$(run_harness 'FAKE_NESTED_SNAPSHOTS_RC=0; run_host_snapshots rollback 1')"
grep -Fq 'HOST_ROLLBACK_RESULT=SUCCESS' <<<"$rollback_output" \
    || { echo 'FAIL: rollback success evidence is missing' >&2; printf '%s\n' "$rollback_output" >&2; exit 1; }
grep -Fq 'HOST_ROLLBACK_REBOOT_REQUIRED=1' <<<"$rollback_output" \
    || { echo 'FAIL: rollback must require a reboot' >&2; exit 1; }
grep -Fq 'HOST_ROLLBACK_NEW_ROOT=@' <<<"$rollback_output" \
    || { echo 'FAIL: promoted root evidence is missing' >&2; exit 1; }
grep -Fq 'Repair change status snapshots: changed' <<<"$rollback_output" \
    || { echo 'FAIL: rollback change status is missing' >&2; exit 1; }
grep -Fq 'set-default 256' "$sandbox/commands.log" \
    || { echo 'FAIL: promoted @ was not set as the Btrfs default' >&2; cat "$sandbox/commands.log" >&2; exit 1; }
[[ -f "$sandbox/top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the nested @/.snapshots child was not migrated into the promoted @' >&2; exit 1; }
[[ -f "$sandbox/top/@/etc/os-release" ]] \
    || { echo 'FAIL: the promoted @ is missing its root metadata' >&2; exit 1; }
backup_count="$(find "$sandbox/top" -mindepth 1 -maxdepth 1 -type d -name '@rollback-before-*' | wc -l)"
[[ "$backup_count" == 1 ]] \
    || { echo 'FAIL: the running @ was not preserved as one @rollback-before-* root' >&2; exit 1; }
if find "$sandbox/top" -mindepth 1 -maxdepth 1 -type d -name '@rollback-new-*' | grep -q .; then
    echo 'FAIL: a rollback candidate was left behind after success' >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# 4b. Round 149 (ITEM 1): the separate /boot capture runs BEFORE the
#     transaction and the restore runs BEFORE the boot-stack reconcile, in
#     that order (the commands.log evidence).  The in-Btrfs case (no separate
#     /boot) never captures or restores.
# ---------------------------------------------------------------------------
build_nested_fixture
: > "$sandbox/commands.log"
rm -f "$sandbox/reconcile-count"
capture_rollback="$(run_harness 'FAKE_NESTED_SNAPSHOTS_RC=0; FAKE_BOOT_RC=0; FAKE_SNAP_BOOT_RC=0; FAKE_BOOT_MOUNTED_RC=0; FAKE_BOOT_DEVICE=/dev/test-boot; FAKE_CAPTURE_PRESENT=1; run_host_snapshots rollback 1')"
grep -Fq 'HOST_ROLLBACK_RESULT=SUCCESS' <<<"$capture_rollback" \
    || { echo 'FAIL: the separate /boot rollback did not succeed' >&2; printf '%s\n' "$capture_rollback" >&2; exit 1; }
capture_idx="$(grep -n '^boot-capture /boot$' "$sandbox/commands.log" | head -n1 | cut -d: -f1)"
mount_idx="$(grep -n '^mount-promoted$' "$sandbox/commands.log" | head -n1 | cut -d: -f1)"
restore_idx="$(grep -n '^boot-restore ' "$sandbox/commands.log" | head -n1 | cut -d: -f1)"
[[ -n "$capture_idx" ]] \
    || { echo 'FAIL: the separate /boot rollback never captured /boot' >&2; cat "$sandbox/commands.log" >&2; exit 1; }
[[ -n "$mount_idx" && -n "$restore_idx" ]] \
    || { echo 'FAIL: the separate /boot rollback never restored the capture' >&2; cat "$sandbox/commands.log" >&2; exit 1; }
[[ "$capture_idx" -lt "$mount_idx" && "$mount_idx" -lt "$restore_idx" ]] \
    || { echo 'FAIL: the /boot capture must precede the transaction and the restore must follow the promoted mount' >&2; cat "$sandbox/commands.log" >&2; exit 1; }
# The in-Btrfs rollback (no separate /boot) must never touch the capture.
build_nested_fixture
: > "$sandbox/commands.log"
run_harness 'FAKE_NESTED_SNAPSHOTS_RC=0; run_host_snapshots rollback 1' >/dev/null
if grep -qE '^boot-(capture|restore)' "$sandbox/commands.log"; then
    echo 'FAIL: an in-Btrfs rollback captured or restored a separate /boot' >&2
    cat "$sandbox/commands.log" >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# 4c. Y6 (the do-not-reboot leftover, the host root): both the promote and
#     the restore-back renames fail -> the -new- candidate still gets a
#     delete attempt + the named leftover when the delete cannot run.  The
#     A/B: the delete-success arm removes the candidate; the delete-failure
#     arm emits rollback-staging-leftover and the candidate survives.
# ---------------------------------------------------------------------------
build_nested_fixture
: > "$sandbox/commands.log"
if host_y6_a="$(run_harness 'FAKE_NESTED_SNAPSHOTS_RC=0; '"$y6_mv_blocker"'; run_host_snapshots rollback 1' 2>&1)"; then
    echo 'FAIL: the do-not-reboot host rollback reported success' >&2
    printf '%s\n' "$host_y6_a" >&2
    exit 1
fi
grep -Fq 'Do not reboot.' <<<"$host_y6_a" \
    || { echo 'FAIL: the host do-not-reboot rollback lacks the do-not-reboot wording' >&2; printf '%s\n' "$host_y6_a" >&2; exit 1; }
grep -Fq 'btrfs subvolume delete '"$sandbox/top/@rollback-new-" "$sandbox/commands.log" \
    || { echo 'FAIL: the host do-not-reboot branch made no candidate delete attempt' >&2; cat "$sandbox/commands.log" >&2; exit 1; }
if grep -Fq 'msg:rollback-staging-leftover' <<<"$host_y6_a"; then
    echo 'FAIL: a successful host candidate delete still emitted the leftover message' >&2
    printf '%s\n' "$host_y6_a" >&2
    exit 1
fi
if find "$sandbox/top" -maxdepth 1 -type d -name '@rollback-new-*' | grep -q .; then
    echo 'FAIL: the deleted -new- candidate survived on the host top level' >&2
    exit 1
fi

build_nested_fixture
: > "$sandbox/commands.log"
if host_y6_b="$(run_harness 'FAKE_NESTED_SNAPSHOTS_RC=0; '"$y6_mv_blocker"'; export FAKE_BTRFS_DELETE_RC=1; run_host_snapshots rollback 1' 2>&1)"; then
    echo 'FAIL: the do-not-reboot host rollback (failed delete) reported success' >&2
    printf '%s\n' "$host_y6_b" >&2
    exit 1
fi
grep -Fq 'msg:rollback-staging-leftover' <<<"$host_y6_b" \
    || { echo 'FAIL: the failed host candidate delete was not named as a staging leftover' >&2; printf '%s\n' "$host_y6_b" >&2; exit 1; }
if ! find "$sandbox/top" -maxdepth 1 -type d -name '@rollback-new-*' | grep -q .; then
    echo 'FAIL: the named leftover candidate is missing from the host top level' >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# 4d. Y1/Y2 extended (the restage ELSE-branch three-way, the HOST twin): the
#     host restage's `show running && ! show promoted` pair gets the same
#     three-way classification.  A: the proven pair moves the store back;
#     B: a degraded promoted-side show fails closed (never a mutation over an
#     unverified destination); B': a degraded running-side show fails closed
#     (never a silent skip); C: a proven both-present state stays untouched.
# ---------------------------------------------------------------------------
build_host_restage_else_fixture() {
    rm -rf "$sandbox/top"
    mkdir -p "$sandbox/top/@/etc" "$sandbox/top/@rollback-before-test/.snapshots/1/snapshot"
    printf 'ID=test\nPRETTY_NAME="Staged Root"\n' > "$sandbox/top/@/etc/os-release"
    : > "$sandbox/top/@rollback-before-test/.snapshots/1/info.xml"
}

host_restage_else_env='host_snapshot_unmount_scratch() { return 0; }; host_snapshot_staged_state() { return 0; }'

# 4d-A: the move-back runs.
build_host_restage_else_fixture
: > "$sandbox/commands.log"
host_restage_else_a="$(run_harness "$host_restage_else_env; _rc=0; host_snapshot_cancel_restage_recovery \"$sandbox/top\" \"@rollback-failed-test\" \"@rollback-before-test\" \"@\" || _rc=\$?; printf 'HOST_RESTAGE_RC=%s\n' \"\$_rc\"")"
grep -Fqx 'HOST_RESTAGE_RC=0' <<<"$host_restage_else_a" \
    || { echo 'FAIL: the host restage else-branch move-back did not report restaged' >&2; printf '%s\n' "$host_restage_else_a" >&2; exit 1; }
[[ -f "$sandbox/top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the host restage else-branch did not move the store back under the promoted root' >&2; exit 1; }
[[ ! -e "$sandbox/top/@rollback-before-test/.snapshots" ]] \
    || { echo 'FAIL: the host restage else-branch left the store under the preserved root' >&2; exit 1; }

# 4d-B: a degraded PROMOTED-side show fails closed, no mutation.
build_host_restage_else_fixture
: > "$sandbox/commands.log"
host_restage_else_b="$(run_harness "$host_restage_else_env; export FAKE_SUBVOL_SHOW_DEGRADED_PATHS=\"$sandbox/top/@/.snapshots\"; _rc=0; host_snapshot_cancel_restage_recovery \"$sandbox/top\" \"@rollback-failed-test\" \"@rollback-before-test\" \"@\" || _rc=\$?; printf 'HOST_RESTAGE_RC=%s\n' \"\$_rc\"")"
grep -Fqx 'HOST_RESTAGE_RC=1' <<<"$host_restage_else_b" \
    || { echo 'FAIL: a degraded promoted-side show did not fail the host restage else-branch closed' >&2; printf '%s\n' "$host_restage_else_b" >&2; exit 1; }
grep -Fq 'msg:host-rollback-cannot-move-snapshots' <<<"$host_restage_else_b" \
    || { echo 'FAIL: the degraded promoted-side host restage lacks the named move-back failure' >&2; printf '%s\n' "$host_restage_else_b" >&2; exit 1; }
[[ -f "$sandbox/top/@rollback-before-test/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the degraded promoted-side host restage still moved the store (unverified destination)' >&2; exit 1; }
[[ ! -e "$sandbox/top/@/.snapshots" ]] \
    || { echo 'FAIL: the degraded promoted-side host restage created a store under @ (mutation over an unverified state)' >&2; exit 1; }

# 4d-B': a degraded RUNNING-side show fails closed, never a silent skip.
build_host_restage_else_fixture
: > "$sandbox/commands.log"
host_restage_else_b2="$(run_harness "$host_restage_else_env; export FAKE_SUBVOL_SHOW_DEGRADED_PATHS=\"$sandbox/top/@rollback-before-test/.snapshots\"; _rc=0; host_snapshot_cancel_restage_recovery \"$sandbox/top\" \"@rollback-failed-test\" \"@rollback-before-test\" \"@\" || _rc=\$?; printf 'HOST_RESTAGE_RC=%s\n' \"\$_rc\"")"
grep -Fqx 'HOST_RESTAGE_RC=1' <<<"$host_restage_else_b2" \
    || { echo 'FAIL: a degraded running-side show did not fail the host restage else-branch closed' >&2; printf '%s\n' "$host_restage_else_b2" >&2; exit 1; }
grep -Fq 'msg:host-rollback-cannot-move-snapshots' <<<"$host_restage_else_b2" \
    || { echo 'FAIL: the degraded running-side host restage lacks the named move-back failure' >&2; printf '%s\n' "$host_restage_else_b2" >&2; exit 1; }

# 4d-C: a proven both-present state stays untouched.
build_host_restage_else_fixture
mkdir -p "$sandbox/top/@/.snapshots/1/snapshot"
: > "$sandbox/top/@/.snapshots/1/info.xml"
: > "$sandbox/commands.log"
host_restage_else_c="$(run_harness "$host_restage_else_env; _rc=0; host_snapshot_cancel_restage_recovery \"$sandbox/top\" \"@rollback-failed-test\" \"@rollback-before-test\" \"@\" || _rc=\$?; printf 'HOST_RESTAGE_RC=%s\n' \"\$_rc\"")"
grep -Fqx 'HOST_RESTAGE_RC=0' <<<"$host_restage_else_c" \
    || { echo 'FAIL: the both-stores host restage else-branch did not report restaged' >&2; printf '%s\n' "$host_restage_else_c" >&2; exit 1; }
[[ -f "$sandbox/top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the both-stores host restage disturbed the promoted store' >&2; exit 1; }
[[ -f "$sandbox/top/@rollback-before-test/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the both-stores host restage moved the running-side store (a proven both-present state must stay untouched)' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 5. Rollback failure restores the preserved root and reports recovery.
# ---------------------------------------------------------------------------
build_nested_fixture
: > "$sandbox/commands.log"
if failed_output="$(run_harness 'FAKE_RECONCILE_RC=1; run_host_snapshots rollback 1' 2>&1)"; then
    echo 'FAIL: a failing reconcile must fail the host rollback' >&2
    exit 1
fi
grep -Fq 'HOST_ROLLBACK_RECOVERY=ok' <<<"$failed_output" \
    || { echo 'FAIL: automatic recovery was not reported as ok' >&2; printf '%s\n' "$failed_output" >&2; exit 1; }
[[ -f "$sandbox/top/@/etc/os-release" && -f "$sandbox/top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: recovery did not restore a complete preserved @' >&2; exit 1; }
if grep -Fq 'HOST_ROLLBACK_RESULT=SUCCESS' <<<"$failed_output"; then
    echo 'FAIL: a failed rollback reported success' >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# 6. Undo target: an existing @rollback-before-* subvolume is a valid target
#    and an arbitrary name is refused.
# ---------------------------------------------------------------------------
build_nested_fixture
mkdir -p "$sandbox/top/@rollback-before-20260920-120000/etc"
printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$sandbox/top/@rollback-before-20260920-120000/etc/os-release"
printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$sandbox/top/@rollback-before-20260920-120000/etc/fstab"
undo_output="$(run_harness 'run_host_snapshots plan @rollback-before-20260920-120000')"
grep -Fq 'PLAN_OK=1' <<<"$undo_output" \
    || { echo 'FAIL: an existing undo point was not accepted as a rollback target' >&2; printf '%s\n' "$undo_output" >&2; exit 1; }
grep -Fq 'Snapper type: rollback-backup' <<<"$undo_output" \
    || { echo 'FAIL: the undo plan does not name the rollback backup type' >&2; exit 1; }
if run_harness 'run_host_snapshots plan @rollback-before-evil' >/dev/null 2>&1; then
    echo 'FAIL: an arbitrary @rollback-before-* name was accepted' >&2
    exit 1
fi

# The undo transaction preserves the currently running @ as a new backup.
: > "$sandbox/commands.log"
undo_rollback="$(run_harness 'run_host_snapshots rollback @rollback-before-20260920-120000')"
grep -Fq 'HOST_ROLLBACK_RESULT=SUCCESS' <<<"$undo_rollback" \
    || { echo 'FAIL: the undo rollback did not succeed' >&2; printf '%s\n' "$undo_rollback" >&2; exit 1; }
[[ -f "$sandbox/top/@/etc/os-release" ]] || { echo 'FAIL: undo did not promote @' >&2; exit 1; }
[[ -f "$sandbox/top/@rollback-before-20260920-120000/etc/os-release" ]] \
    || { echo 'FAIL: the selected undo point was consumed' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 7. Host reboot: explicit mechanisms only, never an unprivileged fallback.
# ---------------------------------------------------------------------------
reboot_body="$(sed -n '/^run_host_reboot()/,/^}/p' "$HELPER")"
grep -q 'systemctl reboot --no-block' <<<"$reboot_body"
grep -q 'rc-shutdown -r now' <<<"$reboot_body"
grep -q 'HOST_REBOOT_SCHEDULED=1' <<<"$reboot_body"
if grep -Eq 'systemctl --user|sudo ' <<<"$reboot_body"; then
    echo 'FAIL: host-reboot must not fall back to an unprivileged mechanism' >&2
    exit 1
fi

# host-reboot is unreachable without a running-host identity: the helper
# re-proves the selected disk backs / before scheduling anything.
grep -q 'prepare_running_host "\$raw_disk" "\$raw_root" no' <<<"$reboot_body" \
    || { echo 'FAIL: host-reboot does not re-prove the running-host identity' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 8. ZFS-on-root running-host detection and ZFS-aware boot-chain capability.
#    A ZFS-on-root host resolves `/` via findmnt to a dataset (rpool/ROOT/...)
#    rather than a block device.  The running-host root assertion must map the
#    dataset to its pool vdev so the read-only and package host stages proceed.
#    The boot-chain stages are now ZFS-aware instead of fail-closed: initramfs
#    requires update-initramfs + the zfs-initramfs hook, grub requires the GRUB
#    ZFS module + a resolvable root pool, efi keeps the standard ESP preflight
#    and boot-stack follows its constituents.  A missing prerequisite still
#    fails closed with a probe-based reason (never a distribution, never a
#    blanket "not ZFS-aware" refusal).
# ---------------------------------------------------------------------------
# Static wiring: the resolver and the per-stage ZFS probes must be present.
for fn in zfs_pool_backing_devices zfs_dataset_backing_block \
    running_host_root_is_zfs_dataset running_host_zfs_root_pool \
    running_host_zfs_root_resolvable target_zfs_initramfs_hook_present \
    target_grub_zfs_module_present; do
    grep -q "^${fn}()" "$HELPER" \
        || { echo "FAIL: missing helper function: $fn" >&2; exit 1; }
done
assert_body="$(sed -n '/^assert_target_is_running_host()/,/^}/p' "$HELPER")"
grep -Fq 'zfs_dataset_backing_block "$root_source" "$root_device"' <<<"$assert_body" \
    || { echo 'FAIL: the running-host root assertion does not map a ZFS dataset to its vdev' >&2; exit 1; }
initramfs_body="$(sed -n '/^initramfs_unavailable_reason()/,/^}/p' "$HELPER")"
grep -Fq 'target_root_is_zfs_dataset' <<<"$initramfs_body" \
    || { echo 'FAIL: initramfs availability is not ZFS-aware' >&2; exit 1; }
grep -Fq 'target_zfs_initramfs_hook_present' <<<"$initramfs_body" \
    || { echo 'FAIL: initramfs does not require the zfs-initramfs hook on ZFS root' >&2; exit 1; }
grub_body="$(sed -n '/^grub_unavailable_reason()/,/^}/p' "$HELPER")"
grep -Fq 'target_grub_zfs_module_present' <<<"$grub_body" \
    || { echo 'FAIL: grub does not require the GRUB ZFS module on ZFS root' >&2; exit 1; }
grep -Fq 'target_root_zfs_resolvable' <<<"$grub_body" \
    || { echo 'FAIL: grub does not require a resolvable ZFS root pool' >&2; exit 1; }
# The blanket "not ZFS-aware" refusal must be gone.
if grep -q 'is not ZFS-aware' "$HELPER"; then
    echo 'FAIL: the blanket "not ZFS-aware" ZFS-on-root refusal is still present' >&2
    exit 1
fi

mkdir -p "$sandbox/state"
cat > "$sandbox/zfs-harness.sh" <<'ZFSHARNESS'
#!/usr/bin/env bash
set -Eeuo pipefail
source <(sed '/^main "\$@"/d' "${HELPER:?}")
trap - EXIT INT TERM HUP

# ZFS-on-root topology fixture (no real device is touched).  /dev/vda is the
# selected host disk (rpool vdev on /dev/vda4, bpool on /dev/vda2, ESP on
# /dev/vda1); /dev/vdb is a foreign disk used to prove the same-disk rule.
is_block_device() {
    case "$1" in
        /dev/vda|/dev/vda1|/dev/vda2|/dev/vda3|/dev/vda4|/dev/vdb|/dev/vdb1|/dev/vdb2) return 0 ;;
        *) return 1 ;;
    esac
}
canonical_block() { is_block_device "$1" && printf '%s\n' "$1"; }
top_disks_for() {
    case "$1" in
        /dev/vda|/dev/vda1|/dev/vda2|/dev/vda3|/dev/vda4) printf '%s\n' /dev/vda ;;
        /dev/vdb|/dev/vdb1|/dev/vdb2) printf '%s\n' /dev/vdb ;;
        *) return 1 ;;
    esac
}
same_single_top_disk() {
    local -a a=() b=()
    mapfile -t a < <(top_disks_for "$1" 2>/dev/null | sort -u || true)
    mapfile -t b < <(top_disks_for "$2" 2>/dev/null | sort -u || true)
    [[ ${#a[@]} -eq 1 && ${#b[@]} -eq 1 && "${a[0]}" == "${b[0]}" ]]
}
need() { :; }
mountpoint() { return 1; }
mapper_aliases_for_device() { return 0; }
read_target_os() { TARGET_OS_ID=ubuntu; TARGET_OS_LIKE=debian; TARGET_PRETTY='Ubuntu Contract Test'; }
detect_mounted_esp() { EFI_ESP_SOURCE=/dev/vda1; EFI_ESP_FSTYPE=vfat; TARGET_ESP_MOUNT=/boot/efi; }
current_btrfs_subvol() { return 1; }

findmnt() {
    local target="" columns=""
    while (($#)); do
        case "$1" in
            --target) target="$2"; shift 2 ;;
            -o) columns="$2"; shift 2 ;;
            *) shift ;;
        esac
    done
    case "$target:$columns" in
        "/:SOURCE") printf '%s\n' "${FAKE_ROOT_SOURCE:-rpool/ROOT/ubuntu_qev764}" ;;
        "/:SOURCE,FSTYPE") printf '%s %s\n' "${FAKE_ROOT_SOURCE:-rpool/ROOT/ubuntu_qev764}" "${FAKE_ROOT_FSTYPE:-zfs}" ;;
        "/boot:SOURCE") printf 'bpool/BOOT/ubuntu_qev764\n' ;;
        "/boot:SOURCE,FSTYPE") printf 'bpool/BOOT/ubuntu_qev764 zfs\n' ;;
        "/boot/efi:SOURCE") printf '/dev/vda1\n' ;;
        "/boot/efi:SOURCE,FSTYPE") printf '/dev/vda1 vfat\n' ;;
    esac
    # Round 42: the ZFS boot-chain gates probe the SELECTED scope's root mount
    # ($TARGET_ROOT — the running host "/" or the capability fixture's pinned
    # root), never the recovery host alone.  Answer the fixture root with the
    # same dataset source as the running host so the 8d/8e capability drills
    # exercise the scope-scoped probe.
    if [[ -n "${ZFS_FIXTURE_ROOT:-}" && "$target" == "$ZFS_FIXTURE_ROOT" && "$columns" == SOURCE ]]; then
        printf '%s\n' "${FAKE_ROOT_SOURCE:-rpool/ROOT/ubuntu_qev764}"
    fi
    return 0
}

lsblk() {
    local args="$*"
    case "$args" in
        *'-ndo FSTYPE'*)
            case "$args" in
                *vda4*) printf 'zfs_member\n' ;;
                *vda2*) printf 'zfs_member\n' ;;
                *vda1*) printf 'vfat\n' ;;
                *) printf '\n' ;;
            esac
            ;;
        *'-prno NAME,TYPE,FSTYPE'*)
            printf '/dev/vda1 part vfat\n'
            printf '/dev/vda2 part zfs_member\n'
            printf '/dev/vda3 part swap\n'
            printf '/dev/vda4 part zfs_member\n'
            printf '/dev/vda disk \n'
            ;;
    esac
    return 0
}

zpool() {
    case "$*" in
        "status -P rpool"*)
            printf '  pool: rpool\n state: ONLINE\nconfig:\n\n\tNAME        STATE     READ WRITE CKSUM\n\trpool       ONLINE       0     0     0\n\t  /dev/vda4  ONLINE       0     0     0\n'
            ;;
        "list -v -H -P -o name rpool"*)
            printf 'rpool\n  /dev/vda4\n'
            ;;
        "list -H -o name"*) printf 'rpool\nbpool\n' ;;
        "list -H -o guid"*) printf '1234567890\n' ;;
    esac
    return 0
}

# Host-scope tail capability lines are a separate feature and are pinned so the
# ZFS-on-root capability assertions stay machine-independent.
host_snapshot_rollback_evidence() { printf 'snapper not detected; running root unknown; snapshot store not mounted'; }
host_snapshot_rollback_unavailable_reason() { printf 'the running host root filesystem is zfs_member, not Btrfs'; return 1; }
host_reboot_unavailable_reason() { printf 'no supported reboot mechanism in the contract fixture'; return 1; }
host_default_unavailable_reason() { printf 'no default-selection probe in the contract fixture'; return 1; }
host_default_diagnostic_evidence() { return 0; }

eval "${HARNESS_CODE:?missing HARNESS_CODE}"
ZFSHARNESS
chmod +x "$sandbox/zfs-harness.sh"

run_zfs_harness() {
    HELPER="$HELPER" BOOT_BITCH_STATE_ROOT="$sandbox/state" HARNESS_CODE="$1" \
        bash --noprofile --norc "$sandbox/zfs-harness.sh"
}

# 8a. The running-host identity check accepts the ZFS dataset root by mapping it
#     to /dev/vda4 (the pool vdev the caller supplied) and resolving it to the
#     single physical disk /dev/vda.
za_out="$(run_zfs_harness '
    prepare_running_host /dev/vda /dev/vda4 no
    printf "ROOT_CANONICAL=%s ROOT_DEVICE=%s\n" "$ROOT_CANONICAL" "$ROOT_DEVICE"
' 2>&1)"
grep -Fq 'msg:running-host-identity-pass' <<<"$za_out" \
    || { echo 'FAIL: ZFS-on-root running host was not accepted by the identity check' >&2; printf '%s\n' "$za_out" >&2; exit 1; }
grep -Fq 'ROOT_CANONICAL=/dev/vda4 ROOT_DEVICE=/dev/vda4' <<<"$za_out" \
    || { echo 'FAIL: the ZFS dataset root did not resolve to its pool vdev' >&2; printf '%s\n' "$za_out" >&2; exit 1; }

# 8a-whole. ZFS-on-root accepts the whole disk as the root component: the
#     unprivileged caller cannot tell the rpool vdev (/dev/vda4) from the bpool
#     partition (/dev/vda2) via lsblk (both zfs_member), so it may name the
#     whole disk /dev/vda.  prepare_running_host must re-resolve it to the pool
#     vdev before the fstype check, so the host stages run against zfs_member
#     (/dev/vda4) instead of failing on the FSTYPE-less disk.
za_whole="$(run_zfs_harness '
    prepare_running_host /dev/vda /dev/vda no
    printf "ROOT_CANONICAL=%s ROOT_DEVICE=%s\n" "$ROOT_CANONICAL" "$ROOT_DEVICE"
' 2>&1)"
grep -Fq 'msg:running-host-identity-pass' <<<"$za_whole" \
    || { echo 'FAIL: ZFS-on-root whole-disk host was not accepted' >&2; printf '%s\n' "$za_whole" >&2; exit 1; }
grep -Fq 'ROOT_CANONICAL=/dev/vda4 ROOT_DEVICE=/dev/vda4' <<<"$za_whole" \
    || { echo 'FAIL: the whole-disk root component was not re-resolved to its pool vdev' >&2; printf '%s\n' "$za_whole" >&2; exit 1; }
if grep -Fq 'not an unlocked filesystem' <<<"$za_whole"; then
    echo 'FAIL: the whole-disk root component failed the fstype check' >&2; printf '%s\n' "$za_whole" >&2; exit 1
fi

# 8b. A root component on a DIFFERENT disk still fails closed: /dev/vdb resolves
#     to a different top-level disk than the verified /dev/vda, even though the
#     ZFS-on-root relaxation no longer demands the exact pool vdev match.
zb_reject="$(run_zfs_harness '
    assert_target_is_running_host /dev/vda /dev/vdb
' 2>&1 || true)"
grep -Fq 'Supplied root component does not belong to the selected host disk.' <<<"$zb_reject" \
    || { echo 'FAIL: a root component on a different disk was accepted for a ZFS dataset root' >&2; printf '%s\n' "$zb_reject" >&2; exit 1; }

# 8b-ext4. A non-ZFS (ext4) root keeps the exact-match requirement: the relaxed
#     ZFS-on-root rule must never weaken the identity check for conventional
#     block-device roots.  The exact root component is accepted, the whole disk
#     is not.
z_ext4_accept="$(run_zfs_harness '
    FAKE_ROOT_SOURCE=/dev/vda2
    FAKE_ROOT_FSTYPE=ext4
    assert_target_is_running_host /dev/vda /dev/vda2
    printf "EXT4_EXACT_ACCEPTED\n"
' 2>&1)"
grep -Fq 'EXT4_EXACT_ACCEPTED' <<<"$z_ext4_accept" \
    || { echo 'FAIL: an ext4 host rejected its exact root component' >&2; printf '%s\n' "$z_ext4_accept" >&2; exit 1; }
z_ext4_reject="$(run_zfs_harness '
    FAKE_ROOT_SOURCE=/dev/vda2
    FAKE_ROOT_FSTYPE=ext4
    assert_target_is_running_host /dev/vda /dev/vda
' 2>&1 || true)"
grep -Fq 'Supplied root component does not match the currently running root filesystem.' <<<"$z_ext4_reject" \
    || { echo 'FAIL: an ext4 host accepted a non-exact root component' >&2; printf '%s\n' "$z_ext4_reject" >&2; exit 1; }

# 8b-ext4-prep. The ZFS re-resolution in prepare_running_host is a no-op for a
#     conventional ext4 root: running_host_root_is_zfs_dataset is false for a
#     block-device source, so ROOT_CANONICAL stays exactly as supplied and the
#     fstype check still passes on the caller's own component.
z_ext4_prep="$(run_zfs_harness '
    FAKE_ROOT_SOURCE=/dev/vda2
    FAKE_ROOT_FSTYPE=ext4
    lsblk() { [[ "$*" == *"-ndo FSTYPE"* ]] && printf "ext4\n"; }
    prepare_running_host /dev/vda /dev/vda2 no
    printf "ROOT_CANONICAL=%s ROOT_DEVICE=%s\n" "$ROOT_CANONICAL" "$ROOT_DEVICE"
' 2>&1)"
grep -Fq 'msg:running-host-identity-pass' <<<"$z_ext4_prep" \
    || { echo 'FAIL: an ext4 host was not accepted by prepare_running_host' >&2; printf '%s\n' "$z_ext4_prep" >&2; exit 1; }
grep -Fq 'ROOT_CANONICAL=/dev/vda2 ROOT_DEVICE=/dev/vda2' <<<"$z_ext4_prep" \
    || { echo 'FAIL: the ext4 root component was altered by the ZFS re-resolution' >&2; printf '%s\n' "$z_ext4_prep" >&2; exit 1; }

# 8c. The lsblk fallback (no zpool present) still resolves the root through the
#     caller's zfs_member vdev partition.
zfallback_out="$(run_zfs_harness '
    zpool() { return 1; }
    prepare_running_host /dev/vda /dev/vda4 no
    printf "FALLBACK_OK ROOT_CANONICAL=%s\n" "$ROOT_CANONICAL"
' 2>&1)"
grep -Fq 'FALLBACK_OK ROOT_CANONICAL=/dev/vda4' <<<"$zfallback_out" \
    || { echo 'FAIL: the zfs_member lsblk fallback did not resolve the ZFS dataset root' >&2; printf '%s\n' "$zfallback_out" >&2; exit 1; }

# 8d. Capability lines: the ZFS root is accepted for read-only + package
#     stages, the ZFS-aware boot-chain stages (initramfs, grub, efi, bootstack)
#     are available when their ZFS prerequisites are present, and the
#     filesystem (zpool check/scrub) capability is available.
mkdir -p "$sandbox/zfs-root"/usr/bin "$sandbox/zfs-root"/usr/sbin \
    "$sandbox/zfs-root"/usr/lib/systemd/system "$sandbox/zfs-root"/var/lib/dpkg \
    "$sandbox/zfs-root"/etc/apt "$sandbox/zfs-root"/boot/grub \
    "$sandbox/zfs-root"/usr/share/initramfs-tools/hooks \
    "$sandbox/zfs-root"/usr/lib/grub/x86_64-efi
printf 'ID=ubuntu\nID_LIKE=debian\nPRETTY_NAME="Ubuntu Contract Test"\n' > "$sandbox/zfs-root/etc/os-release"
for tool in dpkg apt-get dkms; do : > "$sandbox/zfs-root/usr/bin/$tool"; chmod +x "$sandbox/zfs-root/usr/bin/$tool"; done
: > "$sandbox/zfs-root/usr/sbin/update-initramfs"; chmod +x "$sandbox/zfs-root/usr/sbin/update-initramfs"
: > "$sandbox/zfs-root/usr/sbin/mkinitramfs"; chmod +x "$sandbox/zfs-root/usr/sbin/mkinitramfs"
: > "$sandbox/zfs-root/usr/bin/grub-mkconfig"; chmod +x "$sandbox/zfs-root/usr/bin/grub-mkconfig"
: > "$sandbox/zfs-root/usr/sbin/grub-install"; chmod +x "$sandbox/zfs-root/usr/sbin/grub-install"
: > "$sandbox/zfs-root/usr/share/initramfs-tools/hooks/zfs"
: > "$sandbox/zfs-root/usr/lib/grub/x86_64-efi/zfs.mod"
printf 'Package: base-files\nStatus: install ok installed\nVersion: 1\n\n' > "$sandbox/zfs-root/var/lib/dpkg/status"
printf 'deb http://deb.example.invalid/ stable main\n' > "$sandbox/zfs-root/etc/apt/sources.list"
: > "$sandbox/zfs-root/usr/lib/systemd/system/graphical.target"
: > "$sandbox/zfs-root/boot/grub/grub.cfg"

run_zfs_capabilities() {
    ZFS_FIXTURE_ROOT="$sandbox/zfs-root" run_zfs_harness '
        RUNNING_HOST_MODE=1
        TARGET_ROOT="$ZFS_FIXTURE_ROOT"
        TARGET_DISK=/dev/vda
        ROOT_DEVICE=/dev/vda4
        ROOT_CANONICAL=/dev/vda4
        TARGET_OS_ID=ubuntu
        TARGET_OS_LIKE=debian
        SESSION_LOG=/dev/null
        diagnostic_repair_capabilities
    ' 2>&1
}

zc_out="$(run_zfs_capabilities)"
for line in \
    'Repair tool validate: available' \
    'Repair tool dpkg: available' \
    'Repair tool fixbroken: available' \
    'Repair tool aptupdate: available' \
    'Repair tool upgrade: available' \
    'Repair tool initramfs: available' \
    'Repair tool grub: available' \
    'Repair tool efi: available' \
    'Repair tool bootstack: available' \
    'Repair tool filesystem: available'; do
    grep -Fqx "$line" <<<"$zc_out" \
        || { echo "FAIL: ZFS-on-root capability line missing: $line" >&2; printf '%s\n' "$zc_out" >&2; exit 1; }
done
# extlinux is not the ZFS-on-root bootloader: it fails closed with its normal
# probe-based reason (no update-extlinux tooling), never a ZFS blanket refusal.
grep -Fqx 'Repair tool extlinux: unavailable|reason:missing-update-extlinux' <<<"$zc_out" \
    || { echo 'FAIL: ZFS-on-root extlinux reason is not the probe-based tooling reason' >&2; printf '%s\n' "$zc_out" >&2; exit 1; }
# The reasons are probe-based and must never name a distribution or the old
# blanket "not ZFS-aware" wording.
if grep -E '^Repair tool [a-z]+: unavailable\|' <<<"$zc_out" | grep -Eqi 'ubuntu|debian|alpine|arch|fedora|tuxedo|not ZFS-aware'; then
    echo 'FAIL: a ZFS-on-root unavailable reason names a distribution or the retired blanket refusal' >&2
    printf '%s\n' "$zc_out" >&2
    exit 1
fi
# F6 chunk A: the `accounts` key joins the preamble (19 lines).
[[ "$(grep -c '^Repair tool ' <<<"$zc_out")" -eq 19 ]] \
    || { echo 'FAIL: the ZFS-on-root capability preamble lost a key line' >&2; printf '%s\n' "$zc_out" >&2; exit 1; }

# 8e. Missing ZFS prerequisites fail closed with the exact prerequisite named.
#     Removing the zfs-initramfs hook disables the initramfs stage.
rm -f "$sandbox/zfs-root/usr/share/initramfs-tools/hooks/zfs"
zc_no_hook="$(run_zfs_capabilities)"
grep -Fqx 'Repair tool initramfs: unavailable|reason:missing-zfs-initramfs-hook' <<<"$zc_no_hook" \
    || { echo 'FAIL: missing zfs-initramfs hook did not fail closed with the exact reason' >&2; grep '^Repair tool initramfs' <<<"$zc_no_hook" >&2; exit 1; }
: > "$sandbox/zfs-root/usr/share/initramfs-tools/hooks/zfs"

#     Removing the GRUB ZFS module disables the grub stage.
rm -f "$sandbox/zfs-root/usr/lib/grub/x86_64-efi/zfs.mod"
zc_no_module="$(run_zfs_capabilities)"
grep -Fqx 'Repair tool grub: unavailable|reason:missing-grub-zfs-module' <<<"$zc_no_module" \
    || { echo 'FAIL: missing GRUB ZFS module did not fail closed with the exact reason' >&2; grep '^Repair tool grub' <<<"$zc_no_module" >&2; exit 1; }
: > "$sandbox/zfs-root/usr/lib/grub/x86_64-efi/zfs.mod"

#     An unimported/unresolvable root pool disables the grub stage.
zc_no_pool="$(ZFS_FIXTURE_ROOT="$sandbox/zfs-root" run_zfs_harness '
    zpool() { return 1; }
    RUNNING_HOST_MODE=1
    TARGET_ROOT="$ZFS_FIXTURE_ROOT"
    TARGET_DISK=/dev/vda
    ROOT_DEVICE=/dev/vda4
    ROOT_CANONICAL=/dev/vda4
    TARGET_OS_ID=ubuntu
    TARGET_OS_LIKE=debian
    SESSION_LOG=/dev/null
    diagnostic_repair_capabilities
' 2>&1)"
grep -Fqx 'Repair tool grub: unavailable|reason:unresolvable-zfs-root' <<<"$zc_no_pool" \
    || { echo 'FAIL: an unresolvable ZFS root pool did not fail closed with the exact reason' >&2; grep '^Repair tool grub' <<<"$zc_no_pool" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 9. Nested-child safe set: the empty systemd-managed @/var/lib/portables and
#    @/var/lib/machines placeholders are tolerated and no longer produce
#    nested-subvolumes; an unknown nested child — including one nested *beneath*
#    the safe placeholders, i.e. an actual machine/portable image — still
#    refuses.  This drives the REAL host_snapshot_nested_child_paths walk
#    through a mocked `btrfs subvolume list -o /` (full record lines, so the
#    helper's own `path ` sed extraction runs).
# ---------------------------------------------------------------------------
cat > "$sandbox/safe-set-harness.sh" <<'SAFESET'
#!/usr/bin/env bash
set -euo pipefail
source <(sed '/^main "$@"/d' "${HELPER:?}")
trap - EXIT INT TERM HUP

btrfs() {
    case "${1:-}" in
        subvolume)
            case "${2:-}" in
                list)
                    # F15-R (the degraded-list seam): FAKE_BTRFS_LIST_RC models
                    # the exec-failing enumeration — a nonzero exit is the
                    # cannot-verify class, never a proven-empty rc 0.
                    [[ "${FAKE_BTRFS_LIST_RC:-0}" == 0 ]] || return "${FAKE_BTRFS_LIST_RC}"
                    [[ -n "${FAKE_SUBVOLUME_LIST:-}" ]] && printf '%s\n' "$FAKE_SUBVOLUME_LIST"
                    ;;
            esac
            ;;
    esac
    return 0
}
# F15-R: the top-branch child-paths probe attributes parent-relative entries
# through the root id — the fixture pins it (the real body reads the live
# btrfs, which the contract must never depend on).
btrfs_subvol_id() { printf '%s\n' "${FAKE_SUBVOL_ID:-256}"; }
lsblk() { printf '%s\n' "${FAKE_HOST_FSTYPE:-btrfs}"; }
snapper() { [[ "${1:-}" == --version ]] && printf 'snapper 0.10.6\n'; return 0; }
pgrep() { return 1; }
host_snapshot_snapper_config_ok() { return 0; }
host_snapshot_running_path() { printf '@\n'; }
host_snapshot_subvolid_pinned() { return 1; }
host_snapshot_has_separate_boot() { return 1; }
host_snapshot_timeshift_managed() { return 1; }
target_path_is_mounted_rw() { return 0; }
host_snapshot_free_space_ok() { return 0; }
host_package_manager_gate() { return 0; }

eval "${HARNESS_CODE:?missing HARNESS_CODE}"
SAFESET
chmod +x "$sandbox/safe-set-harness.sh"

run_safe_set_harness() {
    HELPER="$HELPER" BOOT_BITCH_STATE_ROOT="$sandbox/state" HARNESS_CODE="$1" \
        bash --noprofile --norc "$sandbox/safe-set-harness.sh"
}

# 9a. Exactly the documented safe nested children: available, no reason.
if ! safe_out="$(FAKE_SUBVOLUME_LIST=$'ID 258 gen 1 top level 5 path @/.snapshots\nID 259 gen 1 top level 5 path @/var/lib/portables\nID 260 gen 1 top level 5 path @/var/lib/machines' \
        run_safe_set_harness 'host_snapshot_rollback_unavailable_reason' 2>&1)"; then
    echo 'FAIL: the systemd-managed nested children were not tolerated' >&2
    printf '%s\n' "$safe_out" >&2
    exit 1
fi
[[ -z "$safe_out" ]] \
    || { echo 'FAIL: the systemd-managed nested children still produced a refusal reason' >&2; printf '%s\n' "$safe_out" >&2; exit 1; }

# 9b. An unknown nested child (@/data) still refuses with nested-subvolumes.
unknown_out="$(FAKE_SUBVOLUME_LIST=$'ID 258 gen 1 top level 5 path @/.snapshots\nID 259 gen 1 top level 5 path @/data' \
    run_safe_set_harness 'host_snapshot_rollback_unavailable_reason' 2>&1 || true)"
grep -Fq 'reason:nested-subvolumes' <<<"$unknown_out" \
    || { echo 'FAIL: an unknown nested child did not produce nested-subvolumes' >&2; printf '%s\n' "$unknown_out" >&2; exit 1; }
grep -Fq '@/data' <<<"$unknown_out" \
    || { echo 'FAIL: the unknown nested child path is missing from the refusal' >&2; printf '%s\n' "$unknown_out" >&2; exit 1; }

# 9c. A nested child *beneath* a safe placeholder (a real machine image) is not
#     tolerated: only the exact empty placeholder path is exempt.
machine_image_out="$(FAKE_SUBVOLUME_LIST=$'ID 258 gen 1 top level 5 path @/.snapshots\nID 259 gen 1 top level 5 path @/var/lib/machines\nID 260 gen 1 top level 5 path @/var/lib/machines/debian-test' \
    run_safe_set_harness 'host_snapshot_rollback_unavailable_reason' 2>&1 || true)"
grep -Fq 'reason:nested-subvolumes' <<<"$machine_image_out" \
    || { echo 'FAIL: a nested child beneath a safe placeholder was tolerated' >&2; printf '%s\n' "$machine_image_out" >&2; exit 1; }
grep -Fq '@/var/lib/machines/debian-test' <<<"$machine_image_out" \
    || { echo 'FAIL: the machine-image path is missing from the refusal' >&2; printf '%s\n' "$machine_image_out" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 10. Damaged-target snapshot rollback: a Btrfs repair target whose root @ is
#     missing /etc/os-release (the damaged-target symptom a prior mount-release
#     bug can leave) must still list/plan/rollback through its intact
#     @.snapshots store.  run_snapshots uses the lightweight
#     prepare_target_snapshots_only (no OS detection), so the "does not contain
#     /etc/os-release" hard failure never fires, while the running-host
#     protection and same-disk assertion still apply.
# ---------------------------------------------------------------------------
grep -q '^prepare_target_snapshots_only()' "$HELPER" \
    || { echo 'FAIL: the lightweight snapshot-only prepare function is missing' >&2; exit 1; }
snapshot_body="$(sed -n '/^run_snapshots()/,/^}/p' "$HELPER")"
grep -q 'prepare_target_snapshots_only' <<<"$snapshot_body" \
    || { echo 'FAIL: run_snapshots does not use the lightweight snapshot-only prepare' >&2; exit 1; }
if grep -q 'prepare_target ro' <<<"$snapshot_body"; then
    echo 'FAIL: run_snapshots still runs the full OS-detection prepare_target' >&2
    exit 1
fi
# The damaged-target recovery probe must call the snapshot-only prepare in its
# quiet mode so the safety preamble (protected-host-check-pass / target-disk /
# root-component) is not emitted twice on the healthy Btrfs path (the probe,
# then prepare_target ro).
recovery_probe_body="$(sed -n '/^target_root_needs_snapshot_recovery()/,/^}/p' "$HELPER")"
grep -Fq 'prepare_target_snapshots_only quiet' <<<"$recovery_probe_body" \
    || { echo 'FAIL: target_root_needs_snapshot_recovery does not call prepare_target_snapshots_only quiet' >&2; exit 1; }
# The probe's non-recovery teardown must follow the cleanup() mount-release
# invariant: plain non-lazy umount of every recorded mount first, then the
# session directory is removed ONLY behind a still-mounted check — never a
# bare rm -rf that could recurse through a still-attached mount.
grep -Fq 'still_mounted' <<<"$recovery_probe_body" \
    || { echo 'FAIL: target_root_needs_snapshot_recovery lost the still-mounted guard' >&2; exit 1; }
grep -Fq 'umount "$mnt"' <<<"$recovery_probe_body" \
    || { echo 'FAIL: target_root_needs_snapshot_recovery does not umount the recorded mounts first' >&2; exit 1; }
grep -Fq 'mount_records_prune' <<<"$recovery_probe_body" \
    || { echo 'FAIL: target_root_needs_snapshot_recovery does not prune released mount records' >&2; exit 1; }
grep -Fq 'rm -rf -- "$SESSION_DIR"' <<<"$recovery_probe_body" \
    || { echo 'FAIL: target_root_needs_snapshot_recovery no longer removes the released session directory' >&2; exit 1; }
# The rm -rf must sit behind the still-mounted check, never before it.
if ! awk '/still_mounted/{guard=NR} /rm -rf -- "\$SESSION_DIR"/{if (!guard) exit 1; exit 0}' \
        <<<"$recovery_probe_body" >/dev/null; then
    echo 'FAIL: target_root_needs_snapshot_recovery deletes the session directory without the still-mounted guard' >&2
    exit 1
fi

cat > "$sandbox/target-snapshot-harness.sh" <<'TARGETSNAP'
#!/usr/bin/env bash
set -Eeuo pipefail
source <(sed '/^main "\$@"/d' "${HELPER:?}")
trap - EXIT INT TERM HUP
PATH="$SANDBOX/mockbin:$PATH"; export PATH

# --- prepare_target_snapshots_only low-level plumbing -----------------------
is_block_device() { [[ "$1" == /dev/test-* ]]; }
canonical_block() { is_block_device "$1" && printf '%s\n' "$1"; }
top_disks_for() { printf '%s\n' /dev/test-disk; }
mapper_aliases_for_device() { return 0; }
need() { :; }
mountpoint() { return 1; }
mount() { printf 'mount %s\n' "$*" >> "$FAKE_COMMAND_LOG"; return 0; }
umount() { :; }
findmnt() { return 1; }
sweep_stale_target_mounts() { :; }
mktemp() { printf '%s\n' "$SANDBOX/session-dir"; }
sync() { :; }

lsblk() {
    case "$*" in
        *'-ndo FSTYPE'*) printf '%s\n' "${FAKE_FSTYPE:-btrfs}" ;;
        *) return 0 ;;
    esac
}

# The fixture lives under $SANDBOX/top; mount_snapshot_top is exercised
# behaviourally elsewhere, so this stub binds SNAPSHOT_TOP to the fixture.
mount_snapshot_top() {
    SNAPSHOT_TOP="$SANDBOX/top"
    mkdir -p "$SNAPSHOT_TOP"
    return 0
}

# F5 B2 (P5): the mounted-root prepare_target seam — the home plan/rollback
# verbs mount the ROOT for the config gate + the fstab cross-check (§1.5);
# the stub binds TARGET_ROOT to the fixture root subvolume and sets up the
# session like the real prepare does.
prepare_target() {
    TARGET_DISK=/dev/test-disk
    ROOT_CANONICAL=/dev/test-root
    ROOT_DEVICE=/dev/test-root
    TARGET_ROOT="$SANDBOX/top/@"
    TARGET_SUBVOL="@"
    SNAPSHOT_TOP="$SANDBOX/top"
    SESSION_DIR="$SANDBOX/session"
    SESSION_LOG="$SANDBOX/session/session.log"
    mkdir -p "$TARGET_ROOT" "$SNAPSHOT_TOP" "$SESSION_DIR"
    : > "$SESSION_LOG"
    return 0
}

# F5 B2 (P5): the fstab-name resolver seam (the real body resolves the
# device source through readlink/blkid — never against the contract host);
# the REAL config gate (a pure file read of the fixture config) and the REAL
# pin/fstab-subvol bodies (fixture-file reads) stay behavioral.
snapshot_home_name_from_fstab() {
    [[ -n "${FAKE_HOME_FSTAB:-}" ]] && printf '%s\n' "$FAKE_HOME_FSTAB"
    return "${FAKE_HOME_FSTAB_RC:-1}"
}

# F5 B2 (P5): the per-path subvolume-id seam (the real body reads the live
# btrfs, which the contract must never depend on).
btrfs_subvol_id() {
    case "${1:-}" in
        "$SANDBOX/top/@home/.snapshots/2/snapshot") printf '302\n' ;;
        "$SANDBOX/top/@home") printf '301\n' ;;
        "$SANDBOX/top/@") printf '256\n' ;;
        *) printf '200\n' ;;
    esac
    return 0
}

# F5 B2 (P5): the detach seam (the real body unmounts the recorded target
# mounts; the fixture tree is plain directories).
snapshot_unmount_target_keep_top() {
    TARGET_ROOT=""
    TARGET_DATA_MOUNTS=()
    return 0
}
# F5 B2 (P5): the concurrent-snapper gate seam (the real pgrep must never
# decide against the contract host's live processes).
pgrep() { return "${FAKE_SNAPPER_PROC_RC:-1}"; }

# --- snapshot rollback helpers (validated elsewhere) ------------------------
validate_snapshot_fstab_for_rollback() { return "${FAKE_FSTAB_RC:-0}"; }
validate_snapshot_crypttab_for_rollback() { return 0; }
snapshot_free_space_ok() { return "${FAKE_SPACE_RC:-0}"; }
snapshot_kernel_pair_audit() { return 0; }
snapshot_separate_subvolumes() { :; }
snapshot_mount_promoted_root_rw() { printf 'mount-promoted\n' >> "$FAKE_COMMAND_LOG"; return 0; }
snapshot_post_switch_reconcile() { return "${FAKE_RECONCILE_RC:-0}"; }
snapshot_restore_preserved_root() { return 1; }
prepare_mapper_compatibility_aliases() { :; }
read_target_os() { :; }

STATE_ROOT="$SANDBOX/state"
export FAKE_COMMAND_LOG="$SANDBOX/commands.log"
eval "${HARNESS_CODE:?missing HARNESS_CODE}"
TARGETSNAP
chmod +x "$sandbox/target-snapshot-harness.sh"

run_target_snapshot_harness() {
    SANDBOX="$sandbox" HELPER="$HELPER" HARNESS_CODE="$1" \
        bash --noprofile --norc "$sandbox/target-snapshot-harness.sh"
}

# Build a damaged target: the top-level @ root has no /etc/os-release, but the
# @.snapshots store holds an intact Linux root snapshot (os-release + fstab).
# A foreign @home/.snapshots store is present too: the damaged case cannot
# attribute any nested store to the (undetectable) root, so the recovery list
# fails OPEN and shows every store (the plan then resolves the root name from
# the selected snapshot's fstab — the round-143 damaged-recovery design).
build_damaged_target_fixture() {
    local top="$sandbox/top"
    rm -rf -- "$top"
    mkdir -p "$top/@/etc" "$top/@.snapshots/1/snapshot/etc" \
             "$top/@home/.snapshots/7/snapshot/etc"
    # The damaged @ root: an /etc exists but os-release was deleted.
    : > "$top/@/etc/fstab"
    printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$top/@.snapshots/1/snapshot/etc/os-release"
    printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$top/@.snapshots/1/snapshot/etc/fstab"
    cat > "$top/@.snapshots/1/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>contract damaged-target snapshot</description>
</snapshot>
XML
    cat > "$top/@home/.snapshots/7/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>home store snapshot (foreign scope)</description>
</snapshot>
XML
    mkdir -p "$sandbox/session-dir/mount"
}

target_code='TARGET_DISK=/dev/test-disk
ROOT_DEVICE=/dev/test-root'

# 2e-3 (target): the home inspect resolves from the store path (the root is
# not mounted — the §1.5 semantics) and the A/B discriminates the same-id
# hazard on the target side.
rm -rf "$sandbox/top"
mkdir -p "$sandbox/top/@/etc" "$sandbox/top/@/.snapshots/1/snapshot/etc" \
         "$sandbox/top/@home/.snapshots/2/snapshot/etc"
printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$sandbox/top/@/etc/os-release"
printf '/dev/test-root / btrfs subvol=@ 0 1\n/dev/test-root /home btrfs subvol=@home 0 0\n' > "$sandbox/top/@/etc/fstab"
printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$sandbox/top/@/.snapshots/1/snapshot/etc/os-release"
printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$sandbox/top/@/.snapshots/1/snapshot/etc/fstab"
cat > "$sandbox/top/@/.snapshots/1/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>root store snapshot</description>
</snapshot>
XML
cat > "$sandbox/top/@home/.snapshots/2/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>home store snapshot (home scope)</description>
</snapshot>
XML
mkdir -p "$sandbox/session-dir/mount"
target_home_inspect="$(run_target_snapshot_harness "$target_code
run_snapshots inspect --scope home 2")"
grep -Fq 'Home snapshot: 2' <<<"$target_home_inspect" \
    || { echo 'FAIL: the target home inspect did not anchor on the home snapshot' >&2; printf '%s\n' "$target_home_inspect" >&2; exit 1; }
if grep -Fq 'Root validation:' <<<"$target_home_inspect"; then
    echo 'FAIL: the target home inspect emitted the ROOT validation verdict' >&2
    exit 1
fi
if target_root_inspect="$(run_target_snapshot_harness "$target_code
run_snapshots inspect 2" 2>&1)"; then
    echo 'FAIL: the target root inspect resolved the home row (same-id cross-store hazard)' >&2
    printf '%s\n' "$target_root_inspect" >&2
    exit 1
fi
grep -Fq 'was not found' <<<"$target_root_inspect" \
    || { echo 'FAIL: the target root inspect refusal is missing' >&2; printf '%s\n' "$target_root_inspect" >&2; exit 1; }

# 2e-5 (D9, target): the home capability probe on the mounted top level.
target_home_probe="$(run_target_snapshot_harness "$target_code
target_home_snapshot_rollback_unavailable_reason && printf 'AVAILABLE\n' || printf 'REASON %s\n' \"\$TARGET_HOME_SNAPSHOT_ROLLBACK_REASON\"")"
grep -Fq 'AVAILABLE' <<<"$target_home_probe" \
    || { echo 'FAIL: the target home probe did not report available' >&2; printf '%s\n' "$target_home_probe" >&2; exit 1; }
rm -rf "$sandbox/top/@home"
target_home_probe_none="$(run_target_snapshot_harness "$target_code
target_home_snapshot_rollback_unavailable_reason && printf 'AVAILABLE\n' || printf 'REASON %s\n' \"\$TARGET_HOME_SNAPSHOT_ROLLBACK_REASON\"")"
grep -Fq 'REASON reason:no-home-snapshot-store' <<<"$target_home_probe_none" \
    || { echo 'FAIL: the store-less target home probe reason is missing' >&2; printf '%s\n' "$target_home_probe_none" >&2; exit 1; }

# F5 B2 (P5): the target home probe's pin + §8-entry gates (the fstab read
# goes through the mounted top level — the live root subvolume's copy).
rm -rf "$sandbox/top"
mkdir -p "$sandbox/top/@/etc" "$sandbox/top/@home/.snapshots/2/snapshot"
printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$sandbox/top/@/etc/os-release"
printf '/dev/test-root / btrfs subvol=@ 0 1\n/dev/test-root /home btrfs subvol=@home,subvolid=301 0 0\n' > "$sandbox/top/@/etc/fstab"
target_home_probe_pinned="$(run_target_snapshot_harness "$target_code
target_home_snapshot_rollback_unavailable_reason && printf 'AVAILABLE\n' || printf 'REASON %s\n' \"\$TARGET_HOME_SNAPSHOT_ROLLBACK_REASON\"")"
grep -Fq 'REASON reason:home-subvolid-pinned' <<<"$target_home_probe_pinned" \
    || { echo 'FAIL: the pinned target home probe reason is missing' >&2; printf '%s\n' "$target_home_probe_pinned" >&2; exit 1; }
rm -rf "$sandbox/top"
mkdir -p "$sandbox/top/@/etc" "$sandbox/top/@home/.snapshots/2/snapshot"
printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$sandbox/top/@/etc/os-release"
printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$sandbox/top/@/etc/fstab"
target_home_probe_nofstab="$(run_target_snapshot_harness "$target_code
target_home_snapshot_rollback_unavailable_reason && printf 'AVAILABLE\n' || printf 'REASON %s\n' \"\$TARGET_HOME_SNAPSHOT_ROLLBACK_REASON\"")"
grep -Fq 'REASON reason:home-fstab-entry-missing' <<<"$target_home_probe_nofstab" \
    || { echo 'FAIL: the missing-/home-entry target home probe reason is missing' >&2; printf '%s\n' "$target_home_probe_nofstab" >&2; exit 1; }

# 2e-6 (target): the HOME plan/rollback verbs — the mounted-root full ladder
# (the REAL config gate + the fixture fstab), the plan shape, the decline,
# the preserve/promote/migrate/verify transaction with the HOME marker, the
# auto-restore on a failing verification and the pre-apply change evidence.
build_target_home_fixture() {
    rm -rf "$sandbox/top"
    mkdir -p "$sandbox/top/@/etc/snapper/configs" \
        "$sandbox/top/@home/.snapshots/2/snapshot/etc"
    printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$sandbox/top/@/etc/os-release"
    printf '/dev/test-root / btrfs subvol=@ 0 1\n/dev/test-root /home btrfs subvol=@home 0 0\n' > "$sandbox/top/@/etc/fstab"
    cat > "$sandbox/top/@/etc/snapper/configs/home" <<'CFG'
SUBVOLUME="/home"
FSTYPE="btrfs"
CFG
    cat > "$sandbox/top/@home/.snapshots/2/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>home store snapshot (home scope)</description>
</snapshot>
XML
    mkdir -p "$sandbox/session-dir/mount"
}

target_home_env="FAKE_HOME_FSTAB=@home"

# The plan (the real config gate + the fixture fstab bodies) + the A/B.
build_target_home_fixture
target_home_plan="$(run_target_snapshot_harness "$target_code
$target_home_env; run_snapshots plan --scope home 2")"
grep -Fq 'PLAN_OK=1' <<<"$target_home_plan" \
    || { echo 'FAIL: the target home plan did not pass' >&2; printf '%s\n' "$target_home_plan" >&2; exit 1; }
grep -Fq 'the boot stack and the root subvolume are NOT touched' <<<"$target_home_plan" \
    || { echo 'FAIL: the target home plan does not name the N/A boot-chain reconciliation' >&2; printf '%s\n' "$target_home_plan" >&2; exit 1; }
grep -Fq 'only the /home subvolume is swapped' <<<"$target_home_plan" \
    || { echo 'FAIL: the target home plan does not name the untouched root' >&2; printf '%s\n' "$target_home_plan" >&2; exit 1; }
if grep -Fq 'reboot is required' <<<"$target_home_plan"; then
    echo 'FAIL: the target home plan emitted the host-only reboot note' >&2
    exit 1
fi
# The real config gate fails closed (the fixture config removed).
build_target_home_fixture
rm -f -- "$sandbox/top/@/etc/snapper/configs/home"
target_home_plan_noconfig="$(run_target_snapshot_harness "$target_code
$target_home_env; run_snapshots plan --scope home 2" 2>&1 || true)"
grep -Fq 'reason:no-snapper-home-config' <<<"$target_home_plan_noconfig" \
    || { echo 'FAIL: the no-config target home plan did not name the honest reason' >&2; printf '%s\n' "$target_home_plan_noconfig" >&2; exit 1; }
# The A/B (round 5): flag-off routes the ROOT plan, which must never resolve
# the home row.
build_target_home_fixture
if target_root_plan="$(run_target_snapshot_harness "$target_code
run_snapshots plan 2" 2>&1)"; then
    echo 'FAIL: the flag-off target root plan resolved the home row (same-id cross-store hazard)' >&2
    printf '%s\n' "$target_root_plan" >&2
    exit 1
fi
grep -Fq 'was not found' <<<"$target_root_plan" \
    || { echo 'FAIL: the target root plan refusal is missing' >&2; printf '%s\n' "$target_root_plan" >&2; exit 1; }

# The transaction: the decline, then the success with the HOME marker + the
# moves + the pre-apply change evidence.
build_target_home_fixture
target_home_decline="$(run_target_snapshot_harness "$target_code
$target_home_env; confirm_home_snapshot_rollback() { return 1; }; run_snapshots rollback --scope home 2")"
grep -Fq 'HOME_ROLLBACK_RESULT=DECLINED' <<<"$target_home_decline" \
    || { echo 'FAIL: the target home rollback decline was not reported' >&2; printf '%s\n' "$target_home_decline" >&2; exit 1; }
if find "$sandbox/top" -maxdepth 1 -name '@home-rollback-*' | grep -q .; then
    echo 'FAIL: the target home rollback decline still moved the home subvolume' >&2
    exit 1
fi
build_target_home_fixture
target_home_rollback="$(run_target_snapshot_harness "$target_code
$target_home_env; run_snapshots rollback --scope home 2")"
grep -Fq 'HOME_ROLLBACK_RESULT=SUCCESS' <<<"$target_home_rollback" \
    || { echo 'FAIL: the target home rollback did not succeed' >&2; printf '%s\n' "$target_home_rollback" >&2; exit 1; }
if grep -Fq ' ROLLBACK_RESULT=SUCCESS' <<<"$target_home_rollback"; then
    echo 'FAIL: the target home rollback emitted the ROOT result marker' >&2
    exit 1
fi
grep -Fq 'Repair change status snapshot-rollback-home: changed' <<<"$target_home_rollback" \
    || { echo 'FAIL: the target home rollback lacks the pre-apply change evidence' >&2; printf '%s\n' "$target_home_rollback" >&2; exit 1; }
if grep -Fq 'Repair reboot required: home-rollback|' <<<"$target_home_rollback"; then
    echo 'FAIL: the target home rollback emitted the host-only reboot-required marker' >&2
    exit 1
fi
# The moves: the preserved undo + the promoted home + the migrated store.
if ! find "$sandbox/top" -maxdepth 1 -type d -name '@home-rollback-before-*' | grep -q .; then
    echo 'FAIL: the target home rollback did not preserve the home subvolume' >&2
    exit 1
fi
[[ -f "$sandbox/top/@home/.snapshots/2/info.xml" ]] \
    || { echo 'FAIL: the target home rollback did not migrate the store into the promoted home' >&2; exit 1; }
# The staged home source record (the home delete guard's key).
[[ "$(cat "$sandbox/state/staged-rollback-source._dev_test-root.home" 2>/dev/null || true)" == "2" ]] \
    || { echo 'FAIL: the target home rollback did not record the staged home source' >&2; exit 1; }

# The auto-restore A/B: a failing post-promote verification (ro=true) routes
# through the preserved-home restore — FAILED, the undo restored, the
# candidate tombstoned, never a SUCCESS.
build_target_home_fixture
target_home_failed="$(run_target_snapshot_harness "$target_code
$target_home_env; export FAKE_RO_PROP=ro=true; run_snapshots rollback --scope home 2" 2>&1 || true)"
if grep -Fq 'HOME_ROLLBACK_RESULT=SUCCESS' <<<"$target_home_failed"; then
    echo 'FAIL: the failing target home rollback reported SUCCESS' >&2
    printf '%s\n' "$target_home_failed" >&2
    exit 1
fi
grep -Fq 'Original /home restoration was attempted.' <<<"$target_home_failed" \
    || { echo 'FAIL: the failing target home rollback lacks the auto-restore evidence' >&2; printf '%s\n' "$target_home_failed" >&2; exit 1; }
[[ -f "$sandbox/top/@home/.snapshots/2/info.xml" ]] \
    || { echo 'FAIL: the auto-restore did not move the store back into the restored home' >&2; exit 1; }
if ! find "$sandbox/top" -maxdepth 1 -type d -name '@home-rollback-failed-*' | grep -q .; then
    echo 'FAIL: the auto-restore did not tombstone the failed candidate' >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# Y6 (the do-not-reboot leftover, the target home): the promote AND the
#     restore-back renames both fail -> the -new- home candidate still gets a
#     delete attempt + the named leftover when the delete cannot run (the mv
#     blocker is defined once in the harness setup above).
# ---------------------------------------------------------------------------
build_target_home_fixture
: > "$sandbox/commands.log"
if target_home_y6="$(run_target_snapshot_harness "$target_code
$target_home_env
$y6_mv_blocker
export FAKE_BTRFS_DELETE_RC=1
run_snapshots rollback --scope home 2" 2>&1)"; then
    echo 'FAIL: the do-not-reboot target home rollback reported success' >&2
    printf '%s\n' "$target_home_y6" >&2
    exit 1
fi
grep -Fq 'Do not reboot.' <<<"$target_home_y6" \
    || { echo 'FAIL: the target home do-not-reboot rollback lacks the do-not-reboot wording' >&2; printf '%s\n' "$target_home_y6" >&2; exit 1; }
grep -Fq 'btrfs subvolume delete '"$sandbox/top/@home-rollback-new-" "$sandbox/commands.log" \
    || { echo 'FAIL: the target home do-not-reboot branch made no candidate delete attempt' >&2; cat "$sandbox/commands.log" >&2; exit 1; }
grep -Fq 'msg:rollback-staging-leftover' <<<"$target_home_y6" \
    || { echo 'FAIL: the failed home candidate delete was not named as a staging leftover' >&2; printf '%s\n' "$target_home_y6" >&2; exit 1; }
if ! find "$sandbox/top" -maxdepth 1 -type d -name '@home-rollback-new-*' | grep -q .; then
    echo 'FAIL: the named leftover home candidate is missing from the target top level' >&2
    exit 1
fi

# 10a. list succeeds and reports the intact snapshot without the hard failure.
build_damaged_target_fixture
damaged_list="$(run_target_snapshot_harness "$target_code
run_snapshots list")"
grep -Fq $'SNAPSHOT\t1\t' <<<"$damaged_list" \
    || { echo 'FAIL: damaged-target snapshot list did not report snapshot 1' >&2; printf '%s\n' "$damaged_list" >&2; exit 1; }
# The damaged root name is undetectable, so the filter fails open: the
# foreign-store snapshot stays visible for the recovery selection.
# F5 P1 (D6): the fail-open rows are tagged from their store paths — the
# @home store is the home scope, the root store stays root.
grep -Fq $'SNAPSHOT\t7\t' <<<"$damaged_list" \
    || { echo 'FAIL: the damaged-target fail-open list dropped the foreign-store snapshot 7' >&2; printf '%s\n' "$damaged_list" >&2; exit 1; }
if ! awk -F'\t' '$1=="SNAPSHOT" && $2=="7" && $8=="aG9tZQ=="' <<<"$damaged_list" | grep -q .; then
    echo 'FAIL: the damaged-target fail-open list did not tag the @home store row with scope=home' >&2
    printf '%s\n' "$damaged_list" >&2
    exit 1
fi
if ! awk -F'\t' '$1=="SNAPSHOT" && $2=="1" && $NF=="cm9vdA=="' <<<"$damaged_list" | grep -q .; then
    echo 'FAIL: the damaged-target fail-open list did not tag the root store row with scope=root' >&2
    printf '%s\n' "$damaged_list" >&2
    exit 1
fi
if grep -Fq 'does not contain /etc/os-release' <<<"$damaged_list"; then
    echo 'FAIL: damaged-target snapshot list hit the /etc/os-release hard failure' >&2
    printf '%s\n' "$damaged_list" >&2
    exit 1
fi

# 10b. plan succeeds and emits PLAN_OK=1.
build_damaged_target_fixture
damaged_plan="$(run_target_snapshot_harness "$target_code
run_snapshots plan 1")"
grep -Fq 'PLAN_OK=1' <<<"$damaged_plan" \
    || { echo 'FAIL: damaged-target snapshot plan did not emit PLAN_OK=1' >&2; printf '%s\n' "$damaged_plan" >&2; exit 1; }
if grep -Fq 'does not contain /etc/os-release' <<<"$damaged_plan"; then
    echo 'FAIL: damaged-target snapshot plan hit the /etc/os-release hard failure' >&2
    exit 1
fi

# 10c. rollback succeeds and promotes the intact snapshot to @.
build_damaged_target_fixture
: > "$sandbox/commands.log"
damaged_rollback="$(run_target_snapshot_harness "$target_code
run_snapshots rollback 1")"
grep -Fq 'ROLLBACK_RESULT=SUCCESS' <<<"$damaged_rollback" \
    || { echo 'FAIL: damaged-target snapshot rollback did not succeed' >&2; printf '%s\n' "$damaged_rollback" >&2; exit 1; }
if grep -Fq 'does not contain /etc/os-release' <<<"$damaged_rollback"; then
    echo 'FAIL: damaged-target snapshot rollback hit the /etc/os-release hard failure' >&2
    exit 1
fi
[[ -f "$sandbox/top/@/etc/os-release" ]] \
    || { echo 'FAIL: the promoted @ was not populated from the intact snapshot' >&2; exit 1; }
backup_count="$(find "$sandbox/top" -mindepth 1 -maxdepth 1 -type d -name '@rollback-before-*' | wc -l)"
[[ "$backup_count" == 1 ]] \
    || { echo 'FAIL: the damaged @ was not preserved as one @rollback-before-* root' >&2; exit 1; }

# 10d. prepare_target_snapshots_only honours an optional quiet mode: quiet
#     suppresses ONLY the three safety-preamble msg_log lines, while the default
#     (run_snapshots) call keeps them.  The recovery probe runs it quiet so a
#     healthy Btrfs target's diagnostic emits the preamble exactly once (from
#     prepare_target ro) instead of twice.
quiet_probe="$(run_target_snapshot_harness "$target_code
prepare_target_snapshots_only quiet
printf 'QUIET_DONE\n'")"
grep -Fq 'QUIET_DONE' <<<"$quiet_probe" \
    || { echo 'FAIL: quiet prepare_target_snapshots_only did not complete' >&2; printf '%s\n' "$quiet_probe" >&2; exit 1; }
if grep -Fq 'msg:protected-host-check-pass' <<<"$quiet_probe"; then
    echo 'FAIL: prepare_target_snapshots_only quiet still emitted the safety preamble' >&2
    printf '%s\n' "$quiet_probe" >&2
    exit 1
fi
default_probe="$(run_target_snapshot_harness "$target_code
prepare_target_snapshots_only
printf 'DEFAULT_DONE\n'")"
grep -Fq 'DEFAULT_DONE' <<<"$default_probe" \
    || { echo 'FAIL: default prepare_target_snapshots_only did not complete' >&2; printf '%s\n' "$default_probe" >&2; exit 1; }
grep -Fq 'msg:protected-host-check-pass' <<<"$default_probe" \
    || { echo 'FAIL: prepare_target_snapshots_only default lost the safety preamble' >&2; printf '%s\n' "$default_probe" >&2; exit 1; }

# 10e. Round 147 (ITEM 3) + F5 P1: the ROOT-scope store filter on the target
#     list.  A healthy @ root with its nested @/.snapshots store lists that
#     store (scope=root) AND — F5 — the home-shaped @home/.snapshots store
#     (scope=home, the ladder step-1 store-path derivation: the target list
#     runs with the root unmounted).  A store that is neither (@opt/.snapshots)
#     stays skipped.
rm -rf "$sandbox/top"
mkdir -p "$sandbox/top/@/etc" "$sandbox/top/@/.snapshots/1/snapshot/etc" \
         "$sandbox/top/@home/.snapshots/2/snapshot/etc" \
         "$sandbox/top/@opt/.snapshots/3/snapshot/etc"
printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$sandbox/top/@/etc/os-release"
printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$sandbox/top/@/etc/fstab"
printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$sandbox/top/@/.snapshots/1/snapshot/etc/os-release"
printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$sandbox/top/@/.snapshots/1/snapshot/etc/fstab"
cat > "$sandbox/top/@/.snapshots/1/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>root store snapshot</description>
</snapshot>
XML
cat > "$sandbox/top/@home/.snapshots/2/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>home store snapshot (home scope)</description>
</snapshot>
XML
cat > "$sandbox/top/@opt/.snapshots/3/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>opt store snapshot (foreign scope)</description>
</snapshot>
XML
target_filtered="$(run_target_snapshot_harness "$target_code
run_snapshots list")"
grep -Fq $'SNAPSHOT\t1\t' <<<"$target_filtered" \
    || { echo 'FAIL: the target list dropped the root-store snapshot 1' >&2; printf '%s\n' "$target_filtered" >&2; exit 1; }
if ! awk -F'\t' '$1=="SNAPSHOT" && $2=="1" && $NF=="cm9vdA=="' <<<"$target_filtered" | grep -q .; then
    echo 'FAIL: the target list root row 1 lacks the scope=root tag' >&2
    printf '%s\n' "$target_filtered" >&2
    exit 1
fi
if ! awk -F'\t' '$1=="SNAPSHOT" && $2=="2" && $8=="aG9tZQ=="' <<<"$target_filtered" | grep -q .; then
    echo 'FAIL: the target list did not list the @home/.snapshots store with the scope=home tag' >&2
    printf '%s\n' "$target_filtered" >&2
    exit 1
fi
if grep -Fq $'SNAPSHOT\t3\t' <<<"$target_filtered"; then
    echo 'FAIL: the target list listed a @opt/.snapshots (residual foreign-store) snapshot' >&2
    printf '%s\n' "$target_filtered" >&2
    exit 1
fi
grep -Fq 'SNAPSHOT_HOME_INVENTORY_STATE=ok' <<<"$target_filtered" \
    || { echo 'FAIL: the target list did not report the ok home-store state' >&2; printf '%s\n' "$target_filtered" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 10f. Round 147 (ITEM 5b): the TARGET rollback migrates a nested
#     @/.snapshots child into the promoted root (the host-path behaviour
#     extended to the target path) — without it the promoted root carries an
#     empty shadow directory and the real store stays under the preserved
#     root.  The plan names the migration; a successful rollback leaves the
#     store under the promoted @.
# ---------------------------------------------------------------------------
rm -rf "$sandbox/top"
mkdir -p "$sandbox/top/@/etc" "$sandbox/top/@/.snapshots/1/snapshot/etc"
printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$sandbox/top/@/etc/os-release"
printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$sandbox/top/@/etc/fstab"
printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$sandbox/top/@/.snapshots/1/snapshot/etc/os-release"
printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$sandbox/top/@/.snapshots/1/snapshot/etc/fstab"
cat > "$sandbox/top/@/.snapshots/1/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>nested-store target snapshot</description>
</snapshot>
XML
nested_list_out="$(FAKE_SUBVOLUME_LIST=$'ID 258 gen 1 top level 5 path @/.snapshots' \
    run_target_snapshot_harness "$target_code
run_snapshots plan 1")"
grep -Fq 'Nested @/.snapshots child subvolume: will be migrated into the promoted @.' <<<"$nested_list_out" \
    || { echo 'FAIL: the target plan does not name the nested-child migration' >&2; printf '%s\n' "$nested_list_out" >&2; exit 1; }
migrated_rollback="$(FAKE_SUBVOLUME_LIST=$'ID 258 gen 1 top level 5 path @/.snapshots' \
    run_target_snapshot_harness "$target_code
run_snapshots rollback 1")"
grep -Fq 'ROLLBACK_RESULT=SUCCESS' <<<"$migrated_rollback" \
    || { echo 'FAIL: the nested-store target rollback did not succeed' >&2; printf '%s\n' "$migrated_rollback" >&2; exit 1; }
[[ -f "$sandbox/top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the nested @/.snapshots child was not migrated into the promoted @' >&2; exit 1; }
for leftover in "$sandbox/top"/@rollback-before-*; do
    [[ -e "$leftover" ]] || continue
    if [[ -d "$leftover/.snapshots" ]]; then
        echo 'FAIL: the real store stayed under the preserved root after migration' >&2
        exit 1
    fi
done

# ---------------------------------------------------------------------------
# 10g. Round 147 (ITEM 5b): a FAILED target rollback restores the preserved
#     root and moves the migrated nested child BACK into it.
# ---------------------------------------------------------------------------
rm -rf "$sandbox/top"
mkdir -p "$sandbox/top/@/etc" "$sandbox/top/@/.snapshots/1/snapshot/etc"
printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$sandbox/top/@/etc/os-release"
printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$sandbox/top/@/etc/fstab"
printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$sandbox/top/@/.snapshots/1/snapshot/etc/os-release"
printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$sandbox/top/@/.snapshots/1/snapshot/etc/fstab"
cat > "$sandbox/top/@/.snapshots/1/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>nested-store target snapshot</description>
</snapshot>
XML
if restored_out="$(FAKE_SUBVOLUME_LIST=$'ID 258 gen 1 top level 5 path @/.snapshots' \
    FAKE_RECONCILE_RC=1 run_target_snapshot_harness "$target_code
run_snapshots rollback 1" 2>&1)"; then
    echo 'FAIL: a failing reconcile must fail the nested-store target rollback' >&2
    exit 1
fi
[[ -f "$sandbox/top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the migrated nested child was not moved back into the restored @' >&2; printf '%s\n' "$restored_out" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 10i. Y6 (the do-not-reboot leftover, the target root): when BOTH the
#     promote and the restore-back renames fail, the -new- candidate still
#     gets a delete attempt and a NAMED leftover when the delete cannot run —
#     never a silent -new- survivor beside the do-not-reboot state.  The A/B:
#     the delete-success arm removes the candidate; the delete-failure arm
#     emits rollback-staging-leftover and the candidate survives on disk.
# ---------------------------------------------------------------------------
build_target_nested_fixture() {
    rm -rf "$sandbox/top"
    mkdir -p "$sandbox/top/@/etc" "$sandbox/top/@/.snapshots/1/snapshot/etc"
    printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$sandbox/top/@/etc/os-release"
    printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$sandbox/top/@/etc/fstab"
    printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$sandbox/top/@/.snapshots/1/snapshot/etc/os-release"
    printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$sandbox/top/@/.snapshots/1/snapshot/etc/fstab"
    cat > "$sandbox/top/@/.snapshots/1/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>nested-store target snapshot</description>
</snapshot>
XML
    mkdir -p "$sandbox/session-dir/mount"
}

# 10i-A: the delete succeeds — the candidate is removed, no leftover message.
build_target_nested_fixture
: > "$sandbox/commands.log"
if target_y6_a="$(run_target_snapshot_harness "$target_code
$y6_mv_blocker
run_snapshots rollback 1" 2>&1)"; then
    echo 'FAIL: the do-not-reboot target rollback reported success' >&2
    printf '%s\n' "$target_y6_a" >&2
    exit 1
fi
grep -Fq 'Do not reboot.' <<<"$target_y6_a" \
    || { echo 'FAIL: the target do-not-reboot rollback lacks the do-not-reboot wording' >&2; printf '%s\n' "$target_y6_a" >&2; exit 1; }
grep -Fq 'btrfs subvolume delete '"$sandbox/top/@rollback-new-" "$sandbox/commands.log" \
    || { echo 'FAIL: the target do-not-reboot branch made no candidate delete attempt' >&2; cat "$sandbox/commands.log" >&2; exit 1; }
if grep -Fq 'msg:rollback-staging-leftover' <<<"$target_y6_a"; then
    echo 'FAIL: a successful candidate delete still emitted the leftover message' >&2
    printf '%s\n' "$target_y6_a" >&2
    exit 1
fi
if find "$sandbox/top" -maxdepth 1 -type d -name '@rollback-new-*' | grep -q .; then
    echo 'FAIL: the deleted -new- candidate survived on the target top level' >&2
    exit 1
fi

# 10i-B: the delete cannot run — the leftover is named and the candidate
#        stays visible on disk (never a silent survivor).
build_target_nested_fixture
: > "$sandbox/commands.log"
if target_y6_b="$(run_target_snapshot_harness "$target_code
$y6_mv_blocker
export FAKE_BTRFS_DELETE_RC=1
run_snapshots rollback 1" 2>&1)"; then
    echo 'FAIL: the do-not-reboot target rollback (failed delete) reported success' >&2
    printf '%s\n' "$target_y6_b" >&2
    exit 1
fi
grep -Fq 'msg:rollback-staging-leftover' <<<"$target_y6_b" \
    || { echo 'FAIL: the failed candidate delete was not named as a staging leftover' >&2; printf '%s\n' "$target_y6_b" >&2; exit 1; }
if ! find "$sandbox/top" -maxdepth 1 -type d -name '@rollback-new-*' | grep -q .; then
    echo 'FAIL: the named leftover candidate is missing from the target top level' >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# 10h. E8-3 (the eighth-pass wall-vs-gate fix): the list verb's tool wall is
#     SCOPE-AWARE.  ONE host-tool-less session whose target root carries its
#     own btrfs is ADMITTED by the wall — the same resolution
#     mount_snapshot_top's A4 gate admits — and the list still enumerates
#     through the target's tool; only a session where NEITHER the recovery
#     host NOR the target has the tool refuses, with the truthful marker and
#     the both-scopes-named message (never the host-blamed refusal).
# ---------------------------------------------------------------------------
rm -rf "$sandbox/top" "$sandbox/e83-root"
mkdir -p "$sandbox/top/@.snapshots/1/snapshot/etc" "$sandbox/e83-root"
printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$sandbox/top/@.snapshots/1/snapshot/etc/os-release"
printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$sandbox/top/@.snapshots/1/snapshot/etc/fstab"
cat > "$sandbox/top/@.snapshots/1/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>wall fixture snapshot</description>
</snapshot>
XML
install_target_btrfs_stub "$sandbox/e83-root"
e83_out="$(run_target_snapshot_harness "$target_code
PATH=\"$sandbox/nobtrfs\"; export PATH;
TARGET_ROOT=\"$sandbox/e83-root\";
run_snapshots list")"
grep -Fq $'SNAPSHOT\t1\t' <<<"$e83_out" \
    || { echo 'FAIL: E8-3 — the wall refused a host-tool-less session whose target carries its own btrfs' >&2; printf '%s\n' "$e83_out" >&2; exit 1; }
if grep -Fq 'SNAPSHOT_INVENTORY_UNAVAILABLE_REASON' <<<"$e83_out"; then
    echo 'FAIL: E8-3 — the admitted session emitted the unavailable marker' >&2
    exit 1
fi
# The refusal shape: NEITHER scope has the tool -> the marker + the
# both-scopes message.
rm -f "$sandbox/e83-root/usr/sbin/btrfs"
if e83_refuse="$(run_target_snapshot_harness "$target_code
PATH=\"$sandbox/nobtrfs\"; export PATH;
TARGET_ROOT=\"$sandbox/e83-root\";
run_snapshots list" 2>&1)"; then
    echo 'FAIL: E8-3 — the wall admitted a session with no btrfs tool in either scope' >&2
    exit 1
fi
grep -Fq 'SNAPSHOT_INVENTORY_UNAVAILABLE_REASON=reason:missing-btrfs-progs' <<<"$e83_refuse" \
    || { echo 'FAIL: E8-3 — the both-scopes-tool-less refusal lacks the truthful marker' >&2; printf '%s\n' "$e83_refuse" >&2; exit 1; }
grep -Fq 'neither on the recovery host nor in the repair target' <<<"$e83_refuse" \
    || { echo 'FAIL: E8-3 — the refusal does not name both scopes' >&2; printf '%s\n' "$e83_refuse" >&2; exit 1; }
# The capability-row probes carry the SAME scope-aware gate (the shared
# snapshot_btrfs_tool_available): a host-tool-less session whose target
# carries the tool proceeds past the btrfs gate to the honest store fact —
# the ROOT probe names no-snapshot-store (never the host-blamed
# missing-btrfs-progs) — and the both-scopes-tool-less control keeps the
# missing-package reason.
rm -rf "$sandbox/top" "$sandbox/e83-root"
mkdir -p "$sandbox/top" "$sandbox/e83-root"
install_target_btrfs_stub "$sandbox/e83-root"
e83_probe="$(run_target_snapshot_harness "$target_code
PATH=\"$sandbox/nobtrfs\"; export PATH;
TARGET_ROOT=\"$sandbox/e83-root\";
SNAPSHOT_TOP=\"$sandbox/top\";
target_snapshot_rollback_unavailable_reason && printf 'AVAILABLE\n' || printf 'REASON %s\n' \"\$TARGET_SNAPSHOT_ROLLBACK_REASON\"")"
grep -Fq 'REASON reason:no-snapshot-store' <<<"$e83_probe" \
    || { echo 'FAIL: E8-3 — the ROOT capability probe is still host-gated (expected reason:no-snapshot-store)' >&2; printf '%s\n' "$e83_probe" >&2; exit 1; }
e83_probe_home="$(run_target_snapshot_harness "$target_code
PATH=\"$sandbox/nobtrfs\"; export PATH;
TARGET_ROOT=\"$sandbox/e83-root\";
SNAPSHOT_TOP=\"$sandbox/top\"; SNAPSHOT_ROOT_NAME=@;
target_home_snapshot_rollback_unavailable_reason && printf 'AVAILABLE\n' || printf 'REASON %s\n' \"\$TARGET_HOME_SNAPSHOT_ROLLBACK_REASON\"")"
grep -Fq 'REASON reason:no-snapper-home-config' <<<"$e83_probe_home" \
    || { echo 'FAIL: E8-3 — the HOME capability probe is still host-gated (expected reason:no-snapper-home-config)' >&2; printf '%s\n' "$e83_probe_home" >&2; exit 1; }
rm -f "$sandbox/e83-root/usr/sbin/btrfs"
e83_probe_ctl="$(run_target_snapshot_harness "$target_code
PATH=\"$sandbox/nobtrfs\"; export PATH;
TARGET_ROOT=\"$sandbox/e83-root\";
SNAPSHOT_TOP=\"$sandbox/top\";
target_snapshot_rollback_unavailable_reason && printf 'AVAILABLE\n' || printf 'REASON %s\n' \"\$TARGET_SNAPSHOT_ROLLBACK_REASON\"")"
grep -Fq 'REASON reason:missing-btrfs-progs' <<<"$e83_probe_ctl" \
    || { echo 'FAIL: E8-3 — the both-scopes-tool-less ROOT probe lost the missing-package reason' >&2; printf '%s\n' "$e83_probe_ctl" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 10i. E8-4 (the eighth-pass boundary): the TOP-policy inventory body's
#     THREE-way classification.  A host-tool-less session whose target btrfs
#     RESOLVES but cannot EXECUTE (exit 126, the foreign/non-executable
#     class) must never silently drop the sibling-store candidate: the home
#     ladder reports the named home-store-cannot-verify state, never the
#     false ok (the dropped candidate would hide the fstab-vs-store
#     contradiction).  The A/B control proves the discriminator is the
#     exec-failing tool alone: the same fixture with the executable target
#     tool reports the honest home-config-name-unknown contradiction.
# ---------------------------------------------------------------------------
rm -rf "$sandbox/top" "$sandbox/e84-root"
mkdir -p "$sandbox/e84-root/etc/snapper/configs" "$sandbox/e84-root/usr/sbin" \
         "$sandbox/top/@other-snapshots/3/snapshot"
printf 'SUBVOLUME="/home"\nFSTYPE="btrfs"\n' > "$sandbox/e84-root/etc/snapper/configs/home"
printf '#!/bin/sh\nexit 126\n' > "$sandbox/e84-root/usr/sbin/btrfs"
chmod +x "$sandbox/e84-root/usr/sbin/btrfs"
e84_code="$target_code
PATH=\"$sandbox/nobtrfs\"; export PATH;
TARGET_ROOT=\"$sandbox/e84-root\";
SNAPSHOT_TOP=\"$sandbox/top\"; SNAPSHOT_ROOT_NAME=@;
FAKE_HOME_FSTAB=@home; FAKE_HOME_FSTAB_RC=0;
snapshot_resolve_home_scope || true;
printf 'STATE=%s NAME=%s\n' \"\${SNAPSHOT_HOME_STATE:-none}\" \"\${SNAPSHOT_HOME_NAME:-}\""
e84_out="$(run_target_snapshot_harness "$e84_code")"
grep -Fq 'STATE=home-store-cannot-verify' <<<"$e84_out" \
    || { echo 'FAIL: E8-4 — the exec-failing target tool did not report the named cannot-verify state' >&2; printf '%s\n' "$e84_out" >&2; exit 1; }
grep -Fq 'STATE=home-store-cannot-verify NAME=' <<<"$e84_out" \
    || { echo 'FAIL: E8-4 — the cannot-verify state resolved a home name (the unprovable store must never name the home)' >&2; printf '%s\n' "$e84_out" >&2; exit 1; }
# Control: the executable target tool proves the sibling store -> the
# fstab-vs-store contradiction fires (home-config-name-unknown, never ok).
install_target_btrfs_stub "$sandbox/e84-root"
e84_ctl="$(run_target_snapshot_harness "$e84_code")"
grep -Fq 'STATE=home-config-name-unknown' <<<"$e84_ctl" \
    || { echo 'FAIL: E8-4 control — the executable tool did not report the contradiction' >&2; printf '%s\n' "$e84_ctl" >&2; exit 1; }
if grep -Fq 'STATE=ok' <<<"$e84_ctl"; then
    echo 'FAIL: E8-4 control — the ladder reported ok through the contradicting store name' >&2
    exit 1
fi
# The state-line rendering (the E8-4 minor): the cannot-verify state names
# itself, and the unresolved fallback prints the honest `unknown` — the
# host-blamed capability reason can never echo into the store-state line
# (the function takes no reason argument anymore).
e84_state="$(run_target_snapshot_harness "$target_code
TARGET_ROOT=\"$sandbox/e84-root\";
SNAPSHOT_HOME_STATE=home-store-cannot-verify;
snapshot_home_store_state")"
grep -Fqx 'reason:home-store-cannot-verify' <<<"$e84_state" \
    || { echo 'FAIL: E8-4 — the cannot-verify state did not name itself on the state line' >&2; printf '%s\n' "$e84_state" >&2; exit 1; }
e84_state_none="$(run_target_snapshot_harness "$target_code
TARGET_ROOT=\"$sandbox/e84-root\";
SNAPSHOT_HOME_STATE=none;
snapshot_home_store_state")"
grep -Fqx 'unknown' <<<"$e84_state_none" \
    || { echo 'FAIL: E8-4 — the unresolved fallback state line is not the honest unknown' >&2; printf '%s\n' "$e84_state_none" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 10j. E8-4 follow-up (the coordinator's routing): the inventory ROW proofs
#     are THREE-way too.  A host-tool-less session whose target btrfs
#     RESOLVES but cannot EXECUTE (exit 126) must never list a silently
#     empty inventory: the list verb fails with the named
#     snapshot-inventory-cannot-verify marker (the proven rows stay
#     emitted).  The A/B control proves the discriminator is the
#     exec-failing tool alone: the executable target tool lists the row
#     with no marker.
# ---------------------------------------------------------------------------
rm -rf "$sandbox/top" "$sandbox/e83-root"
mkdir -p "$sandbox/top/@.snapshots/1/snapshot/etc" "$sandbox/e83-root/usr/sbin"
printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$sandbox/top/@.snapshots/1/snapshot/etc/os-release"
printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$sandbox/top/@.snapshots/1/snapshot/etc/fstab"
cat > "$sandbox/top/@.snapshots/1/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>row-proof fixture snapshot</description>
</snapshot>
XML
printf '#!/bin/sh\nexit 126\n' > "$sandbox/e83-root/usr/sbin/btrfs"
chmod +x "$sandbox/e83-root/usr/sbin/btrfs"
if e83_rows_out="$(run_target_snapshot_harness "$target_code
PATH=\"$sandbox/nobtrfs\"; export PATH;
TARGET_ROOT=\"$sandbox/e83-root\";
run_snapshots list" 2>&1)"; then
    echo 'FAIL: E8-4-follow-up — the exec-failing row proofs did not fail the list verb (the silent-empty inventory)' >&2
    exit 1
fi
grep -Fq 'SNAPSHOT_INVENTORY_UNAVAILABLE_REASON=reason:snapshot-inventory-cannot-verify' <<<"$e83_rows_out" \
    || { echo 'FAIL: E8-4-follow-up — the exec-failing row proofs did not name the cannot-verify reason' >&2; printf '%s\n' "$e83_rows_out" >&2; exit 1; }
if grep -Fq $'SNAPSHOT\t1\t' <<<"$e83_rows_out"; then
    echo 'FAIL: E8-4-follow-up — an unproven row leaked into the inventory' >&2
    printf '%s\n' "$e83_rows_out" >&2
    exit 1
fi
# Control: the executable target tool proves the row -> the list succeeds
# with the row and no marker.
install_target_btrfs_stub "$sandbox/e83-root"
e83_rows_ctl="$(run_target_snapshot_harness "$target_code
PATH=\"$sandbox/nobtrfs\"; export PATH;
TARGET_ROOT=\"$sandbox/e83-root\";
run_snapshots list")"
grep -Fq $'SNAPSHOT\t1\t' <<<"$e83_rows_ctl" \
    || { echo 'FAIL: E8-4-follow-up control — the executable tool did not list the row' >&2; printf '%s\n' "$e83_rows_ctl" >&2; exit 1; }
if grep -Fq 'SNAPSHOT_INVENTORY_UNAVAILABLE_REASON' <<<"$e83_rows_ctl"; then
    echo 'FAIL: E8-4-follow-up control — the verified list emitted the unavailable marker' >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# 10k. Round 234 (the staging-poison gate gap — the user's TUXEDO-target
#     finding): a rollback-staging subvolume's nested `.snapshots` mountpoint
#     dir (every preserved-root copy carries the mountpoint) is a rollback
#     artifact, NEVER a home store.  The A shape reproduces the TUXEDO
#     target — @home + a home config + a MISSING home store + leftover
#     <name>-rollback-* subvolumes whose `.snapshots` dirs are the EMPTY
#     mountpoint artifacts — and the ladder must resolve ok/@home (the
#     store-missing auto-enable state the create offers), never the false
#     home-config-name-unknown.  The B control proves the discriminator:
#     the SAME staging dirs + a REAL store under a contradicting name still
#     fail closed (the agreement check survives the staging exclusion — the
#     round-176 contradiction contract).  The C shape (the adversarial
#     review's over-exclusion finding, the E8-4 never-silently-drop-a-store
#     contract): a REAL nested store riding a preserved home-rollback copy
#     (`@home-rollback-before-*/.snapshots/5/snapshot`) is NON-EMPTY, so it
#     stays a candidate and must fail closed — never the false ok/@home
#     that would auto-enable a SECOND store next to the surviving one.
# ---------------------------------------------------------------------------
rm -rf "$sandbox/top" "$sandbox/e84-root"
mkdir -p "$sandbox/e84-root/etc/snapper/configs" \
         "$sandbox/top/@home" \
         "$sandbox/top/@home-rollback-before-20261111-172438/.snapshots" \
         "$sandbox/top/@rollback-failed-20261107-131351/.snapshots"
printf 'SUBVOLUME="/home"\nFSTYPE="btrfs"\n' > "$sandbox/e84-root/etc/snapper/configs/home"
s234_code="$target_code
TARGET_ROOT=\"$sandbox/e84-root\";
SNAPSHOT_TOP=\"$sandbox/top\"; SNAPSHOT_ROOT_NAME=@;
FAKE_HOME_FSTAB=@home; FAKE_HOME_FSTAB_RC=0;
snapshot_resolve_home_scope || true;
printf 'STATE=%s NAME=%s\n' \"\${SNAPSHOT_HOME_STATE:-none}\" \"\${SNAPSHOT_HOME_NAME:-}\""
s234_a="$(run_target_snapshot_harness "$s234_code")"
grep -Fq 'STATE=ok NAME=@home' <<<"$s234_a" \
    || { echo 'FAIL: Round 234 A — the staging subvolumes still poison the ladder (expected ok/@home)' >&2; printf '%s\n' "$s234_a" >&2; exit 1; }
if grep -Fq 'home-config-name-unknown' <<<"$s234_a"; then
    echo 'FAIL: Round 234 A — the ladder reported the false home-config-name-unknown through the staging-only top level' >&2
    exit 1
fi
# B control: the same staging dirs + a REAL home store under a contradicting
# name — the agreement check must still fail closed (never ok).
mkdir -p "$sandbox/top/@homex/.snapshots/7/snapshot"
s234_b="$(run_target_snapshot_harness "$s234_code")"
grep -Fq 'STATE=home-config-name-unknown' <<<"$s234_b" \
    || { echo 'FAIL: Round 234 B — the real contradicting store stopped failing closed' >&2; printf '%s\n' "$s234_b" >&2; exit 1; }
if grep -Fq 'STATE=ok' <<<"$s234_b"; then
    echo 'FAIL: Round 234 B — the ladder resolved ok through the contradicting store name' >&2
    exit 1
fi
# C (the review's over-exclusion finding): remove the B store, then give the
# STAGING-named `.snapshots` real content — the preserved home-rollback's
# store (the E8-4 class).  A non-empty staging-named store is a REAL store:
# the ladder must fail closed with home-config-name-unknown, never the false
# ok/@home that silently drops it.
rm -rf "$sandbox/top/@homex"
mkdir -p "$sandbox/top/@home-rollback-before-20261111-172438/.snapshots/5/snapshot"
s234_c="$(run_target_snapshot_harness "$s234_code")"
grep -Fq 'STATE=home-config-name-unknown' <<<"$s234_c" \
    || { echo 'FAIL: Round 234 C — the real staging-named store was silently dropped (expected home-config-name-unknown)' >&2; printf '%s\n' "$s234_c" >&2; exit 1; }
if grep -Fq 'STATE=ok' <<<"$s234_c"; then
    echo 'FAIL: Round 234 C — the ladder resolved the false ok through the staging-named store' >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# 10k2. Round 235 (the create-vs-capability divergence — the user's TUXEDO
#     target): the candidate enumeration's root-name exclusion only worked
#     when a ROOT-name probe had already run.  The capability ladder inherits
#     SNAPSHOT_ROOT_NAME from the ROOT capability probe that runs first; the
#     create/delete verbs resolve the home scope BEFORE any root detection,
#     so the stock snapper SUBVOLUME="/" layout's @/.snapshots (the ROOT's
#     own nested store) was admitted as a home candidate and the agreement
#     check failed the false home-config-name-unknown instead of the
#     auto-enable store-missing state.  The ladder must derive the SAME
#     candidate set in BOTH orders: the A shape reproduces the TUXEDO target
#     (@ + @/.snapshots + @home + a home config + a MISSING home store +
#     leftover staging subvolumes) in CREATE order (no preset) and resolves
#     ok/@home — the pre-fix build yields home-config-name-unknown here, the
#     capability order (the A2 arm) being the control.  The staging dirs are
#     the EMPTY mountpoint artifacts (the round-234 discrimination: a
#     non-empty staging-named store is a REAL store and fails closed — see
#     the Round 234 C arm).  The B control proves
#     the discriminator survives: the root nested store + the staging dirs +
#     a REAL store under a contradicting name still fail closed.  The C
#     control drives the CREATE VERB on the genuinely unresolvable shape
#     (the config present, NO fstab name, no home-shaped store) — the verb
#     fails closed with the named reason, never an auto-enable.
# ---------------------------------------------------------------------------
rm -rf "$sandbox/top" "$sandbox/e85-root"
mkdir -p "$sandbox/e85-root/etc/snapper/configs" \
         "$sandbox/top/@/etc" \
         "$sandbox/top/@/.snapshots/1/snapshot" \
         "$sandbox/top/@home" \
         "$sandbox/top/@home-rollback-before-20261111-172438/.snapshots" \
         "$sandbox/top/@rollback-before-20261111-172438/.snapshots" \
         "$sandbox/top/@rollback-failed-20261107-131351/.snapshots"
printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$sandbox/top/@/etc/os-release"
printf 'SUBVOLUME="/home"\nFSTYPE="btrfs"\n' > "$sandbox/e85-root/etc/snapper/configs/home"
s235_code="$target_code
TARGET_ROOT=\"$sandbox/e85-root\";
SNAPSHOT_TOP=\"$sandbox/top\";
FAKE_HOME_FSTAB=@home; FAKE_HOME_FSTAB_RC=0;
snapshot_resolve_home_scope || true;
printf 'STATE=%s NAME=%s\n' \"\${SNAPSHOT_HOME_STATE:-none}\" \"\${SNAPSHOT_HOME_NAME:-}\""
# A: the CREATE order — no prior root probe, SNAPSHOT_ROOT_NAME empty.
s235_a="$(run_target_snapshot_harness "$s235_code")"
grep -Fq 'STATE=ok NAME=@home' <<<"$s235_a" \
    || { echo 'FAIL: Round 235 A — the create-order ladder diverges from the capability (expected ok/@home)' >&2; printf '%s\n' "$s235_a" >&2; exit 1; }
if grep -Fq 'home-config-name-unknown' <<<"$s235_a"; then
    echo 'FAIL: Round 235 A — the root nested store still poisons the create-order ladder (the false home-config-name-unknown)' >&2
    exit 1
fi
# A2: the CAPABILITY order (the root probe ran first) — the parity arm: the
# two orders must agree on the SAME state and name.
s235_a2="$(run_target_snapshot_harness "$s235_code
SNAPSHOT_ROOT_NAME=@; snapshot_resolve_home_scope || true;
printf 'STATE=%s NAME=%s\n' \"\${SNAPSHOT_HOME_STATE:-none}\" \"\${SNAPSHOT_HOME_NAME:-}\"")"
grep -Fq 'STATE=ok NAME=@home' <<<"$s235_a2" \
    || { echo 'FAIL: Round 235 A2 — the capability-order ladder regressed (expected ok/@home)' >&2; printf '%s\n' "$s235_a2" >&2; exit 1; }
# B: the contradicting-name control — the root nested store + the staging
# dirs + a REAL home store under a name the fstab contradicts must still
# fail closed in CREATE order (the detection must not swallow the
# contradiction by excluding everything).
mkdir -p "$sandbox/top/@homex/.snapshots/7/snapshot"
s235_b="$(run_target_snapshot_harness "$s235_code")"
grep -Fq 'STATE=home-config-name-unknown' <<<"$s235_b" \
    || { echo 'FAIL: Round 235 B — the real contradicting store stopped failing closed in create order' >&2; printf '%s\n' "$s235_b" >&2; exit 1; }
if grep -Fq 'STATE=ok' <<<"$s235_b"; then
    echo 'FAIL: Round 235 B — the create-order ladder resolved ok through the contradicting store name' >&2
    exit 1
fi
rm -rf "$sandbox/top/@homex"
# C: the genuinely unresolvable shape drives the CREATE VERB — the config
# exists but NO fstab name resolves and no home-shaped store exists; the
# verb must fail closed with the named reason (never an auto-enable).
s235_c="$(run_target_snapshot_harness "$target_code
prepare_target() {
    TARGET_DISK=/dev/test-disk
    ROOT_CANONICAL=/dev/test-root
    ROOT_DEVICE=/dev/test-root
    TARGET_ROOT=\"$sandbox/e85-root\"
    SESSION_DIR=\"$sandbox/session\"
    SESSION_LOG=\"$sandbox/session/session.log\"
    mkdir -p \"\$TARGET_ROOT\" \"\$SESSION_DIR\"
    : > \"\$SESSION_LOG\"
    return 0
}
FAKE_HOME_FSTAB_RC=1;
target_has_executable() { return 0; };
create_snapshot_target_home" 2>&1 || true)"
grep -Fq 'reason:no-home-snapshot-store' <<<"$s235_c" \
    || { echo 'FAIL: Round 235 C — the unresolvable create lacks the named reason' >&2; printf '%s\n' "$s235_c" >&2; exit 1; }
grep -Fq 'The home store could not be resolved; refusing home snapshot creation.' <<<"$s235_c" \
    || { echo 'FAIL: Round 235 C — the unresolvable create lacks the refusal line' >&2; printf '%s\n' "$s235_c" >&2; exit 1; }
if grep -Fq 'CONFIRM' <<<"$s235_c"; then
    echo 'FAIL: Round 235 C — the unresolvable create reached the CONFIRM' >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# 10k2-E. Round 235 (the auto-enable route, behavioral): on the user's exact
#     shape (the home config PRESENT, the store MISSING) the target create
#     verb must reach the ONE CONFIRM and provision the sibling store + the
#     fstab entry + the first snapshot — the root-enable parity.  The
#     staging dirs are the EMPTY mountpoint artifacts (the round-234
#     discrimination).  The decline arm proves the CONFIRM is the gate:
#     nothing is provisioned.
# ---------------------------------------------------------------------------
rm -rf "$sandbox/r235-full-root" "$sandbox/r235-top" "$sandbox/session" "$sandbox/commands.log"
mkdir -p "$sandbox/r235-full-root/etc/snapper/configs" \
         "$sandbox/r235-top/@/etc" \
         "$sandbox/r235-top/@/.snapshots/1/snapshot" \
         "$sandbox/r235-top/@home" \
         "$sandbox/r235-top/@home-rollback-before-20261111-172438/.snapshots" \
         "$sandbox/r235-top/@rollback-failed-20261107-131351/.snapshots"
printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$sandbox/r235-top/@/etc/os-release"
printf 'SUBVOLUME="/home"\nFSTYPE="btrfs"\n' > "$sandbox/r235-full-root/etc/snapper/configs/home"
printf '/dev/test-root / btrfs subvol=@ 0 0\n/dev/test-root /home btrfs subvol=@home 0 0\n' > "$sandbox/r235-full-root/etc/fstab"
s235_flow_pre="$target_code
prepare_target() {
    TARGET_DISK=/dev/test-disk
    ROOT_CANONICAL=/dev/test-root
    ROOT_DEVICE=/dev/test-root
    TARGET_ROOT=\"$sandbox/r235-full-root\"
    SNAPSHOT_TOP=\"$sandbox/r235-top\"
    SESSION_DIR=\"$sandbox/session\"
    SESSION_LOG=\"$sandbox/session/session.log\"
    mkdir -p \"\$TARGET_ROOT\" \"\$SNAPSHOT_TOP\" \"\$SESSION_DIR\"
    : > \"\$SESSION_LOG\"
    return 0
}
mount_snapshot_top() { SNAPSHOT_TOP=\"$sandbox/r235-top\"; return 0; }
target_has_executable() { return 0; }
snapshot_enable_missing_packages() { :; }
promote_target_rw() { :; }
mount_recorded() { :; }
scope_top_btrfs_subvolume_proven() { [[ -d \"\$1\" ]]; }
scope_btrfs_subvolume_mutate() {
    printf 'STORE-MUTATE %s %s\n' \"\$1\" \"\$2\" >> \"\$FAKE_COMMAND_LOG\"
    case \"\$1\" in create) mkdir -p \"\$2\" ;; esac
    return 0
}
run_chroot_snapper_isolated() {
    mkdir -p \"$sandbox/r235-top/@home-snapshots/1\"
    printf '<snapshot/>\n' > \"$sandbox/r235-top/@home-snapshots/1/info.xml\"
    return 0
}
FAKE_HOME_FSTAB=@home; FAKE_HOME_FSTAB_RC=0;"
s235_flow="$(run_target_snapshot_harness "$s235_flow_pre
confirm_home_snapshot_create() { printf 'CONFIRM-FIRED %s %s\n' \"\$1\" \"\$2\"; return 0; };
create_snapshot_target_home")"
grep -Fq 'SNAPSHOT_CREATE_RESULT_HOME=SUCCESS' <<<"$s235_flow" \
    || { echo 'FAIL: Round 235 E — the user-shape create did not complete (expected SUCCESS)' >&2; printf '%s\n' "$s235_flow" >&2; exit 1; }
grep -Fq 'CONFIRM-FIRED the missing home snapshot store (the Snapper home configuration already exists) @home-snapshots' <<<"$s235_flow" \
    || { echo 'FAIL: Round 235 E — the ONE CONFIRM did not name the store provisioning' >&2; printf '%s\n' "$s235_flow" >&2; exit 1; }
grep -Fq 'STORE-MUTATE create '"$sandbox"'/r235-top/@home-snapshots' "$sandbox/commands.log" \
    || { echo 'FAIL: Round 235 E — the sibling store was not created' >&2; cat "$sandbox/commands.log" >&2; exit 1; }
grep -Fq 'subvol=@home-snapshots' "$sandbox/r235-full-root/etc/fstab" \
    || { echo 'FAIL: Round 235 E — the fstab home-store entry did not land' >&2; cat "$sandbox/r235-full-root/etc/fstab" >&2; exit 1; }
[[ -d "$sandbox/r235-top/@home-snapshots" ]] \
    || { echo 'FAIL: Round 235 E — the sibling store directory is missing' >&2; exit 1; }
# The decline arm: the ONE CONFIRM declined provisions nothing.
: > "$sandbox/commands.log"
rm -rf "$sandbox/r235-top/@home-snapshots" "$sandbox/r235-full-root/home" "$sandbox/session"
printf '/dev/test-root / btrfs subvol=@ 0 0\n/dev/test-root /home btrfs subvol=@home 0 0\n' > "$sandbox/r235-full-root/etc/fstab"
s235_decline="$(run_target_snapshot_harness "$s235_flow_pre
confirm_home_snapshot_create() { printf 'CONFIRM-FIRED\n'; return 1; };
create_snapshot_target_home")"
grep -Fq 'SNAPSHOT_CREATE_RESULT_HOME=DECLINED' <<<"$s235_decline" \
    || { echo 'FAIL: Round 235 E decline — the declined create did not report DECLINED' >&2; printf '%s\n' "$s235_decline" >&2; exit 1; }
[[ ! -e "$sandbox/r235-top/@home-snapshots" ]] \
    || { echo 'FAIL: Round 235 E decline — the store was provisioned behind a decline' >&2; exit 1; }
grep -Fq 'subvol=@home-snapshots' "$sandbox/r235-full-root/etc/fstab" \
    && { echo 'FAIL: Round 235 E decline — the fstab entry landed behind a decline' >&2; exit 1; }
if grep -Fq 'STORE-MUTATE' "$sandbox/commands.log"; then
    echo 'FAIL: Round 235 E decline — a mutation ran behind the decline' >&2
    exit 1
fi
rm -rf "$sandbox/r235-full-root" "$sandbox/r235-top" "$sandbox/session"

# ---------------------------------------------------------------------------
# 11. Damaged-target reduced recovery report.  run_target_diagnostic must
#     detect the damaged-but-recoverable Btrfs target (no /etc/os-release
#     anywhere in the top-level tree, but an intact @.snapshots store) and emit
#     a reduced report the GUI caches as `Snapshot rollback: available` instead
#     of the /etc/os-release hard refusal.  A HEALTHY Btrfs target must NOT take
#     the recovery path: it still runs the normal prepare_target ro flow.
# ---------------------------------------------------------------------------

# Healthy fixture: the top-level @ root still carries /etc/os-release, so
# find_btrfs_root resolves the installed root and prepare_target ro handles it.
build_healthy_target_fixture() {
    local top="$sandbox/top"
    rm -rf -- "$top"
    mkdir -p "$top/@/etc" "$top/@.snapshots/1/snapshot/etc"
    printf 'ID=test\nPRETTY_NAME="Healthy Contract Test"\n' > "$top/@/etc/os-release"
    : > "$top/@/etc/fstab"
    printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$top/@.snapshots/1/snapshot/etc/fstab"
    mkdir -p "$sandbox/session-dir/mount"
}

# 11a. Damaged target: the REAL run_target_diagnostic report emits the reduced
#      recovery report (Snapshot rollback: available + the damaged message),
#      never the /etc/os-release hard refusal, and exits 0.
build_damaged_target_fixture
damaged_diag="$(run_target_snapshot_harness "$target_code
run_target_diagnostic report")"
grep -Fqx 'Snapshot rollback: available' <<<"$damaged_diag" \
    || { echo 'FAIL: damaged-target diagnostic did not emit Snapshot rollback: available' >&2; printf '%s\n' "$damaged_diag" >&2; exit 1; }
grep -Fq 'Snapshot rollback evidence: ' <<<"$damaged_diag" \
    || { echo 'FAIL: damaged-target recovery report is missing Snapshot rollback evidence' >&2; printf '%s\n' "$damaged_diag" >&2; exit 1; }
grep -Fqx 'Repair capability probes (read-only, selected target):' <<<"$damaged_diag" \
    || { echo 'FAIL: damaged-target recovery report is missing the capability-preamble header' >&2; printf '%s\n' "$damaged_diag" >&2; exit 1; }
grep -Fqx 'Diagnostic: report' <<<"$damaged_diag" \
    || { echo 'FAIL: damaged-target recovery report is missing the Diagnostic: report frame' >&2; printf '%s\n' "$damaged_diag" >&2; exit 1; }
grep -Fq 'msg:root-damaged-snapshot-rollback' <<<"$damaged_diag" \
    || { echo 'FAIL: damaged-target diagnostic did not emit the damaged-target message' >&2; printf '%s\n' "$damaged_diag" >&2; exit 1; }
if grep -Fq 'does not contain /etc/os-release' <<<"$damaged_diag"; then
    echo 'FAIL: damaged-target diagnostic hit the /etc/os-release hard refusal' >&2
    printf '%s\n' "$damaged_diag" >&2
    exit 1
fi

# 11b. Healthy target: run_target_diagnostic must NOT take the recovery path.
#      The normal prepare_target ro flow is reached (proven by the stub markers)
#      and the reduced recovery report is never emitted.
build_healthy_target_fixture
healthy_diag="$(run_target_snapshot_harness "$target_code
prepare_target() { printf 'PREPARE_TARGET_RO_REACHED\n'; return 0; }
mount_target_boot_entry() { return 0; }
diagnostic_repair_capabilities() {
    echo 'Repair capability probes (read-only, selected target):'
    echo 'Repair tool validate: available'
}
run_one_target_diagnostic() { echo 'Diagnostic: stub-section'; }
run_target_diagnostic report")"
grep -Fqx 'PREPARE_TARGET_RO_REACHED' <<<"$healthy_diag" \
    || { echo 'FAIL: healthy-target diagnostic did not reach prepare_target ro' >&2; printf '%s\n' "$healthy_diag" >&2; exit 1; }
grep -Fqx 'Repair tool validate: available' <<<"$healthy_diag" \
    || { echo 'FAIL: healthy-target diagnostic did not emit the normal capability preamble' >&2; printf '%s\n' "$healthy_diag" >&2; exit 1; }
grep -Fqx 'Diagnostic: stub-section' <<<"$healthy_diag" \
    || { echo 'FAIL: healthy-target diagnostic did not run the diagnostic sections' >&2; printf '%s\n' "$healthy_diag" >&2; exit 1; }
if grep -Fq 'msg:root-damaged-snapshot-rollback' <<<"$healthy_diag"; then
    echo 'FAIL: healthy-target diagnostic took the damaged recovery path' >&2
    printf '%s\n' "$healthy_diag" >&2
    exit 1
fi
if grep -Fq 'Damaged target snapshot recovery' <<<"$healthy_diag"; then
    echo 'FAIL: healthy-target diagnostic emitted the reduced recovery report' >&2
    printf '%s\n' "$healthy_diag" >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# 12. Regression: target snapshot rollback re-profiles the promoted root's
#     backends.  snapshot_mount_promoted_root_rw must re-detect the initramfs
#     backend against the rolled-back @ (the running-host path already does)
#     BEFORE snapshot_post_switch_reconcile dispatches adaptive_initramfs_repair.
#     A stale/empty TARGET_INITRAMFS_BACKEND otherwise reaches the guarded
#     initramfs repair and fails closed with "unknown has no guarded repair
#     implementation", which in turn drives the recovery path into a damaged
#     preserved @.  This drives the REAL snapshot_mount_promoted_root_rw (mount
#     plumbing is stubbed; the backend probes, read_target_os and the fstab
#     subvolume walk run for real) against a valid Debian-family @ fixture and
#     asserts the backend globals are re-detected, never left at their stale
#     pre-rollback values.
# ---------------------------------------------------------------------------
# Static wiring: the call must exist inside the real mount function.
promoted_body="$(sed -n '/^snapshot_mount_promoted_root_rw()/,/^}/p' "$HELPER")"
grep -Eq '^[[:space:]]*profile_target_backends([[:space:]]|$)' <<<"$promoted_body" \
    || { echo 'FAIL: snapshot_mount_promoted_root_rw does not call profile_target_backends' >&2; exit 1; }

# Build a valid Debian-family @ snapshot root: os-release identifies Debian,
# the dpkg database records initramfs-tools, and the update-initramfs/
# mkinitramfs executables plus /etc/apt and /boot/grub evidence are present so
# every backend probe can resolve the native profile.
build_debian_snapshot_fixture() {
    local root="$sandbox/debian-snapshot-root"
    rm -rf -- "$root"
    mkdir -p "$root/etc" "$root/etc/apt" "$root/usr/sbin" "$root/usr/bin" \
        "$root/var/lib/dpkg" "$root/boot/grub" "$root/usr/share/initramfs-tools"
    printf 'ID=debian\nID_LIKE=debian\nPRETTY_NAME="Debian Contract Test"\n' > "$root/etc/os-release"
    printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$root/etc/fstab"
    printf 'deb http://deb.example.invalid/ stable main\n' > "$root/etc/apt/sources.list"
    for tool in dpkg apt-get; do : > "$root/usr/bin/$tool"; chmod +x "$root/usr/bin/$tool"; done
    for tool in update-initramfs mkinitramfs grub-mkconfig; do : > "$root/usr/sbin/$tool"; chmod +x "$root/usr/sbin/$tool"; done
    : > "$root/boot/grub/grub.cfg"
    cat > "$root/var/lib/dpkg/status" <<'STATUS'
Package: base-files
Status: install ok installed
Version: 1

Package: initramfs-tools
Status: install ok installed
Version: 1

STATUS
}

cat > "$sandbox/promoted-root-harness.sh" <<'PROMOTED'
#!/usr/bin/env bash
set -Eeuo pipefail
source <(sed '/^main "$@"/d' "${HELPER:?}")
trap - EXIT INT TERM HUP

# Mount/topology plumbing is stubbed (no real device, mount, subvolume or
# chroot is touched).  read_target_os, profile_target_backends and
# mount_target_btrfs_subvolumes run for real against the @ fixture.
mount() { printf 'mount %s\n' "$*" >> "${FAKE_COMMAND_LOG:?}"; return 0; }
umount() { :; }
mountpoint() { return 1; }
findmnt() { return 1; }
lsblk() { [[ "$*" == *'-ndo FSTYPE'* ]] && printf 'btrfs\n'; return 0; }
mapper_aliases_for_device() { return 0; }
mount_special() { :; }
mount_target_boot_entry() { :; }

eval "${HARNESS_CODE:?missing HARNESS_CODE}"
PROMOTED
chmod +x "$sandbox/promoted-root-harness.sh"

run_promoted_root_harness() {
    HELPER="$HELPER" SANDBOX="$sandbox" FAKE_COMMAND_LOG="$sandbox/promoted-commands.log" \
        HARNESS_CODE="$1" bash --noprofile --norc "$sandbox/promoted-root-harness.sh"
}

build_debian_snapshot_fixture
: > "$sandbox/promoted-commands.log"
promoted_out="$(run_promoted_root_harness '
    ROOT_DEVICE=/dev/test-root
    ROOT_CANONICAL=/dev/test-root
    TARGET_DISK=/dev/test-disk
    MOUNT_BASE="$SANDBOX/debian-snapshot-root"
    SESSION_DIR="$SANDBOX/session"
    SESSION_LOG="$SANDBOX/session/session.log"
    mkdir -p "$SESSION_DIR"
    : > "$SESSION_LOG"
    # Round 143 (ITEM T1): the promoted-root mount uses the DETECTED root
    # subvolume name; this @-layout fixture pins SNAPSHOT_ROOT_NAME=@ (the
    # pre-rollback detection the rollback flow performs before mounting).
    SNAPSHOT_ROOT_NAME=@
    # Stale pre-rollback state: prepare_target_snapshots_only never profiles
    # backends, so these globals are empty/unknown when the rollback promotes
    # @.  The re-profile must overwrite them.  TARGET_DISTRO_FAMILY is left
    # unset (the real pre-rollback state) so profile_target_backends recomputes
    # it from the freshly read os-release.
    TARGET_INITRAMFS_BACKEND=unknown
    TARGET_BOOTLOADER_BACKEND=unknown
    TARGET_PACKAGE_MANAGER=unknown
    snapshot_mount_promoted_root_rw
    printf "TARGET_INITRAMFS_BACKEND=%s\n" "${TARGET_INITRAMFS_BACKEND:-EMPTY}"
    printf "TARGET_BOOTLOADER_BACKEND=%s\n" "${TARGET_BOOTLOADER_BACKEND:-EMPTY}"
    printf "TARGET_PACKAGE_MANAGER=%s\n" "${TARGET_PACKAGE_MANAGER:-EMPTY}"
    printf "TARGET_DISTRO_FAMILY=%s\n" "${TARGET_DISTRO_FAMILY:-EMPTY}"
    printf "PROMOTED_ROOT_PROBE_DONE\n"
' 2>&1)"

grep -Fqx 'TARGET_INITRAMFS_BACKEND=initramfs-tools' <<<"$promoted_out" \
    || { echo 'FAIL: promoted-root probe did not re-detect initramfs-tools' >&2; printf '%s\n' "$promoted_out" >&2; exit 1; }
grep -Fqx 'TARGET_BOOTLOADER_BACKEND=grub' <<<"$promoted_out" \
    || { echo 'FAIL: promoted-root probe did not re-detect grub' >&2; printf '%s\n' "$promoted_out" >&2; exit 1; }
grep -Fqx 'TARGET_PACKAGE_MANAGER=apt/dpkg' <<<"$promoted_out" \
    || { echo 'FAIL: promoted-root probe did not re-detect apt/dpkg' >&2; printf '%s\n' "$promoted_out" >&2; exit 1; }
grep -Fqx 'TARGET_DISTRO_FAMILY=debian' <<<"$promoted_out" \
    || { echo 'FAIL: promoted-root probe did not re-detect the Debian family' >&2; printf '%s\n' "$promoted_out" >&2; exit 1; }
grep -Fqx 'PROMOTED_ROOT_PROBE_DONE' <<<"$promoted_out" \
    || { echo 'FAIL: promoted-root probe did not complete' >&2; printf '%s\n' "$promoted_out" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 13. Regression: find_btrfs_root must never adopt a rollback-staging
#     subvolume (@rollback-new-*, @rollback-before-*, @rollback-failed-*) as
#     the installed root.  When the real @ is damaged (no /etc/os-release) but
#     a leftover top-level staging subvolume still carries one, the resolver
#     must return nothing so the damaged-target recovery report fires instead
#     of silently adopting the staging copy.  A healthy, non-rollback @ root
#     keeps the existing adoption behaviour.
# ---------------------------------------------------------------------------
build_staging_fixture() {
    local top="$sandbox/top"
    rm -rf -- "$top"
    mkdir -p "$top/@/etc" \
        "$top/@rollback-failed-20261008-120000/etc" \
        "$top/@rollback-new-20261008-120001/etc" \
        "$top/@rollback-before-20261008-120002/etc"
    : > "$top/@/etc/fstab"
    printf 'ID=test\nPRETTY_NAME="Staging"\n' > "$top/@rollback-failed-20261008-120000/etc/os-release"
    printf 'ID=test\nPRETTY_NAME="Staging"\n' > "$top/@rollback-new-20261008-120001/etc/os-release"
    printf 'ID=test\nPRETTY_NAME="Staging"\n' > "$top/@rollback-before-20261008-120002/etc/os-release"
}

# 13a. A damaged @ plus leftover staging subvolumes resolves to nothing.
build_staging_fixture
staging_root="$(run_target_snapshot_harness "$target_code
find_btrfs_root '$sandbox/top' || true
printf 'FBR_STAGING_DONE\n'")"
[[ "$staging_root" == "FBR_STAGING_DONE" ]] \
    || { echo 'FAIL: find_btrfs_root adopted a @rollback-* staging subvolume as the root' >&2; printf '%s\n' "$staging_root" >&2; exit 1; }

# 13b. A healthy non-rollback @ root is still adopted (existing behaviour).
build_healthy_target_fixture
healthy_root="$(run_target_snapshot_harness "$target_code
find_btrfs_root '$sandbox/top' || true
printf 'FBR_HEALTHY_DONE\n'")"
grep -Fq "$sandbox/top/@" <<<"$healthy_root" \
    || { echo 'FAIL: find_btrfs_root no longer adopts a healthy top-level @ root' >&2; printf '%s\n' "$healthy_root" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 14. Regression: the TUXEDO UKI vendor builder's LUKS detection is host-tainted
#     inside the target chroot (the host-bound /proc names the recovery host's
#     mapper and the filtered private /dev lacks it), so a rollback whose
#     promoted root is LUKS-backed could rebuild TUX.EFI without rd.luks.uuid.
#     The helper must resolve the target LUKS UUID and hand it to a
#     request-scoped findmnt guard: run_tuxedo_uki_builder exports HOST_LUKS_UUID
#     and the generated guard redirects only the LUKS-detection probe
#     `findmnt -n -o SOURCE /` to the target's unlocked mapper, leaving every
#     other findmnt invocation untouched.
# ---------------------------------------------------------------------------
mkdir -p "$sandbox/uki-root/usr/bin" "$sandbox/uki-root/usr/local/libexec"
printf '#!/bin/sh\necho REAL-FINDMNT\n' > "$sandbox/uki-root/usr/bin/findmnt"
chmod +x "$sandbox/uki-root/usr/bin/findmnt"

cat > "$sandbox/uki-builder-harness.sh" <<'UKIHARNESS'
#!/usr/bin/env bash
set -euo pipefail
source <(sed '/^main "$@"/d' "${HELPER:?}")
trap - EXIT INT TERM HUP

# Mount/topology and transcript mocks: run_tuxedo_uki_builder is exercised
# down to the (mocked) chroot boundary.  No real mount, chroot or write runs.
reassert_target_write_safety() { :; }
esp_writable_preflight() { :; }
display_locale_env() { :; }
msg_log() { :; }
log() { :; }
fail() { echo "FAIL-CALLED: $*" >&2; exit 99; }
realpath_existing() { printf '%s\n' "${@: -1}"; }
realpath() { printf '%s\n' "${@: -1}"; }
path_within() { return 0; }
repair_log_filter() { cat; }
run_selected_chroot() {
    # Capture the builder env and copy the generated guard for later checks.
    { printf 'ARGS\n'; printf '<%s>\n' "$@"; } > "$CAPTURE_ARGS"
    local w
    for w in "$TARGET_ROOT"/usr/local/libexec/boot-bitch-efi-guard.*/findmnt; do
        [[ -f "$w" ]] && cp -- "$w" "$CAPTURE_WRAPPER"
    done
    return 0
}

RUNNING_HOST_MODE=0
TARGET_ROOT="$SANDBOX/uki-root"
SESSION_DIR="$SANDBOX/session.uki"
mkdir -p "$SESSION_DIR"
SESSION_LOG="$SANDBOX/uki-session.log"
: > "$SESSION_LOG"
TUXEDO_UKI_ROOT_UUID="11111111-2222-3333-4444-555555555555"
TUXEDO_UKI_LUKS_UUID="66666666-7777-8888-9999-aaaaaaaaaaaa"

eval "${HARNESS_CODE:?missing HARNESS_CODE}"
UKIHARNESS
chmod +x "$sandbox/uki-builder-harness.sh"

run_uki_harness() {
    HELPER="$HELPER" SANDBOX="$sandbox" \
        CAPTURE_ARGS="$sandbox/uki-capture-args" CAPTURE_WRAPPER="$sandbox/uki-capture-wrapper" \
        HARNESS_CODE="$1" bash --noprofile --norc "$sandbox/uki-builder-harness.sh"
}

rm -f "$sandbox/uki-capture-args" "$sandbox/uki-capture-wrapper"
uki_out="$(run_uki_harness 'run_tuxedo_uki_builder "Rebuild TUXEDO UKI for 7.1.13.1-tuxedo-amd64" /usr/sbin/create_boot_uki_base.sh 7.1.13.1-tuxedo-amd64')"
[[ -z "$uki_out" ]] \
    || { echo 'FAIL: UKI builder harness produced unexpected output' >&2; printf '%s\n' "$uki_out" >&2; exit 1; }

# 14a. The chroot environment must carry both the root and LUKS UUIDs.
grep -Fq '<HOST_ROOT_UUID=11111111-2222-3333-4444-555555555555>' "$sandbox/uki-capture-args" \
    || { echo 'FAIL: UKI builder did not export HOST_ROOT_UUID' >&2; cat "$sandbox/uki-capture-args" >&2; exit 1; }
grep -Fq '<HOST_LUKS_UUID=66666666-7777-8888-9999-aaaaaaaaaaaa>' "$sandbox/uki-capture-args" \
    || { echo 'FAIL: UKI builder did not export HOST_LUKS_UUID' >&2; cat "$sandbox/uki-capture-args" >&2; exit 1; }

# 14b. The request-scoped findmnt guard must have been generated.
[[ -s "$sandbox/uki-capture-wrapper" ]] \
    || { echo 'FAIL: UKI builder did not generate the findmnt guard' >&2; exit 1; }
chmod +x "$sandbox/uki-capture-wrapper"

# 14c. The LUKS-detection probe is redirected to the target's unlocked mapper.
redirect="$(HOST_LUKS_UUID=66666666-7777-8888-9999-aaaaaaaaaaaa "$sandbox/uki-capture-wrapper" -n -o SOURCE /)"
[[ "$redirect" == "/dev/mapper/luks-66666666-7777-8888-9999-aaaaaaaaaaaa" ]] \
    || { echo 'FAIL: findmnt guard did not redirect the LUKS probe to the target mapper' >&2; printf '%s\n' "$redirect" >&2; exit 1; }

# 14d. Every other findmnt invocation passes through without the redirect.
passthrough="$(HOST_LUKS_UUID=66666666-7777-8888-9999-aaaaaaaaaaaa "$sandbox/uki-capture-wrapper" -n -o FSTYPE / 2>&1 || true)"
[[ "$passthrough" != *228aa9a3* ]] \
    || { echo 'FAIL: findmnt guard redirected a non-LUKS findmnt invocation' >&2; printf '%s\n' "$passthrough" >&2; exit 1; }

# 14e. No target LUKS identity means no redirect (the guard falls through).
nogate="$( "$sandbox/uki-capture-wrapper" -n -o SOURCE / 2>&1 || true)"
[[ "$nogate" != *228aa9a3* ]] \
    || { echo 'FAIL: findmnt guard redirected with no target LUKS UUID' >&2; printf '%s\n' "$nogate" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 15. Regression: stale-UKI direct build fallback.  When the vendor builder
#     no-ops (leaves TUX.EFI embedding an older kernel), rebuild_tuxedo_uki must
#     rebuild the UKI directly with ukify under the request-scoped EFI guard
#     (reusing the stale image's already-correct cmdline) and re-verify the
#     embedded kernel instead of failing.  The vendor command is stubbed as a
#     no-op; the objcopy section reads and the ukify-equivalent chroot
#     invocation exercise the real direct-build path with only the tool
#     boundary stubbed.
# ---------------------------------------------------------------------------
mkdir -p "$sandbox/rebuild-uki-root/boot/efi/EFI/BOOT" \
         "$sandbox/rebuild-uki-root/usr/local/libexec" \
         "$sandbox/rebuild-uki-root/usr/bin"
printf 'FAKE-TUX-EFI\n' > "$sandbox/rebuild-uki-root/boot/efi/EFI/BOOT/TUX.EFI"
printf '#!/bin/sh\nexit 0\n' > "$sandbox/mockbin/objcopy"
chmod +x "$sandbox/mockbin/objcopy"

cat > "$sandbox/rebuild-uki-harness.sh" <<'REBUILDUKI'
#!/usr/bin/env bash
set -Eeuo pipefail
source <(sed '/^main "$@"/d' "${HELPER:?}")
trap - EXIT INT TERM HUP
PATH="$SANDBOX/mockbin:$PATH"; export PATH

# Tool boundary stubs: the vendor builder no-ops (leaves TUX.EFI stale); the
# ukify-equivalent run_selected_chroot captures its argv and simulates the
# freshly built image now embedding the newest kernel.
validate_tuxedo_uki_target() { :; }
esp_writable_preflight() { :; }
newest_tuxedo_kernel() { printf '%s\n' "$FAKE_NEWEST_KERNEL"; }
uefi_nvram_writable() { return 1; }
run_tuxedo_uki_builder() { :; }   # vendor no-op -> stale TUX.EFI remains
blkid() { printf '%s\n' "$FAKE_ROOT_UUID"; }
target_luks_uuid() { printf '%s\n' "$FAKE_LUKS_UUID"; }
reassert_target_write_safety() { :; }
display_locale_env() { :; }
repair_log_filter() { cat; }
realpath_existing() { printf '%s\n' "${@: -1}"; }
realpath() { printf '%s\n' "${@: -1}"; }
path_within() { return 0; }
log() { :; }
fail() { echo "FAIL-CALLED: $*" >&2; exit 99; }
msg_log() { printf 'MSGLOG:%s\n' "$*"; }
objcopy_dump_section() {
    local section="$1" name dest
    name="${section%%=*}"; dest="${section#*=}"
    case "$name" in
        .uname)   printf '%s\0' "$(cat "$SANDBOX/embedded-kernel")"  > "$dest" ;;
        .cmdline) printf '%s\0' "$(cat "$SANDBOX/embedded-cmdline")" > "$dest" ;;
    esac
    return 0
}
run_selected_chroot() {
    { printf 'ARGS\n'; printf '<%s>\n' "$@"; } > "$CAPTURE_UKIFY"
    printf '%s\n' "$FAKE_NEWEST_KERNEL" > "$SANDBOX/embedded-kernel"
    return 0
}

TARGET_ROOT="$SANDBOX/rebuild-uki-root"
ROOT_CANONICAL=/dev/test-root
RUNNING_HOST_MODE=0
EFI_ESP_SOURCE=""
SESSION_DIR="$SANDBOX/session.rebuild"
mkdir -p "$SESSION_DIR"
SESSION_LOG="$SANDBOX/rebuild-session.log"
: > "$SESSION_LOG"

eval "${HARNESS_CODE:?missing HARNESS_CODE}"
REBUILDUKI
chmod +x "$sandbox/rebuild-uki-harness.sh"

# The stale image embeds an older kernel and already carries the correct cmdline.
printf '7.2.7.1-tuxedo-amd64\n' > "$sandbox/embedded-kernel"
printf '%s\n' 'root=UUID=11111111-2222-3333-4444-555555555555 rd.luks.uuid=66666666-7777-8888-9999-aaaaaaaaaaaa rd.luks.name=66666666-7777-8888-9999-aaaaaaaaaaaa=luks-66666666-7777-8888-9999-aaaaaaaaaaaa subvol=@ rootflags=subvol=@' \
    > "$sandbox/embedded-cmdline"

rm -f "$sandbox/rebuild-uki-capture-args"
rebuild_out="$(HELPER="$HELPER" SANDBOX="$sandbox" \
    CAPTURE_UKIFY="$sandbox/rebuild-uki-capture-args" \
    FAKE_NEWEST_KERNEL=7.1.13.1-tuxedo-amd64 \
    FAKE_ROOT_UUID=11111111-2222-3333-4444-555555555555 \
    FAKE_LUKS_UUID=66666666-7777-8888-9999-aaaaaaaaaaaa \
    HARNESS_CODE='rebuild_tuxedo_uki' \
    bash --noprofile --norc "$sandbox/rebuild-uki-harness.sh")"

# 15a. The fallback must fire and the post-build check must pass (no fail).
if grep -Fq 'FAIL-CALLED' <<<"$rebuild_out"; then
    echo 'FAIL: stale-UKI rebuild_tuxedo_uki failed instead of falling back' >&2
    printf '%s\n' "$rebuild_out" >&2
    exit 1
fi
grep -Fq 'MSGLOG:uki-vendor-stale' <<<"$rebuild_out" \
    || { echo 'FAIL: stale-UKI fallback did not emit uki-vendor-stale' >&2; printf '%s\n' "$rebuild_out" >&2; exit 1; }

# 15b. The direct ukify-equivalent invocation must use the newest kernel and the
#      extracted (already-correct) cmdline.
[[ -s "$sandbox/rebuild-uki-capture-args" ]] \
    || { echo 'FAIL: direct ukify-equivalent path did not run' >&2; exit 1; }
grep -Fq '<--linux=/boot/vmlinuz-7.1.13.1-tuxedo-amd64>' "$sandbox/rebuild-uki-capture-args" \
    || { echo 'FAIL: direct ukify path used the wrong kernel' >&2; cat "$sandbox/rebuild-uki-capture-args" >&2; exit 1; }
grep -Fq -- '--cmdline=root=UUID=11111111-2222-3333-4444-555555555555 rd.luks.uuid=66666666-7777-8888-9999-aaaaaaaaaaaa rd.luks.name=66666666-7777-8888-9999-aaaaaaaaaaaa=luks-66666666-7777-8888-9999-aaaaaaaaaaaa subvol=@ rootflags=subvol=@' "$sandbox/rebuild-uki-capture-args" \
    || { echo 'FAIL: direct ukify path did not reuse the stale image correct cmdline' >&2; cat "$sandbox/rebuild-uki-capture-args" >&2; exit 1; }

# 15c. The post-build embedded-kernel check reports the newest kernel.
grep -Fq 'MSGLOG:uki-embedded-kernel 7.1.13.1-tuxedo-amd64' <<<"$rebuild_out" \
    || { echo 'FAIL: post-build embedded-kernel check did not report the newest kernel' >&2; printf '%s\n' "$rebuild_out" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 16. Regression: damaged preserved-root recovery must not hard-fail.  A
#     preserved @rollback-before-* root whose /etc/os-release is missing still
#     restores the @ name and default subvolume; the recovery reports the
#     damaged root, skips boot-stack reconciliation and returns 0 so the caller
#     reports the preserved root as restored.  A healthy preserved root still
#     reconciles.
# ---------------------------------------------------------------------------
cat > "$sandbox/preserved-root-harness.sh" <<'PRESERVED'
#!/usr/bin/env bash
set -Eeuo pipefail
source <(sed '/^main "$@"/d' "${HELPER:?}")
trap - EXIT INT TERM HUP

mount() { printf 'mount %s\n' "$*" >> "$FAKE_COMMAND_LOG"; return 0; }
umount() { :; }
mountpoint() { return 1; }
snapshot_unmount_target_keep_top() { printf 'unmount-keep-top\n' >> "$FAKE_COMMAND_LOG"; return 0; }
btrfs() {
    printf 'btrfs %s\n' "$*" >> "$FAKE_COMMAND_LOG"
    # Y1/Y2 extended: the restage ELSE-branch re-proof reads the Btrfs default
    # and the subvolume list through the resolved tool — emit a consistent
    # default at the canonical root name so the re-proof passes.
    if [[ "${1:-}" == subvolume && "${2:-}" == get-default ]]; then
        printf 'ID 200 gen 1 top level 5 path %s\n' "${SNAPSHOT_ROOT_NAME:-@}"
        return 0
    fi
    if [[ "${1:-}" == subvolume && "${2:-}" == list ]]; then
        # F15-R (the degraded-list seam): a pinned list path models the
        # DEGRADED enumeration — 126 (the cannot-verify class), never a
        # proven-empty rc 0.
        if [[ -n "${FAKE_BTRFS_LIST_DEGRADED_PATHS:-}" ]] \
            && grep -Fxq -- "${3:-}" <<<"$FAKE_BTRFS_LIST_DEGRADED_PATHS"; then
            return 126
        fi
        if [[ -n "${FAKE_BTRFS_SUBVOLUME_LIST:-}" ]]; then
            printf '%s\n' "$FAKE_BTRFS_SUBVOLUME_LIST"
        else
            printf 'ID 200 gen 1 top level 5 path %s\n' "${SNAPSHOT_ROOT_NAME:-@}"
        fi
        return 0
    fi
    # Round 147 (ITEM 5b): the restore path probes the migrated nested child
    # with `btrfs subvolume show <path>`; mirror the real tool's semantics
    # (missing path -> nonzero) so the move-back only runs when the child
    # actually exists in the fixture.
    if [[ "${2:-}" == show ]]; then
        # Y1/Y2 (the degraded-show seam): a pinned path models the DEGRADED
        # tool — exit 126 for an EXISTING subvolume (the three-way
        # cannot-verify class), never the proven-absent rc 1.
        if [[ -n "${FAKE_BTRFS_SHOW_DEGRADED_PATHS:-}" ]] \
            && grep -Fxq -- "${3:-}" <<<"$FAKE_BTRFS_SHOW_DEGRADED_PATHS"; then
            return 126
        fi
        [[ -d "${3:-}" ]] || return 1
    fi
    return 0
}
btrfs_subvol_id() { printf '200\n'; }
snapshot_mount_promoted_root_rw() { printf 'mount-promoted\n' >> "$FAKE_COMMAND_LOG"; return 0; }
snapshot_post_switch_reconcile() { printf 'reconcile\n' >> "$FAKE_COMMAND_LOG"; return 0; }
# F15 (the target home restore's post-verify seam): the real body reads the
# live /etc/fstab, which the contract must never depend on — the fixture pins
# the preserved home name.
snapshot_home_fstab_subvol() {
    [[ -n "${FAKE_HOME_FSTAB_SUBVOL:-}" ]] && printf '%s\n' "$FAKE_HOME_FSTAB_SUBVOL"
    return "${FAKE_HOME_FSTAB_SUBVOL_RC:-1}"
}
msg_log() { printf 'MSGLOG:%s\n' "$*"; }
log() { :; }

SESSION_LOG="$SANDBOX/session-preserved.log"
: > "$SESSION_LOG"

eval "${HARNESS_CODE:?missing HARNESS_CODE}"
PRESERVED
chmod +x "$sandbox/preserved-root-harness.sh"

run_preserved_root_harness() {
    HELPER="$HELPER" SANDBOX="$sandbox" \
        FAKE_COMMAND_LOG="$sandbox/preserved-commands.log" \
        HARNESS_CODE="$1" bash --noprofile --norc "$sandbox/preserved-root-harness.sh"
}

build_preserved_root_damaged_fixture() {
    local top="$sandbox/preserved-top"
    rm -rf -- "$top"
    mkdir -p "$top/@rollback-before-test/etc" "$top/@/etc"
    : > "$top/@rollback-before-test/etc/fstab"
    printf 'ID=test\nPRETTY_NAME="Failed Candidate"\n' > "$top/@/etc/os-release"
}
build_preserved_root_healthy_fixture() {
    local top="$sandbox/preserved-top"
    rm -rf -- "$top"
    mkdir -p "$top/@rollback-before-test/etc" "$top/@/etc"
    printf 'ID=test\nPRETTY_NAME="Preserved Root"\n' > "$top/@rollback-before-test/etc/os-release"
    : > "$top/@rollback-before-test/etc/fstab"
    printf 'ID=test\nPRETTY_NAME="Failed Candidate"\n' > "$top/@/etc/os-release"
}

# 16a. Damaged preserved root: return 0, emit the skipped-reconcile message, and
#      never mount/reconcile the promoted root.
build_preserved_root_damaged_fixture
: > "$sandbox/preserved-commands.log"
damaged_preserved="$(run_preserved_root_harness 'SNAPSHOT_ROOT_NAME=@
snapshot_restore_preserved_root "$SANDBOX/preserved-top" "@rollback-before-test" "@rollback-failed-test" "375"
printf "RESTORE_RC=%s\n" "$?"')"
grep -Fqx 'RESTORE_RC=0' <<<"$damaged_preserved" \
    || { echo 'FAIL: damaged preserved-root recovery did not return 0' >&2; printf '%s\n' "$damaged_preserved" >&2; exit 1; }
grep -Fq 'MSGLOG:rollback-preserved-root-damaged' <<<"$damaged_preserved" \
    || { echo 'FAIL: damaged preserved-root recovery did not emit the skipped-reconcile message' >&2; printf '%s\n' "$damaged_preserved" >&2; exit 1; }
if grep -Fq 'mount-promoted' "$sandbox/preserved-commands.log" || grep -Fq 'reconcile' "$sandbox/preserved-commands.log"; then
    echo 'FAIL: damaged preserved-root recovery still mounted/reconciled the promoted root' >&2
    cat "$sandbox/preserved-commands.log" >&2
    exit 1
fi
[[ -d "$sandbox/preserved-top/@/etc" && ! -f "$sandbox/preserved-top/@/etc/os-release" ]] \
    || { echo 'FAIL: damaged preserved root was not restored to @ (name restore)' >&2; exit 1; }
[[ -f "$sandbox/preserved-top/@rollback-failed-test/etc/os-release" ]] \
    || { echo 'FAIL: failed candidate was not moved out of @' >&2; exit 1; }

# 16b. Healthy preserved root: still proceeds to mount + reconcile and returns 0.
build_preserved_root_healthy_fixture
: > "$sandbox/preserved-commands.log"
healthy_preserved="$(run_preserved_root_harness 'SNAPSHOT_ROOT_NAME=@
snapshot_restore_preserved_root "$SANDBOX/preserved-top" "@rollback-before-test" "@rollback-failed-test" "375"
printf "RESTORE_RC=%s\n" "$?"')"
grep -Fqx 'RESTORE_RC=0' <<<"$healthy_preserved" \
    || { echo 'FAIL: healthy preserved-root recovery did not return 0' >&2; printf '%s\n' "$healthy_preserved" >&2; exit 1; }
grep -Fq 'mount-promoted' "$sandbox/preserved-commands.log" \
    || { echo 'FAIL: healthy preserved-root recovery did not mount the promoted root' >&2; exit 1; }
grep -Fq 'reconcile' "$sandbox/preserved-commands.log" \
    || { echo 'FAIL: healthy preserved-root recovery did not reconcile the boot stack' >&2; exit 1; }
if grep -Fq 'MSGLOG:rollback-preserved-root-damaged' <<<"$healthy_preserved"; then
    echo 'FAIL: healthy preserved-root recovery took the damaged skip path' >&2
    printf '%s\n' "$healthy_preserved" >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# 16c. Y1/Y2 (the nested-store three-way): a nested @/.snapshots store that
#     was migrated into the promoted root moves BACK into the preserved root
#     during the restore.  The A control: a working show proves the subvolume
#     and the pre-rename arm moves the store — the restored @ carries the
#     store, the -failed- tombstone does not.
# ---------------------------------------------------------------------------
build_preserved_root_nested_fixture() {
    local top="$sandbox/preserved-top"
    rm -rf -- "$top"
    mkdir -p "$top/@rollback-before-test/etc" "$top/@/etc" \
        "$top/@/.snapshots/1/snapshot"
    printf 'ID=test\nPRETTY_NAME="Preserved Root"\n' > "$top/@rollback-before-test/etc/os-release"
    : > "$top/@rollback-before-test/etc/fstab"
    printf 'ID=test\nPRETTY_NAME="Failed Candidate"\n' > "$top/@/etc/os-release"
    : > "$top/@/.snapshots/1/info.xml"
}

build_preserved_root_nested_fixture
: > "$sandbox/preserved-commands.log"
nested_restore="$(run_preserved_root_harness 'SNAPSHOT_ROOT_NAME=@
_restore_rc=0
snapshot_restore_preserved_root "$SANDBOX/preserved-top" "@rollback-before-test" "@rollback-failed-test" "375" || _restore_rc=$?
printf "RESTORE_RC=%s\n" "$_restore_rc"')"
grep -Fqx 'RESTORE_RC=0' <<<"$nested_restore" \
    || { echo 'FAIL: nested-store preserved-root restore did not return 0' >&2; printf '%s\n' "$nested_restore" >&2; exit 1; }
[[ -f "$sandbox/preserved-top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the nested store did not move back into the restored @' >&2; exit 1; }
[[ ! -e "$sandbox/preserved-top/@rollback-failed-test/.snapshots" ]] \
    || { echo 'FAIL: the nested store rode the -failed- tombstone after a successful restore' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 16d. Y1 (the degraded pre-rename show DEFERS, never skips): the pre-rename
#     show degrades (126) on the promoted @ store path, but the post-rename
#     re-resolved tool proves the store at the tombstone and completes the
#     move-back — RESTORE_RC=0 with the store restored, never a silent
#     stranding (the A/B: the degraded pin is ON here, OFF in 16c).
# ---------------------------------------------------------------------------
build_preserved_root_nested_fixture
: > "$sandbox/preserved-commands.log"
degraded_preserved="$(run_preserved_root_harness 'SNAPSHOT_ROOT_NAME=@
export FAKE_BTRFS_SHOW_DEGRADED_PATHS="$SANDBOX/preserved-top/@/.snapshots"
_restore_rc=0
snapshot_restore_preserved_root "$SANDBOX/preserved-top" "@rollback-before-test" "@rollback-failed-test" "375" || _restore_rc=$?
printf "RESTORE_RC=%s\n" "$_restore_rc"')"
grep -Fqx 'RESTORE_RC=0' <<<"$degraded_preserved" \
    || { echo 'FAIL: the degraded pre-rename show failed the restore instead of deferring' >&2; printf '%s\n' "$degraded_preserved" >&2; exit 1; }
grep -Fq 'btrfs subvolume show '"$sandbox/preserved-top/@rollback-failed-test/.snapshots" "$sandbox/preserved-commands.log" \
    || { echo 'FAIL: the degraded pre-rename show did not defer to the post-rename pass' >&2; cat "$sandbox/preserved-commands.log" >&2; exit 1; }
[[ -f "$sandbox/preserved-top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the deferred move-back did not restore the store into @' >&2; exit 1; }
[[ ! -e "$sandbox/preserved-top/@rollback-failed-test/.snapshots" ]] \
    || { echo 'FAIL: the deferred move-back left the store in the tombstone' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 16e. Y2 (the degraded show at BOTH sites FAILS CLOSED): with the tool
#     degrading on every store show the restore must NOT report restored —
#     RESTORE_RC=1, the named move-back failure and the store honestly
#     stranded in the tombstone (the old code reported RESTORE_RC=0 with the
#     store silently riding the tombstone).
# ---------------------------------------------------------------------------
build_preserved_root_nested_fixture
: > "$sandbox/preserved-commands.log"
both_degraded="$(run_preserved_root_harness 'SNAPSHOT_ROOT_NAME=@
export FAKE_BTRFS_SHOW_DEGRADED_PATHS="$SANDBOX/preserved-top/@/.snapshots
$SANDBOX/preserved-top/@rollback-failed-test/.snapshots"
_restore_rc=0
snapshot_restore_preserved_root "$SANDBOX/preserved-top" "@rollback-before-test" "@rollback-failed-test" "375" || _restore_rc=$?
printf "RESTORE_RC=%s\n" "$_restore_rc"')"
grep -Fqx 'RESTORE_RC=1' <<<"$both_degraded" \
    || { echo 'FAIL: the fully degraded restore reported success (RESTORE_RC=1 expected)' >&2; printf '%s\n' "$both_degraded" >&2; exit 1; }
grep -Fq 'MSGLOG:rollback-cannot-move-snapshots' <<<"$both_degraded" \
    || { echo 'FAIL: the fully degraded restore lacks the named move-back failure' >&2; printf '%s\n' "$both_degraded" >&2; exit 1; }
[[ -f "$sandbox/preserved-top/@rollback-failed-test/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the degraded-restore fixture did not keep the store stranded in the tombstone' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 16f. Y3 (the restage post-rename re-resolution): the restage renames the
#     restored root and the tombstone; the ENTRY tool capture is stale after
#     those moves and exec-fails (the stale path).  The post-rename
#     re-resolution (the E11-A discipline) picks up the working tool, moves
#     the store back and re-points the default — RESTAGE_RC=0 with the staged
#     root at the canonical name (the old code exec-failed the set-default
#     and reported RESTAGE_RC=1 although the staged root was back).
# ---------------------------------------------------------------------------
build_restage_fixture() {
    local top="$sandbox/preserved-top"
    rm -rf -- "$top"
    mkdir -p "$top/@rollback-failed-test/etc" "$top/@/etc" "$top/@/.snapshots/1/snapshot"
    printf 'ID=test\nPRETTY_NAME="Staged Root"\n' > "$top/@rollback-failed-test/etc/os-release"
    : > "$top/@rollback-failed-test/etc/fstab"
    printf 'ID=test\nPRETTY_NAME="Restored Root"\n' > "$top/@/etc/os-release"
    : > "$top/@/.snapshots/1/info.xml"
}

build_restage_fixture
rm -f "$sandbox/restage-resolved"
: > "$sandbox/preserved-commands.log"
restage_healed="$(run_preserved_root_harness 'SNAPSHOT_ROOT_NAME=@
scope_top_btrfs_tool() {
    if [[ ! -e "$SANDBOX/restage-resolved" ]]; then
        : > "$SANDBOX/restage-resolved"
        printf "%s\n" "$SANDBOX/stale-btrfs-tool"
        return 0
    fi
    printf "btrfs\n"
    return 0
}
_restage_rc=0
snapshot_cancel_restage_recovery "$SANDBOX/preserved-top" "@rollback-failed-test" "@rollback-before-test" "@" || _restage_rc=$?
printf "RESTAGE_RC=%s\n" "$_restage_rc"')"
grep -Fqx 'RESTAGE_RC=0' <<<"$restage_healed" \
    || { echo 'FAIL: the restage did not re-resolve the tool after its renames' >&2; printf '%s\n' "$restage_healed" >&2; exit 1; }
grep -Fq 'PRETTY_NAME="Staged Root"' "$sandbox/preserved-top/@/etc/os-release" \
    || { echo 'FAIL: the restage did not re-promote the staged root at the canonical name' >&2; exit 1; }
[[ -f "$sandbox/preserved-top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the restage did not move the store back under the staged root' >&2; exit 1; }
[[ ! -e "$sandbox/preserved-top/@rollback-before-test/.snapshots" ]] \
    || { echo 'FAIL: the restage left the store under the restored-root staging name' >&2; exit 1; }
grep -Fq 'btrfs subvolume set-default 200' "$sandbox/preserved-commands.log" \
    || { echo 'FAIL: the restage did not re-point the default with the re-resolved tool' >&2; cat "$sandbox/preserved-commands.log" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 16g. Y3 B (the cannot-re-resolve arm): when NO tool resolves after the
#     renames the restage fails closed with the named default-restore
#     failure — the staged root is still back at the canonical name (the
#     renames already ran), never a guessed mutation.
# ---------------------------------------------------------------------------
build_restage_fixture
rm -f "$sandbox/restage-resolved"
: > "$sandbox/preserved-commands.log"
restage_unresolvable="$(run_preserved_root_harness 'SNAPSHOT_ROOT_NAME=@
scope_top_btrfs_tool() {
    if [[ ! -e "$SANDBOX/restage-resolved" ]]; then
        : > "$SANDBOX/restage-resolved"
        printf "%s\n" "$SANDBOX/stale-btrfs-tool"
        return 0
    fi
    return 1
}
_restage_rc=0
snapshot_cancel_restage_recovery "$SANDBOX/preserved-top" "@rollback-failed-test" "@rollback-before-test" "@" || _restage_rc=$?
printf "RESTAGE_RC=%s\n" "$_restage_rc"')"
grep -Fqx 'RESTAGE_RC=1' <<<"$restage_unresolvable" \
    || { echo 'FAIL: the restage with no post-rename tool did not fail closed' >&2; printf '%s\n' "$restage_unresolvable" >&2; exit 1; }
grep -Fq 'MSGLOG:rollback-cannot-restore-default' <<<"$restage_unresolvable" \
    || { echo 'FAIL: the unresolvable restage lacks the named default-restore failure' >&2; printf '%s\n' "$restage_unresolvable" >&2; exit 1; }
grep -Fq 'PRETTY_NAME="Staged Root"' "$sandbox/preserved-top/@/etc/os-release" \
    || { echo 'FAIL: the unresolvable restage did not leave the staged root back at the canonical name' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 16h. Y1/Y2 extended (the restage ELSE-branch three-way, the coordinator's
#     routing): the staged root was never tombstoned (the restore failed
#     before its renames) and its store-step moved the store back into the
#     preserved root — the restage must move it back under the promoted root.
#     The A control: both shows work, the proven pair (running present,
#     promoted absent) runs the move-back and reports restaged.
# ---------------------------------------------------------------------------
build_restage_else_fixture() {
    local top="$sandbox/preserved-top"
    rm -rf -- "$top"
    mkdir -p "$top/@/etc" "$top/@rollback-before-test/.snapshots/1/snapshot"
    printf 'ID=test\nPRETTY_NAME="Staged Root"\n' > "$top/@/etc/os-release"
    : > "$top/@rollback-before-test/.snapshots/1/info.xml"
}

build_restage_else_fixture
: > "$sandbox/preserved-commands.log"
restage_else_a="$(run_preserved_root_harness 'SNAPSHOT_ROOT_NAME=@
_rc=0
snapshot_cancel_restage_recovery "$SANDBOX/preserved-top" "@rollback-failed-test" "@rollback-before-test" "@" || _rc=$?
printf "RESTAGE_RC=%s\n" "$_rc"')"
grep -Fqx 'RESTAGE_RC=0' <<<"$restage_else_a" \
    || { echo 'FAIL: the restage else-branch move-back did not report restaged' >&2; printf '%s\n' "$restage_else_a" >&2; exit 1; }
[[ -f "$sandbox/preserved-top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the restage else-branch did not move the store back under the promoted root' >&2; exit 1; }
[[ ! -e "$sandbox/preserved-top/@rollback-before-test/.snapshots" ]] \
    || { echo 'FAIL: the restage else-branch left the store under the preserved root' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 16i. Y1/Y2 extended B: a DEGRADED PROMOTED-side show (126) must never flip
#     into a move-back over an unverified destination — the old `! show`
#     treated it as proven-absent and mutated.  The restage fails closed with
#     the named move-back failure and the store stays put.
# ---------------------------------------------------------------------------
build_restage_else_fixture
: > "$sandbox/preserved-commands.log"
restage_else_b="$(run_preserved_root_harness 'SNAPSHOT_ROOT_NAME=@
export FAKE_BTRFS_SHOW_DEGRADED_PATHS="$SANDBOX/preserved-top/@/.snapshots"
_rc=0
snapshot_cancel_restage_recovery "$SANDBOX/preserved-top" "@rollback-failed-test" "@rollback-before-test" "@" || _rc=$?
printf "RESTAGE_RC=%s\n" "$_rc"')"
grep -Fqx 'RESTAGE_RC=1' <<<"$restage_else_b" \
    || { echo 'FAIL: a degraded promoted-side show did not fail the restage else-branch closed' >&2; printf '%s\n' "$restage_else_b" >&2; exit 1; }
grep -Fq 'MSGLOG:rollback-cannot-move-snapshots' <<<"$restage_else_b" \
    || { echo 'FAIL: the degraded promoted-side restage lacks the named move-back failure' >&2; printf '%s\n' "$restage_else_b" >&2; exit 1; }
[[ -f "$sandbox/preserved-top/@rollback-before-test/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the degraded promoted-side restage still moved the store (unverified destination)' >&2; exit 1; }
[[ ! -e "$sandbox/preserved-top/@/.snapshots" ]] \
    || { echo 'FAIL: the degraded promoted-side restage created a store under @ (mutation over an unverified state)' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 16j. Y1/Y2 extended B': a DEGRADED RUNNING-side show must not silently skip
#     the move-back and still report restaged — the restage fails closed with
#     the named failure.
# ---------------------------------------------------------------------------
build_restage_else_fixture
: > "$sandbox/preserved-commands.log"
restage_else_b2="$(run_preserved_root_harness 'SNAPSHOT_ROOT_NAME=@
export FAKE_BTRFS_SHOW_DEGRADED_PATHS="$SANDBOX/preserved-top/@rollback-before-test/.snapshots"
_rc=0
snapshot_cancel_restage_recovery "$SANDBOX/preserved-top" "@rollback-failed-test" "@rollback-before-test" "@" || _rc=$?
printf "RESTAGE_RC=%s\n" "$_rc"')"
grep -Fqx 'RESTAGE_RC=1' <<<"$restage_else_b2" \
    || { echo 'FAIL: a degraded running-side show did not fail the restage else-branch closed' >&2; printf '%s\n' "$restage_else_b2" >&2; exit 1; }
grep -Fq 'MSGLOG:rollback-cannot-move-snapshots' <<<"$restage_else_b2" \
    || { echo 'FAIL: the degraded running-side restage lacks the named move-back failure' >&2; printf '%s\n' "$restage_else_b2" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 16k. Y1/Y2 extended C: a PROVEN store under BOTH roots keeps the staged
#     goal state untouched — restaged with NO move-back mutation (the old
#     code skipped this on assumption; the three-way skips it on proof).
# ---------------------------------------------------------------------------
build_restage_else_fixture
mkdir -p "$sandbox/preserved-top/@/.snapshots/1/snapshot"
: > "$sandbox/preserved-top/@/.snapshots/1/info.xml"
: > "$sandbox/preserved-commands.log"
restage_else_c="$(run_preserved_root_harness 'SNAPSHOT_ROOT_NAME=@
_rc=0
snapshot_cancel_restage_recovery "$SANDBOX/preserved-top" "@rollback-failed-test" "@rollback-before-test" "@" || _rc=$?
printf "RESTAGE_RC=%s\n" "$_rc"')"
grep -Fqx 'RESTAGE_RC=0' <<<"$restage_else_c" \
    || { echo 'FAIL: the both-stores restage else-branch did not report restaged' >&2; printf '%s\n' "$restage_else_c" >&2; exit 1; }
[[ -f "$sandbox/preserved-top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the both-stores restage disturbed the promoted store' >&2; exit 1; }
[[ -f "$sandbox/preserved-top/@rollback-before-test/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the both-stores restage moved the running-side store (a proven both-present state must stay untouched)' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 16l. F15-A (the restage TOMBSTONE arm's three-way, the A control): the
#      else arm's three-way landed, the tombstone arm kept the plain `if`.
#      The healthy shape: the store moves from the running (preserved) name
#      back under the staged root at the canonical name — RESTAGE_RC=0 with
#      the store under @.
# ---------------------------------------------------------------------------
build_restage_fixture
: > "$sandbox/preserved-commands.log"
restage_tomb_a="$(run_preserved_root_harness 'SNAPSHOT_ROOT_NAME=@
_rc=0
snapshot_cancel_restage_recovery "$SANDBOX/preserved-top" "@rollback-failed-test" "@rollback-before-test" "@" || _rc=$?
printf "RESTAGE_RC=%s\n" "$_rc"')"
grep -Fqx 'RESTAGE_RC=0' <<<"$restage_tomb_a" \
    || { echo 'FAIL: the tombstone-arm restage did not report restaged' >&2; printf '%s\n' "$restage_tomb_a" >&2; exit 1; }
grep -Fq 'MSGLOG:rollback-cancel-restaged' <<<"$restage_tomb_a" \
    || { echo 'FAIL: the tombstone-arm restage lacks the restaged message' >&2; printf '%s\n' "$restage_tomb_a" >&2; exit 1; }
[[ -f "$sandbox/preserved-top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the tombstone-arm restage did not move the store back under the staged root' >&2; exit 1; }
[[ ! -e "$sandbox/preserved-top/@rollback-before-test/.snapshots" ]] \
    || { echo 'FAIL: the tombstone-arm restage left the store under the preserved running name' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 16m. F15-A B: a DEGRADED RUNNING-side show (126) must not silently skip the
#      move-back and still report restaged — the restage fails closed with
#      the named failure and the store honestly stranded under the running
#      name while the staged root is back at the canonical name.
# ---------------------------------------------------------------------------
build_restage_fixture
: > "$sandbox/preserved-commands.log"
restage_tomb_b="$(run_preserved_root_harness 'SNAPSHOT_ROOT_NAME=@
export FAKE_BTRFS_SHOW_DEGRADED_PATHS="$SANDBOX/preserved-top/@rollback-before-test/.snapshots"
_rc=0
snapshot_cancel_restage_recovery "$SANDBOX/preserved-top" "@rollback-failed-test" "@rollback-before-test" "@" || _rc=$?
printf "RESTAGE_RC=%s\n" "$_rc"')"
grep -Fqx 'RESTAGE_RC=1' <<<"$restage_tomb_b" \
    || { echo 'FAIL: a degraded running-side show did not fail the tombstone-arm restage closed' >&2; printf '%s\n' "$restage_tomb_b" >&2; exit 1; }
grep -Fq 'MSGLOG:rollback-cannot-move-snapshots' <<<"$restage_tomb_b" \
    || { echo 'FAIL: the degraded running-side tombstone-arm restage lacks the named move-back failure' >&2; printf '%s\n' "$restage_tomb_b" >&2; exit 1; }
grep -Fq 'PRETTY_NAME="Staged Root"' "$sandbox/preserved-top/@/etc/os-release" \
    || { echo 'FAIL: the degraded tombstone-arm restage did not leave the staged root back at the canonical name' >&2; exit 1; }
[[ -f "$sandbox/preserved-top/@rollback-before-test/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the degraded tombstone-arm restage lost the honestly stranded store' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 16n. F15-A B': a DEGRADED PROMOTED-side show (126) must never run the
#      rmdir/mv over an unverified destination — the restage fails closed.
# ---------------------------------------------------------------------------
build_restage_fixture
: > "$sandbox/preserved-commands.log"
restage_tomb_b2="$(run_preserved_root_harness 'SNAPSHOT_ROOT_NAME=@
export FAKE_BTRFS_SHOW_DEGRADED_PATHS="$SANDBOX/preserved-top/@/.snapshots"
_rc=0
snapshot_cancel_restage_recovery "$SANDBOX/preserved-top" "@rollback-failed-test" "@rollback-before-test" "@" || _rc=$?
printf "RESTAGE_RC=%s\n" "$_rc"')"
grep -Fqx 'RESTAGE_RC=1' <<<"$restage_tomb_b2" \
    || { echo 'FAIL: a degraded promoted-side show did not fail the tombstone-arm restage closed' >&2; printf '%s\n' "$restage_tomb_b2" >&2; exit 1; }
grep -Fq 'MSGLOG:rollback-cannot-move-snapshots' <<<"$restage_tomb_b2" \
    || { echo 'FAIL: the degraded promoted-side tombstone-arm restage lacks the named move-back failure' >&2; printf '%s\n' "$restage_tomb_b2" >&2; exit 1; }
[[ -f "$sandbox/preserved-top/@rollback-before-test/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the degraded promoted-side tombstone-arm restage still moved the store (unverified destination)' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 16o. F15-A C: a PROVEN store under BOTH roots keeps the staged goal state
#      untouched — restaged with NO move-back mutation.
# ---------------------------------------------------------------------------
build_restage_fixture
mkdir -p "$sandbox/preserved-top/@rollback-failed-test/.snapshots/1/snapshot"
: > "$sandbox/preserved-top/@rollback-failed-test/.snapshots/1/info.xml"
: > "$sandbox/preserved-commands.log"
restage_tomb_c="$(run_preserved_root_harness 'SNAPSHOT_ROOT_NAME=@
_rc=0
snapshot_cancel_restage_recovery "$SANDBOX/preserved-top" "@rollback-failed-test" "@rollback-before-test" "@" || _rc=$?
printf "RESTAGE_RC=%s\n" "$_rc"')"
grep -Fqx 'RESTAGE_RC=0' <<<"$restage_tomb_c" \
    || { echo 'FAIL: the both-stores tombstone-arm restage did not report restaged' >&2; printf '%s\n' "$restage_tomb_c" >&2; exit 1; }
[[ -f "$sandbox/preserved-top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the both-stores tombstone-arm restage disturbed the promoted store' >&2; exit 1; }
[[ -f "$sandbox/preserved-top/@rollback-before-test/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the both-stores tombstone-arm restage moved the running-side store (a proven both-present state must stay untouched)' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 16p. F15-E (the TARGET home restore's three-way, the A control): the
#      healthy shape — the store moves from the failed-candidate home back
#      into the preserved home, the renames restore the preserved name, and
#      the restore reports restored.
# ---------------------------------------------------------------------------
build_home_restore_fixture() {
    local top="$sandbox/preserved-top"
    rm -rf -- "$top"
    mkdir -p "$top/@home-rollback-before-test/etc" "$top/@home/etc" \
        "$top/@home/.snapshots/1/snapshot"
    printf 'ID=test\nPRETTY_NAME="Preserved Home"\n' > "$top/@home-rollback-before-test/etc/os-release"
    : > "$top/@home-rollback-before-test/etc/fstab"
    printf 'ID=test\nPRETTY_NAME="Failed Candidate Home"\n' > "$top/@home/etc/os-release"
    : > "$top/@home/.snapshots/1/info.xml"
}

build_home_restore_fixture
: > "$sandbox/preserved-commands.log"
home_restore_a="$(run_preserved_root_harness 'SNAPSHOT_HOME_NAME=@home
export FAKE_HOME_FSTAB_SUBVOL="@home"
_rc=0
snapshot_restore_preserved_home "$SANDBOX/preserved-top" "@home-rollback-before-test" "@home-rollback-failed-test" || _rc=$?
printf "HOME_RESTORE_RC=%s\n" "$_rc"')"
grep -Fqx 'HOME_RESTORE_RC=0' <<<"$home_restore_a" \
    || { echo 'FAIL: the healthy target home restore did not report restored' >&2; printf '%s\n' "$home_restore_a" >&2; exit 1; }
grep -Fq 'MSGLOG:home-rollback-original-restored' <<<"$home_restore_a" \
    || { echo 'FAIL: the healthy target home restore lacks the restored message' >&2; printf '%s\n' "$home_restore_a" >&2; exit 1; }
[[ -f "$sandbox/preserved-top/@home/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the target home restore did not move the store back into the restored home' >&2; exit 1; }
[[ -f "$sandbox/preserved-top/@home-rollback-failed-test/etc/os-release" ]] \
    || { echo 'FAIL: the target home restore did not tombstone the failed candidate' >&2; exit 1; }
[[ ! -e "$sandbox/preserved-top/@home-rollback-failed-test/.snapshots" ]] \
    || { echo 'FAIL: the target home restore left the store in the home tombstone' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 16q. F15-E B: a DEGRADED pre-rename show (126) must not silently strand the
#      store in the home tombstone while the restore reports restored — the
#      restore fails closed BEFORE the renames with the named failure.
# ---------------------------------------------------------------------------
build_home_restore_fixture
: > "$sandbox/preserved-commands.log"
home_restore_b="$(run_preserved_root_harness 'SNAPSHOT_HOME_NAME=@home
export FAKE_HOME_FSTAB_SUBVOL="@home"
export FAKE_BTRFS_SHOW_DEGRADED_PATHS="$SANDBOX/preserved-top/@home/.snapshots"
_rc=0
snapshot_restore_preserved_home "$SANDBOX/preserved-top" "@home-rollback-before-test" "@home-rollback-failed-test" || _rc=$?
printf "HOME_RESTORE_RC=%s\n" "$_rc"')"
grep -Fqx 'HOME_RESTORE_RC=1' <<<"$home_restore_b" \
    || { echo 'FAIL: the degraded target home restore reported restored (HOME_RESTORE_RC=1 expected)' >&2; printf '%s\n' "$home_restore_b" >&2; exit 1; }
grep -Fq 'MSGLOG:home-rollback-cannot-move-snapshots' <<<"$home_restore_b" \
    || { echo 'FAIL: the degraded target home restore lacks the named move-back failure' >&2; printf '%s\n' "$home_restore_b" >&2; exit 1; }
[[ -f "$sandbox/preserved-top/@home/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the degraded target home restore lost the store' >&2; exit 1; }
[[ ! -e "$sandbox/preserved-top/@home-rollback-failed-test" ]] \
    || { echo 'FAIL: the degraded target home restore still ran the renames' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 4e. F15-B (the HOST restage TOMBSTONE arm's three-way): the plain `if`
#     classified a degraded show as proven-absent.  A: the healthy move-back;
#     B: a degraded running-side show fails closed; C: a proven both-present
#     state stays untouched.
# ---------------------------------------------------------------------------
build_host_restage_tombstone_fixture() {
    rm -rf "$sandbox/top"
    mkdir -p "$sandbox/top/@rollback-failed-test/etc" "$sandbox/top/@/etc" "$sandbox/top/@/.snapshots/1/snapshot"
    printf 'ID=test\nPRETTY_NAME="Staged Root"\n' > "$sandbox/top/@rollback-failed-test/etc/os-release"
    : > "$sandbox/top/@rollback-failed-test/etc/fstab"
    printf 'ID=test\nPRETTY_NAME="Restored Root"\n' > "$sandbox/top/@/etc/os-release"
    : > "$sandbox/top/@/.snapshots/1/info.xml"
}

build_host_restage_tombstone_fixture
: > "$sandbox/commands.log"
host_restage_tomb_a="$(run_harness "mkdir -p \"$sandbox/session\"; SESSION_LOG=\"$sandbox/session/session.log\"; host_snapshot_unmount_scratch() { return 0; }; _rc=0; host_snapshot_cancel_restage_recovery \"$sandbox/top\" \"@rollback-failed-test\" \"@rollback-before-test\" \"@\" || _rc=\$?; printf 'HOST_RESTAGE_RC=%s\n' \"\$_rc\"")"
grep -Fqx 'HOST_RESTAGE_RC=0' <<<"$host_restage_tomb_a" \
    || { echo 'FAIL: the host tombstone-arm restage did not report restaged' >&2; printf '%s\n' "$host_restage_tomb_a" >&2; exit 1; }
grep -Fq 'msg:host-rollback-cancel-restaged' <<<"$host_restage_tomb_a" \
    || { echo 'FAIL: the host tombstone-arm restage lacks the restaged message' >&2; printf '%s\n' "$host_restage_tomb_a" >&2; exit 1; }
[[ -f "$sandbox/top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the host tombstone-arm restage did not move the store back under the staged root' >&2; exit 1; }
[[ ! -e "$sandbox/top/@rollback-before-test/.snapshots" ]] \
    || { echo 'FAIL: the host tombstone-arm restage left the store under the preserved running name' >&2; exit 1; }

build_host_restage_tombstone_fixture
: > "$sandbox/commands.log"
host_restage_tomb_b="$(run_harness "mkdir -p \"$sandbox/session\"; SESSION_LOG=\"$sandbox/session/session.log\"; host_snapshot_unmount_scratch() { return 0; }; export FAKE_SUBVOL_SHOW_DEGRADED_PATHS=\"$sandbox/top/@rollback-before-test/.snapshots\"; _rc=0; host_snapshot_cancel_restage_recovery \"$sandbox/top\" \"@rollback-failed-test\" \"@rollback-before-test\" \"@\" || _rc=\$?; printf 'HOST_RESTAGE_RC=%s\n' \"\$_rc\"")"
grep -Fqx 'HOST_RESTAGE_RC=1' <<<"$host_restage_tomb_b" \
    || { echo 'FAIL: a degraded running-side show did not fail the host tombstone-arm restage closed' >&2; printf '%s\n' "$host_restage_tomb_b" >&2; exit 1; }
grep -Fq 'msg:host-rollback-cannot-move-snapshots' <<<"$host_restage_tomb_b" \
    || { echo 'FAIL: the degraded running-side host tombstone-arm restage lacks the named move-back failure' >&2; printf '%s\n' "$host_restage_tomb_b" >&2; exit 1; }
grep -Fq 'PRETTY_NAME="Staged Root"' "$sandbox/top/@/etc/os-release" \
    || { echo 'FAIL: the degraded host tombstone-arm restage did not leave the staged root back at the canonical name' >&2; exit 1; }
[[ -f "$sandbox/top/@rollback-before-test/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the degraded host tombstone-arm restage lost the honestly stranded store' >&2; exit 1; }

build_host_restage_tombstone_fixture
mkdir -p "$sandbox/top/@rollback-failed-test/.snapshots/1/snapshot"
: > "$sandbox/top/@rollback-failed-test/.snapshots/1/info.xml"
: > "$sandbox/commands.log"
host_restage_tomb_c="$(run_harness "mkdir -p \"$sandbox/session\"; SESSION_LOG=\"$sandbox/session/session.log\"; host_snapshot_unmount_scratch() { return 0; }; _rc=0; host_snapshot_cancel_restage_recovery \"$sandbox/top\" \"@rollback-failed-test\" \"@rollback-before-test\" \"@\" || _rc=\$?; printf 'HOST_RESTAGE_RC=%s\n' \"\$_rc\"")"
grep -Fqx 'HOST_RESTAGE_RC=0' <<<"$host_restage_tomb_c" \
    || { echo 'FAIL: the both-stores host tombstone-arm restage did not report restaged' >&2; printf '%s\n' "$host_restage_tomb_c" >&2; exit 1; }
[[ -f "$sandbox/top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the both-stores host tombstone-arm restage disturbed the promoted store' >&2; exit 1; }
[[ -f "$sandbox/top/@rollback-before-test/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the both-stores host tombstone-arm restage moved the running-side store (a proven both-present state must stay untouched)' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 4f. F15-C (the HOST root restore's pre-rename three-way): A: the healthy
#     move-back + renames; B: a degraded pre-rename show fails closed with
#     the named failure BEFORE any rename (the Y1 class on the host body).
# ---------------------------------------------------------------------------
build_host_restore_fixture() {
    rm -rf "$sandbox/top"
    mkdir -p "$sandbox/top/@rollback-before-test/etc" "$sandbox/top/@/etc" "$sandbox/top/@/.snapshots/1/snapshot"
    printf 'ID=test\nPRETTY_NAME="Preserved Root"\n' > "$sandbox/top/@rollback-before-test/etc/os-release"
    : > "$sandbox/top/@rollback-before-test/etc/fstab"
    printf 'ID=test\nPRETTY_NAME="Failed Candidate"\n' > "$sandbox/top/@/etc/os-release"
    : > "$sandbox/top/@/.snapshots/1/info.xml"
}

build_host_restore_fixture
: > "$sandbox/commands.log"
host_restore_a="$(run_harness "mkdir -p \"$sandbox/session\"; SESSION_LOG=\"$sandbox/session/session.log\"; SNAPSHOT_ROOT_NAME=@; host_snapshot_unmount_scratch() { return 0; }; _rc=0; host_snapshot_restore_preserved_root \"$sandbox/top\" \"@rollback-before-test\" \"@rollback-failed-test\" \"375\" || _rc=\$?; printf 'HOST_RESTORE_RC=%s\n' \"\$_rc\"")"
grep -Fqx 'HOST_RESTORE_RC=0' <<<"$host_restore_a" \
    || { echo 'FAIL: the healthy host root restore did not report restored' >&2; printf '%s\n' "$host_restore_a" >&2; exit 1; }
grep -Fq 'msg:host-rollback-original-restored' <<<"$host_restore_a" \
    || { echo 'FAIL: the healthy host root restore lacks the restored message' >&2; printf '%s\n' "$host_restore_a" >&2; exit 1; }
[[ -f "$sandbox/top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the host root restore did not move the store back into the restored root' >&2; exit 1; }
[[ ! -e "$sandbox/top/@rollback-failed-test/.snapshots" ]] \
    || { echo 'FAIL: the host root restore left the store in the tombstone' >&2; exit 1; }
grep -Fq 'mount-promoted' "$sandbox/commands.log" \
    || { echo 'FAIL: the healthy host root restore did not proceed to the promoted-root mount' >&2; cat "$sandbox/commands.log" >&2; exit 1; }

build_host_restore_fixture
: > "$sandbox/commands.log"
host_restore_b="$(run_harness "mkdir -p \"$sandbox/session\"; SESSION_LOG=\"$sandbox/session/session.log\"; SNAPSHOT_ROOT_NAME=@; host_snapshot_unmount_scratch() { return 0; }; export FAKE_SUBVOL_SHOW_DEGRADED_PATHS=\"$sandbox/top/@/.snapshots\"; _rc=0; host_snapshot_restore_preserved_root \"$sandbox/top\" \"@rollback-before-test\" \"@rollback-failed-test\" \"375\" || _rc=\$?; printf 'HOST_RESTORE_RC=%s\n' \"\$_rc\"")"
grep -Fqx 'HOST_RESTORE_RC=1' <<<"$host_restore_b" \
    || { echo 'FAIL: the degraded host root restore reported restored (HOST_RESTORE_RC=1 expected)' >&2; printf '%s\n' "$host_restore_b" >&2; exit 1; }
grep -Fq 'msg:host-rollback-cannot-move-snapshots' <<<"$host_restore_b" \
    || { echo 'FAIL: the degraded host root restore lacks the named move-back failure' >&2; printf '%s\n' "$host_restore_b" >&2; exit 1; }
[[ -f "$sandbox/top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the degraded host root restore lost the store' >&2; exit 1; }
[[ ! -e "$sandbox/top/@rollback-failed-test" ]] \
    || { echo 'FAIL: the degraded host root restore still ran the renames' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 4g. F15-D (the HOST CHAINED restore's pre-rename three-way): A: the healthy
#     move-back + the chained renames; B: a degraded pre-rename show fails
#     closed with the named failure BEFORE any rename.
# ---------------------------------------------------------------------------
build_host_chained_fixture() {
    rm -rf "$sandbox/top"
    mkdir -p "$sandbox/top/@rollback-before-test/etc" "$sandbox/top/@rollback-staged-running-test/etc" \
        "$sandbox/top/@/etc" "$sandbox/top/@/.snapshots/1/snapshot"
    printf 'ID=test\nPRETTY_NAME="Running Root"\n' > "$sandbox/top/@rollback-before-test/etc/os-release"
    : > "$sandbox/top/@rollback-before-test/etc/fstab"
    printf 'ID=test\nPRETTY_NAME="Running Root"\n' > "$sandbox/top/@rollback-staged-running-test/etc/os-release"
    : > "$sandbox/top/@rollback-staged-running-test/etc/fstab"
    printf 'ID=test\nPRETTY_NAME="Staged Candidate"\n' > "$sandbox/top/@/etc/os-release"
    : > "$sandbox/top/@/.snapshots/1/info.xml"
}

build_host_chained_fixture
: > "$sandbox/commands.log"
host_chained_a="$(run_harness "mkdir -p \"$sandbox/session\"; SESSION_LOG=\"$sandbox/session/session.log\"; SNAPSHOT_ROOT_NAME=@; SNAPSHOT_STAGED_RUNNING_NAME=@rollback-staged-running-test; host_snapshot_unmount_scratch() { return 0; }; _rc=0; host_snapshot_restore_preserved_root_chained \"$sandbox/top\" \"@rollback-before-test\" \"@rollback-failed-test\" \"375\" || _rc=\$?; printf 'HOST_CHAINED_RC=%s\n' \"\$_rc\"")"
grep -Fqx 'HOST_CHAINED_RC=0' <<<"$host_chained_a" \
    || { echo 'FAIL: the healthy host chained restore did not report restored' >&2; printf '%s\n' "$host_chained_a" >&2; exit 1; }
grep -Fq 'msg:host-rollback-original-restored' <<<"$host_chained_a" \
    || { echo 'FAIL: the healthy host chained restore lacks the restored message' >&2; printf '%s\n' "$host_chained_a" >&2; exit 1; }
[[ -f "$sandbox/top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the host chained restore did not move the store back into the restored root' >&2; exit 1; }
[[ ! -e "$sandbox/top/@rollback-failed-test/.snapshots" ]] \
    || { echo 'FAIL: the host chained restore left the store in the tombstone' >&2; exit 1; }
[[ -f "$sandbox/top/@rollback-staged-running-test/etc/os-release" ]] \
    || { echo 'FAIL: the host chained restore did not move the running root back to its staging name' >&2; exit 1; }

build_host_chained_fixture
: > "$sandbox/commands.log"
host_chained_b="$(run_harness "mkdir -p \"$sandbox/session\"; SESSION_LOG=\"$sandbox/session/session.log\"; SNAPSHOT_ROOT_NAME=@; SNAPSHOT_STAGED_RUNNING_NAME=@rollback-staged-running-test; host_snapshot_unmount_scratch() { return 0; }; export FAKE_SUBVOL_SHOW_DEGRADED_PATHS=\"$sandbox/top/@/.snapshots\"; _rc=0; host_snapshot_restore_preserved_root_chained \"$sandbox/top\" \"@rollback-before-test\" \"@rollback-failed-test\" \"375\" || _rc=\$?; printf 'HOST_CHAINED_RC=%s\n' \"\$_rc\"")"
grep -Fqx 'HOST_CHAINED_RC=1' <<<"$host_chained_b" \
    || { echo 'FAIL: the degraded host chained restore reported restored (HOST_CHAINED_RC=1 expected)' >&2; printf '%s\n' "$host_chained_b" >&2; exit 1; }
grep -Fq 'msg:host-rollback-cannot-move-snapshots' <<<"$host_chained_b" \
    || { echo 'FAIL: the degraded host chained restore lacks the named move-back failure' >&2; printf '%s\n' "$host_chained_b" >&2; exit 1; }
[[ -f "$sandbox/top/@/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the degraded host chained restore lost the store' >&2; exit 1; }
[[ ! -e "$sandbox/top/@rollback-failed-test" ]] \
    || { echo 'FAIL: the degraded host chained restore still ran the renames' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 4h. F15-F (the HOST home restore's pre-rename three-way): A: the healthy
#     move-back + renames; B: a degraded show fails closed with the named
#     failure BEFORE any rename.
# ---------------------------------------------------------------------------
build_host_home_restore_fixture() {
    rm -rf "$sandbox/top"
    mkdir -p "$sandbox/top/@home-rollback-before-test/etc" "$sandbox/top/@home/etc" \
        "$sandbox/top/@home/.snapshots/1/snapshot"
    printf 'ID=test\nPRETTY_NAME="Preserved Home"\n' > "$sandbox/top/@home-rollback-before-test/etc/os-release"
    : > "$sandbox/top/@home-rollback-before-test/etc/fstab"
    printf 'ID=test\nPRETTY_NAME="Failed Candidate Home"\n' > "$sandbox/top/@home/etc/os-release"
    : > "$sandbox/top/@home/.snapshots/1/info.xml"
}

build_host_home_restore_fixture
: > "$sandbox/commands.log"
host_home_restore_a="$(run_harness "mkdir -p \"$sandbox/session\"; SESSION_LOG=\"$sandbox/session/session.log\"; SNAPSHOT_HOME_NAME=@home; FAKE_HOME_FSTAB_SUBVOL=@home; _rc=0; host_snapshot_restore_preserved_home \"$sandbox/top\" \"@home-rollback-before-test\" \"@home-rollback-failed-test\" || _rc=\$?; printf 'HOST_HOME_RESTORE_RC=%s\n' \"\$_rc\"")"
grep -Fqx 'HOST_HOME_RESTORE_RC=0' <<<"$host_home_restore_a" \
    || { echo 'FAIL: the healthy host home restore did not report restored' >&2; printf '%s\n' "$host_home_restore_a" >&2; exit 1; }
grep -Fq 'msg:home-rollback-original-restored' <<<"$host_home_restore_a" \
    || { echo 'FAIL: the healthy host home restore lacks the restored message' >&2; printf '%s\n' "$host_home_restore_a" >&2; exit 1; }
[[ -f "$sandbox/top/@home/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the host home restore did not move the store back into the restored home' >&2; exit 1; }
[[ ! -e "$sandbox/top/@home-rollback-failed-test/.snapshots" ]] \
    || { echo 'FAIL: the host home restore left the store in the home tombstone' >&2; exit 1; }

build_host_home_restore_fixture
: > "$sandbox/commands.log"
host_home_restore_b="$(run_harness "mkdir -p \"$sandbox/session\"; SESSION_LOG=\"$sandbox/session/session.log\"; SNAPSHOT_HOME_NAME=@home; FAKE_HOME_FSTAB_SUBVOL=@home; export FAKE_SUBVOL_SHOW_DEGRADED_PATHS=\"$sandbox/top/@home/.snapshots\"; _rc=0; host_snapshot_restore_preserved_home \"$sandbox/top\" \"@home-rollback-before-test\" \"@home-rollback-failed-test\" || _rc=\$?; printf 'HOST_HOME_RESTORE_RC=%s\n' \"\$_rc\"")"
grep -Fqx 'HOST_HOME_RESTORE_RC=1' <<<"$host_home_restore_b" \
    || { echo 'FAIL: the degraded host home restore reported restored (HOST_HOME_RESTORE_RC=1 expected)' >&2; printf '%s\n' "$host_home_restore_b" >&2; exit 1; }
grep -Fq 'msg:home-rollback-cannot-move-snapshots' <<<"$host_home_restore_b" \
    || { echo 'FAIL: the degraded host home restore lacks the named move-back failure' >&2; printf '%s\n' "$host_home_restore_b" >&2; exit 1; }
[[ -f "$sandbox/top/@home/.snapshots/1/info.xml" ]] \
    || { echo 'FAIL: the degraded host home restore lost the store' >&2; exit 1; }
[[ ! -e "$sandbox/top/@home-rollback-failed-test" ]] \
    || { echo 'FAIL: the degraded host home restore still ran the renames' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 4i. F15 (the home plan-body nested-detection probe's honest cannot-verify):
#     a degraded show (126) on the home store path must NOT classify the
#     store as living OUTSIDE the home — the plan names the re-verification.
# ---------------------------------------------------------------------------
build_home_host_fixture
home_plan_cv="$(run_harness "$home_rollback_env; export FAKE_SUBVOL_SHOW_DEGRADED_PATHS=\"$sandbox/top/@home/.snapshots\"; run_host_snapshots plan --scope home 2")"
grep -Fq 'PLAN_OK=1' <<<"$home_plan_cv" \
    || { echo 'FAIL: the cannot-verify home plan did not pass' >&2; printf '%s\n' "$home_plan_cv" >&2; exit 1; }
grep -Fq "The home snapshot store's location could not be verified" <<<"$home_plan_cv" \
    || { echo 'FAIL: the degraded home plan lacks the honest cannot-verify store line' >&2; printf '%s\n' "$home_plan_cv" >&2; exit 1; }
if grep -Fq 'lives OUTSIDE' <<<"$home_plan_cv"; then
    echo 'FAIL: the degraded home plan still lies that the store lives OUTSIDE' >&2
    printf '%s\n' "$home_plan_cv" >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# 4j. F15 (the target home plan's honest cannot-verify, the target twin).
# ---------------------------------------------------------------------------
build_target_home_fixture
target_home_plan_cv="$(run_target_snapshot_harness "$target_code
$target_home_env; export FAKE_SUBVOL_SHOW_DEGRADED_PATHS=\"$sandbox/top/@home/.snapshots\"; run_snapshots plan --scope home 2")"
grep -Fq 'PLAN_OK=1' <<<"$target_home_plan_cv" \
    || { echo 'FAIL: the cannot-verify target home plan did not pass' >&2; printf '%s\n' "$target_home_plan_cv" >&2; exit 1; }
grep -Fq "The home snapshot store's location could not be verified" <<<"$target_home_plan_cv" \
    || { echo 'FAIL: the degraded target home plan lacks the honest cannot-verify store line' >&2; printf '%s\n' "$target_home_plan_cv" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 4k. F15 (the target home TRANSACTION's nested-detection probe): a degraded
#     show must fail the transaction closed BEFORE the preserve — /home
#     untouched, the candidate deleted, the named tool-side reason.
# ---------------------------------------------------------------------------
build_target_home_fixture
: > "$sandbox/commands.log"
if target_home_cv="$(run_target_snapshot_harness "$target_code
$target_home_env; export FAKE_SUBVOL_SHOW_DEGRADED_PATHS=\"$sandbox/top/@home/.snapshots\"; run_snapshots rollback --scope home 2" 2>&1)"; then
    echo 'FAIL: the cannot-verify target home rollback reported success' >&2
    printf '%s\n' "$target_home_cv" >&2
    exit 1
fi
grep -Fq 'reason:btrfs-tool-cannot-execute' <<<"$target_home_cv" \
    || { echo 'FAIL: the cannot-verify target home rollback lacks the named tool-side reason' >&2; printf '%s\n' "$target_home_cv" >&2; exit 1; }
grep -Fq '/home was not changed.' <<<"$target_home_cv" \
    || { echo 'FAIL: the cannot-verify target home rollback lacks the untouched-/home evidence' >&2; printf '%s\n' "$target_home_cv" >&2; exit 1; }
[[ -f "$sandbox/top/@home/.snapshots/2/info.xml" ]] \
    || { echo 'FAIL: the cannot-verify target home rollback disturbed the live home store' >&2; exit 1; }
if find "$sandbox/top" -maxdepth 1 -name '@home-rollback-*' | grep -q .; then
    echo 'FAIL: the cannot-verify target home rollback left staging names behind' >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# 4l. F15 (the HOST home TRANSACTION's nested-detection probe): the same
#     fail-closed shape, the host twin.
# ---------------------------------------------------------------------------
build_home_host_fixture
: > "$sandbox/commands.log"
if host_home_cv="$(run_harness "$home_rollback_env; export FAKE_SUBVOL_SHOW_DEGRADED_PATHS=\"$sandbox/top/@home/.snapshots\"; run_host_snapshots rollback --scope home 2" 2>&1)"; then
    echo 'FAIL: the cannot-verify host home rollback reported success' >&2
    printf '%s\n' "$host_home_cv" >&2
    exit 1
fi
grep -Fq 'reason:btrfs-tool-cannot-execute' <<<"$host_home_cv" \
    || { echo 'FAIL: the cannot-verify host home rollback lacks the named tool-side reason' >&2; printf '%s\n' "$host_home_cv" >&2; exit 1; }
grep -Fq '/home was not changed.' <<<"$host_home_cv" \
    || { echo 'FAIL: the cannot-verify host home rollback lacks the untouched-/home evidence' >&2; printf '%s\n' "$host_home_cv" >&2; exit 1; }
[[ -f "$sandbox/top/@home/.snapshots/2/info.xml" ]] \
    || { echo 'FAIL: the cannot-verify host home rollback disturbed the live home store' >&2; exit 1; }
if find "$sandbox/top" -maxdepth 1 -name '@home-rollback-*' | grep -q .; then
    echo 'FAIL: the cannot-verify host home rollback left staging names behind' >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# 4m. F15-R (the routed root-twin, the TARGET probe's empty-vs-degraded
#     discrimination): `snapshot_nested_snapshots_child` gets the three-way
#     list contract.  A0: a clean EMPTY enumeration is the proven-absent
#     verdict (rc 1); A1: a clean enumeration listing the nested child is
#     proven-present (rc 0); B: a DEGRADED list (126) is the cannot-verify
#     class (rc 2) — never a proven-empty classification.
# ---------------------------------------------------------------------------
build_nested_probe_fixture() {
    rm -rf "$sandbox/preserved-top"
    mkdir -p "$sandbox/preserved-top/@/etc" "$sandbox/preserved-top/@/.snapshots/1/snapshot"
    printf 'ID=test\nPRETTY_NAME="Probe Root"\n' > "$sandbox/preserved-top/@/etc/os-release"
    : > "$sandbox/preserved-top/@/.snapshots/1/info.xml"
}

build_nested_probe_fixture
nested_probe_a0="$(run_preserved_root_harness 'SNAPSHOT_ROOT_NAME=@
SNAPSHOT_TOP="$SANDBOX/preserved-top"
_rc=0
snapshot_nested_snapshots_child || _rc=$?
printf "PROBE_RC=%s\n" "$_rc"')"
grep -Fqx 'PROBE_RC=1' <<<"$nested_probe_a0" \
    || { echo 'FAIL: a clean empty enumeration was not classified proven-absent' >&2; printf '%s\n' "$nested_probe_a0" >&2; exit 1; }

build_nested_probe_fixture
nested_probe_a1="$(run_preserved_root_harness 'SNAPSHOT_ROOT_NAME=@
SNAPSHOT_TOP="$SANDBOX/preserved-top"
export FAKE_BTRFS_SUBVOLUME_LIST="ID 200 gen 1 top level 5 path @/.snapshots"
_rc=0
snapshot_nested_snapshots_child || _rc=$?
printf "PROBE_RC=%s\n" "$_rc"')"
grep -Fqx 'PROBE_RC=0' <<<"$nested_probe_a1" \
    || { echo 'FAIL: a clean enumeration listing the nested child was not classified proven-present' >&2; printf '%s\n' "$nested_probe_a1" >&2; exit 1; }

build_nested_probe_fixture
nested_probe_b="$(run_preserved_root_harness 'SNAPSHOT_ROOT_NAME=@
SNAPSHOT_TOP="$SANDBOX/preserved-top"
export FAKE_BTRFS_LIST_DEGRADED_PATHS="$SANDBOX/preserved-top"
_rc=0
snapshot_nested_snapshots_child || _rc=$?
printf "PROBE_RC=%s\n" "$_rc"')"
grep -Fqx 'PROBE_RC=2' <<<"$nested_probe_b" \
    || { echo 'FAIL: a degraded list was not classified cannot-verify' >&2; printf '%s\n' "$nested_probe_b" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 4n. F15-R (the HOST probe's empty-vs-degraded discrimination): the running
#     view (-o /) and the mounted-top view both carry the three-way, and the
#     shared producer propagates rc 2 through the other-nested-children
#     probe.
# ---------------------------------------------------------------------------
host_probe_a0="$(run_safe_set_harness '_rc=0; host_snapshot_nested_snapshots_child || _rc=$?; printf "PROBE_RC=%s\n" "$_rc"')"
grep -Fqx 'PROBE_RC=1' <<<"$host_probe_a0" \
    || { echo 'FAIL: the host clean-empty enumeration was not classified proven-absent' >&2; printf '%s\n' "$host_probe_a0" >&2; exit 1; }
host_probe_a1="$(FAKE_SUBVOLUME_LIST=$'ID 256 gen 1 top level 5 path @/.snapshots' \
    run_safe_set_harness '_rc=0; host_snapshot_nested_snapshots_child || _rc=$?; printf "PROBE_RC=%s\n" "$_rc"')"
grep -Fqx 'PROBE_RC=0' <<<"$host_probe_a1" \
    || { echo 'FAIL: the host clean enumeration listing the nested child was not classified proven-present' >&2; printf '%s\n' "$host_probe_a1" >&2; exit 1; }
host_probe_b="$(FAKE_BTRFS_LIST_RC=126 \
    run_safe_set_harness '_rc=0; host_snapshot_nested_snapshots_child || _rc=$?; printf "PROBE_RC=%s\n" "$_rc"')"
grep -Fqx 'PROBE_RC=2' <<<"$host_probe_b" \
    || { echo 'FAIL: the host degraded list was not classified cannot-verify' >&2; printf '%s\n' "$host_probe_b" >&2; exit 1; }
host_probe_a1_top="$(FAKE_SUBVOLUME_LIST=$'ID 256 gen 1 top level 5 path @/.snapshots' \
    run_safe_set_harness 'SNAPSHOT_TOP="'"$sandbox/top"'"; host_snapshot_staged_state() { return 1; }; _rc=0; host_snapshot_nested_snapshots_child || _rc=$?; printf "PROBE_RC=%s\n" "$_rc"')"
grep -Fqx 'PROBE_RC=0' <<<"$host_probe_a1_top" \
    || { echo 'FAIL: the host mounted-top enumeration listing the nested child was not classified proven-present' >&2; printf '%s\n' "$host_probe_a1_top" >&2; exit 1; }
host_probe_b_top="$(FAKE_BTRFS_LIST_RC=126 \
    run_safe_set_harness 'SNAPSHOT_TOP="'"$sandbox/top"'"; host_snapshot_staged_state() { return 1; }; _rc=0; host_snapshot_nested_snapshots_child || _rc=$?; printf "PROBE_RC=%s\n" "$_rc"')"
grep -Fqx 'PROBE_RC=2' <<<"$host_probe_b_top" \
    || { echo 'FAIL: the host mounted-top degraded list was not classified cannot-verify' >&2; printf '%s\n' "$host_probe_b_top" >&2; exit 1; }
# The other-nested-children probe propagates the same class.
other_cv="$(FAKE_BTRFS_LIST_RC=126 \
    run_safe_set_harness '_rc=0; host_snapshot_other_nested_children || _rc=$?; printf "OTHER_RC=%s\n" "$_rc"')"
grep -Fqx 'OTHER_RC=2' <<<"$other_cv" \
    || { echo 'FAIL: the degraded other-nested-children enumeration was not propagated as cannot-verify' >&2; printf '%s\n' "$other_cv" >&2; exit 1; }
other_a="$(FAKE_SUBVOLUME_LIST=$'ID 256 gen 1 top level 5 path @/.snapshots\nID 259 gen 1 top level 5 path @/data' \
    run_safe_set_harness '_rc=0; host_snapshot_other_nested_children || _rc=$?; printf "OTHER_RC=%s\n" "$_rc"')"
if ! grep -Fqx 'OTHER_RC=0' <<<"$other_a" || ! grep -Fq '@/data' <<<"$other_a"; then
    echo 'FAIL: the clean other-nested-children enumeration did not report the foreign child' >&2
    printf '%s\n' "$other_a" >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# 4o. F15-R (the consumer fail-closed + the honest lines): the two ROOT
#     transactions refuse BEFORE any mutation on the cannot-verify verdict;
#     the plan/inspect/evidence lines name it; the plan's other-children
#     refusal and the capability gate fail closed.
# ---------------------------------------------------------------------------
build_nested_fixture
: > "$sandbox/commands.log"
if host_root_cv="$(run_harness 'FAKE_NESTED_SNAPSHOTS_RC=2; run_host_snapshots rollback 1' 2>&1)"; then
    echo 'FAIL: the cannot-verify host root rollback reported success' >&2
    printf '%s\n' "$host_root_cv" >&2
    exit 1
fi
grep -Fq 'reason:btrfs-tool-cannot-execute' <<<"$host_root_cv" \
    || { echo 'FAIL: the cannot-verify host root rollback lacks the named tool-side reason' >&2; printf '%s\n' "$host_root_cv" >&2; exit 1; }
grep -Fq 'nothing was changed.' <<<"$host_root_cv" \
    || { echo 'FAIL: the cannot-verify host root rollback lacks the untouched-state evidence' >&2; printf '%s\n' "$host_root_cv" >&2; exit 1; }
grep -Fq 'Nested @/.snapshots child subvolume: could not be verified (the btrfs tool failed); the rollback re-verifies it before the swap.' <<<"$host_root_cv" \
    || { echo 'FAIL: the cannot-verify host root plan lacks the honest nested-child line' >&2; printf '%s\n' "$host_root_cv" >&2; exit 1; }
if find "$sandbox/top" -maxdepth 1 -name '@rollback-*' | grep -q .; then
    echo 'FAIL: the cannot-verify host root rollback left staging names behind' >&2
    exit 1
fi

build_damaged_target_fixture
: > "$sandbox/commands.log"
if target_root_cv="$(run_target_snapshot_harness "$target_code
export FAKE_SUBVOL_LIST_DEGRADED_PATHS=\"$sandbox/top\"
run_snapshots rollback 1" 2>&1)"; then
    echo 'FAIL: the cannot-verify target root rollback reported success' >&2
    printf '%s\n' "$target_root_cv" >&2
    exit 1
fi
grep -Fq 'reason:btrfs-tool-cannot-execute' <<<"$target_root_cv" \
    || { echo 'FAIL: the cannot-verify target root rollback lacks the named tool-side reason' >&2; printf '%s\n' "$target_root_cv" >&2; exit 1; }
grep -Fq 'nothing was changed.' <<<"$target_root_cv" \
    || { echo 'FAIL: the cannot-verify target root rollback lacks the untouched-state evidence' >&2; printf '%s\n' "$target_root_cv" >&2; exit 1; }
if grep -Fq 'ROLLBACK_RESULT=SUCCESS' <<<"$target_root_cv"; then
    echo 'FAIL: the cannot-verify target root rollback emitted the SUCCESS marker' >&2
    exit 1
fi
if find "$sandbox/top" -maxdepth 1 -name '@rollback-*' | grep -q .; then
    echo 'FAIL: the cannot-verify target root rollback left staging names behind' >&2
    exit 1
fi

# The target plan's honest nested-child line (PLAN_OK still emitted — the
# transaction is what fails closed).
build_damaged_target_fixture
: > "$sandbox/commands.log"
target_plan_cv="$(run_target_snapshot_harness "$target_code
export FAKE_SUBVOL_LIST_DEGRADED_PATHS=\"$sandbox/top\"
run_snapshots plan 1")"
grep -Fq 'PLAN_OK=1' <<<"$target_plan_cv" \
    || { echo 'FAIL: the cannot-verify target root plan did not pass' >&2; printf '%s\n' "$target_plan_cv" >&2; exit 1; }
grep -Fq 'Nested @/.snapshots child subvolume: could not be verified (the btrfs tool failed); the rollback re-verifies it before the swap.' <<<"$target_plan_cv" \
    || { echo 'FAIL: the degraded target root plan lacks the honest nested-child line' >&2; printf '%s\n' "$target_plan_cv" >&2; exit 1; }

# The host plan's other-children refusal fails closed on the degraded list.
build_nested_fixture
: > "$sandbox/commands.log"
if host_plan_cv="$(run_harness "FAKE_NESTED_CHILD_RC=2; run_host_snapshots plan 1" 2>&1)"; then
    echo 'FAIL: the cannot-verify host plan (other children) was accepted' >&2
    printf '%s\n' "$host_plan_cv" >&2
    exit 1
fi
grep -Fq 'reason:btrfs-tool-cannot-execute' <<<"$host_plan_cv" \
    || { echo 'FAIL: the cannot-verify host plan lacks the named tool-side reason' >&2; printf '%s\n' "$host_plan_cv" >&2; exit 1; }
grep -Fq 'cannot verify the root'"'"'s nested-child state' <<<"$host_plan_cv" \
    || { echo 'FAIL: the cannot-verify host plan lacks the nested-child refusal wording' >&2; printf '%s\n' "$host_plan_cv" >&2; exit 1; }
if grep -Fq 'PLAN_OK=1' <<<"$host_plan_cv"; then
    echo 'FAIL: the cannot-verify host plan emitted PLAN_OK=1' >&2
    exit 1
fi

# The capability gate refuses with the tool-side reason on the degraded list.
cap_cv="$(FAKE_BTRFS_LIST_RC=126 run_safe_set_harness 'host_snapshot_rollback_unavailable_reason' 2>&1 || true)"
grep -Fq 'reason:btrfs-tool-cannot-execute' <<<"$cap_cv" \
    || { echo 'FAIL: the degraded capability gate did not refuse with the tool-side reason' >&2; printf '%s\n' "$cap_cv" >&2; exit 1; }

# The evidence line and the inspect line name the cannot-verify state.
ev_a="$(FAKE_SUBVOLUME_LIST=$'ID 256 gen 1 top level 5 path @/.snapshots' \
    run_safe_set_harness 'host_snapshot_rollback_evidence')"
grep -Fq '@/.snapshots (nested; migration supported)' <<<"$ev_a" \
    || { echo 'FAIL: the clean evidence line lost the nested label' >&2; printf '%s\n' "$ev_a" >&2; exit 1; }
ev_b="$(FAKE_BTRFS_LIST_RC=126 run_safe_set_harness 'host_snapshot_rollback_evidence')"
grep -Fq '@/.snapshots (nested state could not be verified)' <<<"$ev_b" \
    || { echo 'FAIL: the degraded evidence line lacks the unverifiable label' >&2; printf '%s\n' "$ev_b" >&2; exit 1; }
inspect_a="$(FAKE_SUBVOLUME_LIST=$'ID 256 gen 1 top level 5 path @/.snapshots' \
    run_safe_set_harness 'host_snapshot_resolve_target() { printf "/some/snap\n"; }; host_inspect_snapshot some-name' 2>&1 || true)"
grep -Fq 'Nested @/.snapshots child subvolume: present (migrated into the promoted @)' <<<"$inspect_a" \
    || { echo 'FAIL: the clean inspect lost the nested-child present line' >&2; printf '%s\n' "$inspect_a" >&2; exit 1; }
inspect_b="$(FAKE_BTRFS_LIST_RC=126 \
    run_safe_set_harness 'host_snapshot_resolve_target() { printf "/some/snap\n"; }; host_inspect_snapshot some-name' 2>&1 || true)"
grep -Fq 'Nested @/.snapshots child subvolume: could not be verified (the btrfs tool failed)' <<<"$inspect_b" \
    || { echo 'FAIL: the degraded inspect lacks the honest cannot-verify line' >&2; printf '%s\n' "$inspect_b" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 4p. S16-1 (the staged-state probe's cannot-verify class): the probe is
#     THREE-WAY — rc 0 the proven staged state, rc 1 only the PROVEN
#     not-staged state, rc 2 the cannot-verify verdict when the btrfs tool
#     degrades mid-probe (the get-default/list exec-failing, 126 — never a
#     false not-staged claim).  A: the healthy staged shape and the healthy
#     not-staged shape; B: the degraded list and the degraded get-default.
# ---------------------------------------------------------------------------
build_staged_probe_fixture() {
    local top="$sandbox/top"
    rm -rf -- "$top"
    mkdir -p "$top/@/etc" "$top/@rollback-before-20261206-120000/etc"
    : > "$top/@/etc/os-release"
    : > "$top/@rollback-before-20261206-120000/etc/os-release"
}

staged_probe_env="SNAPSHOT_TOP=\"$sandbox/top\"; export FAKE_RUNNING_PATH=\"@rollback-before-20261206-120000\"; export FAKE_DEFAULT_LINE=\"ID 200 gen 1 top level 5 path @\"; export FAKE_SUBVOLUME_LIST=\"ID 200 gen 1 top level 5 path @\""

build_staged_probe_fixture
staged_a1="$(run_harness "$staged_probe_env; _rc=0; host_snapshot_staged_state || _rc=\$?; printf 'STAGED_RC=%s\n' \"\$_rc\"; printf 'STAGED_PROMOTED=%s\n' \"\${SNAPSHOT_STAGED_PROMOTED_NAME:-unset}\"")"
grep -Fqx 'STAGED_RC=0' <<<"$staged_a1" \
    || { echo 'FAIL: the healthy staged shape was not classified staged' >&2; printf '%s\n' "$staged_a1" >&2; exit 1; }
grep -Fqx 'STAGED_PROMOTED=@' <<<"$staged_a1" \
    || { echo 'FAIL: the healthy staged shape did not resolve the promoted name' >&2; printf '%s\n' "$staged_a1" >&2; exit 1; }

build_staged_probe_fixture
staged_a2="$(run_harness "SNAPSHOT_TOP=\"$sandbox/top\"; _rc=0; host_snapshot_staged_state || _rc=\$?; printf 'STAGED_RC=%s\n' \"\$_rc\"; printf 'STAGED_PROMOTED=%s\n' \"\${SNAPSHOT_STAGED_PROMOTED_NAME:-unset}\"")"
grep -Fqx 'STAGED_RC=1' <<<"$staged_a2" \
    || { echo 'FAIL: the healthy not-staged shape was not classified proven-not-staged' >&2; printf '%s\n' "$staged_a2" >&2; exit 1; }
grep -Fqx 'STAGED_PROMOTED=unset' <<<"$staged_a2" \
    || { echo 'FAIL: the not-staged shape recorded a promoted name' >&2; printf '%s\n' "$staged_a2" >&2; exit 1; }

build_staged_probe_fixture
staged_b1="$(run_harness "$staged_probe_env; export FAKE_SUBVOL_LIST_DEGRADED_PATHS=\"$sandbox/top\"; _rc=0; host_snapshot_staged_state || _rc=\$?; printf 'STAGED_RC=%s\n' \"\$_rc\"")"
grep -Fqx 'STAGED_RC=2' <<<"$staged_b1" \
    || { echo 'FAIL: a degraded staged-state list was not classified cannot-verify' >&2; printf '%s\n' "$staged_b1" >&2; exit 1; }

build_staged_probe_fixture
staged_b2="$(run_harness "$staged_probe_env; export FAKE_GET_DEFAULT_DEGRADED=1; _rc=0; host_snapshot_staged_state || _rc=\$?; printf 'STAGED_RC=%s\n' \"\$_rc\"")"
grep -Fqx 'STAGED_RC=2' <<<"$staged_b2" \
    || { echo 'FAIL: a degraded staged-state get-default was not classified cannot-verify' >&2; printf '%s\n' "$staged_b2" >&2; exit 1; }

# The root-name resolution propagates the class: the healthy staged shape
# resolves the PROMOTED name; the degraded probe refuses (rc 2) without
# misattributing the running undo name as the canonical root.
build_staged_probe_fixture
staged_c1="$(run_harness "$staged_probe_env; _rc=0; host_snapshot_detect_root_name || _rc=\$?; printf 'DETECT_RC=%s\n' \"\$_rc\"; printf 'ROOT_NAME=%s\n' \"\${SNAPSHOT_ROOT_NAME:-unset}\"")"
grep -Fqx 'DETECT_RC=0' <<<"$staged_c1" \
    || { echo 'FAIL: the healthy staged detection did not resolve' >&2; printf '%s\n' "$staged_c1" >&2; exit 1; }
grep -Fqx 'ROOT_NAME=@' <<<"$staged_c1" \
    || { echo 'FAIL: the healthy staged detection did not resolve the promoted name' >&2; printf '%s\n' "$staged_c1" >&2; exit 1; }

build_staged_probe_fixture
staged_c2="$(run_harness "$staged_probe_env; export FAKE_SUBVOL_LIST_DEGRADED_PATHS=\"$sandbox/top\"; _rc=0; host_snapshot_detect_root_name || _rc=\$?; printf 'DETECT_RC=%s\n' \"\$_rc\"; printf 'ROOT_NAME=%s\n' \"\${SNAPSHOT_ROOT_NAME:-unset}\"")"
grep -Fqx 'DETECT_RC=2' <<<"$staged_c2" \
    || { echo 'FAIL: the degraded staged detection did not refuse with rc 2' >&2; printf '%s\n' "$staged_c2" >&2; exit 1; }
grep -Fqx 'ROOT_NAME=unset' <<<"$staged_c2" \
    || { echo 'FAIL: the degraded staged detection misattributed the running undo name' >&2; printf '%s\n' "$staged_c2" >&2; exit 1; }

# The consumers fail closed with the named tool-side reason, never the
# root-blamed refusal or the false not-staged claim.
build_nested_fixture
if staged_plan="$(run_harness 'host_snapshot_staged_state() { return 2; }; run_host_snapshots plan 1' 2>&1)"; then
    echo 'FAIL: the cannot-verify staged plan was accepted' >&2
    printf '%s\n' "$staged_plan" >&2
    exit 1
fi
grep -Fq 'reason:btrfs-tool-cannot-execute' <<<"$staged_plan" \
    || { echo 'FAIL: the cannot-verify staged plan lacks the named tool-side reason' >&2; printf '%s\n' "$staged_plan" >&2; exit 1; }
grep -Fq 'cannot verify the root'"'"'s staged state' <<<"$staged_plan" \
    || { echo 'FAIL: the cannot-verify staged plan lacks the staged-state refusal wording' >&2; printf '%s\n' "$staged_plan" >&2; exit 1; }
if grep -Fq 'not a top-level root subvolume name' <<<"$staged_plan"; then
    echo 'FAIL: the cannot-verify staged plan emitted the root-blamed refusal' >&2
    exit 1
fi

staged_cap="$(run_harness 'host_snapshot_staged_state() { return 2; }; host_snapshot_rollback_unavailable_reason' 2>&1 || true)"
grep -Fq 'reason:btrfs-tool-cannot-execute' <<<"$staged_cap" \
    || { echo 'FAIL: the cannot-verify staged capability did not name the tool-side reason' >&2; printf '%s\n' "$staged_cap" >&2; exit 1; }

build_staged_probe_fixture
if staged_cancel="$(run_harness "SNAPSHOT_TOP=\"$sandbox/top\"; host_snapshot_staged_state() { return 2; }; host_rollback_cancel \"\"" 2>&1)"; then
    echo 'FAIL: the cannot-verify staged cancel reported success' >&2
    printf '%s\n' "$staged_cancel" >&2
    exit 1
fi
grep -Fq 'reason:btrfs-tool-cannot-execute' <<<"$staged_cancel" \
    || { echo 'FAIL: the cannot-verify staged cancel lacks the named tool-side reason' >&2; printf '%s\n' "$staged_cancel" >&2; exit 1; }
if grep -Fq 'HOST_ROLLBACK_CANCEL_RESULT=NOT_STAGED' <<<"$staged_cancel"; then
    echo 'FAIL: the cannot-verify staged cancel emitted the false NOT_STAGED claim' >&2
    exit 1
fi
# The healthy staged shape still reaches the staged cancel flow (the B).
build_staged_probe_fixture
staged_cancel_b="$(run_harness "SNAPSHOT_TOP=\"$sandbox/top\"; host_snapshot_staged_state() { SNAPSHOT_STAGED_RUNNING_NAME=\"@rollback-before-20261206-120000\"; SNAPSHOT_STAGED_PROMOTED_NAME=\"@\"; return 0; }; confirm_host_rollback_cancel() { return 1; }; host_rollback_cancel \"\"" 2>&1)"
grep -Fq 'HOST_ROLLBACK_CANCEL_RESULT=DECLINED' <<<"$staged_cancel_b" \
    || { echo 'FAIL: the healthy staged cancel did not reach the staged decline flow' >&2; printf '%s\n' "$staged_cancel_b" >&2; exit 1; }

# S16 follow-up (the T10-D2 guard on the cancel's already-un-staged check):
# A degraded default-name list read on a healthy not-staged host is the
# named tool-side refusal — never the raw 126 death and never the false
# NOT_STAGED/ALREADY_UNSTAGED claim (A); the healthy check still resolves
# the honest NOT_STAGED (B).
build_staged_probe_fixture
if cancel_already_a="$(run_harness "SNAPSHOT_TOP=\"$sandbox/top\"; export FAKE_SUBVOL_LIST_DEGRADED_PATHS=\"$sandbox/top\"; host_rollback_cancel \"\"" 2>&1)"; then
    echo 'FAIL: the degraded already-un-staged cancel reported success' >&2
    printf '%s\n' "$cancel_already_a" >&2
    exit 1
fi
grep -Fq 'reason:btrfs-tool-cannot-execute' <<<"$cancel_already_a" \
    || { echo 'FAIL: the degraded already-un-staged cancel lacks the named tool-side reason' >&2; printf '%s\n' "$cancel_already_a" >&2; exit 1; }
grep -Fq 'cannot verify the already-un-staged state' <<<"$cancel_already_a" \
    || { echo 'FAIL: the degraded already-un-staged cancel lacks the honest refusal wording' >&2; printf '%s\n' "$cancel_already_a" >&2; exit 1; }
if grep -Fq 'HOST_ROLLBACK_CANCEL_RESULT=NOT_STAGED' <<<"$cancel_already_a" \
    || grep -Fq 'HOST_ROLLBACK_CANCEL_RESULT=ALREADY_UNSTAGED' <<<"$cancel_already_a"; then
    echo 'FAIL: the degraded already-un-staged cancel emitted a state claim it could not prove' >&2
    exit 1
fi

build_staged_probe_fixture
cancel_already_b="$(run_harness "SNAPSHOT_TOP=\"$sandbox/top\"; host_rollback_cancel \"\"" 2>&1)"
grep -Fq 'HOST_ROLLBACK_CANCEL_RESULT=NOT_STAGED' <<<"$cancel_already_b" \
    || { echo 'FAIL: the healthy not-staged cancel lost the honest NOT_STAGED outcome' >&2; printf '%s\n' "$cancel_already_b" >&2; exit 1; }
if grep -Fq 'HOST_ROLLBACK_CANCEL_RESULT=ALREADY_UNSTAGED' <<<"$cancel_already_b"; then
    echo 'FAIL: the healthy not-staged cancel falsely claimed already-un-staged' >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# 4p-r232. Round 232 (the phantom-banner invariant, the user's 0.2.31
#     finding): the read-only banner probe (host_snapshot_staged_state_probe)
#     renders `staged` ONLY from the helper's OWN live evidence, never from a
#     persisted staged-source record alone — a stale record (a rollback that
#     an out-of-band un-stage already resolved) with a live root/home that
#     proves not-staged reports `none` (no phantom "will start snapshot N"
#     banner) and clears the stale record (the idempotent cross-check, no
#     scope mutation).  The B control proves the genuinely-staged shape still
#     renders `staged` with the recorded id and keeps the record (never an
#     unconditional clear).
# ---------------------------------------------------------------------------
build_staged_probe_fixture
mkdir -p "$sandbox/state"
printf '1942\n' > "$sandbox/state/staged-rollback-source._dev_test-root"
printf '7\n'    > "$sandbox/state/staged-rollback-source._dev_test-root.home"
banner_stale="$(run_harness 'RUNNING_HOST_MODE=1; ROOT_CANONICAL=/dev/test-root; SNAPSHOT_TOP="'"$sandbox/top"'"; host_snapshot_staged_state_probe')"
grep -Fqx 'HOST_ROOT_STAGED_STATE=none' <<<"$banner_stale" \
    || { echo 'FAIL: a stale root staged-source record drove a phantom staged banner' >&2; printf '%s\n' "$banner_stale" >&2; exit 1; }
grep -Fqx 'HOST_ROOT_STAGED_RECORD=stale-cleared' <<<"$banner_stale" \
    || { echo 'FAIL: the banner probe did not clear the stale root staged-source record' >&2; printf '%s\n' "$banner_stale" >&2; exit 1; }
grep -Fqx 'HOST_HOME_STAGED_STATE=none' <<<"$banner_stale" \
    || { echo 'FAIL: a stale home staged-source record drove a phantom staged banner' >&2; printf '%s\n' "$banner_stale" >&2; exit 1; }
grep -Fqx 'HOST_HOME_STAGED_RECORD=stale-cleared' <<<"$banner_stale" \
    || { echo 'FAIL: the banner probe did not clear the stale home staged-source record' >&2; printf '%s\n' "$banner_stale" >&2; exit 1; }
if grep -Fq 'HOST_ROOT_STAGED_STATE=staged' <<<"$banner_stale" \
    || grep -Fq 'HOST_HOME_STAGED_STATE=staged' <<<"$banner_stale"; then
    echo 'FAIL: the banner probe re-claimed a staged state from a stale record alone' >&2
    exit 1
fi
[[ ! -e "$sandbox/state/staged-rollback-source._dev_test-root" ]] \
    || { echo 'FAIL: the stale root staged-source record was not removed from disk' >&2; exit 1; }
[[ ! -e "$sandbox/state/staged-rollback-source._dev_test-root.home" ]] \
    || { echo 'FAIL: the stale home staged-source record was not removed from disk' >&2; exit 1; }

# B control: a genuinely-staged root + record still renders staged with the
# recorded id, and the record survives (never an unconditional clear).
build_staged_probe_fixture
mkdir -p "$sandbox/state"
printf '1942\n' > "$sandbox/state/staged-rollback-source._dev_test-root"
banner_staged="$(run_harness "$staged_probe_env; ROOT_CANONICAL=/dev/test-root; host_snapshot_staged_state_probe")"
grep -Fqx 'HOST_ROOT_STAGED_STATE=staged' <<<"$banner_staged" \
    || { echo 'FAIL: a genuinely-staged root + record was not reported staged by the banner probe' >&2; printf '%s\n' "$banner_staged" >&2; exit 1; }
grep -Fqx 'HOST_ROOT_STAGED_SNAPSHOT_ID=1942' <<<"$banner_staged" \
    || { echo 'FAIL: the staged banner did not name the recorded source id' >&2; printf '%s\n' "$banner_staged" >&2; exit 1; }
[[ -e "$sandbox/state/staged-rollback-source._dev_test-root" ]] \
    || { echo 'FAIL: the banner probe cleared a genuinely-staged record' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 4q. S16-12 + S16-9b (the T10-D2 guard on the two remaining plan bodies):
#     a degraded snapshot-path `subvolume show` renders the honest
#     metadata-unavailable marker and the plan STILL completes with
#     PLAN_OK=1 (never the raw 126 death).  A: the degraded shape; B: the
#     healthy shape.  The host root plan, the host home plan (the shared
#     body) and the target home plan (the shared body's twin).
# ---------------------------------------------------------------------------
build_nested_fixture
s16_12_a="$(run_harness "snapshot_find_path() { printf '%s\n' \"$sandbox/top/@/.snapshots/1/snapshot\"; }; snapshot_root_valid() { return 0; }; export FAKE_SUBVOL_SHOW_DEGRADED_PATHS=\"$sandbox/top/@/.snapshots/1/snapshot\"; run_host_snapshots plan 1")"
grep -Fq 'PLAN_OK=1' <<<"$s16_12_a" \
    || { echo 'FAIL: the degraded host root plan did not complete with PLAN_OK=1' >&2; printf '%s\n' "$s16_12_a" >&2; exit 1; }
grep -Fq 'Created: unavailable (btrfs metadata unavailable)' <<<"$s16_12_a" \
    || { echo 'FAIL: the degraded host root plan lacks the Created metadata-unavailable marker' >&2; printf '%s\n' "$s16_12_a" >&2; exit 1; }
if grep -Fq 'Created: 2026-' <<<"$s16_12_a"; then
    echo 'FAIL: the degraded host root plan printed a real Created line' >&2
    exit 1
fi

build_nested_fixture
s16_12_b="$(run_harness 'run_host_snapshots plan 1')"
grep -Fq 'PLAN_OK=1' <<<"$s16_12_b" \
    || { echo 'FAIL: the healthy host root plan did not complete with PLAN_OK=1' >&2; printf '%s\n' "$s16_12_b" >&2; exit 1; }
grep -Fq 'Created: 2026-09-20 12:00:00 +0000' <<<"$s16_12_b" \
    || { echo 'FAIL: the healthy host root plan lost the Created line' >&2; printf '%s\n' "$s16_12_b" >&2; exit 1; }

build_home_host_fixture
s16_9b_a="$(run_harness "$home_rollback_env; snapshot_find_home_path() { printf '%s\n' \"$sandbox/top/@home/.snapshots/2/snapshot\"; }; export FAKE_SUBVOL_SHOW_DEGRADED_PATHS=\"$sandbox/top/@home/.snapshots/2/snapshot\"; run_host_snapshots plan --scope home 2")"
grep -Fq 'PLAN_OK=1' <<<"$s16_9b_a" \
    || { echo 'FAIL: the degraded host home plan did not complete with PLAN_OK=1' >&2; printf '%s\n' "$s16_9b_a" >&2; exit 1; }
grep -Fq 'Created: unavailable (btrfs metadata unavailable)' <<<"$s16_9b_a" \
    || { echo 'FAIL: the degraded host home plan lacks the Created metadata-unavailable marker' >&2; printf '%s\n' "$s16_9b_a" >&2; exit 1; }
grep -Fq 'Migrate the nested @home/.snapshots child' <<<"$s16_9b_a" \
    || { echo 'FAIL: the degraded host home plan lost the healthy store step' >&2; printf '%s\n' "$s16_9b_a" >&2; exit 1; }

build_home_host_fixture
s16_9b_b="$(run_harness "$home_rollback_env; run_host_snapshots plan --scope home 2")"
grep -Fq 'PLAN_OK=1' <<<"$s16_9b_b" \
    || { echo 'FAIL: the healthy host home plan did not complete with PLAN_OK=1' >&2; printf '%s\n' "$s16_9b_b" >&2; exit 1; }
grep -Fq 'Created: 2026-09-20 12:00:00 +0000' <<<"$s16_9b_b" \
    || { echo 'FAIL: the healthy host home plan lost the Created line' >&2; printf '%s\n' "$s16_9b_b" >&2; exit 1; }

build_target_home_fixture
s16_9b_t="$(run_target_snapshot_harness "$target_code
$target_home_env; snapshot_find_home_path() { printf '%s\n' \"$sandbox/top/@home/.snapshots/2/snapshot\"; }; export FAKE_SUBVOL_SHOW_DEGRADED_PATHS=\"$sandbox/top/@home/.snapshots/2/snapshot\"; run_snapshots plan --scope home 2")"
grep -Fq 'PLAN_OK=1' <<<"$s16_9b_t" \
    || { echo 'FAIL: the degraded target home plan did not complete with PLAN_OK=1' >&2; printf '%s\n' "$s16_9b_t" >&2; exit 1; }
grep -Fq 'Created: unavailable (btrfs metadata unavailable)' <<<"$s16_9b_t" \
    || { echo 'FAIL: the degraded target home plan lacks the Created metadata-unavailable marker' >&2; printf '%s\n' "$s16_9b_t" >&2; exit 1; }

# ---------------------------------------------------------------------------
# Round 235 (the stale rollback-staging cleanup): the undo-point delete arm.
# A provably-safe stale staging name deletes (CONFIRM accepted) with the
# ABSENT re-enumeration proof; a decline changes nothing; the CURRENT (newest)
# preserved undo refuses with the D6 reason; a residue the re-enumeration
# still lists fails closed; a cannot-verify tool state refuses honestly.
# ---------------------------------------------------------------------------
build_undo_delete_fixture() {
    local top="$sandbox/top"
    rm -rf -- "$top" "${sandbox:?}/home" "${sandbox:?}/etc-snapper"
    mkdir -p "$top/@/etc" "$top/@/.snapshots/1/snapshot/etc" \
        "$sandbox/home"/.snapshots/7/snapshot
    printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$top/@/etc/os-release"
    printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$top/@/etc/fstab"
    printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$top/@/.snapshots/1/snapshot/etc/os-release"
    cat > "$top/@/.snapshots/1/info.xml" <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>root store snapshot</description>
</snapshot>
XML
    cat > "$sandbox/home"/.snapshots/7/info.xml <<'XML'
<?xml version="1.0"?>
<snapshot>
  <type>single</type>
  <description>home store snapshot (home scope)</description>
</snapshot>
XML
    # Two root undo points: the older (20261203) is the provably-safe stale
    # name; the newer (20261204) is the D6-protected current undo point.  Each
    # carries a valid root so the label proof succeeds (the classification is
    # driven for real — never a stub).
    mkdir -p "$top/@rollback-before-20261203-101010/etc" \
             "$top/@rollback-before-20261204-121212/etc"
    printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$top/@rollback-before-20261203-101010/etc/os-release"
    printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$top/@rollback-before-20261203-101010/etc/fstab"
    printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$top/@rollback-before-20261204-121212/etc/os-release"
    printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$top/@rollback-before-20261204-121212/etc/fstab"
}

# R235-1: the provably-safe stale name deletes — accepted CONFIRM, the older
# undo gone (the ABSENT re-enumeration proves it), the newer current undo kept.
build_undo_delete_fixture
undo_delete_accept="$(run_harness 'run_host_snapshots delete @rollback-before-20261203-101010')"
grep -Fq 'SNAPSHOT_DELETE_RESULT_UNDO=SUCCESS' <<<"$undo_delete_accept" \
    || { echo 'FAIL: the stale undo delete did not succeed' >&2; printf '%s\n' "$undo_delete_accept" >&2; exit 1; }
grep -Fq 'SNAPSHOT_DELETE_OUTCOME=@rollback-before-20261203-101010:deleted' <<<"$undo_delete_accept" \
    || { echo 'FAIL: the stale undo delete did not emit the deleted outcome' >&2; printf '%s\n' "$undo_delete_accept" >&2; exit 1; }
[[ ! -e "$sandbox/top/@rollback-before-20261203-101010" ]] \
    || { echo 'FAIL: the stale undo subvolume survived the accepted delete' >&2; exit 1; }
[[ -e "$sandbox/top/@rollback-before-20261204-121212" ]] \
    || { echo 'FAIL: the accepted delete removed the current undo point' >&2; exit 1; }

# R235-2: the decline changes nothing (per-action, never an abort).
build_undo_delete_fixture
undo_delete_decline="$(run_harness 'confirm_snapshot_undo_delete() { return 1; }; run_host_snapshots delete @rollback-before-20261203-101010')"
grep -Fq 'SNAPSHOT_DELETE_RESULT_UNDO=DECLINED' <<<"$undo_delete_decline" \
    || { echo 'FAIL: the stale undo delete decline was not reported' >&2; printf '%s\n' "$undo_delete_decline" >&2; exit 1; }
[[ -e "$sandbox/top/@rollback-before-20261203-101010" ]] \
    || { echo 'FAIL: the declined delete still removed the stale undo subvolume' >&2; exit 1; }

# R235-3: the current (newest) preserved undo refuses with the D6 reason.
build_undo_delete_fixture
undo_delete_current="$(run_harness 'run_host_snapshots delete @rollback-before-20261204-121212' 2>&1 || true)"
grep -Fq 'reason:snapshot-delete-current-undo' <<<"$undo_delete_current" \
    || { echo 'FAIL: the current undo delete did not refuse with the D6 reason' >&2; printf '%s\n' "$undo_delete_current" >&2; exit 1; }
grep -Fq 'SNAPSHOT_DELETE_OUTCOME=@rollback-before-20261204-121212:failed' <<<"$undo_delete_current" \
    || { echo 'FAIL: the current undo refusal outcome is missing' >&2; printf '%s\n' "$undo_delete_current" >&2; exit 1; }
[[ -e "$sandbox/top/@rollback-before-20261204-121212" ]] \
    || { echo 'FAIL: the current undo subvolume was deleted despite the refusal' >&2; exit 1; }

# R235-4: a residue the re-enumeration still lists fails closed (the delete
# reported success but the subvolume survived — the round-74/75 discipline).
build_undo_delete_fixture
undo_delete_residue="$(run_harness 'export FAKE_BTRFS_DELETE_KEEP=1; run_host_snapshots delete @rollback-before-20261203-101010' 2>&1 || true)"
grep -Fq 'reason:snapshot-delete-undo-verify-failed' <<<"$undo_delete_residue" \
    || { echo 'FAIL: the residue delete did not fail closed with the verify reason' >&2; printf '%s\n' "$undo_delete_residue" >&2; exit 1; }
[[ -e "$sandbox/top/@rollback-before-20261203-101010" ]] \
    || { echo 'FAIL: the residue delete removed the subvolume it could not verify' >&2; exit 1; }

# R235-5: a cannot-verify tool state refuses honestly (a degraded subvolume
# proof on the newest undo -> the fail-closed state, nothing deletable).
build_undo_delete_fixture
undo_delete_cannot="$(run_harness "export FAKE_SUBVOL_SHOW_DEGRADED_PATHS=\"$sandbox/top/@rollback-before-20261204-121212\"; run_host_snapshots delete @rollback-before-20261203-101010" 2>&1 || true)"
grep -Fq 'reason:snapshot-delete-cannot-verify' <<<"$undo_delete_cannot" \
    || { echo 'FAIL: the cannot-verify delete did not refuse honestly' >&2; printf '%s\n' "$undo_delete_cannot" >&2; exit 1; }
[[ -e "$sandbox/top/@rollback-before-20261203-101010" ]] \
    || { echo 'FAIL: the cannot-verify delete still removed the stale undo' >&2; exit 1; }

# ---------------------------------------------------------------------------
# Round 236 (the home-undo cleanup): the /home undo-point delete arm.  The
# stale /home undo points (top-level `<home>-rollback-before-*`, siblings of
# the root and /home subvolumes — never inside the home snapshot store) are
# deleted through the top-level undo arm with the SAME D1/D6 discipline: the
# provably-safe stale name deletes (CONFIRM accepted) with the ABSENT
# re-enumeration proof; a decline changes nothing; the CURRENT (newest) /home
# undo refuses with the home D6 reason; a residue fails closed; a
# cannot-verify tool state refuses honestly.  BOTH scopes (host + target).
# ---------------------------------------------------------------------------
build_home_undo_delete_fixture() {
    build_home_host_fixture
    local top="$sandbox/top"
    # Two /home undo points: the older (20261203) is the provably-safe stale
    # name; the newer (20261204) is the D6-protected current /home undo point.
    mkdir -p "$top/@home-rollback-before-20261203-101010" \
             "$top/@home-rollback-before-20261204-121212"
}

# R236-H1: the stale /home undo deletes — accepted CONFIRM, the older undo
# gone (the ABSENT re-enumeration proves it), the newer current /home undo kept.
build_home_undo_delete_fixture
home_undo_accept="$(run_harness "$home_rollback_env; run_host_snapshots delete --scope home @home-rollback-before-20261203-101010")"
grep -Fq 'SNAPSHOT_DELETE_RESULT_UNDO=SUCCESS' <<<"$home_undo_accept" \
    || { echo 'FAIL: the stale /home undo delete did not succeed' >&2; printf '%s\n' "$home_undo_accept" >&2; exit 1; }
grep -Fq 'SNAPSHOT_DELETE_OUTCOME=@home-rollback-before-20261203-101010:deleted' <<<"$home_undo_accept" \
    || { echo 'FAIL: the stale /home undo delete did not emit the deleted outcome' >&2; printf '%s\n' "$home_undo_accept" >&2; exit 1; }
[[ ! -e "$sandbox/top/@home-rollback-before-20261203-101010" ]] \
    || { echo 'FAIL: the stale /home undo subvolume survived the accepted delete' >&2; exit 1; }
[[ -e "$sandbox/top/@home-rollback-before-20261204-121212" ]] \
    || { echo 'FAIL: the accepted /home undo delete removed the current undo point' >&2; exit 1; }

# R236-H2: the /home undo decline changes nothing (per-action, never an abort).
build_home_undo_delete_fixture
home_undo_decline="$(run_harness "$home_rollback_env; confirm_snapshot_undo_delete() { return 1; }; run_host_snapshots delete --scope home @home-rollback-before-20261203-101010")"
grep -Fq 'SNAPSHOT_DELETE_RESULT_UNDO=DECLINED' <<<"$home_undo_decline" \
    || { echo 'FAIL: the /home undo delete decline was not reported' >&2; printf '%s\n' "$home_undo_decline" >&2; exit 1; }
[[ -e "$sandbox/top/@home-rollback-before-20261203-101010" ]] \
    || { echo 'FAIL: the declined /home undo delete still removed the stale undo subvolume' >&2; exit 1; }

# R236-H3: the current (newest) /home undo refuses with the home D6 reason.
build_home_undo_delete_fixture
home_undo_current="$(run_harness "$home_rollback_env; run_host_snapshots delete --scope home @home-rollback-before-20261204-121212" 2>&1 || true)"
grep -Fq 'reason:snapshot-delete-current-home-undo' <<<"$home_undo_current" \
    || { echo 'FAIL: the current /home undo delete did not refuse with the home D6 reason' >&2; printf '%s\n' "$home_undo_current" >&2; exit 1; }
grep -Fq 'SNAPSHOT_DELETE_OUTCOME=@home-rollback-before-20261204-121212:failed' <<<"$home_undo_current" \
    || { echo 'FAIL: the current /home undo refusal outcome is missing' >&2; printf '%s\n' "$home_undo_current" >&2; exit 1; }
[[ -e "$sandbox/top/@home-rollback-before-20261204-121212" ]] \
    || { echo 'FAIL: the current /home undo subvolume was deleted despite the refusal' >&2; exit 1; }

# R236-H4: a /home undo residue the re-enumeration still lists fails closed.
build_home_undo_delete_fixture
home_undo_residue="$(run_harness "$home_rollback_env; export FAKE_BTRFS_DELETE_KEEP=1; run_host_snapshots delete --scope home @home-rollback-before-20261203-101010" 2>&1 || true)"
grep -Fq 'reason:snapshot-delete-undo-verify-failed' <<<"$home_undo_residue" \
    || { echo 'FAIL: the /home undo residue delete did not fail closed with the verify reason' >&2; printf '%s\n' "$home_undo_residue" >&2; exit 1; }
[[ -e "$sandbox/top/@home-rollback-before-20261203-101010" ]] \
    || { echo 'FAIL: the /home undo residue delete removed the subvolume it could not verify' >&2; exit 1; }

# R236-H5: a cannot-verify tool state refuses honestly (a degraded subvolume
# proof on the newest /home undo -> the fail-closed state, nothing deletable).
build_home_undo_delete_fixture
home_undo_cannot="$(run_harness "$home_rollback_env; export FAKE_SUBVOL_SHOW_DEGRADED_PATHS=\"$sandbox/top/@home-rollback-before-20261204-121212\"; run_host_snapshots delete --scope home @home-rollback-before-20261203-101010" 2>&1 || true)"
grep -Fq 'reason:snapshot-delete-cannot-verify' <<<"$home_undo_cannot" \
    || { echo 'FAIL: the cannot-verify /home undo delete did not refuse honestly' >&2; printf '%s\n' "$home_undo_cannot" >&2; exit 1; }
[[ -e "$sandbox/top/@home-rollback-before-20261203-101010" ]] \
    || { echo 'FAIL: the cannot-verify /home undo delete still removed the stale undo' >&2; exit 1; }

# ---------------------------------------------------------------------------
# Round 241 (the round-39 home-scope adjacent): the ROOT delete verb must
# classify a home-undo name as HOME and refuse it with the named home reason.
# The pre-round-241 shape let a @home-rollback-before-* name ride the ROOT
# classification (a wrong-arm delete when a newer root undo out-stamped it);
# now the batch resolves the home scope through the SAME single source (the
# fstab + store ladder) and refuses the home-undo name on the root arm.
# ---------------------------------------------------------------------------
build_home_undo_delete_fixture
root_verb_home_undo="$(run_harness "$home_rollback_env; run_host_snapshots delete @home-rollback-before-20261203-101010" 2>&1 || true)"
grep -Fq 'reason:snapshot-delete-home-undo' <<<"$root_verb_home_undo" \
    || { echo 'FAIL: the ROOT verb did not refuse a home-undo name with the home reason' >&2; printf '%s\n' "$root_verb_home_undo" >&2; exit 1; }
grep -Fq 'SNAPSHOT_DELETE_OUTCOME=@home-rollback-before-20261203-101010:failed' <<<"$root_verb_home_undo" \
    || { echo 'FAIL: the ROOT verb home-undo refusal outcome is missing' >&2; printf '%s\n' "$root_verb_home_undo" >&2; exit 1; }
[[ -e "$sandbox/top/@home-rollback-before-20261203-101010" ]] \
    || { echo 'FAIL: the ROOT verb deleted a home-undo name instead of refusing it' >&2; exit 1; }

# ---------------------------------------------------------------------------
# Round 242 (the round-42 home-verb symmetric gap): the HOME delete verb must
# classify a ROOT-undo name as ROOT and refuse it with the named root reason —
# the reverse of the round-241 root-verb refusal.  A stale root-undo name
# passed to --scope home must never classify deletable and delete through the
# home arm's top-level delete.
# ---------------------------------------------------------------------------
build_home_verb_root_undo_fixture() {
    build_home_host_fixture
    local top="$sandbox/top"
    # The stale ROOT undo point (the provably-safe shape).  The home scope
    # resolves through the same fstab+store ladder (the round-241 single
    # source) so the batch classifies the name against the REAL root name.
    mkdir -p "$top/@rollback-before-20261203-101010/etc"
    printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$top/@rollback-before-20261203-101010/etc/os-release"
    printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$top/@rollback-before-20261203-101010/etc/fstab"
}
build_home_verb_root_undo_fixture
home_verb_root_undo="$(run_harness "$home_rollback_env; run_host_snapshots delete --scope home @rollback-before-20261203-101010" 2>&1 || true)"
grep -Fq 'reason:snapshot-delete-root-undo' <<<"$home_verb_root_undo" \
    || { echo 'FAIL: the HOME verb did not refuse a root-undo name with the root reason' >&2; printf '%s\n' "$home_verb_root_undo" >&2; exit 1; }
grep -Fq 'SNAPSHOT_DELETE_OUTCOME=@rollback-before-20261203-101010:failed' <<<"$home_verb_root_undo" \
    || { echo 'FAIL: the HOME verb root-undo refusal outcome is missing' >&2; printf '%s\n' "$home_verb_root_undo" >&2; exit 1; }
[[ -e "$sandbox/top/@rollback-before-20261203-101010" ]] \
    || { echo 'FAIL: the HOME verb deleted a root-undo name instead of refusing it' >&2; exit 1; }

# R241 (the round-39 tombstone ruling): the ROOT delete verb refuses a
# -failed- tombstone with the honest invalid-id reason (the tombstone is the
# cancel/un-stage verb's domain — D1 covers only -before- undo points, never
# a delete target).
build_undo_delete_fixture
root_verb_tombstone="$(run_harness 'run_host_snapshots delete @rollback-failed-20260101-000000' 2>&1 || true)"
grep -Fq 'reason:snapshot-delete-invalid-id' <<<"$root_verb_tombstone" \
    || { echo 'FAIL: the ROOT verb did not refuse a -failed- tombstone with the invalid-id reason' >&2; printf '%s\n' "$root_verb_tombstone" >&2; exit 1; }

# Target scope (the scope-coverage rule): the target home verb's undo arm
# routes the stale /home undo through the top-level undo arm.
build_target_home_undo_fixture() {
    build_target_home_fixture
    local top="$sandbox/top"
    mkdir -p "$top/@home-rollback-before-20261203-101010" \
             "$top/@home-rollback-before-20261204-121212"
    install_target_btrfs_stub "$top/@"
}

# R236-T1: the target stale /home undo deletes — the D1 class + the D6 keep.
build_target_home_undo_fixture
target_home_undo_accept="$(run_target_snapshot_harness "$target_code
$target_home_env; run_snapshots delete --scope home @home-rollback-before-20261203-101010")"
grep -Fq 'SNAPSHOT_DELETE_RESULT_UNDO=SUCCESS' <<<"$target_home_undo_accept" \
    || { echo 'FAIL: the target stale /home undo delete did not succeed' >&2; printf '%s\n' "$target_home_undo_accept" >&2; exit 1; }
grep -Fq 'SNAPSHOT_DELETE_OUTCOME=@home-rollback-before-20261203-101010:deleted' <<<"$target_home_undo_accept" \
    || { echo 'FAIL: the target stale /home undo delete did not emit the deleted outcome' >&2; printf '%s\n' "$target_home_undo_accept" >&2; exit 1; }
[[ ! -e "$sandbox/top/@home-rollback-before-20261203-101010" ]] \
    || { echo 'FAIL: the target stale /home undo subvolume survived the accepted delete' >&2; exit 1; }
[[ -e "$sandbox/top/@home-rollback-before-20261204-121212" ]] \
    || { echo 'FAIL: the target accepted /home undo delete removed the current undo point' >&2; exit 1; }

# R236-T2: the target current (newest) /home undo refuses with the home D6
# reason (the protected row never deletes on the target either).
build_target_home_undo_fixture
target_home_undo_current="$(run_target_snapshot_harness "$target_code
$target_home_env; run_snapshots delete --scope home @home-rollback-before-20261204-121212" 2>&1 || true)"
grep -Fq 'reason:snapshot-delete-current-home-undo' <<<"$target_home_undo_current" \
    || { echo 'FAIL: the target current /home undo delete did not refuse with the home D6 reason' >&2; printf '%s\n' "$target_home_undo_current" >&2; exit 1; }
[[ -e "$sandbox/top/@home-rollback-before-20261204-121212" ]] \
    || { echo 'FAIL: the target current /home undo subvolume was deleted despite the refusal' >&2; exit 1; }

# R241-T1 (the scope-coverage rule): the target ROOT verb refuses a home-undo
# name the same way (the same shared batch path, the same single-source home
# classification).
build_target_home_undo_fixture
target_root_verb_home_undo="$(run_target_snapshot_harness "$target_code
$target_home_env; run_snapshots delete @home-rollback-before-20261203-101010" 2>&1 || true)"
grep -Fq 'reason:snapshot-delete-home-undo' <<<"$target_root_verb_home_undo" \
    || { echo 'FAIL: the target ROOT verb did not refuse a home-undo name with the home reason' >&2; printf '%s\n' "$target_root_verb_home_undo" >&2; exit 1; }
[[ -e "$sandbox/top/@home-rollback-before-20261203-101010" ]] \
    || { echo 'FAIL: the target ROOT verb deleted a home-undo name instead of refusing it' >&2; exit 1; }

# R242-T1 (the scope-coverage rule): the target HOME verb refuses a root-undo
# name the same way (the same shared batch path, the same single-source root
# classification).
build_target_home_verb_root_undo_fixture() {
    build_target_home_fixture
    local top="$sandbox/top"
    mkdir -p "$top/@rollback-before-20261203-101010/etc"
    printf 'ID=test\nPRETTY_NAME="Contract Test"\n' > "$top/@rollback-before-20261203-101010/etc/os-release"
    printf '/dev/test-root / btrfs subvol=@ 0 1\n' > "$top/@rollback-before-20261203-101010/etc/fstab"
    install_target_btrfs_stub "$top/@"
}
build_target_home_verb_root_undo_fixture
target_home_verb_root_undo="$(run_target_snapshot_harness "$target_code
$target_home_env; run_snapshots delete --scope home @rollback-before-20261203-101010" 2>&1 || true)"
grep -Fq 'reason:snapshot-delete-root-undo' <<<"$target_home_verb_root_undo" \
    || { echo 'FAIL: the target HOME verb did not refuse a root-undo name with the root reason' >&2; printf '%s\n' "$target_home_verb_root_undo" >&2; exit 1; }
grep -Fq 'SNAPSHOT_DELETE_OUTCOME=@rollback-before-20261203-101010:failed' <<<"$target_home_verb_root_undo" \
    || { echo 'FAIL: the target HOME verb root-undo refusal outcome is missing' >&2; printf '%s\n' "$target_home_verb_root_undo" >&2; exit 1; }
[[ -e "$sandbox/top/@rollback-before-20261203-101010" ]] \
    || { echo 'FAIL: the target HOME verb deleted a root-undo name instead of refusing it' >&2; exit 1; }

echo "PASS: host snapshot rollback helper contract is wired, fail-closed and transactional."
