# legacy/overlay.sh — legacy-only helper behaviour.
# shellcheck shell=bash
#
# shellcheck disable=SC2034
# The globals assigned here (STATE_ROOT, TARGET_OS_LEGACY, CHROOT_TRY_RC, ...)
# are consumed by the modern helper body this overlay is appended to, so
# ShellCheck cannot see their readers when the overlay is checked standalone.
#
# Appended verbatim to the generated legacy helper (legacy/boot-bitch-helper.sh)
# just before `main "$@"`, after the transformed modern body.  It must stay
# bash 3.1-parseable (it is not passed through the syntax transform) and must
# only use functions/variables the generated helper defines.
#
# Every override here is evidence-gated: the modern behaviour is reused
# whenever the modern prerequisite is present (read_target_os_modern,
# grub_unavailable_reason_modern, adaptive_grub_repair_modern,
# diagnostic_repair_capabilities_modern, mount_special_modern, ..._modern).
# The modern helper (scripts/boot-bitch-helper.sh) is never modified.

# bash 3.1 has no BASHPID.  Read THIS shell's PID through /proc/self/stat
# with the read builtin in the current shell, never through a command
# substitution (which would report the subshell's PID).  The result is handed
# back in LEGACY_CURRENT_PID because bash 3.1 has no nameref variables.  A
# failed or malformed read leaves it empty and returns nonzero so every sweep
# caller can fail closed to a safe no-sweep instead of falling back to $$.
LEGACY_CURRENT_PID=""
legacy_current_shell_pid()
{
    local stat="" pid=""
    LEGACY_CURRENT_PID=""
    [[ -r /proc/self/stat ]] || return 1
    IFS= read -r stat 2>/dev/null < /proc/self/stat || [[ -n "$stat" ]] || return 1
    # /proc/self/stat starts with the PID; the following parenthesized comm
    # may itself contain spaces or ')', so never split the whole line.
    pid="${stat%% *}"
    [[ "$pid" =~ ^[0-9]+$ ]] || return 1
    LEGACY_CURRENT_PID="$pid"
    return 0
}

# State root: /run does not exist on Debian Etch; fall back to /var/run.
if [[ -n "${BOOT_BITCH_STATE_ROOT:-}" ]]; then
    STATE_ROOT="$BOOT_BITCH_STATE_ROOT"
elif [[ -d /run ]]; then
    STATE_ROOT=/run/boot-bitch
else
    STATE_ROOT=/var/run/boot-bitch
fi

# A10-05 cancel surface.  The Qt3 GUI passes --cancel-file <path> (parsed by
# main() before the command verb) and its cancel() touches that file; the
# documented token form is CANCEL_TOKEN=<value> (environment) or
# --cancel-token <value>, checked against $SESSION_DIR/cancel.  Both may also
# arrive through the environment (an env CANCEL_TOKEN survives a direct
# invocation; sudo strips it, which is why the GUI uses the argv form).
CANCEL_FILE="${CANCEL_FILE:-}"
CANCEL_TOKEN="${CANCEL_TOKEN:-}"

# Round 28 (Debian Legacy #4): the round-27 probe-start cancel gate in
# run_selected_chroot reads this flag, but the port transforms assign it
# only inside the diagnostic runners (run_target_diagnostic /
# run_host_diagnostic_modern).  Every OTHER path through run_selected_chroot
# — repair simulations, shells, validate — must still see a defined value
# under `set -Eeuo pipefail`, so it is defaulted once here, before
# `main "$@"` dispatches any verb.  The gate stays diagnostic-only: the
# default is 0 and only the diagnostic runners set 1.
LEGACY_DIAGNOSTIC_IN_FLIGHT=0

# Interactive session handoff (Qt3 GUI, see legacy_session_apply).  Filled only
# from the --session-request / --menu-answer-file options, never from the
# caller's environment.
LEGACY_SESSION_REQUEST=""
LEGACY_SESSION_REQUEST_SEEN=""
LEGACY_MENU_ANSWER_FILE=""
LEGACY_MENU_ANSWER_FILE_SEEN=""

# Set by read_target_os when the root was confirmed through legacy release
# evidence instead of /etc/os-release.  Evidence wording only; never a gate.
TARGET_OS_LEGACY=0

# A12-02: the helper runs with whatever PATH its launcher inherited.  sudo's
# secure_path normally carries the sbin directories, but a root-launched GUI
# (`sudo env ...`), `--no-elevate` or the BOOT_BITCH_LEGACY_ELEVATE escape
# hatch can start the helper with a desktop PATH that lacks them, and on Etch
# cryptsetup (plus tune2fs, dmsetup, update-grub and the LVM tooling) lives
# in /sbin and /usr/sbin.  The standard system directories are prepended when
# missing (the helper is the root-only backend, so this only ever widens the
# lookup to the fixed system locations) and PATH is exported so every
# inherited `command -v`/`need`/`type -P` probe in the ported body resolves
# the same tools on every launch path.
case ":$PATH:" in
    *:/sbin:*) ;;
    *) PATH="/sbin:$PATH" ;;
esac
case ":$PATH:" in
    *:/usr/sbin:*) ;;
    *) PATH="/usr/sbin:$PATH" ;;
esac
export PATH
# The explicit cryptsetup gates additionally probe the standard locations
# through legacy_standard_tool_path (compat.sh, A12-02), so they never depend
# on the normalized PATH alone.

# ---------------------------------------------------------------------------
# Legacy root confirmation (/etc/os-release-less roots)
# ---------------------------------------------------------------------------

read_target_os()
{
    local version="" label=""
    if [[ -f "$TARGET_ROOT/etc/os-release" ]]; then
        read_target_os_modern
        return 0
    fi
    TARGET_OS_LEGACY=1
    # Etch-era roots may split /var and /usr onto separate LVs (the etch2
    # split-LV layout keeps the dpkg database on debian-var), so the dpkg
    # status pair alone is not reliable evidence: accept /etc/debian_version
    # paired with any one /etc-resident release file or the dpkg status pair.
    if [[ -f "$TARGET_ROOT/etc/debian_version" ]] \
        && { [[ -f "$TARGET_ROOT/var/lib/dpkg/status" ]] \
            || [[ -f "$TARGET_ROOT/var/lib/dpkg/status-old" ]] \
            || [[ -f "$TARGET_ROOT/etc/apt/sources.list" ]] \
            || [[ -f "$TARGET_ROOT/etc/inittab" ]]; }; then
        version="$(head -n1 "$TARGET_ROOT/etc/debian_version" 2>/dev/null || true)"
        TARGET_OS_ID="debian"
        TARGET_OS_LIKE=""
        TARGET_PRETTY="Debian (legacy root ${version:-unknown}, /etc/debian_version + release evidence)"
        log "Legacy root evidence accepted: /etc/debian_version + release evidence (split-mount safe; no /etc/os-release present)." | tee -a "$SESSION_LOG"
        return 0
    fi
    if [[ -f "$TARGET_ROOT/etc/redhat-release" ]] \
        && { [[ -d "$TARGET_ROOT/var/lib/rpm" ]] || [[ -f "$TARGET_ROOT/var/lib/rpm/Packages" ]]; }; then
        TARGET_OS_ID="rhel"
        TARGET_OS_LIKE=""
        TARGET_PRETTY="Red Hat (legacy root, /etc/redhat-release + rpm database)"
        log "Legacy root evidence accepted: /etc/redhat-release + rpm database (no /etc/os-release present)." | tee -a "$SESSION_LOG"
        return 0
    fi
    if [[ -f "$TARGET_ROOT/etc/SuSE-release" && -d "$TARGET_ROOT/var/lib/rpm" ]]; then
        TARGET_OS_ID="suse"
        TARGET_OS_LIKE=""
        TARGET_PRETTY="SUSE (legacy root, /etc/SuSE-release + rpm database)"
        log "Legacy root evidence accepted: /etc/SuSE-release + rpm database (no /etc/os-release present)." | tee -a "$SESSION_LOG"
        return 0
    fi
    label="$(legacy_root_evidence_label "$TARGET_ROOT")"
    fail "Mounted filesystem does not contain /etc/os-release and no legacy root evidence was found (/etc/debian_version + release evidence, /etc/redhat-release + rpm database, /etc/SuSE-release + rpm database; probed label: $label); root selection is not confirmed."
}

# ---------------------------------------------------------------------------
# dpkg ${db:Status-*} probe (dpkg 1.13 has no virtual status fields)
# ---------------------------------------------------------------------------

legacy_dpkg_query_virtual_status_supported()
{
    local out="" rc=0
    if [[ -n "${LEGACY_DPKG_VIRTUAL_STATUS:-}" ]]; then
        [[ "$LEGACY_DPKG_VIRTUAL_STATUS" == yes ]]
        return
    fi
    out="$(run_selected_chroot /usr/bin/env PATH=/usr/sbin:/usr/bin:/sbin:/bin \
        dpkg-query -W -f='${db:Status-Status}' dpkg 2>/dev/null)"
    rc=$?
    if (( rc == 0 )); then
        case "$out" in
            installed|not-installed|config-files|half-installed|unpacked|half-configured|triggers-awaited|triggers-pending|reinstreq)
                LEGACY_DPKG_VIRTUAL_STATUS=yes
                ;;
            *) LEGACY_DPKG_VIRTUAL_STATUS=no ;;
        esac
    else
        LEGACY_DPKG_VIRTUAL_STATUS=no
    fi
    [[ "$LEGACY_DPKG_VIRTUAL_STATUS" == yes ]]
}

# Print "installed" when the package is fully installed, nothing otherwise.
legacy_dpkg_status_field()
{
    local package="$1" status=""
    if legacy_dpkg_query_virtual_status_supported; then
        run_selected_chroot /usr/bin/env PATH=/usr/sbin:/usr/bin:/sbin:/bin \
            dpkg-query -W -f='${db:Status-Status}' "$package" 2>/dev/null || true
        return 0
    fi
    status="$(run_selected_chroot /usr/bin/env PATH=/usr/sbin:/usr/bin:/sbin:/bin \
        dpkg-query -W -f='${Status}' "$package" 2>/dev/null || true)"
    if [[ "$status" == "install ok installed" ]]; then
        printf 'installed\n'
    fi
    return 0
}

# Print "installed <version>" when fully installed, nothing otherwise.
legacy_dpkg_status_version()
{
    local package="$1" status=""
    if legacy_dpkg_query_virtual_status_supported; then
        run_selected_chroot /usr/bin/env PATH=/usr/sbin:/usr/bin:/sbin:/bin \
            dpkg-query -W -f='${db:Status-Status} ${Version}' "$package" 2>/dev/null || true
        return 0
    fi
    status="$(run_selected_chroot /usr/bin/env PATH=/usr/sbin:/usr/bin:/sbin:/bin \
        dpkg-query -W -f='${Status} ${Version}' "$package" 2>/dev/null || true)"
    case "$status" in
        "install ok installed "*) printf 'installed %s\n' "${status#install ok installed }" ;;
        "") ;;
        *) printf '%s\n' "$status" ;;
    esac
    return 0
}

dpkg_configuration_pending()
{
    local status_output="" rc=0
    set +e
    if legacy_dpkg_query_virtual_status_supported; then
        status_output="$(run_selected_chroot /usr/bin/env PATH=/usr/sbin:/usr/bin:/sbin:/bin \
            dpkg-query -W -f='${db:Status-Abbrev}\n' 2>/dev/null)"
    else
        status_output="$(run_selected_chroot /usr/bin/env PATH=/usr/sbin:/usr/bin:/sbin:/bin \
            dpkg-query -W -f='${Status}\n' 2>/dev/null)"
    fi
    rc=$?
    set -e
    (( rc == 0 )) || return 0
    if [[ "${LEGACY_DPKG_VIRTUAL_STATUS:-}" == yes ]]; then
        awk '$0 ~ /^ii( |$)/ { next } $0 ~ /^i/ { found=1 } END { exit found ? 0 : 1 }' <<<"$status_output"
    else
        awk '$0 == "install ok installed" { next } $1 == "install" { found=1 } END { exit found ? 0 : 1 }' <<<"$status_output"
    fi
}

target_package_installed()
{
    local package="$1" status=""
    [[ -n "$package" ]] || return 1
    if target_has_executable /usr/bin/dpkg-query /usr/sbin/dpkg-query /bin/dpkg-query; then
        status="$(legacy_dpkg_status_field "$package")"
        if [[ "$status" == "installed" ]]; then
            return 0
        fi
        return 1
    fi
    if target_has_executable /usr/bin/pacman /usr/bin/pacman-static; then
        run_selected_chroot /usr/bin/env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
            pacman --root / -Q "$package" >/dev/null 2>&1
        return $?
    fi
    if target_has_executable /sbin/apk /usr/sbin/apk /usr/bin/apk; then
        target_apk_package_installed "$package"
        return $?
    fi
    if [[ -f "$TARGET_ROOT/lib/apk/db/installed" ]]; then
        target_apk_package_installed "$package"
        return $?
    fi
    if target_has_executable /usr/bin/rpm /bin/rpm /usr/sbin/rpm; then
        target_rpm_package_installed "$package"
        return $?
    fi
    return 1
}

# ---------------------------------------------------------------------------
# GRUB legacy (update-grub / menu.lst) guarded branch
# ---------------------------------------------------------------------------

LEGACY_GRUB_BACKUP=""
LEGACY_GRUB_DECLARATIONS=""
LEGACY_GRUB_MANAGED=""
LEGACY_GRUB_VARIANT_MANIFEST=""

legacy_grub_legacy_target()
{
    [[ -f "$TARGET_ROOT/boot/grub/menu.lst" ]] || return 1
    target_has_executable /usr/sbin/update-grub /usr/bin/update-grub || return 1
    target_has_executable /usr/sbin/grub-mkconfig /usr/bin/grub-mkconfig && return 1
    return 0
}

# Escape a token for a BRE (sed) pattern. The bracket class carries the
# literal `]` first (the POSIX idiom: GNU sed/BRE has no escaped-] form) and
# the backslash immediately after it (a backslash cannot be the first member
# while `]` stays in the class: `[\\]` closes the bracket expression, so any
# class starting with `\` loses the `]` member). A9-06: the backslash and `|`
# are now members too - `|` is the delimiter the call sites use, so a raw `|`
# in a token would terminate the s-command pattern.
legacy_grub_sed_escape()
{
    printf '%s' "$1" | sed 's/[]\.*^$|[]/\\&/g'
}

# Escape a token for an ERE (grep -E) pattern. Same bracket-expression
# constraint as legacy_grub_sed_escape: `]` first, backslash second.
legacy_grub_grep_escape()
{
    printf '%s' "$1" | sed 's/[]\.[*^$+?|(){}]/\\&/g'
}

# The kernel-line arguments managed by the menu.lst defoptions/kopt comments
# (Etch's update-grub expands these into the generated kernel lines).
legacy_grub_managed_options()
{
    local config="$1" line="" rest="" combined=""
    [[ -s "$config" ]] || return 0
    while IFS= read -r line; do
        [[ "$line" == \#* ]] || continue
        line="${line#\#}"
        line="${line# }"
        case "$line" in
            defoptions=*|kopt=*)
                rest="${line#*=}"
                rest="$(printf '%s' "$rest" | tr '\t' ' ')"
                rest="$(printf '%s' "$rest" | sed 's/^ *//; s/ *$//')"
                if [[ -n "$rest" ]]; then
                    combined="$combined $rest"
                fi
                ;;
        esac
    done < "$config" 2>/dev/null || true
    printf '%s' "$combined" | sed 's/^ *//; s/ *$//'
}

# Normalized title/kernel/initrd/root/module declarations.  These are the
# boot-critical identity of a GRUB legacy menu; GRUB_DISTRIBUTOR and title
# wording are not trusted as entry identity.  The defoptions/kopt-managed
# arguments are removed from kernel lines so an update-grub regeneration that
# expands them is not mistaken for entry removal.
legacy_grub_entry_declarations()
{
    local config="$1" managed="${2:-}" line="" normalized="" token="" escaped=""
    [[ -s "$config" ]] || return 0
    legacy_sed_ext -n '/^[[:space:]]*(title|kernel|initrd|root|module)[[:space:]]/p' "$config" 2>/dev/null \
        | legacy_sed_ext 's/[[:space:]]+/ /g; s/^ //; s/ $//' \
        | while IFS= read -r line; do
            if [[ "$line" == kernel\ * && -n "$managed" ]]; then
                normalized="$line"
                # A9-12: disable globbing while the managed tokens are split,
                # so an argument carrying wildcard characters is never
                # expanded against the working directory.
                set -f
                for token in $managed; do
                    escaped="$(legacy_grub_sed_escape "$token")"
                    normalized="$(printf '%s' "$normalized" \
                        | sed "s| $escaped | |g; s| $escaped\$||; s|^$escaped ||")"
                done
                set +f
                printf '%s\n' "$normalized"
            else
                printf '%s\n' "$line"
            fi
        done \
        | LC_ALL=C sort -u
}

# The kernel lines of a menu.lst (normalized whitespace), for the positive
# defoptions-carry check.
legacy_grub_kernel_lines()
{
    local config="$1"
    [[ -s "$config" ]] || return 0
    legacy_sed_ext -n '/^[[:space:]]*kernel[[:space:]]/p' "$config" 2>/dev/null \
        | legacy_sed_ext 's/[[:space:]]+/ /g; s/^ //; s/ $//'
}

legacy_grub_preflight()
{
    [[ -s "$TARGET_ROOT/boot/grub/menu.lst" ]] \
        || fail "GRUB legacy /boot/grub/menu.lst is missing or empty."
    target_has_executable /usr/sbin/update-grub /usr/bin/update-grub \
        || fail "update-grub is not installed in the target system."
    LEGACY_GRUB_BACKUP="$SESSION_DIR/grub-menu.lst.before"
    LEGACY_GRUB_DECLARATIONS="$SESSION_DIR/grub-menu-declarations.before"
    cp -a -- "$TARGET_ROOT/boot/grub/menu.lst" "$LEGACY_GRUB_BACKUP" \
        || fail "Unable to back up /boot/grub/menu.lst before regeneration."
    LEGACY_GRUB_MANAGED="$(legacy_grub_managed_options "$TARGET_ROOT/boot/grub/menu.lst")"
    legacy_grub_entry_declarations "$TARGET_ROOT/boot/grub/menu.lst" "$LEGACY_GRUB_MANAGED" > "$LEGACY_GRUB_DECLARATIONS"
    if [[ -n "$LEGACY_GRUB_MANAGED" ]]; then
        log "SIMULATE/PREFLIGHT: GRUB legacy defoptions/kopt-managed arguments captured: $LEGACY_GRUB_MANAGED" | tee -a "$SESSION_LOG"
    fi
    # A12-04: capture every derived single-user variant (an entry block whose
    # kernel line differs from a main entry only by the standalone `single`
    # token plus defoptions-managed arguments) so the regeneration can restore
    # it; stock Etch update-grub does not apply defoptions to altoptions
    # alternatives, so the variant's own serial-console arguments would be
    # stripped or the whole entry dropped.
    LEGACY_GRUB_VARIANT_MANIFEST="$SESSION_DIR/grub-single-variants.list"
    legacy_grub_single_variant_capture "$TARGET_ROOT/boot/grub/menu.lst" "$SESSION_DIR"
    if [[ -s "$LEGACY_GRUB_VARIANT_MANIFEST" ]]; then
        log "SIMULATE/PREFLIGHT: GRUB legacy single-user variant(s) captured for post-regeneration restoration ($(grep -c . "$LEGACY_GRUB_VARIANT_MANIFEST") variant(s))." | tee -a "$SESSION_LOG"
    fi
    log "SIMULATE/PREFLIGHT: GRUB legacy menu.lst backed up to $LEGACY_GRUB_BACKUP and entry declarations captured." | tee -a "$SESSION_LOG"
}

# A12-04: emit the entry blocks of a GRUB legacy config (paragraph mode),
# separated by the ASCII file-separator character so bash `read -d` can
# iterate them without splitting on the blocks' embedded newlines.
legacy_grub_entry_blocks()
{
    local config="$1"
    [[ -s "$config" ]] || return 0
    awk '
        BEGIN { RS = ""; ORS = "\n\034" }
        { print }
    ' "$config"
}

# A12-04: the first kernel line of one entry block, whitespace-normalized
# (kernel path + arguments, one space separator, no leading/trailing space).
legacy_grub_block_kernel()
{
    local block="$1"
    printf '%s\n' "$block" | awk '
        /^[ \t]*kernel[ \t]/ {
            line = $0
            sub(/^[ \t]*kernel[ \t]+/, "", line)
            gsub(/[ \t]+/, " ", line)
            gsub(/^ | $/, "", line)
            print line
            exit
        }'
}

# A12-04: the same normalized kernel line with every standalone `single`
# token removed (the parent form of a single-user variant).
legacy_grub_kernel_without_single()
{
    local line="$1"
    line=" $line "
    while [[ "$line" == *" single "* ]]; do
        line="${line/ single / }"
    done
    line="${line# }"
    printf '%s\n' "${line% }"
}

# A12-04: strip the defoptions/kopt-managed tokens from ONE normalized kernel
# line (the same per-line expansion legacy_grub_entry_declarations applies).
legacy_grub_kernel_strip_managed()
{
    local line="$1" managed="${2:-}" token="" escaped=""
    [[ -n "$managed" ]] || { printf '%s\n' "$line"; return 0; }
    # A9-12: noglob around the managed-token split; restored on every exit.
    set -f
    for token in $managed; do
        escaped="$(legacy_grub_sed_escape "$token")"
        line="$(printf '%s' "$line" \
            | sed "s| $escaped | |g; s| $escaped\$||; s|^$escaped ||")"
    done
    set +f
    printf '%s\n' "$line"
}

# A12-04: capture every derived single-user variant of the current menu.lst.
# A variant is an entry block whose kernel line carries the standalone
# `single` token and whose parent (the same line minus `single`) exists as a
# kernel line of another block.  Each variant block is stored verbatim under
# $outdir/grub-single-variant.<n> and recorded in the manifest
# (parent-kernel-line<TAB>variant-file per line) for the post-regeneration
# restoration; blocks without a parent (or with an unproven parent) are left
# for the guard, which refuses when update-grub drops them.
legacy_grub_single_variant_capture()
{
    local config="$1" outdir="$2" manifest="" parents_file="" block="" kline="" parent="" i=0
    manifest="$outdir/grub-single-variants.list"
    [[ -s "$config" && -d "$outdir" ]] || return 0
    : > "$manifest" || return 1
    parents_file="$outdir/grub-kernels.parents"
    # Pass 1: the non-single kernel lines are the candidate parents.
    while IFS= read -r -d $'\034' block; do
        kline="$(legacy_grub_block_kernel "$block")"
        [[ -n "$kline" ]] || continue
        case " $kline " in
            *" single "*) ;;
            *) printf '%s\n' "$kline" ;;
        esac
    done < <(legacy_grub_entry_blocks "$config") > "$parents_file"
    # Pass 2: record every single-variant block whose parent exists.
    i=0
    while IFS= read -r -d $'\034' block; do
        kline="$(legacy_grub_block_kernel "$block")"
        [[ -n "$kline" ]] || continue
        case " $kline " in
            *" single "*) ;;
            *) continue ;;
        esac
        parent="$(legacy_grub_kernel_without_single "$kline")"
        [[ -n "$parent" ]] || continue
        grep -Fqx -- "$parent" "$parents_file" || continue
        i=$((i + 1))
        printf '%s' "$block" > "$outdir/grub-single-variant.$i"
        printf '%s\t%s\n' "$parent" "$outdir/grub-single-variant.$i" >> "$manifest"
    done < <(legacy_grub_entry_blocks "$config")
    rm -f -- "$parents_file"
    return 0
}

# A12-04: restore the captured single-user variants into a freshly
# regenerated menu.lst.  For every captured variant whose parent kernel line
# still exists in the regenerated file, the update-grub-generated alternative
# that immediately follows the parent block is replaced with the captured
# block (or the block is inserted right after the parent when update-grub
# generated no alternative).  A variant whose parent disappeared is left out;
# the repair verification and the entry-preservation guard then refuse the
# regeneration.  POSIX awk only (mawk 1.3.3): no gensub, no POSIX classes.
legacy_grub_restore_single_variants()
{
    local config="$1" manifest="$2" tmp=""
    [[ -s "$config" ]] || return 1
    [[ -s "$manifest" ]] || return 0
    tmp="$(mktemp "${TMPDIR:-/tmp}/grub-restore.XXXXXX")" || return 1
    LEGACY_GRUB_VARIANT_MANIFEST="$manifest" awk '
        function emit_all_pending(    k, vtext, vline) {
            for (k = 1; k <= npending; k++) {
                vtext = ""
                while ((getline vline < vfiles[plist[k]]) > 0) {
                    vtext = vtext vline "\n"
                }
                close(vfiles[plist[k]])
                if (vtext != "") {
                    printf "%s", vtext
                    printf "\n"
                }
            }
            npending = 0
        }
        BEGIN {
            RS = ""
            ORS = "\n\n"
            manifest = ENVIRON["LEGACY_GRUB_VARIANT_MANIFEST"]
            np = 0
            if (manifest != "") {
                while ((getline chunk < manifest) > 0) {
                    n = split(chunk, entries, "\n")
                    for (e = 1; e <= n; e++) {
                        if (entries[e] == "") continue
                        f = split(entries[e], parts, "\t")
                        if (f >= 2) {
                            np++
                            parents[np] = parts[1]
                            vfiles[np] = parts[2]
                        }
                    }
                }
                close(manifest)
            }
            npending = 0
        }
        {
            block = $0
            kline = ""
            n = split(block, lines, "\n")
            for (i = 1; i <= n; i++) {
                if (lines[i] ~ /^[ \t]*kernel[ \t]/) {
                    s = lines[i]
                    sub(/^[ \t]*kernel[ \t]+/, "", s)
                    gsub(/[ \t]+/, " ", s)
                    gsub(/^ | $/, "", s)
                    kline = s
                    break
                }
            }
            is_single = (kline ~ /(^| )single( |$)/)
            if (npending > 0) {
                if (is_single) {
                    # update-grub generated alternative: replace it with the
                    # first pending captured variant.
                    emit_all_pending()
                    next
                }
                # The block after the parent is not an alternative: emit the
                # remaining captured variants right after the parent block,
                # then fall through to the current block.
                emit_all_pending()
            }
            print block
            for (j = 1; j <= np; j++) {
                if (kline != "" && kline == parents[j]) {
                    npending++
                    plist[npending] = j
                }
            }
        }
        END {
            if (npending > 0) { emit_all_pending() }
        }
    ' "$config" > "$tmp" || { rm -f -- "$tmp"; return 1; }
    if ! mv -- "$tmp" "$config"; then
        rm -f -- "$tmp"
        return 1
    fi
    return 0
}

