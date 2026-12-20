#!/usr/bin/env bash
# Old-kernel cleanup (`kernels` stage / `kernel` diagnostic) helper contract.
#
# Static wiring plus a behavioural harness that sources the helper without main
# and replaces only the read-only target probes, the package-manager transcript
# plumbing and the initramfs/GRUB reconcilers.  No real block device, package
# manager or bootloader is ever touched.  Kernel identity is verified from the
# authoritative module-tree directories mapped to packages through dpkg -S
# ownership (.list files), so the TUXEDO linux-headers-<ver>-common-<arch> /
# -tuxedo-amd64 naming, the default -amd64 naming and a mixed set all resolve
# identically.
# shellcheck disable=SC1090,SC2034,SC2317
# shellcheck disable=SC2218,SC2115
# SC2218: the harness defines stub functions at runtime before the calls
# (subshell-scoped) — intentional contract style.  SC2115: the fixture-path
# expansions (rm/mount under "$fake_root") always name a set variable.
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
HELPER="${HELPER:-$ROOT_DIR/scripts/boot-bitch-helper.sh}"

[[ -x "$HELPER" ]] || { echo 'FAIL: helper is not executable' >&2; exit 1; }
bash -n "$HELPER"

# The persistent evidence cache (the cache-once layer) is DISABLED across
# this contract (TTL 0 = the documented kill switch): the fixtures' stubbed
# probes must fire deterministically on every call, never a served cached
# verdict.  The cache dir points at a throwaway path so a root-run contract
# never touches /var/cache either.
export BOOT_BITCH_PERSISTENT_CACHE_DIR="${TMPDIR:-/tmp}/boot-bitch-contract-pcache.$$"
export BOOT_BITCH_EVIDENCE_TTL_SECONDS=0

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

# ---------------------------------------------------------------------------
# Static wiring contracts
# ---------------------------------------------------------------------------
for fn in apt_installed_kernel_packages apt_installed_kernel_support_packages apt_config_files_kernel_image_packages \
    dpkg_path_owner apt_package_depends \
    apt_package_owned_dirs apt_managed_kernel_metapackage apt_managed_kernel_versions \
    apt_kernel_version_from_package apt_kernel_support_version_from_package \
    kernel_support_version_is_orphaned kernel_version_total_size kernel_inventory_collect \
    parse_cached_kernel_inventory repair_kernel_prepare_inventory \
    kernel_is_removable kernel_package_is_removable kernel_is_removal_candidate \
    kernel_package_is_removal_candidate kernel_newest_is_removable apt_kernel_repo_latest \
    apt_image_installability apt_image_installable diagnostic_kernel \
    apt_kernel_available_image_versions dkms_incompat_prior_kernel_candidate \
    dkms_incompat_repo_latest_warning dkms_incompat_repo_latest_warning_text \
    kernel_incompat_prior_kernel_upgrade_hazard_note \
    diagnostic_kernel_inventory \
    kernels_unavailable_reason apt_kernel_removal_is_safe apt_kernel_protected_set_present \
    apt_kernel_cleanup_stage apt_kernel_zombie_cleanup apt_install_missing_latest_headers \
    apt_kernel_dkms_lineage_sweep apt_kernel_remove_newest_refusal_reason \
    apt_cleanup_orphaned_headers apt_orphaned_headers_removal_is_safe \
    apt_cleanup_orphaned_build_support \
    rpm_kernel_removal_is_safe rpm_kernel_protected_set_present rpm_kernel_cleanup_stage \
    rpm_install_missing_kernel_headers target_rpm_nevra_installed kernel_cleanup_stage \
    rpm_installed_kernel_devel_nevras rpm_cleanup_orphaned_kernel_devel \
    alpine_apk_kernel_removal_is_safe apk_kernel_protected_set_present apk_kernel_cleanup_stage \
    alpine_apk_kernel_zombie_cleanup alpine_kernel_flavor alpine_apk_path_owner \
    apk_install_missing_kernel_headers apk_repair_kernel_reinstall \
    pacman_path_owner pacman_kernel_removal_is_safe pacman_kernel_protected_set_present \
    pacman_kernel_cleanup_stage pacman_kernel_repo_latest \
    pacman_package_installed pacman_kernel_packages pacman_package_module_dirs \
    pacman_partial_kernels pacman_kernel_headers_package pacman_package_availability \
    pacman_install_missing_kernel_headers \
    repair_kernel_cleanup repair_kernel_remove_oldest repair_kernel_remove_newest \
    repair_kernel_remove_orphaned_headers repair_kernel_remove_orphaned_kernels \
    repair_kernel_remove_orphaned_support kernel_default_boot_evidence \
    grub_menuentry_resolver grub_menuentry_id_for_kernel \
    grub_menuentry_kernel_for_selection grubenv_saved_entry_classification \
    repair_kernel_install_headers repair_kernel_reinstall repair_kernel_install_repo_latest \
    repair_kernel_verify; do
    grep -q "^${fn}()" "$HELPER" || fail "helper is missing ${fn}()"
done

# The 17 capability keys are registered; kernels gates through the reasons array.
grep -q 'local -a keys=(validate filesystem dpkg fixbroken aptupdate upgrade dkms display gpu input-devices network initramfs efi grub extlinux bootstack kernels numlock accounts)' "$HELPER" \
    || fail 'the keys array does not carry the kernels capability key'
grep -q 'reasons\[kernels\]="available"' "$HELPER" \
    || fail 'diagnostic_repair_capabilities does not gate kernels through the reasons array'
grep -q 'reasons\[input-devices\]="available"' "$HELPER" \
    || fail 'diagnostic_repair_capabilities does not gate input-devices through the reasons array'
grep -q 'reasons\[network\]="available"' "$HELPER" \
    || fail 'diagnostic_repair_capabilities does not gate network through the reasons array'
# The stage is wired into validate/stage_rank/backend-validation/dispatch.
grep -q 'dpkg-configure|fix-broken|apt-update|apt-upgrade|dkms|display-manager|initramfs|efi|boot-stack|grub|extlinux|kernels|gpu|input-devices|network|' "$HELPER" \
    || fail 'validate_stage does not accept the kernels stage'
grep -q 'kernels) printf' "$HELPER" || fail 'stage_rank has no kernels rank'
grep -q 'kernels) kernel_interactive_menu' "$HELPER" || fail 'repair dispatch is missing kernels'
grep -q '^kernel_interactive_menu()' "$HELPER" || fail 'helper is missing kernel_interactive_menu()'
grep -q 'input-devices) input_interactive_menu' "$HELPER" || fail 'repair dispatch is missing input-devices'
grep -q '^input_interactive_menu()' "$HELPER" || fail 'helper is missing input_interactive_menu()'
grep -q '^adaptive_input_repair()' "$HELPER" || fail 'helper is missing adaptive_input_repair()'
grep -q 'network) network_interactive_menu' "$HELPER" || fail 'repair dispatch is missing network'
grep -q '^network_interactive_menu()' "$HELPER" || fail 'helper is missing network_interactive_menu()'
grep -q '^adaptive_network_repair()' "$HELPER" || fail 'helper is missing adaptive_network_repair()'
grep -q '^parse_cached_network_inventory()' "$HELPER" || fail 'helper is missing parse_cached_network_inventory()'
grep -q '^helper_menu_prompt()' "$HELPER" || fail 'helper is missing helper_menu_prompt()'
grep -q 'kernel-cleanup:apt/dpkg) apt_kernel_cleanup_stage' "$HELPER" \
    || fail 'run_package_stage has no kernel-cleanup apt/dpkg case'
grep -q 'kernel-cleanup:rpm) rpm_kernel_cleanup_stage' "$HELPER" \
    || fail 'run_package_stage has no kernel-cleanup rpm case'
grep -q 'kernel-cleanup:apk) apk_kernel_cleanup_stage' "$HELPER" \
    || fail 'run_package_stage has no kernel-cleanup apk case'
grep -q 'kernel-cleanup:pacman) pacman_kernel_cleanup_stage' "$HELPER" \
    || fail 'run_package_stage has no kernel-cleanup pacman case'
grep -q 'kernel-cleanup:apt/dpkg|kernel-cleanup:rpm|kernel-cleanup:apk|kernel-cleanup:pacman) printf' "$HELPER" \
    || fail 'package_stage_backends does not expose the apk kernel-cleanup backend'
grep -q '^kernel_cleanup_stage()' "$HELPER" || fail 'helper is missing kernel_cleanup_stage()'
grep -q 'apk) apk_kernel_cleanup_stage' "$HELPER" \
    || fail 'kernel_cleanup_stage has no apk dispatch case'
grep -q 'pacman) pacman_kernel_cleanup_stage' "$HELPER" \
    || fail 'kernel_cleanup_stage has no pacman dispatch case'
# The dedicated validator must NOT reuse apt_simulation_is_safe's blanket
# linux-* refusal: it permits only the exact removable package set.
grep -q 'apt_kernel_removal_is_safe' "$HELPER" || fail 'kernel validator missing'
grep -q 'kernel_package_is_removable' "$HELPER" || fail 'exact-membership removable check missing'
# Stable evidence lines are emitted verbatim (never translated).
grep -q '^boot_space_evidence_line()' "$HELPER" || fail '/boot/ESP free-space evidence helper missing'
grep -q 'boot_space_evidence_line "\$(target_path /boot)" "/boot"' "$HELPER" || fail '/boot free-space evidence line missing'
grep -q 'Kernel inventory: total=' "$HELPER" || fail 'kernel inventory evidence line missing'
grep -q 'Kernel removable: ' "$HELPER" || fail 'kernel removable evidence line missing'
grep -q 'Kernel protected: ' "$HELPER" || fail 'kernel protected evidence line missing'
grep -q 'Kernel missing headers: ' "$HELPER" || fail 'kernel missing-headers evidence line missing'
grep -q 'Kernel orphaned headers: ' "$HELPER" || fail 'kernel orphaned-headers evidence line missing'
grep -q 'Kernel repository latest: ' "$HELPER" || fail 'kernel repo-latest evidence line missing'
# The honest no-candidate annotation stays the truthful outcome of the
# prior-kernel candidate derivation (0.2.33 H2 — never a fabricated candidate).
grep -q 'no prior compatible kernel in the repositories' "$HELPER" \
    || fail 'the honest no-prior-candidate menu annotation is missing'
grep -q 'Kernel state: running=' "$HELPER" || fail 'kernel state relationship line missing'
grep -q 'Kernel installed: ' "$HELPER" || fail 'kernel per-kernel installed evidence line missing'
# The missing-headers install mode hint is accepted by the repair arg parser.
grep -q -- '--install-latest-headers) REPAIR_INSTALL_LATEST_HEADERS=true' "$HELPER" \
    || fail 'the --install-latest-headers mode hint is not parsed'
grep -q -- '--remove-newest) REPAIR_REMOVE_NEWEST=true' "$HELPER" \
    || fail 'the --remove-newest mode hint is not parsed'
grep -q -- '--clean-orphaned-headers) REPAIR_CLEAN_ORPHANED_HEADERS=true' "$HELPER" \
    || fail 'the --clean-orphaned-headers mode hint is not parsed'
# The cached kernel-section baseline is accepted by the repair arg parser.
grep -q -- '--baseline)' "$HELPER" \
    || fail 'the --baseline kernel baseline mode hint is not parsed'
grep -q 'KERNEL_BASELINE_B64=' "$HELPER" \
    || fail 'the kernel baseline state variable is missing'
# The boot-space diagnostic is consolidated into `kernel`: no dispatch case and
# no section-list entry may remain.
! grep -q 'boot-space)  diagnostic_boot_space' "$HELPER" || fail 'boot-space diagnostic dispatch still present'
! grep -q '^diagnostic_boot_space()' "$HELPER" || fail 'diagnostic_boot_space function still present'
grep -q 'errors usage fstab btrfs mapper luks input numlock network filesystem' "$HELPER" || fail 'section list must place usage directly before fstab'
# The interactive kernel repair evidence lines are emitted verbatim.
grep -q 'Kernel orphaned kernel: ' "$HELPER" || fail 'kernel orphaned-kernel evidence line missing'
grep -q 'Kernel incomplete: ' "$HELPER" || fail 'kernel incomplete evidence line missing'
grep -q 'Kernel orphaned build support: ' "$HELPER" || fail 'kernel orphaned build-support evidence line missing'
# Each interactive sub-action is wired into validate/stage_rank/backend-validation/dispatch.
for stage in kernel-remove-oldest kernel-remove-newest kernel-remove-orphaned-headers \
    kernel-remove-orphaned-kernels kernel-remove-orphaned-support kernel-install-headers kernel-reinstall kernel-install-repo-latest; do
    grep -q "${stage}) repair_kernel_" "$HELPER" \
        || fail "repair dispatch is missing ${stage}"
done
grep -q 'kernel-remove-oldest|kernel-remove-newest' "$HELPER" || fail 'validate_stage does not accept the kernel repair sub-actions'
grep -q 'KERNEL_STAGE_STATUS_KEY="kernels:remove-oldest"' "$HELPER" || fail 'remove-oldest does not emit its sub-action status key'
grep -q 'KERNEL_STAGE_STATUS_KEY="kernels:remove-newest"' "$HELPER" || fail 'remove-newest does not emit its sub-action status key'
grep -q 'KERNEL_STAGE_STATUS_KEY="kernels:remove-orphaned-support"' "$HELPER" || fail 'remove-orphaned-support does not emit its sub-action status key'
grep -q 'remove-orphaned-support) repair_kernel_remove_orphaned_support' "$HELPER" || fail 'interactive menu is missing remove-orphaned-support'
# The orphaned-headers removal dispatches to the rpm kernel-devel cleanup on rpm.
grep -q 'rpm) rpm_cleanup_orphaned_kernel_devel' "$HELPER" || fail 'remove-orphaned-headers has no rpm dispatch'
grep -q 'apt_installed_kernel_packages; apt_config_files_kernel_image_packages' "$HELPER" || fail 'partial probe does not enumerate removed-but-not-purged image metas'

# ---- C1 (the 2026-12-18 verify-only ruling) static wiring ------------------
# The scoped mode exists on adaptive_initramfs_repair (the removal/install
# callers pass `verify-only`; every other caller keeps the default full shape).
grep -q 'local repair_mode="${1:-full}"' "$HELPER" \
    || fail 'adaptive_initramfs_repair has no verify-only mode parameter'
grep -q 'repair_mode" == verify-only' "$HELPER" \
    || fail 'the verify-only skip guard is missing from adaptive_initramfs_repair'
# The removal/install callers pass the mode; the explicit initramfs repair
# (the stage dispatch and the validation dispatch) keeps the full shape.
grep -q 'adaptive_initramfs_repair verify-only' "$HELPER" \
    || fail 'no removal/install caller passes the verify-only mode'
grep -q 'initramfs) adaptive_initramfs_repair ;;' "$HELPER" \
    || fail 'the explicit initramfs repair dispatch must keep the full shape'
# The trial builds stay in the verify-only shape: the preflight (the
# temporary boot-stack proof) still runs before the skip decision.
awk '/^adaptive_initramfs_repair\(\)$/,/^}/' "$HELPER" \
    | grep -F 'preflight_initramfs' >/dev/null \
    || fail 'the verify-only shape dropped the per-kernel trial builds (preflight_initramfs)'
# The UKI-embed consumer keeps the real -u (the UKI regeneration consumes the
# kernel inventory); the skip only fires on a non-UKI layout.
awk '/^adaptive_initramfs_repair\(\)$/,/^}/' "$HELPER" \
    | grep -F 'is_tuxedo_uki_layout' >/dev/null \
    || fail 'the verify-only shape does not consult the UKI-embed consumer gate'

# ---- C1b (the 2026-12-18 UKI re-point fix) static wiring -------------------
# The shared re-point helper exists and every kernels-family path whose dpkg/
# apt apply can trigger the vendor UKI postrm hook (remove-partial /
# remove-orphaned-support) re-points the UKI at the newest kernel on a
# UKI-primary layout.  The make-default (boot-prior) no longer re-embeds (the
# 2026-12-18 backend-aware ruling REVERTED the round-33 re-embed): it acts on
# the GRUB/UEFI fallback only, and its UKI-primary completion names BOTH facts
# (the fallback kernel + the primary UKI's still-embedded kernel).
grep -q '^tuxedo_uki_repoint_kernel()' "$HELPER" \
    || fail 'the shared UKI re-point helper is missing'
awk '/^repair_kernel_remove_partial\(\)$/,/^}/' "$HELPER" \
    | grep -F 'tuxedo_uki_repoint_kernel "$(newest_tuxedo_kernel)"' >/dev/null \
    || fail 'remove-partial does not re-point the UKI at the newest kernel'
awk '/^repair_kernel_remove_partial\(\)$/,/^}/' "$HELPER" \
    | grep -F 'is_tuxedo_uki_layout' >/dev/null \
    || fail 'remove-partial does not gate the re-point on the UKI-primary layout'
awk '/^repair_kernel_remove_orphaned_support\(\)$/,/^}/' "$HELPER" \
    | grep -F 'tuxedo_uki_repoint_kernel "$(newest_tuxedo_kernel)"' >/dev/null \
    || fail 'remove-orphaned-support does not re-point the UKI at the newest kernel'
awk '/^repair_kernel_remove_orphaned_support\(\)$/,/^}/' "$HELPER" \
    | grep -F 'is_tuxedo_uki_layout' >/dev/null \
    || fail 'remove-orphaned-support does not gate the re-point on the UKI-primary layout'
if awk '/^kernel_boot_selection_ensure\(\)$/,/^}/' "$HELPER" \
    | grep -F 'tuxedo_uki_repoint_kernel' >/dev/null; then
    fail 'boot-prior must NOT re-embed the UKI (the round-33 re-embed is reverted)'
fi
awk '/^kernel_boot_selection_ensure\(\)$/,/^}/' "$HELPER" \
    | grep -F 'tuxedo_uki_current_embedded_kernel' >/dev/null \
    || fail 'boot-prior does not name the primary UKI'"'"'s embedded kernel in its completion'
awk '/^kernel_boot_selection_ensure\(\)$/,/^}/' "$HELPER" \
    | grep -F 'reason kernel-boot-default-switched-uki "$kver" "${embedded:-unknown}"' >/dev/null \
    || fail 'boot-prior does not emit the fallback-only both-facts completion reason'
# The honest mismatch evidence: the re-point names the embedded kernel AND the
# requested kernel and fails closed (never a silent wrong embed).
awk '/^tuxedo_uki_repoint_kernel\(\)$/,/^}/' "$HELPER" \
    | grep -F "but kernel '\$kver' was requested" >/dev/null \
    || fail 'the re-point helper lost the embedded-vs-requested mismatch evidence line'
awk '/^tuxedo_uki_repoint_kernel\(\)$/,/^}/' "$HELPER" \
    | grep -F 'msg_log uki-embedded-kernel' >/dev/null \
    || fail 'the re-point helper lost the post-cleanup embedded-kernel evidence line'

# ---- C1c (the C1 whole-loop UKI-embed read-back) static wiring -------------
# The C1 removal flows end their initramfs stage with the UKI re-embedding the
# newest (the verify-only -u ordering) but, unlike tuxedo_uki_repoint_kernel,
# they previously never read the embed back.  Each removal flow must now read
# the embedded kernel back after the initramfs stage on a UKI-primary layout
# (the shared tuxedo_uki_verify_newest_embedded helper, gated on
# is_tuxedo_uki_layout) so a silent wrong embed is impossible there too.
grep -q '^tuxedo_uki_verify_newest_embedded()' "$HELPER" \
    || fail 'the shared removal-flow UKI-embed read-back helper is missing'
for fn in repair_kernel_cleanup repair_kernel_remove_oldest repair_kernel_remove_newest \
    repair_kernel_remove_this repair_kernel_remove_stale repair_gpu_remove_older_kernel; do
    awk "/^${fn}\\(\\)\$/,/^}/" "$HELPER" \
        | grep -F 'tuxedo_uki_verify_newest_embedded "$(newest_tuxedo_kernel)"' >/dev/null \
        || fail "${fn} does not read the UKI embed back after the initramfs stage"
    awk "/^${fn}\\(\\)\$/,/^}/" "$HELPER" \
        | grep -F 'is_tuxedo_uki_layout' >/dev/null \
        || fail "${fn} does not gate the read-back on the UKI-primary layout"
done
# The read-back helper carries the embedded-kernel evidence line and the
# fail-closed embedded-vs-newest mismatch WARNING (never a silent wrong embed).
awk '/^tuxedo_uki_verify_newest_embedded\(\)$/,/^}/' "$HELPER" \
    | grep -F 'msg_log uki-embedded-kernel' >/dev/null \
    || fail 'the removal-flow read-back helper lost the embedded-kernel evidence line'
awk '/^tuxedo_uki_verify_newest_embedded\(\)$/,/^}/' "$HELPER" \
    | grep -F "but the newest installed kernel is '\$kver'" >/dev/null \
    || fail 'the removal-flow read-back helper lost the embedded-vs-newest mismatch evidence line'
# The headers-purge verdict (the round-33 adjacent): remove-orphaned-headers
# removes ONLY linux-headers-* packages, so the vendor UKI postrm hook does not
# fire and no re-point is needed — the path must NOT re-point.
if awk '/^repair_kernel_remove_orphaned_headers\(\)$/,/^}/' "$HELPER" \
    | grep -F 'tuxedo_uki_repoint_kernel' >/dev/null; then
    fail 'remove-orphaned-headers must NOT re-point the UKI (the headers purge does not dispatch the postrm hook)'
fi

# ---- D-round hold/release surface static wiring ------------------------------
# The distinct chain-hold evidence line (the metapackage-hold split from the
# versioned per-kernel holds) and the four per-direction/ring change-status
# wordings.  The strict per-kernel membership (the user's TUXEDO finding) stays.
grep -qF 'echo "Kernel metapackage held: ${KERNEL_METAPACKAGES_HELD[*]}"' "$HELPER" \
    || fail 'the Kernel metapackage held: evidence emission is missing'
grep -qF 'echo "Kernel metapackage held: none"' "$HELPER" \
    || fail 'the Kernel metapackage held: none emission is missing'
grep -q '^kernel_hold_entry_in_metapackages()' "$HELPER" \
    || fail 'helper is missing kernel_hold_entry_in_metapackages()'
grep -q 'KERNEL_METAPACKAGES_HELD=()' "$HELPER" \
    || fail 'the KERNEL_METAPACKAGES_HELD global is missing'
grep -q '^kernel_hold_entry_in_held_strict()' "$HELPER" \
    || fail 'helper is missing the strict per-kernel hold membership kernel_hold_entry_in_held_strict()'
grep -Fq 'Kernel held: %s.' "$HELPER" \
    || fail 'the per-kernel hold change-status wording (Kernel held:) is missing'
grep -Fq 'Kernel holds released: %s.' "$HELPER" \
    || fail 'the per-kernel release change-status wording (Kernel holds released:) is missing'
grep -Fq 'Kernel upgrades held: %s.' "$HELPER" \
    || fail 'the chain hold change-status wording (Kernel upgrades held:) is missing'
grep -Fq 'Kernel upgrades released: %s.' "$HELPER" \
    || fail 'the chain release change-status wording (Kernel upgrades released:) is missing'
# The meta-chain release rings ONLY the metapackages (never the bare "all"
# release the tab's Release-kernel-upgrades button must dispatch).  The chain
# release CONFIRM names the metapackage chain; the per-kernel release CONFIRM
# names the kernel's own package set (never "kernel upgrades can arrive").
grep -q 'unhold:meta)' "$HELPER" \
    || fail 'the chain release CONFIRM (unhold:meta) is missing'
grep -q 'Release the kernel upgrade chain' "$HELPER" \
    || fail 'the chain release CONFIRM label is missing'

# ---------------------------------------------------------------------------
# Behavioural harness
# ---------------------------------------------------------------------------
sandbox="$(mktemp -d)"
cleanup_sandbox() { rm -rf -- "$sandbox"; }
trap cleanup_sandbox EXIT

fake_root="$sandbox/root"
mkdir -p "$fake_root/var/lib/dpkg/info" "$fake_root/boot" "$fake_root/usr/bin" \
    "$fake_root/etc/apt"
touch "$fake_root/usr/bin/dpkg" "$fake_root/usr/bin/apt-get" "$fake_root/usr/bin/update-initramfs" \
    "$fake_root/usr/bin/grub-mkconfig"
chmod +x "$fake_root/usr/bin"/*

# Write one package file list (the dpkg -S ownership database).
write_list() {
    local pkg="$1"; shift
    : > "$fake_root/var/lib/dpkg/info/$pkg.list"
    for path in "$@"; do
        printf '%s\n' "$path" >> "$fake_root/var/lib/dpkg/info/$pkg.list"
    done
}

# Reset every fixture-owned path so one fixture never pollutes the next.
# R8 (2026-12-02): /var/lib/dkms joins the wiped set — the round-80/81
# fixtures plant DKMS trees per scenario, and the pre-fix reset left them
# behind for every later scenario (a cosmetic leak the fixtures happened to
# tolerate).  Each scenario now starts from an empty DKMS state and plants
# exactly the trees it asserts.
reset_fixture() {
    rm -rf "$fake_root/var/lib/dpkg/info" "$fake_root/usr/lib/modules" \
        "$fake_root/lib/modules" "$fake_root/boot" "$fake_root/usr/src" \
        "$fake_root/var/lib/apt/lists" "$fake_root/var/lib/dkms"
    mkdir -p "$fake_root/var/lib/dpkg/info" "$fake_root/boot" "$fake_root/usr/src"
    : > "$fake_root/var/lib/dpkg/status"
    # Round 118: the owner map is built ONCE per session into a fixed path
    # (the round-118 performance change); the harness rewrites the package
    # database at the fixture boundary, so it drops the cached map exactly
    # like the production mutation paths do (dpkg_path_owner_map_clear runs
    # after every package mutation in the helper).  The kernel-inventory
    # collect-once flag describes the same pre-mutation state: production
    # resets it in repair_change_status on every changed mutation, so the
    # fixture boundary resets it here for the multi-scenario harness.
    dpkg_path_owner_map_clear 2>/dev/null || true
    KERNEL_INVENTORY_COLLECTED=0
}

# TUXEDO fixture: old 7.1.8.2 + running/latest 7.1.9.1, each with
# -common-* arch-independent headers and both linux-image-tuxedo /
# linux-headers-tuxedo-amd64 metapackages.
write_tuxedo_fixture() {
    reset_fixture
    cat > "$fake_root/var/lib/dpkg/status" <<'STATUS'
Package: linux-image-7.1.8.2-tuxedo-amd64
Version: 7.1.8.2
Status: install ok installed

Package: linux-modules-7.1.8.2-tuxedo-amd64
Version: 7.1.8.2
Status: install ok installed

Package: linux-headers-7.1.8.2-tuxedo-amd64
Version: 7.1.8.2
Depends: linux-headers-7.1.8.2-common-tuxedo (= 7.1.8.2-1)
Status: install ok installed

Package: linux-headers-7.1.8.2-common-tuxedo
Version: 7.1.8.2
Status: install ok installed

Package: linux-image-7.1.9.1-tuxedo-amd64
Version: 7.1.9.1
Status: install ok installed

Package: linux-modules-7.1.9.1-tuxedo-amd64
Version: 7.1.9.1
Status: install ok installed

Package: linux-headers-7.1.9.1-tuxedo-amd64
Version: 7.1.9.1
Depends: linux-headers-7.1.9.1-common-tuxedo (= 7.1.9.1-1)
Status: install ok installed

Package: linux-headers-7.1.9.1-common-tuxedo
Version: 7.1.9.1
Status: install ok installed

Package: linux-image-tuxedo
Version: 7.1.9.1.2
Depends: linux-image-7.1.9.1-tuxedo-amd64 (= 7.1.9.1-1)
Status: install ok installed

Package: linux-headers-tuxedo-amd64
Version: 7.1.9.1.2
Depends: linux-headers-7.1.9.1-tuxedo-amd64 (= 7.1.9.1-1)
Status: install ok installed

STATUS
    local old=7.1.8.2-tuxedo-amd64 new=7.1.9.1-tuxedo-amd64
    mkdir -p "$fake_root/usr/lib/modules/$old" "$fake_root/usr/lib/modules/$new" \
        "$fake_root/usr/src/linux-headers-$old" "$fake_root/usr/src/linux-headers-$new" \
        "$fake_root/usr/src/linux-headers-7.1.8.2-common" "$fake_root/usr/src/linux-headers-7.1.9.1-common"
    touch "$fake_root/boot/vmlinuz-$old" "$fake_root/boot/vmlinuz-$new" \
        "$fake_root/boot/initrd.img-$old" "$fake_root/boot/initrd.img-$new" \
        "$fake_root/boot/System.map-$old" "$fake_root/boot/config-$old"
    write_list "linux-image-$old" "/boot/vmlinuz-$old"
    write_list "linux-modules-$old" "/usr/lib/modules/$old" "/usr/lib/modules/$old/kernel/drv.ko"
    write_list "linux-headers-$old" "/usr/src/linux-headers-$old" "/usr/src/linux-headers-$old/include/x.h"
    write_list "linux-headers-7.1.8.2-common-tuxedo" "/usr/src/linux-headers-7.1.8.2-common" "/usr/src/linux-headers-7.1.8.2-common/include/y.h"
    write_list "linux-image-$new" "/boot/vmlinuz-$new"
    write_list "linux-modules-$new" "/usr/lib/modules/$new" "/usr/lib/modules/$new/kernel/drv.ko"
    write_list "linux-headers-$new" "/usr/src/linux-headers-$new" "/usr/src/linux-headers-$new/include/x.h"
    write_list "linux-headers-7.1.9.1-common-tuxedo" "/usr/src/linux-headers-7.1.9.1-common" "/usr/src/linux-headers-7.1.9.1-common/include/y.h"
}

# TUXEDO split-kernel fixture: the kernel is split across a versioned image
# METAPACKAGE (linux-image-<v>, which depends on linux-binary-<v> +
# linux-modules-<v> but owns NO files), linux-binary-<v> (owns
# /boot/vmlinuz-<v>), linux-modules-<v> (owns the module tree), linux-base-<v>,
# linux-headers-<v> and linux-headers-<v>-common-<flavour>.  dpkg -S ownership
# maps only the file-owning packages, so the image metapackage never appears in
# the grouped set unless the inventory adds it explicitly; it is the package apt
# cascade-removes when its binary/modules dependencies are purged.
write_tuxedo_split_fixture() {
    reset_fixture
    cat > "$fake_root/var/lib/dpkg/status" <<'STATUS'
Package: linux-image-7.1.8.2-tuxedo
Version: 7.1.8.2
Depends: linux-binary-7.1.8.2-tuxedo (= 7.1.8.2-1), linux-modules-7.1.8.2-tuxedo (= 7.1.8.2-1)
Status: install ok installed

Package: linux-binary-7.1.8.2-tuxedo
Version: 7.1.8.2
Depends: linux-base-7.1.8.2-tuxedo (= 7.1.8.2-1)
Status: install ok installed

Package: linux-modules-7.1.8.2-tuxedo
Version: 7.1.8.2
Depends: linux-base-7.1.8.2-tuxedo (= 7.1.8.2-1)
Status: install ok installed

Package: linux-base-7.1.8.2-tuxedo
Version: 7.1.8.2
Status: install ok installed

Package: linux-headers-7.1.8.2-tuxedo
Version: 7.1.8.2
Depends: linux-headers-7.1.8.2-common-tuxedo (= 7.1.8.2-1)
Status: install ok installed

Package: linux-headers-7.1.8.2-common-tuxedo
Version: 7.1.8.2
Status: install ok installed

Package: linux-image-7.1.9.1-tuxedo
Version: 7.1.9.1
Depends: linux-binary-7.1.9.1-tuxedo (= 7.1.9.1-1), linux-modules-7.1.9.1-tuxedo (= 7.1.9.1-1)
Status: install ok installed

Package: linux-binary-7.1.9.1-tuxedo
Version: 7.1.9.1
Depends: linux-base-7.1.9.1-tuxedo (= 7.1.9.1-1)
Status: install ok installed

Package: linux-modules-7.1.9.1-tuxedo
Version: 7.1.9.1
Depends: linux-base-7.1.9.1-tuxedo (= 7.1.9.1-1)
Status: install ok installed

Package: linux-base-7.1.9.1-tuxedo
Version: 7.1.9.1
Status: install ok installed

Package: linux-headers-7.1.9.1-tuxedo
Version: 7.1.9.1
Depends: linux-headers-7.1.9.1-common-tuxedo (= 7.1.9.1-1)
Status: install ok installed

Package: linux-headers-7.1.9.1-common-tuxedo
Version: 7.1.9.1
Status: install ok installed

Package: linux-image-tuxedo
Version: 7.1.9.1.2
Depends: linux-image-7.1.9.1-tuxedo (= 7.1.9.1-1)
Status: install ok installed

STATUS
    local old=7.1.8.2-tuxedo new=7.1.9.1-tuxedo
    mkdir -p "$fake_root/usr/lib/modules/$old" "$fake_root/usr/lib/modules/$new" \
        "$fake_root/usr/src/linux-headers-$old" "$fake_root/usr/src/linux-headers-$new" \
        "$fake_root/usr/src/linux-headers-7.1.8.2-common-tuxedo" "$fake_root/usr/src/linux-headers-7.1.9.1-common-tuxedo"
    touch "$fake_root/boot/vmlinuz-$old" "$fake_root/boot/vmlinuz-$new" \
        "$fake_root/boot/initrd.img-$old" "$fake_root/boot/initrd.img-$new"
    # linux-image-<v> owns NO files (it is the versioned metapackage).
    write_list "linux-binary-$old" "/boot/vmlinuz-$old"
    write_list "linux-modules-$old" "/usr/lib/modules/$old" "/usr/lib/modules/$old/kernel/drv.ko"
    write_list "linux-base-$old" "/usr/share/doc/linux-base-$old/copyright"
    write_list "linux-headers-$old" "/usr/src/linux-headers-$old" "/usr/src/linux-headers-$old/include/x.h"
    write_list "linux-headers-7.1.8.2-common-tuxedo" "/usr/src/linux-headers-7.1.8.2-common-tuxedo" "/usr/src/linux-headers-7.1.8.2-common-tuxedo/include/y.h"
    write_list "linux-binary-$new" "/boot/vmlinuz-$new"
    write_list "linux-modules-$new" "/usr/lib/modules/$new" "/usr/lib/modules/$new/kernel/drv.ko"
    write_list "linux-base-$new" "/usr/share/doc/linux-base-$new/copyright"
    write_list "linux-headers-$new" "/usr/src/linux-headers-$new" "/usr/src/linux-headers-$new/include/x.h"
    write_list "linux-headers-7.1.9.1-common-tuxedo" "/usr/src/linux-headers-7.1.9.1-common-tuxedo" "/usr/src/linux-headers-7.1.9.1-common-tuxedo/include/y.h"
}

# Round 80 (the mixed-pins-without-repoint shape — the user's host): the
# managed image metapackage pins BOTH the newest (removed) kernel AND the
# surviving kernel, and the repository carries no survivor-pinning available
# version — the removal must fail closed with the honest reason, never a
# silent half-clean removal.  Reuses the write_tuxedo_fixture layout with a
# BOTH-pinning meta instead of the newest-only pin.
write_mixed_pins_fixture() {
    reset_fixture
    cat > "$fake_root/var/lib/dpkg/status" <<'STATUS'
Package: linux-image-7.1.8.2-tuxedo-amd64
Version: 7.1.8.2
Status: install ok installed

Package: linux-modules-7.1.8.2-tuxedo-amd64
Version: 7.1.8.2
Status: install ok installed

Package: linux-headers-7.1.8.2-tuxedo-amd64
Version: 7.1.8.2
Depends: linux-headers-7.1.8.2-common-tuxedo (= 7.1.8.2-1)
Status: install ok installed

Package: linux-headers-7.1.8.2-common-tuxedo
Version: 7.1.8.2
Status: install ok installed

Package: linux-image-7.1.9.1-tuxedo-amd64
Version: 7.1.9.1
Status: install ok installed

Package: linux-modules-7.1.9.1-tuxedo-amd64
Version: 7.1.9.1
Status: install ok installed

Package: linux-headers-7.1.9.1-tuxedo-amd64
Version: 7.1.9.1
Depends: linux-headers-7.1.9.1-common-tuxedo (= 7.1.9.1-1)
Status: install ok installed

Package: linux-headers-7.1.9.1-common-tuxedo
Version: 7.1.9.1
Status: install ok installed

Package: linux-image-tuxedo
Version: 7.1.9.1.2
Depends: linux-image-7.1.9.1-tuxedo-amd64 (= 7.1.9.1-1), linux-image-7.1.8.2-tuxedo-amd64 (= 7.1.8.2-1)
Status: install ok installed

Package: linux-headers-tuxedo-amd64
Version: 7.1.9.1.2
Depends: linux-headers-7.1.9.1-tuxedo-amd64 (= 7.1.9.1-1)
Status: install ok installed

STATUS
    local old=7.1.8.2-tuxedo-amd64 new=7.1.9.1-tuxedo-amd64
    mkdir -p "$fake_root/usr/lib/modules/$old" "$fake_root/usr/lib/modules/$new" \
        "$fake_root/usr/src/linux-headers-$old" "$fake_root/usr/src/linux-headers-$new" \
        "$fake_root/usr/src/linux-headers-7.1.8.2-common" "$fake_root/usr/src/linux-headers-7.1.9.1-common"
    touch "$fake_root/boot/vmlinuz-$old" "$fake_root/boot/vmlinuz-$new" \
        "$fake_root/boot/initrd.img-$old" "$fake_root/boot/initrd.img-$new" \
        "$fake_root/boot/System.map-$old" "$fake_root/boot/config-$old"
    write_list "linux-image-$old" "/boot/vmlinuz-$old"
    write_list "linux-modules-$old" "/usr/lib/modules/$old" "/usr/lib/modules/$old/kernel/drv.ko"
    write_list "linux-headers-$old" "/usr/src/linux-headers-$old" "/usr/src/linux-headers-$old/include/x.h"
    write_list "linux-headers-7.1.8.2-common-tuxedo" "/usr/src/linux-headers-7.1.8.2-common" "/usr/src/linux-headers-7.1.8.2-common/include/y.h"
    write_list "linux-image-$new" "/boot/vmlinuz-$new"
    write_list "linux-modules-$new" "/usr/lib/modules/$new" "/usr/lib/modules/$new/kernel/drv.ko"
    write_list "linux-headers-$new" "/usr/src/linux-headers-$new" "/usr/src/linux-headers-$new/include/x.h"
    write_list "linux-headers-7.1.9.1-common-tuxedo" "/usr/src/linux-headers-7.1.9.1-common" "/usr/src/linux-headers-7.1.9.1-common/include/y.h"
}

# Default -amd64/generic naming: old 6.2.0-1000-generic + running/latest
# 6.5.0-10038-generic, with bare linux-headers-<series> common headers.
write_generic_fixture() {    reset_fixture
    cat > "$fake_root/var/lib/dpkg/status" <<'STATUS'
Package: linux-image-6.2.0-1000-generic
Version: 6.2.0-1000
Status: install ok installed

Package: linux-modules-6.2.0-1000-generic
Version: 6.2.0-1000
Status: install ok installed

Package: linux-headers-6.2.0-1000-generic
Version: 6.2.0-1000
Depends: linux-headers-6.2.0-1000 (= 6.2.0-1000.1)
Status: install ok installed

Package: linux-headers-6.2.0-1000
Version: 6.2.0-1000
Status: install ok installed

Package: linux-image-6.5.0-10038-generic
Version: 6.5.0-10038
Status: install ok installed

Package: linux-modules-6.5.0-10038-generic
Version: 6.5.0-10038
Status: install ok installed

Package: linux-headers-6.5.0-10038-generic
Version: 6.5.0-10038
Depends: linux-headers-6.5.0-10038 (= 6.5.0-10038.1)
Status: install ok installed

Package: linux-headers-6.5.0-10038
Version: 6.5.0-10038
Status: install ok installed

Package: linux-image-generic
Version: 6.5.0.10038.1
Depends: linux-image-6.5.0-10038-generic (= 6.5.0-10038.1)
Status: install ok installed

Package: linux-headers-generic
Version: 6.5.0.10038.1
Depends: linux-headers-6.5.0-10038-generic (= 6.5.0-10038.1)
Status: install ok installed

STATUS
    local old=6.2.0-1000-generic new=6.5.0-10038-generic
    mkdir -p "$fake_root/usr/lib/modules/$old" "$fake_root/usr/lib/modules/$new" \
        "$fake_root/usr/src/linux-headers-$old" "$fake_root/usr/src/linux-headers-$new" \
        "$fake_root/usr/src/linux-headers-6.2.0-1000" "$fake_root/usr/src/linux-headers-6.5.0-10038"
    touch "$fake_root/boot/vmlinuz-$old" "$fake_root/boot/vmlinuz-$new" \
        "$fake_root/boot/initrd.img-$old" "$fake_root/boot/initrd.img-$new"
    write_list "linux-image-$old" "/boot/vmlinuz-$old"
    write_list "linux-modules-$old" "/usr/lib/modules/$old" "/usr/lib/modules/$old/kernel/drv.ko"
    write_list "linux-headers-$old" "/usr/src/linux-headers-$old" "/usr/src/linux-headers-$old/include/x.h"
    write_list "linux-headers-6.2.0-1000" "/usr/src/linux-headers-6.2.0-1000" "/usr/src/linux-headers-6.2.0-1000/include/y.h"
    write_list "linux-image-$new" "/boot/vmlinuz-$new"
    write_list "linux-modules-$new" "/usr/lib/modules/$new" "/usr/lib/modules/$new/kernel/drv.ko"
    write_list "linux-headers-$new" "/usr/src/linux-headers-$new" "/usr/src/linux-headers-$new/include/x.h"
    write_list "linux-headers-6.5.0-10038" "/usr/src/linux-headers-6.5.0-10038" "/usr/src/linux-headers-6.5.0-10038/include/y.h"
}

# Ubuntu signed/unsigned fixture (0.2.33 H1/H2): kernel 7.0.0-38-generic with
# the versioned SIGNED image metapackage, the UNsigned image (owns the
# vmlinuz), linux-modules and linux-main-modules-zfs — and NO installed
# unversioned image metapackage (the Ubuntu rig shape: linux-image-generic is
# absent from the installed set).  The signed meta's Version field
# (7.0.0-38.38) is deliberately NOT a resolvable image name: the versioned
# metapackage's Depends names only modules + the unsigned image, so the real
# linux-image-<v> name must come from the name remainder (7.0.0-38-generic),
# never the bare Version.
write_ubuntu_signed_fixture() {
    reset_fixture
    cat > "$fake_root/var/lib/dpkg/status" <<'STATUS'
Package: linux-image-7.0.0-38-generic
Version: 7.0.0-38.38
Depends: linux-modules-7.0.0-38-generic (= 7.0.0-38.38), linux-image-unsigned-7.0.0-38-generic (= 7.0.0-38.38)
Status: install ok installed

Package: linux-image-unsigned-7.0.0-38-generic
Version: 7.0.0-38.38
Status: install ok installed

Package: linux-modules-7.0.0-38-generic
Version: 7.0.0-38.38
Depends: linux-image-7.0.0-38-generic | linux-image-unsigned-7.0.0-38-generic
Status: install ok installed

Package: linux-main-modules-zfs-7.0.0-38-generic
Version: 7.0.0-38.38
Depends: linux-image-7.0.0-38-generic | linux-image-unsigned-7.0.0-38-generic
Status: install ok installed

STATUS
    mkdir -p "$fake_root/usr/lib/modules/7.0.0-38-generic"
    touch "$fake_root/boot/vmlinuz-7.0.0-38-generic" "$fake_root/boot/initrd.img-7.0.0-38-generic"
    write_list "linux-image-unsigned-7.0.0-38-generic" "/boot/vmlinuz-7.0.0-38-generic"
    write_list "linux-modules-7.0.0-38-generic" "/usr/lib/modules/7.0.0-38-generic" "/usr/lib/modules/7.0.0-38-generic/kernel/drv.ko"
}

# Legacy 2.6.x/3.x naming: three kernels whose module-tree enumeration must be
# ordered by `sort -V` (2.6.26 < 2.6.32 < 3.5.0), never by lexical file-name
# flavour parsing.  The running kernel is the middle 2.6.32-5-amd64, so the
# oldest 2.6.26-2-amd64 is removable and the newest 3.5.0-27-generic is latest.
write_legacy_fixture() {
    reset_fixture
    cat > "$fake_root/var/lib/dpkg/status" <<'STATUS'
Package: linux-image-2.6.26-2-amd64
Version: 2.6.26-2
Status: install ok installed

Package: linux-modules-2.6.26-2-amd64
Version: 2.6.26-2
Status: install ok installed

Package: linux-headers-2.6.26-2-amd64
Version: 2.6.26-2
Status: install ok installed

Package: linux-image-2.6.32-5-amd64
Version: 2.6.32-5
Status: install ok installed

Package: linux-modules-2.6.32-5-amd64
Version: 2.6.32-5
Status: install ok installed

Package: linux-headers-2.6.32-5-amd64
Version: 2.6.32-5
Status: install ok installed

Package: linux-image-3.5.0-27-generic
Version: 3.5.0-27
Status: install ok installed

Package: linux-modules-3.5.0-27-generic
Version: 3.5.0-27
Status: install ok installed

Package: linux-headers-3.5.0-27-generic
Version: 3.5.0-27
Status: install ok installed

Package: linux-image-amd64
Version: 3.5.0.27.30
Depends: linux-image-3.5.0-27-generic (= 3.5.0-27.30)
Status: install ok installed

STATUS
    local oldest=2.6.26-2-amd64 mid=2.6.32-5-amd64 newest=3.5.0-27-generic
    mkdir -p "$fake_root/usr/lib/modules/$oldest" "$fake_root/usr/lib/modules/$mid" \
        "$fake_root/usr/lib/modules/$newest" \
        "$fake_root/usr/src/linux-headers-$oldest" "$fake_root/usr/src/linux-headers-$mid" \
        "$fake_root/usr/src/linux-headers-$newest"
    touch "$fake_root/boot/vmlinuz-$oldest" "$fake_root/boot/vmlinuz-$mid" "$fake_root/boot/vmlinuz-$newest" \
        "$fake_root/boot/initrd.img-$oldest" "$fake_root/boot/initrd.img-$mid" "$fake_root/boot/initrd.img-$newest"
    write_list "linux-image-$oldest" "/boot/vmlinuz-$oldest"
    write_list "linux-modules-$oldest" "/usr/lib/modules/$oldest" "/usr/lib/modules/$oldest/kernel/a.ko"
    write_list "linux-headers-$oldest" "/usr/src/linux-headers-$oldest" "/usr/src/linux-headers-$oldest/include/a.h"
    write_list "linux-image-$mid" "/boot/vmlinuz-$mid"
    write_list "linux-modules-$mid" "/usr/lib/modules/$mid" "/usr/lib/modules/$mid/kernel/b.ko"
    write_list "linux-headers-$mid" "/usr/src/linux-headers-$mid" "/usr/src/linux-headers-$mid/include/b.h"
    write_list "linux-image-$newest" "/boot/vmlinuz-$newest"
    write_list "linux-modules-$newest" "/usr/lib/modules/$newest" "/usr/lib/modules/$newest/kernel/c.ko"
    write_list "linux-headers-$newest" "/usr/src/linux-headers-$newest" "/usr/src/linux-headers-$newest/include/c.h"
}

# Five generic kernels (6.0.0-1 .. 6.4.0-5) for the menu-size guard.  The
# level-1 kernel menu must stay concise even with many kernels: its base64 must
# stay far under the GUI's PROMPT payload bound.
write_five_kernel_fixture() {
    reset_fixture
    local v
    {
        for v in 6.0.0-1 6.1.0-2 6.2.0-3 6.3.0-4 6.4.0-5; do
            cat <<STATUS
Package: linux-image-$v-generic
Version: $v
Status: install ok installed

Package: linux-modules-$v-generic
Version: $v
Status: install ok installed

Package: linux-headers-$v-generic
Version: $v
Status: install ok installed

STATUS
        done
    } > "$fake_root/var/lib/dpkg/status"
    for v in 6.0.0-1 6.1.0-2 6.2.0-3 6.3.0-4 6.4.0-5; do
        mkdir -p "$fake_root/usr/lib/modules/$v-generic" \
            "$fake_root/usr/src/linux-headers-$v-generic"
        touch "$fake_root/boot/vmlinuz-$v-generic" "$fake_root/boot/initrd.img-$v-generic"
        write_list "linux-image-$v-generic" "/boot/vmlinuz-$v-generic"
        write_list "linux-modules-$v-generic" "/usr/lib/modules/$v-generic" "/usr/lib/modules/$v-generic/kernel/drv.ko"
        write_list "linux-headers-$v-generic" "/usr/src/linux-headers-$v-generic" "/usr/src/linux-headers-$v-generic/include/x.h"
    done
}

# Orphaned build/support fixture: the 7.1.10.2 kernel was removed (no module
# tree and no image/modules package) while its linux-kbuild-7.1.10.2 support
# package survived; the still-installed 7.1.13.1 kernel keeps linux-kbuild-7.1.13.1.
# The kbuild packages own their own files, never the module tree, so they only
# surface through the support-package enumerator.
write_kbuild_fixture() {
    reset_fixture
    cat > "$fake_root/var/lib/dpkg/status" <<'STATUS'
Package: linux-image-7.1.13.1-tuxedo-amd64
Version: 7.1.13.1
Status: install ok installed

Package: linux-modules-7.1.13.1-tuxedo-amd64
Version: 7.1.13.1
Status: install ok installed

Package: linux-kbuild-7.1.10.2
Version: 7.1.10.2
Status: install ok installed

Package: linux-kbuild-7.1.13.1
Version: 7.1.13.1
Status: install ok installed

STATUS
    local new=7.1.13.1-tuxedo-amd64
    mkdir -p "$fake_root/usr/lib/modules/$new" \
        "$fake_root/usr/lib/linux-kbuild-7.1.10.2" \
        "$fake_root/usr/lib/linux-kbuild-7.1.13.1"
    touch "$fake_root/boot/vmlinuz-$new" "$fake_root/boot/initrd.img-$new"
    write_list "linux-image-$new" "/boot/vmlinuz-$new"
    write_list "linux-modules-$new" "/usr/lib/modules/$new" "/usr/lib/modules/$new/kernel/drv.ko"
    write_list "linux-kbuild-7.1.10.2" "/usr/lib/linux-kbuild-7.1.10.2/tools/Makefile"
    write_list "linux-kbuild-7.1.13.1" "/usr/lib/linux-kbuild-7.1.13.1/tools/Makefile"
}

# Leftover-kernel fixture (the REAL TUXEDO host symptom): one intact split kernel
# (7.3.0.1-tuxedo-amd64) plus four strays whose on-disk grouped files are gone --
# three image METAs left "removed but not purged" (Status: deinstall ok
# config-files, the `rc` flag; two TUXEDO linux-image-<v>-tuxedo-amd64 split
# metas whose binary/modules were removed, one stray Debian image
# linux-image-7.1.13+deb14-amd64) and one orphaned arch-independent common header
# (linux-headers-7.1.8.2-common-tuxedo, whose arch header and module tree are
# gone).  The intact kernel must stay protected; the image metas surface as
# incomplete (KERNEL_PARTIAL, removable through the existing partial action) and
# the common header as an orphaned header (KERNEL_ORPHANED_HEADERS).
write_tuxedo_strays_fixture() {
    reset_fixture
    cat > "$fake_root/var/lib/dpkg/status" <<'STATUS'
Package: linux-image-7.3.0.1-tuxedo-amd64
Version: 7.3.0.1
Depends: linux-binary-7.3.0.1-tuxedo-amd64 (= 7.3.0.1-1), linux-modules-7.3.0.1-tuxedo-amd64 (= 7.3.0.1-1)
Status: install ok installed

Package: linux-binary-7.3.0.1-tuxedo-amd64
Version: 7.3.0.1
Depends: linux-base-7.3.0.1-tuxedo-amd64 (= 7.3.0.1-1)
Status: install ok installed

Package: linux-modules-7.3.0.1-tuxedo-amd64
Version: 7.3.0.1
Depends: linux-base-7.3.0.1-tuxedo-amd64 (= 7.3.0.1-1)
Status: install ok installed

Package: linux-base-7.3.0.1-tuxedo-amd64
Version: 7.3.0.1
Status: install ok installed

Package: linux-headers-7.3.0.1-tuxedo-amd64
Version: 7.3.0.1
Depends: linux-headers-7.3.0.1-common-tuxedo (= 7.3.0.1-1)
Status: install ok installed

Package: linux-headers-7.3.0.1-common-tuxedo
Version: 7.3.0.1
Status: install ok installed

Package: linux-image-tuxedo-amd64
Version: 7.3.0.1.2
Depends: linux-image-7.3.0.1-tuxedo-amd64 (= 7.3.0.1-1)
Status: install ok installed

Package: linux-headers-tuxedo-amd64
Version: 7.3.0.1.2
Depends: linux-headers-7.3.0.1-tuxedo-amd64 (= 7.3.0.1-1)
Status: install ok installed

Package: linux-image-7.1.10.2-tuxedo-amd64
Version: 7.1.10.2
Depends: linux-binary-7.1.10.2-tuxedo-amd64 (= 7.1.10.2-1), linux-modules-7.1.10.2-tuxedo-amd64 (= 7.1.10.2-1)
Status: deinstall ok config-files

Package: linux-image-7.2.7.1-tuxedo-amd64
Version: 7.2.7.1
Depends: linux-binary-7.2.7.1-tuxedo-amd64 (= 7.2.7.1-1), linux-modules-7.2.7.1-tuxedo-amd64 (= 7.2.7.1-1)
Status: deinstall ok config-files

Package: linux-image-7.1.13+deb14-amd64
Version: 7.1.13+deb14
Status: deinstall ok config-files

Package: linux-headers-7.1.8.2-common-tuxedo
Version: 7.1.8.2
Status: install ok installed

STATUS
    local intact=7.3.0.1-tuxedo-amd64
    mkdir -p "$fake_root/usr/lib/modules/$intact" \
        "$fake_root/usr/src/linux-headers-$intact" \
        "$fake_root/usr/src/linux-headers-7.3.0.1-common-tuxedo"
    touch "$fake_root/boot/vmlinuz-$intact"
    # Only the intact kernel owns files; every stray owns none.
    write_list "linux-binary-$intact" "/boot/vmlinuz-$intact"
    write_list "linux-modules-$intact" "/usr/lib/modules/$intact" "/usr/lib/modules/$intact/kernel/drv.ko"
    write_list "linux-base-$intact" "/usr/share/doc/linux-base-$intact/copyright"
    write_list "linux-headers-$intact" "/usr/src/linux-headers-$intact" "/usr/src/linux-headers-$intact/include/x.h"
    write_list "linux-headers-7.3.0.1-common-tuxedo" "/usr/src/linux-headers-7.3.0.1-common-tuxedo" "/usr/src/linux-headers-7.3.0.1-common-tuxedo/include/y.h"
}

# Round 82 (the stale-evidence plan fix — the round-81b user finding): a
# two-kernel TUXEDO target whose NEWEST kernel (7.3.5+tux.1.2-txos-amd64) was
# collected WITHOUT its headers (the stale baseline shape) while the survivor
# (7.2.13+tux.1.1-tuxedo-amd64) is complete.  The managed metas pin the
# NEWEST (the managed-downgrade shape — the round-81b transcript).  The
# headers appear MID-SESSION as a half-configured arch headers package (the
# zfs postinst-failure class) via r82_add_half_configured_headers().
write_stale_headers_fixture() {
    reset_fixture
    cat > "$fake_root/var/lib/dpkg/status" <<'STATUS'
Package: linux-image-7.2.13+tux.1.1-tuxedo-amd64
Version: 7.2.13+tux.1.1
Depends: linux-binary-7.2.13+tux.1.1-tuxedo-amd64 (= 7.2.13+tux.1.1-1), linux-modules-7.2.13+tux.1.1-tuxedo-amd64 (= 7.2.13+tux.1.1-1)
Status: install ok installed

Package: linux-binary-7.2.13+tux.1.1-tuxedo-amd64
Version: 7.2.13+tux.1.1
Depends: linux-base-7.2.13+tux.1.1-tuxedo-amd64 (= 7.2.13+tux.1.1-1)
Status: install ok installed

Package: linux-modules-7.2.13+tux.1.1-tuxedo-amd64
Version: 7.2.13+tux.1.1
Depends: linux-base-7.2.13+tux.1.1-tuxedo-amd64 (= 7.2.13+tux.1.1-1)
Status: install ok installed

Package: linux-base-7.2.13+tux.1.1-tuxedo-amd64
Version: 7.2.13+tux.1.1
Status: install ok installed

Package: linux-headers-7.2.13+tux.1.1-tuxedo-amd64
Version: 7.2.13+tux.1.1
Depends: linux-headers-7.2.13+tux.1.1-common-tuxedo (= 7.2.13+tux.1.1-1)
Status: install ok installed

Package: linux-headers-7.2.13+tux.1.1-common-tuxedo
Version: 7.2.13+tux.1.1
Status: install ok installed

Package: linux-image-7.3.5+tux.1.2-txos-amd64
Version: 7.3.5+tux.1.2
Depends: linux-binary-7.3.5+tux.1.2-txos-amd64 (= 7.3.5+tux.1.2-1), linux-modules-7.3.5+tux.1.2-txos-amd64 (= 7.3.5+tux.1.2-1)
Status: install ok installed

Package: linux-binary-7.3.5+tux.1.2-txos-amd64
Version: 7.3.5+tux.1.2
Depends: linux-base-7.3.5+tux.1.2-txos-amd64 (= 7.3.5+tux.1.2-1)
Status: install ok installed

Package: linux-modules-7.3.5+tux.1.2-txos-amd64
Version: 7.3.5+tux.1.2
Depends: linux-base-7.3.5+tux.1.2-txos-amd64 (= 7.3.5+tux.1.2-1)
Status: install ok installed

Package: linux-base-7.3.5+tux.1.2-txos-amd64
Version: 7.3.5+tux.1.2
Status: install ok installed

Package: linux-image-tuxedo
Version: 7.3.5+tux.1.2.2
Depends: linux-image-7.3.5+tux.1.2-txos-amd64 (= 7.3.5+tux.1.2-1)
Status: install ok installed

Package: linux-headers-tuxedo-amd64
Version: 7.3.5+tux.1.2.2
Depends: linux-headers-7.3.5+tux.1.2-txos-amd64 (= 7.3.5+tux.1.2-1)
Status: install ok installed

STATUS
    local old=7.2.13+tux.1.1-tuxedo-amd64 new=7.3.5+tux.1.2-txos-amd64
    mkdir -p "$fake_root/usr/lib/modules/$old" "$fake_root/usr/lib/modules/$new" \
        "$fake_root/usr/src/linux-headers-$old" \
        "$fake_root/usr/src/linux-headers-7.2.13+tux.1.1-common-tuxedo"
    touch "$fake_root/boot/vmlinuz-$old" "$fake_root/boot/vmlinuz-$new" \
        "$fake_root/boot/initrd.img-$old" "$fake_root/boot/initrd.img-$new"
    write_list "linux-binary-$old" "/boot/vmlinuz-$old"
    write_list "linux-modules-$old" "/usr/lib/modules/$old" "/usr/lib/modules/$old/kernel/drv.ko"
    write_list "linux-base-$old" "/usr/share/doc/linux-base-$old/copyright"
    write_list "linux-headers-$old" "/usr/src/linux-headers-$old" "/usr/src/linux-headers-$old/include/x.h"
    write_list "linux-headers-7.2.13+tux.1.1-common-tuxedo" "/usr/src/linux-headers-7.2.13+tux.1.1-common-tuxedo" "/usr/src/linux-headers-7.2.13+tux.1.1-common-tuxedo/include/y.h"
    write_list "linux-binary-$new" "/boot/vmlinuz-$new"
    write_list "linux-modules-$new" "/usr/lib/modules/$new" "/usr/lib/modules/$new/kernel/drv.ko"
    write_list "linux-base-$new" "/usr/share/doc/linux-base-$new/copyright"
    # The newest kernel's headers are deliberately ABSENT: the stale baseline
    # is collected from this state, and the headers appear mid-session.
}

# The mid-session mutation (the round-81b flow): the install-missing-headers
# apply failed at the header postinst's dkms autoinstall, leaving the arch
# headers package HALF-CONFIGURED while the common headers installed cleanly.
r82_add_half_configured_headers() {
    cat >> "$fake_root/var/lib/dpkg/status" <<'STATUS'

Package: linux-headers-7.3.5+tux.1.2-txos-amd64
Version: 7.3.5+tux.1.2
Depends: linux-headers-7.3.5+tux.1.2-common-txos (= 7.3.5+tux.1.2-1)
Status: install ok half-configured

Package: linux-headers-7.3.5+tux.1.2-common-txos
Version: 7.3.5+tux.1.2
Status: install ok installed
STATUS
    mkdir -p "$fake_root/usr/src/linux-headers-7.3.5+tux.1.2-txos-amd64" \
             "$fake_root/usr/src/linux-headers-7.3.5+tux.1.2-common-txos"
    write_list "linux-headers-7.3.5+tux.1.2-txos-amd64" \
        "/usr/src/linux-headers-7.3.5+tux.1.2-txos-amd64" \
        "/usr/src/linux-headers-7.3.5+tux.1.2-txos-amd64/include/x.h"
    write_list "linux-headers-7.3.5+tux.1.2-common-txos" \
        "/usr/src/linux-headers-7.3.5+tux.1.2-common-txos" \
        "/usr/src/linux-headers-7.3.5+tux.1.2-common-txos/include/y.h"
}

source <(sed '/^main "$@"/d' "$HELPER")
trap cleanup_sandbox EXIT

# Round 60 (Finding 1c): the kernel reinstall preflights the broken-dpkg
# state; the sandbox stubs the preflight (the clean-fixture cases exercise the
# kernel flows, not the preflight — the preflight itself is the round-196
# class covered elsewhere).
preflight_package_manager_not_interrupted() { return 0; }
rearm_preflight_stub() { preflight_package_manager_not_interrupted() { return 0; }; }
trap - EXIT INT TERM HUP
# D-C38 (the per-run /tmp residue): sourcing the helper registered its own
# EXIT trap (cleanup), which the line above deliberately clears — but that
# also dropped the sandbox cleanup, and EVERY later helper re-source (the
# per-scenario reset below) re-registers the helper's EXIT trap over the
# sandbox one.  Re-arm the sandbox cleanup after the clear here AND after
# every re-source (the paired `trap cleanup_sandbox EXIT` lines) so the
# sandbox mktemp dir is removed deterministically on EVERY exit path instead
# of leaking one /tmp/tmp.* dir per run.  The re-armed trap fires only at
# this process's own exit — subshells never run an inherited EXIT trap — and
# it replaces only the EXIT trap, never the helper's signal traps.
trap cleanup_sandbox EXIT

# Round 118 (helper performance change): kernel_inventory_collect gained a
# collect-once flag (the combined diagnostic collects the inventory once and
# the preamble subshells/section reuse it).  Production resets that flag in
# repair_change_status on every changed mutation; this multi-scenario harness
# mutates the fixture directly, so its scenario collects reset the flag first
# (the flag is a freshness memo, never part of the cleanup semantics under
# test).
recollect_kernel_inventory() { KERNEL_INVENTORY_COLLECTED=0; kernel_inventory_collect; }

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
running_kernel_version() { printf '%s\n' "${FAKE_RUNNING-7.1.9.1-tuxedo-amd64}"; }

TARGET_ROOT="$fake_root"
RUNNING_HOST_MODE=0
SESSION_DIR="$sandbox/session"
SESSION_LOG="$sandbox/session.log"
mkdir -p "$SESSION_DIR"
: > "$SESSION_LOG"

# ---- MOD-2/CAL-1 delete-path validators (valid_kver / safe_rm_tree) ---------
for v in 6.18.55-0-lts lts-2 6.1.9-0 a_b+c 6.6.52+tuxedo; do
    valid_kver "$v" || fail "valid_kver must accept a real kernel version: $v"
done
for v in '' 'a b' '../x' 'x/y' '-lts' 'x;rm -rf /' '$(id)' 'x'$'\n''y'; do
    valid_kver "$v" && fail "valid_kver must refuse a non-kernel token: $v"
done
safe_root="$(mktemp -d)"
mkdir -p "$safe_root/base/sub" "$safe_root/sibling"
touch "$safe_root/base/sub/file" "$safe_root/sibling/keep" "$safe_root/base/keep"
safe_rm_tree "$safe_root/base" "sub" \
    || fail 'safe_rm_tree must remove a valid relative tree'
[[ ! -e "$safe_root/base/sub" ]] || fail 'safe_rm_tree did not remove the tree'
[[ -e "$safe_root/base/keep" && -e "$safe_root/sibling/keep" ]] \
    || fail 'safe_rm_tree removed files outside the target'
mkdir -p "$safe_root/base/sub"
safe_rm_tree "$safe_root/base" "../sibling" \
    && fail 'safe_rm_tree must refuse a .. traversal'
[[ -e "$safe_root/sibling/keep" ]] || fail 'the traversal refusal removed the sibling'
safe_rm_tree "$safe_root/base" "/etc" \
    && fail 'safe_rm_tree must refuse an absolute rel'
safe_rm_tree "" "sub" && fail 'safe_rm_tree must refuse an empty base'
safe_rm_tree "$safe_root/base" "" && fail 'safe_rm_tree must refuse an empty rel'
safe_rm_tree / "usr" && fail 'safe_rm_tree must refuse a root base'
safe_rm_tree "$safe_root/base" "." && fail 'safe_rm_tree must refuse a . rel'
safe_rm_tree "$safe_root/base" ".." && fail 'safe_rm_tree must refuse a .. rel'
safe_rm_tree "$safe_root/base" "sub/../../x" \
    && fail 'safe_rm_tree must refuse an embedded traversal'
safe_rm_tree "relative/base" "sub" \
    && fail 'safe_rm_tree must refuse a relative base'
safe_rm_tree "$safe_root/base" "sub/./x" \
    && fail 'safe_rm_tree must refuse a dot segment'
[[ -d "$safe_root/base/sub" && -d "$safe_root/sibling" ]] \
    || fail 'a refused safe_rm_tree removed something'
rm -rf -- "$safe_root"

# ---- MOD-1 Alpine kernel-suffix allowlist -----------------------------------
# A hostile flavor text must never reach a path or a command; a conforming
# flavor (dash, version-shaped, underscore/plus) still pairs.
mod1_root="$(mktemp -d)"
mkdir -p "$mod1_root/lib/modules/6.18.52-0-lts" "$mod1_root/lib/modules/7.0.0-evil" \
         "$mod1_root/lib/modules/8.1.9-0" "$mod1_root/lib/modules/9.0.0-a_b+c" "$mod1_root/boot"
printf '%s\n' '-lts' > "$mod1_root/lib/modules/6.18.52-0-lts/kernel-suffix"
printf '%s\n' "x';>f;'" > "$mod1_root/lib/modules/7.0.0-evil/kernel-suffix"
printf '%s\n' '6.1.9-0' > "$mod1_root/lib/modules/8.1.9-0/kernel-suffix"
printf '%s\n' 'a_b+c' > "$mod1_root/lib/modules/9.0.0-a_b+c/kernel-suffix"
: > "$mod1_root/boot/vmlinuz-lts"
: > "$mod1_root/boot/vmlinuz-x';>f;'"
: > "$mod1_root/boot/vmlinuz-6.1.9-0"
: > "$mod1_root/boot/vmlinuz-a_b+c"
TARGET_ROOT="$mod1_root"
mod1_out="$(alpine_kernel_pairs)"
grep -Fqx '6.18.52-0-lts lts /boot/vmlinuz-lts /boot/initramfs-lts' <<<"$mod1_out" \
    || fail 'the conforming lts suffix must still pair'
grep -Fqx '8.1.9-0 6.1.9-0 /boot/vmlinuz-6.1.9-0 /boot/initramfs-6.1.9-0' <<<"$mod1_out" \
    || fail 'a version-shaped suffix must still pair'
grep -Fqx '9.0.0-a_b+c a_b+c /boot/vmlinuz-a_b+c /boot/initramfs-a_b+c' <<<"$mod1_out" \
    || fail 'an underscore/plus suffix must still pair'
grep -q "x';>f;'" <<<"$mod1_out" \
    && fail 'the hostile kernel suffix was interpolated into the pairing output'
grep -q '7.0.0-evil' <<<"$mod1_out" \
    && fail 'the hostile-suffix kernel was paired'
[[ ! -e "$mod1_root/f;" ]] || fail 'the hostile suffix left an injection side effect'
grep -Fq "sh -c 'zcat -- \"\$1\" | cpio -t >/dev/null 2>&1' sh \"\$image\"" "$HELPER" \
    || fail 'the Alpine initramfs verify must pass the image positionally, never interpolated'
rm -rf -- "$mod1_root"

# ---- MOD-2 zombie cleanup refuses a hostile kver (CAL-1) --------------------
zombie_root="$(mktemp -d)"
mkdir -p "$zombie_root/usr/lib/modules/9.9.9" "$zombie_root/lib/modules/9.9.9"
TARGET_ROOT="$zombie_root"
set +e
zombie_out="$(apt_kernel_zombie_cleanup '9.9.9; rm -rf /' 2>&1)"
zombie_rc=$?
set -e
[[ "$zombie_rc" -ne 0 ]] || fail 'a hostile kver must be refused by the zombie cleanup'
grep -q 'kernel-zombie-refused' <<<"$zombie_out" \
    || fail 'the zombie refusal must leave keyed evidence'
[[ -d "$zombie_root/usr/lib/modules/9.9.9" && -d "$zombie_root/lib/modules/9.9.9" ]] \
    || fail 'the refused zombie cleanup removed the module trees'
rm -rf -- "$zombie_root"
TARGET_ROOT="$fake_root"

# ---- MOD-2 follow-up: suffix/pkgbase shape gates on the boot-image deletes --
# A hostile flavor/pkgbase text is refused with evidence and the boot images
# are left in place (the module tree itself is still swept); conforming
# values still delete their named boot images.
follow_root="$(mktemp -d)"
mkdir -p "$follow_root/usr/lib/modules/9.9.9-alpine" "$follow_root/usr/lib/modules/8.0.0-alpine" \
         "$follow_root/usr/lib/modules/9.9.9-arch" "$follow_root/usr/lib/modules/7.0.0-arch" \
         "$follow_root/boot" "$follow_root/etc"
printf '%s\n' "x';>f;'" > "$follow_root/usr/lib/modules/9.9.9-alpine/kernel-suffix"
printf '%s\n' '-lts' > "$follow_root/usr/lib/modules/8.0.0-alpine/kernel-suffix"
printf '%s\n' '../../etc/pwned' > "$follow_root/usr/lib/modules/9.9.9-arch/pkgbase"
printf 'linux-lts\n' > "$follow_root/usr/lib/modules/7.0.0-arch/pkgbase"
: > "$follow_root/boot/vmlinuz-x';>f;'"
: > "$follow_root/boot/initramfs-x';>f;'"
: > "$follow_root/boot/vmlinuz-lts"
: > "$follow_root/boot/initramfs-lts"
: > "$follow_root/boot/vmlinuz-linux-lts"
: > "$follow_root/boot/initramfs-linux-lts.img"
: > "$follow_root/boot/initramfs-linux-lts-fallback.img"
touch "$follow_root/etc/pwned"
TARGET_ROOT="$follow_root"
# Hostile Alpine suffix: module tree swept, boot images kept, evidence logged.
follow_out="$(alpine_apk_kernel_zombie_cleanup '9.9.9-alpine' 2>&1 || true)"
[[ ! -d "$follow_root/usr/lib/modules/9.9.9-alpine" ]] \
    || fail 'the apk zombie cleanup must still sweep the module tree'
[[ -f "$follow_root/boot/vmlinuz-x';>f;'" && -f "$follow_root/boot/initramfs-x';>f;'" ]] \
    || fail 'a hostile apk kernel suffix must not delete the boot images'
grep -q 'kernel-zombie-refused' <<<"$follow_out" \
    || fail 'the hostile apk suffix refusal must leave keyed evidence'
[[ ! -e "$follow_root/f;" ]] || fail 'the hostile apk suffix left an injection side effect'
# Conforming Alpine suffix: module tree and boot images cleaned.
alpine_apk_kernel_zombie_cleanup '8.0.0-alpine' >/dev/null 2>&1
[[ ! -d "$follow_root/usr/lib/modules/8.0.0-alpine" && ! -f "$follow_root/boot/vmlinuz-lts" \
    && ! -f "$follow_root/boot/initramfs-lts" ]] \
    || fail 'a conforming apk suffix must still clean its boot images'
# Hostile pacman pkgbase: module tree swept, boot images (and any traversal
# target) kept, evidence logged.
follow_out="$(pacman_kernel_zombie_cleanup '9.9.9-arch' 2>&1 || true)"
[[ ! -d "$follow_root/usr/lib/modules/9.9.9-arch" ]] \
    || fail 'the pacman zombie cleanup must still sweep the module tree'
[[ -f "$follow_root/etc/pwned" ]] \
    || fail 'a hostile pacman pkgbase must never delete outside the boot image set'
grep -q 'kernel-zombie-refused' <<<"$follow_out" \
    || fail 'the hostile pacman pkgbase refusal must leave keyed evidence'
# Conforming pacman pkgbase (real Arch flavors pass the shape): cleaned.
pacman_kernel_zombie_cleanup '7.0.0-arch' >/dev/null 2>&1
[[ ! -d "$follow_root/usr/lib/modules/7.0.0-arch" && ! -f "$follow_root/boot/vmlinuz-linux-lts" \
    && ! -f "$follow_root/boot/initramfs-linux-lts.img" \
    && ! -f "$follow_root/boot/initramfs-linux-lts-fallback.img" ]] \
    || fail 'a conforming pacman pkgbase must still clean its boot images'
for follow_pb in linux linux-lts linux-zen linux-hardened; do
    [[ "$follow_pb" =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ ]] \
        || fail "a real Arch pkgbase must pass the shape check: $follow_pb"
done
# The apt common-headers dir delete is routed through safe_rm_tree: a
# shape-guarded dir is removed, a traversal entry is refused and survives.
# The kver used below deliberately differs from the common-headers dir name
# so the /usr/src/linux-headers-"$kver"* glob cannot be the remover.  The
# probe stubs are subshell-scoped so they never leak into later sections.
mkdir -p "$follow_root/usr/src/linux-headers-6.1.0-common" "$follow_root/usr/src/escape"
touch "$follow_root/usr/src/linux-headers-6.1.0-common/x.h" "$follow_root/usr/src/escape/keep"
(
    apt_package_owned_dirs() { printf '%s\n' '/usr/src/linux-headers-6.1.0-common' '/usr/src/other'; }
    apt_kernel_zombie_cleanup '6.3.0' linux-headers-6.1.0-common >/dev/null 2>&1
) || fail 'the apt zombie cleanup failed on the safe_rm_tree fixture'
[[ ! -d "$follow_root/usr/src/linux-headers-6.1.0-common" ]] \
    || fail 'the apt common-headers dir must still be removed through safe_rm_tree'
(
    apt_package_owned_dirs() { printf '%s\n' '/usr/src/linux-headers-../escape'; }
    apt_kernel_zombie_cleanup '6.4.0' linux-headers-6.1.0-common >/dev/null 2>&1
) || true
[[ -e "$follow_root/usr/src/escape/keep" ]] \
    || fail 'an apt traversal dir entry must be refused by safe_rm_tree'
rm -rf -- "$follow_root"
TARGET_ROOT="$fake_root"

# ---- TUXEDO inventory: grouping, protection set, removable plan -------------
write_tuxedo_fixture
meta="$(apt_managed_kernel_metapackage)"
grep -qx 'linux-headers-tuxedo-amd64' <<<"$meta" \
    || fail "managed metapackage must include linux-headers-tuxedo-amd64: $(echo "$meta")"
grep -qx 'linux-image-tuxedo' <<<"$meta" \
    || fail "managed metapackage must include linux-image-tuxedo: $(echo "$meta")"

recollect_kernel_inventory
[[ -z "$KERNEL_RUNNING" ]] || fail "a repair target has no running kernel: $KERNEL_RUNNING"
[[ "$KERNEL_LATEST" == 7.1.9.1-tuxedo-amd64 ]] || fail "latest kernel: $KERNEL_LATEST"
[[ "${#KERNEL_INVENTORY_VERSIONS[@]}" -eq 2 ]] || fail "version count: ${#KERNEL_INVENTORY_VERSIONS[@]}"
[[ "${#KERNEL_REMOVABLE[@]}" -eq 1 ]] || fail "removable count: ${#KERNEL_REMOVABLE[@]}"
[[ "${KERNEL_REMOVABLE[0]}" == 7.1.8.2-tuxedo-amd64 ]] || fail "removable version: ${KERNEL_REMOVABLE[0]}"
[[ "${#KERNEL_METAPACKAGES[@]}" -eq 2 ]] || fail "metapackage count: ${#KERNEL_METAPACKAGES[@]}"

# The old kernel's plan is exactly image+modules+arch-headers+common-headers.
rem_pkgs="${KERNEL_REMOVABLE_PKGS[*]}"
for p in linux-image-7.1.8.2-tuxedo-amd64 linux-modules-7.1.8.2-tuxedo-amd64 \
         linux-headers-7.1.8.2-tuxedo-amd64 linux-headers-7.1.8.2-common-tuxedo; do
    grep -q "$p" <<<"$rem_pkgs" || fail "removable plan missing $p"
done
[[ "$(wc -w <<<"$rem_pkgs" | tr -d '[:space:]')" -eq 4 ]] \
    || fail "removable plan must hold exactly 4 packages: $rem_pkgs"
# The protected kernel keeps its common headers and both metapackages.
kernel_package_is_removable linux-headers-7.1.9.1-common-tuxedo \
    && fail 'the protected kernel common headers must never be removable'
kernel_package_is_removable linux-headers-tuxedo-amd64 \
    && fail 'the headers metapackage must never be removable'
kernel_package_is_removable linux-image-tuxedo \
    && fail 'the image metapackage must never be removable'

# ---- capability gate -------------------------------------------------------
if reason="$(kernels_unavailable_reason)"; then
    : # available
else
    fail "kernels should be available with a removable kernel; got $reason"
fi

# ---- diagnostic evidence ---------------------------------------------------
output="$(diagnostic_kernel || true)"
grep -q '^Kernel inventory: total=2 protected=1 removable=1 backend=apt/dpkg$' <<<"$output" \
    || fail 'kernel inventory summary wrong'
grep -q '^Kernel removable: 7.1.8.2-tuxedo-amd64 size=.* pkgs=.*linux-headers-7.1.8.2-common-tuxedo.*$' <<<"$output" \
    || fail 'removable line must carry the grouped common headers'
grep -q '^Kernel protected: linux-headers-tuxedo-amd64 role=metapackage$' <<<"$output" \
    || fail 'headers metapackage protected line missing'
grep -q '^Kernel protected: linux-image-tuxedo role=metapackage$' <<<"$output" \
    || fail 'image metapackage protected line missing'

# ---- cached-baseline parser round-trip --------------------------------------
# Parsing the cached `kernel` diagnostic section must reconstruct the same
# inventory globals kernel_inventory_collect sets, without re-collecting.
write_tuxedo_fixture
FAKE_RUNNING=7.1.9.1-tuxedo-amd64
recollect_kernel_inventory
baseline_text="$(diagnostic_kernel_inventory || true)"
KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
# Wipe every inventory global so the parse is provably rebuilding from the
# baseline rather than reusing the collected state.
KERNEL_INVENTORY_VERSIONS=()
KERNEL_INVENTORY_PKGS=()
KERNEL_INVENTORY_SIZES=()
KERNEL_RUNNING=""
KERNEL_LATEST=""
KERNEL_REPO_LATEST=""
KERNEL_METAPACKAGES=()
KERNEL_MANAGED=()
KERNEL_REMOVABLE=()
KERNEL_REMOVABLE_PKGS=()
KERNEL_LATEST_PKGS=()
KERNEL_MISSING_HEADERS=()
KERNEL_ORPHANED_HEADERS=()
KERNEL_ORPHANED_KERNELS=()
KERNEL_ORPHANED_SUPPORT_VERSIONS=()
KERNEL_ORPHANED_SUPPORT_PKGS=()
KERNEL_PARTIAL=()
parse_cached_kernel_inventory
[[ -z "$KERNEL_RUNNING" ]] || fail "a cached target diagnostic must parse to an empty running kernel: $KERNEL_RUNNING"
[[ "$KERNEL_LATEST" == 7.1.9.1-tuxedo-amd64 ]] || fail "parsed latest kernel: $KERNEL_LATEST"
[[ "${#KERNEL_INVENTORY_VERSIONS[@]}" -eq 2 ]] || fail "parsed version count: ${#KERNEL_INVENTORY_VERSIONS[@]}"
[[ "${#KERNEL_REMOVABLE[@]}" -eq 1 && "${KERNEL_REMOVABLE[0]}" == 7.1.8.2-tuxedo-amd64 ]] \
    || fail "parsed removable: ${KERNEL_REMOVABLE[*]}"
[[ "${#KERNEL_METAPACKAGES[@]}" -eq 2 ]] || fail "parsed metapackage count: ${#KERNEL_METAPACKAGES[@]}"
rem_pkgs="${KERNEL_REMOVABLE_PKGS[*]}"
for p in linux-image-7.1.8.2-tuxedo-amd64 linux-modules-7.1.8.2-tuxedo-amd64 \
         linux-headers-7.1.8.2-tuxedo-amd64 linux-headers-7.1.8.2-common-tuxedo; do
    grep -q "$p" <<<"$rem_pkgs" || fail "parsed removable plan missing $p"
done
[[ "$(wc -w <<<"$rem_pkgs" | tr -d '[:space:]')" -eq 4 ]] \
    || fail "parsed removable plan must hold exactly 4 packages: $rem_pkgs"
kernel_package_is_removable linux-image-tuxedo \
    && fail 'the parsed image metapackage must never be removable'

# ---- cached-baseline fail-closed --------------------------------------------
# A missing baseline fails closed with "run diagnostics first".
KERNEL_BASELINE_B64=""
set +e
refusal_out="$(parse_cached_kernel_inventory 2>&1)"
refusal_rc=$?
set -e
[[ "$refusal_rc" -ne 0 ]] || fail 'a missing cached baseline must fail closed'
grep -q 'no cached kernel inventory baseline' <<<"$refusal_out" \
    || fail 'the missing-baseline refusal must name the cached baseline'
# A baseline that names no installed kernels fails closed too.
KERNEL_BASELINE_B64="$(printf 'Kernel running: 7.1.9.1-tuxedo-amd64\n' | base64 | tr -d '\n')"
set +e
refusal_out="$(parse_cached_kernel_inventory 2>&1)"
refusal_rc=$?
set -e
[[ "$refusal_rc" -ne 0 ]] || fail 'a baseline without installed kernels must fail closed'
KERNEL_BASELINE_B64=""

# ---- empty-inventory + repo-latest parses (Arch stale-running-kernel) --------
# The Arch stale-running-kernel state reports total=0 with a repository-latest,
# so an empty inventory must parse when a repo-latest kernel is known (the
# install-repo-latest recovery needs no installed kernels), and must still fail
# closed when no repo-latest is known.
KERNEL_BASELINE_B64="$(printf '%s' 'Kernel running: 7.2.8-arch1-2
Kernel latest: unknown
Kernel repository latest: 7.2.9-arch1-1
' | base64 | tr -d '\n')"
KERNEL_INVENTORY_VERSIONS=()
KERNEL_RUNNING=""
KERNEL_LATEST=""
KERNEL_REPO_LATEST=""
parse_cached_kernel_inventory
[[ "${#KERNEL_INVENTORY_VERSIONS[@]}" -eq 0 ]] \
    || fail "empty inventory must stay empty: ${KERNEL_INVENTORY_VERSIONS[*]}"
[[ "$KERNEL_REPO_LATEST" == 7.2.9-arch1-1 ]] \
    || fail "repo-latest: ${KERNEL_REPO_LATEST:-<empty>}"
[[ "$KERNEL_RUNNING" == 7.2.8-arch1-2 ]] \
    || fail "running kernel: ${KERNEL_RUNNING:-<empty>}"
[[ -z "$KERNEL_LATEST" ]] \
    || fail "Kernel latest: unknown must leave KERNEL_LATEST empty: $KERNEL_LATEST"

# The same empty inventory with no repo-latest still fails closed.
KERNEL_BASELINE_B64="$(printf '%s' 'Kernel running: 7.2.8-arch1-2
Kernel latest: unknown
' | base64 | tr -d '\n')"
KERNEL_REPO_LATEST=""
set +e
refusal_out="$(parse_cached_kernel_inventory 2>&1)"
refusal_rc=$?
set -e
[[ "$refusal_rc" -ne 0 ]] || fail 'an empty inventory with no repo-latest must fail closed'
grep -q 'names no installed kernels' <<<"$refusal_out" \
    || fail 'the empty-inventory refusal must name the installed-kernel baseline'
KERNEL_BASELINE_B64=""

# ---- stale-baseline running-kernel re-check fails closed (HOST only) ---------
# The running kernel changed since the diagnostic, so the baseline's protection
# set is stale: the repair action must fail closed before any mutation.  This
# fresh re-verification is a host-only safety invariant (a repair target has no
# running kernel to re-verify).
RUNNING_HOST_MODE=1
write_tuxedo_fixture
FAKE_RUNNING=7.1.9.1-tuxedo-amd64
recollect_kernel_inventory
baseline_text="$(diagnostic_kernel_inventory || true)"
KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
# The running kernel is now the OLDER kernel, not the baseline's running kernel.
FAKE_RUNNING=7.1.8.2-tuxedo-amd64
set +e
refusal_out="$(repair_kernel_remove_oldest 2>&1)"
refusal_rc=$?
set -e
[[ "$refusal_rc" -ne 0 ]] || fail 'a changed running kernel must fail closed before removal'
grep -q 'running kernel changed' <<<"$refusal_out" \
    || fail 'the stale-running-kernel refusal must name the changed kernel'
RUNNING_HOST_MODE=0
FAKE_RUNNING=7.1.9.1-tuxedo-amd64
KERNEL_BASELINE_B64=""

# ---- validator -------------------------------------------------------------
sim_ok='Reading package lists...
Remv linux-image-7.1.8.2-tuxedo-amd64 [7.1.8.2]
Remv linux-modules-7.1.8.2-tuxedo-amd64 [7.1.8.2]
Remv linux-headers-7.1.8.2-tuxedo-amd64 [7.1.8.2]
Remv linux-headers-7.1.8.2-common-tuxedo [7.1.8.2]
0 upgraded, 0 newly installed, 4 to remove and 0 not upgraded.'
apt_kernel_removal_is_safe "$sim_ok" || fail 'validator must accept the exact removable set'
apt_kernel_removal_is_safe 'Remv linux-image-7.1.9.1-tuxedo-amd64 [7.1.9.1]' \
    && fail 'validator must refuse the latest kernel'
apt_kernel_removal_is_safe 'Remv linux-headers-7.1.9.1-common-tuxedo [7.1.9.1]' \
    && fail 'validator must refuse the protected kernel common headers'
apt_kernel_removal_is_safe 'Remv linux-headers-tuxedo-amd64 [7.1.9.1.2]' \
    && fail 'validator must refuse the headers metapackage'
apt_kernel_removal_is_safe 'Remv linux-image-tuxedo [7.1.9.1.2]' \
    && fail 'validator must refuse the image metapackage'
apt_kernel_removal_is_safe 'Remv systemd [255]' \
    && fail 'validator must refuse protected essentials'
apt_kernel_removal_is_safe 'Remv unrelated-package [1.0]' \
    && fail 'validator must refuse any package outside the removable set'

# Round 74 (the removal completion): the apply stub emulates the real apt
# transaction for the named packages — their records leave the fixture dpkg
# status — so the stage's post-apply absence proof (the residue completion)
# reads the same live state a real removal leaves behind.
emulate_apply_removal() {
    # Round 82: exact-substring stanza matching (index, never a regex) — the
    # previous `$0 !~ /^Package: <pkg>\n/m` form treated the package name as an
    # ERE, so a name carrying a `+` (the real TUXEDO 7.3.5+tux.1.2 shape) never
    # matched and the record survived the emulated removal (and the GNU-awk
    # `\n`/`m` regex carried the round-76 harness hazard).
    awk -v names="$*" 'BEGIN { RS = ""; ORS = "\n\n" } {
        keep = 1
        n = split(names, want, " ")
        for (j = 1; j <= n; j++) {
            if (index($0, "Package: " want[j] "\n")) keep = 0
        }
        if (keep) print
    }' "$fake_root/var/lib/dpkg/status" > "$fake_root/var/lib/dpkg/status.new"
    mv "$fake_root/var/lib/dpkg/status.new" "$fake_root/var/lib/dpkg/status"
}

# ---- removal backend (apply argv correctness) ------------------------------
: > "$sandbox/apply.log"
: > "$sandbox/rollback.log"
run_selected_chroot() {
    printf '%s\n' \
        'Reading package lists...' \
        'Remv linux-image-7.1.8.2-tuxedo-amd64 [7.1.8.2]' \
        'Remv linux-modules-7.1.8.2-tuxedo-amd64 [7.1.8.2]' \
        'Remv linux-headers-7.1.8.2-tuxedo-amd64 [7.1.8.2]' \
        'Remv linux-headers-7.1.8.2-common-tuxedo [7.1.8.2]' \
        '0 upgraded, 0 newly installed, 4 to remove and 0 not upgraded.'
    return 0
}
run_chroot_try_display() {
    local label="$1"; shift
    if [[ "$label" == *reinstall-protected-kernels* ]]; then
        printf 'reinstall\n' >> "$sandbox/rollback.log"
        printf '%s\n' "$@" >> "$sandbox/rollback.log"
        CHROOT_TRY_RC=0
        return 0
    fi
    CHROOT_TRY_RC=0
    CHROOT_TRY_OUTPUT=''
    printf '%s\n' "$@" >> "$sandbox/apply.log"
    emulate_apply_removal linux-image-7.1.8.2-tuxedo-amd64 linux-modules-7.1.8.2-tuxedo-amd64 \
        linux-headers-7.1.8.2-tuxedo-amd64 linux-headers-7.1.8.2-common-tuxedo
    return 0
}
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
status_line="$(apt_kernel_cleanup_stage)"
grep -q '^Repair change status kernels: changed$' <<<"$status_line" \
    || fail 'kernel removal must report changed'
if grep -qE '7\.1\.13\.1|linux-headers-tuxedo-amd64|linux-image-tuxedo' "$sandbox/apply.log"; then
    fail "protected package leaked into the removal list: $(tr '\n' ' ' < "$sandbox/apply.log")"
fi
grep -q 'linux-image-7.1.8.2-tuxedo-amd64' "$sandbox/apply.log" \
    || fail 'the superseded kernel image package was not in the removal list'
grep -q 'linux-headers-7.1.8.2-common-tuxedo' "$sandbox/apply.log" \
    || fail 'the grouped common headers were not in the removal list'
[[ ! -s "$sandbox/rollback.log" ]] || fail 'no rollback must run on a clean removal'

# ---- rollback completeness (metapackage + common headers restored) ---------
write_tuxedo_fixture
recollect_kernel_inventory
: > "$sandbox/rollback.log"
run_chroot_try_display() {
    local label="$1"; shift
    if [[ "$label" == *reinstall-protected-kernels* ]]; then
        printf 'reinstall\n' >> "$sandbox/rollback.log"
        printf '%s\n' "$@" >> "$sandbox/rollback.log"
        CHROOT_TRY_RC=0
        return 0
    fi
    CHROOT_TRY_RC=0
    CHROOT_TRY_OUTPUT=''
    # Simulate the transaction cascade-removing the running kernel's headers
    # metapackage and its common headers.
    emulate_apply_removal linux-headers-tuxedo-amd64 linux-headers-7.1.9.1-common-tuxedo
    return 0
}
set +e
rollback_out="$(apt_kernel_cleanup_stage 2>&1)"
rollback_rc=$?
set -e
[[ "$rollback_rc" -ne 0 ]] || fail 'a protected-kernel removal must fail the stage'
grep -q 'protected kernel was removed; restored' <<<"$rollback_out" \
    || fail 'the rollback failure message must name the restored protected kernel'
[[ -s "$sandbox/rollback.log" ]] || fail 'the rollback must reinstall the protected packages'
grep -q 'linux-headers-tuxedo-amd64' "$sandbox/rollback.log" \
    || fail 'the rollback must restore the headers metapackage'
grep -q 'linux-headers-7.1.9.1-common-tuxedo' "$sandbox/rollback.log" \
    || fail 'the rollback must restore the common headers'
grep -q 'linux-image-tuxedo' "$sandbox/rollback.log" \
    || fail 'the rollback must restore the image metapackage'

# ---- zombie cleanup on failed purge ----------------------------------------
write_tuxedo_fixture
# Exercise the alternate module-tree layout and the initrd image too.
mkdir -p "$fake_root/lib/modules/7.1.8.2-tuxedo-amd64"
touch "$fake_root/lib/modules/7.1.8.2-tuxedo-amd64/drv.ko"
apt_kernel_zombie_cleanup 7.1.8.2-tuxedo-amd64 linux-headers-7.1.8.2-common-tuxedo
[[ ! -d "$fake_root/usr/lib/modules/7.1.8.2-tuxedo-amd64" ]] \
    || fail 'zombie cleanup must remove the module tree'
[[ ! -d "$fake_root/lib/modules/7.1.8.2-tuxedo-amd64" ]] \
    || fail 'zombie cleanup must remove the /lib module tree'
[[ ! -d "$fake_root/usr/src/linux-headers-7.1.8.2-tuxedo-amd64" ]] \
    || fail 'zombie cleanup must remove the arch headers tree'
[[ ! -d "$fake_root/usr/src/linux-headers-7.1.8.2-common" ]] \
    || fail 'zombie cleanup must remove the common headers tree'
[[ ! -f "$fake_root/boot/vmlinuz-7.1.8.2-tuxedo-amd64" ]] \
    || fail 'zombie cleanup must remove the vmlinuz image'
[[ ! -f "$fake_root/boot/initrd.img-7.1.8.2-tuxedo-amd64" ]] \
    || fail 'zombie cleanup must remove the initrd image'
[[ ! -f "$fake_root/boot/System.map-7.1.8.2-tuxedo-amd64" ]] \
    || fail 'zombie cleanup must remove System.map'
[[ ! -f "$fake_root/boot/config-7.1.8.2-tuxedo-amd64" ]] \
    || fail 'zombie cleanup must remove the config'
# The protected kernel's files must never be touched.
[[ -d "$fake_root/usr/lib/modules/7.1.9.1-tuxedo-amd64" ]] \
    || fail 'zombie cleanup must not remove a protected kernel'
[[ -f "$fake_root/boot/initrd.img-7.1.9.1-tuxedo-amd64" ]] \
    || fail 'zombie cleanup must not remove a protected kernel initrd'

# ---- missing-headers detection ---------------------------------------------
write_tuxedo_fixture
# Remove the latest kernel's arch headers (dir + package) and its common headers.
rm -rf "$fake_root/usr/src/linux-headers-7.1.9.1-tuxedo-amd64" \
       "$fake_root/usr/src/linux-headers-7.1.9.1-common"
rm -f "$fake_root/var/lib/dpkg/info/linux-headers-7.1.9.1-tuxedo-amd64.list" \
      "$fake_root/var/lib/dpkg/info/linux-headers-7.1.9.1-common-tuxedo.list"
emulate_apply_removal linux-headers-7.1.9.1-tuxedo-amd64 linux-headers-7.1.9.1-common-tuxedo
recollect_kernel_inventory
grep -q '7.1.9.1-tuxedo-amd64' <<<"${KERNEL_MISSING_HEADERS[*]}" \
    || fail 'the latest kernel without headers must be surfaced as missing headers'
output="$(diagnostic_kernel || true)"
grep -q '^Kernel missing headers: 7.1.9.1-tuxedo-amd64$' <<<"$output" \
    || fail 'the missing-headers evidence line must name the latest kernel'
# The kernels capability evidence must surface the missing-headers state too
# (display evidence only -- the capability stays available).
cap_detail="$(repair_capability_evidence kernels)"
grep -q 'missing headers: 7.1.9.1-tuxedo-amd64' <<<"$cap_detail" \
    || fail "the kernels capability evidence must surface missing headers: $cap_detail"
grep -q 'removable=1' <<<"$cap_detail" \
    || fail "the kernels capability evidence must still report the removable kernel: $cap_detail"

# ---- TUXEDO split kernel: versioned image metapackage in the removal plan ----
# linux-image-<v> owns no files (it depends on linux-binary-<v> +
# linux-modules-<v>), so dpkg -S ownership never maps it.  The inventory must
# still group it so apt_kernel_cleanup_stage removes it explicitly instead of
# letting apt cascade-remove it as an unrequested package (which the removal
# validator refuses fail-closed with apt-refused-protected).
write_tuxedo_split_fixture
DPKG_PATH_OWNER_INDEX=""
recollect_kernel_inventory
[[ "$KERNEL_LATEST" == 7.1.9.1-tuxedo ]] || fail "split latest kernel: $KERNEL_LATEST"
[[ "${#KERNEL_REMOVABLE[@]}" -eq 1 && "${KERNEL_REMOVABLE[0]}" == 7.1.8.2-tuxedo ]] \
    || fail "split removable: ${KERNEL_REMOVABLE[*]}"
rem_pkgs="${KERNEL_REMOVABLE_PKGS[*]}"
grep -q 'linux-image-7.1.8.2-tuxedo' <<<"$rem_pkgs" \
    || fail "split inventory must group the versioned image metapackage: $rem_pkgs"
grep -q 'linux-binary-7.1.8.2-tuxedo' <<<"$rem_pkgs" \
    || fail "split inventory must group linux-binary: $rem_pkgs"
grep -q 'linux-modules-7.1.8.2-tuxedo' <<<"$rem_pkgs" \
    || fail "split inventory must group linux-modules: $rem_pkgs"
grep -q 'linux-headers-7.1.8.2-common-tuxedo' <<<"$rem_pkgs" \
    || fail "split inventory must group the common headers: $rem_pkgs"
[[ "$(wc -w <<<"$rem_pkgs" | tr -d '[:space:]')" -eq 5 ]] \
    || fail "split removable plan must hold exactly 5 packages: $rem_pkgs"
kernel_package_is_removable linux-image-7.1.8.2-tuxedo \
    || fail 'the split image metapackage must be a removal candidate'
kernel_package_is_removable linux-image-7.1.9.1-tuxedo \
    && fail 'the latest split image metapackage must never be removable'
kernel_package_is_removable linux-image-tuxedo \
    && fail 'the unversioned image metapackage must never be removable'

# ---- TUXEDO split kernel removal stage: no protected refusal -----------------
# Simulate apt proposing to remove the old kernel's whole split package set
# (including the versioned image metapackage that apt cascade-removes, and
# linux-base-<v> — depended on only by the removed binary/modules, so the
# real apt cascade takes it too); the removal validator must accept the
# now-complete plan instead of refusing linux-image-<v> as
# apt-refused-protected, and the completion's fresh absence proof (H9) must
# see the whole lineage gone.
write_tuxedo_split_fixture
DPKG_PATH_OWNER_INDEX=""
recollect_kernel_inventory
: > "$sandbox/apply.log"
: > "$sandbox/rollback.log"
run_selected_chroot() {
    printf '%s\n' \
        'Reading package lists...' \
        'Remv linux-image-7.1.8.2-tuxedo [7.1.8.2]' \
        'Remv linux-binary-7.1.8.2-tuxedo [7.1.8.2]' \
        'Remv linux-modules-7.1.8.2-tuxedo [7.1.8.2]' \
        'Remv linux-base-7.1.8.2-tuxedo [7.1.8.2]' \
        'Remv linux-headers-7.1.8.2-tuxedo [7.1.8.2]' \
        'Remv linux-headers-7.1.8.2-common-tuxedo [7.1.8.2]' \
        '0 upgraded, 0 newly installed, 6 to remove and 0 not upgraded.'
    return 0
}
run_chroot_try_display() {
    local label="$1"; shift
    if [[ "$label" == *reinstall-protected-kernels* ]]; then
        printf 'reinstall\n' >> "$sandbox/rollback.log"
        printf '%s\n' "$@" >> "$sandbox/rollback.log"
        CHROOT_TRY_RC=0
        return 0
    fi
    CHROOT_TRY_RC=0
    CHROOT_TRY_OUTPUT=''
    printf '%s\n' "$@" >> "$sandbox/apply.log"
    emulate_apply_removal linux-image-7.1.8.2-tuxedo linux-binary-7.1.8.2-tuxedo \
        linux-modules-7.1.8.2-tuxedo linux-base-7.1.8.2-tuxedo \
        linux-headers-7.1.8.2-tuxedo linux-headers-7.1.8.2-common-tuxedo
    return 0
}
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
status_line="$(apt_kernel_cleanup_stage)"
grep -q '^Repair change status kernels: changed$' <<<"$status_line" \
    || fail "split kernel removal must report changed (got: $status_line)"
grep -q 'linux-image-7.1.8.2-tuxedo' "$sandbox/apply.log" \
    || fail 'the split image metapackage was not in the removal list'
if grep -q 'linux-image-7.1.9.1-tuxedo' "$sandbox/apply.log"; then
    fail "protected split image metapackage leaked into the removal list: $(tr '\n' ' ' < "$sandbox/apply.log")"
fi
[[ ! -s "$sandbox/rollback.log" ]] || fail 'no rollback must run on a clean split removal'

# ---- rpm kernel inventory: no dpkg ownership -> no false orphaned kernels ----
# On rpm, ownership is mapped through dnf/rpm (never dpkg -S), so the dpkg-only
# orphaned/partial probes must be skipped: a healthy rpm kernel must never be
# flagged orphaned, and the missing-headers probe must detect the kernel-devel
# build tree (a protected kernel with running == latest is listed at most once).
profile_target_backends() {
    TARGET_DISTRO_FAMILY=fedora
    TARGET_PACKAGE_MANAGERS=(rpm)
    TARGET_PACKAGE_MANAGER=rpm
    TARGET_SERVICE_MANAGERS=(systemd)
    TARGET_SERVICE_MANAGER=systemd
    TARGET_DISPLAY_BACKEND=systemd
    TARGET_INITRAMFS_BACKENDS=(dracut)
    TARGET_INITRAMFS_BACKEND=dracut
    TARGET_LOGGING_BACKEND=journald
    TARGET_BOOTLOADER_BACKEND=grub
    TARGET_ESP_MOUNT=unresolved
    TARGET_KERNEL_LAYOUT='versioned vmlinuz-* kernels'
    TARGET_REPAIR_BACKEND='Fedora/rpm'
}
DPKG_PATH_OWNER_INDEX=""
FAKE_RUNNING=6.8.1-200.fc44.x86_64
reset_fixture
# A real rpm target is detected by the rpm executable (target_rpm_detected),
# which gates the dpkg-only orphan/partial probes off.  The dnf5 stub, sqlite
# rpmdb and one enabled repository make the guarded rpm backend runnable for the
# capability gate below.
touch "$fake_root/usr/bin/rpm" "$fake_root/usr/bin/dnf5"
chmod +x "$fake_root/usr/bin/rpm" "$fake_root/usr/bin/dnf5"
mkdir -p "$fake_root/var/lib/rpm" "$fake_root/etc/yum.repos.d"
printf 'sqlite' > "$fake_root/var/lib/rpm/rpmdb.sqlite"
printf '[fedora]\nenabled=1\n' > "$fake_root/etc/yum.repos.d/fedora.repo"
rpm_old=6.8.0-100.fc44.x86_64
rpm_new=6.8.1-200.fc44.x86_64
# A real Fedora target has the kernel-devel build tree as the real directory
# /usr/src/kernels/<kver> (with /lib/modules/<kver>/build an absolute symlink
# to it), so the missing-headers probe checks /usr/src/kernels/<kver>.
mkdir -p "$fake_root/usr/lib/modules/$rpm_old" "$fake_root/usr/lib/modules/$rpm_new" \
         "$fake_root/usr/src/kernels/$rpm_old" "$fake_root/usr/src/kernels/$rpm_new"
touch "$fake_root/boot/vmlinuz-$rpm_old" "$fake_root/boot/vmlinuz-$rpm_new"

# Emulate the read-only `rpm -qf` ownership query inside the chroot: each
# authoritative file maps to its owning package NEVRA (name-version-release.arch).
run_selected_chroot() {
    local arg path ver
    for arg in "$@"; do
        [[ "$arg" == /* ]] || continue
        path="$arg"
        case "$path" in
            /boot/vmlinuz-*)
                ver="${path#/boot/vmlinuz-}"
                printf 'kernel-core-%s\n' "$ver"
                ;;
            /usr/lib/modules/*|/lib/modules/*)
                ver="${path#/usr/lib/modules/}"
                ver="${ver#/lib/modules/}"
                printf 'kernel-modules-%s\n' "$ver"
                ;;
            /usr/src/kernels/*)
                ver="${path#/usr/src/kernels/}"
                printf 'kernel-devel-%s\n' "$ver"
                ;;
        esac
    done
    return 0
}

recollect_kernel_inventory
[[ "${#KERNEL_ORPHANED_KERNELS[@]}" -eq 0 ]] \
    || fail "rpm must not flag kernels without dpkg ownership as orphaned: ${KERNEL_ORPHANED_KERNELS[*]}"
[[ "${#KERNEL_ORPHANED_HEADERS[@]}" -eq 0 ]] \
    || fail "rpm must not report orphaned headers: ${KERNEL_ORPHANED_HEADERS[*]}"
[[ "${#KERNEL_PARTIAL[@]}" -eq 0 ]] \
    || fail "rpm must not report partial kernels: ${KERNEL_PARTIAL[*]}"
[[ "${#KERNEL_ORPHANED_SUPPORT_VERSIONS[@]}" -eq 0 ]] \
    || fail "rpm must not report orphaned build support: ${KERNEL_ORPHANED_SUPPORT_VERSIONS[*]}"
[[ "${#KERNEL_MISSING_HEADERS[@]}" -eq 0 ]] \
    || fail "rpm with build trees present must report no missing headers: ${KERNEL_MISSING_HEADERS[*]}"

# The akmods capability gate must accept the real kernel-devel directory too:
# the build-tree probe now checks /usr/src/kernels/<kver> (the real directory,
# never the /lib/modules/<kver>/build absolute symlink dereferenced against the
# recovery host's root), so a Fedora target with kernel-devel installed is never
# reported akmods-no-build-tree.
touch "$fake_root/usr/bin/akmods"
chmod +x "$fake_root/usr/bin/akmods"
if reason="$(dkms_unavailable_reason)"; then
    : # available
else
    fail "akmods must be available with /usr/src/kernels/<kver> present; got $reason"
fi
# The display-only capability detail probes the same real kernel-devel
# directory (never the /lib/modules/<kver>/build symlink dereferenced against
# the recovery host's root), so a healthy target reports "build tree present".
detail="$(repair_capability_evidence dkms)"
grep -q "kernel $rpm_old build tree present" <<<"$detail" \
    || fail "akmods capability detail must report the old kernel build tree present: $detail"
grep -q "kernel $rpm_new build tree present" <<<"$detail" \
    || fail "akmods capability detail must report the new kernel build tree present: $detail"
grep -q "build tree missing" <<<"$detail" \
    && fail "akmods capability detail must not report a missing build tree: $detail"
rm -f "$fake_root/usr/bin/akmods"

# Part 1 acceptance: the rpm ownership mapping populates the per-kernel package
# set (the cause of the former empty `pkgs=`), never leaving a kernel orphaned.
[[ "${#KERNEL_INVENTORY_PKGS[@]}" -eq 2 ]] \
    || fail "rpm inventory must map both kernels: ${KERNEL_INVENTORY_PKGS[*]}"
for joined in "${KERNEL_INVENTORY_PKGS[@]}"; do
    [[ -n "$joined" ]] \
        || fail "rpm inventory must not leave a kernel with empty pkgs: ${KERNEL_INVENTORY_PKGS[*]}"
done
grep -q 'kernel-core-6.8.0-100.fc44.x86_64' <<<"${KERNEL_INVENTORY_PKGS[0]}" \
    || fail "rpm ownership must map the old kernel to kernel-core: ${KERNEL_INVENTORY_PKGS[0]}"
grep -q 'kernel-modules-6.8.0-100.fc44.x86_64' <<<"${KERNEL_INVENTORY_PKGS[0]}" \
    || fail "rpm ownership must map the old kernel to kernel-modules: ${KERNEL_INVENTORY_PKGS[0]}"

# Part 3 acceptance: the kernels capability gate now reports available on a
# healthy rpm target (kernel-cleanup:rpm is wired and runnable).
if reason="$(kernels_unavailable_reason)"; then
    : # available
else
    fail "kernels must be available on a healthy rpm target; got $reason"
fi

# Drop the protected (running == latest) kernel's build tree: it is reported
# exactly once as missing headers, and no kernel is falsely orphaned.
rm -rf "$fake_root/usr/src/kernels/$rpm_new"
recollect_kernel_inventory
[[ "${KERNEL_MISSING_HEADERS[*]}" == "$rpm_new" ]] \
    || fail "rpm missing headers must name the protected kernel exactly once: ${KERNEL_MISSING_HEADERS[*]}"
[[ "${#KERNEL_ORPHANED_KERNELS[@]}" -eq 0 ]] \
    || fail "rpm must not flag the build-tree-less kernel as orphaned: ${KERNEL_ORPHANED_KERNELS[*]}"

# ---- rpm transaction scope: running-kernel protection opt-out ---------------
# A repair target shares the recovery host's kernel (uname(2) cannot be
# chrooted), so dnf5's running-kernel protection must be disabled for target
# scope — a target is never running — while the running-host scope keeps it.
RPM_CAPTURE="$sandbox/rpm-try-args.txt"
run_selected_chroot() { printf '%s\n' "$*" > "$RPM_CAPTURE"; return 0; }
RUNNING_HOST_MODE=0 rpm_transaction_try "target sim" remove foo >/dev/null 2>&1
grep -Fq 'protect_running_kernel=False' "$RPM_CAPTURE" \
    || fail "target-scope dnf5 transactions must opt out of the running-kernel protection: $(cat "$RPM_CAPTURE")"
RUNNING_HOST_MODE=1 rpm_transaction_try "host sim" remove foo >/dev/null 2>&1
grep -Fq 'protect_running_kernel=False' "$RPM_CAPTURE" \
    && fail "running-host dnf5 transactions must keep the running-kernel protection: $(cat "$RPM_CAPTURE")"

# ---- rpm install-headers: exact NEVRA, guarded rpm backend, deduplicated -----
# With the protected kernel's build tree dropped, KERNEL_MISSING_HEADERS names
# 6.8.1-200.fc44.x86_64, so the install action builds kernel-devel-<kver> and
# hands it to the guarded rpm install backend (never apt-get).  The availability
# pre-flight is stubbed available so the install path is exercised.
: > "$sandbox/rpm-install.log"
rpm_package_available() { return 0; }
guarded_rpm_install_packages() {
    printf '%s\n' "$@" >> "$sandbox/rpm-install.log"
    return 0
}
rpm_install_missing_kernel_headers
grep -qx 'kernel-devel-6.8.1-200.fc44.x86_64' "$sandbox/rpm-install.log" \
    || fail "rpm install-headers must install the kernel-devel NEVRA: $(tr '\n' ' ' < "$sandbox/rpm-install.log")"
[[ "$(wc -l < "$sandbox/rpm-install.log" | tr -d '[:space:]')" -eq 1 ]] \
    || fail "rpm install-headers must deduplicate the NEVRA list: $(tr '\n' ' ' < "$sandbox/rpm-install.log")"
# A repeated missing-header entry installs exactly one NEVRA.
: > "$sandbox/rpm-install.log"
KERNEL_MISSING_HEADERS=("$rpm_new" "$rpm_new")
rpm_install_missing_kernel_headers
[[ "$(wc -l < "$sandbox/rpm-install.log" | tr -d '[:space:]')" -eq 1 ]] \
    || fail "rpm install-headers must deduplicate repeated versions: $(tr '\n' ' ' < "$sandbox/rpm-install.log")"
grep -qx 'kernel-devel-6.8.1-200.fc44.x86_64' "$sandbox/rpm-install.log" \
    || fail "rpm install-headers dedup must keep the kernel-devel NEVRA: $(tr '\n' ' ' < "$sandbox/rpm-install.log")"

# A proven no-op install (kernel-devel already installed, e.g. a stale cached
# baseline) must report unchanged, never changed: guarded_rpm_install_packages
# returns 1 to signal the no-op and repair_kernel_install_headers propagates it.
: > "$sandbox/rpm-install.log"
guarded_rpm_install_packages() {
    printf '%s\n' "$@" >> "$sandbox/rpm-install.log"
    return 1
}
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
status_line="$(repair_kernel_install_headers)"
grep -q '^Repair change status kernels:install-headers: unchanged|reason:no-missing-headers$' <<<"$status_line" \
    || fail "rpm install-headers must report unchanged on a proven no-op: $status_line"

# ---- rpm install-headers: pre-flight availability ---------------------------
# A stale running kernel whose kernel-devel was pruned from the enabled
# repositories must be pre-flighted with rpm_package_available (dnf5 repoquery):
# when it is unavailable rpm_install_missing_kernel_headers records
# KERNEL_HEADERS_UNAVAILABLE and returns 2, and repair_kernel_install_headers
# reports headers-package-unavailable — never a raw `dnf5 ... No match`.
: > "$sandbox/rpm-install.log"
RPM_INSTALL_UNAVAILABLE_CALLED=""
rpm_package_available() { return 1; }
guarded_rpm_install_packages() {
    RPM_INSTALL_UNAVAILABLE_CALLED=yes
    printf '%s\n' "$*" >> "$sandbox/rpm-install.log"
    return 0
}
set +e
rpm_install_missing_kernel_headers
rpm_hdr_rc=$?
set -e
[[ "$rpm_hdr_rc" -eq 2 ]] \
    || fail "rpm install-headers must return 2 when kernel-devel is unavailable (got $rpm_hdr_rc)"
[[ "${KERNEL_HEADERS_UNAVAILABLE:-}" == "$rpm_new" ]] \
    || fail "rpm install-headers must record KERNEL_HEADERS_UNAVAILABLE=$rpm_new (got ${KERNEL_HEADERS_UNAVAILABLE:-})"
[[ -z "$RPM_INSTALL_UNAVAILABLE_CALLED" ]] \
    || fail 'rpm install-headers must never install an unavailable kernel-devel'
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
status_line="$(repair_kernel_install_headers)"
grep -q '^Repair change status kernels:install-headers: unchanged|reason:headers-package-unavailable' <<<"$status_line" \
    || fail "rpm install-headers must report headers-package-unavailable: $status_line"
grep -q "param:${rpm_new}" <<<"$status_line" \
    || fail "rpm install-headers headers-package-unavailable must name the version: $status_line"

# ---- rpm orphaned kernel-devel: dev installed, module tree gone --------------
# A kernel-devel-<kver> still installed whose kernel module tree is gone (the
# kernel-core/-modules NEVRAs were removed while the per-kernel build tree
# remained) surfaces as an orphaned header (KERNEL_ORPHANED_HEADERS) so the menu
# offers removal; the intact kernel's kernel-devel (module tree present) is never
# flagged, and the single unversioned kernel-headers UAPI package is never
# confused with a per-kernel kernel-devel NEVRA.
reset_fixture
touch "$fake_root/usr/bin/rpm" "$fake_root/usr/bin/dnf5"
chmod +x "$fake_root/usr/bin/rpm" "$fake_root/usr/bin/dnf5"
mkdir -p "$fake_root/var/lib/rpm" "$fake_root/etc/yum.repos.d"
printf 'sqlite' > "$fake_root/var/lib/rpm/rpmdb.sqlite"
printf '[fedora]\nenabled=1\n' > "$fake_root/etc/yum.repos.d/fedora.repo"
rpm_intact=6.8.1-200.fc44.x86_64
rpm_orphaned_dev=6.8.0-100.fc44.x86_64
# The kernel-devel-matched metapackage is also installed in this rpmdb (it pulls
# the matching per-kernel kernel-devel) but must NEVER surface as an orphaned
# header: it is a meta, never a per-kernel kernel-devel-<NEVRA>.  The exact
# `rpm -q kernel-devel` enumeration returns only the real per-kernel kernel-devel
# NEVRAs, so the orphaned probe never sees the matched-* NEVRA (the old
# `rpm -qa 'kernel-devel-*'` glob also matched the kernel-devel-matched-<NEVRA>
# string and leaked it).
mkdir -p "$fake_root/usr/lib/modules/$rpm_intact" \
         "$fake_root/usr/src/kernels/$rpm_intact" \
         "$fake_root/usr/src/kernels/$rpm_orphaned_dev"
touch "$fake_root/boot/vmlinuz-$rpm_intact" "$fake_root/boot/initrd.img-$rpm_intact"
run_selected_chroot() {
    local arg path ver
    # Emulate the exact `rpm -q kernel-devel` enumeration (the repaired query):
    # it returns ONLY the real per-kernel kernel-devel NEVRAs, never the
    # kernel-devel-matched metapackage (a different package name).
    for arg in "$@"; do
        [[ "$arg" == -q ]] || continue
        printf 'kernel-devel-%s\n' "$rpm_intact"
        printf 'kernel-devel-%s\n' "$rpm_orphaned_dev"
        return 0
    done
    # Emulate `rpm -qf` (ownership of each authoritative path).
    for arg in "$@"; do
        [[ "$arg" == /* ]] || continue
        path="$arg"
        case "$path" in
            /boot/vmlinuz-*)
                printf 'kernel-core-%s\n' "${path#/boot/vmlinuz-}" ;;
            /usr/lib/modules/*|/lib/modules/*)
                ver="${path#/usr/lib/modules/}"
                ver="${ver#/lib/modules/}"
                printf 'kernel-modules-%s\n' "$ver" ;;
            /usr/src/kernels/*)
                printf 'kernel-devel-%s\n' "${path#/usr/src/kernels/}" ;;
        esac
    done
    return 0
}
# Fix 1 direct: rpm_installed_kernel_devel_nevras enumerates ONLY the real
# per-kernel kernel-devel NEVRAs (never kernel-devel-matched).
dev_nevras="$(rpm_installed_kernel_devel_nevras)"
grep -q "kernel-devel-$rpm_intact" <<<"$dev_nevras" \
    || fail "rpm_installed_kernel_devel_nevras must enumerate the real kernel-devel NEVRA: $dev_nevras"
grep -q 'matched' <<<"$dev_nevras" \
    && fail "rpm_installed_kernel_devel_nevras must never enumerate kernel-devel-matched: $dev_nevras"
recollect_kernel_inventory
[[ "${KERNEL_INVENTORY_VERSIONS[*]}" == "$rpm_intact" ]] \
    || fail "rpm orphaned-devel fixture must keep only the intact kernel in the inventory: ${KERNEL_INVENTORY_VERSIONS[*]}"
[[ "${KERNEL_ORPHANED_HEADERS[*]}" == "$rpm_orphaned_dev" ]] \
    || fail "rpm must surface the orphaned kernel-devel as an orphaned header: ${KERNEL_ORPHANED_HEADERS[*]}"
[[ "${#KERNEL_PARTIAL[@]}" -eq 0 ]] \
    || fail "rpm must not flag the orphaned kernel-devel as partial: ${KERNEL_PARTIAL[*]}"
[[ "${#KERNEL_ORPHANED_KERNELS[@]}" -eq 0 ]] \
    || fail "rpm must not flag the orphaned kernel-devel as an orphaned kernel: ${KERNEL_ORPHANED_KERNELS[*]}"
grep -q "$rpm_intact" <<<"${KERNEL_ORPHANED_HEADERS[*]}" \
    && fail "the intact kernel's kernel-devel must never be flagged orphaned"
# Fix 1 regression: the kernel-devel-matched metapackage must never leak into
# the orphaned headers (never surfaced as matched-<NEVRA>).
grep -q 'matched-' <<<"${KERNEL_ORPHANED_HEADERS[*]}" \
    && fail "kernel-devel-matched must never surface as an orphaned header: ${KERNEL_ORPHANED_HEADERS[*]}"

# Restore the Debian/APT harness for the remaining fixtures.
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
FAKE_RUNNING=7.1.9.1-tuxedo-amd64
DPKG_PATH_OWNER_INDEX=""
rm -f "$fake_root/usr/bin/rpm" "$fake_root/usr/bin/dnf5"
rm -rf "$fake_root/var/lib/rpm" "$fake_root/etc/yum.repos.d"

# ---- default -amd64/generic naming ----------------------------------------
write_generic_fixture
recollect_kernel_inventory
[[ "$KERNEL_LATEST" == 6.5.0-10038-generic ]] || fail "generic latest kernel: $KERNEL_LATEST"
[[ "${#KERNEL_REMOVABLE[@]}" -eq 1 && "${KERNEL_REMOVABLE[0]}" == 6.2.0-1000-generic ]] \
    || fail "generic removable: ${KERNEL_REMOVABLE[*]}"
rem_pkgs="${KERNEL_REMOVABLE_PKGS[*]}"
grep -q 'linux-headers-6.2.0-1000' <<<"$rem_pkgs" \
    || fail 'generic common headers must group with the old kernel'
kernel_package_is_removable linux-headers-6.5.0-10038 \
    && fail 'the protected generic common headers must never be removable'
grep -q 'linux-headers-generic' <<<"$(apt_managed_kernel_metapackage)" \
    || fail 'the generic headers metapackage must be detected'

# ---- single kernel -> still available (menu reports verified, no prompt) ----
write_generic_fixture
# Drop the old kernel entirely (module tree, boot image AND its image/modules/
# headers packages) so only running/latest remains with no orphaned/partial
# kernel left behind.  The status edit matches each stanza by its package name
# (the second whitespace token of the "Package:" line) rather than a
# GNU-awk-only `\n`/`m` regex, so it behaves identically under GNU and BusyBox
# awk and leaves no half-removed image package for the partial-kernel probe.
FAKE_RUNNING=6.5.0-10038-generic
rm -rf "$fake_root/usr/lib/modules/6.2.0-1000-generic" \
       "$fake_root/usr/src/linux-headers-6.2.0-1000-generic" \
       "$fake_root/usr/src/linux-headers-6.2.0-1000"
rm -f "$fake_root/boot/vmlinuz-6.2.0-1000-generic"
awk 'BEGIN { RS = ""; ORS = "\n\n" }
     $2 != "linux-image-6.2.0-1000-generic" \
     && $2 != "linux-modules-6.2.0-1000-generic" \
     && $2 != "linux-headers-6.2.0-1000-generic" \
     && $2 != "linux-headers-6.2.0-1000" { print }' \
    "$fake_root/var/lib/dpkg/status" > "$fake_root/var/lib/dpkg/status.new"
mv "$fake_root/var/lib/dpkg/status.new" "$fake_root/var/lib/dpkg/status"
recollect_kernel_inventory
# The cached `kernel` diagnostic section is the repair baseline.
baseline_text="$(diagnostic_kernel_inventory || true)"
KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
# The gate is no longer "removable kernels exist": the stage now covers install
# headers/reinstall/repo-latest/orphan cleanup too, so it must stay available
# with a single kernel + a detected package backend.
if ! reason="$(kernels_unavailable_reason)"; then
    fail "kernels must be available with a single kernel + package backend; got $reason"
fi
# The interactive menu reports the read-only verified result without prompting
# when the baseline has nothing actionable (no removable/orphaned/missing/
# partial kernel and no newer repository kernel): the verify fallback action is
# gone, replaced by a consistent-state terminal.  Prompts are recorded to files
# because the menu runs inside a command substitution (a subshell), so a
# counter variable would not survive back here.
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
BOOT_BITCH_SESSION_PROTOCOL=1
BOOT_BITCH_SESSION_REQUEST=7
PROMPT_FILE="$sandbox/prompt.txt"
PROMPT_COUNT_FILE="$sandbox/prompt-count.txt"
: > "$PROMPT_FILE"
printf '0' > "$PROMPT_COUNT_FILE"
helper_menu_prompt() {
    local n=0
    n="$(cat "$PROMPT_COUNT_FILE" 2>/dev/null || true)"
    n=$((n + 1))
    printf '%s' "$n" > "$PROMPT_COUNT_FILE"
    printf '%s\n' "$1" >> "$PROMPT_FILE"
    HELPER_MENU_ANSWER=""
    return 1   # a consistent inventory must never prompt; abort the loop if it does
}
status_line="$(kernel_interactive_menu 2>/dev/null || true)"
[[ "$(cat "$PROMPT_COUNT_FILE")" -eq 0 ]] \
    || fail 'a consistent kernel inventory must report verified without prompting'
grep -q '^Repair change status kernels:verify: unchanged|reason:kernel-verified$' <<<"$status_line" \
    || fail 'the consistent inventory must report kernel-verified'
KERNEL_BASELINE_B64=""

# ---- interactive menu: baseline first display, fresh re-collect after action ----
# The first menu display consumes the cached `kernel` diagnostic baseline; after
# the chosen sub-action mutates (remove-oldest collapses the fixture), the next
# iteration re-collects fresh and reports the consistent state (kernel-verified)
# WITHOUT re-offering the already-removed kernel.  remove-oldest is a GLOBAL
# action, so the two-level menu runs it directly from the kernel-selection
# prompt (kernels are numbered 1..2, the global action follows at 3).
write_tuxedo_fixture
FAKE_RUNNING=7.1.9.1-tuxedo-amd64
recollect_kernel_inventory
baseline_text="$(diagnostic_kernel_inventory || true)"
KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
BOOT_BITCH_SESSION_PROTOCOL=1
BOOT_BITCH_SESSION_REQUEST=7
LOOP_PROMPT_FILE="$sandbox/loop-prompt.txt"
LOOP_PROMPT_COUNT_FILE="$sandbox/loop-prompt-count.txt"
: > "$LOOP_PROMPT_FILE"
printf '0' > "$LOOP_PROMPT_COUNT_FILE"
# Round 3 (G1): the global remove-oldest is M-class — the dispatch-level
# CONFIRM fires before the mutation (record 2, accepted here).
LOOP_ANSWERS=("3" "y" "0")
repair_kernel_remove_oldest() {
    # Simulate the removal: collapse the inventory to a single consistent
    # kernel (remove the old kernel's module tree, headers, boot files and dpkg
    # records) so the next fresh collection finds nothing actionable.
    rm -rf "$fake_root/usr/lib/modules/7.1.8.2-tuxedo-amd64" \
           "$fake_root/usr/src/linux-headers-7.1.8.2-tuxedo-amd64" \
           "$fake_root/usr/src/linux-headers-7.1.8.2-common"
    rm -f "$fake_root/boot/vmlinuz-7.1.8.2-tuxedo-amd64" \
          "$fake_root/boot/initrd.img-7.1.8.2-tuxedo-amd64" \
          "$fake_root/boot/System.map-7.1.8.2-tuxedo-amd64" \
          "$fake_root/boot/config-7.1.8.2-tuxedo-amd64"
    rm -f "$fake_root/var/lib/dpkg/info/linux-image-7.1.8.2-tuxedo-amd64.list" \
          "$fake_root/var/lib/dpkg/info/linux-modules-7.1.8.2-tuxedo-amd64.list" \
          "$fake_root/var/lib/dpkg/info/linux-headers-7.1.8.2-tuxedo-amd64.list" \
          "$fake_root/var/lib/dpkg/info/linux-headers-7.1.8.2-common-tuxedo.list"
    emulate_apply_removal linux-image-7.1.8.2-tuxedo-amd64 linux-modules-7.1.8.2-tuxedo-amd64 \
        linux-headers-7.1.8.2-tuxedo-amd64 linux-headers-7.1.8.2-common-tuxedo
    # Round 118: the real action ends with a `Repair change status … changed`
    # line, which resets the kernel-inventory collect-once flag; this stub
    # simulates the mutation directly, so it resets the flag the same way.
    KERNEL_INVENTORY_COLLECTED=0
}
helper_menu_prompt() {
    local n=0
    n="$(cat "$LOOP_PROMPT_COUNT_FILE" 2>/dev/null || true)"
    n=$((n + 1))
    printf '%s' "$n" > "$LOOP_PROMPT_COUNT_FILE"
    printf '%s\n' "$1" >> "$LOOP_PROMPT_FILE"
    if (( n <= ${#LOOP_ANSWERS[@]} )); then
        HELPER_MENU_ANSWER="${LOOP_ANSWERS[$((n - 1))]}"
    else
        HELPER_MENU_ANSWER="0"
    fi
    return 0
}
status_line="$(kernel_interactive_menu 2>/dev/null || true)"
[[ "$(cat "$LOOP_PROMPT_COUNT_FILE")" -eq 2 ]] \
    || fail 'the removable-kernel menu must prompt for remove-oldest + its CONFIRM, then report verified'
grep -q 'Remove oldest/superseded kernel(s)' "$LOOP_PROMPT_FILE" \
    || fail 'the removable-kernel menu must offer remove-oldest'
grep -q 'Remove oldest/superseded kernel(s)?' "$LOOP_PROMPT_FILE" \
    || fail 'the remove-oldest dispatch must fire the terminal CONFIRM naming the removal before the mutation'
grep -q 'newest installed kernel: 7.1.9.1-tuxedo-amd64' "$LOOP_PROMPT_FILE" \
    || fail 'the kernel menu must begin with the concise newest-installed summary'
grep -q 'Select a kernel (or a global action):' "$LOOP_PROMPT_FILE" \
    || fail 'the kernel menu must offer the kernel-selection prompt'
grep -q 'Global actions:' "$LOOP_PROMPT_FILE" \
    || fail 'the kernel menu must list the Global actions section'
grep -q '0) Abort' "$LOOP_PROMPT_FILE" \
    || fail 'the kernel menu must use the 0) Abort abort line'
if grep -q '^Found:$' "$LOOP_PROMPT_FILE"; then
    fail 'the kernel menu must not dump the full Found: evidence block'
fi
if grep -q 'Choice:' "$LOOP_PROMPT_FILE"; then
    fail 'the kernel menu must not append a Choice: prompt suffix'
fi
if grep -q 'no-removable-kernels' <<<"$status_line"; then
    fail 'the removable-kernel menu must not return early with no-removable-kernels'
fi
# The post-mutation display must NOT re-offer the already-removed kernel and
# must terminate by reporting the verified consistent state.
grep -q '^Repair change status kernels:verify: unchanged|reason:kernel-verified$' <<<"$status_line" \
    || fail 'the kernel menu must report kernel-verified after the removal'

# ---- G1: the remove-oldest CONFIRM decline is a per-action decline ----------
# Declining the dispatch-level CONFIRM never runs the removal and never kills
# the session: the unchanged|reason:user-declined verdict is reported and the
# level-1 menu re-prompts (the removal stub must never touch the fixture).
# Subshelled so its stub never leaks into the later sub-action fixtures.
(
    write_tuxedo_fixture
    FAKE_RUNNING=7.1.9.1-tuxedo-amd64
    recollect_kernel_inventory
    baseline_text="$(diagnostic_kernel_inventory || true)"
    KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
    REPAIR_CHANGE_STATUS_COLLECT=0
    REPAIR_CHANGE_STATUS_COLLECTED=()
    BOOT_BITCH_SESSION_PROTOCOL=1
    BOOT_BITCH_SESSION_REQUEST=7
    DECLINE_PROMPT_FILE="$sandbox/decline-prompt.txt"
    DECLINE_PROMPT_COUNT_FILE="$sandbox/decline-prompt-count.txt"
    DECLINE_RUN_FILE="$sandbox/decline-run.txt"
    : > "$DECLINE_PROMPT_FILE"
    printf '0' > "$DECLINE_PROMPT_COUNT_FILE"
    rm -f "$DECLINE_RUN_FILE"
    DECLINE_ANSWERS=("3" "n" "0")
    repair_kernel_remove_oldest() { printf 'ran\n' >> "$DECLINE_RUN_FILE"; }
    helper_menu_prompt() {
        local n=0
        n="$(cat "$DECLINE_PROMPT_COUNT_FILE" 2>/dev/null || true)"
        n=$((n + 1))
        printf '%s' "$n" > "$DECLINE_PROMPT_COUNT_FILE"
        printf '%s\n' "$1" >> "$DECLINE_PROMPT_FILE"
        if (( n <= ${#DECLINE_ANSWERS[@]} )); then
            HELPER_MENU_ANSWER="${DECLINE_ANSWERS[$((n - 1))]}"
        else
            HELPER_MENU_ANSWER="0"
        fi
        return 0
    }
    status_line="$(kernel_interactive_menu 2>/dev/null || true)"
    [[ "$(cat "$DECLINE_PROMPT_COUNT_FILE")" -eq 3 ]] \
        || fail 'a declined remove-oldest must re-prompt the level-1 menu (menu + CONFIRM + re-prompt)'
    [[ ! -e "$DECLINE_RUN_FILE" ]] \
        || fail 'a declined remove-oldest CONFIRM must never run the kernel removal'
    grep -q '^Repair change status kernels: unchanged|reason:user-declined$' <<<"$status_line" \
        || fail 'the declined remove-oldest must report the per-action unchanged|reason:user-declined verdict'
    grep -q '^Repair change status kernels: unchanged|reason:kernels-aborted$' <<<"$status_line" \
        || fail 'the declined-then-aborted kernel session must still terminate with the honest abort'
)
BOOT_BITCH_SESSION_PROTOCOL=0
FAKE_RUNNING=7.1.9.1-tuxedo-amd64
KERNEL_BASELINE_B64=""

# ---- legacy 2.6.x/3.x version ordering and grouping ------------------------
# Host mode: the middle kernel is the running kernel, so it is protected and the
# oldest kernel is removable.  (In target mode there is no running kernel, so
# every non-newest kernel would be removable instead.)
RUNNING_HOST_MODE=1
write_legacy_fixture
FAKE_RUNNING=2.6.32-5-amd64
recollect_kernel_inventory
[[ "${KERNEL_INVENTORY_VERSIONS[*]}" == '2.6.26-2-amd64 2.6.32-5-amd64 3.5.0-27-generic' ]] \
    || fail "legacy versions must sort by version, got: ${KERNEL_INVENTORY_VERSIONS[*]}"
[[ "$KERNEL_LATEST" == 3.5.0-27-generic ]] || fail "legacy latest kernel: $KERNEL_LATEST"
[[ "${#KERNEL_REMOVABLE[@]}" -eq 1 && "${KERNEL_REMOVABLE[0]}" == 2.6.26-2-amd64 ]] \
    || fail "legacy removable: ${KERNEL_REMOVABLE[*]}"
RUNNING_HOST_MODE=0
FAKE_RUNNING=7.1.9.1-tuxedo-amd64

# ---- repository latest evidence (direct /var/lib/apt/lists read) -----------
write_tuxedo_fixture
mkdir -p "$fake_root/var/lib/apt/lists"
cat > "$fake_root/var/lib/apt/lists/tuxedo_Packages" <<'PACKAGES'
Package: linux-image-tuxedo
Version: 7.1.9.3
Depends: linux-image-7.1.9.3-tuxedo-amd64 (= 7.1.9.3-1)

PACKAGES
recollect_kernel_inventory
repo_latest="$(apt_kernel_repo_latest)"
[[ "$repo_latest" == 7.1.9.3-tuxedo-amd64 ]] || fail "repo latest kernel: $repo_latest"
output="$(diagnostic_kernel || true)"
grep -q '^Kernel repository latest: 7.1.9.3-tuxedo-amd64$' <<<"$output" \
    || fail 'repo-latest evidence line missing'
grep -q '^Kernel state: running=none installed-latest=7.1.9.1-tuxedo-amd64 repo-latest=7.1.9.3-tuxedo-amd64$' <<<"$output" \
    || fail 'kernel state relationship line wrong'
# Offline/no-candidate falls back to `unavailable` and never gates the stage.
rm -rf "$fake_root/var/lib/apt/lists"
recollect_kernel_inventory
[[ -z "$(apt_kernel_repo_latest || true)" ]] || fail 'offline repo probe must be empty'
output="$(diagnostic_kernel || true)"
grep -q '^Kernel repository latest: unavailable$' <<<"$output" \
    || fail 'offline repo-latest must be unavailable'

# ---- H1/H2 fixture dpkg stub (the Alpine check() shape) ----------------------
# Alpine carries no dpkg binary, so dkms_incompat_prior_kernel_candidate's
# `dpkg --compare-versions` fails (rc 127) and the prior-candidate derivation
# silently empties.  The H1/H2 block therefore runs with a minimal
# compare-versions stub over the block's own version vocabulary (kernel
# tokens: 6.14.0-12-generic / 7.0.0-38-generic ...): the leading dotted
# numeric groups are compared numerically, dpkg-style (a missing group
# compares as 0), and any invocation outside that shape fails closed with
# 127 so the honest-absence semantics are never weakened.  Scoped to the
# H1/H2 block — unset right after it, so every other block keeps the real
# environment exactly as before.
fixture_cmpver_groups()
{
    local token="$1" group
    local -a groups=()
    token="${token%%[!0-9.]*}"
    [[ -n "$token" ]] || return 1
    IFS='.' read -r -a groups <<<"$token"
    for group in "${groups[@]}"; do
        [[ "$group" =~ ^[0-9]+$ ]] || return 1
    done
    FIXTURE_CMPVER_GROUPS=("${groups[@]}")
    return 0
}
dpkg()
{
    local op="" i=0 an=0 bn=0 cmp=0
    local -a ag=() bg=()
    [[ "${1:-}" == --compare-versions ]] || return 127
    op="${3:-}"
    case "$op" in lt|le|eq|ne|gt|ge) ;; *) return 127 ;; esac
    fixture_cmpver_groups "${2:-}" && ag=("${FIXTURE_CMPVER_GROUPS[@]}") || return 127
    fixture_cmpver_groups "${4:-}" && bg=("${FIXTURE_CMPVER_GROUPS[@]}") || return 127
    for (( i = 0; i < ${#ag[@]} || i < ${#bg[@]}; i++ )); do
        an="${ag[$i]:-0}"
        bn="${bg[$i]:-0}"
        if (( 10#$an < 10#$bn )); then cmp=-1; break; fi
        if (( 10#$an > 10#$bn )); then cmp=1; break; fi
    done
    case "$op" in
        lt) (( cmp < 0 )) ;;
        le) (( cmp <= 0 )) ;;
        eq) (( cmp == 0 )) ;;
        ne) (( cmp != 0 )) ;;
        gt) (( cmp > 0 )) ;;
        ge) (( cmp >= 0 )) ;;
    esac
}

# ---- Ubuntu signed/unsigned versioned-metapackage shape (0.2.33 H1) --------
# The installed set carries NO unversioned image meta (linux-image-generic is
# not installed): the fallback picks the vmlinuz-owning UNsigned image and the
# canonical version must resolve to the REAL bare image name remainder
# (7.0.0-38-generic) — never the signed meta's bare package Version
# (7.0.0-38.38, which maps to the nonexistent linux-image-7.0.0-38.38).
write_ubuntu_signed_fixture
mkdir -p "$fake_root/var/lib/apt/lists"
cat > "$fake_root/var/lib/apt/lists/ubuntu_main_Packages" <<'PACKAGES'
Package: linux-image-7.0.0-38-generic
Version: 7.0.0-38.38
Depends: linux-modules-7.0.0-38-generic (= 7.0.0-38.38), linux-image-unsigned-7.0.0-38-generic (= 7.0.0-38.38)

Package: linux-image-unsigned-7.0.0-38-generic
Version: 7.0.0-38.38

Package: linux-modules-7.0.0-38-generic
Version: 7.0.0-38.38
Depends: linux-image-7.0.0-38-generic | linux-image-unsigned-7.0.0-38-generic

Package: linux-image-generic
Version: 7.0.0.38.1
Depends: linux-image-generic-hwe-26.04

Package: linux-image-generic-hwe-26.04
Version: 7.0.0.38.1
Depends: linux-image-7.0.0-38-generic, linux-modules-extra-7.0.0-38-generic

PACKAGES
evidence_cache_invalidate
dpkg_path_owner_map_clear
recollect_kernel_inventory
repo_latest="$(apt_kernel_repo_latest)"
[[ "$repo_latest" == 7.0.0-38-generic ]] || fail "Ubuntu signed/unsigned repo latest kernel: $repo_latest"
[[ "$repo_latest" != *'7.0.0-38.38'* ]] \
    || fail "the bare package Version must never resolve as a repo-latest name: $repo_latest"
output="$(diagnostic_kernel || true)"
grep -q '^Kernel repository latest: 7.0.0-38-generic$' <<<"$output" \
    || fail 'Ubuntu repo-latest evidence line missing'
# The same shape OFFLINE (no package indexes): the name-remainder resolution
# is index-independent and must still name the real image (0.2.33 H1 — the
# round-30 fix; pre-fix the missing-index read degraded this to unavailable).
rm -rf "$fake_root/var/lib/apt/lists"
evidence_cache_invalidate
dpkg_path_owner_map_clear
recollect_kernel_inventory
repo_latest="$(apt_kernel_repo_latest)"
[[ "$repo_latest" == 7.0.0-38-generic ]] || fail "Ubuntu offline repo latest kernel: $repo_latest"

# ---- Ubuntu prior-kernel candidate derivation (0.2.33 H2) ------------------
# The derivation scans every concrete versioned linux-image stanza in the
# target's own indexes (the round-72 rule): Ubuntu's signed stanzas resolve the
# candidate from honest evidence even though its installed metas contribute no
# versioned image dependency (the dummy linux-image-generic names only the hwe
# meta — the "no meta" shape).  An in-bound older stanza resolves; a missing or
# out-of-ceiling stanza resolves NOTHING — the menu's honest
# "no prior compatible kernel in the repositories" annotation, never a
# fabricated candidate.
write_ubuntu_signed_fixture
mkdir -p "$fake_root/var/lib/apt/lists"
cat > "$fake_root/var/lib/apt/lists/ubuntu_main_Packages" <<'PACKAGES'
Package: linux-image-6.14.0-12-generic
Version: 6.14.0-12.12
Depends: linux-modules-6.14.0-12-generic (= 6.14.0-12.12), linux-image-unsigned-6.14.0-12-generic (= 6.14.0-12.12)

Package: linux-image-unsigned-6.14.0-12-generic
Version: 6.14.0-12.12

Package: linux-image-7.0.0-38-generic
Version: 7.0.0-38.38
Depends: linux-modules-7.0.0-38-generic (= 7.0.0-38.38), linux-image-unsigned-7.0.0-38-generic (= 7.0.0-38.38)

Package: linux-image-unsigned-7.0.0-38-generic
Version: 7.0.0-38.38

PACKAGES
evidence_cache_invalidate
candidates="$(apt_kernel_available_image_versions 2>/dev/null | tr '\n' ' ')"
[[ "$candidates" == *'6.14.0-12-generic'* && "$candidates" == *'7.0.0-38-generic'* ]] \
    || fail "Ubuntu versioned stanzas must feed the candidate set: $candidates"
cand="$(dkms_incompat_prior_kernel_candidate '7.0.0-38-generic' '6.14' 2>/dev/null || true)"
[[ "$cand" == 6.14.0-12-generic ]] \
    || fail "the prior candidate must resolve from the Ubuntu versioned stanza, got: $cand"
cand="$(dkms_incompat_prior_kernel_candidate '7.0.0-38-generic' '6.11' 2>/dev/null || true)"
[[ -z "$cand" ]] || fail "an out-of-ceiling stanza must resolve no candidate, got: $cand"
# Only the current stanza available -> nothing older -> the honest absence.
cat > "$fake_root/var/lib/apt/lists/ubuntu_main_Packages" <<'PACKAGES'
Package: linux-image-7.0.0-38-generic
Version: 7.0.0-38.38
Depends: linux-modules-7.0.0-38-generic (= 7.0.0-38.38), linux-image-unsigned-7.0.0-38-generic (= 7.0.0-38.38)

PACKAGES
evidence_cache_invalidate
cand="$(dkms_incompat_prior_kernel_candidate '7.0.0-38-generic' '7.0' 2>/dev/null || true)"
[[ -z "$cand" ]] || fail "no older stanza must resolve no candidate (honest absence), got: $cand"
# End of the H1/H2 scope: drop the fixture dpkg stub so every later block
# keeps the real environment exactly as before this block.
unset -f dpkg fixture_cmpver_groups

# ---- orphaned headers detection --------------------------------------------
write_tuxedo_fixture
# Remove the old kernel's module tree but keep its headers -> orphaned.
rm -rf "$fake_root/usr/lib/modules/7.1.8.2-tuxedo-amd64"
recollect_kernel_inventory
grep -q '7.1.8.2-tuxedo-amd64' <<<"${KERNEL_ORPHANED_HEADERS[*]}" \
    || fail 'the old kernel headers without a module tree must be orphaned'
grep -q '7.1.9.1-tuxedo-amd64' <<<"${KERNEL_ORPHANED_HEADERS[*]}" \
    && fail 'the latest kernel (with a module tree) must never be orphaned'
run_selected_chroot() { return 1; }
output="$(diagnostic_kernel || true)"
grep -q '^Kernel orphaned headers: 7.1.8.2-tuxedo-amd64$' <<<"$output" \
    || fail 'orphaned-headers evidence line must name the orphaned version'

# ---- leftover kernels: TUXEDO strays + intact current kernel ----------------
# A half-removed split META (installed, its binary/modules removed -> no vmlinuz
# and no module tree) and a stray non-flavour image surface as incomplete
# (KERNEL_PARTIAL, removable through the existing partial action); an orphaned
# arch-independent common header surfaces as KERNEL_ORPHANED_HEADERS; the intact
# current kernel stays protected and never appears in orphaned/partial/removable.
write_tuxedo_strays_fixture
recollect_kernel_inventory
[[ "${KERNEL_INVENTORY_VERSIONS[*]}" == '7.3.0.1-tuxedo-amd64' ]] \
    || fail "strays fixture must leave exactly the intact kernel in the inventory: ${KERNEL_INVENTORY_VERSIONS[*]}"
[[ "$KERNEL_LATEST" == 7.3.0.1-tuxedo-amd64 ]] || fail "strays fixture latest kernel: $KERNEL_LATEST"
# The two half-removed TUXEDO METAs and the stray Debian image are incomplete.
[[ "${KERNEL_PARTIAL[*]}" == '7.1.10.2-tuxedo-amd64 7.1.13+deb14-amd64 7.2.7.1-tuxedo-amd64' ]] \
    || fail "the image strays must surface as incomplete (partial): ${KERNEL_PARTIAL[*]}"
# The orphaned common header (arch header + module tree gone) is an orphaned header.
[[ "${KERNEL_ORPHANED_HEADERS[*]}" == '7.1.8.2-common-tuxedo' ]] \
    || fail "the orphaned common header must surface as an orphaned header: ${KERNEL_ORPHANED_HEADERS[*]}"
# No zombie residue (on-disk files without an owning package) exists in this fixture.
[[ "${#KERNEL_ORPHANED_KERNELS[@]}" -eq 0 ]] \
    || fail "the strays fixture must not flag any orphaned kernel component: ${KERNEL_ORPHANED_KERNELS[*]}"
# The intact kernel is never orphaned / partial / removable.
grep -q '7.3.0.1-tuxedo-amd64' <<<"${KERNEL_ORPHANED_HEADERS[*]}" \
    && fail 'the intact kernel must never be flagged orphaned'
grep -q '7.3.0.1-tuxedo-amd64' <<<"${KERNEL_PARTIAL[*]}" \
    && fail 'the intact kernel must never be flagged incomplete'
grep -q '7.3.0.1-tuxedo-amd64' <<<"${KERNEL_REMOVABLE[*]}" \
    && fail 'the intact kernel must never be flagged removable'
run_selected_chroot() { return 1; }
output="$(diagnostic_kernel || true)"
grep -q '^Kernel inventory: total=1 protected=1 removable=0 backend=apt/dpkg$' <<<"$output" \
    || fail 'strays inventory summary must stay clean except for the incomplete/orphaned leftovers'
grep -q '^Kernel orphaned headers: 7.1.8.2-common-tuxedo$' <<<"$output" \
    || fail 'strays orphaned-headers evidence line must name the common header'
grep -q '^Kernel incomplete: 7.1.10.2-tuxedo-amd64$' <<<"$output" \
    || fail 'strays incomplete evidence line must name the half-removed meta'
grep -q '^Kernel incomplete: 7.2.7.1-tuxedo-amd64$' <<<"$output" \
    || fail 'strays incomplete evidence line must name the second half-removed meta'
grep -q '^Kernel incomplete: 7.1.13+deb14-amd64$' <<<"$output" \
    || fail 'strays incomplete evidence line must name the stray Debian image'

# ---- remove-newest: broken newest removable, running always protected -------
# This is a HOST-mode scenario: the running kernel is the older kernel, so the
# newest (broken) kernel is removable but the running kernel is never.
RUNNING_HOST_MODE=1
write_tuxedo_fixture
FAKE_RUNNING=7.1.8.2-tuxedo-amd64   # running is the OLDER kernel
recollect_kernel_inventory
REPAIR_REMOVE_NEWEST=false
kernel_is_removal_candidate 7.1.9.1-tuxedo-amd64 \
    && fail 'the newest kernel must not be a candidate without --remove-newest'
kernel_is_removal_candidate 7.1.8.2-tuxedo-amd64 \
    && fail 'the running kernel must never be a removal candidate'
REPAIR_REMOVE_NEWEST=true
kernel_is_removal_candidate 7.1.9.1-tuxedo-amd64 \
    || fail 'the newest kernel must be removable with --remove-newest'
kernel_is_removal_candidate 7.1.8.2-tuxedo-amd64 \
    && fail 'the running kernel must remain protected even with --remove-newest'
# The exact-membership validator mirrors the candidate set.
: > "$sandbox/apply.log"
run_selected_chroot() {
    printf '%s\n' \
        'Reading package lists...' \
        'Remv linux-image-7.1.9.1-tuxedo-amd64 [7.1.9.1]' \
        'Remv linux-modules-7.1.9.1-tuxedo-amd64 [7.1.9.1]' \
        'Remv linux-headers-7.1.9.1-tuxedo-amd64 [7.1.9.1]' \
        'Remv linux-headers-7.1.9.1-common-tuxedo [7.1.9.1]' \
        '0 upgraded, 0 newly installed, 4 to remove and 0 not upgraded.'
    return 0
}
run_chroot_try_display() {
    local label="$1"; shift
    if [[ "$label" == *reinstall-protected-kernels* ]]; then
        CHROOT_TRY_RC=0
        return 0
    fi
    CHROOT_TRY_RC=0
    CHROOT_TRY_OUTPUT=''
    printf '%s\n' "$@" >> "$sandbox/apply.log"
    emulate_apply_removal linux-image-7.1.9.1-tuxedo-amd64 linux-modules-7.1.9.1-tuxedo-amd64 \
        linux-headers-7.1.9.1-tuxedo-amd64 linux-headers-7.1.9.1-common-tuxedo
    return 0
}
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
status_line="$(apt_kernel_cleanup_stage)"
grep -q '^Repair change status kernels: changed$' <<<"$status_line" \
    || fail 'remove-newest must report changed'
grep -q 'linux-image-7.1.9.1-tuxedo-amd64' "$sandbox/apply.log" \
    || fail 'remove-newest must remove the newest image package'
grep -q 'linux-image-7.1.8.2-tuxedo-amd64' "$sandbox/apply.log" \
    && fail 'the running kernel package must never be removed'
REPAIR_REMOVE_NEWEST=false
FAKE_RUNNING=7.1.9.1-tuxedo-amd64

# ---- remove-newest refusal when newest == running (HOST) -------------------
write_tuxedo_fixture
FAKE_RUNNING=7.1.9.1-tuxedo-amd64   # newest IS the running kernel
REPAIR_REMOVE_NEWEST=true
recollect_kernel_inventory
run_package_stage() { :; }
adaptive_initramfs_repair() { :; }
adaptive_extlinux_repair() { :; }
adaptive_grub_stage() { :; }
set +e
refusal_out="$(repair_kernel_cleanup 2>&1)"
refusal_rc=$?
set -e
[[ "$refusal_rc" -ne 0 ]] || fail 'removing the running kernel via --remove-newest must be refused'
grep -q 'cannot be removed. Boot another kernel first' <<<"$refusal_out" \
    || fail 'the running-kernel refusal must tell the user to boot another kernel'
REPAIR_REMOVE_NEWEST=false
FAKE_RUNNING=7.1.9.1-tuxedo-amd64
RUNNING_HOST_MODE=0

# ---- orchestration reuses initramfs + GRUB after a removal -----------------
# A real removal (KERNEL_CLEANUP_APPLIED=true, set by the cleanup backend after
# it applied a transaction) triggers the initramfs + bootloader regen.
write_tuxedo_fixture
recollect_kernel_inventory
INITRAMFS_RAN=0
GRUB_RAN=0
run_package_stage() { KERNEL_CLEANUP_APPLIED=true; }
adaptive_initramfs_repair() { INITRAMFS_RAN=1; }
adaptive_extlinux_repair() { :; }
adaptive_grub_stage() { GRUB_RAN=1; }
repair_kernel_cleanup
[[ "$INITRAMFS_RAN" -eq 1 ]] || fail 'kernel cleanup must rebuild initramfs'
[[ "$GRUB_RAN" -eq 1 ]] || fail 'kernel cleanup must regenerate GRUB'

# ---- no-op removal does NOT trigger initramfs/bootloader regen --------------
# The cleanup backend proves no changes (KERNEL_CLEANUP_APPLIED stays false), so
# repair_kernel_cleanup / repair_kernel_remove_oldest must skip the regen.
write_tuxedo_fixture
recollect_kernel_inventory
KERNEL_CLEANUP_APPLIED=false
NOOP_INITRAMFS_RAN=0
NOOP_GRUB_RAN=0
run_package_stage() { KERNEL_CLEANUP_APPLIED=false; }
adaptive_initramfs_repair() { NOOP_INITRAMFS_RAN=1; }
adaptive_extlinux_repair() { :; }
adaptive_grub_stage() { NOOP_GRUB_RAN=1; }
repair_kernel_cleanup
[[ "$NOOP_INITRAMFS_RAN" -eq 0 ]] || fail 'a no-op kernel cleanup must not rebuild initramfs'
[[ "$NOOP_GRUB_RAN" -eq 0 ]] || fail 'a no-op kernel cleanup must not regenerate GRUB'
# Same gate for the interactive remove-oldest sub-action.
write_tuxedo_fixture
recollect_kernel_inventory
KERNEL_CLEANUP_APPLIED=false
NOOP_INITRAMFS_RAN=0
NOOP_GRUB_RAN=0
run_package_stage() { KERNEL_CLEANUP_APPLIED=false; }
adaptive_initramfs_repair() { NOOP_INITRAMFS_RAN=1; }
adaptive_extlinux_repair() { :; }
adaptive_grub_stage() { NOOP_GRUB_RAN=1; }
repair_kernel_remove_oldest
[[ "$NOOP_INITRAMFS_RAN" -eq 0 ]] || fail 'a no-op remove-oldest must not rebuild initramfs'
[[ "$NOOP_GRUB_RAN" -eq 0 ]] || fail 'a no-op remove-oldest must not regenerate GRUB'

# ---- initramfs rebuild after a removal uses the FRESH inventory ------------
# kernel_cleanup_stage removes the oldest kernel and marks the removal applied;
# repair_kernel_remove_oldest must then DROP the pre-removal cached baseline and
# re-collect the live inventory so adaptive_initramfs_repair rebuilds only the
# REMAINING kernels (never the just-removed one).
# Re-source the helper to restore the real sub-action (the interactive-menu test
# above replaced repair_kernel_remove_oldest with a simulation stub), then
# re-establish the Debian harness environment.
source <(sed '/^main "$@"/d' "$HELPER")
trap cleanup_sandbox EXIT

rearm_preflight_stub
TARGET_ROOT="$fake_root"
RUNNING_HOST_MODE=0
SESSION_DIR="$sandbox/session"
SESSION_LOG="$sandbox/session.log"
mkdir -p "$SESSION_DIR"
: > "$SESSION_LOG"
DPKG_PATH_OWNER_INDEX=""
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
running_kernel_version() { printf '%s\n' "${FAKE_RUNNING-7.1.9.1-tuxedo-amd64}"; }

write_tuxedo_fixture
FAKE_RUNNING=7.1.9.1-tuxedo-amd64
recollect_kernel_inventory
baseline_text="$(diagnostic_kernel_inventory || true)"
KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"

# Simulate the guarded removal exactly as apt_kernel_cleanup_stage would: drop
# the old kernel's module tree, headers, boot files, dpkg file lists and status.
kernel_cleanup_stage() {
    rm -rf "$fake_root/usr/lib/modules/7.1.8.2-tuxedo-amd64" \
           "$fake_root/usr/src/linux-headers-7.1.8.2-tuxedo-amd64" \
           "$fake_root/usr/src/linux-headers-7.1.8.2-common"
    rm -f "$fake_root/boot/vmlinuz-7.1.8.2-tuxedo-amd64" \
          "$fake_root/boot/initrd.img-7.1.8.2-tuxedo-amd64"
    rm -f "$fake_root/var/lib/dpkg/info/linux-image-7.1.8.2-tuxedo-amd64.list" \
          "$fake_root/var/lib/dpkg/info/linux-modules-7.1.8.2-tuxedo-amd64.list" \
          "$fake_root/var/lib/dpkg/info/linux-headers-7.1.8.2-tuxedo-amd64.list" \
          "$fake_root/var/lib/dpkg/info/linux-headers-7.1.8.2-common-tuxedo.list"
    emulate_apply_removal linux-image-7.1.8.2-tuxedo-amd64 linux-modules-7.1.8.2-tuxedo-amd64 \
        linux-headers-7.1.8.2-tuxedo-amd64 linux-headers-7.1.8.2-common-tuxedo
    KERNEL_CLEANUP_APPLIED=true
    # Round 118: the real cleanup stage ends with a `Repair change status
    # kernels: changed` line, which resets the kernel-inventory collect-once
    # flag; this stub mutates the fixture directly and resets the flag the
    # same way so the post-removal re-collection re-collects fresh.
    KERNEL_INVENTORY_COLLECTED=0
}
dpkg_path_owner_map_clear() {
    # Round 118: the owner index is a fixed per-session file now; the stub
    # mirrors the real function's drop (variable + fixed file) so the
    # post-removal re-collects rebuild the map from the mutated fixture.
    DPKG_PATH_OWNER_INDEX=""
    rm -f -- "${SESSION_DIR:-${TMPDIR:-/tmp}}/dpkg-owner.index" 2>/dev/null || true
}

INITRAMFS_KERNELS=""
adaptive_initramfs_repair() {
    INITRAMFS_KERNELS="$(repair_kernel_versions installed | paste -sd, -)"
}
adaptive_grub_stage() { :; }
adaptive_extlinux_repair() { :; }

REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
repair_kernel_remove_oldest

# The cached baseline must be dropped and the inventory re-collected fresh.
[[ -z "$KERNEL_BASELINE_B64" ]] \
    || fail 'remove-oldest must drop the cached baseline after the removal'
[[ "${KERNEL_INVENTORY_VERSIONS[*]}" == '7.1.9.1-tuxedo-amd64' ]] \
    || fail "remove-oldest must re-collect only the remaining kernel, got: ${KERNEL_INVENTORY_VERSIONS[*]}"
# The initramfs rebuild must target only the remaining kernel, never the removed one.
[[ "$INITRAMFS_KERNELS" == '7.1.9.1-tuxedo-amd64' ]] \
    || fail "initramfs rebuild must target only the remaining kernel, got: $INITRAMFS_KERNELS"
grep -q '7.1.8.2-tuxedo-amd64' <<<"$INITRAMFS_KERNELS" \
    && fail 'initramfs rebuild must never target the removed kernel'
KERNEL_BASELINE_B64=""

# ---- C1: the verify-only shape (the 2026-12-18 ruling) ----------------------
# The removal/install flows pass the scoped mode: the per-kernel trial builds
# (preflight_initramfs — the temporary boot-stack proof) stay for EVERY
# surviving kernel; the real `update-initramfs -u` image rewrite runs only
# where an artifact genuinely consumed the removed/added kernel — the
# UKI-embed chain on a UKI-primary layout, and the -c create for a genuinely
# MISSING image.  A survivor with an unchanged existing image gets the trial
# verification only.  Recording fakes; nothing is executed.
# Re-source the helper to restore the REAL adaptive_initramfs_repair (the
# previous section stubbed it at the top level), then re-establish the Debian
# harness environment exactly like the round-2408 section does.
source <(sed '/^main "$@"/d' "$HELPER")
trap cleanup_sandbox EXIT

rearm_preflight_stub
TARGET_ROOT="$fake_root"
RUNNING_HOST_MODE=0
SESSION_DIR="$sandbox/session"
SESSION_LOG="$sandbox/session.log"
mkdir -p "$SESSION_DIR"
: > "$SESSION_LOG"
DPKG_PATH_OWNER_INDEX=""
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
running_kernel_version() { printf '%s\n' "${FAKE_RUNNING-7.1.9.1-tuxedo-amd64}"; }
FAKE_RUNNING=7.1.9.1-tuxedo-amd64
(
    KERNEL_REMOVE_MODE=""
    KERNEL_STAGE_STATUS_KEY="kernels"
    VERIFY_LOG="$sandbox/verify-only.log"
    : > "$VERIFY_LOG"
    preflight_initramfs() { printf 'preflight\n' >> "$VERIFY_LOG"; }
    run_chroot_try_display() {
        local label="$1" args
        shift
        CHROOT_TRY_RC=0
        CHROOT_TRY_OUTPUT=''
        args="$*"
        printf 'apply:%s\n' "$args" >> "$VERIFY_LOG"
        if [[ "$args" == "update-initramfs -c -k "* ]]; then
            printf 'x' > "$TARGET_ROOT/boot/initrd.img-${args##* }"
        fi
    }
    run_selected_chroot() { return 0; }
    run_chroot_try() { CHROOT_TRY_RC=0; CHROOT_TRY_OUTPUT=''; return 0; }
    initramfs_image_fingerprint() { printf 'fp\n'; }
    is_tuxedo_uki_layout() { return 1; }

    # Non-UKI layout, every survivor's image present: trial builds only, no
    # -u rewrite, no -c create.  The fixture's initrd images are empty files;
    # fill them with real content (the helper's -s check treats an empty
    # image as a genuinely missing one).
    write_tuxedo_fixture
    printf 'dummy\n' > "$fake_root/boot/initrd.img-7.1.8.2-tuxedo-amd64"
    printf 'dummy\n' > "$fake_root/boot/initrd.img-7.1.9.1-tuxedo-amd64"
    recollect_kernel_inventory
    REPAIR_CHANGE_STATUS_COLLECT=0
    REPAIR_CHANGE_STATUS_COLLECTED=()
    adaptive_initramfs_repair verify-only >/dev/null 2>&1
    grep -q '^preflight$' "$VERIFY_LOG" \
        || fail 'verify-only must keep the per-kernel trial builds (preflight)'
    grep -q 'apply:update-initramfs -u' "$VERIFY_LOG" \
        && fail 'verify-only on a non-UKI layout must not rewrite the survivors (-u ran)'
    grep -q 'apply:update-initramfs -c' "$VERIFY_LOG" \
        && fail 'verify-only must not create an image that already exists'

    # A genuinely MISSING image still gets the -c create (the boot-critical
    # image must exist — a real consumer of the kernel inventory).
    : > "$VERIFY_LOG"
    rm -f "$fake_root/boot/initrd.img-7.1.8.2-tuxedo-amd64"
    adaptive_initramfs_repair verify-only >/dev/null 2>&1
    grep -q 'apply:update-initramfs -c -k 7.1.8.2-tuxedo-amd64' "$VERIFY_LOG" \
        || fail 'verify-only must still create a genuinely missing image (-c)'
    grep -q 'apply:update-initramfs -u' "$VERIFY_LOG" \
        && fail 'verify-only with one missing image must not rewrite the unchanged survivors'
    [[ -f "$fake_root/boot/initrd.img-7.1.8.2-tuxedo-amd64" ]] \
        || fail 'the -c create must leave the image in place'

    # The UKI-embed consumer keeps the real -u for EVERY surviving kernel.
    : > "$VERIFY_LOG"
    is_tuxedo_uki_layout() { return 0; }
    adaptive_initramfs_repair verify-only >/dev/null 2>&1
    for kver in 7.1.8.2-tuxedo-amd64 7.1.9.1-tuxedo-amd64; do
        grep -q "apply:update-initramfs -u -k $kver" "$VERIFY_LOG" \
            || fail "verify-only on a UKI-primary layout must keep the real -u for $kver"
    done
)

# ---- C1: the removal/install callers pass the verify-only mode --------------
(
    write_tuxedo_fixture
    recollect_kernel_inventory
    MODE_CAPTURE="$sandbox/initramfs-mode.log"
    : > "$MODE_CAPTURE"
    run_package_stage() { KERNEL_CLEANUP_APPLIED=true; }
    kernel_cleanup_stage() { KERNEL_CLEANUP_APPLIED=true; }
    adaptive_initramfs_repair() { printf '%s\n' "${1:-full}" > "$MODE_CAPTURE"; }
    adaptive_extlinux_repair() { :; }
    adaptive_grub_stage() { :; }
    REPAIR_CHANGE_STATUS_COLLECT=0
    REPAIR_CHANGE_STATUS_COLLECTED=()
    repair_kernel_cleanup >/dev/null 2>&1 || true
    grep -qx 'verify-only' "$MODE_CAPTURE" \
        || fail "repair_kernel_cleanup must pass verify-only, got: $(cat "$MODE_CAPTURE")"
    repair_kernel_remove_oldest >/dev/null 2>&1 || true
    grep -qx 'verify-only' "$MODE_CAPTURE" \
        || fail "repair_kernel_remove_oldest must pass verify-only, got: $(cat "$MODE_CAPTURE")"
    # The explicit initramfs repair (the stage dispatch shape) keeps the full
    # shape: a bare call receives no mode.
    adaptive_initramfs_repair >/dev/null 2>&1 || true
    grep -qx 'full' "$MODE_CAPTURE" \
        || fail "a bare adaptive_initramfs_repair call must stay the full shape, got: $(cat "$MODE_CAPTURE")"
)

# ---- C1b: the cleanup paths re-point the UKI at the NEWEST (remove-partial) --
# The vendor postrm hook fires when the partial kernel's packages purge and
# rebuilds TUX.EFI from the chroot's uname (the RUNNING kernel) — on a
# UKI-primary layout the stage must re-point the UKI at the NEWEST installed
# kernel and regenerate the bootloader config; a non-UKI layout stays without
# the re-point (nothing consumes the kernel inventory there).
(
    write_tuxedo_fixture
    rm -f "$fake_root/boot/vmlinuz-7.1.8.2-tuxedo-amd64"
    recollect_kernel_inventory
    grep -q '7.1.8.2-tuxedo-amd64' <<<"${KERNEL_PARTIAL[*]}" \
        || fail 'fixture must surface the partial kernel for the re-point test'
    REPOINT_LOG="$sandbox/partial-repoint.log"
    : > "$REPOINT_LOG"
    apt_kernel_remove_partial_stage() {
        KERNEL_CLEANUP_APPLIED=true
        repair_change_status "$KERNEL_STAGE_STATUS_KEY" changed
    }
    tuxedo_uki_repoint_kernel() { printf '%s\n' "$1" >> "$REPOINT_LOG"; }
    adaptive_grub_stage() { printf 'grub\n' >> "$REPOINT_LOG"; }
    adaptive_extlinux_repair() { printf 'extlinux\n' >> "$REPOINT_LOG"; }
    REPAIR_CHANGE_STATUS_COLLECT=0
    REPAIR_CHANGE_STATUS_COLLECTED=()
    TARGET_BOOTLOADER_BACKEND=grub

    # Non-UKI layout: no re-point fires.
    is_tuxedo_uki_layout() { return 1; }
    repair_kernel_remove_partial 7.1.8.2-tuxedo-amd64
    [[ -s "$REPOINT_LOG" ]] \
        && fail "remove-partial on a non-UKI layout must not re-point the UKI: $(cat "$REPOINT_LOG")"

    # UKI-primary layout: the re-point fires for the NEWEST kernel and the
    # bootloader config is regenerated.
    : > "$REPOINT_LOG"
    is_tuxedo_uki_layout() { return 0; }
    repair_kernel_remove_partial 7.1.8.2-tuxedo-amd64
    grep -qx '7.1.9.1-tuxedo-amd64' "$REPOINT_LOG" \
        || fail "remove-partial must re-point the UKI at the NEWEST kernel, got: $(cat "$REPOINT_LOG")"
    grep -qx 'grub' "$REPOINT_LOG" \
        || fail 'remove-partial must regenerate the bootloader config after the re-point'
)

# ---- C1b: remove-orphaned-support re-points only on an APPLIED removal ------
# A changed orphaned build-support purge re-points the UKI at the newest
# kernel on a UKI-primary layout; a proven no-op does not.
(
    write_kbuild_fixture
    recollect_kernel_inventory
    grep -q '7.1.10.2' <<<"${KERNEL_ORPHANED_SUPPORT_VERSIONS[*]}" \
        || fail 'fixture must surface the orphaned build-support version'
    REPOINT_LOG="$sandbox/ors-repoint.log"
    : > "$REPOINT_LOG"
    tuxedo_uki_repoint_kernel() { printf '%s\n' "$1" >> "$REPOINT_LOG"; }
    adaptive_grub_stage() { printf 'grub\n' >> "$REPOINT_LOG"; }
    adaptive_extlinux_repair() { printf 'extlinux\n' >> "$REPOINT_LOG"; }
    run_selected_chroot() {
        printf '%s\n' \
            'Reading package lists...' \
            'Remv linux-kbuild-7.1.10.2 [7.1.10.2]' \
            '0 upgraded, 0 newly installed, 1 to remove and 0 not upgraded.'
        return 0
    }
    run_chroot_try_display() { CHROOT_TRY_RC=0; CHROOT_TRY_OUTPUT=''; return 0; }
    REPAIR_CHANGE_STATUS_COLLECT=0
    REPAIR_CHANGE_STATUS_COLLECTED=()
    TARGET_BOOTLOADER_BACKEND=grub
    is_tuxedo_uki_layout() { return 0; }

    # The apply succeeds: changed -> the re-point fires for the newest.
    status_line="$(repair_kernel_remove_orphaned_support)"
    grep -q '^Repair change status kernels:remove-orphaned-support: changed$' <<<"$status_line" \
        || fail 'orphaned build-support removal must report changed'
    grep -qx '7.1.13.1-tuxedo-amd64' "$REPOINT_LOG" \
        || fail "remove-orphaned-support must re-point the UKI at the NEWEST kernel, got: $(cat "$REPOINT_LOG")"

    # The simulation reports no work: unchanged -> no re-point.
    : > "$REPOINT_LOG"
    run_selected_chroot() {
        printf '%s\n' \
            'Reading package lists...' \
            '0 upgraded, 0 newly installed, 0 to remove and 0 not upgraded.'
        return 0
    }
    status_line="$(repair_kernel_remove_orphaned_support)"
    grep -q '^Repair change status kernels:remove-orphaned-support: unchanged|reason:no-orphaned-build-support$' <<<"$status_line" \
        || fail 'a no-op orphaned build-support removal must report unchanged'
    if [[ -s "$REPOINT_LOG" ]]; then
        fail "a no-op removal must not re-point the UKI: $(cat "$REPOINT_LOG")"
    fi
)

# ---- C1b: the make-default (boot-prior) fallback-only switch ---------------
# The 2026-12-18 backend-aware ruling REVERTED the round-33 re-embed: on a
# UKI-primary layout the CONFIRM names the fallback-only action (no re-embed),
# the shared re-point does NOT run, and the completion carries the
# fallback-only both-facts reason (the selected kernel + the primary UKI's
# still-embedded kernel); a non-UKI host keeps the plain switch (saved_entry
# alone, the next-boot claim).
(
    write_tuxedo_fixture
    recollect_kernel_inventory
    CONFIRM_LOG="$sandbox/boot-prior-confirm.log"
    REPOINT_LOG="$sandbox/boot-prior-repoint.log"
    STATUS_LOG="$sandbox/boot-prior-status.log"
    : > "$CONFIRM_LOG"
    : > "$REPOINT_LOG"
    : > "$STATUS_LOG"
    dkms_incompat_remedy_confirm() { printf '%s\n' "$1" >> "$CONFIRM_LOG"; return 0; }
    dkms_incompat_prior_kernel_boot_default_ensure() { printf 'boot-default-switched|saved_entry=x\n'; return 0; }
    tuxedo_uki_repoint_kernel() { printf '%s\n' "$1" >> "$REPOINT_LOG"; }
    tuxedo_uki_current_embedded_kernel() { printf '7.1.9.1-tuxedo-amd64\n'; return 0; }
    repair_change_status() { printf '%s|%s\n' "$1" "$2" >> "$STATUS_LOG"; }
    repair_reboot_required_emit() { :; }
    REPAIR_CHANGE_STATUS_COLLECT=0
    REPAIR_CHANGE_STATUS_COLLECTED=()

    # Non-UKI host: the saved_entry alone; the CONFIRM keeps the plain wording.
    is_tuxedo_uki_layout() { return 1; }
    kernel_boot_selection_ensure 7.1.8.2-tuxedo-amd64 kernels:boot-prior
    grep -q 'Switch the next-boot default to the installed kernel 7.1.8.2-tuxedo-amd64 — the system boots it on the next reboot.' "$CONFIRM_LOG" \
        || fail 'the non-UKI boot-prior CONFIRM must keep the plain switch wording'
    [[ -s "$REPOINT_LOG" ]] \
        && fail 'a non-UKI boot-prior must not re-embed the UKI'
    grep -q 'kernels:boot-prior|changed|reason:kernel-boot-default-switched|param:7.1.8.2-tuxedo-amd64' "$STATUS_LOG" \
        || fail "the non-UKI boot-prior must keep the plain switched reason, got: $(cat "$STATUS_LOG")"

    # Non-UKI already-correct: the saved_entry already names the kernel — the
    # switch is a genuine no-op (unchanged|boot-default-already-correct), never
    # changed (the make-default no-op honesty).
    : > "$CONFIRM_LOG"
    : > "$STATUS_LOG"
    dkms_incompat_prior_kernel_boot_default_ensure() { printf 'boot-default-switched|already-correct\n'; return 0; }
    is_tuxedo_uki_layout() { return 1; }
    kernel_boot_selection_ensure 7.1.8.2-tuxedo-amd64 kernels:boot-prior
    grep -q 'kernels:boot-prior|unchanged|reason:boot-default-already-correct|param:7.1.8.2-tuxedo-amd64' "$STATUS_LOG" \
        || fail "the non-UKI already-correct boot-prior must report the honest unchanged verdict, got: $(cat "$STATUS_LOG")"

    # UKI-primary host: the CONFIRM names the fallback-only action (no re-embed
    # claim), the re-point does NOT run, and the completion carries the
    # fallback-only both-facts reason (selected kernel + still-embedded kernel).
    : > "$CONFIRM_LOG"
    : > "$REPOINT_LOG"
    : > "$STATUS_LOG"
    is_tuxedo_uki_layout() { return 0; }
    dkms_incompat_prior_kernel_boot_default_ensure() { printf 'boot-default-switched|saved_entry=x\n'; return 0; }
    kernel_boot_selection_ensure 7.1.8.2-tuxedo-amd64 kernels:boot-prior
    grep -q 'the GRUB fallback' "$CONFIRM_LOG" \
        || fail 'the UKI-primary boot-prior CONFIRM must name the fallback-only action'
    if grep -q 'rebuild the TUXEDO UKI' "$CONFIRM_LOG"; then
        fail 'the UKI-primary boot-prior CONFIRM must NOT claim the re-embed'
    fi
    if [[ -s "$REPOINT_LOG" ]]; then
        fail "a UKI-primary boot-prior must NOT re-embed the UKI (got: $(cat "$REPOINT_LOG"))"
    fi
    grep -q 'kernels:boot-prior|changed|reason:kernel-boot-default-switched-uki|param:7.1.8.2-tuxedo-amd64|param:7.1.9.1-tuxedo-amd64' "$STATUS_LOG" \
        || fail "the UKI-primary boot-prior must carry the fallback-only both-facts reason, got: $(cat "$STATUS_LOG")"

    # UKI-primary already-correct: the saved_entry already names the kernel — a
    # genuine no-op (never changed, never a re-embed) on the UKI-primary layout
    # too (the make-default no-op honesty).
    : > "$CONFIRM_LOG"
    : > "$REPOINT_LOG"
    : > "$STATUS_LOG"
    is_tuxedo_uki_layout() { return 0; }
    dkms_incompat_prior_kernel_boot_default_ensure() { printf 'boot-default-switched|already-correct\n'; return 0; }
    kernel_boot_selection_ensure 7.1.8.2-tuxedo-amd64 kernels:boot-prior
    grep -q 'kernels:boot-prior|unchanged|reason:boot-default-already-correct|param:7.1.8.2-tuxedo-amd64' "$STATUS_LOG" \
        || fail "the UKI-primary already-correct boot-prior must report the honest unchanged verdict, got: $(cat "$STATUS_LOG")"
    if [[ -s "$REPOINT_LOG" ]]; then
        fail 'the UKI-primary already-correct boot-prior must not re-embed the UKI'
    fi
)

# ---- C1d: the install-prior dkms-incompat CONFIRM (install-only wording) ----
# The standard-kernel model: the install-prior remedy just installs — no
# next-boot default switch rides it (the manual Make Standard / Boot into it
# action is the only switch).  The CONFIRM names the install alone (never the
# switch/fallback), and the completion is the plain -installed reason (with
# the -uki both-facts note on a UKI-primary layout).  Drives the REAL
# dkms_incompat_remedy_install_prior_kernel with the dkms evidence + the
# prior-candidate derivation stubbed to a fixed cand (the CONFIRM wording is
# the behaviour under test — the recording-fake pattern).
(
    TARGET_ROOT="$fake_root"
    TARGET_PACKAGE_MANAGER=apt/dpkg
    RUNNING_HOST_MODE=1
    SESSION_DIR="$sandbox/session"
    SESSION_LOG="$sandbox/session.log"
    mkdir -p "$SESSION_DIR"
    : > "$SESSION_LOG"
    CONFIRM_LOG="$sandbox/install-prior-confirm.log"
    STATUS_LOG="$sandbox/install-prior-status.log"
    : > "$CONFIRM_LOG"
    : > "$STATUS_LOG"
    dkms_incompat_remedy_confirm() { printf '%s\n' "$1" >> "$CONFIRM_LOG"; return 0; }
    dkms_incompat_for_kernel() { printf '510.108.03\t7.1.9.1-tuxedo-amd64\n'; }
    dkms_incompat_bound_for_kernel() { printf '7.2\n'; }
    dkms_incompat_prior_kernel_candidate() { printf '7.1.8.2-tuxedo-amd64\n'; }
    apt_install_prior_protected_refusal() { :; return 0; }
    safe_apt_install_packages() { :; return 0; }
    repair_change_status() { printf '%s|%s\n' "$1" "$2" >> "$STATUS_LOG"; }
    repair_reboot_required_emit() { :; }
    REPAIR_CHANGE_STATUS_COLLECT=0
    REPAIR_CHANGE_STATUS_COLLECTED=()

    # Non-UKI host: the CONFIRM names the install alone; the completion is the
    # plain -installed reason (never a -default switch reason).
    is_tuxedo_uki_layout() { return 1; }
    dkms_incompat_remedy_install_prior_kernel 7.1.9.1-tuxedo-amd64 kernels:install-prior
    grep -q 'Install the prior repository kernel 7.1.8.2-tuxedo-amd64 (linux-image-7.1.8.2-tuxedo-amd64) — the newest kernel version the module 510.108.03 still supports (its declared ceiling is kernel 7.2).' "$CONFIRM_LOG" \
        || fail "the non-UKI install-prior CONFIRM must name the install alone, got: $(cat "$CONFIRM_LOG")"
    if grep -q 'next-boot default\|the GRUB fallback' "$CONFIRM_LOG"; then
        fail 'an install-prior CONFIRM must NOT name a next-boot default switch anymore'
    fi
    grep -q 'kernels:install-prior|changed|reason:prior-kernel-installed|param:7.1.8.2-tuxedo-amd64' "$STATUS_LOG" \
        || fail "the non-UKI install-prior keeps the plain -installed reason, got: $(cat "$STATUS_LOG")"

    # UKI-primary host: the same install-only CONFIRM; the completion carries
    # the -uki both-facts note (install + still-embedded kernel).
    : > "$CONFIRM_LOG"
    : > "$STATUS_LOG"
    is_tuxedo_uki_layout() { return 0; }
    tuxedo_uki_current_embedded_kernel() { printf '7.3.9-tuxedo-amd64\n'; }
    dkms_incompat_remedy_install_prior_kernel 7.1.9.1-tuxedo-amd64 kernels:install-prior
    grep -q 'Install the prior repository kernel 7.1.8.2-tuxedo-amd64' "$CONFIRM_LOG" \
        || fail 'the UKI-primary install-prior CONFIRM must name the install alone'
    if grep -q 'next-boot default\|the GRUB fallback' "$CONFIRM_LOG"; then
        fail 'the UKI-primary install-prior CONFIRM must NOT name a next-boot default switch'
    fi
    grep -q 'kernels:install-prior|changed|reason:prior-kernel-installed-uki|param:7.1.8.2-tuxedo-amd64|param:7.3.9-tuxedo-amd64' "$STATUS_LOG" \
        || fail "the UKI-primary install-prior keeps the -uki install reason, got: $(cat "$STATUS_LOG")"
)

# ---- C1e: the rpm hold-collision refusal (the dnf5 name-lock finding) ------
# On rpm a held kernel subpackage name-locks its NAME (dnf5 versionlock /
# excludepkgs), so installing a DIFFERENT kernel's same-named subpackage is
# excluded.  The install-prior remedy refuses BEFORE the CONFIRM with the honest
# release-first reason naming the held packages; apt/dpkg holds are per-version,
# so the apt leg never fires the refusal.  Drives the REAL
# dkms_incompat_remedy_install_prior_kernel with the hold state + candidate
# stubbed (the recording-fake pattern).
(
    TARGET_ROOT="$fake_root"
    RUNNING_HOST_MODE=1
    SESSION_DIR="$sandbox/session"
    SESSION_LOG="$sandbox/session.log"
    mkdir -p "$SESSION_DIR"
    : > "$SESSION_LOG"
    CONFIRM_LOG="$sandbox/hold-collision-confirm.log"
    STATUS_LOG="$sandbox/hold-collision-status.log"
    : > "$CONFIRM_LOG"; : > "$STATUS_LOG"
    dkms_incompat_remedy_confirm() { printf '%s\n' "$1" >> "$CONFIRM_LOG"; return 0; }
    dkms_incompat_for_kernel() { printf 'zfs-dkms 2.4.4\tkernel=x\n'; }
    dkms_incompat_bound_for_kernel() { printf '7.2\n'; }
    dkms_incompat_prior_kernel_candidate() { printf '6.19.10-200.fc44.x86_64\n'; }
    apt_install_prior_protected_refusal() { return 1; }
    safe_apt_install_packages() { :; return 0; }
    repair_change_status() { printf '%s|%s\n' "$1" "$2" >> "$STATUS_LOG"; }
    repair_reboot_required_emit() { :; }
    REPAIR_CHANGE_STATUS_COLLECT=0
    REPAIR_CHANGE_STATUS_COLLECTED=()

    # rpm: a held versioned subpackage name-locks its NAME — refuse + name it.
    TARGET_PACKAGE_MANAGER=rpm
    kernel_hold_state_probe() {
        KERNEL_HELD=("kernel-core=6.19.10-200.fc44" "kernel-devel=6.19.10-200.fc44")
        KERNEL_HOLD_BACKEND=dnf5-versionlock
        return 0
    }
    dkms_incompat_remedy_install_prior_kernel 6.20.1-200.fc44.x86_64 kernels:install-prior
    grep -q 'kernels:install-prior|unchanged|reason:kernel-install-held-blocked|param:kernel-core kernel-devel' "$STATUS_LOG" \
        || fail "the rpm hold-collision must refuse naming the held packages, got: $(cat "$STATUS_LOG")"
    if [[ -s "$CONFIRM_LOG" ]]; then
        fail "the hold-collision refusal must fire BEFORE the CONFIRM, got: $(cat "$CONFIRM_LOG")"
    fi

    # apt/dpkg: per-version holds never fire the refusal — the CONFIRM proceeds.
    : > "$CONFIRM_LOG"; : > "$STATUS_LOG"
    TARGET_PACKAGE_MANAGER=apt/dpkg
    kernel_hold_state_probe() {
        KERNEL_HELD=("linux-image-6.19.10-tuxedo-amd64")
        KERNEL_HOLD_BACKEND=apt-mark
        return 0
    }
    dkms_incompat_remedy_install_prior_kernel 6.20.1-tuxedo-amd64 kernels:install-prior
    grep -q 'reason:kernel-install-held-blocked' "$STATUS_LOG" \
        && fail "apt must NOT emit the hold-collision refusal, got: $(cat "$STATUS_LOG")"
    grep -q 'Install the prior repository kernel' "$CONFIRM_LOG" \
        || fail "apt must proceed to the CONFIRM, got: $(cat "$CONFIRM_LOG")"
)

# ---- C1g: the stale-hold re-probe (the release-then-install finding) ------
# The refusal decision must re-probe the FRESH hold state at refusal time —
# never trust the CACHED KERNEL_HELD left by the last diagnostic (before the
# release).  The user's finding: release the holds, then install-prior still
# refused with kernel-install-held-blocked while the rows showed "not held".
# The fixture pre-populates KERNEL_HELD with the stale held entries (the cached
# diagnostic state) and drives the REAL dkms_incompat_remedy_install_prior_kernel
# with the fresh probe stubbed (the recording-fake pattern): the release shape
# must NOT refuse (the fresh empty probe wins over the stale cache); the
# genuinely-held shape must STILL refuse.
(
    TARGET_ROOT="$fake_root"
    RUNNING_HOST_MODE=1
    SESSION_DIR="$sandbox/session"
    SESSION_LOG="$sandbox/session.log"
    mkdir -p "$SESSION_DIR"
    : > "$SESSION_LOG"
    CONFIRM_LOG="$sandbox/stale-hold-confirm.log"
    STATUS_LOG="$sandbox/stale-hold-status.log"
    : > "$CONFIRM_LOG"; : > "$STATUS_LOG"
    dkms_incompat_remedy_confirm() { printf '%s\n' "$1" >> "$CONFIRM_LOG"; return 0; }
    dkms_incompat_for_kernel() { printf 'zfs-dkms 2.4.4\tkernel=x\n'; }
    dkms_incompat_bound_for_kernel() { printf '7.2\n'; }
    dkms_incompat_prior_kernel_candidate() { printf '6.19.10-200.fc44.x86_64\n'; }
    apt_install_prior_protected_refusal() { return 1; }
    safe_apt_install_packages() { :; return 0; }
    guarded_rpm_kernel_install_packages() { :; return 0; }
    repair_change_status() { printf '%s|%s\n' "$1" "$2" >> "$STATUS_LOG"; }
    repair_reboot_required_emit() { :; }
    REPAIR_CHANGE_STATUS_COLLECT=0
    REPAIR_CHANGE_STATUS_COLLECTED=()
    TARGET_PACKAGE_MANAGER=rpm

    # 1. The stale-cache shape: KERNEL_HELD still carries the PRE-RELEASE held
    #    entries (the last diagnostic's cached state — kernel-core/-devel/
    #    -modules-core, the exact set the user saw) while the FRESH probe sees
    #    the release (empty).  The refusal must use the FRESH probe — it must
    #    NOT refuse, and the CONFIRM proceeds.
    KERNEL_HELD=("kernel-core=6.19.10-200.fc44" "kernel-devel=6.19.10-200.fc44" "kernel-modules-core=6.19.10-200.fc44")
    KERNEL_HOLD_BACKEND=dnf5-versionlock
    kernel_hold_state_probe() {
        KERNEL_HELD=()
        KERNEL_METAPACKAGES_HELD=()
        KERNEL_HOLD_BACKEND=dnf5-versionlock
        return 0
    }
    dkms_incompat_remedy_install_prior_kernel 6.20.1-200.fc44.x86_64 kernels:install-prior
    grep -q 'reason:kernel-install-held-blocked' "$STATUS_LOG" \
        && fail "the release-then-install must NOT refuse (the refusal trusted the stale cached KERNEL_HELD), got: $(cat "$STATUS_LOG")"
    grep -q 'Install the prior repository kernel' "$CONFIRM_LOG" \
        || fail "the release-then-install must proceed to the CONFIRM, got: $(cat "$CONFIRM_LOG")"

    # 2. The genuinely-held shape: the FRESH probe returns held entries — refuse.
    : > "$CONFIRM_LOG"; : > "$STATUS_LOG"
    kernel_hold_state_probe() {
        KERNEL_HELD=("kernel-core=6.19.10-200.fc44" "kernel-devel=6.19.10-200.fc44")
        KERNEL_METAPACKAGES_HELD=()
        KERNEL_HOLD_BACKEND=dnf5-versionlock
        return 0
    }
    dkms_incompat_remedy_install_prior_kernel 6.20.1-200.fc44.x86_64 kernels:install-prior
    grep -q 'reason:kernel-install-held-blocked' "$STATUS_LOG" \
        || fail "the genuinely-held fresh probe must still refuse, got: $(cat "$STATUS_LOG")"
    if [[ -s "$CONFIRM_LOG" ]]; then
        fail "the genuinely-held refusal must fire BEFORE the CONFIRM, got: $(cat "$CONFIRM_LOG")"
    fi
)

# ---- C1f: the rpm kernel install preserves the boot default (item 4) -------
# dnf's kernel scriptlet flips the grubenv saved_entry; the guarded rpm KERNEL
# install wrapper must restore the pre-install grubenv byte-identically, and
# skip the restore on a proven no-op and on an unchanged saved_entry (the
# standard-kernel model: install = install only, never the standard).  The
# recording-fake pattern with the grubenv probe + restore stubbed.
(
    TARGET_ROOT="$fake_root"
    RUNNING_HOST_MODE=1
    SESSION_DIR="$sandbox/session"
    SESSION_LOG="$sandbox/session.log"
    mkdir -p "$SESSION_DIR"
    : > "$SESSION_LOG"
    mkdir -p "$fake_root/boot/grub2"
    printf '# GRUB Environment Block' > "$fake_root/boot/grub2/grubenv"
    truncate -s 1024 "$fake_root/boot/grub2/grubenv"
    RESTORE_LOG="$sandbox/rpm-kernel-grubenv-restore.log"
    : > "$RESTORE_LOG"
    grub_env_path() { printf '/boot/grub2/grubenv\n'; }
    saved_state="old-id"
    fedora_default_grubenv_saved_entry() { printf '%s\n' "$saved_state"; }
    repair_file_fingerprint() { printf 'sha-test\n'; }
    fedora_default_restore_grubenv() { printf 'restore\n' >> "$RESTORE_LOG"; return 0; }

    # a real apply that flips saved_entry restores it
    guarded_rpm_install_packages() { saved_state="new-id"; return 0; }
    guarded_rpm_kernel_install_packages kernel-6.19.10 kernel-devel-6.19.10
    grep -q 'restore' "$RESTORE_LOG" \
        || fail "the rpm kernel install must restore the grubenv when saved_entry changed"

    # a proven no-op skips the restore
    : > "$RESTORE_LOG"
    saved_state="old-id"
    guarded_rpm_install_packages() { saved_state="new-id"; return 1; }
    if guarded_rpm_kernel_install_packages kernel-6.19.10 kernel-devel-6.19.10; then
        fail "a no-op rpm kernel install must return 1"
    fi
    if [[ -s "$RESTORE_LOG" ]]; then
        fail "a no-op rpm kernel install must NOT restore the grubenv"
    fi

    # an unchanged saved_entry skips the restore
    : > "$RESTORE_LOG"
    saved_state="old-id"
    guarded_rpm_install_packages() { saved_state="old-id"; return 0; }
    guarded_rpm_kernel_install_packages kernel-6.19.10 kernel-devel-6.19.10
    if [[ -s "$RESTORE_LOG" ]]; then
        fail "an unchanged saved_entry must NOT restore the grubenv"
    fi
)

# ---- C1b: the re-point's honest mismatch branch (never a silent wrong embed) --
# The vendor hook leaves the UKI embedding the RUNNING kernel; the read-back
# must name the embedded-vs-requested mismatch, fall back to the direct build
# and fail closed when the embed still does not name the requested kernel.
(
    write_tuxedo_fixture
    : > "$sandbox/repoint-fail.log"
    mkdir -p "$fake_root/usr/sbin"
    touch "$fake_root/usr/sbin/update-initramfs"
    chmod +x "$fake_root/usr/sbin/update-initramfs"
    TARGET_BOOTLOADER_BACKEND=grub
    esp_writable_preflight() { return 0; }
    run_chroot_try_display() {
        local label="$1"; shift
        CHROOT_TRY_RC=0
        CHROOT_TRY_OUTPUT=''
        printf 'x' > "$TARGET_ROOT/boot/initrd.img-${*: -1}"
    }
    tuxedo_uki_embedded_kernel() { printf '7.1.8.2-tuxedo-amd64\n'; return 0; }
    tuxedo_uki_direct_build() { printf 'direct\n' >> "$sandbox/repoint-fail.log"; return 0; }
    REPAIR_CHANGE_STATUS_COLLECT=0
    REPAIR_CHANGE_STATUS_COLLECTED=()
    if command -v objcopy >/dev/null 2>&1; then
        set +e
        repoint_out="$(tuxedo_uki_repoint_kernel 7.1.9.1-tuxedo-amd64 2>&1)"
        repoint_rc=$?
        set -e
        [[ "$repoint_rc" -ne 0 ]] || fail 'a mismatching embedded kernel must fail the re-point closed'
        grep -q "embeds '7.1.8.2-tuxedo-amd64' but kernel '7.1.9.1-tuxedo-amd64' was requested" <<<"$repoint_out" \
            || fail "the re-point failure must name the embedded-vs-requested mismatch: $repoint_out"
        grep -q 'msg:uki-vendor-stale' <<<"$repoint_out" \
            || fail 'the stale-embed evidence line is missing from the re-point transcript'
        grep -qx 'direct' "$sandbox/repoint-fail.log" \
            || fail 'a stale vendor embed must fall back to the direct ukify rebuild'
    fi
)

# ---- C1c: the removal-flow UKI-embed read-back (the C1 whole-loop) ----------
# The removal flows end their initramfs stage with the UKI re-embedding the
# newest (the verify-only -u ordering).  The read-back must then prove the
# embedded kernel names the newest installed kernel: a matching embed emits the
# uki-embedded-kernel evidence and succeeds; a wrong embed fails closed with the
# embedded-vs-newest mismatch WARNING (never a silent wrong embed).
(
    write_tuxedo_fixture
    recollect_kernel_inventory
    READBACK_LOG="$sandbox/readback.log"
    : > "$READBACK_LOG"
    kernel_cleanup_stage() { KERNEL_CLEANUP_APPLIED=true; }
    adaptive_initramfs_repair() { printf 'initramfs\n' >> "$READBACK_LOG"; }
    adaptive_grub_stage() { printf 'grub\n' >> "$READBACK_LOG"; }
    adaptive_extlinux_repair() { printf 'extlinux\n' >> "$READBACK_LOG"; }
    is_tuxedo_uki_layout() { return 0; }
    REPAIR_CHANGE_STATUS_COLLECT=0
    REPAIR_CHANGE_STATUS_COLLECTED=()
    TARGET_BOOTLOADER_BACKEND=grub

    if command -v objcopy >/dev/null 2>&1; then
        # Matching embed: the read-back emits the evidence and the removal
        # completes (no failure).
        tuxedo_uki_current_embedded_kernel() { printf '7.1.9.1-tuxedo-amd64\n'; return 0; }
        set +e
        readback_out="$(repair_kernel_remove_oldest 2>&1)"
        readback_rc=$?
        set -e
        [[ "$readback_rc" -eq 0 ]] || fail "the read-back must succeed on a matching embed: $readback_out"
        grep -q 'msg:uki-embedded-kernel|param:7.1.9.1-tuxedo-amd64' <<<"$readback_out" \
            || fail "the removal flow must emit the embedded-kernel evidence: $readback_out"

        # Wrong embed: the read-back names the mismatch and fails closed.
        tuxedo_uki_current_embedded_kernel() { printf '7.1.8.2-tuxedo-amd64\n'; return 0; }
        set +e
        readback_out="$(repair_kernel_remove_oldest 2>&1)"
        readback_rc=$?
        set -e
        [[ "$readback_rc" -ne 0 ]] || fail 'a wrong embedded kernel must fail the removal flow closed'
        grep -q "embeds '7.1.8.2-tuxedo-amd64' but the newest installed kernel is '7.1.9.1-tuxedo-amd64'" <<<"$readback_out" \
            || fail "the removal-flow read-back must name the embedded-vs-newest mismatch: $readback_out"
        grep -q 'msg:uki-embedded-kernel|param:7.1.8.2-tuxedo-amd64' <<<"$readback_out" \
            || fail "the removal-flow read-back must name the embedded kernel in its evidence line: $readback_out"
    fi
)

# ---- C2 condensation smoke (the counted lines + the fail-open re-print) -----
(
    SNAP_OUT="$(bash -c 'source <(sed "/^main \"\$@\"\$/d" "$1"); repair_log_filter' _ "$HELPER" <<'SNAPEOF'
Detecting snapshots ...
Found snapshot: 2024-01-15 12:00:00 | @/.snapshots/1/snapshot | pre |
Found snapshot: 2024-01-16 12:00:00 | @/.snapshots/2/snapshot | post |
Found 2 snapshot(s)
done
SNAPEOF
)"
    grep -q 'GRUB snapshot scan: 2 snapshot(s) listed (2 line(s) suppressed)' <<<"$SNAP_OUT" \
        || fail 'the snapshot listing pass must collapse to the counted line'
    grep -q 'Detecting snapshots ...' <<<"$SNAP_OUT" \
        || fail 'the Detecting snapshots wrapper must stay'
    grep -q 'Found 2 snapshot(s)' <<<"$SNAP_OUT" \
        || fail 'the Found N snapshot(s) wrapper must stay'
    grep -q 'Found snapshot:' <<<"$SNAP_OUT" \
        && fail 'the per-snapshot rows must be suppressed'
    FAIL_OUT="$(bash -c 'source <(sed "/^main \"\$@\"\$/d" "$1"); repair_log_filter' _ "$HELPER" <<'FAILEOF'
Detecting snapshots ...
Found snapshot: A | @/.snapshots/1/snapshot | pre |
Found snapshot: B | @/.snapshots/2/snapshot | post |
error: grub-mkconfig failed.
FAILEOF
)"
    grep -q 'Found snapshot: A | @/.snapshots/1/snapshot | pre |' <<<"$FAIL_OUT" \
        || fail 'a failing snapshot pass must re-print its rows (the fail-open)'
    grep -q 'error: grub-mkconfig failed.' <<<"$FAIL_OUT" \
        || fail 'the failure line must stay visible'
)

# Re-establish the harness stubs the following sections rely on (the
# FRESH-inventory section defined them at the top level and the sections
# below reuse them; this section's helper re-source restored the real
# functions, which must not leak into those sandbox fixtures).
adaptive_initramfs_repair() {
    INITRAMFS_KERNELS="$(repair_kernel_versions installed | paste -sd, -)"
}
adaptive_grub_stage() { :; }
adaptive_extlinux_repair() { :; }

# ---- orphaned kernel components (zombie) detection and removal --------------
write_tuxedo_fixture
# Leave a module tree (and a stray boot image) no package owns -> zombie.
mkdir -p "$fake_root/usr/lib/modules/7.0.0-0-tuxedo-amd64"
touch "$fake_root/boot/vmlinuz-7.0.0-0-tuxedo-amd64"
recollect_kernel_inventory
grep -q '7.0.0-0-tuxedo-amd64' <<<"${KERNEL_ORPHANED_KERNELS[*]}" \
    || fail 'an unowned module tree must be detected as an orphaned kernel'
# The fully-installed kernels are never orphaned.
grep -q '7.1.9.1-tuxedo-amd64' <<<"${KERNEL_ORPHANED_KERNELS[*]}" \
    && fail 'a fully-installed kernel must never be orphaned'
output="$(diagnostic_kernel || true)"
grep -q '^Kernel orphaned kernel: 7.0.0-0-tuxedo-amd64$' <<<"$output" \
    || fail 'the orphaned-kernel evidence line must name the zombie version'
# The gate stays available while a zombie is actionable.
if ! reason="$(kernels_unavailable_reason)"; then
    fail "kernels should be available with an orphaned kernel; got $reason"
fi
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
status_line="$(repair_kernel_remove_orphaned_kernels)"
grep -q '^Repair change status kernels:remove-orphaned-kernels: changed$' <<<"$status_line" \
    || fail 'orphaned-kernel removal must report changed'
[[ ! -d "$fake_root/usr/lib/modules/7.0.0-0-tuxedo-amd64" ]] \
    || fail 'orphaned-kernel removal must remove the zombie module tree'
[[ ! -f "$fake_root/boot/vmlinuz-7.0.0-0-tuxedo-amd64" ]] \
    || fail 'orphaned-kernel removal must remove the zombie boot image'
[[ -d "$fake_root/usr/lib/modules/7.1.9.1-tuxedo-amd64" ]] \
    || fail 'orphaned-kernel removal must not touch a protected kernel'

# ---- incomplete kernel detection (reinstall) --------------------------------
write_tuxedo_fixture
# The image package stays installed but its vmlinuz is missing -> incomplete.
rm -f "$fake_root/boot/vmlinuz-7.1.8.2-tuxedo-amd64"
recollect_kernel_inventory
grep -q '7.1.8.2-tuxedo-amd64' <<<"${KERNEL_PARTIAL[*]}" \
    || fail 'an installed image without its vmlinuz must be flagged incomplete'
grep -q '7.1.9.1-tuxedo-amd64' <<<"${KERNEL_PARTIAL[*]}" \
    && fail 'a complete kernel must never be flagged incomplete'
output="$(diagnostic_kernel || true)"
grep -q '^Kernel incomplete: 7.1.8.2-tuxedo-amd64$' <<<"$output" \
    || fail 'the incomplete evidence line must name the partial kernel'
if ! reason="$(kernels_unavailable_reason)"; then
    fail "kernels should be available with an incomplete kernel; got $reason"
fi
# The reinstall stage is a no-op (unchanged) when nothing is incomplete.
write_tuxedo_fixture
recollect_kernel_inventory
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
status_line="$(repair_kernel_reinstall)"
grep -q '^Repair change status kernels:reinstall: unchanged|reason:no-partial-kernels$' <<<"$status_line" \
    || fail 'the reinstall stage must report unchanged when nothing is incomplete'

# ---- repository-latest install (unchanged when no newer kernel) -------------
write_tuxedo_fixture
recollect_kernel_inventory
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
status_line="$(repair_kernel_install_repo_latest)"
grep -q '^Repair change status kernels:install-repo-latest: unchanged|reason:no-repo-latest-kernel$' <<<"$status_line" \
    || fail 'repo-latest install must report unchanged offline/without a newer kernel'

# ---- reinstall follow-on: initramfs + bootloader config --------------------
# repair_kernel_reinstall reinstalls the incomplete kernel's packages and must
# then rebuild the initramfs and the bootloader config so the repaired kernel
# boots (mirror repair_kernel_remove_newest's tail).  Calls are recorded to
# files because the sub-actions run inside command substitutions (a subshell).
write_tuxedo_fixture
rm -f "$fake_root/boot/vmlinuz-7.1.8.2-tuxedo-amd64"
recollect_kernel_inventory
grep -q '7.1.8.2-tuxedo-amd64' <<<"${KERNEL_PARTIAL[*]}" \
    || fail 'fixture must make the old kernel incomplete for the reinstall follow-on test'
FOLLOWON_LOG="$sandbox/followon.log"
: > "$FOLLOWON_LOG"
safe_apt_install_packages() { printf 'reinstall\n' >> "$FOLLOWON_LOG"; }
adaptive_initramfs_repair() { printf 'initramfs\n' >> "$FOLLOWON_LOG"; }
adaptive_grub_stage() { printf 'grub\n' >> "$FOLLOWON_LOG"; }
adaptive_extlinux_repair() { printf 'extlinux\n' >> "$FOLLOWON_LOG"; }
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
status_line="$(repair_kernel_reinstall)"
grep -q '^Repair change status kernels:reinstall: changed$' <<<"$status_line" \
    || fail 'reinstall must report changed after reinstalling the partial kernel'
[[ "$(cat "$FOLLOWON_LOG")" == $'reinstall\ninitramfs\ngrub' ]] \
    || fail "reinstall follow-on order wrong: $(tr '\n' ',' < "$FOLLOWON_LOG")"

# ---- orphaned-kernel removal refreshes grub (no initramfs) -----------------
# repair_kernel_remove_orphaned_kernels removes the zombie module tree + boot
# artifacts; the kernel is gone, so no initramfs rebuild is needed, but the
# bootloader config must be regenerated so the menu drops the removed kernel.
write_tuxedo_fixture
mkdir -p "$fake_root/usr/lib/modules/7.0.0-0-tuxedo-amd64"
touch "$fake_root/boot/vmlinuz-7.0.0-0-tuxedo-amd64"
recollect_kernel_inventory
grep -q '7.0.0-0-tuxedo-amd64' <<<"${KERNEL_ORPHANED_KERNELS[*]}" \
    || fail 'fixture must surface the zombie kernel for the orphaned follow-on test'
: > "$FOLLOWON_LOG"
adaptive_initramfs_repair() { printf 'initramfs\n' >> "$FOLLOWON_LOG"; }
adaptive_grub_stage() { printf 'grub\n' >> "$FOLLOWON_LOG"; }
adaptive_extlinux_repair() { printf 'extlinux\n' >> "$FOLLOWON_LOG"; }
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
status_line="$(repair_kernel_remove_orphaned_kernels)"
grep -q '^Repair change status kernels:remove-orphaned-kernels: changed$' <<<"$status_line" \
    || fail 'orphaned-kernel removal must report changed'
[[ "$(cat "$FOLLOWON_LOG")" == $'grub' ]] \
    || fail "orphaned-kernel removal must only refresh grub (no initramfs): $(tr '\n' ',' < "$FOLLOWON_LOG")"

# ---- reinstall drops the cached baseline and re-collects before regen -------
# repair_kernel_reinstall mutates the target (reinstall/upgrade), so it must
# drop the pre-install baseline and re-collect before adaptive_initramfs_repair,
# mirroring the removal sub-actions.  With the baseline still set,
# repair_kernel_versions installed would re-parse the stale pre-install
# inventory; the fresh scan (installed_kernel_versions) reflects the real
# on-disk vmlinuz set.
write_tuxedo_fixture
rm -f "$fake_root/boot/vmlinuz-7.1.8.2-tuxedo-amd64"
baseline_text="$(diagnostic_kernel_inventory || true)"
KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
safe_apt_install_packages() { :; }
INITRAMFS_KERNELS=""
adaptive_initramfs_repair() {
    INITRAMFS_KERNELS="$(repair_kernel_versions installed | paste -sd, -)"
}
adaptive_grub_stage() { :; }
adaptive_extlinux_repair() { :; }
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
repair_kernel_reinstall
[[ -z "$KERNEL_BASELINE_B64" ]] \
    || fail 'reinstall must drop the cached baseline after the mutation'
# The stale baseline still lists 7.1.8.2 (its vmlinuz is gone), but the fresh
# scan must only see kernels with a real /boot/vmlinuz-* image.
[[ "$INITRAMFS_KERNELS" == *7.1.9.1-tuxedo-amd64* ]] \
    || fail "reinstall must re-collect before the initramfs regen, got: $INITRAMFS_KERNELS"
grep -q '7.1.8.2-tuxedo-amd64' <<<"$INITRAMFS_KERNELS" \
    && fail 'reinstall must not re-parse the stale baseline (7.1.8.2 has no vmlinuz)'
KERNEL_BASELINE_B64=""

# ---- install-repo-latest re-collects so the NEW kernel is rebuilt -----------
# repair_kernel_install_repo_latest installs a kernel that was NOT in the
# pre-install baseline; it must drop the baseline and re-collect so the
# initramfs regen includes the newly-installed kernel (otherwise it is left
# without an initramfs and unbootable).
write_tuxedo_fixture
baseline_text="$(diagnostic_kernel_inventory || true)"
KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
apt_kernel_repo_latest() { printf '%s\n' '7.1.10.1-tuxedo-amd64'; }
safe_apt_install_packages() {
    local new=7.1.10.1-tuxedo-amd64
    mkdir -p "$fake_root/usr/lib/modules/$new" \
        "$fake_root/usr/src/linux-headers-$new" "$fake_root/usr/src/linux-headers-7.1.10.1-common"
    touch "$fake_root/boot/vmlinuz-$new" "$fake_root/boot/initrd.img-$new"
    write_list "linux-image-$new" "/boot/vmlinuz-$new"
    write_list "linux-modules-$new" "/usr/lib/modules/$new" "/usr/lib/modules/$new/kernel/drv.ko"
    write_list "linux-headers-$new" "/usr/src/linux-headers-$new" "/usr/src/linux-headers-$new/include/x.h"
    write_list "linux-headers-7.1.10.1-common-tuxedo" "/usr/src/linux-headers-7.1.10.1-common" "/usr/src/linux-headers-7.1.10.1-common/include/y.h"
    cat >> "$fake_root/var/lib/dpkg/status" <<'STATUS'

Package: linux-image-7.1.10.1-tuxedo-amd64
Version: 7.1.10.1
Status: install ok installed

Package: linux-modules-7.1.10.1-tuxedo-amd64
Version: 7.1.10.1
Status: install ok installed

Package: linux-headers-7.1.10.1-tuxedo-amd64
Version: 7.1.10.1
Depends: linux-headers-7.1.10.1-common-tuxedo (= 7.1.10.1-1)
Status: install ok installed

Package: linux-headers-7.1.10.1-common-tuxedo
Version: 7.1.10.1
Status: install ok installed
STATUS
}
INITRAMFS_KERNELS=""
adaptive_initramfs_repair() {
    INITRAMFS_KERNELS="$(repair_kernel_versions installed | paste -sd, -)"
}
adaptive_grub_stage() { :; }
adaptive_extlinux_repair() { :; }
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
repair_kernel_install_repo_latest
[[ -z "$KERNEL_BASELINE_B64" ]] \
    || fail 'install-repo-latest must drop the cached baseline after the install'
grep -q '7.1.10.1-tuxedo-amd64' <<<"$INITRAMFS_KERNELS" \
    || fail "install-repo-latest must include the NEW kernel in the initramfs regen, got: $INITRAMFS_KERNELS"
KERNEL_BASELINE_B64=""

# ---- orphaned build/support detection ---------------------------------------
# The 7.1.10.2 kernel is gone (no module tree, no image/modules package) while
# linux-kbuild-7.1.10.2 survived -> orphaned; linux-kbuild-7.1.13.1 belongs to
# the still-installed 7.1.13.1 kernel -> protected.
FAKE_RUNNING=7.1.13.1-tuxedo-amd64
write_kbuild_fixture
recollect_kernel_inventory
[[ -z "$KERNEL_RUNNING" ]] || fail "a repair target has no running kernel: $KERNEL_RUNNING"
[[ "$KERNEL_LATEST" == 7.1.13.1-tuxedo-amd64 ]] || fail "latest kernel: $KERNEL_LATEST"
grep -q '7.1.10.2' <<<"${KERNEL_ORPHANED_SUPPORT_VERSIONS[*]}" \
    || fail 'linux-kbuild-7.1.10.2 (kernel gone) must be detected as orphaned build support'
grep -q '7.1.13.1' <<<"${KERNEL_ORPHANED_SUPPORT_VERSIONS[*]}" \
    && fail 'linux-kbuild-7.1.13.1 (kernel present) must never be orphaned'
[[ "${#KERNEL_ORPHANED_SUPPORT_VERSIONS[@]}" -eq 1 ]] \
    || fail "orphaned support count must be exactly 1: ${KERNEL_ORPHANED_SUPPORT_VERSIONS[*]}"
grep -q 'linux-kbuild-7.1.10.2' <<<"${KERNEL_ORPHANED_SUPPORT_PKGS[*]}" \
    || fail 'the orphaned support package list must carry linux-kbuild-7.1.10.2'
# The support package owns its own files, so it is not confused with an
# orphaned kernel component (zombie) nor a partial kernel.
grep -q '7.1.10.2' <<<"${KERNEL_ORPHANED_KERNELS[*]}" \
    && fail 'a kbuild package must never be reported as an orphaned kernel component'
output="$(diagnostic_kernel || true)"
grep -q '^Kernel orphaned build support: 7.1.10.2 pkg=linux-kbuild-7.1.10.2$' <<<"$output" \
    || fail 'the orphaned build-support evidence line must name the version and package'
if ! reason="$(kernels_unavailable_reason)"; then
    fail "kernels should be available with an orphaned build-support package; got $reason"
fi

# ---- orphaned build/support removal (simulation-first, guarded) --------------
write_kbuild_fixture
recollect_kernel_inventory
: > "$sandbox/apply.log"
: > "$sandbox/rollback.log"
run_selected_chroot() {
    printf '%s\n' \
        'Reading package lists...' \
        'Remv linux-kbuild-7.1.10.2 [7.1.10.2]' \
        '0 upgraded, 0 newly installed, 1 to remove and 0 not upgraded.'
    return 0
}
run_chroot_try_display() {
    local label="$1"; shift
    if [[ "$label" == *reinstall-protected-kernels* ]]; then
        printf 'reinstall\n' >> "$sandbox/rollback.log"
        printf '%s\n' "$@" >> "$sandbox/rollback.log"
        CHROOT_TRY_RC=0
        return 0
    fi
    CHROOT_TRY_RC=0
    CHROOT_TRY_OUTPUT=''
    printf '%s\n' "$@" >> "$sandbox/apply.log"
    return 0
}
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
status_line="$(repair_kernel_remove_orphaned_support)"
grep -q '^Repair change status kernels:remove-orphaned-support: changed$' <<<"$status_line" \
    || fail 'orphaned build-support removal must report changed'
grep -q 'linux-kbuild-7.1.10.2' "$sandbox/apply.log" \
    || fail 'the orphaned kbuild package was not in the removal list'
grep -q 'linux-kbuild-7.1.13.1' "$sandbox/apply.log" \
    && fail 'the protected kbuild package must never be removed'
[[ ! -s "$sandbox/rollback.log" ]] || fail 'no rollback must run on a clean orphaned build-support removal'

# The exact-membership validator refuses the protected kbuild and any unrelated
# package, and accepts only the orphaned package.
apt_orphaned_headers_removal_is_safe 'Remv linux-kbuild-7.1.13.1 [7.1.13.1]' 'linux-kbuild-7.1.10.2' \
    && fail 'the validator must refuse the protected kbuild package'
apt_orphaned_headers_removal_is_safe 'Remv systemd [255]' 'linux-kbuild-7.1.10.2' \
    && fail 'the validator must refuse protected essentials'
apt_orphaned_headers_removal_is_safe 'Remv unrelated-package [1.0]' 'linux-kbuild-7.1.10.2' \
    && fail 'the validator must refuse any package outside the orphaned support set'
apt_orphaned_headers_removal_is_safe 'Remv linux-kbuild-7.1.10.2 [7.1.10.2]' 'linux-kbuild-7.1.10.2' \
    || fail 'the validator must accept the exact orphaned support package'

# ---- orphaned build/support removal failure rolls back / fails closed --------
write_kbuild_fixture
recollect_kernel_inventory
run_selected_chroot() { return 0; }
run_chroot_try_display() {
    local label="$1"; shift
    if [[ "$label" == *reinstall-protected-kernels* ]]; then
        CHROOT_TRY_RC=0
        return 0
    fi
    CHROOT_TRY_RC=42
    CHROOT_TRY_OUTPUT=''
    return 0
}
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
set +e
refusal_out="$(repair_kernel_remove_orphaned_support 2>&1)"
refusal_rc=$?
set -e
[[ "$refusal_rc" -ne 0 ]] || fail 'a failed orphaned build-support removal must fail the stage'
grep -q 'Orphaned kernel build-support removal failed with exit code 42' <<<"$refusal_out" \
    || fail 'the orphaned build-support failure must name the exit code'

FAKE_RUNNING=7.1.9.1-tuxedo-amd64

# ---- repair action with a baseline never re-collects ------------------------
# With a cached baseline supplied, a repair sub-action must parse it (not call
# kernel_inventory_collect); the fresh running-kernel re-check runs instead.
write_tuxedo_fixture
FAKE_RUNNING=7.1.9.1-tuxedo-amd64
recollect_kernel_inventory
baseline_text="$(diagnostic_kernel_inventory || true)"
KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
COLLECT_CALLS=0
kernel_inventory_collect() { COLLECT_CALLS=$((COLLECT_CALLS + 1)); }
# The action is a no-op (nothing incomplete), but it must still re-verify the
# running kernel fresh via the baseline without re-collecting.
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
set +e
status_line="$(repair_kernel_reinstall 2>&1)"
set -e
[[ "$COLLECT_CALLS" -eq 0 ]] \
    || fail 'a baseline-driven repair action must not re-run kernel_inventory_collect'
grep -q '^Repair change status kernels:reinstall: unchanged|reason:no-partial-kernels$' <<<"$status_line" \
    || fail 'the baseline-driven reinstall action must report unchanged via the cached baseline'
KERNEL_BASELINE_B64=""

# ---- interactive menu never re-collects before a mutation -------------------
# The first display and any re-display after an invalid answer re-parse the
# cached baseline (no fresh collect); only a dispatched sub-action clears the
# baseline so the FOLLOWING display re-collects fresh.
write_tuxedo_fixture
FAKE_RUNNING=7.1.9.1-tuxedo-amd64
recollect_kernel_inventory
baseline_text="$(diagnostic_kernel_inventory || true)"
KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
COLLECT_CALLS=0
kernel_inventory_collect() { COLLECT_CALLS=$((COLLECT_CALLS + 1)); }
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
BOOT_BITCH_SESSION_PROTOCOL=1
BOOT_BITCH_SESSION_REQUEST=7
NOCOLLECT_PROMPT_FILE="$sandbox/nocollect-prompt.txt"
NOCOLLECT_PROMPT_COUNT_FILE="$sandbox/nocollect-prompt-count.txt"
: > "$NOCOLLECT_PROMPT_FILE"
printf '0' > "$NOCOLLECT_PROMPT_COUNT_FILE"
NOCOLLECT_ANSWERS=("99" "0")
helper_menu_prompt() {
    local n=0
    n="$(cat "$NOCOLLECT_PROMPT_COUNT_FILE" 2>/dev/null || true)"
    n=$((n + 1))
    printf '%s' "$n" > "$NOCOLLECT_PROMPT_COUNT_FILE"
    printf '%s\n' "$1" >> "$NOCOLLECT_PROMPT_FILE"
    if (( n <= ${#NOCOLLECT_ANSWERS[@]} )); then
        HELPER_MENU_ANSWER="${NOCOLLECT_ANSWERS[$((n - 1))]}"
    else
        HELPER_MENU_ANSWER="0"
    fi
    return 0
}
kernel_interactive_menu >"$sandbox/nocollect-status.txt" 2>&1 || true
[[ "$COLLECT_CALLS" -eq 0 ]] \
    || fail 'the menu must not re-collect before a mutation (invalid answer + abort)'
[[ "$(cat "$NOCOLLECT_PROMPT_COUNT_FILE")" -eq 2 ]] \
    || fail 'the menu must re-prompt once after an invalid answer, then abort'
grep -q '^Repair change status kernels: unchanged|reason:kernels-aborted$' "$sandbox/nocollect-status.txt" \
    || fail 'an aborted kernel menu must run no action and report kernels-aborted (unchanged)'
BOOT_BITCH_SESSION_PROTOCOL=0
KERNEL_BASELINE_B64=""

# ---- apk kernel inventory: healthy Alpine -> no false orphans/missing --------
# On apk, ownership is mapped read-only through `apk info --who-owns` (never the
# dpkg path map), so a healthy Alpine kernel (linux-lts owning vmlinuz-lts + its
# module tree, linux-lts-dev installed) must never be flagged orphaned or
# missing headers.
# Re-source the helper to restore the real kernel_inventory_collect/diagnostic_kernel
# definitions (the menu test above replaced collect with a call counter).  The
# re-source resets the helper's own top-level globals, so re-establish the
# harness environment (TARGET_ROOT/session state) before any collect.
source <(sed '/^main "$@"/d' "$HELPER")
trap cleanup_sandbox EXIT
TARGET_ROOT="$fake_root"
RUNNING_HOST_MODE=0
SESSION_DIR="$sandbox/session"
SESSION_LOG="$sandbox/session.log"
mkdir -p "$SESSION_DIR"
: > "$SESSION_LOG"
running_kernel_version() { printf '%s\n' "${FAKE_RUNNING-6.18.55-0-lts}"; }
profile_target_backends() {
    TARGET_DISTRO_FAMILY=alpine
    TARGET_PACKAGE_MANAGERS=(apk)
    TARGET_PACKAGE_MANAGER=apk
    TARGET_SERVICE_MANAGERS=(openrc)
    TARGET_SERVICE_MANAGER=openrc
    TARGET_DISPLAY_BACKEND=openrc
    TARGET_INITRAMFS_BACKENDS=(mkinitfs)
    TARGET_INITRAMFS_BACKEND=mkinitfs
    TARGET_LOGGING_BACKEND=syslog
    TARGET_BOOTLOADER_BACKEND=syslinux/extlinux
    TARGET_ESP_MOUNT=unresolved
    TARGET_KERNEL_LAYOUT='flavor vmlinuz-lts/virt kernels'
    TARGET_REPAIR_BACKEND='Alpine/apk'
}
FAKE_RUNNING=6.18.55-0-lts
DPKG_PATH_OWNER_INDEX=""
rm -rf "$fake_root/lib/modules" "$fake_root/usr/lib/modules" "$fake_root/boot" "$fake_root/lib/apk" "$fake_root/etc/apk" "$fake_root/sbin"
mkdir -p "$fake_root/lib/modules/6.18.55-0-lts" "$fake_root/boot" "$fake_root/lib/apk/db" "$fake_root/etc/apk" "$fake_root/sbin"
printf '%s\n' '-lts' > "$fake_root/lib/modules/6.18.55-0-lts/kernel-suffix"
touch "$fake_root/boot/vmlinuz-lts" "$fake_root/boot/initramfs-lts"
# apk backend prerequisites (so package_backend_unavailable_reason kernel-cleanup
# apk reports runnable for the dispatch test below).
printf 'https://dl-cdn.alpinelinux.org/alpine/v3.20/main\n' > "$fake_root/etc/apk/repositories"
: > "$fake_root/lib/apk/db/installed"
: > "$fake_root/etc/apk/world"
touch "$fake_root/sbin/apk"
chmod +x "$fake_root/sbin/apk"

# Emulate the read-only `apk info --who-owns` ownership query inside the chroot.
run_selected_chroot() {
    local arg path
    for arg in "$@"; do
        [[ "$arg" == /* ]] || continue
        path="$arg"
        case "$path" in
            /lib/modules/*|/usr/lib/modules/*|/boot/vmlinuz-*)
                printf '%s is owned by linux-lts-6.18.55-r0\n' "$path"
                ;;
        esac
    done
    return 0
}
# Emulate the read-only apk installed-database probe: linux-lts and linux-lts-dev
# are installed, nothing else is.
target_apk_package_installed() {
    case "$1" in
        linux-lts|linux-lts-dev) return 0 ;;
        *) return 1 ;;
    esac
}

recollect_kernel_inventory
[[ "${#KERNEL_INVENTORY_VERSIONS[@]}" -eq 1 ]] \
    || fail "apk inventory must map one kernel: ${KERNEL_INVENTORY_VERSIONS[*]}"
[[ "${KERNEL_INVENTORY_PKGS[0]}" == linux-lts ]] \
    || fail "apk ownership must map the kernel to linux-lts: ${KERNEL_INVENTORY_PKGS[0]}"
[[ "${#KERNEL_ORPHANED_KERNELS[@]}" -eq 0 ]] \
    || fail "apk must not flag a healthy kernel as orphaned: ${KERNEL_ORPHANED_KERNELS[*]}"
[[ "${#KERNEL_MISSING_HEADERS[@]}" -eq 0 ]] \
    || fail "apk with linux-lts-dev installed must report no missing headers: ${KERNEL_MISSING_HEADERS[*]}"
[[ "${#KERNEL_PARTIAL[@]}" -eq 0 ]] \
    || fail "apk must not report a healthy kernel as partial: ${KERNEL_PARTIAL[*]}"

# The diagnostic evidence reflects the apk inventory correctly.
output="$(diagnostic_kernel || true)"
grep -q '^Kernel inventory: total=1 protected=1 removable=0 backend=apk$' <<<"$output" \
    || fail 'apk kernel inventory summary wrong'
grep -q '^Kernel installed: 6.18.55-0-lts .* pkgs=linux-lts .*$' <<<"$output" \
    || fail 'apk installed evidence line must carry the linux-lts package'

# ---- apk kernel inventory: linux-lts-dev absent -> missing headers -----------
target_apk_package_installed() {
    case "$1" in
        linux-lts) return 0 ;;
        *) return 1 ;;
    esac
}
recollect_kernel_inventory
[[ "${KERNEL_MISSING_HEADERS[*]}" == 6.18.55-0-lts ]] \
    || fail "apk missing headers must name the protected kernel exactly once: ${KERNEL_MISSING_HEADERS[*]}"
[[ "${#KERNEL_ORPHANED_KERNELS[@]}" -eq 0 ]] \
    || fail "apk must not flag the headers-less kernel as orphaned: ${KERNEL_ORPHANED_KERNELS[*]}"

# ---- apk backend wiring: package_stage_backends returns apk ----------------
backends="$(package_stage_backends kernel-cleanup)"
grep -qx 'apk' <<<"$backends" \
    || fail "package_stage_backends kernel-cleanup must return apk: $backends"

# ---- apk kernel-removal validator: superseded accepted, protected/non-kernel refused
# Set up a two-kernel inventory: 6.18.55-0-lts (superseded) + 6.18.56-0-virt
# (running == latest).  The validator must accept a Purging row for the
# superseded flavor package and refuse a protected flavor or any non-kernel
# package or unrequested kernel.
KERNEL_INVENTORY_VERSIONS=(6.18.55-0-lts 6.18.56-0-virt)
KERNEL_INVENTORY_PKGS=(linux-lts linux-virt)
KERNEL_INVENTORY_SIZES=(0 0)
KERNEL_RUNNING=6.18.56-0-virt
KERNEL_LATEST=6.18.56-0-virt
KERNEL_REMOVABLE=(6.18.55-0-lts)
KERNEL_REMOVABLE_PKGS=(linux-lts)
KERNEL_LATEST_PKGS=(linux-virt)
KERNEL_STALE=()
KERNEL_STALE_PKGS=()
KERNEL_REMOVE_MODE=oldest

alpine_apk_kernel_removal_is_safe '(1/1) Purging linux-lts (6.18.55-r0)' 0 linux-lts \
    || fail 'the apk validator must accept a superseded kernel flavor removal'
alpine_apk_kernel_removal_is_safe '(1/1) Purging linux-virt (6.18.56-r0)' 0 linux-lts \
    && fail 'the apk validator must refuse an unrequested kernel flavor'
alpine_apk_kernel_removal_is_safe '(1/1) Purging musl (1.2.5-r0)' 0 linux-lts \
    && fail 'the apk validator must refuse a non-kernel package'
alpine_apk_kernel_removal_is_safe '(1/1) Purging linux-virt (6.18.56-r0)' 0 linux-virt \
    && fail 'the apk validator must refuse a protected kernel flavor'
alpine_apk_kernel_removal_is_safe '(1/2) Purging linux-lts (6.18.55-r0)
(2/2) Purging linux-lts-dev (6.18.55-r0)' 0 linux-lts \
    && fail 'the apk validator must refuse a dependency cascade (linux-lts-dev)'
alpine_apk_kernel_removal_is_safe '(1/1) Purging linux-lts (6.18.55-r0)' 1 linux-lts \
    && fail 'the apk validator must fail closed on a non-zero simulation exit code'
KERNEL_REMOVE_MODE=""

# ---- apk kernel-cleanup stage: simulation-first, guarded apply -----------------
# The stage simulates `apk del` before applying it and asserts the protected set
# survived; the simulated Purging row runs through the real validator.
apk_sim_log="$sandbox/apk-sim.log"
apk_apply_log="$sandbox/apk-apply.log"
: > "$apk_sim_log"
: > "$apk_apply_log"
KERNEL_REMOVE_MODE=oldest
KERNEL_STAGE_STATUS_KEY=kernels
KERNEL_CLEANUP_APPLIED=false
alpine_apk_preflight() { :; }
alpine_apk_fingerprint() { printf 'stub-fingerprint\n'; }
alpine_apk_transaction_try() {
    printf 'simulate:%s\n' "$*" >> "$apk_sim_log"
    APK_SIM_OUTPUT='(1/1) Purging linux-lts (6.18.55-r0)'
    APK_SIM_RC=0
    return 0
}
alpine_apk_transaction_reported_no_changes() { return 1; }
run_chroot_try_display() {
    local label="$1"; shift
    printf 'apply:%s\n' "$*" >> "$apk_apply_log"
    CHROOT_TRY_RC=0
    CHROOT_TRY_OUTPUT=''
    return 0
}
target_apk_package_installed() { return 0; }
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
# Run in the current shell (not a command substitution) so KERNEL_CLEANUP_APPLIED
# propagates back for the applied assertion below.
apk_kernel_cleanup_stage > "$sandbox/apk-stage-status.txt"
status_line="$(cat "$sandbox/apk-stage-status.txt")"
grep -q '^Repair change status kernels: changed$' <<<"$status_line" \
    || fail "apk kernel-cleanup stage must report changed: $status_line"
grep -q 'simulate:.*del linux-lts .*--simulate' "$apk_sim_log" \
    || fail "apk kernel-cleanup stage must simulate apk del first: $(tr '\n' ',' < "$apk_sim_log")"
grep -q 'apply:apk del linux-lts' "$apk_apply_log" \
    || fail "apk kernel-cleanup stage must apply the simulated apk del: $(tr '\n' ',' < "$apk_apply_log")"
[[ "$KERNEL_CLEANUP_APPLIED" == true ]] \
    || fail 'apk kernel-cleanup stage must mark the removal applied'
KERNEL_REMOVE_MODE=""

# ---- apk kernel_cleanup_stage dispatch ---------------------------------------
# kernel_cleanup_stage dispatches to apk_kernel_cleanup_stage when apk is the
# runnable backend (stubbed marker proves the dispatch case is reached).  Runs
# last because it replaces apk_kernel_cleanup_stage with a marker stub.
APK_STAGE_DISPATCHED=0
apk_kernel_cleanup_stage() { APK_STAGE_DISPATCHED=1; }
KERNEL_REMOVE_MODE=oldest
KERNEL_STAGE_STATUS_KEY=kernels
kernel_cleanup_stage
[[ "$APK_STAGE_DISPATCHED" -eq 1 ]] \
    || fail 'kernel_cleanup_stage did not dispatch to apk_kernel_cleanup_stage'
KERNEL_REMOVE_MODE=""

# ---- apk partial-kernel reinstall completes the missing image package --------
# A partial kernel whose only owning package is the linux-<flavor>-dev headers
# package (version skew: the dev package is newer than the image) must be
# completed by installing the missing IMAGE package linux-<flavor>, never by
# reinstalling the already-installed headers (a no-op that looped the menu).
apk_reinstall_log="$sandbox/apk-reinstall.log"
: > "$apk_reinstall_log"
guarded_apk_install_packages() {
    printf 'install:%s\n' "$*" >> "$apk_reinstall_log"
    return 0
}
guarded_apk_upgrade_packages() {
    printf 'upgrade:%s\n' "$*" >> "$apk_reinstall_log"
    return 0
}
# The missing image package is NOT installed: a plain guarded install completes it.
target_apk_package_installed() { return 1; }
KERNEL_INVENTORY_VERSIONS=(6.18.55-0-lts)
KERNEL_INVENTORY_PKGS=(linux-lts-dev)
KERNEL_PARTIAL=(6.18.55-0-lts)
apk_repair_kernel_reinstall \
    || fail 'apk reinstall of a headers-only partial kernel must install the missing image package'
grep -q '^install:linux-lts$' "$apk_reinstall_log" \
    || fail "apk reinstall must install linux-lts, got: $(tr '\n' ',' < "$apk_reinstall_log")"
grep -q 'linux-lts-dev' "$apk_reinstall_log" \
    && fail 'apk reinstall must never reinstall the linux-lts-dev headers package'

# The image package is already installed (version skew: linux-lts older than the
# -dev headers that own the newer module tree): a plain `apk add` would be a
# no-op, so completing the partial kernel must UPGRADE the image package.
: > "$apk_reinstall_log"
target_apk_package_installed() {
    case "$1" in linux-lts) return 0 ;; *) return 1 ;; esac
}
KERNEL_INVENTORY_PKGS=(linux-lts)
apk_repair_kernel_reinstall \
    || fail 'apk reinstall of an image-owning partial kernel must upgrade the installed image package'
grep -q '^upgrade:linux-lts$' "$apk_reinstall_log" \
    || fail "apk reinstall must UPGRADE the installed linux-lts (apk add -u), got: $(tr '\n' ',' < "$apk_reinstall_log")"
grep -q '^install:linux-lts$' "$apk_reinstall_log" \
    && fail 'apk reinstall must not plain-add an already-installed image package'

# The version-skewed form: the owning package is the -dev headers, and the image
# package it resolves to is already installed at an older version.  It must go
# through the UPGRADE path, never the plain no-op add.
: > "$apk_reinstall_log"
KERNEL_INVENTORY_PKGS=(linux-lts-dev)
apk_repair_kernel_reinstall \
    || fail 'apk reinstall of a version-skewed partial kernel must upgrade the image package'
grep -q '^upgrade:linux-lts$' "$apk_reinstall_log" \
    || fail "version-skewed apk reinstall must upgrade linux-lts, got: $(tr '\n' ',' < "$apk_reinstall_log")"
grep -q 'linux-lts-dev' "$apk_reinstall_log" \
    && fail 'version-skewed apk reinstall must never reinstall the linux-lts-dev headers package'


# ---- pacman kernel inventory: healthy Arch -> correct ownership, no orphans --
# On pacman, ownership is mapped read-only through `pacman -Qo` (never the dpkg
# path map), so a healthy Arch kernel (linux owning vmlinuz-linux + its module
# tree, linux-lts owning the lts flavor) must map its packages and never be
# flagged orphaned or missing headers.
source <(sed '/^main "$@"/d' "$HELPER")
trap cleanup_sandbox EXIT
TARGET_ROOT="$fake_root"
RUNNING_HOST_MODE=0
SESSION_DIR="$sandbox/session"
SESSION_LOG="$sandbox/session.log"
mkdir -p "$SESSION_DIR"
: > "$SESSION_LOG"
running_kernel_version() { printf '%s\n' "${FAKE_RUNNING-6.1.2-lts-1}"; }
profile_target_backends() {
    TARGET_DISTRO_FAMILY=arch
    TARGET_PACKAGE_MANAGERS=(pacman)
    TARGET_PACKAGE_MANAGER=pacman
    TARGET_SERVICE_MANAGERS=(systemd)
    TARGET_SERVICE_MANAGER=systemd
    TARGET_DISPLAY_BACKEND=systemd
    TARGET_INITRAMFS_BACKENDS=(mkinitcpio)
    TARGET_INITRAMFS_BACKEND=mkinitcpio
    TARGET_LOGGING_BACKEND=journald
    TARGET_BOOTLOADER_BACKEND=grub
    TARGET_ESP_MOUNT=unresolved
    TARGET_KERNEL_LAYOUT='named vmlinuz-linux kernels'
    TARGET_REPAIR_BACKEND='Arch/pacman'
}
FAKE_RUNNING=6.1.2-lts-1
DPKG_PATH_OWNER_INDEX=""
reset_fixture
rm -rf "$fake_root/lib/apk" "$fake_root/etc/apk" "$fake_root/sbin" \
       "$fake_root/var/lib/pacman" "$fake_root/etc/pacman.conf"
rm -f "$fake_root/usr/bin/rpm" "$fake_root/usr/bin/dnf5" "$fake_root/usr/bin/pacman"
mkdir -p "$fake_root/usr/lib/modules/6.1.1-arch1-1" "$fake_root/usr/lib/modules/6.1.2-lts-1" \
         "$fake_root/boot" "$fake_root/var/lib/pacman"
touch "$fake_root/boot/vmlinuz-linux" "$fake_root/boot/initramfs-linux.img" "$fake_root/boot/vmlinuz-lts" \
      "$fake_root/boot/initramfs-linux.img" "$fake_root/boot/initramfs-lts.img"
# pacman backend prerequisites (so package_backend_unavailable_reason
# kernel-cleanup pacman reports runnable for the dispatch test below).
touch "$fake_root/usr/bin/pacman"
chmod +x "$fake_root/usr/bin/pacman"
printf '[options]\n' > "$fake_root/etc/pacman.conf"

# Emulate the read-only `pacman -Qo` ownership query inside the chroot: the
# linux and linux-lts module trees map to their owning packages.  The bare
# `pacman -Q` also names the installed unversioned kernel metas (the F2
# per-backend metapackage set).
run_selected_chroot() {
    local arg path doing_qo=false doing_q=false
    for arg in "$@"; do
        [[ "$arg" == -Qo ]] && doing_qo=true
        [[ "$arg" == -Q ]] && doing_q=true
    done
    if [[ "$doing_qo" == true ]]; then
        for arg in "$@"; do
            [[ "$arg" == /* ]] || continue
            path="$arg"
            case "$path" in
                */6.1.1-arch1-1*)
                    printf '%s is owned by linux 6.1.1.arch1-1\n' "$path"
                    ;;
                */6.1.2-lts-1*)
                    printf '%s is owned by linux-lts 6.1.2.lts-1\n' "$path"
                    ;;
            esac
        done
        return 0
    fi
    if [[ "$doing_q" == true ]]; then
        printf '%s\n' \
            'linux 6.1.1.arch1-1' \
            'linux-lts 6.1.2.lts-1' \
            'linux-headers 6.1.1.arch1-1' \
            'linux-lts-headers 6.1.2.lts-1'
        return 0
    fi
    return 0
}

recollect_kernel_inventory
[[ "${#KERNEL_INVENTORY_VERSIONS[@]}" -eq 2 ]] \
    || fail "pacman inventory must map two kernels: ${KERNEL_INVENTORY_VERSIONS[*]}"
[[ "${KERNEL_INVENTORY_PKGS[0]}" == linux ]] \
    || fail "pacman ownership must map the older kernel to linux: ${KERNEL_INVENTORY_PKGS[0]}"
[[ "${KERNEL_INVENTORY_PKGS[1]}" == linux-lts ]] \
    || fail "pacman ownership must map the newer kernel to linux-lts: ${KERNEL_INVENTORY_PKGS[1]}"
[[ "${#KERNEL_ORPHANED_KERNELS[@]}" -eq 0 ]] \
    || fail "pacman must not flag a healthy kernel as orphaned: ${KERNEL_ORPHANED_KERNELS[*]}"
[[ "${#KERNEL_MISSING_HEADERS[@]}" -eq 0 ]] \
    || fail "pacman must never flag missing headers: ${KERNEL_MISSING_HEADERS[*]}"
[[ "${#KERNEL_PARTIAL[@]}" -eq 0 ]] \
    || fail "pacman must not report a healthy kernel as partial: ${KERNEL_PARTIAL[*]}"
# F2: pacman maps the unversioned kernel metas (image + -headers), never the
# managed-default set (Arch has no managed metapackages).
[[ "${#KERNEL_METAPACKAGES[@]}" -eq 4 ]] \
    || fail "pacman must map the unversioned kernel metas (4), got ${#KERNEL_METAPACKAGES[@]}: ${KERNEL_METAPACKAGES[*]}"
kernel_in_list 'linux' "${KERNEL_METAPACKAGES[@]}" || fail 'linux must be a pacman meta'
kernel_in_list 'linux-lts' "${KERNEL_METAPACKAGES[@]}" || fail 'linux-lts must be a pacman meta'
kernel_in_list 'linux-headers' "${KERNEL_METAPACKAGES[@]}" || fail 'linux-headers must be a pacman meta'
kernel_in_list 'linux-lts-headers' "${KERNEL_METAPACKAGES[@]}" || fail 'linux-lts-headers must be a pacman meta'
[[ "${#KERNEL_MANAGED[@]}" -eq 0 ]] \
    || fail "pacman must keep the managed set empty: ${KERNEL_MANAGED[*]}"

# ---- pacman backend wiring: package_stage_backends returns pacman -----------
backends="$(package_stage_backends kernel-cleanup)"
grep -qx 'pacman' <<<"$backends" \
    || fail "package_stage_backends kernel-cleanup must return pacman: $backends"

# ---- pacman kernel-removal validator: superseded accepted, others refused ---
KERNEL_INVENTORY_VERSIONS=(6.1.1-arch1-1 6.1.2-lts-1)
KERNEL_INVENTORY_PKGS=(linux linux-lts)
KERNEL_INVENTORY_SIZES=(0 0)
KERNEL_RUNNING=6.1.2-lts-1
KERNEL_LATEST=6.1.2-lts-1
KERNEL_REMOVABLE=(6.1.1-arch1-1)
KERNEL_REMOVABLE_PKGS=(linux)
KERNEL_LATEST_PKGS=(linux-lts)
KERNEL_STALE=()
KERNEL_STALE_PKGS=()
KERNEL_REMOVE_MODE=oldest

pacman_kernel_removal_is_safe 'Packages (1) linux-6.1.1.arch1-1' 0 linux \
    || fail 'the pacman validator must accept a superseded kernel removal'
pacman_kernel_removal_is_safe 'Packages (1) linux-lts-6.1.2.lts-1' 0 linux \
    && fail 'the pacman validator must refuse an unrequested kernel package'
pacman_kernel_removal_is_safe 'Packages (1) musl-1.2.5-1' 0 linux \
    && fail 'the pacman validator must refuse a non-kernel package'
pacman_kernel_removal_is_safe 'Packages (1) linux-lts-6.1.2.lts-1' 0 linux-lts \
    && fail 'the pacman validator must refuse a protected kernel package'
pacman_kernel_removal_is_safe 'Packages (1) linux-6.1.1.arch1-1' 1 linux \
    && fail 'the pacman validator must fail closed on a non-zero simulation exit code'

# ---- pacman kernel-cleanup stage: simulation-first, guarded apply ------------
# The stage simulates `pacman -R --print` inside the sandbox before applying the
# real chroot `pacman --noconfirm -R`, then asserts the protected set survived;
# the simulated Packages row runs through the real validator.
pacman_sim_log="$sandbox/pacman-sim.log"
pacman_apply_log="$sandbox/pacman-apply.log"
: > "$pacman_sim_log"
: > "$pacman_apply_log"
KERNEL_REMOVE_MODE=oldest
KERNEL_STAGE_STATUS_KEY=kernels
KERNEL_CLEANUP_APPLIED=false
arch_pacman_prepare_sandbox() { :; }
arch_pacman_transaction_try() {
    local label="$1"; shift
    printf 'simulate:%s\n' "$*" >> "$pacman_sim_log"
    ARCH_PACMAN_TRY_OUTPUT='Packages (1) linux-6.1.1.arch1-1'
    ARCH_PACMAN_TRY_RC=0
    return 0
}
run_chroot_try_display() {
    local label="$1"; shift
    printf 'apply:%s\n' "$*" >> "$pacman_apply_log"
    CHROOT_TRY_RC=0
    CHROOT_TRY_OUTPUT=''
    return 0
}
pacman_kernel_protected_set_present() { return 0; }
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
# Run in the current shell (not a command substitution) so KERNEL_CLEANUP_APPLIED
# propagates back for the applied assertion below.
pacman_kernel_cleanup_stage > "$sandbox/pacman-stage-status.txt"
status_line="$(cat "$sandbox/pacman-stage-status.txt")"
grep -q '^Repair change status kernels: changed$' <<<"$status_line" \
    || fail "pacman kernel-cleanup stage must report changed: $status_line"
grep -q 'simulate:.*-R --print linux' "$pacman_sim_log" \
    || fail "pacman kernel-cleanup stage must simulate pacman -R --print first: $(tr '\n' ',' < "$pacman_sim_log")"
grep -q 'apply:pacman --noconfirm -R linux' "$pacman_apply_log" \
    || fail "pacman kernel-cleanup stage must apply the simulated pacman -R: $(tr '\n' ',' < "$pacman_apply_log")"
[[ "$KERNEL_CLEANUP_APPLIED" == true ]] \
    || fail 'pacman kernel-cleanup stage must mark the removal applied'
KERNEL_REMOVE_MODE=""

# ---- pacman kernel-cleanup no-op: empty removal set reports no-op -------------
# With only a single (protected) kernel installed there is nothing to remove; the
# stage must report no-removable-kernels, never changed.
KERNEL_INVENTORY_VERSIONS=(6.1.2-lts-1)
KERNEL_INVENTORY_PKGS=(linux-lts)
KERNEL_INVENTORY_SIZES=(0)
KERNEL_RUNNING=6.1.2-lts-1
KERNEL_LATEST=6.1.2-lts-1
KERNEL_REMOVABLE=()
KERNEL_REMOVABLE_PKGS=()
KERNEL_LATEST_PKGS=(linux-lts)
KERNEL_STALE=()
KERNEL_STALE_PKGS=()
KERNEL_REMOVE_MODE=oldest
KERNEL_STAGE_STATUS_KEY=kernels
KERNEL_CLEANUP_APPLIED=false
pacman_kernel_cleanup_stage > "$sandbox/pacman-noop.txt"
status_line="$(cat "$sandbox/pacman-noop.txt")"
grep -q '^Repair change status kernels: unchanged|reason:no-removable-kernels$' <<<"$status_line" \
    || fail "pacman kernel-cleanup stage must no-op on an empty removal set: $status_line"
[[ "$KERNEL_CLEANUP_APPLIED" == false ]] \
    || fail 'pacman kernel-cleanup stage must not mark an empty removal applied'
KERNEL_REMOVE_MODE=""

# ---- pacman kernel_cleanup_stage dispatch -------------------------------------
# kernel_cleanup_stage dispatches to pacman_kernel_cleanup_stage when pacman is
# the runnable backend (stubbed marker proves the dispatch case is reached).
# Runs last because it replaces pacman_kernel_cleanup_stage with a marker stub.
PACMAN_STAGE_DISPATCHED=0
pacman_kernel_cleanup_stage() { PACMAN_STAGE_DISPATCHED=1; }
KERNEL_REMOVE_MODE=oldest
KERNEL_STAGE_STATUS_KEY=kernels
kernel_cleanup_stage
[[ "$PACMAN_STAGE_DISPATCHED" -eq 1 ]] \
    || fail 'kernel_cleanup_stage did not dispatch to pacman_kernel_cleanup_stage'
KERNEL_REMOVE_MODE=""

# ---- pacman kernel zombie: half-removed detection ---------------------------
# pacman_kernel_is_half_removed marks a kernel half-removed only on positive
# evidence: its module tree is already gone (positive evidence a), or one of its
# grouped packages is no longer installed via `pacman -Q` (positive evidence b).
# A fully intact kernel (module tree present + every grouped package installed)
# is NOT half-removed (a complete removal failure), so the destructive sweep is
# skipped.
reset_fixture
mkdir -p "$fake_root/usr/lib/modules/6.1.1-arch1-1" \
         "$fake_root/usr/lib/modules/6.1.2-lts-1"
run_selected_chroot() {
    local -a cmd=("$@")
    if [[ "${cmd[*]}" == *" pacman -Q "* ]]; then
        local pkg="${cmd[${#cmd[@]}-1]}"
        [[ "$pkg" == linux-old ]] && return 1
        return 0
    fi
    return 0
}
pacman_kernel_is_half_removed 6.1.1-arch1-1 linux \
    && fail 'an intact pacman kernel (module tree + installed package) must not be half-removed'
pacman_kernel_is_half_removed 6.1.9-arch1-1 linux \
    || fail 'a pacman kernel whose module tree is gone must be half-removed'
pacman_kernel_is_half_removed 6.1.2-lts-1 linux-old \
    || fail 'a pacman kernel whose grouped package is not installed must be half-removed'

# ---- pacman kernel zombie: cleanup removes module tree + pkgbase boot files --
# pacman_kernel_zombie_cleanup removes the module tree and the pkgbase-named
# vmlinuz/initramfs images, and leaves a protected (different) kernel untouched.
reset_fixture
mkdir -p "$fake_root/usr/lib/modules/6.1.1-arch1-1" \
         "$fake_root/usr/lib/modules/6.1.2-lts-1" "$fake_root/boot"
printf '%s\n' 'linux' > "$fake_root/usr/lib/modules/6.1.1-arch1-1/pkgbase"
printf '%s\n' 'linux-lts' > "$fake_root/usr/lib/modules/6.1.2-lts-1/pkgbase"
touch "$fake_root/usr/lib/modules/6.1.1-arch1-1/kernel.ko" \
      "$fake_root/usr/lib/modules/6.1.2-lts-1/kernel.ko" \
      "$fake_root/boot/vmlinuz-linux" "$fake_root/boot/initramfs-linux.img" \
      "$fake_root/boot/initramfs-linux-fallback.img" \
      "$fake_root/boot/vmlinuz-linux-lts" "$fake_root/boot/initramfs-linux-lts.img" \
      "$fake_root/boot/initramfs-linux-lts-fallback.img"
pacman_kernel_zombie_cleanup 6.1.1-arch1-1
[[ ! -d "$fake_root/usr/lib/modules/6.1.1-arch1-1" ]] \
    || fail 'pacman zombie cleanup must remove the module tree'
[[ ! -f "$fake_root/boot/vmlinuz-linux" ]] \
    || fail 'pacman zombie cleanup must remove the pkgbase-named vmlinuz'
[[ ! -f "$fake_root/boot/initramfs-linux.img" ]] \
    || fail 'pacman zombie cleanup must remove the pkgbase-named initramfs'
[[ ! -f "$fake_root/boot/initramfs-linux-fallback.img" ]] \
    || fail 'pacman zombie cleanup must remove the pkgbase-named fallback initramfs'
# The protected kernel's module tree and pkgbase-named boot files are untouched.
[[ -d "$fake_root/usr/lib/modules/6.1.2-lts-1" ]] \
    || fail 'pacman zombie cleanup must not remove a protected kernel module tree'
[[ -f "$fake_root/boot/vmlinuz-linux-lts" ]] \
    || fail 'pacman zombie cleanup must not remove a protected kernel vmlinuz'
[[ -f "$fake_root/boot/initramfs-linux-lts.img" ]] \
    || fail 'pacman zombie cleanup must not remove a protected kernel initramfs'

# ---- pacman kernel zombie: no pkgbase file removes only the module tree -----
# Without a readable pkgbase file the cleanup must fail closed: it removes only
# the module tree and never guesses a flavour string that could delete a
# different kernel's vmlinuz.
reset_fixture
mkdir -p "$fake_root/usr/lib/modules/6.1.9-arch1-1" "$fake_root/boot"
touch "$fake_root/usr/lib/modules/6.1.9-arch1-1/kernel.ko" \
      "$fake_root/boot/vmlinuz-6.1.9-arch1-1"
pacman_kernel_zombie_cleanup 6.1.9-arch1-1
[[ ! -d "$fake_root/usr/lib/modules/6.1.9-arch1-1" ]] \
    || fail 'pacman zombie cleanup without a pkgbase file must still remove the module tree'
[[ -f "$fake_root/boot/vmlinuz-6.1.9-arch1-1" ]] \
    || fail 'pacman zombie cleanup without a pkgbase file must never remove a guessed boot image'

# ---- pacman partial kernel: package installed, module tree gone ------------
# A pacman kernel PACKAGE (linux) is still installed (`pacman -Q` lists it and
# `pacman -Ql` still owns a /usr/lib/modules/<dir> entry) but the module tree is
# absent on disk (interrupted `pacman -S` / manual delete).  The partial probe
# must flag the version in KERNEL_PARTIAL, record the owning package in
# KERNEL_PARTIAL_PKGS, and repair_kernel_reinstall must reinstall the OWNING
# package through guarded_pacman_install_packages and report changed.
reset_fixture
rm -rf "$fake_root/lib/apk" "$fake_root/etc/apk" "$fake_root/sbin" \
       "$fake_root/var/lib/pacman" "$fake_root/etc/pacman.conf"
rm -f "$fake_root/usr/bin/rpm" "$fake_root/usr/bin/dnf5" "$fake_root/usr/bin/pacman"
mkdir -p "$fake_root/var/lib/pacman" "$fake_root/boot"
touch "$fake_root/usr/bin/pacman"
chmod +x "$fake_root/usr/bin/pacman"
printf '[options]\n' > "$fake_root/etc/pacman.conf"
FAKE_RUNNING=""
profile_target_backends() {
    TARGET_DISTRO_FAMILY=arch
    TARGET_PACKAGE_MANAGERS=(pacman)
    TARGET_PACKAGE_MANAGER=pacman
    TARGET_SERVICE_MANAGERS=(systemd)
    TARGET_SERVICE_MANAGER=systemd
    TARGET_DISPLAY_BACKEND=systemd
    TARGET_INITRAMFS_BACKENDS=(mkinitcpio)
    TARGET_INITRAMFS_BACKEND=mkinitcpio
    TARGET_LOGGING_BACKEND=journald
    TARGET_BOOTLOADER_BACKEND=grub
    TARGET_ESP_MOUNT=unresolved
    TARGET_KERNEL_LAYOUT='named vmlinuz-linux kernels'
    TARGET_REPAIR_BACKEND='Arch/pacman'
}
# `pacman -Q` lists the linux package; `pacman -Ql linux` owns a module tree
# whose directory is NOT created on disk (the partial state).
run_selected_chroot() {
    local -a cmd=("$@")
    if [[ "${cmd[*]}" == *" -Ql "* ]]; then
        printf 'linux /usr/lib/modules/6.1.1-arch1-1/\n'
        printf 'linux /usr/lib/modules/6.1.1-arch1-1/kernel/\n'
        return 0
    fi
    if [[ "${cmd[*]}" == *" -Q"* ]]; then
        # `pacman -Q` (list) or `pacman -Q <pkg>` (installed check)
        printf 'linux 6.1.1.arch1-1\n'
        return 0
    fi
    return 0
}
recollect_kernel_inventory
grep -q '6.1.1-arch1-1' <<<"${KERNEL_PARTIAL[*]}" \
    || fail "pacman must flag an installed package whose module tree is missing as partial: ${KERNEL_PARTIAL[*]}"
grep -q 'linux' <<<"${KERNEL_PARTIAL_PKGS[*]}" \
    || fail "pacman partial must record the owning package: ${KERNEL_PARTIAL_PKGS[*]}"
PACMAN_REINSTALL_LOG="$sandbox/pacman-reinstall.log"
: > "$PACMAN_REINSTALL_LOG"
guarded_pacman_install_packages() {
    printf '%s\n' "$*" >> "$PACMAN_REINSTALL_LOG"
    return 0
}
adaptive_initramfs_repair() { :; }
adaptive_grub_stage() { :; }
adaptive_extlinux_repair() { :; }
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
status_line="$(repair_kernel_reinstall)"
grep -q '^Repair change status kernels:reinstall: changed$' <<<"$status_line" \
    || fail "pacman reinstall must report changed: $status_line"
grep -qx 'linux' "$PACMAN_REINSTALL_LOG" \
    || fail "pacman reinstall must reinstall the owning package linux, got: $(tr '\n' ',' < "$PACMAN_REINSTALL_LOG")"

# ---- pacman stale probe: unambiguous not-found vs missing sync DB ----------
# A non-running pacman kernel is classified stale ONLY when `pacman -Si <pkg>`
# unambiguously reports the package as not found; a missing/absent sync DB (any
# other error) must never classify stale (fail closed).  The owning package is
# resolved from the module-tree owner, never a version-string guess.
reset_fixture
rm -rf "$fake_root/lib/apk" "$fake_root/etc/apk" "$fake_root/sbin" \
       "$fake_root/var/lib/pacman" "$fake_root/etc/pacman.conf"
rm -f "$fake_root/usr/bin/rpm" "$fake_root/usr/bin/dnf5" "$fake_root/usr/bin/pacman"
mkdir -p "$fake_root/usr/lib/modules/6.1.1-arch1-1" "$fake_root/usr/lib/modules/6.1.2-lts-1" \
         "$fake_root/var/lib/pacman" "$fake_root/boot"
touch "$fake_root/usr/bin/pacman"
chmod +x "$fake_root/usr/bin/pacman"
printf '[options]\n' > "$fake_root/etc/pacman.conf"
FAKE_RUNNING=6.1.2-lts-1
profile_target_backends() {
    TARGET_DISTRO_FAMILY=arch
    TARGET_PACKAGE_MANAGERS=(pacman)
    TARGET_PACKAGE_MANAGER=pacman
    TARGET_SERVICE_MANAGERS=(systemd)
    TARGET_SERVICE_MANAGER=systemd
    TARGET_DISPLAY_BACKEND=systemd
    TARGET_INITRAMFS_BACKENDS=(mkinitcpio)
    TARGET_INITRAMFS_BACKEND=mkinitcpio
    TARGET_LOGGING_BACKEND=journald
    TARGET_BOOTLOADER_BACKEND=grub
    TARGET_ESP_MOUNT=unresolved
    TARGET_KERNEL_LAYOUT='named vmlinuz-linux kernels'
    TARGET_REPAIR_BACKEND='Arch/pacman'
}
# Sub-case 1: `pacman -Si linux` unambiguously reports not found -> stale.
run_selected_chroot() {
    local -a cmd=("$@")
    if [[ "${cmd[*]}" == *" -Qo "* ]]; then
        for a in "${cmd[@]}"; do
            [[ "$a" == /* ]] || continue
            case "$a" in
                */6.1.1-arch1-1*) printf '%s is owned by linux 6.1.1.arch1-1\n' "$a" ;;
                */6.1.2-lts-1*)   printf '%s is owned by linux-lts 6.1.2.lts-1\n' "$a" ;;
            esac
        done
        return 0
    fi
    if [[ "${cmd[*]}" == *" -Si "* ]]; then
        printf "error: package 'linux' was not found\n"
        return 1
    fi
    return 0
}
recollect_kernel_inventory
grep -q '6.1.1-arch1-1' <<<"${KERNEL_STALE[*]}" \
    || fail "pacman must classify a non-running kernel stale on an unambiguous not found: ${KERNEL_STALE[*]}"
grep -q 'linux' <<<"${KERNEL_STALE_PKGS[*]}" \
    || fail "pacman stale must record the owning package in the flat plan: ${KERNEL_STALE_PKGS[*]}"
# Sub-case 2: `pacman -Si linux` fails with no output (missing sync DB) -> never stale.
run_selected_chroot() {
    local -a cmd=("$@")
    if [[ "${cmd[*]}" == *" -Qo "* ]]; then
        for a in "${cmd[@]}"; do
            [[ "$a" == /* ]] || continue
            case "$a" in
                */6.1.1-arch1-1*) printf '%s is owned by linux 6.1.1.arch1-1\n' "$a" ;;
                */6.1.2-lts-1*)   printf '%s is owned by linux-lts 6.1.2.lts-1\n' "$a" ;;
            esac
        done
        return 0
    fi
    if [[ "${cmd[*]}" == *" -Si "* ]]; then
        return 1
    fi
    return 0
}
recollect_kernel_inventory
[[ "${#KERNEL_STALE[@]}" -eq 0 ]] \
    || fail "pacman must never classify stale on a missing sync DB: ${KERNEL_STALE[*]}"

# ---- pacman kernel_headers_installed: <pkg>-headers present/absent ---------
# kernel_headers_installed resolves the owning package via `pacman -Qo` of
# /usr/lib/modules/<v> and returns 0 when <pkg>-headers is installed (read-only
# `pacman -Q` succeeds) and 1 otherwise.
TARGET_PACKAGE_MANAGER=pacman
run_selected_chroot() {
    local -a cmd=("$@")
    if [[ "${cmd[*]}" == *" -Qo "* ]]; then
        printf '/usr/lib/modules/6.1.1-arch1-1 is owned by linux 6.1.1.arch1-1\n'
        return 0
    fi
    if [[ "${cmd[*]}" == *" -Q "* ]]; then
        [[ "${cmd[${#cmd[@]}-1]}" == linux-headers ]] && return 0
        return 1
    fi
    return 0
}
kernel_headers_installed 6.1.1-arch1-1 \
    || fail 'pacman kernel_headers_installed must return 0 when linux-headers is installed'
run_selected_chroot() {
    local -a cmd=("$@")
    if [[ "${cmd[*]}" == *" -Qo "* ]]; then
        printf '/usr/lib/modules/6.1.1-arch1-1 is owned by linux 6.1.1.arch1-1\n'
        return 0
    fi
    if [[ "${cmd[*]}" == *" -Q "* ]]; then
        return 1
    fi
    return 0
}
kernel_headers_installed 6.1.1-arch1-1 \
    && fail 'pacman kernel_headers_installed must return 1 when linux-headers is absent'

# ---- pacman kernel repo-latest: read-only pacman -Si, no sandbox/-Sy -------
# pacman_kernel_repo_latest is invoked via $(pacman_kernel_repo_latest) and must
# be READ-ONLY: it resolves the linux/linux-lts package version from the
# target's already-present sync DB (`pacman -Si`, never a `-Sy` refresh) and maps
# it to the module-tree string.  A sandbox prep or a -Sy transaction writes into
# $TARGET_ROOT/tmp and fails on a read-only diagnostic mount, so neither may be
# called; stdout stays exactly the mapped version (never a `msg:` leak).
reset_fixture
TARGET_PACKAGE_MANAGER=pacman
SESSION_DIR="$sandbox/session"
SESSION_LOG="$sandbox/session.log"
mkdir -p "$SESSION_DIR"
: > "$SESSION_LOG"
PACMAN_SANDBOX_CALLED=0
arch_pacman_prepare_sandbox() { PACMAN_SANDBOX_CALLED=1; }
arch_pacman_transaction_try() { PACMAN_SANDBOX_CALLED=1; }
run_selected_chroot() {
    local last="${!#}"
    [[ "$last" == linux ]] && printf 'Version         : 7.2.9.arch1-1\n'
    return 0
}
captured="$(pacman_kernel_repo_latest)"
[[ "$captured" == "7.2.9-arch1-1" ]] \
    || fail "pacman_kernel_repo_latest stdout must be only the mapped version, got: $captured"
[[ "$PACMAN_SANDBOX_CALLED" -eq 0 ]] \
    || fail 'pacman_kernel_repo_latest must not prepare a sandbox or run -Sy'
! grep -q 'msg:' <<<"$captured" \
    || fail "pacman_kernel_repo_latest stdout must not leak msg_log output: $captured"
# Fail closed: no Version: line (sync DB absent) yields empty, never a guess.
run_selected_chroot() { return 1; }
captured="$(pacman_kernel_repo_latest || true)"
[[ -z "$captured" ]] \
    || fail "pacman_kernel_repo_latest must fail closed on a missing sync DB: $captured"

# ---- pacman host: refuse remove-newest when the running kernel is stale -----
# On Arch a `pacman -Syu` upgrade removes the old kernel's files, so the
# still-running kernel has no module tree and is absent from
# KERNEL_INVENTORY_VERSIONS; the newest is then the only inventory kernel.
# Removing it would leave zero bootable kernels, so kernel_newest_is_removable
# must fail closed (the running kernel is not a valid fallback).  On apt/dpkg,
# rpm and apk the running kernel is always in the inventory, so the new
# condition is a no-op there.
RUNNING_HOST_MODE=1
KERNEL_RUNNING=7.2.8-arch1-2          # stale: upgraded, not rebooted (no module tree)
KERNEL_LATEST=7.2.9-arch1-1
KERNEL_INVENTORY_VERSIONS=(7.2.9-arch1-1)   # newest is the ONLY inventory kernel
kernel_newest_is_removable \
    && fail 'pacman host must refuse newest removal when the running kernel is stale (absent from the inventory)'
# With the running kernel present in the inventory (the non-pacman shape), the
# host condition is unchanged: running != latest still allows removal.
KERNEL_INVENTORY_VERSIONS=(7.2.8-arch1-2 7.2.9-arch1-1)
kernel_newest_is_removable \
    || fail 'host with the running kernel in the inventory must still allow newest removal'
RUNNING_HOST_MODE=0

# ---- pacman verify: flavour-named vmlinuz resolved from the pkgbase file ---
# On Arch the boot image is flavour-named (vmlinuz-linux) and its name is the
# module tree's pkgbase file content, NOT `pacman -Qo` of the module-tree
# DIRECTORY: that query returns EVERY package owning the directory (linux AND
# linux-headers both own /usr/lib/modules/<v>/), so a scalar capture would be a
# newline-joined "linux\nlinux-headers" that never matches a vmlinuz path and
# wrongly falls through to the reinstall path.  A stale running kernel
# (upgraded, not yet rebooted) legitimately has no module tree and is skipped.
# Scenario A (repair TARGET): no running kernel, single latest 7.2.8-arch1-2.
reset_fixture
TARGET_PACKAGE_MANAGER=pacman
KERNEL_BASELINE_B64=""
KERNEL_RUNNING=""
KERNEL_LATEST=7.2.8-arch1-2
KERNEL_PARTIAL=()
KERNEL_ORPHANED_KERNELS=()
KERNEL_ORPHANED_HEADERS=()
KERNEL_ORPHANED_SUPPORT_VERSIONS=()
KERNEL_REPO_LATEST=""
mkdir -p "$fake_root/usr/lib/modules/7.2.8-arch1-2" "$fake_root/boot"
printf 'linux\n' > "$fake_root/usr/lib/modules/7.2.8-arch1-2/pkgbase"
touch "$fake_root/boot/vmlinuz-linux" "$fake_root/boot/initramfs-linux.img"
kernel_inventory_collect() { :; }
# Emulate the real `pacman -Qo` on the module-tree DIRECTORY (linux AND
# linux-headers both own it), which the verify must no longer rely on.
run_selected_chroot() {
    printf '%s\n' \
        '/usr/lib/modules/7.2.8-arch1-2/ is owned by linux 7.2.8.arch1-2' \
        '/usr/lib/modules/7.2.8-arch1-2/ is owned by linux-headers 7.2.8.arch1-2'
    return 0
}
PACMAN_REINSTALL_FLAG="$sandbox/pacman-verify-reinstall"
rm -f "$PACMAN_REINSTALL_FLAG"
repair_kernel_reinstall() { : > "$PACMAN_REINSTALL_FLAG"; }
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
status_line="$(repair_kernel_verify)"
grep -q '^Repair change status kernels:verify: unchanged|reason:kernel-verified$' <<<"$status_line" \
    || fail "pacman verify must report kernel-verified for a healthy kernel on a target: $status_line"
[[ ! -e "$PACMAN_REINSTALL_FLAG" ]] \
    || fail 'pacman verify must not reinstall when the latest kernel is healthy'

# Scenario B (HOST): a stale running kernel (no module tree, so absent from the
# inventory) is skipped and the latest kernel is verified via vmlinuz-linux.
# The summary must name ONLY the installed latest kernel and flag the stale
# running kernel separately with a reboot hint (never list it as installed).
reset_fixture
TARGET_PACKAGE_MANAGER=pacman
KERNEL_BASELINE_B64=""
KERNEL_RUNNING=7.2.8-arch1-2
KERNEL_LATEST=7.2.9-arch1-1
KERNEL_INVENTORY_VERSIONS=(7.2.9-arch1-1)   # the stale running kernel is NOT installed
KERNEL_PARTIAL=()
KERNEL_ORPHANED_KERNELS=()
KERNEL_ORPHANED_HEADERS=()
KERNEL_ORPHANED_SUPPORT_VERSIONS=()
KERNEL_REPO_LATEST=""
mkdir -p "$fake_root/usr/lib/modules/7.2.9-arch1-1" "$fake_root/boot"
printf 'linux\n' > "$fake_root/usr/lib/modules/7.2.9-arch1-1/pkgbase"
touch "$fake_root/boot/vmlinuz-linux" "$fake_root/boot/initramfs-linux.img"
kernel_inventory_collect() { :; }
rm -f "$PACMAN_REINSTALL_FLAG"
repair_kernel_reinstall() { : > "$PACMAN_REINSTALL_FLAG"; }
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
status_line="$(repair_kernel_verify)"
grep -q '^Repair change status kernels:verify: unchanged|reason:kernel-verified$' <<<"$status_line" \
    || fail "pacman verify must report kernel-verified with a stale running kernel: $status_line"
[[ ! -e "$PACMAN_REINSTALL_FLAG" ]] \
    || fail 'pacman verify must not reinstall when the latest kernel is healthy'
# F4: the verify emits its verdict once (the kernels:verify status), never a
# duplicate `verified:` line.
[[ "$(printf '%s\n' "$status_line" | grep -c '^Repair change status kernels:verify:' || true)" -eq 1 ]] \
    || fail "pacman verify must emit exactly one kernels:verify status: $status_line"
! grep -q 'verified:' <<<"$status_line" \
    || fail "pacman verify must not emit a duplicate verified: line: $status_line"

# Scenario C (HOST, normal): the running kernel is present in the inventory, so
# verify names BOTH the running and latest kernels (byte-identical to the
# pre-change summary) and emits no stale-running note.
reset_fixture
TARGET_PACKAGE_MANAGER=pacman
KERNEL_BASELINE_B64=""
KERNEL_RUNNING=7.2.8-arch1-2
KERNEL_LATEST=7.2.9-arch1-1
KERNEL_INVENTORY_VERSIONS=(7.2.8-arch1-2 7.2.9-arch1-1)
KERNEL_PARTIAL=()
KERNEL_ORPHANED_KERNELS=()
KERNEL_ORPHANED_HEADERS=()
KERNEL_ORPHANED_SUPPORT_VERSIONS=()
KERNEL_REPO_LATEST=""
mkdir -p "$fake_root/usr/lib/modules/7.2.8-arch1-2" \
    "$fake_root/usr/lib/modules/7.2.9-arch1-1" "$fake_root/boot"
printf 'linux\n' > "$fake_root/usr/lib/modules/7.2.8-arch1-2/pkgbase"
printf 'linux\n' > "$fake_root/usr/lib/modules/7.2.9-arch1-1/pkgbase"
touch "$fake_root/boot/vmlinuz-linux" "$fake_root/boot/initramfs-linux.img"
kernel_inventory_collect() { :; }
rm -f "$PACMAN_REINSTALL_FLAG"
repair_kernel_reinstall() { : > "$PACMAN_REINSTALL_FLAG"; }
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
status_line="$(repair_kernel_verify)"
grep -q '^Repair change status kernels:verify: unchanged|reason:kernel-verified$' <<<"$status_line" \
    || fail "pacman verify must report kernel-verified with the running kernel in the inventory: $status_line"
# F4: single emission — no duplicate `verified:` line alongside the status.
[[ "$(printf '%s\n' "$status_line" | grep -c '^Repair change status kernels:verify:' || true)" -eq 1 ]] \
    || fail "pacman verify must emit exactly one kernels:verify status: $status_line"
! grep -q 'verified:' <<<"$status_line" \
    || fail "pacman verify must not emit a duplicate verified: line: $status_line"

# Scenario D (HOST, empty inventory): a stale running kernel with no installed
# inventory kernels and no latest must not crash, must not name the stale
# kernel as installed, and must hint at "the newest kernel".
reset_fixture
TARGET_PACKAGE_MANAGER=pacman
KERNEL_BASELINE_B64=""
KERNEL_RUNNING=7.2.8-arch1-2
KERNEL_LATEST=""
KERNEL_INVENTORY_VERSIONS=()
KERNEL_PARTIAL=()
KERNEL_ORPHANED_KERNELS=()
KERNEL_ORPHANED_HEADERS=()
KERNEL_ORPHANED_SUPPORT_VERSIONS=()
KERNEL_REPO_LATEST=""
kernel_inventory_collect() { :; }
rm -f "$PACMAN_REINSTALL_FLAG"
repair_kernel_reinstall() { : > "$PACMAN_REINSTALL_FLAG"; }
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
status_line="$(repair_kernel_verify)"
grep -q '^Repair change status kernels:verify: unchanged|reason:kernel-verified$' <<<"$status_line" \
    || fail "pacman verify must report kernel-verified with no installed kernels: $status_line"
# F4: single emission — no duplicate `verified:` line alongside the status.
[[ "$(printf '%s\n' "$status_line" | grep -c '^Repair change status kernels:verify:' || true)" -eq 1 ]] \
    || fail "pacman verify must emit exactly one kernels:verify status: $status_line"
! grep -q 'verified:' <<<"$status_line" \
    || fail "pacman verify must not emit a duplicate verified: line: $status_line"


# ---- pacman install-repo-latest: reinstall linux + linux-headers ------------
# repair_kernel_install_repo_latest on pacman installs the whole unversioned
# chain (linux + linux-headers) through guarded_pacman_install_packages, then
# re-collects + initramfs + bootloader regen and reports changed.  This recovers
# the total=0 inventory left by a `pacman -Syu` upgrade (the stale running
# kernel has no module tree).
PACMAN_REPO_LATEST_LOG="$sandbox/pacman-repo-latest.log"
PACMAN_FOLLOWON_LOG="$sandbox/pacman-repo-latest-followon.log"
PACMAN_REPO_LATEST_PREAPPLY_FILE="$sandbox/pacman-repo-latest-preapply.txt"
: > "$PACMAN_REPO_LATEST_LOG"
: > "$PACMAN_FOLLOWON_LOG"
: > "$PACMAN_REPO_LATEST_PREAPPLY_FILE"
RUNNING_HOST_MODE=0
TARGET_PACKAGE_MANAGER=pacman
TARGET_BOOTLOADER_BACKEND=grub
KERNEL_BASELINE_B64=""
kernel_inventory_collect() {
    KERNEL_RUNNING=""
    KERNEL_LATEST=7.2.8-arch1-2
    KERNEL_REPO_LATEST=""
    KERNEL_INVENTORY_VERSIONS=()
    KERNEL_INVENTORY_PKGS=()
    KERNEL_INVENTORY_SIZES=()
    KERNEL_REMOVABLE=()
    KERNEL_PARTIAL=()
    KERNEL_ORPHANED_HEADERS=()
    KERNEL_ORPHANED_KERNELS=()
    KERNEL_ORPHANED_SUPPORT_VERSIONS=()
}
pacman_kernel_repo_latest() { printf '%s\n' '7.2.9-arch1-1'; }
guarded_pacman_install_packages() {
    printf '%s\n' "$*" >> "$PACMAN_REPO_LATEST_LOG"
    # F2 (D9 extension): capture the pre-apply change-evidence arm.
    printf '%s\n' "${PACKAGE_INSTALL_PRE_APPLY_KEY:-}" > "$PACMAN_REPO_LATEST_PREAPPLY_FILE"
    return 0
}
adaptive_initramfs_repair() { printf 'initramfs\n' >> "$PACMAN_FOLLOWON_LOG"; }
adaptive_grub_stage() { printf 'grub\n' >> "$PACMAN_FOLLOWON_LOG"; }
adaptive_extlinux_repair() { printf 'extlinux\n' >> "$PACMAN_FOLLOWON_LOG"; }
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
status_line="$(repair_kernel_install_repo_latest)"
grep -q '^Repair change status kernels:install-repo-latest: changed$' <<<"$status_line" \
    || fail "pacman install-repo-latest must report changed: $status_line"
grep -qx 'linux linux-headers' "$PACMAN_REPO_LATEST_LOG" \
    || fail "pacman install-repo-latest must install linux + linux-headers, got: $(tr '\n' ',' < "$PACMAN_REPO_LATEST_LOG")"
[[ "$(cat "$PACMAN_FOLLOWON_LOG")" == $'initramfs\ngrub' ]] \
    || fail "pacman install-repo-latest follow-on order wrong: $(tr '\n' ',' < "$PACMAN_FOLLOWON_LOG")"
[[ "$(cat "$PACMAN_REPO_LATEST_PREAPPLY_FILE")" == 'kernels:install-repo-latest' ]] \
    || fail "D9 must arm PACKAGE_INSTALL_PRE_APPLY_KEY before the pacman repo-latest install, got: $(cat "$PACMAN_REPO_LATEST_PREAPPLY_FILE")"

# ---- kernels gate: empty inventory + known repo-latest stays available -------
# A stale running kernel (a pacman -Syu upgrade pruned the still-booted
# kernel's module tree) leaves an empty inventory; when a repository-latest
# kernel IS known the kernels capability must stay available so the menu can
# offer install-repo-latest, and it must still fail closed with
# no-kernel-inventory when no repository-latest kernel is known.
mkdir -p "$fake_root/usr/bin" "$fake_root/etc" "$fake_root/var/lib/pacman" "$fake_root/boot"
touch "$fake_root/usr/bin/pacman"
chmod +x "$fake_root/usr/bin/pacman"
printf '[options]\n' > "$fake_root/etc/pacman.conf"
# (TARGET_PACKAGE_MANAGER=pacman, the pacman profile_target_backends,
#  kernel_inventory_collect -> empty inventory, and pacman_kernel_repo_latest
#  stubs from the section above are still active here.)
if ! reason="$(kernels_unavailable_reason)"; then
    fail "kernels must stay available with an empty inventory when a repo-latest kernel is known; got $reason"
fi
pacman_kernel_repo_latest() { return 1; }
if reason="$(kernels_unavailable_reason)"; then
    fail "kernels must fail closed when the inventory and repo-latest are both empty"
else
    grep -q 'reason:no-kernel-inventory' <<<"$reason" \
        || fail "kernels empty-inventory failure must name no-kernel-inventory; got $reason"
fi

# ---- rpm install-repo-latest: install explicit kernel/kernel-devel NEVRAs ----
# repair_kernel_install_repo_latest on rpm installs the EXPLICIT NEVRAs
# kernel-<repo_latest> + kernel-devel-<repo_latest> through
# guarded_rpm_install_packages — never the unversioned `kernel`, which dnf5
# resolves to the already-installed OLDER version and leaves only
# kernel-devel-<latest> installed with no matching kernel — then re-collects +
# initramfs + bootloader regen (Fedora BIOS uses GRUB2) and reports changed.
RPM_REPO_LATEST_LOG="$sandbox/rpm-repo-latest.log"
RPM_FOLLOWON_LOG="$sandbox/rpm-repo-latest-followon.log"
RPM_REPO_LATEST_PREAPPLY_FILE="$sandbox/rpm-repo-latest-preapply.txt"
: > "$RPM_REPO_LATEST_LOG"
: > "$RPM_FOLLOWON_LOG"
: > "$RPM_REPO_LATEST_PREAPPLY_FILE"
RUNNING_HOST_MODE=0
TARGET_PACKAGE_MANAGER=rpm
TARGET_BOOTLOADER_BACKEND=grub
KERNEL_BASELINE_B64=""
kernel_inventory_collect() {
    KERNEL_RUNNING=""
    KERNEL_LATEST=6.8.1-200.fc44.x86_64
    KERNEL_REPO_LATEST=""
    KERNEL_INVENTORY_VERSIONS=()
    KERNEL_INVENTORY_PKGS=()
    KERNEL_INVENTORY_SIZES=()
    KERNEL_REMOVABLE=()
    KERNEL_PARTIAL=()
    KERNEL_ORPHANED_HEADERS=()
    KERNEL_ORPHANED_KERNELS=()
    KERNEL_ORPHANED_SUPPORT_VERSIONS=()
}
rpm_kernel_repo_latest() { printf '%s\n' '6.8.2-300.fc44.x86_64'; }
guarded_rpm_install_packages() {
    printf '%s\n' "$*" >> "$RPM_REPO_LATEST_LOG"
    # F2 (D9 extension): capture the pre-apply change-evidence arm.
    printf '%s\n' "${PACKAGE_INSTALL_PRE_APPLY_KEY:-}" > "$RPM_REPO_LATEST_PREAPPLY_FILE"
    return 0
}
adaptive_initramfs_repair() { printf 'initramfs\n' >> "$RPM_FOLLOWON_LOG"; }
adaptive_grub_stage() { printf 'grub\n' >> "$RPM_FOLLOWON_LOG"; }
adaptive_extlinux_repair() { printf 'extlinux\n' >> "$RPM_FOLLOWON_LOG"; }
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
status_line="$(repair_kernel_install_repo_latest)"
grep -q '^Repair change status kernels:install-repo-latest: changed$' <<<"$status_line" \
    || fail "rpm install-repo-latest must report changed: $status_line"
grep -qx 'kernel-6.8.2-300.fc44.x86_64 kernel-devel-6.8.2-300.fc44.x86_64' "$RPM_REPO_LATEST_LOG" \
    || fail "rpm install-repo-latest must install the explicit kernel/kernel-devel NEVRAs, got: $(tr '\n' ',' < "$RPM_REPO_LATEST_LOG")"
grep -qx 'kernel kernel-devel' "$RPM_REPO_LATEST_LOG" \
    && fail "rpm install-repo-latest must never install the unversioned kernel: $(tr '\n' ',' < "$RPM_REPO_LATEST_LOG")"
[[ "$(cat "$RPM_FOLLOWON_LOG")" == $'initramfs\ngrub' ]] \
    || fail "rpm install-repo-latest follow-on order wrong: $(tr '\n' ',' < "$RPM_FOLLOWON_LOG")"
[[ "$(cat "$RPM_REPO_LATEST_PREAPPLY_FILE")" == 'kernels:install-repo-latest' ]] \
    || fail "D9 must arm PACKAGE_INSTALL_PRE_APPLY_KEY before the rpm repo-latest install, got: $(cat "$RPM_REPO_LATEST_PREAPPLY_FILE")"


# ===========================================================================
# Backend-independent newest-kernel removability: a repair target has NO running
# kernel, so "remove newest" must never leave the target with zero kernels.
# ===========================================================================
# Re-source the helper to restore the real collect/menu/parse definitions after
# the apk section's stubs, then re-establish the harness environment.
source <(sed '/^main "$@"/d' "$HELPER")
trap cleanup_sandbox EXIT
TARGET_ROOT="$fake_root"
RUNNING_HOST_MODE=0
SESSION_DIR="$sandbox/session"
SESSION_LOG="$sandbox/session.log"
mkdir -p "$SESSION_DIR"
: > "$SESSION_LOG"
rm -rf "$fake_root/lib/apk" "$fake_root/etc/apk" "$fake_root/sbin" \
       "$fake_root/var/lib/rpm" "$fake_root/etc/yum.repos.d"
rm -f "$fake_root/usr/bin/rpm" "$fake_root/usr/bin/dnf5" "$fake_root/usr/bin/akmods"
DPKG_PATH_OWNER_INDEX=""

# ---- apt/dpkg: target with ONE installed kernel ------------------------------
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
running_kernel_version() { printf '%s\n' "${FAKE_RUNNING-7.1.9.1-tuxedo-amd64}"; }

# Drop the old generic kernel so only the newest remains (single-kernel target).
write_generic_fixture
FAKE_RUNNING=6.5.0-10038-generic
rm -rf "$fake_root/usr/lib/modules/6.2.0-1000-generic" \
       "$fake_root/usr/src/linux-headers-6.2.0-1000-generic" \
       "$fake_root/usr/src/linux-headers-6.2.0-1000"
rm -f "$fake_root/boot/vmlinuz-6.2.0-1000-generic"
awk 'BEGIN { RS = ""; ORS = "\n\n" }
     $2 != "linux-image-6.2.0-1000-generic" \
     && $2 != "linux-modules-6.2.0-1000-generic" \
     && $2 != "linux-headers-6.2.0-1000-generic" \
     && $2 != "linux-headers-6.2.0-1000" { print }' \
    "$fake_root/var/lib/dpkg/status" > "$fake_root/var/lib/dpkg/status.new"
mv "$fake_root/var/lib/dpkg/status.new" "$fake_root/var/lib/dpkg/status"
recollect_kernel_inventory
[[ -z "$KERNEL_RUNNING" ]] \
    || fail "apt single-kernel target must have an empty KERNEL_RUNNING: $KERNEL_RUNNING"
[[ "${#KERNEL_REMOVABLE[@]}" -eq 0 ]] \
    || fail "apt single-kernel target must have an empty removable set: ${KERNEL_REMOVABLE[*]}"
kernel_newest_is_removable \
    && fail 'apt single-kernel target must not offer newest removal (no fallback kernel)'
out="$(diagnostic_kernel_inventory || true)"
grep -q '^Kernel running: none$' <<<"$out" \
    || fail "apt single-kernel diagnostic must emit 'Kernel running: none': $out"

# parse_cached_kernel_inventory round-trips "Kernel running: none" -> empty.
KERNEL_BASELINE_B64="$(printf '%s' "$out" | base64 | tr -d '\n')"
KERNEL_RUNNING="sentinel"
parse_cached_kernel_inventory
[[ -z "$KERNEL_RUNNING" ]] \
    || fail "parsing 'Kernel running: none' must yield an empty KERNEL_RUNNING: $KERNEL_RUNNING"
KERNEL_BASELINE_B64=""

# The interactive menu must NOT offer "Remove newest kernel" for a single-kernel
# target even when another action (repo-latest install) is offered: add a newer
# repository kernel so the menu actually prompts, then assert the remove-newest
# entry is absent.
mkdir -p "$fake_root/var/lib/apt/lists"
cat > "$fake_root/var/lib/apt/lists/ubuntu_Packages" <<'PACKAGES'
Package: linux-image-generic
Version: 6.5.0.10040.1
Depends: linux-image-6.5.0-10040-generic (= 6.5.0-10040.1)

PACKAGES
baseline_text="$(diagnostic_kernel_inventory || true)"
KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
BOOT_BITCH_SESSION_PROTOCOL=1
BOOT_BITCH_SESSION_REQUEST=7
SINGLE_MENU_FILE="$sandbox/single-kernel-menu.txt"
: > "$SINGLE_MENU_FILE"
helper_menu_prompt() { printf '%s\n' "$1" >> "$SINGLE_MENU_FILE"; HELPER_MENU_ANSWER="0"; return 0; }
# The repo-latest install is now pre-flighted: the image AND headers must be
# provably installable before the action is offered.  Stub the unified
# installability-state probe (round 71) as installable so this test exercises
# the offer path (the suppression path is covered below).
kernel_repo_latest_installability() { printf 'installable\n'; return 0; }
kernel_interactive_menu >"$sandbox/single-kernel-status.txt" 2>&1 || true
grep -q 'Install repository-latest kernel' "$SINGLE_MENU_FILE" \
    || fail 'single-kernel target with a newer repo kernel must offer install-repo-latest'
grep -q 'Remove newest kernel' "$SINGLE_MENU_FILE" \
    && fail 'single-kernel target must never offer "Remove newest kernel"'
BOOT_BITCH_SESSION_PROTOCOL=0
KERNEL_BASELINE_B64=""

# ---- non-apt install-headers offer (cross-distribution audit) --------------
# The installability pre-flight is apt/dpkg-only.  A non-apt target with
# missing headers must still offer install-headers: gating the offer on the
# apt probe would silently suppress it on every rpm/pacman/apk target.
TARGET_PACKAGE_MANAGER=pacman
KERNEL_MISSING_HEADERS=(6.1.1-arch1-1)
KERNEL_PARTIAL=()
KERNEL_LATEST=6.1.1-arch1-1
KERNEL_STALE=()
KERNEL_REMOVABLE=()
KERNEL_BROKEN=()
KERNEL_BROKEN_REASON=()
pacman_keys="$(kernel_menu_action_keys 6.1.1-arch1-1)"
[[ "$pacman_keys" == *install-headers* ]] \
    || fail "a pacman target with missing headers must offer install-headers (the apt probe must not gate it): $pacman_keys"
TARGET_PACKAGE_MANAGER=apt/dpkg
KERNEL_MISSING_HEADERS=()
KERNEL_LATEST=""
KERNEL_REMOVABLE=()

# ---- apt/dpkg: repo-latest image uninstallable (headers installable) ---------
# The backports scenario: the image has a stricter dependency (e.g. PreDepends:
# linux-base (>= 4.17~)) that plain apt-get refuses without -t <suite>-backports,
# so the action must NOT be offered even though the headers are installable.
write_tuxedo_fixture
FAKE_RUNNING=7.1.9.1-tuxedo-amd64
mkdir -p "$fake_root/var/lib/apt/lists"
cat > "$fake_root/var/lib/apt/lists/tuxedo_Packages" <<'PACKAGES'
Package: linux-image-tuxedo
Version: 7.1.10.1.1
Depends: linux-image-7.1.10.1-tuxedo-amd64 (= 7.1.10.1-1)

PACKAGES
recollect_kernel_inventory
baseline_text="$(diagnostic_kernel_inventory || true)"
KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
BOOT_BITCH_SESSION_PROTOCOL=1
BOOT_BITCH_SESSION_REQUEST=7
SUPPRESS_MENU_FILE="$sandbox/suppress-repo-latest-menu.txt"
: > "$SUPPRESS_MENU_FILE"
helper_menu_prompt() { printf '%s\n' "$1" >> "$SUPPRESS_MENU_FILE"; HELPER_MENU_ANSWER="0"; return 0; }
# Headers installable, image uninstallable: the exact backports split.  The
# menu must suppress the action on the image probe's failure (round 71: the
# unified installability-state probe reports proven-not with a reason).
kernel_repo_latest_installability() {
    printf 'not-installable: linux-image-7.1.10.1-tuxedo-amd64 requires linux-base (>= 4.17~) but 4.12.1 is to be installed\n'
    return 0
}
kernel_interactive_menu >"$sandbox/suppress-repo-latest-status.txt" 2>&1 || true
grep -q 'Install repository-latest kernel' "$SUPPRESS_MENU_FILE" \
    && fail 'uninstallable repo-latest image must suppress install-repo-latest (headers installable)'
BOOT_BITCH_SESSION_PROTOCOL=0
KERNEL_BASELINE_B64=""

# ---- apt/dpkg: target with TWO kernels (older + newest) ----------------------
write_tuxedo_fixture
FAKE_RUNNING=7.1.9.1-tuxedo-amd64
recollect_kernel_inventory
[[ -z "$KERNEL_RUNNING" ]] || fail "apt two-kernel target must have an empty KERNEL_RUNNING: $KERNEL_RUNNING"
[[ "${#KERNEL_REMOVABLE[@]}" -eq 1 ]] || fail "apt two-kernel target removable count: ${#KERNEL_REMOVABLE[@]}"
kernel_newest_is_removable \
    || fail 'apt two-kernel target must allow newest removal (an older kernel remains)'
baseline_text="$(diagnostic_kernel_inventory || true)"
KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
BOOT_BITCH_SESSION_PROTOCOL=1
BOOT_BITCH_SESSION_REQUEST=7
TWO_MENU_FILE="$sandbox/two-kernel-menu.txt"
: > "$TWO_MENU_FILE"
# Select kernel 2 (the newest) in the kernel-selection prompt, then answer 0
# (Back) in its per-kernel action prompt, so both prompts are recorded.
TWO_MENU_ANSWERS=("2" "0")
helper_menu_prompt() {
    local n=0
    n="$(cat "$sandbox/two-kernel-prompt-count.txt" 2>/dev/null || true)"
    n=$((n + 1))
    printf '%s' "$n" > "$sandbox/two-kernel-prompt-count.txt"
    printf '%s\n' "$1" >> "$TWO_MENU_FILE"
    if (( n <= ${#TWO_MENU_ANSWERS[@]} )); then
        HELPER_MENU_ANSWER="${TWO_MENU_ANSWERS[$((n - 1))]}"
    else
        HELPER_MENU_ANSWER="0"
    fi
    return 0
}
: > "$sandbox/two-kernel-prompt-count.txt"
printf '0' > "$sandbox/two-kernel-prompt-count.txt"
kernel_interactive_menu >"$sandbox/two-kernel-status.txt" 2>&1 || true
grep -q 'Remove newest kernel (7.1.9.1-tuxedo-amd64)' "$TWO_MENU_FILE" \
    || fail 'two-kernel target menu must offer "Remove newest kernel (7.1.9.1-tuxedo-amd64)"'
grep -q 'Kernel 7.1.9.1-tuxedo-amd64 actions:' "$TWO_MENU_FILE" \
    || fail 'selecting the newest kernel must present its per-kernel action prompt'
grep -q '0) Back' "$TWO_MENU_FILE" \
    || fail 'the per-kernel action prompt must use the 0) Back back line'
grep -q 'newest installed kernel: 7.1.9.1-tuxedo-amd64' "$TWO_MENU_FILE" \
    || fail 'the menu summary must always report the newest installed kernel'
grep -q 'running kernel:' "$TWO_MENU_FILE" \
    && fail 'a repair target menu must never report a running kernel line'
grep -q 'pkgs=' "$TWO_MENU_FILE" \
    && fail 'the level-1 menu must not repeat the full pkgs= package lists'
BOOT_BITCH_SESSION_PROTOCOL=0
KERNEL_BASELINE_B64=""

# ---- host mode: newest removable iff running != latest ------------------------
RUNNING_HOST_MODE=1
write_tuxedo_fixture
FAKE_RUNNING=7.1.8.2-tuxedo-amd64   # running (older) != latest (7.1.9.1)
recollect_kernel_inventory
[[ "$KERNEL_RUNNING" == 7.1.8.2-tuxedo-amd64 ]] || fail "host running kernel: $KERNEL_RUNNING"
kernel_newest_is_removable || fail 'host running!=latest must allow newest removal'
FAKE_RUNNING=7.1.9.1-tuxedo-amd64   # running == latest
recollect_kernel_inventory
kernel_newest_is_removable && fail 'host running==latest must refuse newest removal'
RUNNING_HOST_MODE=0

# ---- rpm: target with TWO kernels then ONE -----------------------------------
profile_target_backends() {
    TARGET_DISTRO_FAMILY=fedora
    TARGET_PACKAGE_MANAGERS=(rpm)
    TARGET_PACKAGE_MANAGER=rpm
    TARGET_SERVICE_MANAGERS=(systemd)
    TARGET_SERVICE_MANAGER=systemd
    TARGET_DISPLAY_BACKEND=systemd
    TARGET_INITRAMFS_BACKENDS=(dracut)
    TARGET_INITRAMFS_BACKEND=dracut
    TARGET_LOGGING_BACKEND=journald
    TARGET_BOOTLOADER_BACKEND=grub
    TARGET_ESP_MOUNT=unresolved
    TARGET_KERNEL_LAYOUT='versioned vmlinuz-* kernels'
    TARGET_REPAIR_BACKEND='Fedora/rpm'
}
DPKG_PATH_OWNER_INDEX=""
rm -rf "$fake_root/usr/lib/modules" "$fake_root/lib/modules" "$fake_root/boot" "$fake_root/usr/src" \
       "$fake_root/var/lib/dpkg/info"
mkdir -p "$fake_root/var/lib/dpkg/info" "$fake_root/boot"
: > "$fake_root/var/lib/dpkg/status"
touch "$fake_root/usr/bin/rpm" "$fake_root/usr/bin/dnf5"
chmod +x "$fake_root/usr/bin/rpm" "$fake_root/usr/bin/dnf5"
mkdir -p "$fake_root/var/lib/rpm" "$fake_root/etc/yum.repos.d"
printf 'sqlite' > "$fake_root/var/lib/rpm/rpmdb.sqlite"
printf '[fedora]\nenabled=1\n' > "$fake_root/etc/yum.repos.d/fedora.repo"
rpm_old=6.8.0-100.fc44.x86_64
rpm_new=6.8.1-200.fc44.x86_64
mkdir -p "$fake_root/usr/lib/modules/$rpm_old" "$fake_root/usr/lib/modules/$rpm_new" \
         "$fake_root/usr/src/kernels/$rpm_old" "$fake_root/usr/src/kernels/$rpm_new"
touch "$fake_root/boot/vmlinuz-$rpm_old" "$fake_root/boot/vmlinuz-$rpm_new"
run_selected_chroot() {
    local arg path ver
    for arg in "$@"; do
        [[ "$arg" == /* ]] || continue
        path="$arg"
        case "$path" in
            /boot/vmlinuz-*) ver="${path#/boot/vmlinuz-}"; printf 'kernel-core-%s\n' "$ver" ;;
            /usr/lib/modules/*|/lib/modules/*) ver="${path#/usr/lib/modules/}"; ver="${ver#/lib/modules/}"; printf 'kernel-modules-%s\n' "$ver" ;;
            /usr/src/kernels/*) ver="${path#/usr/src/kernels/}"; printf 'kernel-devel-%s\n' "$ver" ;;
        esac
    done
    return 0
}
recollect_kernel_inventory
[[ -z "$KERNEL_RUNNING" ]] || fail "rpm two-kernel target must have an empty KERNEL_RUNNING: $KERNEL_RUNNING"
[[ "${#KERNEL_REMOVABLE[@]}" -eq 1 ]] || fail "rpm two-kernel target removable count: ${#KERNEL_REMOVABLE[@]}"
kernel_newest_is_removable || fail 'rpm two-kernel target must allow newest removal'
out="$(diagnostic_kernel_inventory || true)"
grep -q '^Kernel running: none$' <<<"$out" \
    || fail "rpm diagnostic must emit 'Kernel running: none': $out"

# Drop the older rpm kernel -> single kernel, newest removal refused.
rm -rf "$fake_root/usr/lib/modules/$rpm_old" "$fake_root/usr/src/kernels/$rpm_old"
rm -f "$fake_root/boot/vmlinuz-$rpm_old"
recollect_kernel_inventory
[[ "${#KERNEL_REMOVABLE[@]}" -eq 0 ]] || fail "rpm single-kernel target removable count: ${#KERNEL_REMOVABLE[@]}"
kernel_newest_is_removable && fail 'rpm single-kernel target must refuse newest removal'

# ---- apk: target with TWO kernels then ONE ------------------------------------
profile_target_backends() {
    TARGET_DISTRO_FAMILY=alpine
    TARGET_PACKAGE_MANAGERS=(apk)
    TARGET_PACKAGE_MANAGER=apk
    TARGET_SERVICE_MANAGERS=(openrc)
    TARGET_SERVICE_MANAGER=openrc
    TARGET_DISPLAY_BACKEND=openrc
    TARGET_INITRAMFS_BACKENDS=(mkinitfs)
    TARGET_INITRAMFS_BACKEND=mkinitfs
    TARGET_LOGGING_BACKEND=syslog
    TARGET_BOOTLOADER_BACKEND=syslinux/extlinux
    TARGET_ESP_MOUNT=unresolved
    TARGET_KERNEL_LAYOUT='flavor vmlinuz-lts/virt kernels'
    TARGET_REPAIR_BACKEND='Alpine/apk'
}
DPKG_PATH_OWNER_INDEX=""
rm -rf "$fake_root/usr/lib/modules" "$fake_root/lib/modules" "$fake_root/boot" "$fake_root/usr/src" \
       "$fake_root/var/lib/rpm" "$fake_root/etc/yum.repos.d"
rm -f "$fake_root/usr/bin/rpm" "$fake_root/usr/bin/dnf5"
mkdir -p "$fake_root/lib/modules/6.18.55-0-lts" "$fake_root/lib/modules/6.18.56-0-virt" \
         "$fake_root/boot" "$fake_root/lib/apk/db" "$fake_root/etc/apk" "$fake_root/sbin"
printf '%s\n' '-lts' > "$fake_root/lib/modules/6.18.55-0-lts/kernel-suffix"
printf '%s\n' '-virt' > "$fake_root/lib/modules/6.18.56-0-virt/kernel-suffix"
touch "$fake_root/boot/vmlinuz-lts" "$fake_root/boot/vmlinuz-virt" \
      "$fake_root/boot/initramfs-lts" "$fake_root/boot/initramfs-virt"
printf 'https://dl-cdn.alpinelinux.org/alpine/v3.20/main\n' > "$fake_root/etc/apk/repositories"
: > "$fake_root/lib/apk/db/installed"
: > "$fake_root/etc/apk/world"
touch "$fake_root/sbin/apk"
chmod +x "$fake_root/sbin/apk"
run_selected_chroot() {
    local arg path
    for arg in "$@"; do
        [[ "$arg" == /* ]] || continue
        path="$arg"
        case "$path" in
            /lib/modules/6.18.55-0-lts*|/usr/lib/modules/6.18.55-0-lts*) printf '%s is owned by linux-lts-6.18.55-r0\n' "$path" ;;
            /lib/modules/6.18.56-0-virt*|/usr/lib/modules/6.18.56-0-virt*) printf '%s is owned by linux-virt-6.18.56-r0\n' "$path" ;;
            /boot/vmlinuz-lts*) printf '%s is owned by linux-lts-6.18.55-r0\n' "$path" ;;
            /boot/vmlinuz-virt*) printf '%s is owned by linux-virt-6.18.56-r0\n' "$path" ;;
        esac
    done
    return 0
}
target_apk_package_installed() { return 0; }
recollect_kernel_inventory
[[ -z "$KERNEL_RUNNING" ]] || fail "apk two-kernel target must have an empty KERNEL_RUNNING: $KERNEL_RUNNING"
[[ "${#KERNEL_REMOVABLE[@]}" -eq 1 ]] || fail "apk two-kernel target removable count: ${#KERNEL_REMOVABLE[@]}"
kernel_newest_is_removable || fail 'apk two-kernel target must allow newest removal'
out="$(diagnostic_kernel_inventory || true)"
grep -q '^Kernel running: none$' <<<"$out" \
    || fail "apk diagnostic must emit 'Kernel running: none': $out"

# Drop the older apk kernel -> single kernel, newest removal refused.
rm -rf "$fake_root/lib/modules/6.18.55-0-lts"
rm -f "$fake_root/boot/vmlinuz-lts"
recollect_kernel_inventory
[[ "${#KERNEL_REMOVABLE[@]}" -eq 0 ]] || fail "apk single-kernel target removable count: ${#KERNEL_REMOVABLE[@]}"
kernel_newest_is_removable && fail 'apk single-kernel target must refuse newest removal'

# ---- no-op sub-action with a remaining option still re-prompts --------------
# A no-op sub-action (unchanged) leaves the menu byte-identical, but a genuinely
# actionable option ("Remove newest kernel") may remain. The re-prompt guard
# must NOT terminate on byte-identity alone: the menu re-prompts so the user can
# still pick the remaining option.
source <(sed '/^main "$@"/d' "$HELPER")
trap cleanup_sandbox EXIT
TARGET_ROOT="$fake_root"
RUNNING_HOST_MODE=0
SESSION_DIR="$sandbox/session"
SESSION_LOG="$sandbox/session.log"
mkdir -p "$SESSION_DIR"
: > "$SESSION_LOG"
running_kernel_version() { printf '%s\n' "${FAKE_RUNNING-7.1.9.1-tuxedo-amd64}"; }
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
write_tuxedo_fixture
FAKE_RUNNING=7.1.9.1-tuxedo-amd64
recollect_kernel_inventory
baseline_text="$(diagnostic_kernel_inventory || true)"
KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
BOOT_BITCH_SESSION_PROTOCOL=1
BOOT_BITCH_SESSION_REQUEST=7
REPROMPT_MENU_FILE="$sandbox/reprompt-menu.txt"
REPROMPT_COUNT_FILE="$sandbox/reprompt-count.txt"
: > "$REPROMPT_MENU_FILE"
printf '0' > "$REPROMPT_COUNT_FILE"
# Two-level flow: select the newest kernel (2), then its per-kernel "remove
# newest" action (1); that sub-action is a no-op, so the menu re-collects and
# re-prompts the kernel-selection menu, which is answered 0 (Abort).
# Round 3 (G1): the per-kernel removal is M-class — the dispatch-level
# CONFIRM fires between the level-2 pick and the mutation (record 3, accepted
# here).
REPROMPT_ANSWERS=("2" "1" "y" "0")
helper_menu_prompt() {
    local n=0
    n="$(cat "$REPROMPT_COUNT_FILE" 2>/dev/null || true)"
    n=$((n + 1))
    printf '%s' "$n" > "$REPROMPT_COUNT_FILE"
    printf '%s\n' "$1" >> "$REPROMPT_MENU_FILE"
    if (( n <= ${#REPROMPT_ANSWERS[@]} )); then
        HELPER_MENU_ANSWER="${REPROMPT_ANSWERS[$((n - 1))]}"
    else
        HELPER_MENU_ANSWER="0"
    fi
    return 0
}
# A no-op remove-newest: reports unchanged and mutates nothing, so the
# re-collected inventory rebuilds the byte-identical kernel-selection menu.
repair_kernel_remove_newest() {
    repair_change_status "kernels:remove-newest" "unchanged|$(reason no-removable-kernels)"
    return 0
}
kernel_interactive_menu >"$sandbox/reprompt-status.txt" 2>&1 || true
[[ "$(cat "$REPROMPT_COUNT_FILE")" -eq 4 ]] \
    || fail "the menu must re-prompt after a no-op sub-action with a remaining option (prompts: $(cat "$REPROMPT_COUNT_FILE"))"
grep -q 'Remove newest kernel (7.1.9.1-tuxedo-amd64)' "$REPROMPT_MENU_FILE" \
    || fail 'the per-kernel action prompt must offer "Remove newest kernel (7.1.9.1-tuxedo-amd64)"'
grep -q 'Remove newest kernel (7.1.9.1-tuxedo-amd64) and fall back to 7.1.8.2-tuxedo-amd64?' "$REPROMPT_MENU_FILE" \
    || fail 'the remove-newest dispatch must fire the terminal CONFIRM naming the survivor'
grep -q 'remove newest' "$REPROMPT_MENU_FILE" \
    || fail 'the re-prompted kernel-selection menu must still annotate the newest kernel as removable'
grep -q '^Repair change status kernels: unchanged|reason:kernels-aborted$' "$sandbox/reprompt-status.txt" \
    || fail 'an aborted kernel menu must report kernels-aborted (unchanged)'
BOOT_BITCH_SESSION_PROTOCOL=0
KERNEL_BASELINE_B64=""

# ---- menu-size guard: level-1 menu stays concise with many kernels ----------
# The two-level menu must never blow the GUI's PROMPT payload bound: the old
# flat menu carried every removable kernel's full pkgs= list, whose base64
# exceeded 1024 bytes at 3+ kernels.  A 5-kernel fixture's level-1 menu must
# stay well under 2048 raw bytes (=> base64 far under the 16384-byte bound) and
# must never repeat the full package list.
write_five_kernel_fixture
FAKE_RUNNING=6.4.0-5-generic
recollect_kernel_inventory
[[ "${#KERNEL_INVENTORY_VERSIONS[@]}" -eq 5 ]] \
    || fail "five-kernel fixture must map 5 kernels, got: ${KERNEL_INVENTORY_VERSIONS[*]}"
baseline_text="$(diagnostic_kernel_inventory || true)"
KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
BOOT_BITCH_SESSION_PROTOCOL=1
BOOT_BITCH_SESSION_REQUEST=7
MENU_SIZE_FILE="$sandbox/five-kernel-menu-size.txt"
MENU_TEXT_FILE="$sandbox/five-kernel-menu.txt"
MENU_PROMPT_COUNT_FILE="$sandbox/five-kernel-menu-count.txt"
: > "$MENU_TEXT_FILE"
printf '0' > "$MENU_PROMPT_COUNT_FILE"
helper_menu_prompt() {
    local n=0
    n="$(cat "$MENU_PROMPT_COUNT_FILE" 2>/dev/null || true)"
    n=$((n + 1))
    printf '%s' "$n" > "$MENU_PROMPT_COUNT_FILE"
    if (( n == 1 )); then
        printf '%s\n' "$1" >> "$MENU_TEXT_FILE"
        printf '%s\n' "$(printf '%s' "$1" | wc -c | tr -d '[:space:]')" > "$MENU_SIZE_FILE"
    fi
    HELPER_MENU_ANSWER="0"
    return 0
}
kernel_interactive_menu >"$sandbox/five-kernel-status.txt" 2>&1 || true
menu_bytes="$(cat "$MENU_SIZE_FILE")"
(( menu_bytes < 2048 )) \
    || fail "level-1 kernel menu must stay under 2048 bytes with 5 kernels, got $menu_bytes bytes"
grep -q 'pkgs=' "$MENU_TEXT_FILE" \
    && fail 'the level-1 kernel menu must not repeat the full pkgs= package lists'
for v in 6.0.0-1-generic 6.1.0-2-generic 6.2.0-3-generic 6.3.0-4-generic 6.4.0-5-generic; do
    grep -q "$v" "$MENU_TEXT_FILE" \
        || fail "the 5-kernel menu must list $v"
done
BOOT_BITCH_SESSION_PROTOCOL=0
KERNEL_BASELINE_B64=""

# ---- metapackage-downgrade guard: removing newest cascades to metapackages ---
# Removing the newest kernel cascades apt's purge to the managed metapackages
# that pin it.  The stage must (a) detect that cascade, (b) perform a combined
# remove+install that downgrades each metapackage to the older version pinning
# the surviving kernel, (c) fail closed with
# reason:managed-default-metapackage-cascade when no older pinning version
# exists, and (d) never remove a protected kernel package.  This uses the
# write_tuxedo_fixture shape (linux-image-tuxedo + linux-headers-tuxedo-amd64
# pin the newest 7.1.9.1; the survivor is 7.1.8.2).
write_tuxedo_fixture
FAKE_RUNNING=7.1.9.1-tuxedo-amd64
recollect_kernel_inventory
KERNEL_REMOVE_MODE=newest
KERNEL_STAGE_STATUS_KEY="kernels:remove-newest"
: > "$sandbox/apply.log"
: > "$sandbox/rollback.log"
run_selected_chroot() {
    local arg joined
    local -a cmd=()
    for arg in "$@"; do cmd+=("$arg"); done
    joined="${cmd[*]}"
    case "$joined" in
        *" apt-get -s -o Debug::NoLocking=1 remove --purge"*)
            printf 'Reading package lists...\n'
            printf 'Remv linux-image-7.1.9.1-tuxedo-amd64 [7.1.9.1]\n'
            printf 'Remv linux-modules-7.1.9.1-tuxedo-amd64 [7.1.9.1]\n'
            printf 'Remv linux-headers-7.1.9.1-tuxedo-amd64 [7.1.9.1]\n'
            printf 'Remv linux-headers-7.1.9.1-common-tuxedo [7.1.9.1]\n'
            printf 'Remv linux-image-tuxedo [7.1.9.1.2]\n'
            printf 'Remv linux-headers-tuxedo-amd64 [7.1.9.1.2]\n'
            printf '0 upgraded, 0 newly installed, 6 to remove and 0 not upgraded.\n'
            ;;
        *" apt-cache madison linux-image-tuxedo"*)
            printf 'linux-image-tuxedo | 7.1.9.1.2 | https://deb.tuxedocomputers.com jammy/main amd64 Packages\n'
            printf 'linux-image-tuxedo | 7.1.8.2.3 | https://deb.tuxedocomputers.com jammy/main amd64 Packages\n'
            ;;
        *" apt-cache show linux-image-tuxedo=7.1.9.1.2"*)
            printf 'Package: linux-image-tuxedo\nVersion: 7.1.9.1.2\nDepends: linux-image-7.1.9.1-tuxedo-amd64 (= 7.1.9.1-1)\n'
            ;;
        *" apt-cache show linux-image-tuxedo=7.1.8.2.3"*)
            printf 'Package: linux-image-tuxedo\nVersion: 7.1.8.2.3\nDepends: linux-image-7.1.8.2-tuxedo-amd64 (= 7.1.8.2-1)\n'
            ;;
        *" apt-cache madison linux-headers-tuxedo-amd64"*)
            printf 'linux-headers-tuxedo-amd64 | 7.1.9.1.2 | https://deb.tuxedocomputers.com jammy/main amd64 Packages\n'
            printf 'linux-headers-tuxedo-amd64 | 7.1.8.2.3 | https://deb.tuxedocomputers.com jammy/main amd64 Packages\n'
            ;;
        *" apt-cache show linux-headers-tuxedo-amd64=7.1.9.1.2"*)
            printf 'Package: linux-headers-tuxedo-amd64\nVersion: 7.1.9.1.2\nDepends: linux-headers-7.1.9.1-tuxedo-amd64 (= 7.1.9.1-1)\n'
            ;;
        *" apt-cache show linux-headers-tuxedo-amd64=7.1.8.2.3"*)
            printf 'Package: linux-headers-tuxedo-amd64\nVersion: 7.1.8.2.3\nDepends: linux-headers-7.1.8.2-tuxedo-amd64 (= 7.1.8.2-1)\n'
            ;;
        *" apt-get -s -o Debug::NoLocking=1 --allow-downgrades install"*)
            printf 'Reading package lists...\n'
            printf 'Inst linux-image-tuxedo [7.1.9.1.2] (7.1.8.2.3 jammy [amd64])\n'
            printf 'Inst linux-headers-tuxedo-amd64 [7.1.9.1.2] (7.1.8.2.3 jammy [amd64])\n'
            printf 'Remv linux-image-7.1.9.1-tuxedo-amd64 [7.1.9.1]\n'
            printf 'Remv linux-modules-7.1.9.1-tuxedo-amd64 [7.1.9.1]\n'
            printf 'Remv linux-headers-7.1.9.1-tuxedo-amd64 [7.1.9.1]\n'
            printf 'Remv linux-headers-7.1.9.1-common-tuxedo [7.1.9.1]\n'
            printf '2 upgraded, 0 newly installed, 4 to remove and 0 not upgraded.\n'
            ;;
    esac
    return 0
}
run_chroot_try_display() {
    local label="$1"; shift
    if [[ "$label" == *reinstall-protected-kernels* ]]; then
        printf 'reinstall\n' >> "$sandbox/rollback.log"
        printf '%s\n' "$@" >> "$sandbox/rollback.log"
        CHROOT_TRY_RC=0
        return 0
    fi
    printf '%s\n' "$@" >> "$sandbox/apply.log"
    # Simulate the real apt apply: re-point the metapackages at the survivor.
    sed -i \
        -e 's/^Depends: linux-image-7\.1\.9\.1-tuxedo-amd64 /Depends: linux-image-7.1.8.2-tuxedo-amd64 /' \
        -e 's/^Depends: linux-headers-7\.1\.9\.1-tuxedo-amd64 /Depends: linux-headers-7.1.8.2-tuxedo-amd64 /' \
        "$fake_root/var/lib/dpkg/status"
    # Round 76 (the downgrade-path completion): the real apt apply also takes
    # the removed kernel's grouped packages out of the dpkg status, so the
    # post-apply absence proof reads the same live state.
    emulate_apply_removal linux-image-7.1.9.1-tuxedo-amd64 linux-modules-7.1.9.1-tuxedo-amd64 \
        linux-headers-7.1.9.1-tuxedo-amd64 linux-headers-7.1.9.1-common-tuxedo
    CHROOT_TRY_RC=0
    CHROOT_TRY_OUTPUT=''
    return 0
}
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
status_line="$(apt_kernel_cleanup_stage)"
grep -q '^Repair change status kernels:remove-newest: changed$' <<<"$status_line" \
    || fail "metapackage downgrade must report changed (got: $status_line)"
grep -q 'linux-image-tuxedo=7.1.8.2.3' "$sandbox/apply.log" \
    || fail 'the downgrade apply must re-point the image metapackage at the survivor pinning version'
grep -q 'linux-headers-tuxedo-amd64=7.1.8.2.3' "$sandbox/apply.log" \
    || fail 'the downgrade apply must re-point the headers metapackage'
grep -q 'linux-image-7.1.9.1-tuxedo-amd64-' "$sandbox/apply.log" \
    || fail 'the downgrade apply must remove the newest kernel versioned package (trailing -)'
if grep -q 'linux-image-7.1.8.2-tuxedo-amd64' "$sandbox/apply.log"; then
    fail 'the protected surviving kernel package must never be in the removal/install list'
fi
[[ ! -s "$sandbox/rollback.log" ]] || fail 'no rollback must run on a clean metapackage downgrade'

# ---- Round 80 (the no-downgrade cascade — the user's host): the metas -------
# pin ONLY the removed newest kernel with no survivor-pinning available
# version.  The pre-round-80 shape refused; the round-80 cascade-class
# extension APPLIES the removal with the cascade-removal of the metas (they
# belong to the removed kernel's lineage).  The completion must prove the
# WHOLE lineage absent — the versioned packages, the module tree, the
# headers, the metas AND the removed kernel's DKMS trees — while the
# survivor's packages and its DKMS state survive.
write_tuxedo_fixture
FAKE_RUNNING=7.1.9.1-tuxedo-amd64
recollect_kernel_inventory
KERNEL_REMOVE_MODE=newest
KERNEL_STAGE_STATUS_KEY="kernels:remove-newest"
# The removed kernel's DKMS residue (the dirty "Differences between built and
# installed modules" class) + the survivor's healthy DKMS state.
mkdir -p "$fake_root/var/lib/dkms/nvidia-current-open/560.0/7.1.9.1-tuxedo-amd64" \
         "$fake_root/var/lib/dkms/nvidia-current-open/560.0/source" \
         "$fake_root/var/lib/dkms/zfs/2.2.6/7.1.8.2-tuxedo-amd64" \
         "$fake_root/var/lib/dkms/zfs/2.2.6/source"
touch "$fake_root/var/lib/dkms/nvidia-current-open/560.0/7.1.9.1-tuxedo-amd64/dkms.conf" \
      "$fake_root/var/lib/dkms/zfs/2.2.6/7.1.8.2-tuxedo-amd64/dkms.conf"
: > "$sandbox/apply.log"
: > "$sandbox/rollback.log"
run_selected_chroot() {
    local arg joined
    local -a cmd=()
    for arg in "$@"; do cmd+=("$arg"); done
    joined="${cmd[*]}"
    case "$joined" in
        *" remove --purge"*"linux-image-tuxedo"*)
            # The round-80 cascade-only transaction simulation: the removal
            # candidates + the cascade-removal metapackages.
            printf 'Remv linux-image-7.1.9.1-tuxedo-amd64 [7.1.9.1]\n'
            printf 'Remv linux-modules-7.1.9.1-tuxedo-amd64 [7.1.9.1]\n'
            printf 'Remv linux-headers-7.1.9.1-tuxedo-amd64 [7.1.9.1]\n'
            printf 'Remv linux-headers-7.1.9.1-common-tuxedo [7.1.9.1]\n'
            printf 'Remv linux-image-tuxedo [7.1.9.1.2]\n'
            printf 'Remv linux-headers-tuxedo-amd64 [7.1.9.1.2]\n'
            printf '0 upgraded, 0 newly installed, 6 to remove and 0 not upgraded.\n'
            ;;
        *" apt-get -s -o Debug::NoLocking=1 remove --purge"*)
            # The FIRST simulation: the plain removal proposes the cascade.
            printf 'Remv linux-image-7.1.9.1-tuxedo-amd64 [7.1.9.1]\n'
            printf 'Remv linux-modules-7.1.9.1-tuxedo-amd64 [7.1.9.1]\n'
            printf 'Remv linux-headers-7.1.9.1-tuxedo-amd64 [7.1.9.1]\n'
            printf 'Remv linux-headers-7.1.9.1-common-tuxedo [7.1.9.1]\n'
            printf 'Remv linux-image-tuxedo [7.1.9.1.2]\n'
            printf 'Remv linux-headers-tuxedo-amd64 [7.1.9.1.2]\n'
            printf '0 upgraded, 0 newly installed, 6 to remove and 0 not upgraded.\n'
            ;;
        *" apt-cache madison linux-image-tuxedo"*)
            printf 'linux-image-tuxedo | 7.1.9.1.2 | https://deb.tuxedocomputers.com jammy/main amd64 Packages\n'
            ;;
        *" apt-cache madison linux-headers-tuxedo-amd64"*)
            printf 'linux-headers-tuxedo-amd64 | 7.1.9.1.2 | https://deb.tuxedocomputers.com jammy/main amd64 Packages\n'
            ;;
    esac
    return 0
}
run_chroot_try_display() {
    local label="$1"; shift
    if [[ "$label" == *reinstall-protected-kernels* ]]; then
        printf 'reinstall\n' >> "$sandbox/rollback.log"
        printf '%s\n' "$@" >> "$sandbox/rollback.log"
        CHROOT_TRY_RC=0
        return 0
    fi
    printf '%s\n' "$@" >> "$sandbox/apply.log"
    # The real apt apply takes the removed kernel's grouped packages AND the
    # cascade metapackages out of the dpkg status.
    emulate_apply_removal linux-image-7.1.9.1-tuxedo-amd64 linux-modules-7.1.9.1-tuxedo-amd64 \
        linux-headers-7.1.9.1-tuxedo-amd64 linux-headers-7.1.9.1-common-tuxedo \
        linux-image-tuxedo linux-headers-tuxedo-amd64
    # The real prerm/dkms hooks also take the removed kernel's DKMS trees —
    # the fixture's apply mirrors that for the absence proof below.
    rm -rf "$fake_root/var/lib/dkms/nvidia-current-open/560.0/7.1.9.1-tuxedo-amd64"
    CHROOT_TRY_RC=0
    CHROOT_TRY_OUTPUT=''
    return 0
}
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
status_line="$(apt_kernel_cleanup_stage)"
grep -q '^Repair change status kernels:remove-newest: changed$' <<<"$status_line" \
    || fail "the no-downgrade cascade must APPLY and report changed (got: $status_line)"
grep -q 'linux-image-tuxedo' "$sandbox/apply.log" \
    || fail 'the cascade-removal metapackage must be in the removal list'
if grep -q '7.1.8.2-tuxedo-amd64' "$sandbox/apply.log"; then
    fail 'the surviving kernel must never appear in the removal list'
fi
# The whole lineage is absent (the completion's proven absence contract).
target_dpkg_package_installed linux-image-7.1.9.1-tuxedo-amd64 \
    && fail 'the removed image package must be gone'
target_dpkg_package_installed linux-image-tuxedo \
    && fail 'the cascade-removal image metapackage must be gone'
target_dpkg_package_installed linux-headers-tuxedo-amd64 \
    && fail 'the cascade-removal headers metapackage must be gone'
target_dpkg_package_installed linux-image-7.1.8.2-tuxedo-amd64 \
    || fail 'the surviving image package must remain installed'
target_dpkg_package_installed linux-headers-7.1.8.2-tuxedo-amd64 \
    || fail 'the surviving headers package must remain installed'
# The removed kernel's DKMS lineage is gone; the survivor's DKMS state survives.
[[ ! -d "$fake_root/var/lib/dkms/nvidia-current-open/560.0/7.1.9.1-tuxedo-amd64" ]] \
    || fail 'the removed kernel DKMS tree must be swept'
[[ -d "$fake_root/var/lib/dkms/zfs/2.2.6/7.1.8.2-tuxedo-amd64" ]] \
    || fail 'the surviving kernel DKMS tree must survive the sweep'
[[ ! -s "$sandbox/rollback.log" ]] || fail 'no rollback must run on a clean cascade removal'
# The menu-annotation probe stays silent on this (applyable) shape.
[[ -z "$(apt_kernel_remove_newest_refusal_reason 7.1.9.1-tuxedo-amd64)" ]] \
    || fail 'the refusal probe must stay silent when the cascade applies'
KERNEL_REMOVE_MODE=""

# ---- Round 82 deferral (plan-0.2.33 H5): the forceful completion freshening --
# The forceful completion's absence proof re-derives the removed version's
# grouped package set from the THEN-CURRENT state (the same live probe the
# plan uses — never the session cache alone):
#   (a) positive control — the apply dies on the UNRELATED zfs-dkms postinst
#       (dpkg exit 100) after taking the removed kernel; the completion proves
#       the whole lineage absent and reports the honest `changed` naming the
#       unrelated broken package;
#   (b) the mid-session drill — a versioned support package of the removed
#       kernel APPEARS between the plan and the completion (the apply stub
#       appends it, the half-configured-headers class), so the FRESH proof
#       must see it and fail closed — never a stale-proof `changed`.
write_tuxedo_fixture
FAKE_RUNNING=7.1.9.1-tuxedo-amd64
recollect_kernel_inventory
KERNEL_REMOVE_MODE=newest
KERNEL_STAGE_STATUS_KEY="kernels:remove-newest"
# The removed kernel's DKMS residue (the prerm-hooks-never-fired shape) — the
# forceful completion's zombie cleanup must sweep it; the survivor's survives.
mkdir -p "$fake_root/var/lib/dkms/nvidia-current-open/560.0/7.1.9.1-tuxedo-amd64" \
         "$fake_root/var/lib/dkms/zfs/2.2.6/7.1.8.2-tuxedo-amd64"
touch "$fake_root/var/lib/dkms/nvidia-current-open/560.0/7.1.9.1-tuxedo-amd64/dkms.conf" \
      "$fake_root/var/lib/dkms/zfs/2.2.6/7.1.8.2-tuxedo-amd64/dkms.conf"
# The forceful path's dpkg-record purge reconcile now runs through the
# scoped run_selected_chroot channel (the H10 fix — never a bare host
# dpkg); the bare-dpkg guard below stays as defense-in-depth so the
# harness can never touch the host dpkg database.
dpkg() { return 0; }
: > "$sandbox/apply.log"
: > "$sandbox/rollback.log"
run_selected_chroot() {
    local arg joined
    local -a cmd=()
    for arg in "$@"; do cmd+=("$arg"); done
    joined="${cmd[*]}"
    case "$joined" in
        *" apt-get -s -o Debug::NoLocking=1 remove --purge"*)
            printf 'Remv linux-image-7.1.9.1-tuxedo-amd64 [7.1.9.1]\n'
            printf 'Remv linux-modules-7.1.9.1-tuxedo-amd64 [7.1.9.1]\n'
            printf 'Remv linux-headers-7.1.9.1-tuxedo-amd64 [7.1.9.1]\n'
            printf 'Remv linux-headers-7.1.9.1-common-tuxedo [7.1.9.1]\n'
            printf 'Remv linux-image-tuxedo [7.1.9.1.2]\n'
            printf 'Remv linux-headers-tuxedo-amd64 [7.1.9.1.2]\n'
            printf '0 upgraded, 0 newly installed, 6 to remove and 0 not upgraded.\n'
            ;;
        *" apt-cache madison linux-image-tuxedo"*)
            printf 'linux-image-tuxedo | 7.1.9.1.2 | https://deb.tuxedocomputers.com jammy/main amd64 Packages\n'
            ;;
        *" apt-cache madison linux-headers-tuxedo-amd64"*)
            printf 'linux-headers-tuxedo-amd64 | 7.1.9.1.2 | https://deb.tuxedocomputers.com jammy/main amd64 Packages\n'
            ;;
    esac
    return 0
}
run_chroot_try_display() {
    local label="$1"; shift
    if [[ "$label" == *reinstall-protected-kernels* ]]; then
        printf 'reinstall\n' >> "$sandbox/rollback.log"
        printf '%s\n' "$@" >> "$sandbox/rollback.log"
        CHROOT_TRY_RC=0
        return 0
    fi
    printf '%s\n' "$@" >> "$sandbox/apply.log"
    # The interrupted apt apply DID take the removed kernel's grouped
    # packages + the cascade metapackages, then died on the unrelated
    # zfs-dkms postinst (the round-60 dpkg exit-100 class).
    emulate_apply_removal linux-image-7.1.9.1-tuxedo-amd64 linux-modules-7.1.9.1-tuxedo-amd64 \
        linux-headers-7.1.9.1-tuxedo-amd64 linux-headers-7.1.9.1-common-tuxedo \
        linux-image-tuxedo linux-headers-tuxedo-amd64
    CHROOT_TRY_RC=100
    CHROOT_TRY_OUTPUT=$'dpkg: error processing package zfs-dkms (--configure):\n dependency problems - leaving unconfigured\nErrors were encountered while processing:\n zfs-dkms'
    return 0
}
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
status_line="$(apt_kernel_cleanup_stage)"
grep -q '^Repair change status kernels:remove-newest: changed|reason:kernel-removal-completed' <<<"$status_line" \
    || fail "the forceful completion must report changed with the unrelated-broken reason (got: $status_line)"
grep -q 'zfs-dkms' <<<"$status_line" \
    || fail 'the forceful completion must name the unrelated broken package'
target_dpkg_package_installed linux-image-7.1.9.1-tuxedo-amd64 \
    && fail 'the forcefully removed image package must be gone'
target_dpkg_package_installed linux-image-tuxedo \
    && fail 'the cascade-removal image metapackage must be gone'
target_dpkg_package_installed linux-image-7.1.8.2-tuxedo-amd64 \
    || fail 'the surviving image package must remain installed'
[[ ! -d "$fake_root/usr/lib/modules/7.1.9.1-tuxedo-amd64" ]] \
    || fail 'the forceful completion must sweep the removed module tree'
[[ ! -d "$fake_root/var/lib/dkms/nvidia-current-open/560.0/7.1.9.1-tuxedo-amd64" ]] \
    || fail 'the forceful completion must sweep the removed kernel DKMS tree'
[[ -d "$fake_root/var/lib/dkms/zfs/2.2.6/7.1.8.2-tuxedo-amd64" ]] \
    || fail 'the surviving kernel DKMS tree must survive the forceful sweep'

# (b) the mid-session drill: the SAME shape, but a versioned support package
# of the removed kernel appears between the plan and the completion.
write_tuxedo_fixture
FAKE_RUNNING=7.1.9.1-tuxedo-amd64
recollect_kernel_inventory
KERNEL_REMOVE_MODE=newest
KERNEL_STAGE_STATUS_KEY="kernels:remove-newest"
: > "$sandbox/apply.log"
: > "$sandbox/rollback.log"
run_selected_chroot() {
    local arg joined
    local -a cmd=()
    for arg in "$@"; do cmd+=("$arg"); done
    joined="${cmd[*]}"
    case "$joined" in
        *" apt-get -s -o Debug::NoLocking=1 remove --purge"*)
            printf 'Remv linux-image-7.1.9.1-tuxedo-amd64 [7.1.9.1]\n'
            printf 'Remv linux-modules-7.1.9.1-tuxedo-amd64 [7.1.9.1]\n'
            printf 'Remv linux-headers-7.1.9.1-tuxedo-amd64 [7.1.9.1]\n'
            printf 'Remv linux-headers-7.1.9.1-common-tuxedo [7.1.9.1]\n'
            printf 'Remv linux-image-tuxedo [7.1.9.1.2]\n'
            printf 'Remv linux-headers-tuxedo-amd64 [7.1.9.1.2]\n'
            printf '0 upgraded, 0 newly installed, 6 to remove and 0 not upgraded.\n'
            ;;
        *" apt-cache madison linux-image-tuxedo"*)
            printf 'linux-image-tuxedo | 7.1.9.1.2 | https://deb.tuxedocomputers.com jammy/main amd64 Packages\n'
            ;;
        *" apt-cache madison linux-headers-tuxedo-amd64"*)
            printf 'linux-headers-tuxedo-amd64 | 7.1.9.1.2 | https://deb.tuxedocomputers.com jammy/main amd64 Packages\n'
            ;;
    esac
    return 0
}
run_chroot_try_display() {
    local label="$1"; shift
    if [[ "$label" == *reinstall-protected-kernels* ]]; then
        printf 'reinstall\n' >> "$sandbox/rollback.log"
        printf '%s\n' "$@" >> "$sandbox/rollback.log"
        CHROOT_TRY_RC=0
        return 0
    fi
    printf '%s\n' "$@" >> "$sandbox/apply.log"
    emulate_apply_removal linux-image-7.1.9.1-tuxedo-amd64 linux-modules-7.1.9.1-tuxedo-amd64 \
        linux-headers-7.1.9.1-tuxedo-amd64 linux-headers-7.1.9.1-common-tuxedo \
        linux-image-tuxedo linux-headers-tuxedo-amd64
    # The mid-session change (the apply window): a versioned support package
    # of the kernel being removed appears AFTER the plan was built — it is in
    # the live database only, never the cached inventory grouping.
    cat >> "$fake_root/var/lib/dpkg/status" <<'STATUS'

Package: linux-base-7.1.9.1-tuxedo-amd64
Version: 7.1.9.1
Status: install ok installed

STATUS
    CHROOT_TRY_RC=100
    CHROOT_TRY_OUTPUT=$'dpkg: error processing package zfs-dkms (--configure):\n dependency problems - leaving unconfigured\nErrors were encountered while processing:\n zfs-dkms'
    return 0
}
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
set +e
status_line="$(apt_kernel_cleanup_stage 2>&1)"
stage_rc=$?
set -e
[[ "$stage_rc" -ne 0 ]] || fail 'the mid-session package must fail the forceful completion closed'
if grep -q '^Repair change status kernels:remove-newest: changed' <<<"$status_line"; then
    fail "the forceful completion must never report a stale-proof changed (got: $status_line)"
fi
grep -q 'Kernel removal failed with exit code 100' <<<"$status_line" \
    || fail "the mid-session drill must fail the removal honestly (got: $status_line)"
target_dpkg_package_installed linux-base-7.1.9.1-tuxedo-amd64 \
    || fail 'the mid-session package must still be present (nothing purged it behind the refusal)'
unset -f dpkg
KERNEL_REMOVE_MODE=""

# ---- Round 80 (the genuine mixed-pins refusal + the annotation) --------------
# A managed metapackage pinning BOTH the removed newest kernel AND a
# surviving kernel with no re-point available must still refuse — the honest
# named reason, without the trailing-comma artifact, and the menu probe must
# predict the refusal so the menu annotates instead of re-offering.
write_mixed_pins_fixture
FAKE_RUNNING=7.1.9.1-tuxedo-amd64
recollect_kernel_inventory
KERNEL_REMOVE_MODE=newest
KERNEL_STAGE_STATUS_KEY="kernels:remove-newest"
run_selected_chroot() {
    local arg joined
    local -a cmd=()
    for arg in "$@"; do cmd+=("$arg"); done
    joined="${cmd[*]}"
    case "$joined" in
        *" apt-get -s -o Debug::NoLocking=1 remove --purge"*)
            printf 'Remv linux-image-7.1.9.1-tuxedo-amd64 [7.1.9.1]\n'
            printf 'Remv linux-modules-7.1.9.1-tuxedo-amd64 [7.1.9.1]\n'
            printf 'Remv linux-headers-7.1.9.1-tuxedo-amd64 [7.1.9.1]\n'
            printf 'Remv linux-headers-7.1.9.1-common-tuxedo [7.1.9.1]\n'
            printf 'Remv linux-image-tuxedo [7.1.9.1.2]\n'
            ;;
        *" apt-cache madison linux-image-tuxedo"*)
            printf 'linux-image-tuxedo | 7.1.9.1.2 | https://deb.tuxedocomputers.com jammy/main amd64 Packages\n'
            ;;
        *" apt-cache show linux-image-tuxedo=7.1.9.1.2"*)
            printf 'Package: linux-image-tuxedo\nVersion: 7.1.9.1.2\nDepends: linux-image-7.1.9.1-tuxedo-amd64 (= 7.1.9.1-1)\n'
            ;;
    esac
    return 0
}
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
status_line="$(apt_kernel_cleanup_stage)"
grep -q '^Repair change status kernels:remove-newest: unchanged|reason:managed-default-metapackage-cascade' <<<"$status_line" \
    || fail "the mixed-pins shape must fail closed with reason:managed-default-metapackage-cascade (got: $status_line)"
grep -q 'linux-image-tuxedo' <<<"$status_line" \
    || fail 'the reason must name the mixed-pins metapackage'
grep -q '7.1.8.2-tuxedo-amd64' <<<"$status_line" \
    || fail 'the reason must name the surviving kernel'
# Round 80 (the trailing-comma artifact): the single-element meta join must
# carry NO trailing comma.
if grep -q 'param:[^|]*,|param:' <<<"$status_line"; then
    fail "the cascaded-metas join must not carry a trailing comma (got: $status_line)"
fi
# The menu probe predicts the refusal (the row is annotated, the
# remove-newest offer suppressed — never a stuck re-prompt).
refusal_line="$(apt_kernel_remove_newest_refusal_reason 7.1.9.1-tuxedo-amd64)"
[[ "$refusal_line" == "refusal|linux-image-tuxedo|7.1.8.2-tuxedo-amd64" ]] \
    || fail "the refusal probe must name the mixed-pins meta and the survivor (got: ${refusal_line:-<empty>})"
[[ "$(kernel_remove_newest_refusal_words "$refusal_line")" == *"linux-image-tuxedo"* ]] \
    || fail 'the refusal annotation must carry the honest reason'
KERNEL_REMOVE_MODE=""


# ---- Round 81 (the survivor-safe sweep — the user's legacy-dir finding) ------
# A legacy/dirty dkms version dir whose name embeds the SURVIVOR kernel's
# version string (the `kernel-<survivor>-…` shape) must survive the sweep
# UNTOUCHED (the round-80 residue-drop clause removed it wholesale); a
# legacy dir naming the REMOVED kernel is lineage and goes; the mixed case
# (a survivor-named dir holding the removed kernel's subdir) drops ONLY the
# removed-kver subdir and keeps the dir.
write_tuxedo_fixture
FAKE_RUNNING=7.1.8.2-tuxedo-amd64
recollect_kernel_inventory
mkdir -p "$fake_root/var/lib/dkms/nvidia-current-open/kernel-7.1.8.2-tuxedo-amd64-x86_64" \
         "$fake_root/var/lib/dkms/nvidia-current-open/kernel-7.1.9.1-tuxedo-amd64-x86_64" \
         "$fake_root/var/lib/dkms/nvidia-current-open/kernel-7.1.8.2-tuxedo-amd64-x86_64-mixed" \
         "$fake_root/var/lib/dkms/nvidia-current-open/kernel-7.1.8.2-tuxedo-amd64-x86_64-mixed/7.1.9.1-tuxedo-amd64" \
         "$fake_root/var/lib/dkms/tuxedo-drivers/620.70.06/source"
touch "$fake_root/var/lib/dkms/nvidia-current-open/kernel-7.1.8.2-tuxedo-amd64-x86_64/dkms.conf" \
      "$fake_root/var/lib/dkms/nvidia-current-open/kernel-7.1.9.1-tuxedo-amd64-x86_64/dkms.conf" \
      "$fake_root/var/lib/dkms/nvidia-current-open/kernel-7.1.8.2-tuxedo-amd64-x86_64-mixed/dkms.conf" \
      "$fake_root/var/lib/dkms/nvidia-current-open/kernel-7.1.8.2-tuxedo-amd64-x86_64-mixed/7.1.9.1-tuxedo-amd64/dkms.conf"
apt_kernel_dkms_lineage_sweep 7.1.9.1-tuxedo-amd64
# The survivor-named legacy dir survives byte-identically (the round-81
# invariant — the round-80 clause removed this shape wholesale).
[[ -f "$fake_root/var/lib/dkms/nvidia-current-open/kernel-7.1.8.2-tuxedo-amd64-x86_64/dkms.conf" ]] \
    || fail 'the survivor-named legacy dkms dir must survive the sweep untouched'
# The removed-kernel-named legacy dir is lineage and goes.
[[ ! -d "$fake_root/var/lib/dkms/nvidia-current-open/kernel-7.1.9.1-tuxedo-amd64-x86_64" ]] \
    || fail 'the removed-kernel legacy dkms dir must be swept'
# The mixed case: only the removed-kver subdir goes, the survivor-named dir stays.
[[ -d "$fake_root/var/lib/dkms/nvidia-current-open/kernel-7.1.8.2-tuxedo-amd64-x86_64-mixed" ]] \
    || fail 'the mixed survivor-named legacy dir must survive'
[[ ! -d "$fake_root/var/lib/dkms/nvidia-current-open/kernel-7.1.8.2-tuxedo-amd64-x86_64-mixed/7.1.9.1-tuxedo-amd64" ]] \
    || fail 'only the removed-kver subdir inside the survivor-named dir may go'
[[ -f "$fake_root/var/lib/dkms/nvidia-current-open/kernel-7.1.8.2-tuxedo-amd64-x86_64-mixed/dkms.conf" ]] \
    || fail 'the mixed survivor-named dir content must survive'
# A neutral module version dir with only build/source children drops (the
# round-80 clause, now with the exact kernel-dir predicate — build/source
# never block it).
[[ ! -d "$fake_root/var/lib/dkms/tuxedo-drivers/620.70.06" ]] \
    || fail 'a version dir with only source/build children must drop when no kernel-version child remains'

# ===========================================================================
# Round 82 (the stale-evidence removal-plan fix — the round-81b user finding):
# the removal plan + the protected-set validator derive from the THEN-CURRENT
# package state, never the stale cached baseline.
# ===========================================================================
# Re-source the helper to restore the real repair_kernel_remove_newest (the
# reprompt drill above replaced it with a no-op stub), then re-establish the
# Debian/APT harness environment.
source <(sed '/^main "$@"/d' "$HELPER")
trap cleanup_sandbox EXIT
TARGET_ROOT="$fake_root"
RUNNING_HOST_MODE=0
SESSION_DIR="$sandbox/session"
SESSION_LOG="$sandbox/session.log"
mkdir -p "$SESSION_DIR"
: > "$SESSION_LOG"
DPKG_PATH_OWNER_INDEX=""
rearm_preflight_stub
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
running_kernel_version() { printf '%s\n' "${FAKE_RUNNING-7.2.13+tux.1.1-tuxedo-amd64}"; }

# ---- Round 82 end-to-end: the stale baseline + the mid-session headers ------
# The cached baseline is collected BEFORE the headers exist (the stale plan:
# image/binary/modules for the newest), then the half-configured headers
# appear mid-session (the round-81b flow).  remove-newest must STILL plan and
# apply the FULL set (the fresh re-derivation + the lineage acceptance) with
# no protected-refusal, while the survivor's packages stay protected.
write_stale_headers_fixture
FAKE_RUNNING=7.2.13+tux.1.1-tuxedo-amd64
recollect_kernel_inventory
[[ "$KERNEL_LATEST" == 7.3.5+tux.1.2-txos-amd64 ]] || fail "round-82 latest kernel: $KERNEL_LATEST"
baseline_text="$(diagnostic_kernel_inventory || true)"
# The stale baseline's newest-kernel plan carries NO headers.
grep '^Kernel installed: 7.3.5+tux.1.2-txos-amd64 ' <<<"$baseline_text" \
    | grep -q 'linux-binary-7.3.5+tux.1.2-txos-amd64' \
    || fail 'the stale baseline must carry the newest kernel binary package'
grep '^Kernel installed: 7.3.5+tux.1.2-txos-amd64 ' <<<"$baseline_text" \
    | grep -q 'linux-headers-7.3.5' \
    && fail 'the stale baseline must NOT yet carry the newest headers'
KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
# The mid-session mutation: the half-configured headers appeared.
r82_add_half_configured_headers
: > "$sandbox/apply.log"
: > "$sandbox/rollback.log"
run_selected_chroot() {
    local arg joined
    local -a cmd=()
    for arg in "$@"; do cmd+=("$arg"); done
    joined="${cmd[*]}"
    case "$joined" in
        *" apt-get -s -o Debug::NoLocking=1 remove --purge"*)
            printf 'Reading package lists...\n'
            printf 'Remv linux-image-7.3.5+tux.1.2-txos-amd64 [7.3.5+tux.1.2]\n'
            printf 'Remv linux-binary-7.3.5+tux.1.2-txos-amd64 [7.3.5+tux.1.2]\n'
            printf 'Remv linux-base-7.3.5+tux.1.2-txos-amd64 [7.3.5+tux.1.2]\n'
            printf 'Remv linux-modules-7.3.5+tux.1.2-txos-amd64 [7.3.5+tux.1.2]\n'
            printf 'Remv linux-headers-7.3.5+tux.1.2-txos-amd64 [7.3.5+tux.1.2]\n'
            printf 'Remv linux-headers-7.3.5+tux.1.2-common-txos [7.3.5+tux.1.2]\n'
            printf 'Remv linux-image-tuxedo [7.3.5+tux.1.2.2]\n'
            printf 'Remv linux-headers-tuxedo-amd64 [7.3.5+tux.1.2.2]\n'
            printf '0 upgraded, 0 newly installed, 8 to remove and 0 not upgraded.\n'
            ;;
        *" apt-cache madison linux-image-tuxedo"*)
            printf 'linux-image-tuxedo | 7.3.5+tux.1.2.2 | https://deb.tuxedocomputers.com jammy/main amd64 Packages\n'
            printf 'linux-image-tuxedo | 7.2.13+tux.1.1.2 | https://deb.tuxedocomputers.com jammy/main amd64 Packages\n'
            ;;
        *" apt-cache show linux-image-tuxedo=7.3.5+tux.1.2.2"*)
            printf 'Package: linux-image-tuxedo\nVersion: 7.3.5+tux.1.2.2\nDepends: linux-image-7.3.5+tux.1.2-txos-amd64 (= 7.3.5+tux.1.2-1)\n'
            ;;
        *" apt-cache show linux-image-tuxedo=7.2.13+tux.1.1.2"*)
            printf 'Package: linux-image-tuxedo\nVersion: 7.2.13+tux.1.1.2\nDepends: linux-image-7.2.13+tux.1.1-tuxedo-amd64 (= 7.2.13+tux.1.1-1)\n'
            ;;
        *" apt-cache madison linux-headers-tuxedo-amd64"*)
            printf 'linux-headers-tuxedo-amd64 | 7.3.5+tux.1.2.2 | https://deb.tuxedocomputers.com jammy/main amd64 Packages\n'
            printf 'linux-headers-tuxedo-amd64 | 7.2.13+tux.1.1.2 | https://deb.tuxedocomputers.com jammy/main amd64 Packages\n'
            ;;
        *" apt-cache show linux-headers-tuxedo-amd64=7.3.5+tux.1.2.2"*)
            printf 'Package: linux-headers-tuxedo-amd64\nVersion: 7.3.5+tux.1.2.2\nDepends: linux-headers-7.3.5+tux.1.2-txos-amd64 (= 7.3.5+tux.1.2-1)\n'
            ;;
        *" apt-cache show linux-headers-tuxedo-amd64=7.2.13+tux.1.1.2"*)
            printf 'Package: linux-headers-tuxedo-amd64\nVersion: 7.2.13+tux.1.1.2\nDepends: linux-headers-7.2.13+tux.1.1-tuxedo-amd64 (= 7.2.13+tux.1.1-1)\n'
            ;;
        *" apt-get -s -o Debug::NoLocking=1 --allow-downgrades install"*)
            printf 'Reading package lists...\n'
            printf 'Inst linux-image-tuxedo [7.3.5+tux.1.2.2] (7.2.13+tux.1.1.2 jammy [amd64])\n'
            printf 'Inst linux-headers-tuxedo-amd64 [7.3.5+tux.1.2.2] (7.2.13+tux.1.1.2 jammy [amd64])\n'
            printf 'Remv linux-image-7.3.5+tux.1.2-txos-amd64 [7.3.5+tux.1.2]\n'
            printf 'Remv linux-binary-7.3.5+tux.1.2-txos-amd64 [7.3.5+tux.1.2]\n'
            printf 'Remv linux-base-7.3.5+tux.1.2-txos-amd64 [7.3.5+tux.1.2]\n'
            printf 'Remv linux-modules-7.3.5+tux.1.2-txos-amd64 [7.3.5+tux.1.2]\n'
            printf 'Remv linux-headers-7.3.5+tux.1.2-txos-amd64 [7.3.5+tux.1.2]\n'
            printf 'Remv linux-headers-7.3.5+tux.1.2-common-txos [7.3.5+tux.1.2]\n'
            printf '2 upgraded, 0 newly installed, 6 to remove and 0 not upgraded.\n'
            ;;
    esac
    return 0
}
run_chroot_try_display() {
    local label="$1"; shift
    if [[ "$label" == *reinstall-protected-kernels* ]]; then
        printf 'reinstall\n' >> "$sandbox/rollback.log"
        printf '%s\n' "$@" >> "$sandbox/rollback.log"
        CHROOT_TRY_RC=0
        return 0
    fi
    CHROOT_TRY_RC=0
    CHROOT_TRY_OUTPUT=''
    printf '%s\n' "$@" >> "$sandbox/apply.log"
    # Simulate the real apt apply: re-point the metapackages at the survivor
    # and take the removed kernel's whole grouped package set out of the
    # dpkg status (the round-76 apply emulation).
    sed -i \
        -e 's/^Depends: linux-image-7\.3\.5+tux\.1\.2-txos-amd64 /Depends: linux-image-7.2.13+tux.1.1-tuxedo-amd64 /' \
        -e 's/^Depends: linux-headers-7\.3\.5+tux\.1\.2-txos-amd64 /Depends: linux-headers-7.2.13+tux.1.1-tuxedo-amd64 /' \
        "$fake_root/var/lib/dpkg/status"
    emulate_apply_removal linux-image-7.3.5+tux.1.2-txos-amd64 linux-binary-7.3.5+tux.1.2-txos-amd64 \
        linux-base-7.3.5+tux.1.2-txos-amd64 linux-modules-7.3.5+tux.1.2-txos-amd64 \
        linux-headers-7.3.5+tux.1.2-txos-amd64 linux-headers-7.3.5+tux.1.2-common-txos
    return 0
}
INITRAMFS_STUB_RAN=0
adaptive_initramfs_repair() { INITRAMFS_STUB_RAN=1; }
adaptive_grub_stage() { :; }
adaptive_extlinux_repair() { :; }
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
# Run in the current shell (not a command substitution) so the post-removal
# baseline drop propagates back for the assertion below.
repair_kernel_remove_newest > "$sandbox/r82-status.txt" 2>&1
r82_status="$(cat "$sandbox/r82-status.txt")"
grep -q '^Repair change status kernels:remove-newest: changed$' <<<"$r82_status" \
    || fail "the stale-evidence remove-newest must APPLY and report changed (got: $(grep 'Repair change status' <<<"$r82_status" || true))"
! grep -q 'failed Boot Bitch kernel safety checks' <<<"$r82_status" \
    || fail 'the stale-evidence removal must not hit the protected-set refusal'
# The FULL grouped set was planned and applied — the mid-session headers
# included, the survivor's packages never touched.
for r82_pkg in linux-image-7.3.5+tux.1.2-txos-amd64 linux-binary-7.3.5+tux.1.2-txos-amd64 \
    linux-base-7.3.5+tux.1.2-txos-amd64 linux-modules-7.3.5+tux.1.2-txos-amd64 \
    linux-headers-7.3.5+tux.1.2-txos-amd64 linux-headers-7.3.5+tux.1.2-common-txos; do
    grep -q "$r82_pkg" "$sandbox/apply.log" \
        || fail "the fresh removal plan must carry $r82_pkg (got: $(tr '\n' ' ' < "$sandbox/apply.log"))"
done
if grep -q '7.2.13+tux.1.1-tuxedo-amd64' "$sandbox/apply.log"; then
    fail "a surviving kernel package leaked into the removal list: $(tr '\n' ' ' < "$sandbox/apply.log")"
fi
[[ ! -s "$sandbox/rollback.log" ]] || fail 'no rollback must run on the clean stale-evidence removal'
# The whole lineage is absent; the survivor + the downgraded metas survive.
target_dpkg_package_installed linux-headers-7.3.5+tux.1.2-txos-amd64 \
    && fail 'the removed half-configured headers package must be gone'
target_dpkg_package_installed linux-headers-7.3.5+tux.1.2-common-txos \
    && fail 'the removed common headers package must be gone'
target_dpkg_package_installed linux-image-7.2.13+tux.1.1-tuxedo-amd64 \
    || fail 'the surviving image package must remain installed'
target_dpkg_package_installed linux-headers-7.2.13+tux.1.1-tuxedo-amd64 \
    || fail 'the surviving headers package must remain installed'
target_dpkg_package_installed linux-image-tuxedo \
    || fail 'the downgraded image metapackage must remain installed'
apt_kernel_metapackage_pins_kernel linux-image-tuxedo 7.2.13+tux.1.1-tuxedo-amd64 \
    || fail 'the downgraded image metapackage must pin the survivor'
[[ -z "$KERNEL_BASELINE_B64" ]] || fail 'remove-newest must drop the cached baseline after the removal'

# ---- Round 82 lineage acceptance (the validator fallback) --------------------
# With NO plan array and only the removal-lineage set, the validators accept a
# versioned kernel package of the kernel being removed (the half-configured
# headers class) and refuse the survivor's packages, a managed metapackage and
# an essential — the genuine protected set keeps its protection.
KERNEL_REMOVAL_PLAN_PKGS=()
KERNEL_LATEST_PKGS=()
KERNEL_REMOVABLE_PKGS=()
KERNEL_REMOVAL_LINEAGE_VERSIONS=(7.3.5+tux.1.2-txos-amd64)
KERNEL_INVENTORY_VERSIONS=(7.2.13+tux.1.1-tuxedo-amd64 7.3.5+tux.1.2-txos-amd64)
KERNEL_INVENTORY_PKGS=()
KERNEL_LATEST=7.3.5+tux.1.2-txos-amd64
KERNEL_REMOVE_MODE=newest
r82_inst=$'Inst linux-image-tuxedo [7.3.5+tux.1.2.2] (7.2.13+tux.1.1.2 jammy [amd64])\nInst linux-headers-tuxedo-amd64 [7.3.5+tux.1.2.2] (7.2.13+tux.1.1.2 jammy [amd64])\n'
apt_kernel_managed_downgrade_is_safe "$r82_inst"$'Remv linux-image-7.3.5+tux.1.2-txos-amd64 [7.3.5+tux.1.2]\nRemv linux-headers-7.3.5+tux.1.2-txos-amd64 [7.3.5+tux.1.2]\nRemv linux-headers-7.3.5+tux.1.2-common-txos [7.3.5+tux.1.2]\n0 upgraded, 0 newly installed, 3 to remove and 0 not upgraded.' \
    "7.2.13+tux.1.1-tuxedo-amd64" "" \
    "linux-image-tuxedo=7.2.13+tux.1.1.2" "linux-headers-tuxedo-amd64=7.2.13+tux.1.1.2" \
    || fail 'the downgrade validator must accept the removed kernel headers as removal lineage'
apt_kernel_managed_downgrade_is_safe "$r82_inst"$'Remv linux-headers-7.2.13+tux.1.1-tuxedo-amd64 [7.2.13+tux.1.1]\n0 upgraded, 0 newly installed, 1 to remove and 0 not upgraded.' \
    "7.2.13+tux.1.1-tuxedo-amd64" "" \
    "linux-image-tuxedo=7.2.13+tux.1.1.2" "linux-headers-tuxedo-amd64=7.2.13+tux.1.1.2" \
    && fail 'the downgrade validator must refuse the survivor arch headers'
apt_kernel_managed_downgrade_is_safe "$r82_inst"$'Remv linux-headers-7.2.13+tux.1.1-common-tuxedo [7.2.13+tux.1.1]\n0 upgraded, 0 newly installed, 1 to remove and 0 not upgraded.' \
    "7.2.13+tux.1.1-tuxedo-amd64" "" \
    "linux-image-tuxedo=7.2.13+tux.1.1.2" "linux-headers-tuxedo-amd64=7.2.13+tux.1.1.2" \
    && fail 'the downgrade validator must refuse the survivor common headers'
apt_kernel_managed_downgrade_is_safe "$r82_inst"$'Remv linux-image-tuxedo [7.3.5+tux.1.2.2]\n0 upgraded, 0 newly installed, 1 to remove and 0 not upgraded.' \
    "7.2.13+tux.1.1-tuxedo-amd64" "" \
    "linux-image-tuxedo=7.2.13+tux.1.1.2" "linux-headers-tuxedo-amd64=7.2.13+tux.1.1.2" \
    && fail 'the downgrade validator must refuse the managed metapackage'
# The plain validator mirrors the lineage acceptance + the refusals.
apt_kernel_removal_is_safe $'Remv linux-headers-7.3.5+tux.1.2-txos-amd64 [7.3.5+tux.1.2]\nRemv linux-headers-7.3.5+tux.1.2-common-txos [7.3.5+tux.1.2]' \
    || fail 'the plain validator must accept the removed kernel headers as removal lineage'
apt_kernel_removal_is_safe 'Remv linux-headers-7.2.13+tux.1.1-tuxedo-amd64 [7.2.13+tux.1.1]' \
    && fail 'the plain validator must refuse the survivor arch headers'
apt_kernel_removal_is_safe 'Remv linux-headers-7.2.13+tux.1.1-common-tuxedo [7.2.13+tux.1.1]' \
    && fail 'the plain validator must refuse the survivor common headers'
apt_kernel_removal_is_safe 'Remv linux-image-tuxedo [7.3.5+tux.1.2.2]' \
    && fail 'the plain validator must refuse the managed metapackage'
apt_kernel_removal_is_safe 'Remv systemd [255]' \
    && fail 'the plain validator must refuse protected essentials'
# The survivor-prefix guard: a same-series survivor keeps the shared common
# header protected (it belongs to every flavour of that series).
KERNEL_INVENTORY_VERSIONS=(7.2.13+tux.1.1-tuxedo-amd64 7.3.5+tux.1.2-tuxedo-amd64 7.3.5+tux.1.2-txos-amd64)
apt_kernel_removal_is_safe 'Remv linux-headers-7.3.5+tux.1.2-common-txos [7.3.5+tux.1.2]' \
    && fail 'a shared-series common header must stay protected while a survivor shares the series'
KERNEL_INVENTORY_VERSIONS=(7.2.13+tux.1.1-tuxedo-amd64 7.3.5+tux.1.2-txos-amd64)
KERNEL_REMOVAL_LINEAGE_VERSIONS=()
KERNEL_REMOVE_MODE=""
KERNEL_LATEST=""
KERNEL_INVENTORY_PKGS=()

# ---- Round 82 per-attempt re-plan (the after-refusal re-derivation) ---------
# The same stale baseline plans differently as the LIVE package state changes
# between attempts: attempt 1 (headers absent) plans the 3 baseline packages;
# attempt 2 (the headers appeared mid-session) plans all 6 — the plan is
# re-derived fresh on EVERY attempt, never memoized from the cached baseline.
write_stale_headers_fixture
FAKE_RUNNING=7.2.13+tux.1.1-tuxedo-amd64
recollect_kernel_inventory
baseline_text="$(diagnostic_kernel_inventory || true)"
KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
parse_cached_kernel_inventory
KERNEL_REMOVE_MODE=newest
KERNEL_STAGE_STATUS_KEY="kernels:remove-newest"
: > "$sandbox/r82-sim-args.log"
run_selected_chroot() {
    local arg joined
    local -a cmd=()
    for arg in "$@"; do cmd+=("$arg"); done
    joined="${cmd[*]}"
    case "$joined" in
        *" apt-get -s -o Debug::NoLocking=1 remove --purge"*)
            printf '%s\n' "$joined" >> "$sandbox/r82-sim-args.log"
            printf 'Reading package lists...\n0 upgraded, 0 newly installed, 0 to remove and 0 not upgraded.\n'
            ;;
    esac
    return 0
}
run_chroot_try_display() { CHROOT_TRY_RC=0; CHROOT_TRY_OUTPUT=''; return 0; }
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
apt_kernel_cleanup_stage >/dev/null 2>&1 || true
grep -q 'linux-headers-7.3.5' "$sandbox/r82-sim-args.log" \
    && fail 'attempt 1 (headers absent) must not plan the headers'
grep -q 'linux-binary-7.3.5+tux.1.2-txos-amd64' "$sandbox/r82-sim-args.log" \
    || fail 'attempt 1 must still plan the baseline kernel packages'
# The mid-session mutation, then the SAME baseline re-plans the full set.
r82_add_half_configured_headers
: > "$sandbox/r82-sim-args.log"
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
apt_kernel_cleanup_stage >/dev/null 2>&1 || true
grep -q 'linux-headers-7.3.5+tux.1.2-txos-amd64' "$sandbox/r82-sim-args.log" \
    || fail 'attempt 2 must plan the mid-session arch headers (the plan is re-derived per attempt)'
grep -q 'linux-headers-7.3.5+tux.1.2-common-txos' "$sandbox/r82-sim-args.log" \
    || fail 'attempt 2 must plan the mid-session common headers'
KERNEL_BASELINE_B64=""
KERNEL_REMOVE_MODE=""
KERNEL_STAGE_STATUS_KEY="kernels"
KERNEL_REMOVAL_PLAN_PKGS=()
KERNEL_REMOVAL_LINEAGE_VERSIONS=()


# ===========================================================================
# Round 85 (plan-0.2.33 H7): the Ubuntu bare-/boot/vmlinuz pairing quirk
# ===========================================================================
# On the Ubuntu symlinked layout (/boot/vmlinuz -> vmlinuz-<v>-generic) the
# bare symlink is a version-less POINTER, not a pairing candidate: the
# pairing loop must skip it (zero FAIL lines from it) while the real images
# pair — the running/latest pairing logic is unchanged.
source <(sed '/^main "$@"/d' "$HELPER")
trap cleanup_sandbox EXIT
TARGET_ROOT="$fake_root"
RUNNING_HOST_MODE=0
SESSION_DIR="$sandbox/session"
SESSION_LOG="$sandbox/session.log"
mkdir -p "$SESSION_DIR"
: > "$SESSION_LOG"
DPKG_PATH_OWNER_INDEX=""
rearm_preflight_stub
profile_target_backends() {
    TARGET_DISTRO_FAMILY=ubuntu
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
running_kernel_version() { printf '%s\n' "${FAKE_RUNNING-7.0.0-38-generic}"; }

reset_fixture
mkdir -p "$fake_root/usr/lib/modules/7.0.0-38-generic" \
         "$fake_root/usr/lib/modules/6.8.0-50-generic" \
         "$fake_root/var/lib/apt/lists"
touch "$fake_root/boot/vmlinuz-7.0.0-38-generic" "$fake_root/boot/initrd.img-7.0.0-38-generic" \
      "$fake_root/boot/vmlinuz-6.8.0-50-generic" "$fake_root/boot/initrd.img-6.8.0-50-generic"
ln -s vmlinuz-7.0.0-38-generic "$fake_root/boot/vmlinuz"
FAKE_RUNNING=7.0.0-38-generic
pairing_out="$(diagnostic_kernel || true)"
grep -q '^PASS: vmlinuz-7.0.0-38-generic has matching initramfs initrd.img-7.0.0-38-generic.$' <<<"$pairing_out" \
    || fail "the real Ubuntu generic image must pair (got: $(grep -E '^(PASS|FAIL):' <<<"$pairing_out" || true))"
grep -q '^PASS: vmlinuz-6.8.0-50-generic has matching initramfs initrd.img-6.8.0-50-generic.$' <<<"$pairing_out" \
    || fail 'the older Ubuntu generic image must pair'
if grep -q 'FAIL: vmlinuz has no matching initramfs' <<<"$pairing_out"; then
    fail 'the bare /boot/vmlinuz symlink must never pair-fail (the version-less pointer is not a candidate)'
fi
grep -q '^FAIL:' <<<"$pairing_out" \
    && fail "the Ubuntu symlinked layout must carry zero FAIL lines: $(grep '^FAIL:' <<<"$pairing_out")"
if grep -q ' vmlinuz -> vmlinuz-' <<<"$pairing_out"; then
    fail 'the bare /boot/vmlinuz symlink must not be listed as a kernel-file candidate'
fi
# A REAL bare /boot/vmlinuz file (not a symlink) stays a candidate exactly
# as before — the skip applies to the symlink only, so the Fedora/Arch/
# Alpine/Debian file shapes cannot regress.
rm -f "$fake_root/boot/vmlinuz"
touch "$fake_root/boot/vmlinuz"
pairing_out="$(diagnostic_kernel || true)"
grep -q '^FAIL: vmlinuz has no matching initramfs.$' <<<"$pairing_out" \
    || fail 'a real bare /boot/vmlinuz file must stay a pairing candidate (the unchanged legacy behavior)'

# ===========================================================================
# Round 76 finding (plan-0.2.33 H3): the empty dkms-tree dir residue note
# ===========================================================================
# An EMPTY `kernel-<v>-<arch>` dir in the dkms tree is inert residue the
# removal completion deliberately leaves in place (the round-81 survivor-
# safe boundary + the round-72 module-tree ruling); the inventory names the
# shape honestly — report-only, never a removal.  A populated tree is never
# touched and produces no note; the clean fixture emits no note either.
write_tuxedo_fixture
FAKE_RUNNING=7.1.9.1-tuxedo-amd64
recollect_kernel_inventory
mkdir -p "$fake_root/var/lib/dkms/nvidia-current-open/kernel-7.1.9.1-tuxedo-amd64-x86_64" \
         "$fake_root/var/lib/dkms/zfs/2.2.6/7.1.9.1-tuxedo-amd64"
touch "$fake_root/var/lib/dkms/zfs/2.2.6/7.1.9.1-tuxedo-amd64/dkms.conf"
note_out="$(diagnostic_kernel_inventory || true)"
grep -q '^Kernel dkms tree note: empty residue dir(s): nvidia-current-open/kernel-7.1.9.1-tuxedo-amd64-x86_64 ' <<<"$note_out" \
    || fail "the empty dkms-tree dir must be named by the honest note (got: $(grep 'Kernel dkms tree note' <<<"$note_out" || true))"
[[ -d "$fake_root/var/lib/dkms/nvidia-current-open/kernel-7.1.9.1-tuxedo-amd64-x86_64" ]] \
    || fail 'the empty dir must be LEFT IN PLACE (the note is report-only, never a removal)'
[[ -f "$fake_root/var/lib/dkms/zfs/2.2.6/7.1.9.1-tuxedo-amd64/dkms.conf" ]] \
    || fail 'a populated dkms tree must never be touched'
if grep -q 'zfs/2.2.6' <<<"$note_out"; then
    fail 'the note must only name the empty-dir shape, never the populated tree'
fi
# The clean fixture (no empty dkms-tree dirs) emits no note.
write_tuxedo_fixture
rm -rf "$fake_root/var/lib/dkms"
FAKE_RUNNING=7.1.9.1-tuxedo-amd64
recollect_kernel_inventory
note_out="$(diagnostic_kernel_inventory || true)"
grep -q 'Kernel dkms tree note' <<<"$note_out" \
    && fail 'the clean fixture must not emit the empty-dir note'

# ===========================================================================
# Round 0.2.33 H9 + H10 (the kernel-surface safety siblings)
# ===========================================================================
# H9: the PLAIN-path success completion re-derives its absence proof from
# the THEN-CURRENT package state (the H5-sibling freshening) — the
# mid-session drill below must fail closed, never a stale-proof `changed`.
# H10: the dpkg-record purge reconcile is scoped to the session — the
# TARGET-mode purge acts on the repair chroot's dpkg database (emulated
# here as the fixture status) and the bare recovery-host `dpkg --purge`
# shape is gone (the TUXEDO-host-repairs-TUXEDO-target class can no longer
# touch the host's record); the HOST-mode purge keeps its scoped behavior
# (TARGET_ROOT=/ → the chroot is a no-op, the host's own dpkg runs).
source <(sed '/^main "$@"/d' "$HELPER")
trap cleanup_sandbox EXIT
TARGET_ROOT="$fake_root"
RUNNING_HOST_MODE=0
SESSION_DIR="$sandbox/session"
SESSION_LOG="$sandbox/session.log"
mkdir -p "$SESSION_DIR"
: > "$SESSION_LOG"
DPKG_PATH_OWNER_INDEX=""
rearm_preflight_stub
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
running_kernel_version() { printf '%s\n' "${FAKE_RUNNING-7.1.9.1-tuxedo-amd64}"; }
INITRAMFS_STUB_RAN=0
adaptive_initramfs_repair() { INITRAMFS_STUB_RAN=1; }
adaptive_grub_stage() { :; }
adaptive_extlinux_repair() { :; }

# ---- H9 plain-path completion freshening (the mid-session drill) -----------
# (The clean plain-path apply — the "removal backend (apply argv
# correctness)" scenario above — is the positive control: its completion
# now re-derives the proof set fresh at completion time and still reports
# `changed` with the whole lineage absent.)
# A versioned support package of the removed kernel appears between the
# PLAN and the COMPLETION (the apply stub appends it to the live database —
# the half-configured-headers class, the plain-path sibling of the H5
# drill).  The FRESH completion proof must see it and fail closed — the
# pre-fix cached-set proof would have reported the stale-proof `changed`.
write_tuxedo_fixture
FAKE_RUNNING=7.1.9.1-tuxedo-amd64
recollect_kernel_inventory
KERNEL_REMOVE_MODE=""
KERNEL_STAGE_STATUS_KEY="kernels"
: > "$sandbox/apply.log"
: > "$sandbox/rollback.log"
run_selected_chroot() {
    local arg joined
    local -a cmd=()
    for arg in "$@"; do cmd+=("$arg"); done
    joined="${cmd[*]}"
    case "$joined" in
        *" apt-get -s -o Debug::NoLocking=1 remove --purge"*)
            printf 'Reading package lists...\n'
            printf 'Remv linux-image-7.1.8.2-tuxedo-amd64 [7.1.8.2]\n'
            printf 'Remv linux-modules-7.1.8.2-tuxedo-amd64 [7.1.8.2]\n'
            printf 'Remv linux-headers-7.1.8.2-tuxedo-amd64 [7.1.8.2]\n'
            printf 'Remv linux-headers-7.1.8.2-common-tuxedo [7.1.8.2]\n'
            printf '0 upgraded, 0 newly installed, 4 to remove and 0 not upgraded.\n'
            ;;
    esac
    return 0
}
run_chroot_try_display() {
    local label="$1"; shift
    if [[ "$label" == *reinstall-protected-kernels* ]]; then
        printf 'reinstall\n' >> "$sandbox/rollback.log"
        printf '%s\n' "$@" >> "$sandbox/rollback.log"
        CHROOT_TRY_RC=0
        return 0
    fi
    CHROOT_TRY_RC=0
    CHROOT_TRY_OUTPUT=''
    printf '%s\n' "$@" >> "$sandbox/apply.log"
    emulate_apply_removal linux-image-7.1.8.2-tuxedo-amd64 linux-modules-7.1.8.2-tuxedo-amd64 \
        linux-headers-7.1.8.2-tuxedo-amd64 linux-headers-7.1.8.2-common-tuxedo
    # The real prerm also removed the planned kernel's on-disk files, so only
    # the mid-session package can block the absence proof.
    rm -rf "$fake_root/usr/lib/modules/7.1.8.2-tuxedo-amd64" \
           "$fake_root/usr/src/linux-headers-7.1.8.2-tuxedo-amd64"
    rm -f "$fake_root/boot/vmlinuz-7.1.8.2-tuxedo-amd64"
    # The mid-session change (the apply window): a versioned support package
    # of the kernel being removed appears AFTER the plan was built — it is in
    # the live database only, never the cached inventory grouping.
    cat >> "$fake_root/var/lib/dpkg/status" <<'STATUS'

Package: linux-base-7.1.8.2-tuxedo-amd64
Version: 7.1.8.2
Status: install ok installed

STATUS
    return 0
}
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
set +e
h9_out="$(apt_kernel_cleanup_stage 2>&1)"
h9_rc=$?
set -e
[[ "$h9_rc" -ne 0 ]] || fail 'the mid-session package must fail the plain-path completion closed'
if grep -q '^Repair change status kernels: changed' <<<"$h9_out"; then
    fail "the plain-path completion must never report a stale-proof changed (got: $h9_out)"
fi
grep -q 'is not provably absent' <<<"$h9_out" \
    || fail "the mid-session drill must fail the plain-path completion honestly (got: $h9_out)"
target_dpkg_package_installed linux-base-7.1.8.2-tuxedo-amd64 \
    || fail 'the mid-session package must still be present (nothing purged it behind the refusal)'
KERNEL_REMOVE_MODE=""
KERNEL_STAGE_STATUS_KEY="kernels"

# ---- H10 scope safety: the dpkg-record purge reconcile is scoped ----------
# (a) TARGET-mode shape (the TUXEDO-host-repairs-TUXEDO-target class): a
# lingering config-files record of an already-removed kernel sits in the
# TARGET's dpkg database.  The purge must run the SCOPE's own dpkg — the
# repair chroot (emulated here as the fixture status: the record leaves the
# TARGET database) — never a bare recovery-host `dpkg --purge`.  The bare
# dpkg() poison stub proves the host-database channel is never taken (the
# pre-fix bare call was the only path that could touch the host's record).
write_tuxedo_fixture
cat >> "$fake_root/var/lib/dpkg/status" <<'STATUS'

Package: linux-image-9.9.9-fixture-amd64
Status: deinstall ok config-files

STATUS
: > "$sandbox/purge-calls.log"
: > "$sandbox/host-dpkg-touch.log"
dpkg() { printf 'BARE-DPKG: %s\n' "$*" >> "$sandbox/host-dpkg-touch.log"; return 0; }
run_selected_chroot() {
    local arg
    local -a cmd=()
    for arg in "$@"; do cmd+=("$arg"); done
    printf 'scope=%s cmd=%s\n' "$TARGET_ROOT" "${cmd[*]}" >> "$sandbox/purge-calls.log"
    # Emulate the scoped dpkg acting on the SCOPE's own database: the named
    # package's record leaves the fixture status (the repair chroot's db).
    for arg in "${cmd[@]}"; do
        case "$arg" in
            /usr/bin/env|dpkg|--*|*=*) ;;
            *) emulate_apply_removal "$arg" ;;
        esac
    done
    return 0
}
dpkg_purge_removed_kernel_records "linux-image-9.9.9-fixture-amd64"
[[ ! -s "$sandbox/host-dpkg-touch.log" ]] \
    || fail "the reconcile must never invoke a bare recovery-host dpkg (got: $(cat "$sandbox/host-dpkg-touch.log"))"
grep -Fq "scope=$fake_root" "$sandbox/purge-calls.log" \
    || fail "the TARGET-mode purge must run through the repair-chroot channel (got: $(cat "$sandbox/purge-calls.log"))"
grep -Fq 'dpkg --force-confdef --force-confold --purge linux-image-9.9.9-fixture-amd64' "$sandbox/purge-calls.log" \
    || fail "the scoped purge must keep the never-prompt pair and the package (got: $(cat "$sandbox/purge-calls.log"))"
grep -q '^Package: linux-image-9.9.9-fixture-amd64$' "$fake_root/var/lib/dpkg/status" \
    && fail 'the TARGET-mode purge must remove the record from the TARGET dpkg database'

# (b) HOST-mode shape: TARGET_ROOT=/ makes the repair chroot a no-op, so the
# scoped channel runs the HOST's own dpkg — the pre-fix scoped behavior,
# unchanged.  A package name the host cannot hold keeps the read-only
# installed-state probe out of the way without touching any host record.
TARGET_ROOT=/
: > "$sandbox/purge-calls.log"
run_selected_chroot() {
    local arg
    local -a cmd=()
    for arg in "$@"; do cmd+=("$arg"); done
    printf 'scope=%s cmd=%s\n' "$TARGET_ROOT" "${cmd[*]}" >> "$sandbox/purge-calls.log"
    return 0
}
dpkg_purge_removed_kernel_records "boot-bitch-fixture-nonexistent-9.9.9.9"
[[ ! -s "$sandbox/host-dpkg-touch.log" ]] \
    || fail "the HOST-mode purge must never bypass the scoped channel (got: $(cat "$sandbox/host-dpkg-touch.log"))"
grep -Fq 'scope=/' "$sandbox/purge-calls.log" \
    || fail "the HOST-mode purge must run the host's own dpkg through the scoped channel (got: $(cat "$sandbox/purge-calls.log"))"
grep -Fq 'dpkg --force-confdef --force-confold --purge boot-bitch-fixture-nonexistent-9.9.9.9' "$sandbox/purge-calls.log" \
    || fail "the HOST-mode purge keeps its scoped behavior (dpkg --purge with the never-prompt pair) (got: $(cat "$sandbox/purge-calls.log"))"
TARGET_ROOT="$fake_root"
unset -f dpkg

# ---- F2/F3 fixture dpkg stub (the Alpine check() shape) ----------------------
# Same class as the H1/H2 stub above: Alpine carries no dpkg binary, and the
# F2/F3 kernel-menu drills reach the helper's `dpkg --compare-versions`
# (dkms_incompat_prior_kernel_installed_version — the prior-kernel-installed
# proof behind the F3 hazard annotation), which would fail (rc 127) and
# silently drop the annotation.  This stub is the identical compare-versions
# implementation over the blocks' own version vocabulary (kernel tokens:
# 7.3.4+tux.1.1-txos-amd64 / 7.2.12+deb14-amd64 ...): the leading dotted
# numeric groups are compared numerically, dpkg-style (a missing group
# compares as 0), and any invocation outside that shape fails closed with
# 127 so the honest-absence semantics are never weakened.  Scoped to the
# F2/F3 blocks (the end of this contract) — unset before the final PASS line.
fixture_cmpver_groups()
{
    local token="$1" group
    local -a groups=()
    token="${token%%[!0-9.]*}"
    [[ -n "$token" ]] || return 1
    IFS='.' read -r -a groups <<<"$token"
    for group in "${groups[@]}"; do
        [[ "$group" =~ ^[0-9]+$ ]] || return 1
    done
    FIXTURE_CMPVER_GROUPS=("${groups[@]}")
    return 0
}
dpkg()
{
    local op="" i=0 an=0 bn=0 cmp=0
    local -a ag=() bg=()
    [[ "${1:-}" == --compare-versions ]] || return 127
    op="${3:-}"
    case "$op" in lt|le|eq|ne|gt|ge) ;; *) return 127 ;; esac
    fixture_cmpver_groups "${2:-}" && ag=("${FIXTURE_CMPVER_GROUPS[@]}") || return 127
    fixture_cmpver_groups "${4:-}" && bg=("${FIXTURE_CMPVER_GROUPS[@]}") || return 127
    for (( i = 0; i < ${#ag[@]} || i < ${#bg[@]}; i++ )); do
        an="${ag[$i]:-0}"
        bn="${bg[$i]:-0}"
        if (( 10#$an < 10#$bn )); then cmp=-1; break; fi
        if (( 10#$an > 10#$bn )); then cmp=1; break; fi
    done
    case "$op" in
        lt) (( cmp < 0 )) ;;
        le) (( cmp <= 0 )) ;;
        eq) (( cmp == 0 )) ;;
        ne) (( cmp != 0 )) ;;
        gt) (( cmp > 0 )) ;;
        ge) (( cmp >= 0 )) ;;
    esac
}

# ============================================================================
# F2 — the preventive dkms-compatibility guard (the round-72 ruling's
# proactive counterpart).  The warning is a PURE LOOKUP over the existing
# incompatibility derivation: `dkms_incompat_for_kernel` (the round-64
# entries) + `dkms_incompat_bound_for_kernel` (the LIVE make.log ceiling,
# round 69) + `dkms_kernel_within_bound` (the series-aware compare, round
# 72).  It fires ONLY when the repository-latest install target provably
# exceeds a module's declared ceiling; a within-bound target and the
# honest absence (no declared ceiling) stay silent.  The round-72 remedy
# set is untouched — no new action, no removal re-wired.
# ============================================================================

# The synthetic make.log ceiling fixture (the zfs round-69/72 shape the
# design probe drives): the module's own build log declares the ceiling.
write_f2_makelog() { # $1=mod $2=ver $3=ceiling-or-empty
    mkdir -p "$fake_root/var/lib/dkms/$1/$2/build"
    {
        printf 'DKMS make.log for %s/%s for kernel 7.3.4+tux.1.1-txos-amd64 (x86_64)\n' "$1" "$2"
        printf 'configure: error: the kernel interfaces were not detected.\n'
        if [[ -n "$3" ]]; then
            printf 'Highest compatible kernel version: %s\n' "$3"
        fi
    } > "$fake_root/var/lib/dkms/$1/$2/build/make.log"
}

# ---- F2-1: the warning lookup — present / within-bound / honest absence ----
write_tuxedo_fixture
write_f2_makelog zfs 2.4.4 7.2
KERNEL_MODULE_INCOMPAT=("zfs 2.4.4")
KERNEL_MODULE_INCOMPAT_KVER=("7.3.4+tux.1.1-txos-amd64")
KERNEL_MODULE_INCOMPAT_PKGS=("zfs-dkms")
warn_out="$(dkms_incompat_repo_latest_warning '7.3.4+tux.1.1-txos-amd64' 2>/dev/null || true)"
[[ "$warn_out" == $'zfs 2.4.4\t7.2' ]] \
    || fail "the repo-latest beyond the declared ceiling must warn (mod<ver><TAB>bound), got: $warn_out"
[[ -z "$(dkms_incompat_repo_latest_warning '7.2.12+deb14-amd64' 2>/dev/null || true)" ]] \
    || fail 'a within-ceiling install target must stay silent (the series-aware compare)'
[[ -z "$(dkms_incompat_repo_latest_warning '7.1.8.2-tuxedo-amd64' 2>/dev/null || true)" ]] \
    || fail 'an older-series install target must stay silent'
# The honest absence: an entry whose make.log declares NO ceiling cannot warn.
write_f2_makelog othermod 1.0 ''
KERNEL_MODULE_INCOMPAT=("othermod 1.0")
KERNEL_MODULE_INCOMPAT_KVER=("7.3.4+tux.1.1-txos-amd64")
KERNEL_MODULE_INCOMPAT_PKGS=("othermod")
[[ -z "$(dkms_incompat_repo_latest_warning '7.3.4+tux.1.1-txos-amd64' 2>/dev/null || true)" ]] \
    || fail 'an entry with no declared ceiling must never warn (honest absence)'
# No entries at all -> nothing (never a guess).
KERNEL_MODULE_INCOMPAT=(); KERNEL_MODULE_INCOMPAT_KVER=(); KERNEL_MODULE_INCOMPAT_PKGS=()
[[ -z "$(dkms_incompat_repo_latest_warning '7.3.4+tux.1.1-txos-amd64' 2>/dev/null || true)" ]] \
    || fail 'an empty incompatibility set must never warn'
# Multiple modules comma-joined (one entry per failing kernel — the round-64
# evidence shape; the bound lookup is kver-keyed).
write_f2_makelog zfs 2.4.4 7.2
write_f2_makelog nvidia-current-open 560.0 6.11
KERNEL_MODULE_INCOMPAT=("zfs 2.4.4" "nvidia-current-open 560.0")
KERNEL_MODULE_INCOMPAT_KVER=("7.3.4+tux.1.1-txos-amd64" "7.2.13+tux.1.1-txos-amd64")
KERNEL_MODULE_INCOMPAT_PKGS=("zfs-dkms" "nvidia-kernel-source")
warn_multi="$(dkms_incompat_repo_latest_warning '7.3.4+tux.1.1-txos-amd64' 2>/dev/null || true)"
[[ "$warn_multi" == $'zfs 2.4.4\t7.2\nnvidia-current-open 560.0\t6.11' ]] \
    || fail "two out-of-ceiling modules must both warn, got: $warn_multi"
ann_multi="$(printf '%s\n' "$warn_multi" | dkms_incompat_repo_latest_warning_text annotation '7.3.4+tux.1.1-txos-amd64')"
[[ "$ann_multi" == 'the installed DKMS modules zfs 2.4.4, nvidia-current-open 560.0 declare kernel 7.2, kernel 6.11 as their highest compatible versions — installing 7.3.4+tux.1.1-txos-amd64 would break their builds; the per-kernel remedies above offer the non-destructive resolutions' ]] \
    || fail "the multi-module annotation must be comma-joined, got: $ann_multi"
# One module within (a 7.3 ceiling admits the 7.3.4 target), one beyond:
# only the beyond-module warns.
write_f2_makelog nvidia-current-open 560.0 7.3
warn_mixed="$(dkms_incompat_repo_latest_warning '7.3.4+tux.1.1-txos-amd64' 2>/dev/null || true)"
[[ "$warn_mixed" == $'zfs 2.4.4\t7.2' ]] \
    || fail "only the out-of-ceiling entry must warn, got: $warn_mixed"

# ---- F2-2: the annotation + state line + CONFIRM decline via the menu -------
# The cached baseline carries the positive incompatibility evidence (the
# round-42 pattern — the entry comes from the diagnostic, never a live
# guess); the bound is read LIVE from the fixture make.log (the round-69
# by-design live read).  The repository indexes carry a repo-latest stanza
# beyond the module's 7.2 ceiling.  The record sequence — level-1 MENU
# answer, the ONE extra CONFIRM answer, the re-prompted MENU — is exactly
# the shape the legacy --menu-answer-file consumers must supply (the
# design §7 answer-file extra record).
write_tuxedo_fixture
write_f2_makelog zfs 2.4.4 7.2
mkdir -p "$fake_root/var/lib/apt/lists"
cat > "$fake_root/var/lib/apt/lists/tuxedo_Packages" <<'PACKAGES'
Package: linux-image-tuxedo
Version: 7.3.4.2
Depends: linux-image-7.3.4+tux.1.1-txos-amd64 (= 7.3.4+tux.1.1-1)

PACKAGES
evidence_cache_invalidate
dpkg_path_owner_map_clear
recollect_kernel_inventory
[[ "$(apt_kernel_repo_latest || true)" == '7.3.4+tux.1.1-txos-amd64' ]] \
    || fail "the fixture repo-latest must resolve 7.3.4+tux.1.1-txos-amd64, got: $(apt_kernel_repo_latest || true)"
baseline_text="$(diagnostic_kernel_inventory || true)"
baseline_text+=$'\n'"Kernel module build incompatibility: zfs 2.4.4 kernel=7.3.4+tux.1.1-txos-amd64 packages=zfs-dkms"
KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
BOOT_BITCH_SESSION_PROTOCOL=1
BOOT_BITCH_SESSION_REQUEST=7
F2_MENU_FILE="$sandbox/f2-menu.txt"
F2_PROMPT_COUNT_FILE="$sandbox/f2-prompt-count.txt"
: > "$F2_MENU_FILE"
printf '0' > "$F2_PROMPT_COUNT_FILE"
helper_menu_prompt() {
    local n=0
    n="$(cat "$F2_PROMPT_COUNT_FILE" 2>/dev/null || true)"
    n=$((n + 1))
    printf '%s' "$n" > "$F2_PROMPT_COUNT_FILE"
    printf 'PROMPT#%s args=%s\n%s\n' "$n" "$#" "$1" >> "$F2_MENU_FILE"
    case "$n" in
        1) HELPER_MENU_ANSWER="4" ;;   # the install-repo-latest global action
        2) HELPER_MENU_ANSWER="n" ;;   # decline the dispatch-level CONFIRM
        *) HELPER_MENU_ANSWER="0" ;;   # abort the re-prompted menu
    esac
    return 0
}
kernel_repo_latest_installability() { printf 'installable\n'; return 0; }
kernel_interactive_menu >"$sandbox/f2-status.txt" 2>&1 || true
# The D8 state line names the entry, the kernel and the LIVE ceiling.
grep -q '^module-vs-kernel incompatibility: zfs 2.4.4 (kernel 7.3.4+tux.1.1-txos-amd64, highest compatible 7.2)$' "$F2_MENU_FILE" \
    || fail 'the level-1 menu must carry the module-vs-kernel incompatibility state line with the bound'
# The D1 annotation rides the global label (the design §3.2 wording).
grep -q 'Install repository-latest kernel (warning: the installed DKMS module zfs 2.4.4 declares kernel 7.2 as its highest compatible version — installing 7.3.4+tux.1.1-txos-amd64 would break its build; the per-kernel remedies above offer the non-destructive resolutions)' "$F2_MENU_FILE" \
    || fail 'the warning annotation must ride the install-repo-latest global label'
# Round 3 (G1): the UNCONDITIONAL dispatch-level CONFIRM fires on the
# dispatch (record 2) with the F2 hazard text INSIDE it (the design §3.3
# wording on top of the unconditional action text).
grep -q 'Install the repository-latest kernel 7.3.4+tux.1.1-txos-amd64?' "$F2_MENU_FILE" \
    || fail 'the dispatch-level CONFIRM must fire unconditionally for install-repo-latest naming the version'
grep -q 'The installed DKMS module(s) zfs 2.4.4 declare kernel 7.2 as their highest compatible version — after the install the module build fails against this kernel.  Resolve it through the per-kernel remedies (install the prior compatible kernel, or update the module package) or decline.' "$F2_MENU_FILE" \
    || fail 'the hazard CONFIRM text must ride INSIDE the unconditional dispatch CONFIRM naming the module, the ceiling and the remedies'
# The decline ends in the per-action unchanged verdict + the menu re-prompt
# (record 3) — the ONE-extra-CONFIRM-record shape the legacy answer-file
# consumers supply.
[[ "$(cat "$F2_PROMPT_COUNT_FILE")" -eq 3 ]] \
    || fail "the decline path must re-prompt the menu (3 records), got: $(cat "$F2_PROMPT_COUNT_FILE")"
grep -q '^Repair change status kernels: unchanged|reason:user-declined$' "$sandbox/f2-status.txt" \
    || fail 'the declined dispatch CONFIRM must report unchanged|reason:user-declined'
BOOT_BITCH_SESSION_PROTOCOL=0
KERNEL_BASELINE_B64=""

# ---- F2-3: within-bound target — no annotation, no CONFIRM, accept + D9 ----
# The repo-latest resolves WITHIN the module's 7.2 ceiling: the label stays
# plain, NO CONFIRM fires, and the accepted install arms the D9 pre-apply
# change evidence before safe_apt_install_packages.
write_tuxedo_fixture
write_f2_makelog zfs 2.4.4 7.2
mkdir -p "$fake_root/var/lib/apt/lists"
cat > "$fake_root/var/lib/apt/lists/tuxedo_Packages" <<'PACKAGES'
Package: linux-image-tuxedo
Version: 7.2.12+deb14.1
Depends: linux-image-7.2.12+deb14-amd64 (= 7.2.12+deb14-1)

PACKAGES
evidence_cache_invalidate
dpkg_path_owner_map_clear
recollect_kernel_inventory
[[ "$(apt_kernel_repo_latest || true)" == '7.2.12+deb14-amd64' ]] \
    || fail "the within-bound fixture repo-latest must resolve 7.2.12+deb14-amd64, got: $(apt_kernel_repo_latest || true)"
baseline_text="$(diagnostic_kernel_inventory || true)"
baseline_text+=$'\n'"Kernel module build incompatibility: zfs 2.4.4 kernel=7.3.4+tux.1.1-txos-amd64 packages=zfs-dkms"
KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
BOOT_BITCH_SESSION_PROTOCOL=1
BOOT_BITCH_SESSION_REQUEST=7
F2_WB_FILE="$sandbox/f2-within-bound-menu.txt"
F2_WB_COUNT_FILE="$sandbox/f2-within-bound-count.txt"
F2_PREAPPLY_FILE="$sandbox/f2-preapply.txt"
: > "$F2_WB_FILE"; : > "$F2_PREAPPLY_FILE"
printf '0' > "$F2_WB_COUNT_FILE"
helper_menu_prompt() {
    local n=0
    n="$(cat "$F2_WB_COUNT_FILE" 2>/dev/null || true)"
    n=$((n + 1))
    printf '%s' "$n" > "$F2_WB_COUNT_FILE"
    printf 'PROMPT#%s args=%s\n%s\n' "$n" "$#" "$1" >> "$F2_WB_FILE"
    case "$n" in
        1) HELPER_MENU_ANSWER="4" ;;   # install-repo-latest
        2) HELPER_MENU_ANSWER="y" ;;   # accept the dispatch-level CONFIRM (round 3/G1)
        *) HELPER_MENU_ANSWER="0" ;;   # abort the re-prompted menu
    esac
    return 0
}
kernel_repo_latest_installability() { printf 'installable\n'; return 0; }
safe_apt_install_packages() { printf '%s\n' "${PACKAGE_INSTALL_PRE_APPLY_KEY:-}" > "$F2_PREAPPLY_FILE"; }
kernel_interactive_menu >"$sandbox/f2-within-bound-status.txt" 2>&1 || true
grep -q 'Install repository-latest kernel$' "$F2_WB_FILE" \
    || fail 'a within-ceiling install target must keep the plain (unwarned) global label'
grep -q 'Install repository-latest kernel (warning:' "$F2_WB_FILE" \
    && fail 'a within-ceiling install target must never carry the warning annotation'
# Round 3 (G1): the dispatch-level CONFIRM is UNCONDITIONAL — it fires for
# the within-bound target too, WITHOUT the hazard text.
grep -q 'Install the repository-latest kernel 7.2.12+deb14-amd64?' "$F2_WB_FILE" \
    || fail 'the within-ceiling install must fire the unconditional dispatch CONFIRM naming the version'
grep -q 'declare kernel 7.2 as their highest compatible' "$F2_WB_FILE" \
    && fail 'the within-ceiling dispatch CONFIRM must never carry the hazard text'
[[ "$(cat "$F2_WB_COUNT_FILE")" -eq 3 ]] \
    || fail "the within-bound accept path must add exactly one CONFIRM record (3 records), got: $(cat "$F2_WB_COUNT_FILE")"
grep -q '^Repair change status kernels:install-repo-latest: changed$' "$sandbox/f2-within-bound-status.txt" \
    || fail 'the accepted within-bound install must report changed'
[[ "$(cat "$F2_PREAPPLY_FILE")" == 'kernels:install-repo-latest' ]] \
    || fail "D9 must arm PACKAGE_INSTALL_PRE_APPLY_KEY before safe_apt_install_packages, got: $(cat "$F2_PREAPPLY_FILE")"
BOOT_BITCH_SESSION_PROTOCOL=0
KERNEL_BASELINE_B64=""

# ---- F2-4: the D7 decline outcome on the direct-CLI path (D2) --------------
# repair_kernel_install_repo_latest is also dispatched directly (the verb
# path), so the hazard CONFIRM sits INSIDE the function: the direct call
# with a beyond-ceiling repo-latest prompts, declines with the keyed
# outcome, and never reaches the install.
write_tuxedo_fixture
write_f2_makelog zfs 2.4.4 7.2
mkdir -p "$fake_root/var/lib/apt/lists"
cat > "$fake_root/var/lib/apt/lists/tuxedo_Packages" <<'PACKAGES'
Package: linux-image-tuxedo
Version: 7.3.4.2
Depends: linux-image-7.3.4+tux.1.1-txos-amd64 (= 7.3.4+tux.1.1-1)

PACKAGES
evidence_cache_invalidate
dpkg_path_owner_map_clear
recollect_kernel_inventory
baseline_text="$(diagnostic_kernel_inventory || true)"
baseline_text+=$'\n'"Kernel module build incompatibility: zfs 2.4.4 kernel=7.3.4+tux.1.1-txos-amd64 packages=zfs-dkms"
KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
BOOT_BITCH_SESSION_PROTOCOL=1
BOOT_BITCH_SESSION_REQUEST=7
F2_DIRECT_FILE="$sandbox/f2-direct-prompt.txt"
: > "$F2_DIRECT_FILE"
: > "$sandbox/f2-direct-install-marker"
helper_menu_prompt() { printf '%s\n' "$1" >> "$F2_DIRECT_FILE"; HELPER_MENU_ANSWER="n"; return 0; }
safe_apt_install_packages() { printf 'ran\n' >> "$sandbox/f2-direct-install-marker"; }
REPAIR_CHANGE_STATUS_COLLECT=0
REPAIR_CHANGE_STATUS_COLLECTED=()
status_line="$(repair_kernel_install_repo_latest 2>/dev/null || true)"
grep -q 'CONFIRM PACKAGE CHANGE' "$F2_DIRECT_FILE" \
    || fail 'the direct-CLI install-repo-latest must fire the hazard CONFIRM'
grep -q '^Repair change status kernels:install-repo-latest: unchanged|reason:user-declined$' <<<"$status_line" \
    || fail "the direct-CLI decline must report unchanged|reason:user-declined, got: $status_line"
grep -q 'msg:kernel-install-repo-latest-declined-incompat|param:zfs 2.4.4' <<<"$status_line" \
    || fail 'the direct-CLI decline must emit the D7 outcome msg key'
[[ ! -s "$sandbox/f2-direct-install-marker" ]] \
    || fail 'a declined hazard CONFIRM must never reach the package install'
BOOT_BITCH_SESSION_PROTOCOL=0
KERNEL_BASELINE_B64=""

# ============================================================================
# F3 — the post-fallback apt-upgrade hazard annotation (the round-72
# remedy's temporary-fix truth).  After the fallback to the prior
# compatible kernel the TUXEDO repo policy keeps the meta chain pinned to
# the newest kernel, so a later target-side `apt upgrade` re-resolves the
# chain and re-introduces the incompatibility.  The kernel menu's
# per-kernel remedy surface annotates that hazard honestly — a pure
# annotation, no new action, no auto-pin, no hold offer (the round-72
# non-destructive remedy set stays untouched).  The annotation REUSES the
# F2 lookup (dkms_incompat_repo_latest_warning over KERNEL_REPO_LATEST)
# and fires ONLY in the prior-kernel-installed + meta-beyond-ceiling
# shape; it stays silent within-bound / on the honest absence (no
# declared ceiling) / without the prior-kernel state.
# ============================================================================

# The fallback fixture: the failing newest kernel 7.3.4+tux.1.1-txos-amd64
# stays installed AND the prior compatible 7.2.12+deb14-amd64 is already
# installed (the round-72 remedy completed); the managed meta chain pins
# 7.3.4.
write_f3_fallback_fixture() {
    reset_fixture
    cat > "$fake_root/var/lib/dpkg/status" <<'STATUS'
Package: linux-image-7.2.12+deb14-amd64
Version: 7.2.12+deb14
Status: install ok installed

Package: linux-modules-7.2.12+deb14-amd64
Version: 7.2.12+deb14
Status: install ok installed

Package: linux-headers-7.2.12+deb14-amd64
Version: 7.2.12+deb14
Depends: linux-headers-7.2.12+deb14-common (= 7.2.12+deb14-1)
Status: install ok installed

Package: linux-headers-7.2.12+deb14-common
Version: 7.2.12+deb14
Status: install ok installed

Package: linux-image-7.3.4+tux.1.1-txos-amd64
Version: 7.3.4+tux.1.1
Status: install ok installed

Package: linux-modules-7.3.4+tux.1.1-txos-amd64
Version: 7.3.4+tux.1.1
Status: install ok installed

Package: linux-headers-7.3.4+tux.1.1-txos-amd64
Version: 7.3.4+tux.1.1
Depends: linux-headers-7.3.4+tux.1.1-common-txos (= 7.3.4+tux.1.1-1)
Status: install ok installed

Package: linux-headers-7.3.4+tux.1.1-common-txos
Version: 7.3.4+tux.1.1
Status: install ok installed

Package: linux-image-tuxedo
Version: 7.3.4.2
Depends: linux-image-7.3.4+tux.1.1-txos-amd64 (= 7.3.4+tux.1.1-1)
Status: install ok installed

Package: linux-headers-tuxedo-amd64
Version: 7.3.4.2
Depends: linux-headers-7.3.4+tux.1.1-txos-amd64 (= 7.3.4+tux.1.1-1)
Status: install ok installed

STATUS
    local prior=7.2.12+deb14-amd64 new=7.3.4+tux.1.1-txos-amd64
    mkdir -p "$fake_root/usr/lib/modules/$prior" "$fake_root/usr/lib/modules/$new" \
        "$fake_root/usr/src/linux-headers-$prior" "$fake_root/usr/src/linux-headers-$new" \
        "$fake_root/usr/src/linux-headers-7.2.12+deb14-common" "$fake_root/usr/src/linux-headers-7.3.4+tux.1.1-common-txos"
    touch "$fake_root/boot/vmlinuz-$prior" "$fake_root/boot/vmlinuz-$new" \
        "$fake_root/boot/initrd.img-$prior" "$fake_root/boot/initrd.img-$new"
    write_list "linux-image-$prior" "/boot/vmlinuz-$prior"
    write_list "linux-modules-$prior" "/usr/lib/modules/$prior" "/usr/lib/modules/$prior/kernel/drv.ko"
    write_list "linux-headers-$prior" "/usr/src/linux-headers-$prior" "/usr/src/linux-headers-$prior/include/x.h"
    write_list "linux-headers-7.2.12+deb14-common" "/usr/src/linux-headers-7.2.12+deb14-common" "/usr/src/linux-headers-7.2.12+deb14-common/include/y.h"
    write_list "linux-image-$new" "/boot/vmlinuz-$new"
    write_list "linux-modules-$new" "/usr/lib/modules/$new" "/usr/lib/modules/$new/kernel/drv.ko"
    write_list "linux-headers-$new" "/usr/src/linux-headers-$new" "/usr/src/linux-headers-$new/include/x.h"
    write_list "linux-headers-7.3.4+tux.1.1-common-txos" "/usr/src/linux-headers-7.3.4+tux.1.1-common-txos" "/usr/src/linux-headers-7.3.4+tux.1.1-common-txos/include/y.h"
}

# The no-fallback fixture: only the failing newest kernel remains installed
# (no prior compatible kernel — the fallback never happened).
write_f3_single_fixture() {
    reset_fixture
    cat > "$fake_root/var/lib/dpkg/status" <<'STATUS'
Package: linux-image-7.3.4+tux.1.1-txos-amd64
Version: 7.3.4+tux.1.1
Status: install ok installed

Package: linux-modules-7.3.4+tux.1.1-txos-amd64
Version: 7.3.4+tux.1.1
Status: install ok installed

Package: linux-headers-7.3.4+tux.1.1-txos-amd64
Version: 7.3.4+tux.1.1
Depends: linux-headers-7.3.4+tux.1.1-common-txos (= 7.3.4+tux.1.1-1)
Status: install ok installed

Package: linux-headers-7.3.4+tux.1.1-common-txos
Version: 7.3.4+tux.1.1
Status: install ok installed

Package: linux-image-tuxedo
Version: 7.3.4.2
Depends: linux-image-7.3.4+tux.1.1-txos-amd64 (= 7.3.4+tux.1.1-1)
Status: install ok installed

Package: linux-headers-tuxedo-amd64
Version: 7.3.4.2
Depends: linux-headers-7.3.4+tux.1.1-txos-amd64 (= 7.3.4+tux.1.1-1)
Status: install ok installed

STATUS
    local new=7.3.4+tux.1.1-txos-amd64
    mkdir -p "$fake_root/usr/lib/modules/$new" \
        "$fake_root/usr/src/linux-headers-$new" \
        "$fake_root/usr/src/linux-headers-7.3.4+tux.1.1-common-txos"
    touch "$fake_root/boot/vmlinuz-$new" "$fake_root/boot/initrd.img-$new"
    write_list "linux-image-$new" "/boot/vmlinuz-$new"
    write_list "linux-modules-$new" "/usr/lib/modules/$new" "/usr/lib/modules/$new/kernel/drv.ko"
    write_list "linux-headers-$new" "/usr/src/linux-headers-$new" "/usr/src/linux-headers-$new/include/x.h"
    write_list "linux-headers-7.3.4+tux.1.1-common-txos" "/usr/src/linux-headers-7.3.4+tux.1.1-common-txos" "/usr/src/linux-headers-7.3.4+tux.1.1-common-txos/include/y.h"
}

# ---- F3-1: the hazard fires on the per-kernel remedy menu ------------------
# The prior compatible kernel is installed AND the meta chain resolves to
# 7.3.4 (beyond the 7.2 ceiling): the level-2 menu for the failing kernel
# annotates the hazard.  The record sequence — level-1 MENU (select the
# failing kernel), level-2 MENU (Back), level-1 MENU (Abort) — exercises
# the render; no action is dispatched (the round-72 set is read-only here).
write_f3_fallback_fixture
write_f2_makelog zfs 2.4.4 7.2
mkdir -p "$fake_root/var/lib/apt/lists"
cat > "$fake_root/var/lib/apt/lists/tuxedo_Packages" <<'PACKAGES'
Package: linux-image-tuxedo
Version: 7.3.4.2
Depends: linux-image-7.3.4+tux.1.1-txos-amd64 (= 7.3.4+tux.1.1-1)

PACKAGES
evidence_cache_invalidate
dpkg_path_owner_map_clear
recollect_kernel_inventory
[[ "$(apt_kernel_repo_latest || true)" == '7.3.4+tux.1.1-txos-amd64' ]] \
    || fail "the F3 fixture repo-latest must resolve 7.3.4+tux.1.1-txos-amd64, got: $(apt_kernel_repo_latest || true)"
baseline_text="$(diagnostic_kernel_inventory || true)"
baseline_text+=$'\n'"Kernel module build incompatibility: zfs 2.4.4 kernel=7.3.4+tux.1.1-txos-amd64 packages=zfs-dkms"
KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
BOOT_BITCH_SESSION_PROTOCOL=1
BOOT_BITCH_SESSION_REQUEST=7
F3_MENU_FILE="$sandbox/f3-menu.txt"
F3_PROMPT_COUNT_FILE="$sandbox/f3-prompt-count.txt"
: > "$F3_MENU_FILE"
printf '0' > "$F3_PROMPT_COUNT_FILE"
helper_menu_prompt() {
    local n=0
    n="$(cat "$F3_PROMPT_COUNT_FILE" 2>/dev/null || true)"
    n=$((n + 1))
    printf '%s' "$n" > "$F3_PROMPT_COUNT_FILE"
    printf 'PROMPT#%s args=%s\n%s\n' "$n" "$#" "$1" >> "$F3_MENU_FILE"
    case "$n" in
        1) HELPER_MENU_ANSWER="2" ;;   # select the failing newest kernel
        *) HELPER_MENU_ANSWER="0" ;;   # Back (level-2), then Abort (level-1)
    esac
    return 0
}
kernel_repo_latest_installability() { printf 'installable\n'; return 0; }
kernel_interactive_menu >"$sandbox/f3-status.txt" 2>&1 || true
grep -q 'hazard: a future apt upgrade may re-install kernel 7.3.4+tux.1.1-txos-amd64 and re-break the module zfs 2.4.4 build — the prior-kernel install is temporary unless the kernel meta chain is pinned' "$F3_MENU_FILE" \
    || fail 'the prior-kernel-installed + beyond-ceiling state must annotate the apt-upgrade hazard on the per-kernel remedy menu'
[[ "$(cat "$F3_PROMPT_COUNT_FILE")" -eq 3 ]] \
    || fail "the F3 menu drill must render level-1, level-2, level-1 (3 records), got: $(cat "$F3_PROMPT_COUNT_FILE")"
BOOT_BITCH_SESSION_PROTOCOL=0
KERNEL_BASELINE_B64=""

# ---- F3-2: the silent shapes (within-bound / honest absence / no fallback) --
# (a) The meta chain resolves WITHIN the declared ceiling (the 7.3 ceiling
# admits 7.3.4): the prior kernel is installed but an apt upgrade would NOT
# re-break the module — the menu must stay silent.
write_f3_fallback_fixture
write_f2_makelog zfs 2.4.4 7.3
mkdir -p "$fake_root/var/lib/apt/lists"
cat > "$fake_root/var/lib/apt/lists/tuxedo_Packages" <<'PACKAGES'
Package: linux-image-tuxedo
Version: 7.3.4.2
Depends: linux-image-7.3.4+tux.1.1-txos-amd64 (= 7.3.4+tux.1.1-1)

PACKAGES
evidence_cache_invalidate
dpkg_path_owner_map_clear
recollect_kernel_inventory
baseline_text="$(diagnostic_kernel_inventory || true)"
baseline_text+=$'\n'"Kernel module build incompatibility: zfs 2.4.4 kernel=7.3.4+tux.1.1-txos-amd64 packages=zfs-dkms"
KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
BOOT_BITCH_SESSION_PROTOCOL=1
BOOT_BITCH_SESSION_REQUEST=7
F3_WB_FILE="$sandbox/f3-within-bound-menu.txt"
: > "$F3_WB_FILE"
printf '0' > "$sandbox/f3-within-bound-count.txt"
helper_menu_prompt() {
    local n=0
    n="$(cat "$sandbox/f3-within-bound-count.txt" 2>/dev/null || true)"
    n=$((n + 1))
    printf '%s' "$n" > "$sandbox/f3-within-bound-count.txt"
    printf 'PROMPT#%s args=%s\n%s\n' "$n" "$#" "$1" >> "$F3_WB_FILE"
    case "$n" in
        1) HELPER_MENU_ANSWER="2" ;;
        *) HELPER_MENU_ANSWER="0" ;;
    esac
    return 0
}
kernel_repo_latest_installability() { printf 'installable\n'; return 0; }
kernel_interactive_menu >"$sandbox/f3-within-bound-status.txt" 2>&1 || true
grep -q 'hazard: a future apt upgrade' "$F3_WB_FILE" \
    && fail 'a within-ceiling meta resolution must stay silent (no hazard annotation)'
BOOT_BITCH_SESSION_PROTOCOL=0
KERNEL_BASELINE_B64=""

# (b) The honest absence: the make.log declares NO ceiling, so no bound
# exists and no prior-kernel-installed proof derives — never a guess.
write_f3_fallback_fixture
write_f2_makelog zfs 2.4.4 ''
mkdir -p "$fake_root/var/lib/apt/lists"
cat > "$fake_root/var/lib/apt/lists/tuxedo_Packages" <<'PACKAGES'
Package: linux-image-tuxedo
Version: 7.3.4.2
Depends: linux-image-7.3.4+tux.1.1-txos-amd64 (= 7.3.4+tux.1.1-1)

PACKAGES
evidence_cache_invalidate
dpkg_path_owner_map_clear
recollect_kernel_inventory
baseline_text="$(diagnostic_kernel_inventory || true)"
baseline_text+=$'\n'"Kernel module build incompatibility: zfs 2.4.4 kernel=7.3.4+tux.1.1-txos-amd64 packages=zfs-dkms"
KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
BOOT_BITCH_SESSION_PROTOCOL=1
BOOT_BITCH_SESSION_REQUEST=7
F3_HA_FILE="$sandbox/f3-honest-absence-menu.txt"
: > "$F3_HA_FILE"
printf '0' > "$sandbox/f3-honest-absence-count.txt"
helper_menu_prompt() {
    local n=0
    n="$(cat "$sandbox/f3-honest-absence-count.txt" 2>/dev/null || true)"
    n=$((n + 1))
    printf '%s' "$n" > "$sandbox/f3-honest-absence-count.txt"
    printf 'PROMPT#%s args=%s\n%s\n' "$n" "$#" "$1" >> "$F3_HA_FILE"
    case "$n" in
        1) HELPER_MENU_ANSWER="2" ;;
        *) HELPER_MENU_ANSWER="0" ;;
    esac
    return 0
}
kernel_repo_latest_installability() { printf 'installable\n'; return 0; }
kernel_interactive_menu >"$sandbox/f3-honest-absence-status.txt" 2>&1 || true
grep -q 'hazard: a future apt upgrade' "$F3_HA_FILE" \
    && fail 'an entry with no declared ceiling must never annotate the hazard (honest absence)'
BOOT_BITCH_SESSION_PROTOCOL=0
KERNEL_BASELINE_B64=""

# (c) No prior-kernel state: the beyond-ceiling meta resolves, but no prior
# compatible kernel is installed (the fallback never happened) — the
# pre-fallback hazard is the F2 install-row annotation's surface, so the
# per-kernel remedy menu stays silent here.
write_f3_single_fixture
write_f2_makelog zfs 2.4.4 7.2
mkdir -p "$fake_root/var/lib/apt/lists"
cat > "$fake_root/var/lib/apt/lists/tuxedo_Packages" <<'PACKAGES'
Package: linux-image-tuxedo
Version: 7.3.4.2
Depends: linux-image-7.3.4+tux.1.1-txos-amd64 (= 7.3.4+tux.1.1-1)

PACKAGES
evidence_cache_invalidate
dpkg_path_owner_map_clear
recollect_kernel_inventory
baseline_text="$(diagnostic_kernel_inventory || true)"
baseline_text+=$'\n'"Kernel module build incompatibility: zfs 2.4.4 kernel=7.3.4+tux.1.1-txos-amd64 packages=zfs-dkms"
KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
BOOT_BITCH_SESSION_PROTOCOL=1
BOOT_BITCH_SESSION_REQUEST=7
F3_NF_FILE="$sandbox/f3-no-fallback-menu.txt"
: > "$F3_NF_FILE"
printf '0' > "$sandbox/f3-no-fallback-count.txt"
helper_menu_prompt() {
    local n=0
    n="$(cat "$sandbox/f3-no-fallback-count.txt" 2>/dev/null || true)"
    n=$((n + 1))
    printf '%s' "$n" > "$sandbox/f3-no-fallback-count.txt"
    printf 'PROMPT#%s args=%s\n%s\n' "$n" "$#" "$1" >> "$F3_NF_FILE"
    case "$n" in
        1) HELPER_MENU_ANSWER="1" ;;   # the single (failing) kernel
        *) HELPER_MENU_ANSWER="0" ;;
    esac
    return 0
}
kernel_repo_latest_installability() { printf 'installable\n'; return 0; }
kernel_interactive_menu >"$sandbox/f3-no-fallback-status.txt" 2>&1 || true
grep -q 'hazard: a future apt upgrade' "$F3_NF_FILE" \
    && fail 'a state without the installed prior kernel must stay silent (the F2 install-row annotation owns the pre-fallback hazard)'
BOOT_BITCH_SESSION_PROTOCOL=0
KERNEL_BASELINE_B64=""
# End of the F2/F3 scope: drop the fixture dpkg stub (the contract's last
# block) — nothing after this point runs under the harness environment.
unset -f dpkg fixture_cmpver_groups

# ---------------------------------------------------------------------------
# The Default-column evidence emission shape (the parser/emitter contract —
# the user's TUXEDO finding): the GUI parses the helper's ACTUAL emission —
# the human "Standard kernel: %1." marker for the explicit selection (the
# machine "explicit ..." classification line beside it carries the source
# detail) and the bare "unselected ..." lines for the honest unselected
# state.  Drive the REAL kernel_default_boot_evidence with stubbed readers
# across the honest shapes (a self-contained subshell — nothing leaks back
# into the harness).
# ---------------------------------------------------------------------------
(
    evd_root="$sandbox/evidence"
    mkdir -p "$evd_root/etc/default" "$evd_root/boot/grub" "$evd_root/boot/loader/entries"
    printf 'GRUB_DEFAULT=saved\n' > "$evd_root/etc/default/grub"
    grub_env_path() { printf '/boot/grub/grubenv\n'; }
    grub2_layout_detected() { return "${EVD_BLS:-1}"; }
    fedora_bls_entry_ids() { printf '7.2.0-fake\tabc123-7.2.0-fake\n'; }
    grubenv_saved_entry_classification() {
        printf 'resolved\tgnulinux-advanced-abc-7.1.8.2-tuxedo\t7.1.8.2-tuxedo\n'
    }
    boot_history_collect() { :; }
    TARGET_ROOT="$evd_root"
    TARGET_BOOTLOADER_BACKEND=grub

    # A: non-BLS explicit saved_entry -> the human marker + the machine line.
    : > "$evd_root/boot/grub/grubenv"
    RUNNING_HOST_MODE=1
    KERNEL_RUNNING='7.1.9.1-tuxedo'
    evd_out="$(kernel_default_boot_evidence)"
    printf '%s\n' "$evd_out" | grep -qx 'Standard kernel: 7.1.8.2-tuxedo.' \
        || fail 'explicit saved_entry emits the human "Standard kernel: <kver>." marker'
    printf '%s\n' "$evd_out" | grep -qx 'explicit 7.1.8.2-tuxedo source=saved-entry' \
        || fail 'explicit saved_entry keeps the machine classification line'
    [[ "$(printf '%s\n' "$evd_out" | wc -l)" -eq 2 ]] \
        || fail 'the explicit state emits exactly the two lines (human marker + classification)'

    # B: GRUB_DEFAULT is not saved -> the bare unselected line only.
    printf 'GRUB_DEFAULT=0\n' > "$evd_root/etc/default/grub"
    evd_out="$(kernel_default_boot_evidence)"
    printf '%s\n' "$evd_out" | grep -qx 'unselected fallback=7.1.9.1-tuxedo basis=running' \
        || fail 'the unselected state emits the bare fallback line'
    if printf '%s\n' "$evd_out" | grep -q 'Standard kernel'; then
        fail 'the unselected state must not emit a Standard kernel line'
    fi
    printf 'GRUB_DEFAULT=saved\n' > "$evd_root/etc/default/grub"

    # C: BLS explicit -> the human marker with the bls-default machine line.
    EVD_BLS=0
    printf 'saved_entry=abc123-7.2.0-fake\n' > "$evd_root/boot/grub/grubenv"
    evd_out="$(kernel_default_boot_evidence)"
    printf '%s\n' "$evd_out" | grep -qx 'Standard kernel: 7.2.0-fake.' \
        || fail 'BLS saved_entry emits the human Standard kernel marker'
    printf '%s\n' "$evd_out" | grep -qx 'explicit 7.2.0-fake source=bls-default' \
        || fail 'BLS saved_entry keeps the machine bls-default classification line'
    EVD_BLS=1

    # D: target scope without a boot-history proof -> the honest none line.
    rm -f "$evd_root/boot/grub/grubenv"
    RUNNING_HOST_MODE=0
    KERNEL_RUNNING=''
    BOOT_HISTORY_LAST_SUCCESSFUL_KERNEL=''
    evd_out="$(kernel_default_boot_evidence)"
    printf '%s\n' "$evd_out" | grep -qx 'unselected fallback=none' \
        || fail 'no provable fallback reports fallback=none'

    # E: a single installed kernel is automatically the standard (the user's
    # standard-kernel model, rule 3) — the explicit marker with source=single
    # (never the running/last-booted fallback marker).
    printf 'x' > "$evd_root/boot/vmlinuz-7.3.0-single"
    RUNNING_HOST_MODE=1
    KERNEL_RUNNING='7.3.0-single'
    evd_out="$(kernel_default_boot_evidence)"
    printf '%s\n' "$evd_out" | grep -qx 'Standard kernel: 7.3.0-single.' \
        || fail 'a single installed kernel emits the Standard kernel marker'
    printf '%s\n' "$evd_out" | grep -qx 'explicit 7.3.0-single source=single' \
        || fail 'the single-kernel standard keeps the source=single machine line'
    if printf '%s\n' "$evd_out" | grep -q 'unselected'; then
        fail 'the single-kernel standard must not emit an unselected fallback line'
    fi
    rm -f "$evd_root/boot/vmlinuz-7.3.0-single"
)

# ---------------------------------------------------------------------------
# The saved_entry classification + menuentry resolver contract (the user's
# live TUXEDO finding): the make-default claimed a switch while the grubenv
# still held the version-less title `TUXEDO OS GNU/Linux` — the resolver
# could not see the stock `$menuentry_id_option 'id'` form and fell back to
# the TITLE, and the classification's kver-substring test could not map the
# title back to a kernel, so the fresh diagnostic stayed "unselected".  The
# SHARED resolver now parses BOTH id forms (--id and $menuentry_id_option)
# and drives both directions (id-for-kernel + kernel-for-selection, the
# id-or-title per-segment match GRUB itself uses).  The user's exact
# grub.cfg shape (the live recording) pins the behavior: the simple entry's
# title and gnulinux-simple id resolve to the kernel that entry loads, the
# advanced id-chain resolves to the older kernel, and the stale shapes
# (a title naming no entry, a chain naming a removed kernel) stay honest —
# never a silent resolve.
# ---------------------------------------------------------------------------
(
    cls_root="$sandbox/classification"
    mkdir -p "$cls_root/etc/default" "$cls_root/boot/grub"
    printf 'GRUB_DEFAULT=saved\n' > "$cls_root/etc/default/grub"
    cat > "$cls_root/boot/grub/grub.cfg" <<'EOCFG'
menuentry 'TUXEDO OS GNU/Linux' --class tuxedo --class gnu-linux --class gnu --class os $menuentry_id_option 'gnulinux-simple-11111111-2222-3333-4444-555555555555' {
	linux	/@/boot/vmlinuz-7.3.9+tux.1.1-txos-amd64 root=UUID=11111111-2222-3333-4444-555555555555 ro
}
submenu 'Advanced options for TUXEDO OS GNU/Linux' $menuentry_id_option 'gnulinux-advanced-11111111-2222-3333-4444-555555555555' {
	menuentry 'TUXEDO OS GNU/Linux, with Linux 7.3.9+tux.1.1-txos-amd64' --class tuxedo $menuentry_id_option 'gnulinux-7.3.9+tux.1.1-txos-amd64-advanced-11111111-2222-3333-4444-555555555555' {
		linux	/@/boot/vmlinuz-7.3.9+tux.1.1-txos-amd64 root=UUID=11111111-2222-3333-4444-555555555555 ro
	}
	menuentry 'TUXEDO OS GNU/Linux, with Linux 7.2.13+tux.1.1-tuxedo-amd64' --class tuxedo $menuentry_id_option 'gnulinux-7.2.13+tux.1.1-tuxedo-amd64-advanced-11111111-2222-3333-4444-555555555555' {
		linux	/@/boot/vmlinuz-7.2.13+tux.1.1-tuxedo-amd64 root=UUID=11111111-2222-3333-4444-555555555555 ro
	}
}
EOCFG
    # The installed images the resolved kver must prove against (the round-74
    # residue gate: an entry for a REMOVED kernel never resolves).
    touch "$cls_root/boot/vmlinuz-7.3.9+tux.1.1-txos-amd64" \
        "$cls_root/boot/vmlinuz-7.2.13+tux.1.1-tuxedo-amd64"
    grub_config_path() { printf '/boot/grub/grub.cfg\n'; }
    grub_env_path() { printf '/boot/grub/grubenv\n'; }
    grub2_layout_detected() { return 1; }
    TARGET_ROOT="$cls_root"

    # F1: the forward resolver returns the REAL ids (never the version-less
    # title the pre-round parser fell back to — the write's read-back proof
    # would have short-circuited on the title and claimed a phantom switch).
    cls_id="$(grub_menuentry_id_for_kernel 7.3.9+tux.1.1-txos-amd64)"
    [[ "$cls_id" == 'gnulinux-simple-11111111-2222-3333-4444-555555555555' ]] \
        || fail "the forward resolver returns the simple entry's \$menuentry_id_option id, got: ${cls_id:-<empty>}"
    cls_id="$(grub_menuentry_id_for_kernel 7.2.13+tux.1.1-tuxedo-amd64)"
    [[ "$cls_id" == 'gnulinux-advanced-11111111-2222-3333-4444-555555555555>gnulinux-7.2.13+tux.1.1-tuxedo-amd64-advanced-11111111-2222-3333-4444-555555555555' ]] \
        || fail "the forward resolver returns the advanced id-chain, got: ${cls_id:-<empty>}"

    # F2: the reverse walk resolves the exact selector forms GRUB matches —
    # the simple entry's TITLE (the user's live saved_entry) and its id.
    cls_kver="$(grub_menuentry_kernel_for_selection 'TUXEDO OS GNU/Linux')"
    [[ "$cls_kver" == '7.3.9+tux.1.1-txos-amd64' ]] \
        || fail "the simple entry's title resolves to its kernel, got: ${cls_kver:-<empty>}"
    cls_kver="$(grub_menuentry_kernel_for_selection 'gnulinux-simple-11111111-2222-3333-4444-555555555555')"
    [[ "$cls_kver" == '7.3.9+tux.1.1-txos-amd64' ]] \
        || fail "the simple entry's id resolves to its kernel, got: ${cls_kver:-<empty>}"
    cls_kver="$(grub_menuentry_kernel_for_selection 'gnulinux-advanced-11111111-2222-3333-4444-555555555555>gnulinux-7.2.13+tux.1.1-tuxedo-amd64-advanced-11111111-2222-3333-4444-555555555555')"
    [[ "$cls_kver" == '7.2.13+tux.1.1-tuxedo-amd64' ]] \
        || fail "the advanced id-chain resolves to the older kernel, got: ${cls_kver:-<empty>}"
    cls_kver="$(grub_menuentry_kernel_for_selection 'Advanced options for TUXEDO OS GNU/Linux>TUXEDO OS GNU/Linux, with Linux 7.2.13+tux.1.1-tuxedo-amd64')"
    [[ "$cls_kver" == '7.2.13+tux.1.1-tuxedo-amd64' ]] \
        || fail "the title-chain resolves to the older kernel, got: ${cls_kver:-<empty>}"

    # F3: the classification emits the resolved/stale/unmatched trio.
    printf 'saved_entry=TUXEDO OS GNU/Linux\n' > "$cls_root/boot/grub/grubenv"
    cls_out="$(grubenv_saved_entry_classification)"
    printf '%s\n' "$cls_out" | grep -qx $'resolved\tTUXEDO OS GNU/Linux\t7.3.9+tux.1.1-txos-amd64' \
        || fail "the classification resolves the title saved_entry, got: $(printf '%s' "$cls_out" | tr '\t' '|')"
    printf 'saved_entry=gnulinux-simple-11111111-2222-3333-4444-555555555555\n' > "$cls_root/boot/grub/grubenv"
    cls_out="$(grubenv_saved_entry_classification)"
    printf '%s\n' "$cls_out" | grep -qx $'resolved\tgnulinux-simple-11111111-2222-3333-4444-555555555555\t7.3.9+tux.1.1-txos-amd64' \
        || fail "the classification resolves the simple-id saved_entry, got: $(printf '%s' "$cls_out" | tr '\t' '|')"

    # F4: the stale shape — a title naming NO entry stays stale (never a
    # silent resolve), and a value naming an entry whose kernel image is
    # gone (the round-74 residue shape) is stale too.
    printf 'saved_entry=TUXEDO OS (removed)\n' > "$cls_root/boot/grub/grubenv"
    cls_out="$(grubenv_saved_entry_classification)"
    printf '%s\n' "$cls_out" | grep -qx $'stale\tTUXEDO OS (removed)' \
        || fail "an unresolvable saved_entry stays stale, got: $(printf '%s' "$cls_out" | tr '\t' '|')"
    rm -f "$cls_root/boot/vmlinuz-7.2.13+tux.1.1-tuxedo-amd64"
    printf 'saved_entry=gnulinux-advanced-11111111-2222-3333-4444-555555555555>gnulinux-7.2.13+tux.1.1-tuxedo-amd64-advanced-11111111-2222-3333-4444-555555555555\n' > "$cls_root/boot/grub/grubenv"
    cls_out="$(grubenv_saved_entry_classification)"
    if printf '%s\n' "$cls_out" | grep -q '^resolved'; then
        fail 'a saved_entry naming an entry whose kernel image is gone must stay unresolved (the residue shape)'
    fi
    touch "$cls_root/boot/vmlinuz-7.2.13+tux.1.1-tuxedo-amd64"

    # F5: the unmatched shape (GRUB_DEFAULT != saved).
    printf 'saved_entry=TUXEDO OS (removed)\n' > "$cls_root/boot/grub/grubenv"
    printf 'GRUB_DEFAULT=0\n' > "$cls_root/etc/default/grub"
    cls_out="$(grubenv_saved_entry_classification)"
    printf '%s\n' "$cls_out" | grep -qx $'unmatched\tTUXEDO OS (removed)\t0' \
        || fail "a non-saved GRUB_DEFAULT reports the unmatched shape, got: $(printf '%s' "$cls_out" | tr '\t' '|')"
)

# ---- D-round chain-hold evidence split (the user's live finding) ------------
# The apt-mark showhold output holding BOTH the unversioned metas AND the
# versioned per-kernel packages must split into KERNEL_METAPACKAGES_HELD (the
# metas) while KERNEL_HELD stays the combined apply-machinery set.  A versioned
# package whose stripped name collapses to a bare prefix (linux-image) must
# never be misclassified as the unversioned meta (linux-image-tuxedo).
(
    write_tuxedo_fixture
    recollect_kernel_inventory
    target_has_executable() { return 0; }
    run_selected_chroot() {
        printf '%s\n' \
            'linux-image-tuxedo' \
            'linux-headers-tuxedo-amd64' \
            'linux-image-7.1.9.1-tuxedo-amd64' \
            'linux-headers-7.1.9.1-tuxedo-amd64'
        return 0
    }
    kernel_hold_state_probe
    [[ "$KERNEL_HOLD_BACKEND" == apt-mark ]] \
        || fail "hold backend must be apt-mark, got ${KERNEL_HOLD_BACKEND:-<empty>}"
    [[ "${#KERNEL_HELD[@]}" -eq 4 ]] \
        || fail "KERNEL_HELD must carry the combined set (4), got ${#KERNEL_HELD[@]}"
    [[ "${#KERNEL_METAPACKAGES_HELD[@]}" -eq 2 ]] \
        || fail "KERNEL_METAPACKAGES_HELD must carry exactly 2 metas, got ${#KERNEL_METAPACKAGES_HELD[@]}"
    kernel_in_list 'linux-image-tuxedo' "${KERNEL_METAPACKAGES_HELD[@]}" \
        || fail 'linux-image-tuxedo must be classified as a held meta'
    kernel_in_list 'linux-headers-tuxedo-amd64' "${KERNEL_METAPACKAGES_HELD[@]}" \
        || fail 'linux-headers-tuxedo-amd64 must be classified as a held meta'
    ! kernel_in_list 'linux-image-7.1.9.1-tuxedo-amd64' "${KERNEL_METAPACKAGES_HELD[@]}" \
        || fail 'a versioned image must NOT be classified as a held meta'
    ! kernel_in_list 'linux-headers-7.1.9.1-tuxedo-amd64' "${KERNEL_METAPACKAGES_HELD[@]}" \
        || fail 'a versioned header must NOT be classified as a held meta'
)

# ---- F1: the probe must not leak the classification loop's status -----------
# Holding ONLY a versioned package (no metas) must still return 0 — the pre-fix
# `&& …+=()` list's status leaked 1 for the last non-meta line and failed the
# hold read-back under set -e ("The kernel hold state could not be read.").
(
    write_tuxedo_fixture
    recollect_kernel_inventory
    target_has_executable() { return 0; }
    run_selected_chroot() { printf '%s\n' 'linux-image-7.1.9.1-tuxedo-amd64'; return 0; }
    kernel_hold_state_probe
    rc=$?
    [[ "$rc" -eq 0 ]] \
        || fail "kernel_hold_state_probe must return 0 holding only a versioned package, got $rc"
    [[ "${#KERNEL_HELD[@]}" -eq 1 ]] \
        || fail "KERNEL_HELD must carry exactly 1 entry, got ${#KERNEL_HELD[@]}"
    [[ "${#KERNEL_METAPACKAGES_HELD[@]}" -eq 0 ]] \
        || fail "no meta must be classified, got ${KERNEL_METAPACKAGES_HELD[*]}"
)

# ---- F2: per-backend metapackage classification (rpm) -----------------------
# kernel_metapackages must derive the TRUE chain metas (kernel + the -matched
# metas — never the versioned subpackages, whose names collide on rpm), and the
# classifier must recognise every member as a meta (never a versioned hold).
(
    TARGET_PACKAGE_MANAGER=rpm
    target_rpm_package_installed() {
        case "$1" in
            kernel|kernel-devel-matched|kernel-modules-extra-matched) return 0 ;;
            *) return 1 ;;
        esac
    }
    metas="$(kernel_metapackages)"
    for m in kernel kernel-devel-matched kernel-modules-extra-matched; do
        grep -qxF "$m" <<<"$metas" \
            || fail "rpm meta $m missing from kernel_metapackages: $(printf '%s' "$metas" | tr '\n' ' ')"
    done
    [[ "$(printf '%s\n' "$metas" | grep -c .)" -eq 3 ]] \
        || fail "kernel_metapackages must yield exactly the 3 rpm chain metas, got: $(printf '%s' "$metas" | tr '\n' ' ')"
    KERNEL_METAPACKAGES=(kernel kernel-devel-matched kernel-modules-extra-matched)
    kernel_hold_entry_in_metapackages 'kernel' || fail 'kernel must classify as a held meta'
    kernel_hold_entry_in_metapackages 'kernel-devel-matched' || fail 'kernel-devel-matched must classify as a held meta'
    kernel_hold_entry_in_metapackages 'kernel-modules-extra-matched' || fail 'kernel-modules-extra-matched must classify as a held meta'
    ! kernel_hold_entry_in_metapackages 'kernel-core' || fail 'kernel-core (a versioned subpackage) must NOT classify as a held meta'
    ! kernel_hold_entry_in_metapackages 'kernel-core=7.3.8-200.fc44' || fail 'a versioned kernel-core entry must NOT classify as a held meta'
)

# ---- F2: the rpm hold probe classifies the chain metas (name + evr) ---------
# dnf5 versionlock ALWAYS stores name + evr (even for a bare meta name — the
# round-50 premise is false).  The probe keeps the name+evr pair in KERNEL_HELD
# and the NAME-classifier lands the chain metas (bare name) in
# KERNEL_METAPACKAGES_HELD (the chain-hold evidence), never in the versioned
# `Kernel held:` set.
(
    TARGET_PACKAGE_MANAGER=rpm
    KERNEL_METAPACKAGES=(kernel kernel-devel-matched kernel-modules-extra-matched)
    KERNEL_INVENTORY_VERSIONS=(6.12.0-1.fc42)
    KERNEL_INVENTORY_PKGS=('kernel-core-6.12.0-1.fc42.x86_64,kernel-modules-6.12.0-1.fc42.x86_64')
    rpm_dnf_tool() { printf 'dnf5\n'; return 0; }
    run_selected_chroot() {
        printf '%s\n' \
            'Package name: kernel' \
            'evr = 6.12.0-1.fc42' \
            'Package name: kernel-devel-matched' \
            'evr = 6.12.0-1.fc42'
        return 0
    }
    kernel_hold_state_probe
    [[ "$KERNEL_HOLD_BACKEND" == dnf5-versionlock ]] \
        || fail "rpm hold backend must be dnf5-versionlock, got ${KERNEL_HOLD_BACKEND:-<empty>}"
    [[ "${#KERNEL_HELD[@]}" -eq 2 ]] \
        || fail "KERNEL_HELD must carry the 2 held name+evr entries, got ${#KERNEL_HELD[@]}: ${KERNEL_HELD[*]}"
    kernel_in_list 'kernel=6.12.0-1.fc42' "${KERNEL_HELD[@]}" \
        || fail "the kernel meta must be held as name+evr, got ${KERNEL_HELD[*]}"
    [[ "${#KERNEL_METAPACKAGES_HELD[@]}" -eq 2 ]] \
        || fail "KERNEL_METAPACKAGES_HELD must carry the 2 held metas (bare name), got ${#KERNEL_METAPACKAGES_HELD[@]}: ${KERNEL_METAPACKAGES_HELD[*]}"
    kernel_in_list 'kernel' "${KERNEL_METAPACKAGES_HELD[@]}" || fail 'kernel must be a held meta'
    kernel_in_list 'kernel-devel-matched' "${KERNEL_METAPACKAGES_HELD[@]}" || fail 'kernel-devel-matched must be a held meta'
)

# ---- F2: the rpm versioned-vs-meta split (the NAME classifier) --------------
# A versionlock list holding BOTH a versioned kernel subpackage (name + evr)
# and a chain meta (name + evr — dnf5 ALWAYS stores the evr) must split by
# NAME: the `kernel-core=<evr>` entry lands in the versioned held set, the
# `kernel=<evr>` entry lands in KERNEL_METAPACKAGES_HELD (by its bare name).
# The pre-fix evr-presence discriminator misread the bare-name premise (the
# round-50 false premise): both entries carry an evr, so only the NAME against
# the chain meta set can tell them apart.
(
    TARGET_PACKAGE_MANAGER=rpm
    KERNEL_METAPACKAGES=(kernel kernel-devel-matched kernel-modules-extra-matched)
    KERNEL_INVENTORY_VERSIONS=(7.3.8-200.fc44)
    KERNEL_INVENTORY_PKGS=('kernel-core-7.3.8-200.fc44.x86_64,kernel-modules-7.3.8-200.fc44.x86_64')
    rpm_dnf_tool() { printf 'dnf5\n'; return 0; }
    run_selected_chroot() {
        printf '%s\n' \
            'Package name: kernel-core' \
            'evr = 7.3.8-200.fc44' \
            'Package name: kernel' \
            'evr = 7.3.8-200.fc44'
        return 0
    }
    kernel_hold_state_probe
    [[ "$KERNEL_HOLD_BACKEND" == dnf5-versionlock ]] \
        || fail "rpm hold backend must be dnf5-versionlock, got ${KERNEL_HOLD_BACKEND:-<empty>}"
    # The versioned entry and the chain meta are both held as name=evr (dnf5
    # stores the evr even for a meta).
    kernel_in_list 'kernel-core=7.3.8-200.fc44' "${KERNEL_HELD[@]}" \
        || fail "the versioned entry must be held as name=evr, got ${KERNEL_HELD[*]}"
    kernel_in_list 'kernel=7.3.8-200.fc44' "${KERNEL_HELD[@]}" \
        || fail "the chain meta must be held as name=evr, got ${KERNEL_HELD[*]}"
    [[ "${#KERNEL_METAPACKAGES_HELD[@]}" -eq 1 ]] \
        || fail "only the chain meta must classify as a held meta, got ${KERNEL_METAPACKAGES_HELD[*]}"
    kernel_in_list 'kernel' "${KERNEL_METAPACKAGES_HELD[@]}" || fail 'kernel must be a held meta'
    ! kernel_in_list 'kernel-core' "${KERNEL_METAPACKAGES_HELD[@]}" \
        || fail 'the versioned kernel-core must NOT classify as a held meta'
    ! kernel_in_list 'kernel-core=7.3.8-200.fc44' "${KERNEL_METAPACKAGES_HELD[@]}" \
        || fail 'the name=evr form must never classify as a held meta'
)

# ---- F2: per-backend metapackage classification (pacman) --------------------
# The pacman meta ring keeps only the kernel image + -headers names; the
# -firmware companion is never a meta.
(
    TARGET_PACKAGE_MANAGER=pacman
    pacman_kernel_packages() {
        printf '%s\n' linux linux-lts linux-headers linux-lts-headers linux-zen linux-firmware
    }
    metas="$(kernel_metapackages)"
    for m in linux linux-lts linux-headers linux-lts-headers linux-zen; do
        grep -qxF "$m" <<<"$metas" \
            || fail "pacman meta $m missing from kernel_metapackages: $(printf '%s' "$metas" | tr '\n' ' ')"
    done
    ! grep -qxF 'linux-firmware' <<<"$metas" \
        || fail "linux-firmware must never be a pacman meta: $(printf '%s' "$metas" | tr '\n' ' ')"
)

# ---- F3: the strict matcher (dnf5-versionlock): name for metas, name+evr ----
# for the versioned subpackages.  A versioned target (a NEVRA) is "already
# held" only against its own name+evr held entry; a chain-meta target
# (`kernel`) matches its own name regardless of the stored evr (the meta lock
# is `kernel=<installed>`).  A NEVRA must never match a chain-meta name, and a
# chain meta must never match a versioned subpackage entry.
(
    KERNEL_HOLD_BACKEND=dnf5-versionlock
    KERNEL_METAPACKAGES=(kernel kernel-devel-matched kernel-modules-extra-matched)
    kernel_hold_entry_in_held_strict 'kernel-core-7.3.6-200.fc44.x86_64' 'kernel-core=7.3.6-200.fc44' \
        || fail 'the strict matcher must match a NEVRA against its own name+evr held entry'
    kernel_hold_entry_in_held_strict 'kernel-core=7.3.6-200.fc44' 'kernel-core=7.3.6-200.fc44' \
        || fail 'the strict matcher must match the name=evr form against itself'
    ! kernel_hold_entry_in_held_strict 'kernel-core-7.3.6-200.fc44.x86_64' 'kernel' \
        || fail 'a versioned NEVRA must NOT match the chain-meta name'
    ! kernel_hold_entry_in_held_strict 'kernel' 'kernel-core=7.3.6-200.fc44' \
        || fail 'a chain meta must NOT match a versioned subpackage entry'
    # The chain meta matches by NAME regardless of the stored evr.
    kernel_hold_entry_in_held_strict 'kernel' 'kernel=7.3.6-200.fc44' \
        || fail 'the strict matcher must match a chain meta by name against its stored name+evr'
    kernel_hold_entry_in_held_strict 'kernel=7.3.6-200.fc44' 'kernel' \
        || fail 'the strict matcher must match a chain meta name+evr against the bare name'
    ! kernel_hold_entry_in_held_strict 'kernel-core' 'kernel-core=7.3.6-200.fc44' \
        || fail 'a bare versioned-subpackage name (no evr) must NOT match its name+evr entry'
    ! kernel_hold_entry_in_held_strict 'kernel-core-7.3.6-200.fc44.x86_64' 'kernel-modules=7.3.6-200.fc44' \
        || fail 'the strict matcher must not match a different package name'
    # The cross-kernel collision (the r27/r55 name-matcher class): ONE kernel's
    # held name+evr must never satisfy ANOTHER kernel's same-family package.
    # A NAME-only match equates kernel-core=<A> with kernel-core-<B> and would
    # let the other kernel's hold satisfy this kernel's hold/removal/unhold
    # read-back.  Both directions must refuse.
    ! kernel_hold_entry_in_held_strict 'kernel-core-7.3.6-200.fc44.x86_64' 'kernel-core=7.3.5-200.fc44' \
        || fail "kernel A's held kernel-core=<A> must NOT satisfy kernel B (cross-kernel name collision)"
    ! kernel_hold_entry_in_held_strict 'kernel-core-7.3.5-200.fc44.x86_64' 'kernel-core=7.3.6-200.fc44' \
        || fail "the cross-kernel collision must refuse both directions (B's package vs A's hold)"
    ! kernel_hold_entry_in_held_strict 'kernel-modules-7.3.6-200.fc44.x86_64' 'kernel-modules=7.3.5-200.fc44' \
        || fail "kernel A's held kernel-modules=<A> must NOT satisfy kernel B's modules"
)

# ---- F5: the chain release never deletes the versioned holds ----------------
# With ONLY a versioned per-kernel hold active, a chain release (unhold meta)
# must find no bare-name meta entries to delete: the versioned holds survive
# untouched.  The pre-fix bare-name collision let the bare meta target match
# the versioned hold and `versionlock delete <bare-name>` removed it.
(
    TARGET_PACKAGE_MANAGER=rpm
    KERNEL_METAPACKAGES=(kernel kernel-devel-matched kernel-modules-extra-matched)
    KERNEL_INVENTORY_VERSIONS=(7.3.8-200.fc44)
    KERNEL_INVENTORY_PKGS=('kernel-core-7.3.8-200.fc44.x86_64,kernel-modules-7.3.8-200.fc44.x86_64')
    rpm_dnf_tool() { printf 'dnf5\n'; return 0; }
    run_selected_chroot() {
        printf '%s\n' \
            'Package name: kernel-core' \
            'evr = 7.3.8-200.fc44' \
            'Package name: kernel-modules' \
            'evr = 7.3.8-200.fc44'
        return 0
    }
    : > "$sandbox/chain-release-delete.log"
    run_chroot_try() {
        printf '%s\n' "$*" >> "$sandbox/chain-release-delete.log"
        CHROOT_TRY_RC=0
        CHROOT_TRY_OUTPUT=''
        return 0
    }
    status_line=""
    repair_change_status() { status_line="$1|$2"; }
    msg_log() { :; }
    REPAIR_CHANGE_STATUS_COLLECT=0
    REPAIR_CHANGE_STATUS_COLLECTED=()
    kernel_hold_apply unhold meta
    if grep -q 'versionlock delete' "$sandbox/chain-release-delete.log" 2>/dev/null; then
        fail "the chain release must NOT issue a versionlock delete for the versioned holds: $(cat "$sandbox/chain-release-delete.log")"
    fi
    [[ "$status_line" == "kernels:unhold|unchanged|reason:kernel-hold-already|param:released" ]] \
        || fail "the chain release must report the proven no-op, got: $status_line"
    # The versioned holds are still held (nothing was deleted).
    kernel_hold_state_probe
    kernel_in_list 'kernel-core=7.3.8-200.fc44' "${KERNEL_HELD[@]}" \
        || fail "the chain release must leave the versioned hold intact, got ${KERNEL_HELD[*]}"
    [[ "${#KERNEL_METAPACKAGES_HELD[@]}" -eq 0 ]] \
        || fail "no meta must be classified as held, got ${KERNEL_METAPACKAGES_HELD[*]}"
)

# ---- F6: the two-kernel cross-kernel collision read-backs (the r27/r55 ------
# name-matcher class).  On dnf5-versionlock a held versioned subpackage is
# stored name+evr, so kernel A's held `kernel-core=<A>` must NEVER satisfy
# kernel B's removal gate (kernel_hold_kernel_has_held) nor kernel B's hold
# read-back (kernel_hold_apply's delta/read-back) — a NAME-only match would
# equate same-family packages across kernels and either wrongly suppress B's
# removal rows or wrongly no-op B's hold as "already held".  Drives the REAL
# consumers with a two-kernel rpm inventory (the recording-fake pattern: the
# held storage and the write are stubbed; the strict matcher runs real).
(
    TARGET_PACKAGE_MANAGER=rpm
    KERNEL_HOLD_BACKEND=dnf5-versionlock
    KERNEL_METAPACKAGES=(kernel kernel-devel-matched kernel-modules-extra-matched)
    KERNEL_INVENTORY_VERSIONS=(6.12.0-1.fc42.x86_64 6.12.0-2.fc42.x86_64)
    KERNEL_INVENTORY_PKGS=(
        'kernel-core-6.12.0-1.fc42.x86_64,kernel-modules-6.12.0-1.fc42.x86_64'
        'kernel-core-6.12.0-2.fc42.x86_64,kernel-modules-6.12.0-2.fc42.x86_64'
    )
    KERNEL_LATEST=6.12.0-2.fc42.x86_64
    rpm_dnf_tool() { printf 'dnf5\n'; return 0; }

    # The recording-fake held storage (name+evr, the dnf5 versionlock stored
    # form): kernel A is held; kernel B is the target.  It is a FILE, not an
    # array — kernel_hold_write runs in a command-substitution subshell (the
    # "config-edit backends return the backup path" discipline), so an in-memory
    # mutation there never reaches the parent; the file carries it across.
    FAKE_HELD_FILE="$sandbox/f6-held.txt"
    printf '%s\n' 'kernel-core=6.12.0-1.fc42' 'kernel-modules=6.12.0-1.fc42' > "$FAKE_HELD_FILE"
    kernel_hold_state_probe() {
        local line
        KERNEL_HELD=()
        while IFS= read -r line; do
            [[ -n "$line" ]] && KERNEL_HELD+=("$line")
        done < "$FAKE_HELD_FILE"
        KERNEL_METAPACKAGES_HELD=()
        KERNEL_HOLD_BACKEND=dnf5-versionlock
        KERNEL_HOLD_UNSUPPORTED=""
        return 0
    }
    APPLY_LOG="$sandbox/f6-hold-apply.log"
    : > "$APPLY_LOG"
    run_chroot_try() {
        printf '%s\n' "$*" >> "$APPLY_LOG"
        local arg in_pkgs=0
        for arg in "$@"; do
            if (( in_pkgs == 1 )); then
                # versionlock add stores name+evr (the arch dropped) — model the
                # real storage shape so the read-back sees B's name+evr entries.
                printf '%s\n' "$(kernel_hold_entry_versioned "$arg" 2>/dev/null || printf '%s' "$arg")" >> "$FAKE_HELD_FILE"
                continue
            fi
            [[ "$arg" == add ]] && in_pkgs=1
        done
        CHROOT_TRY_RC=0
        CHROOT_TRY_OUTPUT=''
        return 0
    }
    status_line=""
    repair_change_status() { status_line="$1|$2"; }
    msg_log() { :; }
    REPAIR_CHANGE_STATUS_COLLECT=0
    REPAIR_CHANGE_STATUS_COLLECTED=()

    # Populate KERNEL_HELD from the fake storage before the direct read-backs
    # (kernel_hold_apply re-probes internally; these direct calls do not).
    kernel_hold_state_probe

    # Removal read-back: kernel A held must NOT gate kernel B's removal rows,
    # while it still gates A's own rows (the strict matcher still sees A).
    kernel_hold_kernel_has_held 1 \
        && fail "kernel A's held kernel-core=<A> must NOT suppress kernel B's removal (cross-kernel name collision)"
    kernel_hold_kernel_has_held 0 \
        || fail "kernel A's own hold must still gate A's removal rows"

    # Hold read-back: holding kernel B must fire a write for B — A's hold must
    # NOT make B "already held" — and B's NEVRA lands in the write, never A's.
    kernel_hold_apply hold versioned
    grep -q 'versionlock add' "$APPLY_LOG" \
        || fail "holding kernel B must write (A's hold must not satisfy B's hold read-back), got: $(tr '\n' ' ' < "$APPLY_LOG")"
    grep -q 'kernel-core-6.12.0-2.fc42.x86_64' "$APPLY_LOG" \
        || fail "holding kernel B must add B's kernel-core NEVRA, got: $(tr '\n' ' ' < "$APPLY_LOG")"
    grep -q 'kernel-core-6.12.0-1.fc42' "$APPLY_LOG" \
        && fail "holding kernel B must NOT re-add A's held NEVRA, got: $(tr '\n' ' ' < "$APPLY_LOG")"
    [[ "$status_line" == 'kernels:hold|changed' ]] \
        || fail "holding kernel B must report changed (never already-held), got: $status_line"
)

# ---- F4: the verify emits its verdict once (no duplicate verified: line) ----
(
    write_tuxedo_fixture
    target_has_executable() { return 0; }
    run_selected_chroot() { return 0; }
    recollect_kernel_inventory
    out="$(repair_kernel_verify 2>&1)"
    count="$(printf '%s\n' "$out" | grep -c '^Repair change status kernels:verify:' || true)"
    [[ "$count" -eq 1 ]] \
        || fail "repair_kernel_verify must emit exactly one kernels:verify status, got $count: $(printf '%s' "$out" | tr '\n' '|')"
    if printf '%s\n' "$out" | grep -q 'verified:'; then
        fail "repair_kernel_verify must NOT emit a duplicate verified: line: $(printf '%s' "$out" | tr '\n' '|')"
    fi
    printf '%s\n' "$out" | grep -q '^Repair change status kernels:verify: unchanged|reason:kernel-verified' \
        || fail "the verify verdict must be unchanged|reason:kernel-verified: $(printf '%s' "$out" | tr '\n' '|')"
)

# ---- D5: the interactive verify-kernel action emits exactly one status ------
# Selecting the Verify kernel global action reports the verify exactly once:
# the explicit action emits its kernels:verify status, and the immediate
# re-render (which drops the cached baseline + re-collects a now-consistent
# inventory) must NOT re-emit a second status via the consistent-inventory
# shortcut (the re-test's double-status defect).
(
    write_tuxedo_fixture
    FAKE_RUNNING=7.1.9.1-tuxedo-amd64
    recollect_kernel_inventory
    # Capture a STALE baseline (with the removable old kernel), then make the
    # LIVE state consistent (remove the old kernel) so the post-verify
    # re-collection finds nothing actionable.
    baseline_text="$(diagnostic_kernel_inventory || true)"
    rm -rf "$fake_root/usr/lib/modules/7.1.8.2-tuxedo-amd64" \
           "$fake_root/usr/src/linux-headers-7.1.8.2-tuxedo-amd64" \
           "$fake_root/usr/src/linux-headers-7.1.8.2-common"
    rm -f "$fake_root/boot/vmlinuz-7.1.8.2-tuxedo-amd64" \
          "$fake_root/boot/initrd.img-7.1.8.2-tuxedo-amd64" \
          "$fake_root/boot/System.map-7.1.8.2-tuxedo-amd64" \
          "$fake_root/boot/config-7.1.8.2-tuxedo-amd64"
    rm -f "$fake_root/var/lib/dpkg/info/linux-image-7.1.8.2-tuxedo-amd64.list" \
          "$fake_root/var/lib/dpkg/info/linux-modules-7.1.8.2-tuxedo-amd64.list" \
          "$fake_root/var/lib/dpkg/info/linux-headers-7.1.8.2-tuxedo-amd64.list" \
          "$fake_root/var/lib/dpkg/info/linux-headers-7.1.8.2-common-tuxedo.list"
    emulate_apply_removal linux-image-7.1.8.2-tuxedo-amd64 linux-modules-7.1.8.2-tuxedo-amd64 \
        linux-headers-7.1.8.2-tuxedo-amd64 linux-headers-7.1.8.2-common-tuxedo
    dpkg_path_owner_map_clear 2>/dev/null || true
    KERNEL_BASELINE_B64="$(printf '%s' "$baseline_text" | base64 | tr -d '\n')"
    REPAIR_CHANGE_STATUS_COLLECT=0
    REPAIR_CHANGE_STATUS_COLLECTED=()
    BOOT_BITCH_SESSION_PROTOCOL=1
    BOOT_BITCH_SESSION_REQUEST=7
    VERIFY_PROMPT_FILE="$sandbox/verify-prompt.txt"
    VERIFY_PROMPT_COUNT_FILE="$sandbox/verify-prompt-count.txt"
    : > "$VERIFY_PROMPT_FILE"
    printf '0' > "$VERIFY_PROMPT_COUNT_FILE"
    helper_menu_prompt() {
        local n=0 verify_num=""
        n="$(cat "$VERIFY_PROMPT_COUNT_FILE" 2>/dev/null || true)"
        n=$((n + 1))
        printf '%s' "$n" > "$VERIFY_PROMPT_COUNT_FILE"
        printf '%s\n' "$1" >> "$VERIFY_PROMPT_FILE"
        if (( n == 1 )); then
            # Select the Verify kernel global action by its own number.
            verify_num="$(printf '%s\n' "$1" | sed -n 's/^\([0-9]*\)) Verify kernel$/\1/p' | head -n1)"
            HELPER_MENU_ANSWER="$verify_num"
        else
            HELPER_MENU_ANSWER="0"
        fi
        return 0
    }
    status_line="$(kernel_interactive_menu 2>/dev/null || true)"
    verify_count="$(printf '%s\n' "$status_line" | grep -c '^Repair change status kernels:verify:' || true)"
    [[ "$verify_count" -eq 1 ]] \
        || fail "the interactive verify-kernel action must emit exactly one kernels:verify status, got $verify_count: $(printf '%s' "$status_line" | tr '\n' '|')"
)

echo 'kernels-cleanup-contract: PASS'