# A12-04: hard verification that every captured single-user variant is
# present (declaration-by-declaration, managed tokens stripped) in the
# regenerated declarations.  A variant whose parent survived regeneration
# must have been restored by legacy_grub_restore_single_variants; a missing
# declaration here fails the repair (rollback), so a variant can never be
# silently dropped while its parent survives.
legacy_grub_variants_verified()
{
    local manifest="$1" after_declarations="$2" parent="" variant_file="" line=""
    local missing_file="$SESSION_DIR/grub-variants.missing"
    [[ -s "$manifest" ]] || return 0
    : > "$missing_file" || return 1
    while IFS=$'\t' read -r parent variant_file; do
        [[ -n "$parent" && -s "$variant_file" ]] || continue
        legacy_grub_entry_declarations "$variant_file" "$LEGACY_GRUB_MANAGED" \
            | while IFS= read -r line; do
                grep -Fqx -- "$line" "$after_declarations" \
                    || printf '%s\n' "$line" >> "$missing_file"
            done
    done < "$manifest"
    if [[ -s "$missing_file" ]]; then
        log "ERROR: the legacy repair could not restore a derived single-user variant whose parent entry survived regeneration; the target configuration was rolled back." | tee -a "$SESSION_LOG"
        sed 's/^/  derived-single-variant-missing: /' "$missing_file" | tee -a "$SESSION_LOG"
        return 1
    fi
    return 0
}

# A12-04: split a missing-declarations list into a fatal remainder (printed
# to $fatal) and derived single-user variants (logged): a missing declaration
# line that belongs to a captured variant whose parent kernel line (managed
# tokens stripped) survives in the regenerated declarations is a derived
# variant of a preserved boot entry, not a removed entry.  Every other
# missing declaration stays fatal, so genuinely distinct entries keep the
# fail-closed protection.
legacy_grub_relax_derived_variants()
{
    local missing_decls="$1" after_keys="$2" manifest="${3:-}" fatal="$4"
    local line="" parent="" variant_file="" relaxed=0
    : > "$fatal" || return 1
    while IFS= read -r line; do
        [[ -n "$line" ]] || continue
        relaxed=0
        if [[ -s "$manifest" ]]; then
            while IFS=$'\t' read -r parent variant_file; do
                [[ -n "$parent" && -s "$variant_file" ]] || continue
                # The manifest stores the parent as its kernel ARGUMENTS line;
                # after_keys holds full declarations, so compare with the
                # `kernel ` prefix and the managed tokens stripped.
                grep -Fqx -- "kernel $(legacy_grub_kernel_strip_managed "$parent" "$LEGACY_GRUB_MANAGED")" "$after_keys" \
                    || continue
                if legacy_grub_entry_declarations "$variant_file" "$LEGACY_GRUB_MANAGED" \
                    | grep -Fqx -- "$line"; then
                    relaxed=1
                    break
                fi
            done < "$manifest"
        fi
        if (( relaxed == 1 )); then
            log "GRUB legacy derived single-user variant declaration (parent entry preserved): $line" | tee -a "$SESSION_LOG"
        else
            printf '%s\n' "$line" >> "$fatal"
        fi
    done < "$missing_decls"
    return 0
}

legacy_grub_guard_entries_preserved()
{
    local before="$1" after="$2" after_keys="$SESSION_DIR/grub-menu-declarations.after"
    local missing_decls="$SESSION_DIR/grub-menu-declarations.missing"
    local token="" escaped="" kernel_lines=""
    [[ -s "$before" ]] || return 0
    # Cycle 12: compare with the defoptions/kopt-managed arguments stripped
    # from the kernel lines, so a regeneration that expands the menu's own
    # defoptions/kopt comments is not mistaken for entry removal.
    legacy_grub_entry_declarations "$after" "$LEGACY_GRUB_MANAGED" > "$after_keys"
    comm -23 "$before" "$after_keys" > "$missing_decls" || true
    if [[ -s "$missing_decls" ]]; then
        # A12-04: a missing declaration that belongs to a derived single-user
        # variant whose parent entry survived regeneration is a derived
        # variant, not a removed boot entry (the legacy repair restores it);
        # every other missing declaration stays fatal.
        legacy_grub_relax_derived_variants "$missing_decls" "$after_keys" \
            "$LEGACY_GRUB_VARIANT_MANIFEST" "$missing_decls.fatal"
        if [[ -s "$missing_decls.fatal" ]]; then
            log "ERROR: GRUB legacy regeneration would remove existing menu declarations; the target configuration was rolled back." | tee -a "$SESSION_LOG"
            sed 's/^/  preserved-declaration-required: /' "$missing_decls.fatal" | tee -a "$SESSION_LOG"
            return 1
        fi
    fi
    # Positive check: the regenerated kernel lines must carry every
    # defoptions/kopt-managed argument (update-grub expands them).
    if [[ -n "$LEGACY_GRUB_MANAGED" ]]; then
        kernel_lines="$(legacy_grub_kernel_lines "$after")"
        # A9-12: noglob around the managed-token split (see the declarations
        # loop); restored on both exits so the caller never inherits it.
        set -f
        for token in $LEGACY_GRUB_MANAGED; do
            escaped="$(legacy_grub_grep_escape "$token")"
            if ! printf '%s\n' "$kernel_lines" | grep -qE "(^|[[:space:]])$escaped([[:space:]]|$)"; then
                log "ERROR: GRUB legacy regeneration dropped the defoptions/kopt-managed argument '$token'; the target configuration was rolled back." | tee -a "$SESSION_LOG"
                set +f
                return 1
            fi
        done
        set +f
    fi
    return 0
}

legacy_grub_repair()
{
    local grub_before="" grub_after=""
    [[ -x "$TARGET_ROOT/usr/sbin/update-grub" || -x "$TARGET_ROOT/usr/bin/update-grub" ]] \
        || fail "update-grub is not installed in the target system."
    if command -v sha256sum >/dev/null 2>&1; then
        grub_before="$(repair_file_fingerprint "$TARGET_ROOT/boot/grub/menu.lst")"
    fi
    legacy_grub_preflight
    run_chroot_try "Regenerate GRUB legacy configuration" update-grub
    if (( CHROOT_TRY_RC != 0 )); then
        cp -a -- "$LEGACY_GRUB_BACKUP" "$TARGET_ROOT/boot/grub/menu.lst"
        fail "update-grub failed after preflight; /boot/grub/menu.lst was restored."
    fi
    if [[ ! -s "$TARGET_ROOT/boot/grub/menu.lst" ]]; then
        cp -a -- "$LEGACY_GRUB_BACKUP" "$TARGET_ROOT/boot/grub/menu.lst"
        fail "update-grub completed but /boot/grub/menu.lst is missing or empty; the backup was restored."
    fi
    # A12-04: restore the captured single-user variants.  Stock Etch
    # update-grub regenerates altoptions single entries WITHOUT the
    # defoptions-managed arguments (defoptions apply "to the default boot
    # option, but not with the alternatives"), so a manually maintained
    # single-user entry carrying the serial-console arguments would otherwise
    # be stripped or dropped.  The captured blocks are re-inserted verbatim
    # next to their parent entries (replacing the regenerated alternative); a
    # variant whose parent did not survive is left out and the verification
    # below refuses the regeneration.
    legacy_grub_restore_single_variants "$TARGET_ROOT/boot/grub/menu.lst" "$LEGACY_GRUB_VARIANT_MANIFEST" \
        || { cp -a -- "$LEGACY_GRUB_BACKUP" "$TARGET_ROOT/boot/grub/menu.lst"
             fail "GRUB legacy single-user variant restoration failed; /boot/grub/menu.lst was restored."; }
    legacy_grub_entry_declarations "$TARGET_ROOT/boot/grub/menu.lst" "$LEGACY_GRUB_MANAGED" \
        > "$SESSION_DIR/grub-menu-declarations.after.restored"
    if ! legacy_grub_variants_verified "$LEGACY_GRUB_VARIANT_MANIFEST" \
        "$SESSION_DIR/grub-menu-declarations.after.restored"; then
        cp -a -- "$LEGACY_GRUB_BACKUP" "$TARGET_ROOT/boot/grub/menu.lst"
        fail "GRUB legacy regeneration was rolled back because a derived single-user variant could not be restored."
    fi
    if ! legacy_grub_guard_entries_preserved "$LEGACY_GRUB_DECLARATIONS" "$TARGET_ROOT/boot/grub/menu.lst"; then
        cp -a -- "$LEGACY_GRUB_BACKUP" "$TARGET_ROOT/boot/grub/menu.lst"
        fail "GRUB legacy regeneration was rolled back because it removed an existing boot entry."
    fi
    log "PASS: GRUB legacy menu.lst regenerated and verified." | tee -a "$SESSION_LOG"
    if [[ -z "$grub_before" ]]; then
        repair_change_status grub changed
        return 0
    fi
    grub_after="$(repair_file_fingerprint "$TARGET_ROOT/boot/grub/menu.lst")"
    if [[ "$grub_before" == "$grub_after" ]]; then
        repair_change_status grub "unchanged|menu.lst is byte-identical"
    else
        repair_change_status grub changed
    fi
}

grub_config_path()
{
    if legacy_grub_legacy_target; then
        printf '%s\n' '/boot/grub/menu.lst'
    else
        grub_config_path_modern
    fi
}

grub_unavailable_reason()
{
    if legacy_grub_legacy_target; then
        return 0
    fi
    if ! target_has_executable /usr/sbin/grub-mkconfig /usr/bin/grub-mkconfig \
        && target_has_executable /usr/sbin/update-grub /usr/bin/update-grub; then
        printf 'GRUB legacy update-grub is installed but no /boot/grub/menu.lst was found; guarded legacy regeneration cannot be preflighted'
        return 1
    fi
    grub_unavailable_reason_modern
}

adaptive_grub_repair()
{
    legacy_cancel_stage_check
    if legacy_grub_legacy_target; then
        legacy_grub_repair
    else
        adaptive_grub_repair_modern
    fi
}

# ---------------------------------------------------------------------------
# Evidence-gated EFI / boot-stack gating for legacy BIOS targets
# ---------------------------------------------------------------------------

legacy_target_efi_evidence()
{
    profile_target_backends 2>/dev/null || true
    if [[ "${TARGET_ESP_MOUNT:-unresolved}" != unresolved ]]; then
        return 0
    fi
    target_has_path /boot/efi/EFI /efi/EFI /boot/EFI /boot/efi/EFI/Linux /efi/EFI/Linux
}

efi_unavailable_reason()
{
    if ! legacy_target_efi_evidence; then
        reason legacy-bios-no-efi
        return 1
    fi
    efi_unavailable_reason_modern
}

bootstack_unavailable_reason()
{
    local reason=""
    # The legacy boot-stack pass reconciles a GRUB-legacy BIOS target:
    # mapper/crypttab validation, initramfs rebuild and GRUB-legacy
    # regeneration in one guarded pass (the Etch equivalent of the modern
    # boot-stack reconciliation).  Availability follows the same probe-based
    # prerequisites as the two component repairs.
    if legacy_grub_legacy_target; then
        if ! reason="$(initramfs_unavailable_reason)"; then
            printf 'boot-stack reconciliation requires the initramfs repair: %s' "$reason"
            return 1
        fi
        if ! reason="$(grub_unavailable_reason)"; then
            printf 'boot-stack reconciliation requires the GRUB repair: %s' "$reason"
            return 1
        fi
        return 0
    fi
    bootstack_unavailable_reason_modern
}

# Legacy boot-stack reconciliation: the three Etch components run in one
# guarded pass and publish their own change statuses plus one aggregate.
legacy_boot_stack_repair()
{
    local entry key state changed=0
    log "Legacy boot-stack reconciliation: mapper/crypttab validation, initramfs rebuild and GRUB-legacy regeneration in one guarded pass." | tee -a "$SESSION_LOG"
    CURRENT_STAGE="boot-stack"
    REPAIR_CHANGE_STATUS_COLLECTED=()
    REPAIR_CHANGE_STATUS_COLLECT=1
    validate_mapper_crypttab
    # A10-05: the cancel surface is checked between the three components.
    legacy_cancel_stage_check
    adaptive_initramfs_repair
    legacy_cancel_stage_check
    adaptive_grub_repair
    REPAIR_CHANGE_STATUS_COLLECT=0
    for entry in "${REPAIR_CHANGE_STATUS_COLLECTED[@]:-}"; do
        key="${entry%%$'\t'*}"
        state="${entry#*$'\t'}"
        printf 'Repair change status %s: %s\n' "$key" "$state"
        if [[ -n "$SESSION_LOG" ]]; then
            printf 'Repair change status %s: %s\n' "$key" "$state" >> "$SESSION_LOG" 2>/dev/null || true
        fi
        case "$state" in
            unchanged|unchanged\|*) ;;
            *) changed=1 ;;
        esac
    done
    if (( changed == 1 )); then
        repair_change_status bootstack changed
    else
        repair_change_status bootstack "unchanged|mapper/crypttab, initramfs and GRUB-legacy reconciliation proved no change"
    fi
    log "PASS: legacy boot-stack reconciliation completed." | tee -a "$SESSION_LOG"
}

repair_boot_stack()
{
    legacy_cancel_stage_check
    if legacy_grub_legacy_target; then
        legacy_boot_stack_repair
        return 0
    fi
    repair_boot_stack_modern
}

legacy_host_has_efi_firmware()
{
    case "${BOOT_BITCH_LEGACY_HOST_EFI:-auto}" in
        yes) return 0 ;;
        no) return 1 ;;
        *) [[ -d /sys/firmware/efi ]] ;;
    esac
}

legacy_host_maintenance_reason()
{
    # The guarded plain-chroot fallback (legacy_chroot) covers the host
    # initramfs/GRUB and display-manager stages on BIOS-only hosts: there are
    # no EFI firmware variables to isolate, so prepare_host_command_guard
    # skips the private mount namespace and the stages run through a plain
    # chroot.  An EFI host still needs unshare for firmware-variable
    # isolation and keeps the fail-closed modern guard.
    if legacy_host_has_efi_firmware; then
        if [[ -z "$(legacy_real_tool_path unshare)" ]]; then
            printf 'unshare is not installed in the recovery environment (this EFI host needs firmware-variable isolation)'
            return 1
        fi
    fi
    if [[ -z "$(legacy_real_tool_path chroot)" ]]; then
        printf 'chroot is not installed in the recovery environment'
        return 1
    fi
    return 0
}

legacy_feature_reason()
{
    local feature="$1" fstype=""
    case "$feature" in
        file-copy)
            # The legacy file-copy backend copies with cp -a and restores
            # ownership with chown --reference (no rsync --chown on Etch) and
            # verifies every regular file with cmp.
            if [[ -z "$(legacy_real_tool_path cp)" ]]; then
                printf 'cp is not installed in the recovery environment'
                return 1
            fi
            if [[ -z "$(legacy_real_tool_path cmp)" ]]; then
                printf 'cmp is not installed in the recovery environment (the verified copy needs cmp)'
                return 1
            fi
            if [[ -z "$(legacy_real_tool_path find)" ]]; then
                printf 'find is not installed in the recovery environment'
                return 1
            fi
            if [[ -z "$(legacy_real_tool_path chown)" ]]; then
                printf 'chown is not installed in the recovery environment'
                return 1
            fi
            if ! "$(legacy_real_tool_path chown)" --help 2>&1 | grep -q -- '--reference'; then
                printf 'the installed chown does not support --reference (legacy ownership preservation needs chown --reference)'
                return 1
            fi
            return 0
            ;;
        shell)
            # The offline chroot shell runs through the 4b legacy_chroot
            # guarded plain chroot (no unshare).  Etch's timeout has no
            # --foreground/--kill-after, so the bounded-kill containment is
            # not expressible here and the chroot command runs to completion
            # (documented deviation; stdin stays /dev/null so an interactive
            # question aborts instead of blocking).
            if [[ -z "$(legacy_real_tool_path chroot)" ]]; then
                printf 'chroot is not installed in the recovery environment'
                return 1
            fi
            return 0
            ;;
        host-shell)
            # On a BIOS-only host the legacy host shell runs one reviewed
            # command directly on the live host (no firmware namespace to
            # isolate, no chroot); an EFI host keeps the fail-closed modern
            # path, which needs the namespace and the bounded timeout.
            if legacy_host_has_efi_firmware; then
                if [[ -z "$(legacy_real_tool_path unshare)" ]]; then
                    printf 'unshare is not installed in the recovery environment (this EFI host needs firmware-variable isolation)'
                    return 1
                fi
                if [[ -z "$(legacy_real_tool_path timeout)" ]]; then
                    printf 'timeout with --foreground/--kill-after is not installed in the recovery environment'
                    return 1
                fi
                if ! legacy_timeout_real_supports_foreground "$(legacy_real_tool_path timeout)"; then
                    printf 'the installed timeout does not support --foreground/--kill-after'
                    return 1
                fi
            fi
            return 0
            ;;
        host-maintenance)
            legacy_host_maintenance_reason
            return $?
            ;;
        snapshots)
            if (( RUNNING_HOST_MODE == 1 )); then
                host_snapshot_rollback_unavailable_reason
                return $?
            fi
            fstype="$(lsblk -ndo FSTYPE "$ROOT_CANONICAL" 2>/dev/null | head -n1 || true)"
            if [[ "$fstype" != "btrfs" ]]; then
                printf 'the selected target filesystem is %s, not Btrfs' "${fstype:-unknown}"
                return 1
            fi
            if [[ -z "$(legacy_real_tool_path btrfs)" ]]; then
                printf 'btrfs tooling is not installed in the repair environment'
                return 1
            fi
            return 0
            ;;
        host-default)
            if (( RUNNING_HOST_MODE != 1 )); then
                printf 'host default selection requires the running-host scope'
                return 1
            fi
            host_default_unavailable_reason
            return $?
            ;;
        *)
            printf 'unknown legacy feature: %s' "$feature"
            return 1
            ;;
    esac
}

legacy_feature_gating_report()
{
    local feature="" reason=""
    echo "Legacy feature gating (read-only):"
    for feature in file-copy shell host-shell host-maintenance snapshots host-default; do
        if reason="$(legacy_feature_reason "$feature")"; then
            printf 'Legacy feature %s: available\n' "$feature"
        else
            printf 'Legacy feature %s: unavailable|%s\n' "$feature" "$reason"
        fi
    done
}

legacy_require_feature()
{
    local feature="$1" reason=""
    if reason="$(legacy_feature_reason "$feature")"; then
        return 0
    fi
    printf 'unavailable|%s: %s\n' "$feature" "$reason" >&2
    fail "$feature is unavailable: $reason"
}

# ---------------------------------------------------------------------------
# Interactive session handoff (Qt3 GUI)
# ---------------------------------------------------------------------------
# The Qt3 GUI cannot write the helper's standard input, and granting env(1) in
# sudoers would be a root shell, so an interactive run is announced by two
# options placed before the command verb (the same position as --cancel-file):
#   --session-request <id>       the GUI prompt request id
#   --menu-answer-file <path>    the GUI mode-600 raw-answer file
# main() records them; legacy_session_apply validates both and only then
# exports the three variables the rest of the helper reads
# (BOOT_BITCH_LEGACY_SESSION_PROTOCOL, BOOT_BITCH_LEGACY_SESSION_REQUEST and
# BOOT_BITCH_LEGACY_MENU_ANSWER_FILE).  A run without either option is
# unchanged.  A malformed, half-given or repeated session option refuses before
# any command runs; nothing here is interpreted or executed.
legacy_session_apply()
{
    local request="" answer="" len=0

    if [[ -z "$LEGACY_SESSION_REQUEST_SEEN" && -z "$LEGACY_MENU_ANSWER_FILE_SEEN" ]]; then
        # DR-1: the answer-file path is filled only from the validated
        # --menu-answer-file option.  A caller-supplied environment value
        # must never name the file the poll loop reads and truncates, so a
        # direct root invocation with BOOT_BITCH_LEGACY_MENU_ANSWER_FILE
        # pre-set is refused here exactly like the parser refuses a repeated
        # option.
        [[ -z "${BOOT_BITCH_LEGACY_MENU_ANSWER_FILE:-}" ]] \
            || fail "--menu-answer-file was not given; refusing the BOOT_BITCH_LEGACY_MENU_ANSWER_FILE environment value."
        return 0
    fi
    [[ -n "$LEGACY_SESSION_REQUEST_SEEN" && -n "$LEGACY_MENU_ANSWER_FILE_SEEN" ]] \
        || fail "--session-request and --menu-answer-file must be given together."

    request="$LEGACY_SESSION_REQUEST"
    len="${#request}"
    (( len >= 1 && len <= 64 )) \
        || fail "--session-request id must be 1 to 64 characters."
    case "$request" in
        *[!A-Za-z0-9._-]*)
            fail "--session-request id may contain only letters, digits, dot, underscore and dash."
            ;;
    esac

    answer="$LEGACY_MENU_ANSWER_FILE"
    len="${#answer}"
    (( len >= 2 && len <= 1024 )) \
        || fail "--menu-answer-file path must be 2 to 1024 characters."
    case "$answer" in
        /*) ;;
        *) fail "--menu-answer-file path must be absolute." ;;
    esac
    case "$answer" in
        *$'\n'*|*$'\r'*) fail "--menu-answer-file path must not contain a newline." ;;
    esac
    [[ ! -L "$answer" ]] || fail "--menu-answer-file must not be a symbolic link."
    [[ -f "$answer" ]] || fail "--menu-answer-file must name an existing regular file."

    export BOOT_BITCH_LEGACY_SESSION_PROTOCOL=1
    export BOOT_BITCH_LEGACY_SESSION_REQUEST="$request"
    export BOOT_BITCH_LEGACY_MENU_ANSWER_FILE="$answer"
}

# ---------------------------------------------------------------------------
# Cancel token (A10-05)
# ---------------------------------------------------------------------------
# The helper-side cancel surface: the Qt3 GUI passes --cancel-file <path>
# (parsed by main() before the command verb) and its cancel() touches that
# file; the documented token form is CANCEL_TOKEN=<value> (environment or
# --cancel-token <value>), checked against $SESSION_DIR/cancel.  A small
# watcher polls the surface between repair stages and on shell-command ticks
# and aborts with the modern bounded TERM -> KILL tree escalation of the
# running command; it also reaps that command when the helper itself dies
# (poll `kill -0 $PPID`), so a SIGKILLed helper never leaves a shell command
# behind.  Etch deviation (documented): the GUI's SIGKILL reaches only the
# elevation wrapper (sudo), so a helper inside a long single stage finishes
# that stage and aborts at the next boundary instead of being interrupted.

# True when the configured cancel surface signals a cancel request.
# CANCEL_FILE: existence is the signal (the GUI's cancel() touches the file).
# CANCEL_TOKEN: $SESSION_DIR/cancel must exist AND carry exactly the token,
# so a stray file in the session directory can never abort a run.
legacy_cancel_requested()
{
    local cancel_path="" line=""
    if [[ -n "$CANCEL_FILE" ]]; then
        [[ -e "$CANCEL_FILE" ]] || return 1
        return 0
    fi
    if [[ -n "$CANCEL_TOKEN" && -n "${SESSION_DIR:-}" ]]; then
        cancel_path="$SESSION_DIR/cancel"
        [[ -e "$cancel_path" ]] || return 1
        line="$(head -n1 "$cancel_path" 2>/dev/null || true)"
        [[ "$line" == "$CANCEL_TOKEN" ]]
        return $?
    fi
    return 1
}

# Stage-boundary check: abort the whole plan with the modern abort evidence
# when a cancel was requested.  Runs at the entry of every repair stage
# wrapper and between the legacy boot-stack components.  Round 16 (ITEM 4e,
# modern parity): the abort goes through abort_mutating_request — the
# `Repair aborted: the user cancelled the running operation (session
# force-stop).` line + exit 143 through the EXIT cleanup — never a per-stage
# `ERROR: stage '...' failed: Cancelled at the caller's request.` line (the
# modern reports the abort status, not a per-stage failure).
legacy_cancel_stage_check()
{
    if legacy_cancel_requested; then
        log "Cancel requested; aborting at the stage boundary (the session teardown unmounts everything)." | tee -a "$SESSION_LOG" >&2
        abort_mutating_request
    fi
    return 0
}

# Shell-command tick watcher: polls the cancel surface every 0.2 s while
# `child` (the backgrounded command pipeline) runs.  On a cancel request - or
# when the helper itself died (kill -0 $PPID) - the watcher reaps the WHOLE
# command tree: it snapshots the full descendant set and TERMs it (group-kill
# for a proven leader, /proc descendant sweep for the rest) before the modern
# bounded TERM -> KILL escalation of terminate_helper_tree, so deep
# grandchildren are reached before the reparenting race can orphan them.
legacy_cancel_watcher()
{
    local child="${1:-}" desc=""
    [[ -n "$child" ]] || return 0
    while kill -0 "$child" 2>/dev/null; do
        if ! kill -0 "$PPID" 2>/dev/null; then
            log "Helper parent died; reaping the running shell command (bounded TERM then KILL)." | tee -a "$SESSION_LOG" >&2 || true
            desc="$(legacy_timeout_descendants "$child" 2>/dev/null || true)"
            legacy_timeout_terminate "$child" 0 TERM "$desc"
            terminate_helper_tree "$child" || true
            return 0
        fi
        if legacy_cancel_requested; then
            log "Cancel token observed; terminating the running shell command (bounded TERM then KILL)." | tee -a "$SESSION_LOG" >&2 || true
            desc="$(legacy_timeout_descendants "$child" 2>/dev/null || true)"
            legacy_timeout_terminate "$child" 0 TERM "$desc"
            terminate_helper_tree "$child" || true
            return 0
        fi
        sleep 0.2 2>/dev/null || return 0
    done
    return 0
}

# A10-05 stage entry wrappers: the wrapped modern definitions were renamed by
# port.sh; every stage entry (package stages, initramfs and GRUB) checks the
# cancel surface before running, which is what "between repair stages" means
# for the legacy Full Repair plan.
run_package_stage()
{
    legacy_cancel_stage_check
    run_package_stage_modern "$@"
}

adaptive_initramfs_repair()
{
    legacy_cancel_stage_check
    adaptive_initramfs_repair_modern
}

adaptive_grub_stage()
{
    legacy_cancel_stage_check
    adaptive_grub_stage_modern "$@"
}

# ---------------------------------------------------------------------------
# Guarded plain-chroot fallback (unshare-free selected-chroot execution)
# ---------------------------------------------------------------------------
# Etch has no util-linux unshare, so the private mount namespace that makes
# EFI firmware variables read-only cannot exist there.  On a BIOS-only host
# there are no firmware variables to protect: prepare_host_command_guard
# keeps HOST_COMMAND_GUARD=0 and every selected chroot command (including the
# host and offline initramfs stage) runs through this plain-chroot fallback
# with the same mount/preflight discipline - the target root is mounted by
# prepare_target/prepare_running_host, proc is available to the package and
# initramfs tools, and the session teardown still unmounts every helper-owned
# mount.  No write guard is weakened: the mapper/crypttab preflight, the
# trial builds and the backup behavior stay untouched.
legacy_chroot()
{
    local -a args=("$@")
    local chroot_bin=""
    ((${#args[@]} > 0)) || fail "legacy_chroot requires a command to run."
    chroot_bin="$(legacy_real_tool_path chroot)"
    [[ -n "$chroot_bin" ]] \
        || fail "chroot is not installed in the recovery environment."
    [[ -n "$TARGET_ROOT" && -d "$TARGET_ROOT" ]] \
        || fail "legacy_chroot has no prepared target root (the mount preflight must run first)."
    "$chroot_bin" "$TARGET_ROOT" "${args[@]}"
}

run_selected_chroot()
{
    local -a args=("$@")
    # Round 27 (Debian Legacy #6): while a read-only diagnostic runs, the
    # legacy cancel surface (the --cancel-file token, observed through
    # legacy_cancel_requested) gates EVERY chroot probe: a cancel that lands
    # mid-section makes the next probe return 143 without starting, so a
    # SINGLE-section diagnostic (e.g. `diagnose package`) stops at the next
    # probe boundary instead of running to completion — the round-23 checks
    # covered only the multi-section loops and the pre-run window.  The
    # LEGACY_DIAGNOSTIC_IN_FLIGHT flag (set/cleared by the diagnostic
    # runners) scopes the gate to diagnostic runs, so a leftover cancel file
    # can never short-circuit a repair simulation/probe (those keep their
    # stage-boundary + watcher checks).
    if (( LEGACY_DIAGNOSTIC_IN_FLIGHT == 1 )) && legacy_cancel_requested; then
        return 143
    fi
    if (( HOST_COMMAND_GUARD == 1 )); then
        # EFI host: keep the fail-closed modern private namespace.
        run_selected_chroot_modern "${args[@]}"
    else
        legacy_chroot "${args[@]}"
    fi
}

# ---------------------------------------------------------------------------
# Legacy SysV display-manager probe and guarded repair (host scope)
# ---------------------------------------------------------------------------
# Etch configures the display manager through /etc/X11/default-display-manager
# (kdm/gdm/xdm/...) and starts it from a SysV runlevel S-symlink; the modern
# probe only knows systemd units and OpenRC services, which is why the
# display capability reports unavailable on Etch.  The read-only probe below
# accepts the configured legacy entry when its binary and init script exist;
# the repair restores the entry and the missing runlevel S-symlink with a
# backup and rollback and never starts the GUI or touches unrelated services.

# Print the configured legacy SysV display-manager path (the first non-comment
# token of /etc/X11/default-display-manager), or return 1.
legacy_sysv_display_manager_entry()
{
    local entry="" canonical=""
    [[ -r "$TARGET_ROOT/etc/X11/default-display-manager" ]] || return 1
    while read -r entry _ignored; do
        [[ -n "$entry" && "${entry:0:1}" != "#" ]] || continue
        case "$entry" in
            /usr/bin/*|/usr/sbin/*) ;;
            *) return 1 ;;
        esac
        # A9-10: refuse entries whose lexical canonicalization differs from
        # the raw token (. / .. / // segments, e.g. /usr/bin/../sbin/kdm).
        # legacy_realpath -m resolves the segments without touching the
        # filesystem; an uncanonical token (or a failing resolver) is refused.
        canonical="$(legacy_realpath -m "$entry" 2>/dev/null || true)"
        [[ -n "$canonical" && "$canonical" == "$entry" ]] || return 1
        printf '%s\n' "$entry"
        return 0
    done < "$TARGET_ROOT/etc/X11/default-display-manager"
    return 1
}

# SysV-init-era evidence, read from TARGET_ROOT only: a /etc/init.d directory
# without a systemd or OpenRC presence inside the selected root.  Unlike
# target_sysvinit_present this never consults the live /run/systemd, so the
# host-scope probe stays evidence-driven on both Etch and modern recovery
# environments.
legacy_sysvinit_era()
{
    [[ -d "$TARGET_ROOT/etc/init.d" ]] \
        && ! target_has_executable /usr/lib/systemd/systemd /lib/systemd/systemd \
            /usr/bin/systemctl /bin/systemctl \
        && ! target_has_executable /sbin/openrc /usr/sbin/openrc /usr/bin/openrc \
        && ! target_has_path /etc/runlevels
}

# Read-only legacy display-manager probe: the configured entry, its executable
# binary and its init script.  Prints the short evidence line on success and
# the exact reason on failure.
legacy_display_manager_probe()
{
    local entry="" name=""
    entry="$(legacy_sysv_display_manager_entry)" || {
        printf 'no display manager is configured in /etc/X11/default-display-manager'
        return 1
    }
    name="$(basename -- "$entry")"
    [[ -x "$TARGET_ROOT$entry" ]] || {
        printf 'the configured display manager binary %s is not executable' "$entry"
        return 1
    }
    [[ -f "$TARGET_ROOT/etc/init.d/$name" ]] || {
        printf 'the init script /etc/init.d/%s is missing' "$name"
        return 1
    }
    printf 'sysvinit display manager %s (%s, init script /etc/init.d/%s)' \
        "$name" "$entry" "$name"
    return 0
}

LEGACY_DISPLAY_BACKUP_DIR=""
LEGACY_DISPLAY_CREATED_LINK=""

# Restore the pre-repair state after a failed legacy display-manager repair:
# the created S-symlink is removed and the backed-up entry file is restored.
legacy_display_manager_rollback()
{
    if [[ -n "$LEGACY_DISPLAY_CREATED_LINK" \
        && -L "$TARGET_ROOT$LEGACY_DISPLAY_CREATED_LINK" ]]; then
        rm -f -- "$TARGET_ROOT$LEGACY_DISPLAY_CREATED_LINK"
    fi
    if [[ -n "$LEGACY_DISPLAY_BACKUP_DIR" \
        && -f "$LEGACY_DISPLAY_BACKUP_DIR/default-display-manager.before" ]]; then
        if ! cp -a -- "$LEGACY_DISPLAY_BACKUP_DIR/default-display-manager.before" \
            "$TARGET_ROOT/etc/X11/default-display-manager"; then
            log "ERROR: unable to restore the display-manager backup file." | tee -a "$SESSION_LOG"
        fi
    fi
    log "Legacy display-manager repair was rolled back." | tee -a "$SESSION_LOG"
}

legacy_display_manager_repair()
{
    local entry="" name="" default_runlevel="" changed=0 current=""
    # Round 54 (user request): the repair now runs for BOTH scopes — the
    # running host and a committed repair target.  Every write below goes
    # through $TARGET_ROOT (the host root in Host Maintenance, the mounted
    # target root offline), and the display manager is never started.
    entry="$(legacy_sysv_display_manager_entry)" \
        || fail "No legacy SysV display manager is configured in /etc/X11/default-display-manager."
    name="$(basename -- "$entry")"
    # Read-only check first: the configured binary must be executable and the
    # init script must exist before anything is written.
    [[ -x "$TARGET_ROOT$entry" ]] \
        || fail "The configured display manager binary $entry is not executable."
    [[ -f "$TARGET_ROOT/etc/init.d/$name" ]] \
        || fail "The init script /etc/init.d/$name is missing; refusing to change the display-manager configuration."
    default_runlevel="$(legacy_sed_ext -n 's/^id:\([0-9]\):initdefault:.*/\1/p' \
        "$TARGET_ROOT/etc/inittab" 2>/dev/null | head -n1 || true)"
    [[ -n "$default_runlevel" ]] || default_runlevel=2

    LEGACY_DISPLAY_BACKUP_DIR="$SESSION_DIR/display-manager-backup"
    mkdir -p -- "$LEGACY_DISPLAY_BACKUP_DIR"
    cp -a -- "$TARGET_ROOT/etc/X11/default-display-manager" \
        "$LEGACY_DISPLAY_BACKUP_DIR/default-display-manager.before" \
        || fail "Unable to back up /etc/X11/default-display-manager before the display-manager repair."
    log "SIMULATE/PREFLIGHT: legacy display manager $name (entry and the runlevel $default_runlevel S-symlink) backed up to $LEGACY_DISPLAY_BACKUP_DIR." | tee -a "$SESSION_LOG"

    current="$(head -n1 "$TARGET_ROOT/etc/X11/default-display-manager" 2>/dev/null | tr -d '[:space:]' || true)"
    if [[ "$current" != "$entry" ]]; then
        printf '%s\n' "$entry" > "$TARGET_ROOT/etc/X11/default-display-manager" \
            || { legacy_display_manager_rollback; fail "Unable to write /etc/X11/default-display-manager."; }
        changed=1
    fi

    # Restore the missing S-symlink in the default runlevel (S99 order, the
    # Debian-Etch display-manager convention).  The init script is never
    # invoked and unrelated services are never touched.
    if [[ ! -L "$TARGET_ROOT/etc/rc$default_runlevel.d/S99$name" ]]; then
        ln -s -- "../init.d/$name" "$TARGET_ROOT/etc/rc$default_runlevel.d/S99$name" \
            || { legacy_display_manager_rollback; fail "Unable to create the runlevel S-symlink for $name."; }
        LEGACY_DISPLAY_CREATED_LINK="/etc/rc${default_runlevel}.d/S99$name"
        changed=1
    fi

    # Post-write verification before reporting success.
    current="$(head -n1 "$TARGET_ROOT/etc/X11/default-display-manager" 2>/dev/null | tr -d '[:space:]' || true)"
    [[ "$current" == "$entry" ]] \
        || { legacy_display_manager_rollback; fail "The display-manager entry verification failed after the write."; }
    [[ -L "$TARGET_ROOT/etc/rc$default_runlevel.d/S99$name" ]] \
        || { legacy_display_manager_rollback; fail "The runlevel S-symlink verification failed after the repair."; }

    if (( changed == 0 )); then
        repair_change_status display "unchanged|default-display-manager entry and the runlevel S-symlink were already correct"
    else
        repair_change_status display changed
    fi
    log "PASS: legacy SysV display manager $name configuration restored; the display manager was never started." | tee -a "$SESSION_LOG"
    return 0
}

# Round 48 (user request): the target-scope display-manager Install.  After
# the guarded install-target-package run the legacy SysV configuration is
# completed for a just-installed display manager when the target has NONE
# configured: the /etc/X11/default-display-manager entry and the default
# runlevel S99-symlink (the Etch conventions), with a backup and a post-write
# verification.  An existing valid entry is respected (never hijacked), the
# display manager is never started, and a scope without the SysV-era evidence
# is a no-op.  LEGACY_DISPLAY_CONFIG_CHANGED reports whether anything was
# written; the caller owns the change verdict.
LEGACY_DISPLAY_CONFIG_CHANGED=0

# The Etch-era package name for a known SysV display-manager init script (the
# package and the script share the name; the kdm/gdm/xdm/... convention).
legacy_display_package_for_script()
{
    case "${1:-}" in
        lightdm|slim|gdm|gdm3|kdm|xdm|sddm|lxdm) printf '%s\n' "$1" ;;
        *) return 1 ;;
    esac
}

# The conventional binary path for a known SysV display-manager init script.
# The authoritative source is the init script's own DAEMON= declaration
# (probe-derived, never a hardcoded path); this table is only the fallback.
# Debian places the gdm/gdm3/slim daemons in /usr/sbin (the Etch gdm binary
# is /usr/sbin/gdm — a hardcoded /usr/bin/gdm is a real miss), while kdm/xdm
# live in /usr/bin.
legacy_display_binary_for_script()
{
    case "${1:-}" in
        kdm|xdm|sddm) printf '/usr/bin/%s\n' "$1" ;;
        gdm|gdm3|slim|lightdm|lxdm) printf '/usr/sbin/%s\n' "$1" ;;
        *) return 1 ;;
    esac
}

# The executable the init script declares as its daemon (the DAEMON= line),
# verified inside the target root.  Returns 1 when absent or unparsable.
legacy_display_daemon_from_script()
{
    local script="$1" daemon=""
    [[ -f "$TARGET_ROOT/etc/init.d/$script" ]] || return 1
    # legacy_sed_ext runs sed with -E/-r (ERE): the grouping is (...) there,
    # and both quote marks are optional (DAEMON=/path and DAEMON="/path").
    daemon="$(legacy_sed_ext -n 's/^[[:space:]]*DAEMON="?([^ "]*)"?.*/\1/p' \
        "$TARGET_ROOT/etc/init.d/$script" 2>/dev/null | head -n1 || true)"
    [[ -n "$daemon" && -x "$TARGET_ROOT$daemon" ]] || return 1
    printf '%s\n' "$daemon"
    return 0
}

legacy_display_manager_ensure_config()
{
    local pkg script entry binary default_runlevel backup_dir=""
    LEGACY_DISPLAY_CONFIG_CHANGED=0
    legacy_sysvinit_era || return 0
    # Only complete a MISSING configuration; an existing valid entry is
    # respected and never replaced.
    if legacy_sysv_display_manager_entry >/dev/null 2>&1; then
        return 0
    fi
    for pkg in "$@"; do
        script="$(legacy_display_package_for_script "$pkg" 2>/dev/null || true)"
        [[ -n "$script" ]] || continue
        [[ -f "$TARGET_ROOT/etc/init.d/$script" ]] || continue
        # The binary comes from the init script's own DAEMON= line first (the
        # probe-derived truth; e.g. Etch gdm -> /usr/sbin/gdm), with the
        # conventional path as the fallback.
        binary="$(legacy_display_daemon_from_script "$script" 2>/dev/null || true)"
        if [[ -z "$binary" ]]; then
            binary="$(legacy_display_binary_for_script "$script" 2>/dev/null || true)"
        fi
        [[ -n "$binary" && -x "$TARGET_ROOT$binary" ]] || continue
        default_runlevel="$(legacy_sed_ext -n 's/^id:([0-9]):initdefault:.*/\1/p' \
            "$TARGET_ROOT/etc/inittab" 2>/dev/null | head -n1 || true)"
        [[ -n "$default_runlevel" ]] || default_runlevel=2
        backup_dir="$SESSION_DIR/display-manager-install-backup"
        mkdir -p -- "$backup_dir"
        cp -a -- "$TARGET_ROOT/etc/X11/default-display-manager" \
            "$backup_dir/default-display-manager.before" 2>/dev/null || true
        if ! printf '%s\n' "$binary" > "$TARGET_ROOT/etc/X11/default-display-manager"; then
            log "ERROR: unable to write /etc/X11/default-display-manager for $script." | tee -a "$SESSION_LOG"
            continue
        fi
        if [[ ! -L "$TARGET_ROOT/etc/rc$default_runlevel.d/S99$script" ]]; then
            if ! ln -s -- "../init.d/$script" "$TARGET_ROOT/etc/rc$default_runlevel.d/S99$script"; then
                log "ERROR: unable to create the runlevel S-symlink for $script." | tee -a "$SESSION_LOG"
                continue
            fi
        fi
        # Post-write verification before reporting the configuration complete.
        entry="$(head -n1 "$TARGET_ROOT/etc/X11/default-display-manager" 2>/dev/null | tr -d '[:space:]' || true)"
        [[ "$entry" == "$binary" ]] || continue
        [[ -L "$TARGET_ROOT/etc/rc$default_runlevel.d/S99$script" ]] || continue
        LEGACY_DISPLAY_CONFIG_CHANGED=1
        log "PASS: legacy SysV display manager $script configured for the repair target (entry $binary and the runlevel $default_runlevel S-symlink); the display manager was never started." | tee -a "$SESSION_LOG"
        break
    done
    return 0
}

# Round 48 (user request): the guarded install-target-package verb completes
# the legacy SysV display-manager configuration after the package install
# (the postinst handles the enablement; the step above covers a target whose
# debconf defaults left no /etc/X11/default-display-manager entry).  When the
# configuration step changed the target, the install verdict is re-emitted as
# changed so the GUI's invalidation and the capability re-probe see it (the
# parsers take the LAST verdict for a key).
install_target_packages()
{
    install_target_packages_modern "$@" || return $?
    legacy_display_manager_ensure_config "$@"
    if (( LEGACY_DISPLAY_CONFIG_CHANGED == 1 )); then
        repair_change_status install-target-package changed
    fi
}

display_unavailable_reason()
{
    local legacy_reason=""
    if legacy_reason="$(legacy_display_manager_probe 2>/dev/null)"; then
        # Round 48 (user request): a configured SysV display manager is
        # PRESENT evidence in both scopes, so the capability row flips to
        # Available after the target-scope Install completes the
        # configuration.  Round 54: the legacy REPAIR runs in both scopes
        # too (legacy_display_manager_repair writes through $TARGET_ROOT),
        # so present-DM evidence now unlocks the target-scope repair.
        return 0
    fi
    if legacy_sysvinit_era; then
        # The missing-DM reason the display-installable side-channel matches:
        # the suggestion is derived from the DETECTED family/backends by
        # display_manager_package_suggestion (never a hardcoded per-distro
        # list) and proven against the TARGET's own repositories.
        printf 'reason:no-display-manager'
        return 1
    fi
    display_unavailable_reason_modern
}

adaptive_display_manager_repair()
{
    local backend="" legacy_ok=""
    legacy_cancel_stage_check
    backend="$(target_display_manager_backend)"
    legacy_ok="$(legacy_display_manager_probe 2>/dev/null || true)"
    if [[ "$backend" != systemd && "$backend" != OpenRC && -n "$legacy_ok" ]]; then
        legacy_display_manager_repair
        return 0
    fi
    adaptive_display_manager_repair_modern
}

repair_capability_evidence()
{
    local key="$1" legacy_out=""
    if [[ "$key" == bootstack ]] && legacy_grub_legacy_target; then
        printf 'legacy boot-stack: mapper/crypttab validation, initramfs rebuild and GRUB-legacy regeneration in one guarded pass'
        return 0
    fi
    if [[ "$key" == grub ]] && legacy_grub_legacy_target; then
        printf 'legacy GRUB: guarded menu.lst regeneration (update-grub, entry preservation and rollback)'
        return 0
    fi
    if [[ "$key" == display ]] && legacy_sysvinit_era; then
        legacy_out="$(legacy_display_manager_probe 2>/dev/null || true)"
        printf 'legacy SysV: %s' "${legacy_out:-no configured display manager}"
        return 0
    fi
    repair_capability_evidence_modern "$@"
}

# ---------------------------------------------------------------------------
# Etch-era target configuration keys (probe-based availability)
# ---------------------------------------------------------------------------
# The modern key list targets systemd/GRUB2-era files that do not exist on
# Etch, so the legacy helper adds the Etch equivalents (inittab, GRUB legacy
# menu.lst, modules, network interfaces, APT sources and APT configuration).
# `config-read`/`config-write` stay the same guarded verbs; only the key to
# path resolution changes, and every path keeps the modern guards (within the
# mounted target, no symlink, no creation).  Availability is reported by a
# read-only probe appended to the target diagnostics, so the GUI can grey or
# omit absent files with the helper's exact reason; the report is never
# emitted for the running-host scope, where target-file editing stays hidden.

legacy_config_path_for_key()
{
    case "${1:-}" in
        fstab)        printf '%s\n' '/etc/fstab' ;;
        inittab)      printf '%s\n' '/etc/inittab' ;;
        menu-lst)     printf '%s\n' '/boot/grub/menu.lst' ;;
        crypttab)     printf '%s\n' '/etc/crypttab' ;;
        modules)      printf '%s\n' '/etc/modules' ;;
        interfaces)   printf '%s\n' '/etc/network/interfaces' ;;
        sources-list) printf '%s\n' '/etc/apt/sources.list' ;;
        apt-conf)     printf '%s\n' '/etc/apt/apt.conf' ;;
        *) return 1 ;;
    esac
}

config_path_for_key()
{
    local key="${1:-}" path=""
    if path="$(legacy_config_path_for_key "$key")"; then
        printf '%s\n' "$path"
        return 0
    fi
    config_path_for_key_modern "$@"
}

legacy_config_file_report()
{
    local key="" path=""
    # Target scope only: Host Maintenance has no target-file editing.
    (( RUNNING_HOST_MODE == 0 )) || return 0
    echo "Legacy configuration files (read-only probe):"
    for key in fstab inittab menu-lst crypttab modules interfaces sources-list apt-conf; do
        path="$(legacy_config_path_for_key "$key")"
        if [[ -L "$TARGET_ROOT$path" ]]; then
            printf 'Legacy config %s: unavailable|%s is a symbolic link; the guarded reader refuses links\n' \
                "$key" "$path"
        elif [[ -f "$TARGET_ROOT$path" && -r "$TARGET_ROOT$path" ]]; then
            printf 'Legacy config %s: available\n' "$key"
        else
            printf 'Legacy config %s: unavailable|%s is not a readable regular file in the selected target\n' \
                "$key" "$path"
        fi
    done
}

# The modern guard installs an efibootmgr shim and proves efivarfs can be
# remounted read-only inside a private mount namespace; both need unshare,
# which Etch does not have.  On a host without EFI firmware there is no
# firmware variable to protect, so the guard is skipped; an EFI host keeps
# the fail-closed modern guard (and therefore still needs host-maintenance).
prepare_host_command_guard()
{
    if [[ ! -d /sys/firmware/efi ]]; then
        HOST_COMMAND_GUARD=0
        HOST_COMMAND_GUARD_DIR=""
        log "Legacy host command guard: no EFI firmware present; firmware-variable isolation is not required." | tee -a "$SESSION_LOG"
        return 0
    fi
    prepare_host_command_guard_modern
}

# The 15-key gating contract is emitted by the modern function; the legacy
# reports are appended so the 15 keys and their evidence lines stay untouched.
# The configuration probe only runs for a mounted repair target (never for the
# running host), matching the GUI's target-only Edit Target File control.
diagnostic_repair_capabilities()
{
    diagnostic_repair_capabilities_modern "$@"
    legacy_feature_gating_report
    legacy_config_file_report
}

# ---------------------------------------------------------------------------
# Gated command entry points
# ---------------------------------------------------------------------------

run_file_copy()
{
    legacy_require_feature file-copy
    legacy_run_file_copy "$@"
}

# Ownership policy for one legacy copy item.  Mirrors smart_chown_for_item:
# when the source's uid:gid maps to the same user/group names on both sides
# cp -a already preserves numeric ownership and no chown is needed; otherwise
# print the destination reference directory whose owner/group the copy must
# adopt through chown --reference (no rsync --chown on Etch).
legacy_chown_reference_for_item()
{
    local direction="$1" source="$2" destination="$3"
    local source_uid source_gid source_user source_group peer_user peer_group
    read -r source_uid source_gid < <(stat -c '%u %g' -- "$source")
    if [[ "$direction" == "host-to-repair" ]]; then
        source_user="$(host_user_name "$source_uid")"
        source_group="$(host_group_name "$source_gid")"
        peer_user="$(target_user_name "$source_uid")"
        peer_group="$(target_group_name "$source_gid")"
    else
        source_user="$(target_user_name "$source_uid")"
        source_group="$(target_group_name "$source_gid")"
        peer_user="$(host_user_name "$source_uid")"
        peer_group="$(host_group_name "$source_gid")"
    fi
    if [[ -n "$source_user" && -n "$source_group" && "$source_user" == "$peer_user" && "$source_group" == "$peer_group" ]]; then
        log "Ownership validation: $source_uid:$source_gid maps to $source_user:$source_group on both sides; preserving numeric ownership" | tee -a "$SESSION_LOG" >&2
        return 0
    fi
    log "Ownership validation: source $source_uid:$source_gid (${source_user:-unknown}:${source_group:-unknown}) does not map identically on the destination side; using the destination owner" | tee -a "$SESSION_LOG" >&2
    printf '%s\n' "$destination"
}

# cp -a copy of one item with optional chown --reference ownership adoption.
legacy_run_copy_item()
{
    local mode="$1" source="$2" destination="$3" reference="$4"
    local source_name="" file_count=0 bytes=0
    source_name="$(basename -- "$source")"
    if [[ "$mode" == "preview" ]]; then
        file_count="$(find "$source" -type f 2>/dev/null | wc -l | tr -d '[:space:]')"
        bytes="$(du -sk "$source" 2>/dev/null | awk '{print $1}')"
        log "PREVIEW: would copy $source -> $destination/ (${file_count:-0} file(s), ${bytes:-0} KiB, ownership reference ${reference:-preserved})" | tee -a "$SESSION_LOG"
        return 0
    fi
    cp -a -- "$source" "$destination/" \
        || fail "cp -a failed for $source."
    if [[ -n "$reference" ]]; then
        chown -R --reference="$reference" "$destination/$source_name" \
            || fail "Ownership restoration (chown --reference) failed for $destination/$source_name."
    fi
}

# Post-copy verification: every regular file is byte-compared with cmp.
# Prints the verified file count.
legacy_verify_copy_item()
{
    local source="$1" destination="$2" source_name rel file count=0 failed=0
    source_name="$(basename -- "$source")"
    while IFS= read -r file; do
        [[ -n "$file" ]] || continue
        rel="${file#"$source"/}"
        if ! cmp -s -- "$file" "$destination/$source_name/$rel"; then
            log "COPY VERIFY FAIL: $file differs from $destination/$source_name/$rel" | tee -a "$SESSION_LOG"
            failed=1
        else
            count=$((count + 1))
        fi
    done < <(find "$source" -type f 2>/dev/null)
    (( failed == 0 )) || fail "Post-copy verification failed for $source."
    log "COPY VERIFIED: $count regular file(s) byte-identical (cmp)." | tee -a "$SESSION_LOG"
    printf '%s\n' "$count"
}

# Legacy guarded File Copy for copy-preview and copy.  The direction/path and
# containment checks are the same modern helpers; the transfer is cp -a with
# chown --reference ownership adoption and a per-file cmp verification.
legacy_run_file_copy()
{
    local action="$1"; shift
    (($# >= 5)) || fail "File Copy requires direction, ownership, approval, destination and at least one source."

    local direction="$1" ownership="$2" approval="$3" destination_virtual="$4"; shift 4
    [[ "$destination_virtual" == "/" ]] || destination_virtual="${destination_virtual%/}"
    local -a requested_sources=("$@")
    ((${#requested_sources[@]} > 0)) || fail "No File Copy sources were provided."
    [[ "$direction" == "host-to-repair" || "$direction" == "repair-to-host" ]] || fail "Unknown File Copy direction: $direction"
    [[ "$ownership" == "smart" || "$ownership" == "preserve" ]] || fail "Unknown ownership policy: $ownership"
    [[ "$approval" == "normal" || "$approval" == "sensitive-ok" ]] || fail "Unknown File Copy approval token."

    need cp
    need chown
    need cmp
    need realpath
    need stat
    need find
    need getent

    local mode="preview"
    [[ "$action" == "copy" ]] && mode="copy"
    [[ "$action" == "copy-preview" || "$action" == "copy" ]] || fail "Internal File Copy action error: $action"
    # bash 3.1 has no case-conversion expansion: use the explicit label.
    local mode_label="PREVIEW"
    [[ "$mode" == "copy" ]] && mode_label="COPY"

    prepare_target ro

    local destination ownership_destination source virtual_path reference
    local -a sources=()

    if [[ "$direction" == "host-to-repair" ]]; then
        validate_virtual_path "$destination_virtual"
        if [[ "$mode" == "copy" ]] && target_destination_sensitive "$destination_virtual" && [[ "$approval" != "sensitive-ok" ]]; then
            fail "Sensitive repair-system destination requires explicit confirmation: $destination_virtual"
        fi
        maybe_mount_target_path "$destination_virtual" ro
        destination="$(target_destination_path "$destination_virtual" no)"
        ownership_destination="$(nearest_existing_directory "$destination")" || fail "No existing target destination parent was found."
        for source in "${requested_sources[@]}"; do
            [[ "$source" == "/" ]] || source="${source%/}"
            validate_host_source "$source"
            sources+=("$source")
        done
        if [[ "$mode" == "copy" ]]; then
            promote_target_data_rw
            maybe_mount_target_path "$destination_virtual" rw
            destination="$(target_destination_path "$destination_virtual" yes)"
            ownership_destination="$destination"
        fi
    else
        destination="$(validate_host_destination "$destination_virtual")"
        ownership_destination="$destination"
        for virtual_path in "${requested_sources[@]}"; do
            [[ "$virtual_path" == "/" ]] || virtual_path="${virtual_path%/}"
            validate_virtual_path "$virtual_path"
            maybe_mount_target_path "$virtual_path" ro
            source="$(target_source_path "$virtual_path")"
            sources+=("$source")
        done
    fi

    local source_name
    local -a seen_destination_names=() seen_destination_names_keys=()
    for source in "${sources[@]}"; do
        source_name="$(basename -- "$source")"
        [[ -n "$source_name" && "$source_name" != "." && "$source_name" != ".." ]] || fail "Invalid top-level source name: $source"
        if legacy_assoc_has seen_destination_names "$source_name"; then
            fail "Multiple selected sources would map to the same destination name '$source_name'. Copy them separately or rename one first."
        fi
        legacy_assoc_set seen_destination_names "$source_name" 1
    done

    if [[ "$mode" == "preview" && "$direction" == "host-to-repair" && ! -d "$destination" ]]; then
        log "PREVIEW: target destination directory would be created: $destination_virtual" | tee -a "$SESSION_LOG"
    elif [[ ! -d "$destination" ]]; then
        fail "Destination directory is unavailable: $destination_virtual"
    fi

    log "File Copy ${mode_label}: ${direction}" | tee -a "$SESSION_LOG"
    log "Destination: $destination_virtual" | tee -a "$SESSION_LOG"
    log "Ownership policy: $ownership" | tee -a "$SESSION_LOG"
    log "Sources: ${#sources[@]}" | tee -a "$SESSION_LOG"

    local item_count=0 cmp_count=0
    for source in "${sources[@]}"; do
        reference=""
        if [[ "$ownership" == "smart" ]]; then
            reference="$(legacy_chown_reference_for_item "$direction" "$source" "$ownership_destination")"
        fi
        log "${mode_label}: $(basename -- "$source")" | tee -a "$SESSION_LOG"
        legacy_run_copy_item "$mode" "$source" "$destination" "$reference"
        item_count=$((item_count + 1))
        if [[ "$mode" == "copy" ]]; then
            cmp_count=$((cmp_count + $(legacy_verify_copy_item "$source" "$destination")))
        fi
    done

    if [[ "$mode" == "copy" ]]; then
        sync
        log "COPY COMPLETE" | tee -a "$SESSION_LOG"
        log "  Source items: $item_count" | tee -a "$SESSION_LOG"
        log "  Regular files verified with cmp: $cmp_count" | tee -a "$SESSION_LOG"
        log "  Unrelated destination files: retained (no --delete used)" | tee -a "$SESSION_LOG"
    else
        log "PREVIEW COMPLETE - no files were changed." | tee -a "$SESSION_LOG"
    fi
}

# NOTE (A11-08): run_chroot_shell / run_host_shell are defined exactly once
# each, further down, where they branch on HOST_COMMAND_GUARD.  An earlier
# plain-delegate pair used to sit here and was shadowed by those definitions
# (dead code, removed); port.sh's verify_function_definitions now fails the
# build if any function name is ever defined twice again.

# Legacy mount-options filter.  The generated helper adds `noload` to the
# read-only ext2/ext3/ext4 mounts (the root ro mount, the boot-entry ro mount
# and the os-release probe mount all funnel through mount_recorded); Etch's
# util-linux 2.12r can reject `ro,noload` ("ext3: No journal on filesystem on
# dm-5" + "wrong fs type, bad option, bad superblock") while plain `ro` mounts
# the same filesystem fine.
#
# B6/A9-05: earlier behaviour stripped `noload` unconditionally.  That hides a
# dirty journal: a plain `ro` mount of a dirty ext filesystem replays the
# journal, silently turning the "read-only" mount into a modifying one.  The
# filter now keeps `noload` for the FIRST attempt; mount_recorded retries with
# the stripped options only when that first mount FAILS, after the tune2fs
# journal-state check (a dirty journal logs a WARNING naming the replay risk
# and the retry still proceeds - best-effort fail-soft; see mount_recorded).
# The xfs `norecovery` option is left as-is: no xfs filesystem exists on Etch,
# so the option is simply never exercised.
legacy_filter_mount_options()
{
    printf '%s' "$1"
}

# Strip exactly the `noload` option from a comma-separated mount-option list
# (the B6/A9-05 retry form).
legacy_mount_options_without_noload()
{
    printf '%s' "$1" | tr ',' '\n' | grep -v '^noload$' | paste -sd ',' -
}

mount_recorded()
{
    local source="$1" destination="$2" opt value
    local -a args=()
    shift 2
    while (($# > 0)); do
        opt="$1"
        case "$opt" in
            -o)
                [[ $# -ge 2 ]] || fail "mount_recorded: -o without an option list"
                value="$(legacy_filter_mount_options "$2")"
                if [[ -n "$value" ]]; then
                    args+=("-o" "$value")
                fi
                shift 2
                ;;
            -o*)
                value="$(legacy_filter_mount_options "${opt#-o}")"
                if [[ -n "$value" ]]; then
                    args+=("-o$value")
                fi
                shift
                ;;
            *)
                args+=("$opt")
                shift
                ;;
        esac
    done

    # B6/A9-05: the first attempt keeps `noload` (see the filter above).  The
    # retry branch below applies to ext2/3/4 sources only: the generated
    # helper adds `noload` to no other mount, so its presence IS the ext gate;
    # non-ext and modern paths are unchanged.
    local rc=0 had_noload=0
    local -a retry_args=()
    local i=0 retry_value=""
    for ((i = 0; i < ${#args[@]}; i++)); do
        opt="${args[$i]}"
        case "$opt" in
            -o)
                retry_value="${args[$((i + 1))]:-}"
                if [[ ",$retry_value," == *,noload,* ]]; then
                    had_noload=1
                    retry_value="$(legacy_mount_options_without_noload "$retry_value")"
                fi
                [[ -n "$retry_value" ]] && retry_args+=("-o" "$retry_value")
                i=$((i + 1))
                ;;
            -o*)
                retry_value="${opt#-o}"
                if [[ ",$retry_value," == *,noload,* ]]; then
                    had_noload=1
                    retry_value="$(legacy_mount_options_without_noload "$retry_value")"
                fi
                [[ -n "$retry_value" ]] && retry_args+=("-o$retry_value")
                ;;
            *)
                retry_args+=("$opt")
                ;;
        esac
    done
    # Round 57: when the first attempt carries `noload`, its failure is the
    # EXPECTED Etch path (util-linux 2.12r rejects `ro,noload` with the raw
    # "wrong fs type, bad option, bad superblock" stderr).  The retry branch
    # below already logs the attempt + the journal state at evidence level, so
    # the raw mount error must not also leak into the transcript (the user's
    # etch2 Full Repair showed those raw lines right after msg:root-component
    # even though the repair succeeded).  Silence only that expected-fail
    # attempt; a failing NON-noload mount keeps its raw error (that failure is
    # real evidence, not probing), and the retry below is unchanged.
    if (( had_noload == 1 )); then
        mount_recorded_modern "$source" "$destination" "${args[@]:-}" 2>/dev/null || rc=$?
    else
        mount_recorded_modern "$source" "$destination" "${args[@]:-}" || rc=$?
    fi
    if (( rc == 0 || had_noload == 0 )); then
        return "$rc"
    fi

    # The noload-carrying first mount failed.  Consult the journal state
    # before retrying without noload: a clean journal makes the stripped
    # retry safe; a dirty journal means the stripped retry replays the journal
    # during a nominally read-only mount.  The dirty (and unknown) case logs a
    # WARNING naming that risk and PROCEEDS - never a hard refusal: the
    # 2.6.18/Etch behaviour is unconfirmed until the rig drill, so the retry
    # keeps the mount reachable while the risk stays explicit in the log.
    # TODO(rig): confirm Etch util-linux 2.12r mount/tune2fs output and, if
    # the risk is real there, tighten this gate.
    local journal_state="" tune2fs_output=""
    tune2fs_output="$(tune2fs -l -- "$source" 2>/dev/null || true)"
    journal_state="$(printf '%s\n' "$tune2fs_output" \
        | sed -n 's/^Filesystem state:[[:space:]]*//p' | head -n1)"
    if [[ "$journal_state" == "clean" ]]; then
        log "Read-only mount with noload failed for $source; the journal is clean, retrying with plain ro"
    else
        log "WARNING: read-only mount with noload failed for $source and the journal state is not clean (${journal_state:-unknown}); retrying with plain ro may replay the target's journal during a nominally read-only mount"
    fi
    # rc still holds the failed first attempt: a successful retry must return 0.
    rc=0
    mount_recorded_modern "$source" "$destination" "${retry_args[@]:-}" || rc=$?
    return "$rc"
}

# Cycle 14: on the 2.6.18 kernel `mount -o remount,rw <path>` of the helper's
# own read-only /boot mount hangs inside the ext3 remount path (reproduced on
# the Etch rig: Full Repair stopped at "Remounting target /boot read-write";
# the boot entry is mounted `ro,noload` and its rw promotion deadlocks in the
# remount path instead of taking the normal mount-time journal path).  The
# legacy promotion detaches the recorded read-only mount and mounts the same
# source fresh read-write inside the session tree — a plain mount, never a
# remount.  The MOUNTS record is pruned (detached entries only, via the
# shared mount_records_prune) and re-recorded through mount_recorded, so the
# session cleanup still owns exactly one entry for the mountpoint.  Fail
# closed: a promotion that cannot resolve, detach or remount aborts the stage
# instead of leaving the later write stages on a read-only filesystem.
legacy_remount_rw()
{
    local dest="$1" source="$2" row=""
    [[ -n "$dest" ]] || fail "Internal legacy remount destination error."
    if [[ -z "$source" ]]; then
        # No fstab entry (an ESP-by-GPT-type helper record): read the
        # effective mount's source back from the mount table before detaching.
        row="$(target_mount_top "$dest" 2>/dev/null || true)"
        source="$(awk '{print $2}' <<<"$row")"
    fi
    [[ -n "$source" ]] \
        || fail "Unable to determine the source of the recorded target mount $dest; refusing to promote it read-write."
    umount "$dest" \
        || fail "Unable to detach the read-only target mount $dest for the read-write promotion."
    # Never forget a still-mounted record: prune only detached entries.
    mount_records_prune
    mount_recorded "$source" "$dest" -o rw \
        || fail "Unable to mount the target filesystem $source read-write at $dest."
    log "Legacy promotion: $dest remounted read-write (unmount + fresh rw mount, 2.6.18-safe)" | tee -a "$SESSION_LOG"
}

# Etch-era fstab/crypttab entries name devices with bare host-relative paths
# (/dev/hda1 as seen from the installed system's own perspective).  On the
# repair host the target disk usually carries a different device name, so the
# same bare path points at the repair host's own disk and the
# same_single_top_disk guard refuses a valid target reference.  Remap a bare
# block-device path whose disk stem differs from TARGET_DISK onto the target
# disk (e.g. /dev/hda1 on a /dev/hdb target -> /dev/hdb1), only when the
# remapped partition actually exists on this host; every other form (UUID=,
# LABEL=, /dev/mapper, by-id, by-path, whole disks) passes through unchanged.
# The remap only rewrites the host-relative name: the caller still validates
# the result against the target disk with same_single_top_disk, so nothing
# is weakened.
legacy_remap_target_device_path()
{
    local source="$1" stem="" number="" target_base="" candidate=""
    [[ -n "$source" ]] || { printf '%s\n' "$source"; return 0; }
    case "$source" in
        /dev/mapper/*|/dev/disk/*|/dev/dm-*|/dev/md*|/dev/loop*) printf '%s\n' "$source"; return 0 ;;
    esac
    [[ "$source" == /dev/[a-z]*[0-9]* ]] || { printf '%s\n' "$source"; return 0; }
    [[ -n "$TARGET_DISK" && "$TARGET_DISK" == /dev/* ]] \
        || { printf '%s\n' "$source"; return 0; }
    stem="${source#/dev/}"
    target_base="${TARGET_DISK#/dev/}"
    number="$(printf '%s' "$stem" | legacy_sed_ext -n 's/^[a-z]+([0-9]+)$/\1/p')"
    [[ -n "$number" ]] || { printf '%s\n' "$source"; return 0; }
    # Already target-relative: the disk stem matches the target disk.
    [[ "$stem" == "$target_base$number" ]] && { printf '%s\n' "$source"; return 0; }
    candidate="/dev/${target_base}${number}"
    if [[ -b "$candidate" ]]; then
        printf '%s\n' "$candidate"
        return 0
    fi
    printf '%s\n' "$source"
    return 0
}

# The fstab/crypttab source resolution remaps the resolved bare device path
# through the legacy host-relative rewrite above; the modern resolution
# (UUID=/LABEL=/PARTUUID= and readlink -f for /dev paths) is unchanged.
resolve_fstab_source()
{
    local resolved=""
    resolved="$(resolve_fstab_source_modern "$@")" || return $?
    printf '%s\n' "$(legacy_remap_target_device_path "$resolved")"
}

# Read the LUKS passphrase from stdin, strip exactly one trailing CR/LF
# (the GUI writes the raw passphrase and closes stdin; a scripted caller may
# append a newline that cryptsetup 1.0 would otherwise treat as part of the
# key), and write it to a mode-600 keyfile under the session state. Prints the
# keyfile path; the caller deletes the keyfile after the open attempt. An
# empty passphrase keeps the cryptsetup rc-2 semantics (UNLOCK_AUTH_FAILED).
legacy_unlock_keyfile_from_stdin()
{
    local keyfile="${1:-}" passphrase=""
    [[ -n "$keyfile" ]] || fail "Internal unlock keyfile error."
    # A9-14: cap the first line at 1024 characters.  `read -n` stops at the
    # cap even when the line continues, so a full-cap read proves the line
    # was truncated (the exact-1024 case is refused too - the boundary is
    # indistinguishable from truncation).
    IFS= read -r -n 1024 passphrase || true
    if [[ ${#passphrase} -eq 1024 ]]; then
        printf 'UNLOCK_AUTH_FAILED=1\n' >&2
        fail "The LUKS passphrase is longer than 1024 characters; refusing."
    fi
    passphrase="${passphrase%$'\r'}"
    if [[ -z "$passphrase" ]]; then
        printf 'UNLOCK_AUTH_FAILED=1\n' >&2
        fail "An empty LUKS passphrase was received on stdin."
    fi
    # A9-02: create the session keyfile umask-insensitively so no
    # world-readable window exists between creation and the chmod.
    ( umask 077; : > "$keyfile" ) || fail "Cannot create the session keyfile."
    chmod 600 "$keyfile" || fail "Cannot restrict the session keyfile."
    printf '%s' "$passphrase" > "$keyfile" || fail "Cannot write the session keyfile."
    passphrase=""
    printf '%s\n' "$keyfile"
}

# Read the LUKS passphrase from the GUI's mode-600 keyfile argument
# (Qt 3.3.7 QProcess cannot deliver stdin), strip exactly one trailing CR/LF
# and write it to the mode-600 session keyfile. The caller deletes the
# session keyfile after the open attempt; the argument file itself is NEVER
# deleted here (the Qt3 GUI unlinks its own file when the command finishes).
legacy_unlock_keyfile_from_file()
{
    local source="${1:-}" keyfile="${2:-}" passphrase="" keyfile_size=""
    [[ -n "$source" && -n "$keyfile" ]] || fail "Internal unlock keyfile error."
    # A9-14: stat sanity cap before anything is read from the file.
    keyfile_size="$(stat -c '%s' -- "$source" 2>/dev/null || true)"
    [[ -n "$keyfile_size" ]] || fail "Unable to stat the unlock keyfile."
    [[ "$keyfile_size" -le 65536 ]] \
        || fail "The unlock keyfile exceeds the 65536-byte sanity cap; refusing."
    IFS= read -r -n 1024 passphrase < "$source" || true
    if [[ ${#passphrase} -eq 1024 ]]; then
        printf 'UNLOCK_AUTH_FAILED=1\n' >&2
        fail "The LUKS passphrase is longer than 1024 characters; refusing."
    fi
    passphrase="${passphrase%$'\r'}"
    if [[ -z "$passphrase" ]]; then
        printf 'UNLOCK_AUTH_FAILED=1\n' >&2
        fail "An empty LUKS passphrase was read from the keyfile."
    fi
    # A9-02: umask-insensitive creation (see the stdin form).
    ( umask 077; : > "$keyfile" ) || fail "Cannot create the session keyfile."
    chmod 600 "$keyfile" || fail "Cannot restrict the session keyfile."
    printf '%s' "$passphrase" > "$keyfile" || fail "Cannot write the session keyfile."
    passphrase=""
    printf '%s\n' "$keyfile"
}

# LUKS unlock for Etch's cryptsetup 1.0.  The modern helper opens with
# `cryptsetup open --type luks --key-file - "$device" "$name"`; cryptsetup 1.0
# has neither the `open` subcommand nor `--type` (its actions are
# `luksOpen <device> <name>` and its flag is `-d|--key-file`).  Every modern
# preflight is kept verbatim - the protected-host and same-disk asserts, the
# `cryptsetup isLuks` verification, the `luks-<uuid>` mapper naming, the
# existing-mapper reuse, the mapper-name-collision refusal, the rc-2
# passphrase-retry marker and the `UNLOCKED=<mapper>` output - only the
# opening invocation (and its failure cleanup) uses the 1.0 syntax.  The
# stdin key semantics are identical: the GUI closes stdin right after the
# passphrase, and --key-file - consumes the exact bytes.
# Cycle 12: the legacy read-only file system check keeps the target's
# helper-owned mounts and skips every device that is mounted under the
# target (the root, usr, var, tmp, home and boot entries) with the modern
# offline-only skip lines; running an offline fsck over a live filesystem on
# Etch's IDE/PIO disk takes tens of minutes. fs-repair flows are unaffected
# (they do not go through fs_inspect_scope).
filesystem_release_all_mounts()
{
    return 0
}

# Cycle 12: for the legacy target scope, the target's own helper mounts are
# the selected repair system and count as mounted for the offline-only skip
# (the modern helper releases those mounts first, so its scan excludes them).
filesystem_mountpoint_for_device()
{
    local device="$1" hint="${2:-}" source mountpoint
    if (( RUNNING_HOST_MODE == 1 )); then
        hint=""
    elif [[ -n "$hint" && -n "$TARGET_ROOT" ]] && mountpoint -q "$TARGET_ROOT$hint" 2>/dev/null; then
        printf '%s\n' "$hint"
        return 0
    fi
    while IFS=' ' read -r source mountpoint; do
        [[ -n "$source" && -n "$mountpoint" ]] || continue
        source="${source%%\[*}"
        [[ "$(canonical_block "$source" 2>/dev/null || true)" == "$device" ]] || continue
        printf '%s\n' "$mountpoint"
        return 0
    done < <(findmnt -rn -o SOURCE,TARGET 2>/dev/null || true)
    printf '\n'
}

# Cycle 12 loop 2: cryptsetup 1.0 status parsing. Etch prints
# `device:  /dev/.static/dev/hdb5` — the trailing colon breaks the modern
# field match and the /dev/.static prefix defeats readlink -f, so an
# already-open mapper was never recognized (spurious "Mapper name
# collision"). Strip both before the caller's canonical comparison.
# A12-02: the binary resolves through the standard-location probe so a
# launch path without /sbin in PATH still parses the status.
legacy_crypt_status_device()
{
    local name="$1" value="" cryptsetup_bin=""
    cryptsetup_bin="$(legacy_standard_tool_path cryptsetup)" || return 1
    value="$("$cryptsetup_bin" status "$name" 2>/dev/null \
        | awk -F: '$1 ~ /^[ \t]*device$/ {gsub(/^[ \t]+|[ \t]+$/, "", $2); print $2; exit}')"
    [[ -n "$value" ]] || return 1
    # /dev/.static/dev/hdb5 -> /dev/hdb5 (the .static tree mirrors /dev, so
    # the prefix is dropped while the /dev/ root stays).
    value="${value#/dev/.static}"
    printf '%s\n' "$value"
}

# Cycle 12 loop 2: the existing-mapper lookup uses the legacy status parser
# and the canonical-path comparison (the modern body is otherwise identical).
find_crypt_mapper_for_device()
{
    local device="$1" canonical alias name existing_device
    canonical="$(canonical_block "$device")" || return 1
    # A12-02: probe the standard Etch locations instead of a bare PATH
    # lookup, so an already-open mapper is recognized on every launch path
    # (legacy_crypt_status_device re-resolves the same binary per status).
    legacy_standard_tool_path cryptsetup >/dev/null 2>&1 || return 1
    for alias in /dev/mapper/*; do
        [[ -e "$alias" || -L "$alias" ]] || continue
        name="$(basename -- "$alias")"
        [[ "$name" == "control" ]] && continue
        existing_device="$(legacy_crypt_status_device "$name")" || continue
        existing_device="$(readlink -f -- "$existing_device" 2>/dev/null || true)"
        [[ -n "$existing_device" ]] || continue
        if [[ "$existing_device" == "$canonical" ]]; then
            printf '%s\n' "$alias"
            return 0
        fi
    done
    return 1
}

# Cycle 12 loop 3: on the 2.6.18 kernel `mount -o remount,bind,ro` of a
# single-file bind fails with EBUSY, so the legacy resolver is a file COPY:
# the host /etc/resolv.conf is copied over the target's file (the target's
# original is backed up first, mode preserved), both are recorded for the
# teardown restore, and nothing is ever remounted. Idempotent: an existing
# copy is reused, so promote_target_data_rw cannot re-trigger it.
LEGACY_RESOLVER_DESTINATION=""
LEGACY_RESOLVER_BACKUP=""
# A12-07: the persistent marker proves that THIS helper made the resolver
# copy (it survives an interrupted session whose in-memory state died with
# it).  The A9-09 leftover guard consults it instead of the content alone:
# two systems that share the identical resolver file (for example two
# recovery rigs behind the same user-mode-network DNS) are not an
# interrupted copy and must not be refused.
LEGACY_RESOLVER_MARKER="$STATE_ROOT/resolver-copy-marker"
mount_target_resolver()
{
    local target_link="$TARGET_ROOT/etc/resolv.conf" link destination root_real
    [[ -r /etc/resolv.conf ]] || return 0
    [[ -e "$target_link" || -L "$target_link" ]] || return 0
    if [[ -L "$target_link" ]]; then
        link="$(readlink -- "$target_link")"
        if [[ "$link" == /* ]]; then
            destination="$TARGET_ROOT$link"
        else
            destination="$(dirname -- "$target_link")/$link"
        fi
    else
        destination="$target_link"
    fi
    # Fail closed: the destination must stay inside TARGET_ROOT and must not
    # be a symlink (copying over a symlink would clobber the link itself).
    root_real="$(realpath_existing "$TARGET_ROOT" 2>/dev/null || true)"
    [[ -n "$root_real" ]] || return 0
    path_within "$(realpath -m -- "$destination")" "$root_real" \
        || fail "Target resolver path escapes the selected root: $destination"
    [[ -L "$destination" ]] \
        && fail "Target resolver destination is a symlink: $destination"
    if [[ -e "$LEGACY_RESOLVER_DESTINATION" \
        && "$LEGACY_RESOLVER_DESTINATION" == "$destination" ]]; then
        log "Target resolver copy already present at $destination (reused)" | tee -a "$SESSION_LOG"
        return 0
    fi
    mkdir -p -- "$(dirname -- "$destination")"
    if [[ -e "$destination" ]]; then
        # A9-09: a destination that already equals the recovery-host resolver
        # is the leftover copy of an interrupted session whose backup was
        # lost.  Backing it up again would preserve a polluted file as the
        # target's "original"; refuse and name the scenario instead.
        # A12-07: the refusal requires the persistent marker (the copy this
        # helper made earlier) at the same destination — content equality
        # alone is not evidence, because a target whose own resolver file is
        # byte-identical to the recovery host's (shared DNS behind user-mode
        # networking, as on the reference Etch rigs) must keep repairing.
        if cmp -s -- "$destination" /etc/resolv.conf 2>/dev/null \
            && [[ -s "$LEGACY_RESOLVER_MARKER" ]] \
            && [[ "$(head -n1 "$LEGACY_RESOLVER_MARKER" 2>/dev/null || true)" == "$destination" ]]; then
            fail "The target resolver already holds the recovery-host copy from an interrupted session; refusing to re-backup a polluted file. Restore the target's original $destination manually (delete $LEGACY_RESOLVER_MARKER when the two systems share the identical resolver file) and retry."
        fi
        rm -f -- "$LEGACY_RESOLVER_MARKER" 2>/dev/null || true
        LEGACY_RESOLVER_BACKUP="$SESSION_DIR/resolv.conf.target.before"
        cp -a -- "$destination" "$LEGACY_RESOLVER_BACKUP" \
            || fail "Unable to back up the target resolver before the temporary copy."
    fi
    cp -- /etc/resolv.conf "$destination" \
        || fail "Unable to copy the recovery-host resolver into the target."
    LEGACY_RESOLVER_DESTINATION="$destination"
    # A12-07: record the copy persistently so the next session can tell a
    # genuine leftover from an identical-content original.  A marker write
    # failure aborts the copy path (fail closed): an untracked copy must
    # never become an unprovable "original" later.
    printf '%s\n' "$destination" > "$LEGACY_RESOLVER_MARKER" \
        || fail "Unable to record the resolver copy marker; the target resolver copy was not established."
    log "Copied recovery-host resolver into the target chroot (temporary; restored on exit)" | tee -a "$SESSION_LOG"
}

# Cycle 12 loop 3: the teardown restores the target's original resolver file
# (or removes the temporary copy when there was none) before the modern
# cleanup runs; the resolver is no longer a mount, so MOUNTS never carries it.
cleanup()
{
    local rc=$?
    # Match cleanup_modern's entry guard: resolver restoration is best-effort,
    # and no teardown failure may abort before the modern unmount loop.
    set +e
    if [[ -n "$LEGACY_RESOLVER_DESTINATION" ]]; then
        # A9-09: restore only while the destination still equals the
        # recovery-host resolver (the copy we made).  A destination that was
        # changed by the user or another tool after the copy is never
        # overwritten: log the skip and keep the backup as evidence.
        if [[ -e "$LEGACY_RESOLVER_DESTINATION" ]] \
            && cmp -s -- "$LEGACY_RESOLVER_DESTINATION" /etc/resolv.conf 2>/dev/null; then
            if [[ -n "$LEGACY_RESOLVER_BACKUP" && -e "$LEGACY_RESOLVER_BACKUP" ]]; then
                cp -a -- "$LEGACY_RESOLVER_BACKUP" "$LEGACY_RESOLVER_DESTINATION" 2>/dev/null \
                    || log "WARN: could not restore the target resolver copy." | tee -a "$SESSION_LOG"
                rm -f -- "$LEGACY_RESOLVER_BACKUP" 2>/dev/null || true
            else
                rm -f -- "$LEGACY_RESOLVER_DESTINATION" 2>/dev/null || true
            fi
        else
            log "ERROR: the resolver destination no longer equals the recovery-host resolver (changed by the user or another tool); the target's original file was NOT overwritten and the pre-copy backup was kept at $LEGACY_RESOLVER_BACKUP." | tee -a "$SESSION_LOG"
        fi
        # A12-07: this session's copy is resolved (restored, or proven no
        # longer present), so the persistent marker goes with it — a stale
        # marker must never refuse a later, legitimate session.
        rm -f -- "$LEGACY_RESOLVER_MARKER" 2>/dev/null || true
        LEGACY_RESOLVER_DESTINATION=""
        LEGACY_RESOLVER_BACKUP=""
    fi
    # A9-09 follow-up (rc preservation): the modern teardown body
    # (cleanup_modern, renamed by port.sh) captures $? itself, and the
    # resolver block above runs before that capture, so a helper failure's
    # exit status (or an INT/TERM/HUP status) must be handed over explicitly.
    # cleanup_modern reads LEGACY_CLEANUP_RC first (port.sh rewrites its
    # capture line), so the original status survives every teardown path.
    LEGACY_CLEANUP_RC="$rc"
    cleanup_modern
    return $rc
}

# Cycle 12: blkid TYPE probe for an absolute device path. The unlock mapper
# chain passes real /dev/mapper nodes (on Etch they are block nodes, not
# symlinks, so a readlink/basename translation would probe a nonexistent
# /dev/<name>); Etch's blkid may predate -o/-s, hence the TYPE= fallback.
legacy_blkid_value_path()
{
    local path="$1" real="" value=""
    real="$(legacy_real_tool_path blkid)" || return 0
    value="$("$real" -o value -s TYPE -- "$path" 2>/dev/null | head -n1 || true)"
    if [[ -z "$value" ]]; then
        value="$("$real" -- "$path" 2>/dev/null | head -n1 | sed -n 's/.*TYPE="\([^"]*\)".*/\1/p' || true)"
    fi
    printf '%s\n' "$value"
}

# A9-02: create the root-owned mode-0700 session directory when none exists
# (the unlock verb runs before prepare_target in a session).  prepare_target
# reuses the directory afterwards instead of replacing it with a fresh one.
legacy_unlock_ensure_session()
{
    if [[ -z "$SESSION_DIR" ]]; then
        SESSION_DIR="$(mktemp -d "$STATE_ROOT/session.XXXXXX")" \
            || fail "Unable to create the session directory for unlock."
        chmod 0700 -- "$SESSION_DIR" \
            || fail "Unable to secure the session directory for unlock."
        SESSION_LOG="$SESSION_DIR/session.log"
        touch "$SESSION_LOG" || fail "Unable to create the session log for unlock."
    fi
}

# A9-01: the caller-supplied unlock keyfile must be a regular file whose
# resolved path equals the raw argument, so a path that resolves through ANY
# symlink (final component or intermediate directory) is refused before the
# file is ever read.
legacy_unlock_keyfile_path_safe()
{
    local keyfile_arg="$1" real=""
    [[ -f "$keyfile_arg" && ! -L "$keyfile_arg" ]] || return 1
    real="$(realpath -- "$keyfile_arg" 2>/dev/null || true)"
    [[ -n "$real" && "$real" == "$keyfile_arg" ]] || return 1
    return 0
}

# A9-01: prove the keyfile ownership instead of accepting the effective uid.
#   - SUDO_UID present (sudo recorded the invoker): the file uid must equal
#     SUDO_UID and a given --key-owner must equal it too;
#   - no SUDO_UID: a non-zero --key-owner must match the file uid (the
#     gksu/gksudo case, which records no SUDO_UID);
#   - anything else has no provable owner and fails closed.
legacy_unlock_keyfile_owner_proven()
{
    local keyfile_arg="$1" key_owner_arg="${2:-}" uid=""
    uid="$(stat -c '%u' -- "$keyfile_arg" 2>/dev/null || true)"
    [[ -n "$uid" ]] || return 1
    if [[ -n "${SUDO_UID:-}" ]]; then
        [[ "$uid" == "$SUDO_UID" ]] || return 1
        if [[ -n "$key_owner_arg" ]]; then
            [[ "$key_owner_arg" == "$SUDO_UID" ]] || return 1
        fi
        return 0
    fi
    if [[ -n "$key_owner_arg" && "$key_owner_arg" != "0" ]]; then
        [[ "$uid" == "$key_owner_arg" ]] || return 1
        return 0
    fi
    return 1
}

unlock_target()
{
    local fstype uuid mapper_name mapper_path existing_mapper crypt_rc
    local keyfile_arg="" key_owner_arg=""
    local CRYPTSETUP_BIN=""
    while (($# > 0)); do
        case "$1" in
            --key-file)
                keyfile_arg="${2:-}"
                [[ -n "$keyfile_arg" ]] || fail "unlock --key-file requires a path."
                shift 2
                ;;
            --key-owner)
                key_owner_arg="${2:-}"
                [[ -n "$key_owner_arg" ]] || fail "unlock --key-owner requires a uid."
                shift 2
                ;;
            *)
                fail "unlock does not accept extra arguments."
                ;;
        esac
    done

    need lsblk
    need findmnt
    need readlink
    # A12-02: probe the standard Etch locations (/sbin/cryptsetup,
    # /usr/sbin/cryptsetup) plus PATH instead of the bare `command -v` the
    # modern `need` performs, so the unlock preflight passes on launch paths
    # whose PATH lacks the sbin directories.
    CRYPTSETUP_BIN="$(legacy_standard_tool_path cryptsetup)" \
        || fail "Required host command not found: cryptsetup (checked /sbin/cryptsetup, /usr/sbin/cryptsetup and PATH)"

    TARGET_DISK="$(canonical_block "$TARGET_DISK")" || fail "Target disk is not a block device."
    ROOT_DEVICE="$(canonical_block "$ROOT_DEVICE")" || fail "LUKS component is not a block device."

    assert_target_not_host "$TARGET_DISK"
    same_single_top_disk "$TARGET_DISK" "$ROOT_DEVICE" \
        || fail "Selected encrypted component does not belong exclusively to the target disk."

    fstype="$(lsblk -ndo FSTYPE "$ROOT_DEVICE" 2>/dev/null | head -n1)"
    if [[ "$fstype" != "crypto_LUKS" ]] && ! "$CRYPTSETUP_BIN" isLuks "$ROOT_DEVICE" >/dev/null 2>&1; then
        fail "Selected component is not a LUKS container: $ROOT_DEVICE"
    fi

    uuid="$("$CRYPTSETUP_BIN" luksUUID "$ROOT_DEVICE" 2>/dev/null || true)"
    [[ -n "$uuid" ]] || fail "Unable to determine the LUKS UUID."

    # Debian/TUXEDO crypttab convention uses luks-<UUID>; opening with the
    # installed-system style name from the beginning prevents a repair chroot
    # from later seeing a stale boot-bitch-* mount source.
    mapper_name="luks-$uuid"
    mapper_path="/dev/mapper/$mapper_name"

    # Reuse any existing dm-crypt mapping of this exact LUKS device; Boot
    # Bitch must not create a second mapping or close one it does not own.
    existing_mapper="$(find_crypt_mapper_for_device "$ROOT_DEVICE" 2>/dev/null || true)"
    if [[ -n "$existing_mapper" ]]; then
        log "LUKS target is already unlocked by existing mapper: $existing_mapper"
        printf 'UNLOCKED=%s\n' "$existing_mapper"
        # Cycle 12: a fresh GUI process must still be able to resolve the root
        # on the already-open mapper chain, so the same read-only probe runs
        # here and UNLOCKED_ROOT follows UNLOCKED.
        legacy_unlock_root_probe "$existing_mapper"
        return 0
    fi

    if [[ -e "$mapper_path" || -L "$mapper_path" ]]; then
        fail "Mapper name collision at $mapper_path; refusing to replace an existing mapping."
    fi

    log "Protected host check: PASS"
    log "Unlocking LUKS target $ROOT_DEVICE"
    log "Mapper name: $mapper_name"

    # The passphrase arrives either on stdin (one trailing newline/CR is
    # tolerated) or through the GUI's --key-file argument (a mode-600 regular
    # file whose ownership can be proven, because Qt 3.3.7 QProcess cannot
    # deliver stdin). Both channels land in a mode-600 session keyfile that
    # is deleted on every path, failure included. The helper NEVER deletes a
    # caller-supplied keyfile: the Qt3 GUI unlinks its own file when the
    # command finishes.
    local keyfile=""
    if [[ -n "$keyfile_arg" ]]; then
        legacy_unlock_keyfile_path_safe "$keyfile_arg" \
            || fail "The unlock keyfile is not a plain, symlink-free regular file: $keyfile_arg"
        legacy_unlock_keyfile_owner_proven "$keyfile_arg" "$key_owner_arg" \
            || fail "The unlock keyfile owner cannot be proven; refusing."
        # A9-02: the unlock verb runs before prepare_target, so the session
        # directory does not exist yet.  Create it first (root-owned, mode
        # 0700) so the passphrase keyfile never lands at /unlock-keyfile and
        # the session log has a home; prepare_target reuses it afterwards.
        legacy_unlock_ensure_session
        keyfile="$(legacy_unlock_keyfile_from_file "$keyfile_arg" "$SESSION_DIR/unlock-keyfile")"
    else
        legacy_unlock_ensure_session
        keyfile="$(legacy_unlock_keyfile_from_stdin "$SESSION_DIR/unlock-keyfile")"
    fi

    # cryptsetup 1.0 exit code 2 is the documented "no permission" result,
    # which includes an incorrect LUKS passphrase. Emit the machine-readable
    # marker so the GUI can offer a passphrase retry without re-authorizing.
    set +e
    "$CRYPTSETUP_BIN" --key-file "$keyfile" luksOpen "$ROOT_DEVICE" "$mapper_name"
    crypt_rc=$?
    set -e
    rm -f -- "$keyfile"
    if (( crypt_rc != 0 )); then
        if (( crypt_rc == 2 )); then
            printf 'UNLOCK_AUTH_FAILED=1\n' >&2
            fail "LUKS passphrase was not accepted."
        fi
        fail "cryptsetup could not unlock the selected LUKS target (exit code $crypt_rc)."
    fi

    [[ -b "$mapper_path" ]] || {
        "$CRYPTSETUP_BIN" luksClose "$mapper_path" >/dev/null 2>&1 || true
        fail "cryptsetup reported success but the mapper device did not appear."
    }

    # Etch LVM: the unlocked PV's volume group stays invisible to the GUI
    # rescan until the kernel scans and activates it, so the target's logical
    # volumes (/dev/mapper/debian-root etc.) would never appear and the root
    # could not auto-resolve.  Best-effort only - a scan that finds nothing
    # must not fail the unlock - and never deactivates anything.
    if [[ -n "$(legacy_real_tool_path vgscan)" \
        && -n "$(legacy_real_tool_path vgchange)" ]]; then
        local lv_count="" activation_output=""
        vgscan --mknodes >/dev/null 2>&1 || true
        activation_output="$(vgchange -ay 2>&1 || true)"
        lv_count="$(printf '%s\n' "$activation_output" \
            | awk '/logical volume/ { for (i = 1; i <= NF; i++) if ($i ~ /^[0-9]+$/) { sum += $i; break } } END { print sum + 0 }')"
        if [[ -n "$lv_count" && "$lv_count" != "0" ]]; then
            log "LVM scan/activation after unlock: $lv_count logical volume(s) activated"
        else
            log "LVM scan/activation after unlock: no new logical volumes reported"
        fi
    fi

    log "LUKS unlock complete. The mapper remains open for this recovery session."
    printf 'UNLOCKED=%s\n' "$mapper_path"
    legacy_unlock_root_probe "$mapper_path"
}

# Cycle 14: blkid UUID probe for an absolute device path (same modern /
# Etch-era output handling as the TYPE probe).
legacy_blkid_uuid_path()
{
    local path="$1" real="" value=""
    real="$(legacy_real_tool_path blkid)" || return 0
    value="$("$real" -o value -s UUID -- "$path" 2>/dev/null | head -n1 || true)"
    if [[ -z "$value" ]]; then
        value="$("$real" -- "$path" 2>/dev/null | head -n1 | sed -n 's/.*UUID="\([^"]*\)".*/\1/p' || true)"
    fi
    printf '%s\n' "$value"
}

# Cycle 11/12: resolve the Linux root candidate on the opened mapper chain
# with the port's read-only fstype probe (blkid; never a mount), so the GUI
# can enable Select Target with the helper-confirmed component even though
# its read-only inventory cannot see the mapped LV's filesystem.  Prefer an LV
# whose name matches root (case-insensitive); otherwise the first LV with a
# known Linux filesystem.  No candidate emits no line and the GUI keeps its
# existing fail-closed behavior.  The same probe runs for a mapper that was
# already open (existing-mapper reuse).
#
# B6/A9-08: the candidates are scoped to the unlocked PV's OWN volume group
# (pvs names the VG for this exact PV, lvs lists its logical volumes), so a
# foreign running-host LV with a Linux filesystem can never become
# UNLOCKED_ROOT.  When the LVM tooling is missing or no VG is provable, the
# probe falls back to the previous unscoped behaviour with a WARNING - the
# candidate is never silently dropped and the later same-disk/host guards
# remain the hard backstop.
#
# D-C4(a) (the Etch post-L2 residual): two honesty fixes on top of B6/A9-08.
# (1) The running host's OWN root device(s) (read from /proc/mounts) are
# excluded from the candidates: assert_target_not_host already proved the
# selected disk is not the host's disk, so the host root can never be the
# unlocked target's root.  This closes the observed class - the unscoped
# probe used to name /dev/mapper/debian1-root (the RUNNING host's root) for a
# /dev/hdb unlock, because Etch's LVM2 2.02.07 lacks the lv_path report field
# (the scoping fallback) and 'debian1-root' merely shares the *root* suffix.
# (2) When several root-named candidates remain and their volume group cannot
# be scoped to the unlocked PV, the probe no longer silently picks the
# sort-last one: it emits the honest UNLOCKED_ROOT_UNRESOLVED form naming the
# candidates and NO UNLOCKED_ROOT line, so the GUI keeps its fail-closed
# behavior instead of committing a possibly-running-host root.
#
# The VG-scoped listing itself now tries the lv_path report field first (the
# modern shape) and falls back to the lv_name field that Etch's LVM2 2.02.07
# actually supports, so the scope is established on the Etch rig instead of
# degrading to the unscoped probe.

# Print the canonicalized device(s) the running host mounts at / (read-only
# /proc/mounts).  The unlock's same-disk guards prove the selected target
# cannot be the host's disk, so these devices must never be offered as the
# unlocked root.
legacy_running_host_root_devices()
{
    awk '$2 == "/" && $1 ~ /^\/dev\// { print $1 }' /proc/mounts 2>/dev/null \
        | while IFS= read -r dev; do
            canonical="$(readlink -f -- "$dev" 2>/dev/null || true)"
            [[ -n "$canonical" ]] && printf '%s\n' "$canonical"
        done || true
}

legacy_unlock_root_probe()
{
    local mapper_path="$1" unlocked_root="" unlocked_fstype=""
    local candidate_name="" fstype_probe="" fallback_name="" fallback_fstype=""
    local pvs_bin="" lvs_bin="" vg_name="" lv_item="" lv_path="" in_vg=0 scope_vg=0
    local entry_real="" host_dev="" root_fstype=""
    local -a vg_lvs=()
    local -a host_roots=()
    local -a root_candidates=()
    # D-C4(a): exclude the running host's own root device(s) from the
    # candidates (the evidence-driven exclusion above).
    while IFS= read -r host_dev; do
        [[ -n "$host_dev" ]] || continue
        host_roots+=("$host_dev")
    done < <(legacy_running_host_root_devices)
    if (( ${#host_roots[@]} > 0 )); then
        log "Unlocked-root probe: excluding the running host root device(s) (${#host_roots[@]}); the same-disk guards prove the target cannot be the host"
    fi
    pvs_bin="$(legacy_real_tool_path pvs || true)"
    lvs_bin="$(legacy_real_tool_path lvs || true)"
    vg_name=""
    if [[ -n "$pvs_bin" ]]; then
        vg_name="$("$pvs_bin" --noheadings -o vg_name -- "$mapper_path" 2>/dev/null \
            | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' | grep -v '^$' | head -n1 || true)"
    fi
    if [[ -n "$vg_name" && -n "$lvs_bin" ]]; then
        # D-C4(a): lv_path (the modern field) first; lv_name when the older
        # tooling reports no lv_path column (Etch's LVM2 2.02.07).  The
        # basename comparison below accepts both shapes.
        while IFS= read -r lv_path; do
            lv_path="$(printf '%s' "$lv_path" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
            [[ -n "$lv_path" ]] || continue
            vg_lvs+=("$lv_path")
        done < <("$lvs_bin" --noheadings -o lv_path -- "$vg_name" 2>/dev/null || true)
        if (( ${#vg_lvs[@]} == 0 )); then
            while IFS= read -r lv_path; do
                lv_path="$(printf '%s' "$lv_path" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
                [[ -n "$lv_path" ]] || continue
                vg_lvs+=("$lv_path")
            done < <("$lvs_bin" --noheadings -o lv_name -- "$vg_name" 2>/dev/null || true)
        fi
        if (( ${#vg_lvs[@]} > 0 )); then
            scope_vg=1
            log "Unlocked-root probe scoped to volume group '$vg_name' (${#vg_lvs[@]} logical volume(s))"
        else
            log "WARNING: volume group '$vg_name' was proven for $mapper_path but no logical volumes could be listed; falling back to the unscoped unlocked-root probe (the host-root exclusion and the same-disk/host guards remain the backstops)"
        fi
    elif [[ -n "$vg_name" ]]; then
        log "WARNING: volume group '$vg_name' was proven for $mapper_path but lvs is not installed in the recovery environment; falling back to the unscoped unlocked-root probe (the host-root exclusion and the same-disk/host guards remain the backstops)"
    else
        log "WARNING: no volume group could be proven for $mapper_path (LVM tooling missing or the device is not a PV); falling back to the unscoped unlocked-root probe (the host-root exclusion and the same-disk/host guards remain the backstops)"
    fi
    while IFS= read -r entry; do
        [[ -n "$entry" ]] || continue
        [[ "$entry" == "$mapper_path" || "$entry" == *control* ]] && continue
        if (( scope_vg == 1 )); then
            in_vg=0
            for lv_item in "${vg_lvs[@]}"; do
                # D-C4(a): the lv_path listing compares as a path; the
                # lv_name fallback (Etch's LVM2 2.02.07 has no lv_path
                # column) compares as the VG-LV mapper name (<vg>-<lv>,
                # the LVM default naming on that era).  The VG-LV clause is
                # harmless for a lv_path item (its "$vg_name-<full path>"
                # form can never equal a basename), so no shape flag is
                # needed.
                if [[ "$entry" == "$lv_item" \
                    || "$(basename -- "$entry")" == "$(basename -- "$lv_item")" \
                    || "$(basename -- "$entry")" == "$vg_name-$lv_item" ]]; then
                    in_vg=1
                    break
                fi
            done
            # Candidates not in the unlocked PV's volume group are skipped:
            # they belong to the running host (or another target) and its LVs
            # must never be offered as the unlocked root.
            (( in_vg == 1 )) || continue
        fi
        candidate_name="${entry##*/}"
        [[ -n "$candidate_name" ]] || continue
        # D-C4(a): skip the running host's own root device(s) in every scope
        # shape (the exclusion is evidence-based, never a name heuristic).
        entry_real="$(readlink -f -- "$entry" 2>/dev/null || true)"
        [[ -n "$entry_real" ]] || continue
        for host_dev in "${host_roots[@]}"; do
            [[ "$entry_real" == "$host_dev" ]] && continue 2
        done
        # /dev/mapper entries on Etch are real block nodes (readlink -f is the
        # identity), so the path is probed directly.
        fstype_probe="$(legacy_blkid_value_path "$entry")"
        case "$fstype_probe" in
            ext2|ext3|ext4|reiserfs|xfs|jfs)
                case "$candidate_name" in
                    *root*|*ROOT*)
                        root_candidates+=("$entry")
                        [[ -n "$root_fstype" ]] || root_fstype="$fstype_probe"
                        ;;
                esac
                if [[ -z "$fallback_name" ]]; then
                    fallback_name="$entry"
                    fallback_fstype="$fstype_probe"
                fi
                ;;
        esac
    done < <(find /dev/mapper -maxdepth 1 \( -type b -o -type l \) 2>/dev/null | sort)
    if (( ${#root_candidates[@]} == 1 )); then
        unlocked_root="${root_candidates[0]}"
        unlocked_fstype="$root_fstype"
    elif (( ${#root_candidates[@]} > 1 )); then
        # D-C4(a): several root-named candidates and no way to scope them to
        # the unlocked PV - the honest unresolved form (the GUI keeps its
        # fail-closed behavior; no UNLOCKED_ROOT line is emitted).
        local candidate_list=""
        local root_candidate=""
        for root_candidate in "${root_candidates[@]}"; do
            candidate_list="${candidate_list:+$candidate_list, }$root_candidate"
        done
        log "Unlocked-root probe unresolved: ${#root_candidates[@]} root-named candidates remain after the volume-group scope and the host-root exclusion ($candidate_list); emitting the honest UNLOCKED_ROOT_UNRESOLVED form"
        printf 'UNLOCKED_ROOT_UNRESOLVED=%s\n' "$candidate_list"
        return 0
    else
        unlocked_root="$fallback_name"
        unlocked_fstype="$fallback_fstype"
    fi
    if [[ -n "$unlocked_root" ]]; then
        local unlocked_uuid=""
        unlocked_uuid="$(legacy_blkid_uuid_path "$unlocked_root")"
        log "Unlocked root candidate: $unlocked_root (${unlocked_fstype:-unknown fstype})"
        printf 'UNLOCKED_ROOT=%s\n' "$unlocked_root"
        if [[ -n "$unlocked_fstype" ]]; then
            printf 'UNLOCKED_ROOT_FSTYPE=%s\n' "$unlocked_fstype"
        fi
        if [[ -n "$unlocked_uuid" ]]; then
            printf 'UNLOCKED_ROOT_UUID=%s\n' "$unlocked_uuid"
        fi
    fi
    return 0
}

run_chroot_shell()
{
    legacy_require_feature shell
    if (( HOST_COMMAND_GUARD == 1 )); then
        # EFI host: keep the fail-closed modern isolated path.
        run_chroot_shell_modern "$@"
        return 0
    fi
    legacy_chroot_shell "$@"
}

# The modern browse-target protocol base64-encodes directory names, but Qt
# 3.3.7 has no QByteArray::fromBase64 for the GUI side.  The legacy port
# emits the same BROWSE_ENTRY records with the raw name, percent-encoding
# only the four record-breaking bytes (%, TAB, CR, LF); the Qt3 picker
# decodes them inline.  A directory whose name embeds a newline stays
# unlistable on the Qt3 picker (documented deviation).
#
# Round 21b (L4): the listing is factored into legacy_browse_listing_emit —
# the per-step emitter the per-request browse_target_directory verb AND the
# browse-session loop share.  The emit carries the round-6/round-4 guards
# from the modern browse_target_directory_emit: a released-mount detach
# must never list a silently empty folder, and a fstab subvolume whose
# read-only mount FAILED this session must never list as an empty folder
# (the honest per-step error names the mount failure instead).  Returns 0
# and emits the percent-encoded BROWSE_ENTRY records, or returns 1 with the
# honest reason in BROWSE_EMIT_ERROR (never `fail` — the browse SESSION
# catches a per-step failure and keeps serving the loop).
legacy_browse_listing_emit()
{
    local virtual_path="$1" candidate root_real candidate_real entry name encoded
    local failed_mp
    BROWSE_EMIT_ERROR=""
    if [[ -n "${MOUNT_BASE:-}" ]] && ! path_is_mountpoint "$MOUNT_BASE"; then
        BROWSE_EMIT_ERROR="The folder browser's target mount was released (it is no longer attached); close and reopen the folder browser."
        return 1
    fi
    for failed_mp in ${BROWSE_SUBVOL_MOUNT_FAILURES}; do
        [[ -n "$failed_mp" ]] || continue
        if [[ "$virtual_path" == "$failed_mp" || "$virtual_path" == "$failed_mp"/* ]]; then
            BROWSE_EMIT_ERROR="The target's $failed_mp filesystem could not be mounted read-only."
            return 1
        fi
    done
    candidate="$TARGET_ROOT$virtual_path"
    if [[ ! -d "$candidate" || -L "$candidate" ]]; then
        BROWSE_EMIT_ERROR="Repair-system folder does not exist: $virtual_path"
        return 1
    fi
    root_real="$(realpath_existing "$TARGET_ROOT")" \
        || { BROWSE_EMIT_ERROR="Unable to resolve mounted target root."; return 1; }
    candidate_real="$(realpath_existing "$candidate")" \
        || { BROWSE_EMIT_ERROR="Unable to resolve repair-system folder: $virtual_path"; return 1; }
    path_within "$candidate_real" "$root_real" \
        || { BROWSE_EMIT_ERROR="Repair-system folder escapes the selected target through a symlink: $virtual_path"; return 1; }

    while IFS= read -r -d '' entry; do
        name="${entry##*/}"
        # A9-13: % first (so the later escapes are not re-escaped), then TAB,
        # CR and LF in that order.
        encoded="$(printf '%s' "$name" | sed -e 's/%/%25/g' -e 's/\t/%09/g' -e 's/\r/%0D/g' -e 's/\n/%0A/g' | tr -d '\n')"
        printf 'BROWSE_ENTRY\t%s\n' "$encoded"
    done < <(find "$candidate_real" -mindepth 1 -maxdepth 1 -type d ! -type l -print0)
}

# Round 21b (L4, the rig-caught port gap): the modern path_is_mountpoint()
# reads /proc/self/mountinfo, which the Etch 2.6.18 kernel does not have
# (mountinfo landed in 2.6.26) — the browse-session's released-mount guard
# then fired on EVERY Etch browse with the false "target mount was released"
# error while the mount was attached.  The Etch-correct probe parses the
# shared legacy_mountinfo_table (compat.sh), which falls back to /proc/mounts
# on the pre-mountinfo kernel — the same fallback the findmnt shim uses.
# The `function` form marks this as a deliberate override of the ported
# modern definition (the helper_menu_prompt mechanism); the last definition
# wins at runtime.
function path_is_mountpoint {
    local target="$1" found=""
    [[ -n "$target" ]] || return 1
    found="$(legacy_mountinfo_table 2>/dev/null \
        | awk -F '\t' -v p="$target" '$2 == p {print $2}' | head -n1 || true)"
    [[ -n "$found" ]]
}

# The obsolete per-request listing verb.  Kept for the registered contracts
# that still drive the percent-encoded record format directly
# (legacy/tests/test-smoke.sh, the record-format block; the gui-contract's
# overlay pins) — the legacy GUI picker rides the browse-session below.
browse_target_directory()
{
    local virtual_path="$1"
    validate_browse_virtual_path "$virtual_path"
    need find

    # Every browse request gets its own temporary read-only target mount.  No
    # target path is left mounted when this request exits, including on error.
    prepare_target ro
    maybe_mount_target_path "$virtual_path" ro

    legacy_browse_listing_emit "$virtual_path" \
        || fail "${BROWSE_EMIT_ERROR:-Repair-system folder does not exist: $virtual_path}"
}

# Round 21b (L4): the legacy browse-SESSION — the U7 modern
# run_browse_target_session parity over the Qt3 answer-FILE channel.  ONE
# temporary read-only target mount for the WHOLE browse dialog, released
# when the session ends (never a per-click mount + tree walk); the listing
# is incremental per navigation step (a bounded single-folder find over the
# already-mounted tree, sub-second per click).  The ported modern loop reads
# its next path from the session protocol pipe (helper_menu_read_answer),
# which the Qt3 GUI cannot deliver — the legacy channel is the mode-600
# menu-answer file (BOOT_BITCH_LEGACY_MENU_ANSWER_FILE): the GUI writes the
# raw next path (or BROWSE_END) plus a single newline on each navigation
# action, and this loop consumes it through legacy_answer_file_read_record
# with the MENU_ANSWER_WINDOW_SECONDS window and the round-101 cancel-
# surface poll (the helper_menu_prompt pattern).  The `function` form marks
# this as a deliberate override of the ported modern definition (the
# helper_menu_prompt mechanism); the last definition wins at runtime.  The
# read-only contract is untouched: nothing is ever written while browsing,
# and the mount is released by the shared EXIT cleanup with a plain
# non-lazy umount when the loop returns.
function run_browse_target_session {
    local virtual_path="$1" answer="" deadline=0 now=0
    validate_browse_virtual_path "$virtual_path"
    need find
    # A browse session is channel-driven: without the GUI's menu-answer
    # file there is nobody to answer the navigation steps.
    [[ -n "${BOOT_BITCH_LEGACY_MENU_ANSWER_FILE:-}" ]] \
        || fail "The folder browser needs the interactive session channel."

    prepare_target ro
    maybe_mount_target_path "$virtual_path" ro

    while :; do
        # The incremental listing for the current path; a folder that
        # disappeared mid-session (or a failed subvolume mount) reports the
        # honest per-step error and the loop keeps serving (never kills the
        # session).
        if ! legacy_browse_listing_emit "$virtual_path"; then
            printf 'BROWSE_ERROR\t%s\t%s\n' "$virtual_path" "${BROWSE_EMIT_ERROR:-unknown}"
        fi
        printf 'BROWSE_READY\t%s\n' "$virtual_path"
        answer=""
        deadline=$(( $(shell_now_epoch) + MENU_ANSWER_WINDOW_SECONDS ))
        while :; do
            if legacy_answer_file_read_record; then
                answer="$LEGACY_ANSWER_RAW"
                break
            fi
            # Round 101 (abort parity): the GUI's cancel surface stops a
            # browse session exactly like a menu wait.
            if legacy_cancel_requested; then
                return 0
            fi
            now="$(shell_now_epoch)"
            (( now >= deadline )) && break
            # The browse navigation wants sub-second per-click latency, so
            # the poll tick is 0.2 s; the pacing runs as a BACKGROUND job
            # reaped by `wait` (the round-46 pattern — a foreground sleep
            # killed by the tree-TERM leaks the bash 3.1 "Terminated" notify
            # into the merged transcript).
            sleep 0.2 & wait $! || true
        done
        [[ -n "$answer" ]] || return 0
        [[ "$answer" == "BROWSE_END" ]] && return 0
        validate_browse_virtual_path "$answer" || return 1
        virtual_path="$answer"
    done
}

# Etch's apt(8) predates the apt command frontend (Debian 4.0 ships apt 0.6
# plus apt-get): `apt update` fails with a usage error.  Rewrite the reviewed
# command's intent conservatively to the apt-get equivalent when the first
# word is exactly `apt` and the second is a known subcommand; `full-upgrade`
# maps to Etch's `dist-upgrade`.  Anything else (a bare `apt`, an unknown
# subcommand, quoting games) runs unchanged through the same guards.
legacy_apt_intent_translate()
{
    local command="${1:-}" first="" rest="" sub="" rest_args=""
    case "$command" in
        *\ *) first="${command%% *}"; rest="${command#* }" ;;
        *) first="$command"; rest="" ;;
    esac
    [[ "$first" == "apt" && -n "$rest" ]] || { printf '%s\n' "$command"; return 0; }
    sub="${rest%% *}"
    case "$sub" in
        update|upgrade|full-upgrade|dist-upgrade|install|remove|purge|autoremove|clean|autoclean) ;;
        *) { printf '%s\n' "$command"; return 0; } ;;
    esac
    rest_args="${rest#* }"
    [[ "$sub" == "full-upgrade" ]] && sub="dist-upgrade"
    if [[ -n "$rest_args" && "$rest_args" != "$rest" ]]; then
        printf 'apt-get %s %s\n' "$sub" "$rest_args"
    else
        printf 'apt-get %s\n' "$sub"
    fi
}

# The offline chroot shell through the guarded plain chroot.  Mirrors the
# modern flow (prepare_target rw, clean environment, stdin /dev/null,
# interactive-prompt transcript scan) minus the timeout wrapper: Etch's
# timeout has no --foreground/--kill-after, so the bounded-kill containment is
# not expressible and the command runs to completion (documented deviation;
# stdin stays /dev/null so a prompt aborts instead of blocking).
legacy_chroot_shell()
{
    local command="${1:-}" rc=0 transcript run_command retry_command="" retried=0
    local run_pid=0 watcher_pid=0 interactive_run=0
    [[ $# -eq 1 ]] || fail "shell requires exactly one command string."
    [[ -n "$command" ]] || fail "shell command cannot be empty."
    need chroot
    prepare_target rw
    log "BEGIN: Chroot shell command (guarded plain chroot)" | tee -a "$SESSION_LOG"
    log "Command: $command" | tee -a "$SESSION_LOG"
    transcript="$SESSION_DIR/chroot-shell-output"
    : > "$transcript"
    run_command="$(legacy_apt_intent_translate "$command")"
    if [[ "$run_command" != "$command" ]]; then
        log "apt intent translated: $run_command" | tee -a "$SESSION_LOG"
    fi
    # Round 38 (Etch #6): publish the reviewed-shell change-verdict context
    # exactly like the modern run_chroot_shell_modern - the ctime marker must
    # exist BEFORE the command runs so filesystem_change_scan attributes only
    # the command's own writes, and the published context lets
    # abort_mutating_request emit the verdict a cancel cuts short.
    touch "$SESSION_DIR/shell-change-marker"
    SHELL_CHANGE_ROOT_PREFIX="$TARGET_ROOT"
    SHELL_CHANGE_MARKER="$SESSION_DIR/shell-change-marker"
    SHELL_COMMAND_TEXT="$run_command"
    SHELL_CHANGE_TRANSCRIPT="$transcript"
    # A12-14: when the interactive channel is ready (session protocol + the
    # GUI's menu-answer file), run the command through the generic interactive
    # pump so an interactive question reaches the popup instead of aborting on
    # stdin /dev/null; the backgrounded non-interactive pipeline below stays
    # the fallback for scripted/unattended runs.
    shell_interactive_ready && interactive_run=1
    while :; do
        set +e
        if (( interactive_run == 1 )); then
            # Drop the non-interactive frontend switches so debconf/dpkg
            # questions reach the popup; TERM=dumb keeps apt from emitting
            # color/control sequences.
            shell_run_interactive "$transcript" "$CHROOT_SHELL_TIMEOUT_SECONDS" \
                "$(shell_command_string chroot "$TARGET_ROOT" /usr/bin/env \
                    HOME=/root \
                    TERM=dumb \
                    PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
                    /bin/sh -c "$run_command")"
            rc=$?
        else
            # A10-05: the pipeline runs in a background subshell whose exit
            # status is the command's own (PIPESTATUS captured inside the
            # subshell), and the cancel watcher ticks alongside it: a cancel
            # token (or a helper that died) terminates the pipeline with the
            # bounded TERM -> KILL escalation.
            ( set +e
              chroot "$TARGET_ROOT" /usr/bin/env \
                  HOME=/root \
                  PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
                  DEBIAN_FRONTEND=noninteractive \
                  APT_LISTCHANGES_FRONTEND=none \
                  /bin/sh -c "$run_command" < /dev/null 2>&1 | tee -a "$SESSION_LOG" "$transcript"
              rc=${PIPESTATUS[0]}
              exit "$rc" ) &
            run_pid=$!
            legacy_cancel_watcher "$run_pid" &
            watcher_pid=$!
            rc=0
            wait "$run_pid" 2>/dev/null || rc=$?
            kill "$watcher_pid" 2>/dev/null || true
            wait "$watcher_pid" 2>/dev/null || true
        fi
        set -e
        if (( rc == 0 || retried == 1 )); then
            break
        fi
        retry_command="$(apt_shell_full_upgrade_command "$run_command" || true)"
        if [[ -z "$retry_command" ]] || ! apt_shell_upgrade_policy_refused "$transcript"; then
            break
        fi
        log "apt upgrade is disabled by this distribution; running 'apt full-upgrade' instead" | tee -a "$SESSION_LOG"
        log "Command: $retry_command" | tee -a "$SESSION_LOG"
        run_command="$retry_command"
        SHELL_COMMAND_TEXT="$run_command"
        retried=1
    done
    log "Chroot shell exit code: $rc" | tee -a "$SESSION_LOG"
    # Round 38 (Etch #6): emit the shell change verdict on EVERY completion
    # (success, failure, cancel, timeout).  The legacy GUI's round-30 mapped
    # invalidation consumes the class/status lines: a shell transcript without
    # them falls back to the conservative complete set, which wiped the whole
    # cached model - including the `Legacy feature shell:` probe - and left
    # the command input and Run button disabled after the first run (the
    # round-38 regression).  The abort-verdict context is cleared first (the
    # completed path reports its own verdict below), exactly like the modern
    # run_chroot_shell_modern tail.
    SHELL_CHANGE_ROOT_PREFIX=""
    SHELL_CHANGE_MARKER=""
    SHELL_COMMAND_TEXT=""
    SHELL_CHANGE_TRANSCRIPT=""
    filesystem_change_verdict "$TARGET_ROOT" shell "$run_command" "$transcript"
    if (( rc == 125 )); then
        log "ERROR: Chroot shell command was cancelled at an interactive prompt." >&2
        exit 125
    fi
    if (( rc == 124 || rc == 137 )); then
        printf '%s\n' "Boot Bitch: the command was aborted after ${CHROOT_SHELL_TIMEOUT_SECONDS} seconds. If it was waiting for input, re-run it with the non-interactive flag (for example 'apt-get -y upgrade')." | tee -a "$SESSION_LOG"
        log "ERROR: Chroot shell command timed out after ${CHROOT_SHELL_TIMEOUT_SECONDS} seconds." >&2
        exit 124
    fi
    if (( rc != 0 )) && (( interactive_run == 0 )) && grep -Eq "$CHROOT_SHELL_PROMPT_REGEX" "$transcript" 2>/dev/null; then
        printf '%s\n' "Boot Bitch: the command asked an interactive question, which the Chroot Shell cannot answer (stdin is /dev/null). Re-run it with the non-interactive flag, for example 'apt-get -y upgrade'." | tee -a "$SESSION_LOG"
    fi
    (( rc == 0 )) || fail "Chroot shell command failed (exit code $rc)."
}

run_host_shell()
{
    legacy_require_feature host-shell
    if (( HOST_COMMAND_GUARD == 1 )); then
        # EFI host: keep the fail-closed modern isolated path.
        run_host_shell_modern "$@"
        return 0
    fi
    legacy_host_shell "$@"
}

# One reviewed command on the live running host through the legacy path: the
# same prepare_running_host identity/boot-mount checks and the reviewed
# command-string guard as the modern host shell, executed directly (no
# firmware namespace exists on this BIOS-only host, so prepare_host_command_guard
# skipped the guard; no chroot).  B6/A9-03: the exec runs under
# `timeout --foreground --kill-after=10 300` - the compat.sh timeout shim
# (the duration must come AFTER the options: the watchdog stops its option
# parse at the first non-option token, so a leading duration leaves
# --kill-after as the command and `setsid` execvp's it - "execvp: No such
# file or directory"; Bug #5 re-fix).  The shim
# prefers a real coreutils timeout that supports --foreground and falls back
# to the pure-bash watchdog on Etch (whose timeout binary predates
# --foreground/--kill-after).  The watchdog now spawns the command under
# setsid (when available) and group-kills the whole tree, with a /proc
# descendant-sweep fallback for hosts without setsid.  Etch deviation
# (documented): only the setsid-less fallback can still miss a grandchild, so
# grandchildren of a killed shell may outlive the bound there.  EFI hosts keep
# the modern isolation+refusal path
# (run_host_shell_modern): no firmware variables exist to isolate on this
# BIOS-only host, so the legacy path is used here.
legacy_host_shell()
{
    local raw_disk="${1:-}" raw_root="${2:-}" command="${3:-}"
    (($# == 3)) || fail "host-shell requires a host disk, root component and command string."
    [[ -n "$raw_disk" && -n "$raw_root" ]] || fail "host-shell requires a host disk and root component."
    [[ -n "$command" ]] || fail "host-shell command cannot be empty."

    CURRENT_STAGE="host shell"
    RUNNING_HOST_MODE=1
    prepare_running_host "$raw_disk" "$raw_root" no
    DIAGNOSTIC_SCOPE="Running Host"
    prepare_host_command_guard

    log "BEGIN: Running-host shell command (legacy direct path)" | tee -a "$SESSION_LOG"
    log "Command: $command" | tee -a "$SESSION_LOG"
    local transcript="$SESSION_DIR/host-shell-output" rc=0
    local run_command="$command" retry_command="" retried=0 run_pid=0 watcher_pid=0 interactive_run=0
    : > "$transcript"
    run_command="$(legacy_apt_intent_translate "$command")"
    if [[ "$run_command" != "$command" ]]; then
        log "apt intent translated: $run_command" | tee -a "$SESSION_LOG"
    fi
    # Round 38 (Etch #6): publish the reviewed-shell change-verdict context
    # exactly like the modern run_host_shell (the running-host shell scans the
    # live / with an empty prefix).  The ctime marker must exist BEFORE the
    # command runs and the published context lets abort_mutating_request emit
    # the verdict a cancel cuts short.
    touch "$SESSION_DIR/shell-change-marker"
    SHELL_CHANGE_ROOT_PREFIX=""
    SHELL_CHANGE_MARKER="$SESSION_DIR/shell-change-marker"
    SHELL_COMMAND_TEXT="$run_command"
    SHELL_CHANGE_TRANSCRIPT="$transcript"
    # A12-14: when the interactive channel is ready (session protocol + the
    # GUI's menu-answer file), run the command through the generic interactive
    # pump so an interactive question reaches the popup instead of aborting on
    # stdin /dev/null; the timeout-wrapped pipeline below stays the fallback
    # for scripted/unattended runs.
    shell_interactive_ready && interactive_run=1
    while :; do
        set +e
        if (( interactive_run == 1 )); then
            # Drop the non-interactive frontend switch so debconf/dpkg
            # questions reach the popup; TERM=dumb keeps apt from emitting
            # color/control sequences.
            shell_run_interactive "$transcript" 300 \
                "$(shell_command_string /usr/bin/env \
                    HOME=/root \
                    TERM=dumb \
                    PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
                    /bin/bash -lc "$run_command")"
            rc=$?
        else
            # A10-05: same backgrounded-pipeline + cancel-watcher shape as the
            # chroot shell; the subshell exit status is the command's own.
            ( set +e
              timeout --foreground --kill-after=10 300 /usr/bin/env \
                  HOME=/root \
                  PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
                  DEBIAN_FRONTEND=noninteractive \
                  /bin/bash -lc "$run_command" 2>&1 | tee -a "$SESSION_LOG" "$transcript"
              rc=${PIPESTATUS[0]}
              exit "$rc" ) &
            run_pid=$!
            legacy_cancel_watcher "$run_pid" &
            watcher_pid=$!
            rc=0
            wait "$run_pid" 2>/dev/null || rc=$?
            kill "$watcher_pid" 2>/dev/null || true
            wait "$watcher_pid" 2>/dev/null || true
        fi
        set -e
        if (( rc == 0 || retried == 1 )); then
            break
        fi
        retry_command="$(apt_shell_full_upgrade_command "$run_command" || true)"
        if [[ -z "$retry_command" ]] || ! apt_shell_upgrade_policy_refused "$transcript"; then
            break
        fi
        log "apt upgrade is disabled by this distribution; running 'apt full-upgrade' instead" | tee -a "$SESSION_LOG"
        log "Command: $retry_command" | tee -a "$SESSION_LOG"
        run_command="$retry_command"
        SHELL_COMMAND_TEXT="$run_command"
        retried=1
    done
    log "Running-host shell exit code: $rc" | tee -a "$SESSION_LOG"
    # Round 38 (Etch #6): emit the shell change verdict on EVERY completion
    # (success, failure, cancel) so the legacy GUI's round-30 mapped
    # invalidation stays scoped to the command class and never takes the
    # complete-set fallback that disabled the command input after the first
    # run.  The abort-verdict context is cleared first (the completed path
    # reports its own verdict below), exactly like the modern run_host_shell
    # tail.
    SHELL_CHANGE_ROOT_PREFIX=""
    SHELL_CHANGE_MARKER=""
    SHELL_COMMAND_TEXT=""
    SHELL_CHANGE_TRANSCRIPT=""
    filesystem_change_verdict "" shell "$run_command" "$transcript"
    if (( rc == 125 )); then
        log "ERROR: Running-host shell command was cancelled at an interactive prompt." >&2
        exit 125
    fi
    if (( rc != 0 )); then
        log "FAIL: Running-host shell command (exit code $rc)" | tee -a "$SESSION_LOG"
        exit "$rc"
    fi
    log "PASS: Running-host shell command" | tee -a "$SESSION_LOG"
}

run_snapshots()
{
    legacy_require_feature snapshots
    run_snapshots_modern "$@"
}

run_host_snapshots()
{
    legacy_require_feature host-maintenance
    legacy_require_feature snapshots
    run_host_snapshots_modern "$@"
}

run_host_default()
{
    # host-default is inherently a host-scope action (the GUI only offers it
    # under Host Maintenance); the dispatch does not set the flag, so do it
    # here exactly like run_host_repair does.
    RUNNING_HOST_MODE=1
    legacy_require_feature host-maintenance
    legacy_require_feature host-default
    if legacy_grub_legacy_target; then
        legacy_host_default_repair "$@"
        return 0
    fi
    run_host_default_modern "$@"
}

# Legacy Make Default for a GRUB-legacy BIOS host: verify /boot/grub/menu.lst,
# locate the canonical bootable Linux entry (the first title whose kernel line
# boots /boot/vmlinuz-<ver> with a matching initrd line) and set the
# `default <N>` directive with a backup and rollback.  Never writes a boot
# sector and never touches firmware (there is none on this BIOS host).
host_default_unavailable_reason()
{
    if (( RUNNING_HOST_MODE != 1 )); then
        printf 'host default selection requires the running-host scope'
        return 1
    fi
    if legacy_grub_legacy_target; then
        return 0
    fi
    host_default_unavailable_reason_modern
}

# The zero-based menu.lst entry index of the canonical bootable Linux entry.
legacy_menu_lst_canonical_entry()
{
    local menu="$TARGET_ROOT/boot/grub/menu.lst" line="" idx=-1 kernel=""
    while IFS= read -r line; do
        line="${line#"${line%%[![:space:]]*}"}"
        case "$line" in
            title*)
                idx=$((idx + 1))
                kernel=""
                ;;
            kernel*)
                [[ -n "$kernel" ]] || kernel="$line"
                ;;
            initrd*)
                # Accept both /boot/vmlinuz-<ver> and /vmlinuz-<ver> kernel
                # paths (the GRUB root is often /boot itself), matching the
                # initrd line the same way.
                if [[ "$kernel" == *"vmlinuz-"* && "$kernel" != *"single"* ]] \
                    && [[ "$line" == *"initrd.img-"* ]]; then
                    printf '%s\n' "$idx"
                    return 0
                fi
                ;;
        esac
    done < "$menu"
    return 1
}

legacy_host_default_repair()
{
    local raw_disk="${1:-}" raw_root="${2:-}" menu="" before="" after="" entry="" default_line=""
    (($# == 2)) || fail "host-default requires a host disk and root component."
    [[ -n "$raw_disk" && -n "$raw_root" ]] || fail "host-default requires a host disk and root component."
    CURRENT_STAGE="host default"
    RUNNING_HOST_MODE=1
    prepare_running_host "$raw_disk" "$raw_root" no
    DIAGNOSTIC_SCOPE="Running Host"
    profile_target_backends
    legacy_grub_legacy_target \
        || fail "Make Default on this frontend requires the GRUB-legacy BIOS layout (menu.lst + update-grub)."

    menu="$TARGET_ROOT/boot/grub/menu.lst"
    [[ -s "$menu" ]] || fail "GRUB legacy /boot/grub/menu.lst is missing or empty."
    entry="$(legacy_menu_lst_canonical_entry)" \
        || fail "No canonical bootable Linux entry was found in /boot/grub/menu.lst."
    printf 'Host default probe: legacy menu.lst canonical entry index %s\n' "$entry" | tee -a "$SESSION_LOG"

    before="$(repair_file_fingerprint "$menu")"
    cp -a -- "$menu" "$SESSION_DIR/menu.lst.before-host-default" \
        || fail "Unable to back up /boot/grub/menu.lst before Make Default."
    log "SIMULATE/PREFLIGHT: Make Default backed up $menu to $SESSION_DIR/menu.lst.before-host-default." | tee -a "$SESSION_LOG"

    default_line="$(grep -n '^[[:space:]]*default[[:space:]]' "$menu" | head -n1 || true)"
    if [[ -z "$default_line" ]]; then
        printf '\ndefault %s\n' "$entry" >> "$menu" \
            || { cp -a -- "$SESSION_DIR/menu.lst.before-host-default" "$menu"; fail "Unable to write the default directive; the backup was restored."; }
    else
        # legacy_sed_ext runs sed -E (ERE): use plain (...) groups, and
        # rebuild the directive instead of \1<digits> (sed would read \10 as
        # back-reference 10).
        legacy_sed_ext -i "s|^([[:space:]]*)default[[:space:]].*$|\\1default $entry|" "$menu" \
            || { cp -a -- "$SESSION_DIR/menu.lst.before-host-default" "$menu"; fail "Unable to update the default directive; the backup was restored."; }
    fi

    # Post-write verification: the default directive must name the canonical
    # entry (the directive is zero-based) and the menu must still cover it.
    grep -qE "^[[:space:]]*default[[:space:]]+$entry([[:space:]]|$)" "$menu" \
        || { cp -a -- "$SESSION_DIR/menu.lst.before-host-default" "$menu"; fail "The default directive verification failed; the backup was restored."; }
    [[ "$(grep -c '^[[:space:]]*title' "$menu")" -gt "$entry" ]] \
        || { cp -a -- "$SESSION_DIR/menu.lst.before-host-default" "$menu"; fail "The menu no longer covers the canonical entry; the backup was restored."; }

    after="$(repair_file_fingerprint "$menu")"
    if [[ "$before" == "$after" ]]; then
        repair_change_status host-default "unchanged|the default entry was already the canonical installed kernel entry"
    else
        repair_change_status host-default changed
    fi
    log "PASS: Make Default set the GRUB-legacy default to the canonical installed kernel entry." | tee -a "$SESSION_LOG"
}

run_host_repair()
{
    local i=0 stage="" need_maintenance=0
    local -a args=("$@")
    # A10-05: the cancel surface is checked before the host repair starts (the
    # individual stage entry wrappers re-check it between stages).
    legacy_cancel_stage_check
    # Package stages write only through the target package manager.  On a
    # BIOS-only legacy host there are no firmware variables to isolate, so
    # they do not need the unshare-based host command guard; every other host
    # stage keeps the host-maintenance gate.
    for ((i = 2; i < ${#args[@]}; i++)); do
        stage="${args[$i]}"
        case "$stage" in
            dpkg-configure|fix-broken|apt-update|apt-upgrade|--post-efi) ;;
            *) need_maintenance=1; break ;;
        esac
    done
    if (( need_maintenance == 1 )); then
        legacy_require_feature host-maintenance
    fi
    run_host_repair_modern "${args[@]:-}"
}

run_host_reboot()
{
    legacy_require_feature host-maintenance
    run_host_reboot_modern "$@"
}

# Read-only running-host commands mount nothing and only probe the live
# system, so they work on Etch without unshare.  The host-maintenance gate
# stays on every write action (repair, shell, default, snapshots, reboot).
run_host_diagnostic()
{
    run_host_diagnostic_modern "$@"
}

validate_running_host()
{
    validate_running_host_modern "$@"
}

fs_inspect()
{
    fs_inspect_modern "$@"
}

fs_repair()
{
    if (( RUNNING_HOST_MODE == 1 )); then
        legacy_require_feature host-maintenance
    fi
    fs_repair_modern "$@"
}

# ---------------------------------------------------------------------------
# Mount special: rbind without mount-namespace propagation on Etch
# ---------------------------------------------------------------------------

mount_special()
{
    local kind="$1" source="$2" destination="$3" root_real="" parent_real=""
    case "$kind" in
        rbind|rbind-ro)
            root_real="$(realpath_existing "$TARGET_ROOT" 2>/dev/null)" \
                || fail "Unable to resolve target root before mounting $kind."
            [[ "$destination" == "$TARGET_ROOT/"* && ! -L "$destination" ]] \
                || fail "Refusing to mount $kind through an unsafe target path: $destination"
            parent_real="$(realpath_existing "$(dirname -- "$destination")" 2>/dev/null)" \
                || fail "Unable to resolve target mount parent: $destination"
            path_within "$parent_real" "$root_real" \
                || fail "Target mount parent escapes the selected root: $destination"
            mkdir -p -- "$destination"
            [[ ! -L "$destination" ]] || fail "Refusing to mount $kind through a target symlink: $destination"
            legacy_mount_special "$kind" "$source" "$destination" \
                || fail "Unable to mount $kind at $destination."
            MOUNTS+=("$destination")
            ;;
        *)
            mount_special_modern "$@"
            ;;
    esac
}

# ---------------------------------------------------------------------------
# Private /dev population (bounded, Etch 2.6.18)
# ---------------------------------------------------------------------------

# Cycle 15: the shared populate_writable_dev_filtered (renamed to
# populate_writable_dev_filtered_modern) walks the WHOLE static /dev tree with
# `find "$source" -mindepth 1` and stats/classifies every entry, then runs the
# top-disk lsblk walk for every block device it meets.  On the 2.6.18 kernel
# /dev is a static node tree (no devtmpfs) with thousands of entries (including
# the /dev/.static MAKEDEV mirror), which made the private-/dev population take
# 10-20 minutes during a Full Repair (reproduced on the Etch rig: the grub
# stage sat in `find /dev`).  This legacy override makes the population
# BOUNDED: the real block devices are enumerated from the sysfs block tree (a
# handful of nodes — Etch /sys/block/<disk>[/<partition>], modern
# /sys/class/block/*), only the selected target disk's block nodes/mappers are
# copied, the essential character nodes and the device-mapper control node are
# created directly, and only the disk/by-* and mapper/* alias directories are
# scanned for link recreation.  Nothing else in the static /dev tree is ever
# enumerated.  The private-/dev isolation semantics are unchanged: every write
# stays on the private tmpfs and no device outside the selected target disk is
# exposed.
populate_writable_dev_filtered()
{
    local destination="$1" source="${2:-/dev}"
    local kname entry rel link_text resolved target_kname top allowed
    local copied_nodes=0 name type mode major minor
    local -a allowed_tops=() entry_tops=() dev_knames=()
    local -a allowed_nodes=() allowed_nodes_keys=()
    local -a essential_nodes=(
        'null c 1 3 666'
        'zero c 1 5 666'
        'full c 1 7 666'
        'random c 1 8 666'
        'urandom c 1 9 666'
        'tty c 5 0 666'
        'console c 5 1 600'
    )

    mkdir -p -- "$destination"

    # Every block-device/mapper copy must resolve through the same top-disk
    # walk the write-safety gates use to the selected target disk.
    if [[ -n "$TARGET_DISK" ]]; then
        legacy_readarray -t allowed_tops <<<"$(top_disks_for "$TARGET_DISK" 2>/dev/null | sort -u || true)"
    fi
    if ((${#allowed_tops[@]} == 0)); then
        log "WARNING: private /dev filter: the selected target disk identity is unavailable; no block device or mapper will be exposed to the target chroot." | tee -a "$SESSION_LOG"
    fi

    # BOUNDED block enumeration: read the real block devices from the sysfs
    # block tree, never a recursive find over the static /dev tree.
    legacy_readarray -t dev_knames <<<"$(legacy_sys_block_all_dirs | awk -F/ '{print $NF}' | sort -u)"
    for kname in "${dev_knames[@]:-}"; do
        [[ -n "$kname" ]] || continue
        entry="/dev/$kname"
        [[ -b "$entry" ]] || continue
        allowed=""
        legacy_readarray -t entry_tops <<<"$(top_disks_for "$entry" 2>/dev/null | sort -u || true)"
        for top in "${entry_tops[@]:-}"; do
            for allowed_top in "${allowed_tops[@]:-}"; do
                if [[ "$top" == "$allowed_top" ]]; then
                    allowed=yes
                    break 2
                fi
            done
        done
        [[ "$allowed" == yes ]] || continue
        # Copy the REAL node (resolving Etch's /dev/.static alias) so the
        # private /dev holds a genuine node at the canonical kname path.
        resolved="$(readlink -f -- "$entry" 2>/dev/null || true)"
        [[ -n "$resolved" && -b "$resolved" ]] || continue
        cp -a -- "$resolved" "$destination/$kname" 2>/dev/null || true
        legacy_assoc_set allowed_nodes "$kname" 1
        copied_nodes=$((copied_nodes + 1))
    done

    # BOUNDED /dev/mapper enumeration: on Etch the mapper names are REAL block
    # nodes (e.g. /dev/mapper/debian-root at 254:N), not the ../dm-N symlinks a
    # modern udev creates, and grub-probe canonicalizes the chroot-visible root
    # mount source through them.  Copy each on-target mapper node directly
    # (control is the character device, handled later).
    shopt -s nullglob
    for entry in "$source"/mapper/*; do
        [[ -b "$entry" ]] || continue
        name="$(basename -- "$entry")"
        [[ "$name" == control ]] && continue
        allowed=""
        legacy_readarray -t entry_tops <<<"$(top_disks_for "$entry" 2>/dev/null | sort -u || true)"
        for top in "${entry_tops[@]:-}"; do
            for allowed_top in "${allowed_tops[@]:-}"; do
                if [[ "$top" == "$allowed_top" ]]; then
                    allowed=yes
                    break 2
                fi
            done
        done
        [[ "$allowed" == yes ]] || continue
        cp -a -- "$entry" "$destination/mapper/$name" 2>/dev/null || true
        copied_nodes=$((copied_nodes + 1))
    done

    # BOUNDED /dev/disk/by-* alias links: recreate only the symlinks that point
    # at a block device actually copied for the selected target.  The original
    # (relative) link text is kept so the link resolves INSIDE the private /dev
    # against the copied node, never against the recovery host's /dev.
    for entry in "$source"/disk/by-*/*; do
        [[ -L "$entry" ]] || continue
        resolved="$(readlink -f -- "$entry" 2>/dev/null || true)"
        [[ -n "$resolved" ]] || continue
        target_kname="$(basename -- "$resolved")"
        legacy_assoc_has allowed_nodes "$target_kname" || continue
        rel="${entry#"$source"/}"
        link_text="$(readlink -- "$entry" 2>/dev/null || true)"
        [[ -n "$link_text" ]] || continue
        mkdir -p -- "$(dirname -- "$destination/$rel")"
        ln -s -- "$link_text" "$destination/$rel" 2>/dev/null || true
    done
    shopt -u nullglob

    # Essential character nodes, the device-mapper control node, the proc
    # descriptor links and the mountpoint directories: all bounded and created
    # directly, never read from a walked /dev tree.
    for entry in "${essential_nodes[@]:-}"; do
        name="${entry%% *}"
        [[ -e "$destination/$name" ]] && continue
        read -r name type major minor mode <<<"$entry"
        mknod -m "$mode" "$destination/$name" "$type" "$major" "$minor" 2>/dev/null || true
    done
    # Device-mapper control node (char; 10:236 on modern kernels, 10:63 on
    # Etch's 2.6.18): copied verbatim so dmsetup/cryptsetup can talk to the
    # kernel's device-mapper if a target stage needs to.
    if [[ -c "$source/mapper/control" && ! -e "$destination/mapper/control" ]]; then
        mkdir -p -- "$destination/mapper"
        cp -a -- "$source/mapper/control" "$destination/mapper/control" 2>/dev/null || true
    fi
    for name in fd stdin stdout stderr; do
        [[ -e "$destination/$name" || -L "$destination/$name" ]] && continue
        case "$name" in
            fd) ln -s /proc/self/fd "$destination/fd" 2>/dev/null || true ;;
            stdin) ln -s /proc/self/fd/0 "$destination/stdin" 2>/dev/null || true ;;
            stdout) ln -s /proc/self/fd/1 "$destination/stdout" 2>/dev/null || true ;;
            stderr) ln -s /proc/self/fd/2 "$destination/stderr" 2>/dev/null || true ;;
        esac
    done
    mkdir -p -- "$destination/pts" "$destination/shm"
    chmod 0755 -- "$destination/pts" 2>/dev/null || true
    chmod 1777 -- "$destination/shm" 2>/dev/null || true
    for name in mqueue hugepages; do
        [[ -d "$source/$name" ]] || continue
        mkdir -p -- "$destination/$name"
        chmod --reference="$source/$name" "$destination/$name" 2>/dev/null || true
    done
    log "Private /dev filter: $copied_nodes block devices/mappers copied for the selected target disk (bounded sysfs enumeration; the static /dev tree was not walked)." | tee -a "$SESSION_LOG"
}


# ---------------------------------------------------------------------------
# Interactive repair menu answer channel (file-based, Qt3 GUI).
# ---------------------------------------------------------------------------
# The modern helper_menu_prompt reads the menu ANSWER from the session protocol
# pipe (stdin).  Qt 3.3.7's QProcess cannot deliver stdin (the unlock --key-file
# override exists for the same reason), so the legacy override emits ONE
# PROMPT<TAB><id><TAB><base64> control line and reads the RAW answer text (no
# ANSWER<TAB><id><TAB><base64> framing, no PUMP token) from a mode-600 file the
# GUI writes, whose path arrives in BOOT_BITCH_LEGACY_MENU_ANSWER_FILE.  The
# MENU_ANSWER_WINDOW_SECONDS window and the fail-closed empty answer stay
# unchanged: an empty input (cancel) is a lone newline and fails closed.
#
# The override uses the `function name {` form rather than `name() {` so the
# port's duplicate-function gate (verify_function_definitions) does not treat
# this deliberate redefinition as an accidental one (the rename-list mechanism
# the other overrides use is not available for helper_menu_prompt); the last
# definition still wins at runtime.  The menu text is only ever displayed,
# never interpreted or executed.
#
# The modern helper's 600 s menu-answer window (MENU_ANSWER_WINDOW_SECONDS=600)
# is too long for the maintainer's testing loop: a wedged prompt holds the
# session for ten minutes.  The legacy build shortens the default to 120 s and
# honors BOOT_BITCH_LEGACY_MENU_ANSWER_WINDOW_SECONDS so a test can drive it
# lower without editing the helper.  The window semantics are unchanged: read
# exactly one raw answer line, fail closed on an empty or absent answer.
MENU_ANSWER_WINDOW_SECONDS="${BOOT_BITCH_LEGACY_MENU_ANSWER_WINDOW_SECONDS:-120}"

# Read one complete RAW answer line from the GUI's menu-answer file.  Returns 0
# (with the raw answer in LEGACY_ANSWER_RAW) when a complete newline-terminated
# line was read; returns 1 when no complete record is available yet (no file, an
# empty file, or a still-in-progress write).  A complete record is a non-empty
# file whose last byte is LF -- the GUI writes the raw answer plus a single
# newline in one go, so command substitution strips the LF and `tail -c 1`
# reports an EMPTY string for a complete record (any non-LF last byte survives
# the substitution).  The file is truncated after each read so the next prompt
# starts from an empty file.  An empty raw line (a lone newline = cancel) is
# still returned as a complete record and fails closed in the caller.
legacy_answer_file_read_record()
{
    local answer_file="${BOOT_BITCH_LEGACY_MENU_ANSWER_FILE:-}" last="" line=""
    LEGACY_ANSWER_RAW=""
    [[ -n "$answer_file" && -f "$answer_file" ]] || return 1
    last="$(tail -c 1 "$answer_file" 2>/dev/null || true)"
    if [[ -s "$answer_file" && -z "$last" ]]; then
        IFS= read -r line < "$answer_file" || line=""
        : > "$answer_file" 2>/dev/null || true
        LEGACY_ANSWER_RAW="$line"
        return 0
    fi
    return 1
}

function helper_menu_prompt {
    local prompt_text="$1"
    local encoded="" answer_file="" deadline=0 now=0
    HELPER_MENU_ANSWER=""
    legacy_b64_available || return 1
    command -v tr >/dev/null 2>&1 || return 1
    encoded="$(printf '%s' "$prompt_text" | legacy_b64e | tr -d '\n')"
    printf 'PROMPT\t%s\t%s\n' "${BOOT_BITCH_LEGACY_SESSION_REQUEST:-0}" "$encoded"

    # Read the RAW answer from the GUI's answer file instead of the protocol
    # pipe.  The GUI writes the raw answer text plus a single newline on Send
    # (an empty input is the cancel signal = a lone newline); the poll waits up
    # to MENU_ANSWER_WINDOW_SECONDS and truncates the file after each read so
    # the two-level kernel menu's next prompt starts from an empty file.  The
    # record reader is shared with the shell pump
    # (legacy_answer_file_read_record below).
    answer_file="${BOOT_BITCH_LEGACY_MENU_ANSWER_FILE:-}"
    if [[ -n "$answer_file" ]]; then
        deadline=$(( $(shell_now_epoch) + MENU_ANSWER_WINDOW_SECONDS ))
        while :; do
            if legacy_answer_file_read_record; then
                HELPER_MENU_ANSWER="$LEGACY_ANSWER_RAW"
                break
            fi
            # Round 101 (abort parity for the interactive GPU/kernels menus):
            # the popup Cancel touches the cancel surface, but the stage-
            # boundary checks cannot see it while this poll owns the request
            # — without this check the run ignores the stop, the menu expires
            # into a "finished" no-op and any answer typed after the cancel
            # still proceeds with a mutation the user wanted stopped.  The
            # modern CANCEL record wakes the same wait through the broker
            # pipe; the file-based channel needs the explicit poll.
            if legacy_cancel_requested; then
                abort_mutating_request
            fi
            now="$(shell_now_epoch)"
            (( now >= deadline )) && break
            sleep 1
        done
    fi
    [[ -n "$HELPER_MENU_ANSWER" ]]
}


# ---------------------------------------------------------------------------
# Interactive shell answer channel (file-based, Qt3 GUI).
# ---------------------------------------------------------------------------
# The modern shell_run_interactive reads the shell ANSWER record from the
# session-protocol pipe (stdin).  Qt 3.3.7's QProcess cannot deliver stdin (the
# unlock --key-file and menu-answer overrides exist for the same reason), so the
# legacy override consumes the RAW answer from the GUI's mode-600 menu-answer
# file (BOOT_BITCH_LEGACY_MENU_ANSWER_FILE) instead -- the same
# legacy_answer_file_read_record helper the menu override uses.  There is no
# PUMP registration and no ANSWER<TAB><id><TAB><base64> framing: the pump emits
# ONE PROMPT<TAB><id><TAB><base64> control line per detected question and the
# GUI writes the raw answer plus a single newline back.  The 1-second tick loop
# and the fail-closed empty or absent answer stay unchanged; when no answer file
# is configured the pump keeps the modern stdin read (a real broker pipe keeps
# working, a direct invocation with stdin at EOF fails closed).
#
# The override uses the `function name {` form rather than `name() {` so the
# port's duplicate-function gate (verify_function_definitions) does not treat
# this deliberate redefinition as an accidental one (the same mechanism as
# helper_menu_prompt); the last definition still wins at runtime.
function shell_run_interactive {
    local transcript="$1" deadline="$2" command_string="$3"
    local in_fifo="$SESSION_DIR/shell-in" out_fifo="$SESSION_DIR/shell-out"
    local runner_pid=0 rc=124 begin=0 now=0 quiet_ticks=0 paused_at=0
    local tail_buf="" ch="" clean="" bytes="" encoded="" answer=""
    local script_bin="" python_bin="" setsid_bin="" newline_done=1 wait_rc=0
    local read_rc=0 old_pipe_trap="" spurious_eof_reported=0
    local answer_deadline=0
    local redact_active=0 redact_pos=0 echo_expected="" suppress_until_nl=0
    local script_returns=0 script_flags="-qefc" runner_rc_file=""

    script_bin="$(legacy_real_tool_path script || true)"
    python_bin="$(legacy_b64_python_bin)"
    setsid_bin="$(legacy_real_tool_path setsid || true)"
    # Etch's util-linux 2.12r script(1) does NOT forward its own stdin to the
    # pty slave (a piped answer never reaches the command), and it predates
    # --return/-e (added in util-linux 2.31): `script -e` is rejected and
    # script(1) always exits 0.  The PTY is therefore provided by a python pty
    # loop (Python 2.4-compatible, self-contained; see the spawn block below)
    # whose stdin forwarding is deterministic; script stays only as a fallback
    # when python is absent, and its -e probe still decides whether the
    # command's exit status can be read back from it.
    if [[ -n "$script_bin" ]] && "$script_bin" -qec ':' /dev/null >/dev/null 2>&1; then
        script_returns=1
    fi
    if [[ -n "$script_bin" && "$script_returns" == 0 ]]; then
        script_flags="-qfc"
    fi

    # A1-09: a dead runner must not SIGPIPE-kill the pump mid-write; with the
    # signal ignored the fd 9 writes fail with EPIPE instead and are checked
    # below.  The runner's exit code still comes from wait.
    old_pipe_trap="$(trap -p PIPE 2>/dev/null || true)"
    trap '' PIPE

    rm -f -- "$in_fifo" "$out_fifo"
    if ! mkfifo -- "$in_fifo" "$out_fifo"; then
        if [[ -n "$old_pipe_trap" ]]; then
            eval "$old_pipe_trap"
        else
            trap - PIPE
        fi
        return 2
    fi

    # The runner inherits the pump's ignored SIGPIPE (set below), so a broken
    # output FIFO would make the command loop on EPIPE instead of dying.  Reset
    # SIGPIPE to default inside the runner's own context so a closed pipe kills
    # the writer (exit 141) while the pump keeps its own SIGPIPE ignore.
    local runner_command="trap - PIPE; $command_string"
    # The python pty loop exits after reaping the child (its own status is not
    # the command's), and Etch script(1) without -e always exits 0, so both
    # record the command's exit status in a file the pump reads back after the
    # run; the /bin/sh -c fallback and modern `script -e` propagate it directly.
    if [[ -n "$python_bin" || ( -n "$script_bin" && "$script_returns" == 0 ) ]]; then
        runner_rc_file="$SESSION_DIR/shell-runner-rc"
        : > "$runner_rc_file"
        runner_command="trap - PIPE; $command_string; _brc=\$?; printf '%s\n' \"\$_brc\" >'$runner_rc_file'; exit \"\$_brc\""
    fi

    # Spawn the runner first: its redirections block until the matching FIFO
    # ends are opened below (writer for its stdin, reader for its stdout).  The
    # PTY runner is a self-contained python loop (Python 2.4-compatible) rather
    # than pty.spawn: pty.spawn's _copy lifecycle exits as soon as one side
    # reaches EOF, which on Etch (python 2.4.4) kills the runner while the
    # command is still blocked on its answer prompt (stdin is the open-but-empty
    # shell-in FIFO).  This loop forks with a pty, forwards child output
    # (master) to stdout and stdin (the answer FIFO) to the master, and only
    # stops when the CHILD is gone (master EOF or EIO) -- stdin EOF is ignored
    # so a still-running command keeps pumping.
    local python_pty_script='import pty, os, sys, select
pid, master_fd = pty.fork()
if pid == 0:
    os.execv("/bin/bash", sys.argv[1:])
    os._exit(127)
stdin_open = True
while True:
    fds = [master_fd]
    if stdin_open:
        fds.append(0)
    try:
        rfds, _, _ = select.select(fds, [], [])
    except (select.error, OSError):
        rfds = []
    if master_fd in rfds:
        try:
            data = os.read(master_fd, 1024)
        except OSError:
            break
        if not data:
            break
        try:
            os.write(1, data)
        except OSError:
            break
    if 0 in rfds:
        try:
            data = os.read(0, 1024)
        except OSError:
            data = ""
        if not data:
            stdin_open = False
        else:
            try:
                os.write(master_fd, data)
            except OSError:
                break
try:
    os.waitpid(pid, 0)
except OSError:
    pass
sys.exit(0)'
    if [[ -n "$python_bin" ]]; then
        if [[ -n "$setsid_bin" ]]; then
            setsid "$python_bin" -c "$python_pty_script" bash -c "$runner_command" <"$in_fifo" >"$out_fifo" 2>&1 &
        else
            "$python_bin" -c "$python_pty_script" bash -c "$runner_command" <"$in_fifo" >"$out_fifo" 2>&1 &
        fi
    elif [[ -n "$script_bin" ]]; then
        if [[ -n "$setsid_bin" ]]; then
            setsid "$script_bin" $script_flags "$runner_command" /dev/null <"$in_fifo" >"$out_fifo" 2>&1 &
        else
            "$script_bin" $script_flags "$runner_command" /dev/null <"$in_fifo" >"$out_fifo" 2>&1 &
        fi
    else
        if [[ -n "$setsid_bin" ]]; then
            setsid /bin/sh -c "$runner_command" <"$in_fifo" >"$out_fifo" 2>&1 &
        else
            /bin/sh -c "$runner_command" <"$in_fifo" >"$out_fifo" 2>&1 &
        fi
    fi
    runner_pid=$!

    # Open the matching ends; the order unblocks the runner's redirections.
    exec 9>"$in_fifo"
    exec 8<"$out_fifo"

    exec 11>>"$SESSION_LOG"
    exec 12>>"$transcript"

    begin=$(shell_now_epoch)
    rc=124
    quiet_ticks=0
    tail_buf=""
    newline_done=1
    redact_active=0
    redact_pos=0
    echo_expected=""
    suppress_until_nl=0
    SHELL_FILTER_ESC=0
    SHELL_FILTER_CR_PENDING=0
    SHELL_FILTER_LINE_HAS_CONTENT=0
    SHELL_FILTER_PENDING_WS=""
    SHELL_FILTER_SEQ_BYTES=0
    while :; do
        # A5-01: the deadline is checked at the TOP of every iteration so a
        # continuous-output command cannot overrun its budget; the prompt
        # pause keeps shifting `begin` while an answer is pending.
        now="$(shell_now_epoch)"
        if (( now - begin >= deadline )); then
            rc=124
            break
        fi
        if ! kill -0 "$runner_pid" 2>/dev/null; then
            # The runner is gone: close its input and drain the final bytes
            # with a bounded read; the drain never blocks unboundedly (A5-03).
            exec 9>&- || true
            shell_pump_drain_dead
            rc=1
            break
        fi
        if IFS= read -r -n 1 -t 1 -u 8 ch; then
            read_rc=0
        else
            read_rc=$?
        fi
        if (( read_rc == 0 )); then
            # read -n 1 delivers the newline byte as an empty string.  The
            # answer-echo redaction (A5-05) and the transcript filter run
            # before any byte reaches the wire, the logs or the prompt
            # buffer.
            if [[ -z "$ch" ]]; then
                ch=$'\n'
            fi
            shell_pump_input_byte "$ch"
            quiet_ticks=0
            continue
        fi
        if (( read_rc > 0 )); then
            # No byte arrived.  A real 1s timeout reports a status above 128;
            # EOF reports 1..128.  On Etch's bash 3.1, `read -u 8` of an
            # open-but-idle FIFO returns EOF (1) instead of a timeout, so a
            # read-EOF is real death ONLY when the runner is actually gone; a
            # live runner means a spurious EOF, paced (sleep 1) and treated
            # exactly like the timeout quiet tick below.
            if (( read_rc <= 128 )); then
                if ! kill -0 "$runner_pid" 2>/dev/null || shell_runner_is_zombie; then
                    exec 9>&- || true
                    shell_pump_drain_dead
                    rc=1
                    break
                fi
                if [[ $spurious_eof_reported -eq 0 ]]; then
                    printf '%s\n' "Boot Bitch: shell pump read-EOF with a live runner; treating as a quiet tick." >&11
                    spurious_eof_reported=1
                fi
                sleep 1
            fi
            # One quiet tick: no byte arrived for a second while the command
            # lives (a real timeout, or a spurious read-EOF paced above).
            now="$(shell_now_epoch)"
            if [[ -n "$tail_buf" ]]; then
                quiet_ticks=$((quiet_ticks + 1))
            fi
            if (( quiet_ticks >= SHELL_PROMPT_QUIET_TICKS )); then
                # Alive, quiet and it has printed something -- but that does
                # not mean it asked a question.  A transaction that turns
                # quiet while it downloads/installs (after a real prompt was
                # already answered) must not re-fire the prompt: only pause
                # for the GUI when the trailing bytes actually look like an
                # interactive confirmation.  Otherwise reset the quiet clock
                # and keep pumping without pausing the deadline.
                if ! shell_output_looks_like_prompt "$tail_buf"; then
                    quiet_ticks=0
                    continue
                fi
                # The trailing output looks like a real question: hand it to
                # the GUI.  Flush the filter's deferred trailing whitespace
                # first so an unterminated prompt line
                # keeps every byte (including a trailing space) in the
                # PROMPT payload, then close the current output line so the
                # PROMPT record starts on a fresh line for the broker's
                # reader.
                shell_filter_flush_pending
                clean="$SHELL_FILTER_OUT"
                if [[ -n "$clean" ]]; then
                    shell_pump_cleaned_byte "$clean"
                fi
                if (( newline_done == 0 )); then
                    printf '\n'
                    printf '\n' >&11
                    printf '\n' >&12
                    newline_done=1
                fi
                bytes="$tail_buf"
                if (( ${#bytes} > SHELL_PROMPT_TRAILING_BYTES )); then
                    bytes="$(printf '%s' "$bytes" | tail -c "$SHELL_PROMPT_TRAILING_BYTES")"
                fi
                encoded="$(printf '%s' "$bytes" | legacy_b64e | tr -d '\n')"
                # No pump token: the PROMPT is a single 3-field control line
                # (id + base64 payload) the GUI matches by id.
                printf 'PROMPT\t%s\t%s\n' "${BOOT_BITCH_LEGACY_SESSION_REQUEST:-0}" "$encoded"
                paused_at=$now
                encoded=""
                wait_rc=1
                answer=""
                # The quiet-tick PROMPT above can fire before the real question
                # is printed when a slow download/resolver sits between the
                # newline-terminated summary and the no-newline prompt line
                # (apk/apt/pacman all pause on quiet work before asking).  Once
                # the PROMPT is out, keep draining the runner's output while the
                # GUI decides so that late question line still streams live; the
                # PROMPT is emitted once and the RAW answer arrives through the
                # GUI's menu-answer file within the window.
                answer_deadline=$(( $(shell_now_epoch) + SHELL_ANSWER_WINDOW_SECONDS ))
                while :; do
                    while IFS= read -r -n 1 -t 1 -u 8 ch; do
                        if [[ -z "$ch" ]]; then
                            ch=$'\n'
                        fi
                        shell_pump_input_byte "$ch"
                    done
                    if legacy_answer_file_read_record; then
                        answer="$LEGACY_ANSWER_RAW"
                        wait_rc=0
                        break
                    fi
                    if (( $(shell_now_epoch) >= answer_deadline )); then
                        break
                    fi
                done
                # A5-09: the runner may have died while the popup waited.
                # Never report a 125-cancel then: take the death path (the
                # real exit code) instead.
                if (( wait_rc != 0 )) \
                    && ( ! kill -0 "$runner_pid" 2>/dev/null || shell_runner_is_zombie ); then
                    exec 9>&- || true
                    shell_pump_drain_dead
                    rc=1
                    break
                fi
                if (( wait_rc != 0 )); then
                    printf '%s\n' "Boot Bitch: the interactive prompt was cancelled or no answer arrived in time, so the command cannot continue. Re-run it with the non-interactive flag, for example 'dnf update -y', 'apt-get -y upgrade' or 'pacman --noconfirm -Syu'."
                    rc=125
                    break
                fi
                if [[ -z "$answer" ]]; then
                    if ! kill -0 "$runner_pid" 2>/dev/null || shell_runner_is_zombie; then
                        exec 9>&- || true
                        shell_pump_drain_dead
                        rc=1
                        break
                    fi
                    printf '%s\n' "Boot Bitch: the interactive prompt was cancelled, so the command cannot continue. Re-run it with the non-interactive flag, for example 'dnf update -y', 'apt-get -y upgrade' or 'pacman --noconfirm -Syu'."
                    rc=125
                    break
                fi
                # A5-09: before writing the ANSWER re-check that the runner is
                # still there; a dead runner gets the death path instead of
                # the cancel/continue paths.
                if ! kill -0 "$runner_pid" 2>/dev/null || shell_runner_is_zombie; then
                    exec 9>&- || true
                    shell_pump_drain_dead
                    rc=1
                    break
                fi
                # Resume: hand the answer to the command and unpause the deadline.
                now="$(shell_now_epoch)"
                begin=$((begin + now - paused_at))
                # A5-05: redact the terminal's echo of the answer so the
                # answer never reaches the wire, the session log, the
                # transcript or the prompt buffer.
                shell_expected_echo "$answer"
                echo_expected="$SHELL_ECHO_EXPECTED"
                redact_active=1
                redact_pos=0
                suppress_until_nl=0
                printf '%s\n' "$answer" >&9 2>/dev/null || true
                tail_buf=""
                quiet_ticks=0
                newline_done=1
                continue
            fi
            continue
        fi
    done

    if (( rc == 124 || rc == 125 )); then
        # A5-02: fail closed and tear down the runner's whole tree, not just
        # the single runner pid.  Interrupt the command first (SIGINT to the
        # runner and its descendant group leaders) so a default-on-EOF prompt
        # is interrupted instead of proceeding, then close the input and
        # group-terminate the runner (its setsid spawn made it the leader of
        # its own group when setsid is available) and every child group below
        # it, with the shared bounded grace before KILL.  A command that
        # ignores TERM (or a child that detached) is still guaranteed to stop
        # within the grace bound.
        if kill -0 "$runner_pid" 2>/dev/null && ! shell_runner_is_zombie; then
            interrupt_helper_tree "$runner_pid"
        fi
        exec 9>&- || true
        if kill -0 "$runner_pid" 2>/dev/null && ! shell_runner_is_zombie; then
            terminate_helper_tree "$runner_pid"
        fi
        wait "$runner_pid" 2>/dev/null || true
    else
        wait "$runner_pid" 2>/dev/null
        rc=$?
        if [[ -n "$runner_rc_file" ]]; then
            IFS= read -r rc <"$runner_rc_file" 2>/dev/null || true
            [[ "$rc" =~ ^[0-9]+$ ]] || rc=1
        fi
    fi
    if [[ -n "$old_pipe_trap" ]]; then
        eval "$old_pipe_trap"
    else
        trap - PIPE
    fi
    exec 8<&-
    exec 9>&-
    exec 11>&-
    exec 12>&-
    rm -f -- "$in_fifo" "$out_fifo"
    [[ -z "$runner_rc_file" ]] || rm -f -- "$runner_rc_file"
    return "$rc"
}


# ---------------------------------------------------------------------------
# Bug #8 fix: the port's bash-3.1 empty-array shim (${arr[@]} -> ${arr[@]:-})
# makes parse_cached_kernel_inventory's final `for p in
# "${KERNEL_STALE_METAPACKAGES[@]:-}"` loop iterate once with an empty element
# and therefore return 1 on success.  Under `set -Eeuo pipefail` that silently
# aborts the kernel repair even though the baseline decoded and parsed
# correctly.  The same shim makes `KERNEL_INVENTORY_VERSIONS=("${versions[@]:-}")`
# yield one phantom empty element when the inventory is empty, defeating the
# "names no installed kernels" fail-closed.  Re-define the function with the
# empty entries filtered out and an explicit clean exit status; the decode and
# parse body is otherwise identical to the transformed modern function.
function parse_cached_kernel_inventory()
{
    local line v rest role size pkgs p baseline i
    local -a versions=() pkgsl=() sizes=()

    if [[ -z "${KERNEL_BASELINE_B64:-}" ]]; then
        fail "Run the kernel diagnostic before starting the kernel repair (no cached kernel inventory baseline was supplied)."
    fi
    if ! baseline="$(printf '%s' "$KERNEL_BASELINE_B64" | base64 -d 2>/dev/null)"; then
        fail "The cached kernel inventory baseline could not be decoded; run the kernel diagnostic again."
    fi
    [[ -n "$baseline" ]] \
        || fail "The cached kernel inventory baseline is empty; run the kernel diagnostic again."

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
    KERNEL_PARTIAL_PKGS=()
    KERNEL_STALE=()
    KERNEL_STALE_PKGS=()
    KERNEL_BROKEN=()
    KERNEL_BROKEN_REASON=()
    KERNEL_STALE_METAPACKAGES=()

    while IFS= read -r line; do
        line="${line%$'\r'}"
        case "$line" in
            "Kernel running: "*)
                v="${line#Kernel running: }"
                [[ "$v" != unknown && "$v" != none ]] && KERNEL_RUNNING="$v"
                ;;
            "Kernel latest: "*)
                v="${line#Kernel latest: }"
                [[ "$v" != unknown ]] && KERNEL_LATEST="$v"
                ;;
            "Kernel repository latest: "*)
                v="${line#Kernel repository latest: }"
                [[ "$v" != unavailable && "$v" != unknown ]] && KERNEL_REPO_LATEST="$v"
                ;;
            "Kernel installed: "*)
                rest="${line#Kernel installed: }"
                v="${rest%% *}"
                size="${rest#*size=}"; size="${size%% *}"
                pkgs="${rest#*pkgs=}"; pkgs="${pkgs%% *}"
                versions+=("$v")
                pkgsl+=("$pkgs")
                sizes+=("${size:-0}")
                ;;
            "Kernel protected: "*)
                rest="${line#Kernel protected: }"
                v="${rest%% *}"
                role="${rest#*role=}"
                if [[ "$role" == metapackage ]]; then
                    KERNEL_METAPACKAGES+=("$v")
                else
                    case ",${role}," in
                        *,managed-default,*) KERNEL_MANAGED+=("$v") ;;
                    esac
                fi
                ;;
            "Kernel removable: "*)
                rest="${line#Kernel removable: }"
                [[ "$rest" == none ]] && continue
                v="${rest%% *}"
                pkgs="${rest#*pkgs=}"
                KERNEL_REMOVABLE+=("$v")
                while IFS= read -r p; do
                    [[ -n "$p" ]] && KERNEL_REMOVABLE_PKGS+=("$p")
                done <<<"$(tr ',' '\n' <<<"${pkgs:-}")"
                ;;
            "Kernel missing headers: "*)
                KERNEL_MISSING_HEADERS+=("${line#Kernel missing headers: }")
                ;;
            "Kernel stale: "*)
                KERNEL_STALE+=("${line#Kernel stale: }")
                ;;
            "Kernel broken: "*)
                rest="${line#Kernel broken: }"
                KERNEL_BROKEN+=("${rest%% *}")
                if [[ "$rest" == *" reason="* ]]; then
                    KERNEL_BROKEN_REASON+=("${rest#* reason=}")
                else
                    KERNEL_BROKEN_REASON+=("")
                fi
                ;;
            "Kernel stale metapackage: "*)
                KERNEL_STALE_METAPACKAGES+=("${line#Kernel stale metapackage: }")
                ;;
            "Kernel orphaned headers: "*)
                KERNEL_ORPHANED_HEADERS+=("${line#Kernel orphaned headers: }")
                ;;
            "Kernel orphaned kernel: "*)
                KERNEL_ORPHANED_KERNELS+=("${line#Kernel orphaned kernel: }")
                ;;
            "Kernel orphaned build support: "*)
                rest="${line#Kernel orphaned build support: }"
                v="${rest%% *}"
                pkgs="${rest#*pkg=}"
                KERNEL_ORPHANED_SUPPORT_VERSIONS+=("$v")
                KERNEL_ORPHANED_SUPPORT_PKGS+=("$pkgs")
                ;;
            "Kernel incomplete: "*)
                KERNEL_PARTIAL+=("${line#Kernel incomplete: }")
                ;;
        esac
    done <<<"$baseline"

    # Filter the phantom empty element the :- shim yields on an empty
    # inventory, so a baseline naming no real kernels still fails closed
    # below instead of surfacing a blank kernel row.
    for i in "${!versions[@]}"; do
        [[ -n "${versions[$i]}" ]] || continue
        KERNEL_INVENTORY_VERSIONS+=("${versions[$i]}")
        KERNEL_INVENTORY_PKGS+=("${pkgsl[$i]:-}")
        KERNEL_INVENTORY_SIZES+=("${sizes[$i]:-}")
    done

    ((${#KERNEL_INVENTORY_VERSIONS[@]} > 0)) \
        || { [[ -n "$KERNEL_REPO_LATEST" ]] \
            || fail "The cached kernel inventory baseline names no installed kernels; run the kernel diagnostic again."; }

    # Newest kernel's grouped package set (for the optional remove-newest plan).
    if [[ -n "$KERNEL_LATEST" ]]; then
        for i in "${!KERNEL_INVENTORY_VERSIONS[@]}"; do
            [[ "${KERNEL_INVENTORY_VERSIONS[$i]}" == "$KERNEL_LATEST" ]] || continue
            while IFS= read -r p; do
                [[ -n "$p" ]] && KERNEL_LATEST_PKGS+=("$p")
            done <<<"$(tr ',' '\n' <<<"${KERNEL_INVENTORY_PKGS[$i]:-}")"
            break
        done
    fi

    # Stale kernels' grouped package set (for the remove-stale plan), rebuilt
    # from the parsed stale versions so the removal candidates resolve by package.
    for i in "${!KERNEL_INVENTORY_VERSIONS[@]}"; do
        kernel_is_stale "${KERNEL_INVENTORY_VERSIONS[$i]}" || continue
        while IFS= read -r p; do
            [[ -n "$p" ]] && KERNEL_STALE_PKGS+=("$p")
        done <<<"$(tr ',' '\n' <<<"${KERNEL_INVENTORY_PKGS[$i]:-}")"
    done
    # The stale metapackages are unversioned (never in KERNEL_INVENTORY_PKGS),
    # so add their names to the removal plan here for the cached round-trip.
    for p in "${KERNEL_STALE_METAPACKAGES[@]:-}"; do
        [[ -n "$p" ]] && KERNEL_STALE_PKGS+=("$p")
    done
    return 0
}


# ---------------------------------------------------------------------------
# Bug #8 fix (kernel repair "cached kernel inventory baseline could not be
# decoded").  Etch ships neither the coreutils `base64` binary (added in
# coreutils 6.0; Etch has 5.97) nor the `openssl` binary (priority-optional),
# so compat.sh's legacy_b64e/legacy_b64d fall through to a nonzero return and
# parse_cached_kernel_inventory's `base64 -d` fails even though the GUI
# serialized a valid single-line payload.  Add a python2.4 fallback (confirmed
# present in the Etch guest toolchain) behind the existing base64 -> openssl
# chain.  The `function` form keeps the port's duplicate-function gate treating
# these as deliberate overrides of the compat.sh shims (the same mechanism the
# kernel/gpu menu and shell pump overrides already use).
#
# Bug #8 follow-up: the first python fallback used the conditional expression
# `X if C else Y`, which is Python 2.5+ syntax (PEP 308).  Etch's python is
# 2.4, so `python -c` raised SyntaxError, legacy_b64d returned nonzero and the
# decode STILL failed.  The snippets now use getattr(obj, name, default)
# (Python 2.0+) so they parse and run on 2.4 as well as python3.
# ---------------------------------------------------------------------------

# Resolve a python interpreter for the base64 fallback (python is the standard
# name on Etch; python2.4 is the versioned binary; python3 covers modern
# recovery hosts).  Prints the path, or nothing when none is present.
legacy_b64_python_bin()
{
    local real=""
    real="$(legacy_real_tool_path python 2>/dev/null \
        || legacy_real_tool_path python2.4 2>/dev/null \
        || legacy_real_tool_path python3 2>/dev/null || true)"
    printf '%s' "$real"
}

# True when at least one of the base64 backends legacy_b64e/legacy_b64d can use
# is present: the coreutils base64 binary, openssl, or a python interpreter.
# Etch's coreutils 5.97 has no base64 binary, so the readiness gate must not
# require it; this is the prerequisite that replaces `command -v base64`.
legacy_b64_available()
{
    [[ -n "$(legacy_real_tool_path base64 2>/dev/null)" ]] && return 0
    [[ -n "$(legacy_real_tool_path openssl 2>/dev/null)" ]] && return 0
    [[ -n "$(legacy_b64_python_bin)" ]]
}

function legacy_b64e()
{
    local real=""
    if ! legacy_force_shims; then
        real="$(legacy_real_tool_path base64 || true)"
        if [[ -n "$real" ]]; then
            "$real"
            return $?
        fi
    fi
    real="$(legacy_real_tool_path openssl || true)"
    if [[ -n "$real" ]]; then
        "$real" enc -base64 -A
        return $?
    fi
    real="$(legacy_b64_python_bin)"
    [[ -n "$real" ]] || return 1
    # Byte-exact on python2 (str passthrough) and python3 (buffer/binary layer).
    # The ternary `X if C else Y` form this previously used is Python 2.5+
    # syntax (PEP 308), so Etch's Python 2.4 raised SyntaxError and the
    # fallback never ran.  getattr(obj, name, default) has existed since Python
    # 2.0 and keeps the same binary/str split without a conditional expression.
    "$real" -c 'import base64,sys; d=getattr(sys.stdin,"buffer",sys.stdin).read(); w=getattr(sys.stdout,"buffer",sys.stdout); w.write(base64.b64encode(d))'
}

function legacy_b64d()
{
    local real=""
    if ! legacy_force_shims; then
        real="$(legacy_real_tool_path base64 || true)"
        if [[ -n "$real" ]]; then
            "$real" -d
            return $?
        fi
    fi
    real="$(legacy_real_tool_path openssl || true)"
    if [[ -n "$real" ]]; then
        "$real" enc -base64 -d -A
        return $?
    fi
    real="$(legacy_b64_python_bin)"
    [[ -n "$real" ]] || return 1
    # Byte-exact on python2 (str passthrough) and python3 (buffer/binary layer).
    # Python 2.4-compatible form: getattr default instead of the 2.5+ ternary
    # (see legacy_b64e).
    "$real" -c 'import base64,sys; d=getattr(sys.stdin,"buffer",sys.stdin).read(); w=getattr(sys.stdout,"buffer",sys.stdout); w.write(base64.b64decode(d))'
}

# The modern shell_interactive_ready() hard-requires `command -v base64`, but
# Etch's coreutils 5.97 ships no base64 binary, so the interactive shell never
# armed and a question hit stdin /dev/null instead of the GUI popup.  The
# legacy PROMPT channel encodes through legacy_b64e (base64 -> openssl ->
# python), so the readiness gate only needs one of those backends, not the
# base64 binary itself.  This is a deliberate override (the `function` form,
# like helper_menu_prompt/shell_run_interactive); the other tool checks stay.
function shell_interactive_ready {
    shell_interactive_enabled || return 1
    command -v mkfifo >/dev/null 2>&1 || return 1
    legacy_b64_available || return 1
    command -v tr >/dev/null 2>&1 || return 1
    command -v tail >/dev/null 2>&1 || return 1
    command -v od >/dev/null 2>&1 || return 1
}


# ---------------------------------------------------------------------------
# Bug #5 fix (install-host-package result popup never becomes closable).
# compat.sh's legacy_timeout_watchdog backgrounds `( sleep "$seconds"; ... ) &`
# and, once the command finishes early, kills that watchdog subshell with
# `kill "$wd"` and `wait`s it.  On bash 3.1 a trapped SIGTERM is deferred while
# a shell waits on its foreground `sleep` child, so `wait "$wd"` blocks for the
# whole bound (600 s for a package install's mutate step) even though apt-get
# already finished: the helper never exits, the GUI's QProcess `finished` signal
# never fires, and helperFinished (which enables the result popup's Close
# button) is never called.  On newer bash the subshell dies immediately but
# orphans the long `sleep`, which then holds the helper's stdout open and delays
# the read channel's EOF the same way.  Re-define the watchdog with 1-second
# sleep ticks so the deferred trap is processed within ~1 s and the tick's
# `sleep` child completes instead of lingering.  The `function` form keeps the
# port's duplicate-function gate treating this as a deliberate override of the
# compat.sh shim.
# ---------------------------------------------------------------------------

function legacy_timeout_watchdog()
{
    local signal="TERM" kill_after=0 duration="" arg="" rc=0
    local tmp="" pid=0 wd=0 seconds=0 leader=0 setsid_bin="" descendants="" slept=0
    local -a cmd_parts=()
    while (( $# > 0 )); do
        arg="$1"
        case "$arg" in
            --foreground|--preserve-status|-v|--verbose) shift ;;
            -s|--signal) shift; signal="${1:-TERM}"; shift ;;
            --signal=*) signal="${arg#*=}"; shift ;;
            -k|--kill-after) shift; kill_after="${1:-0}"; shift ;;
            --kill-after=*) kill_after="${arg#*=}"; shift ;;
            -*) shift ;;
            *) duration="$arg"; shift; break ;;
        esac
    done
    cmd_parts=("$@")
    (( ${#cmd_parts[@]} > 0 )) || return 1
    [[ "$kill_after" =~ ^[0-9]+$ ]] || kill_after=0
    seconds="$(legacy_duration_seconds "$duration")"
    tmp="$(mktemp "${TMPDIR:-/tmp}/legacy-timeout.XXXXXX" 2>/dev/null)" || return 1
    rm -f -- "$tmp"
    # Never toggle `set -e` here: shims must not change the caller's shell
    # options, and `cmd || rc=$?` is errexit-safe on its own.
    # Run the command in its own session (setsid) when available so the
    # watcher can signal the whole group; otherwise fall back to signalling
    # the direct child plus a /proc descendant sweep of the snapshotted tree.
    setsid_bin="$(legacy_real_tool_path setsid 2>/dev/null || true)"
    if [[ -n "$setsid_bin" ]]; then
        leader=1
        "$setsid_bin" "${cmd_parts[@]}" &
    else
        leader=0
        "${cmd_parts[@]}" &
    fi
    pid=$!
    (
        # 1-second ticks: a cancelled watchdog is reaped within ~1 s instead of
        # blocking the helper for the full bound (bash 3.1) or leaving a long
        # `sleep` orphan that holds the helper's stdout open (bash 4+).
        slept=0
        while (( slept < seconds )); do
            sleep 1 2>/dev/null
            slept=$((slept + 1))
        done
        : > "$tmp" 2>/dev/null
        # Snapshot the full descendant set before the first signal so a child
        # reparented to init by its parent's death is still enumerated.
        descendants="$(legacy_timeout_descendants "$pid")"
        legacy_timeout_terminate "$pid" "$leader" "$signal" "$descendants"
        if (( kill_after > 0 )); then
            sleep "$kill_after" 2>/dev/null
            # Reuse the SAME snapshot so reparented children are still reached.
            legacy_timeout_terminate "$pid" "$leader" KILL "$descendants"
        fi
    ) &
    wd=$!
    rc=0
    # 2>/dev/null keeps bash 3.1's job-control "Terminated" notice out of the
    # helper transcript when the watchdog kills the command.
    wait "$pid" 2>/dev/null || rc=$?
    kill "$wd" 2>/dev/null || true
    wait "$wd" 2>/dev/null || true
    if [[ -e "$tmp" ]]; then
        rc=124
    fi
    rm -f -- "$tmp"
    return "$rc"
}
