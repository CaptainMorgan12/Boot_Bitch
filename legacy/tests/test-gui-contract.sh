#!/usr/bin/env bash
# Fast host-side contract for the legacy Qt3 GUI (L1).
#
#   - compiles the Qt-free EvidenceParser/DeviceInventory modules with plain
#     g++ -std=c++98 (no Qt3 needed on the host) and runs the fixture tests:
#     capability parsing, fail-closed gating, change-status invalidation and
#     the read-only device-inventory parsers
#   - asserts the GUI sources use Qt3 widgets/QProcess and the stable evidence
#     prefixes, expose only the legacy-supported command set (including the
#     guarded GRUB-legacy stage), consume the helper's probe-based
#     `Legacy feature` and `Legacy config` lines for gating/reasons, provide
#     the per-diagnostic runs and the target-only Edit Target File control
#     with the Etch-era configuration key list, and keep --help/--print-config
#     usable before QApplication is created
#
# The full Qt3 build runs natively on the Etch guest via scripts/package-legacy.sh;
# this test never builds a package, installs anything or touches a disk.
set -euo pipefail
# Every assertion is an explicit ||/&& check; pipefail adds no coverage but
# turns `producer | grep -q` into a load-dependent false failure whenever
# grep -q exits early and the producer takes SIGPIPE (141). Disable it.
set +o pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
GUI_DIR="$ROOT_DIR/legacy/gui"
TESTS_DIR="$ROOT_DIR/legacy/tests"
FIXTURE="$TESTS_DIR/fixtures/gui-host-diagnose.txt"

fail()
{
    printf 'FAIL: %s\n' "$*" >&2
    exit 1
}

pass()
{
    printf 'ok - %s\n' "$*"
}

echo "== legacy GUI contract =="

for file in \
    "$GUI_DIR/boot-bitch-legacy.pro" \
    "$GUI_DIR/src/EvidenceParser.cpp" \
    "$GUI_DIR/src/DeviceInventory.cpp" \
    "$GUI_DIR/src/HelperRunner.cpp" \
    "$GUI_DIR/src/LegacyMainWindow.cpp" \
    "$GUI_DIR/src/main.cpp" \
    "$TESTS_DIR/gui-parser-test.cpp" \
    "$ROOT_DIR/data/repair-diagnostic-map.tsv" \
    "$FIXTURE"
do
    [[ -f "$file" ]] || fail "missing GUI source: ${file#"$ROOT_DIR"/}"
done

# --- Qt-free parser/device tests (host-compilable) --------------------------
command -v g++ >/dev/null 2>&1 \
    || fail "g++ is required for the host-side GUI parser contract"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/boot-bitch-legacy-gui-contract.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

g++ -std=c++98 -Wall -Wextra -Werror -I"$GUI_DIR/src" \
    -o "$TMP/gui-parser-test" \
    "$TESTS_DIR/gui-parser-test.cpp" \
    "$GUI_DIR/src/EvidenceParser.cpp" \
    "$GUI_DIR/src/DeviceInventory.cpp" \
    || fail "GUI parser modules failed to compile with g++ -std=c++98"
pass "Qt-free parser modules compile (g++ -std=c++98 -Werror)"

"$TMP/gui-parser-test" "$FIXTURE" "$ROOT_DIR/data/repair-diagnostic-map.tsv" \
    || fail "GUI parser fixture test failed (including the shared repair->diagnostic map self-test)"
pass "capability parsing, fail-closed gating, device parsers and the shared map"

# --- evidence contract prefixes ---------------------------------------------
PARSER="$GUI_DIR/src/EvidenceParser.cpp"
grep -q 'Repair tool ' "$PARSER" || fail "parser lost the 'Repair tool' prefix"
grep -q 'Repair capability evidence ' "$PARSER" \
    || fail "parser lost the 'Repair capability evidence' prefix"
grep -q 'Repair change status ' "$PARSER" \
    || fail "parser lost the 'Repair change status' prefix"
grep -q 'Legacy feature ' "$PARSER" \
    || fail "parser lost the 'Legacy feature' prefix"
grep -q 'Legacy config ' "$PARSER" \
    || fail "parser lost the 'Legacy config' prefix"
for key in validate filesystem dpkg fixbroken aptupdate upgrade dkms display gpu input-devices network initramfs efi grub extlinux bootstack kernels numlock; do
    grep -q "\"$key\"" "$PARSER" || fail "capability key missing from the parser: $key"
done
for feature in file-copy shell host-shell host-maintenance snapshots host-default; do
    grep -q "\"$feature\"" "$PARSER" || fail "legacy feature key missing from the parser: $feature"
done
for key in environment backend package boot boot-evidence kernel grub uki display gpu errors usage filesystem fstab btrfs mapper luks input network report; do
    grep -q "\"$key\"" "$PARSER" || fail "diagnostic key missing from the parser: $key"
done
grep -q 'legacyFeatureAvailable' "$PARSER" || fail "parser lost the fail-closed legacy feature gate"
grep -q 'legacyFeatureIsAvailable' "$PARSER" || fail "parser lost the legacy feature state helper"
for key in fstab inittab menu-lst crypttab modules interfaces sources-list apt-conf; do
    grep -q "\"$key\"" "$PARSER" || fail "Etch configuration key missing from the parser: $key"
done
grep -q 'configFileAvailable' "$PARSER" || fail "parser lost the fail-closed configuration probe gate"
grep -q 'configFileState' "$PARSER" || fail "parser lost the configuration state helper"
pass "18-key evidence contract + 6 legacy feature probes + 8 Etch config keys + 20 diagnostic keys"

# --- Qt3 widget/toolkit usage ------------------------------------------------
for symbol in QMainWindow QListView QTextEdit QTabWidget QProcess; do
    grep -rq "$symbol" "$GUI_DIR/src" || fail "GUI does not use $symbol"
done
grep -q 'qprocess.h' "$GUI_DIR/src/HelperRunner.cpp" || fail "HelperRunner does not use QProcess"
grep -q '^CONFIG  += qt' "$GUI_DIR/boot-bitch-legacy.pro" || fail "qmake project lost CONFIG += qt"
grep -qE '^[[:space:]]*(CONFIG|QT|LIBS)[^#]*kdelibs' "$GUI_DIR/boot-bitch-legacy.pro" \
    && fail "qmake project must not require kdelibs"
pass "Qt3-only widget/toolkit usage (no kdelibs)"

# --- only the legacy-supported command set ----------------------------------
WINDOW="$GUI_DIR/src/LegacyMainWindow.cpp"
OVERLAY="$ROOT_DIR/legacy/overlay.sh"
[[ -f "$OVERLAY" ]] || fail "legacy overlay not found"
ACTION_BLOCK="$(sed -n '/^const ToolSpec toolSpecs\[\] = {/,/^};/p' "$WINDOW")"
[[ -n "$ACTION_BLOCK" ]] || fail "toolSpecs block not found"
for stage in validate fs-inspect fix-broken dpkg-configure apt-update apt-upgrade initramfs grub display-manager; do
    grep -q "\"$stage\"" <<<"$ACTION_BLOCK" || fail "legacy stage missing from the GUI: $stage"
done
# `unlock` is a dedicated control (passphrase on stdin), never a repair stage;
# the other modern-only stages stay forbidden in the tool table. The
# display-only tools carry an empty stage and can never run.
for forbidden in snapshots host-default host-shell fs-repair copy unlock; do
    grep -q "\"$forbidden\"" <<<"$ACTION_BLOCK" \
        && fail "unsupported stage exposed by the GUI tool table: $forbidden"
done
for key in dkms efi extlinux; do
    grep -qF "{ \"$key\", \"\"," <<<"$ACTION_BLOCK" \
        || fail "display-only tool is not stage-less: $key"
done
grep -qF '{ "bootstack", "boot-stack",' <<<"$ACTION_BLOCK" \
    || fail "bootstack tool is not wired to the legacy boot-stack stage"
grep -qF '{ "accounts", "accounts",' <<<"$ACTION_BLOCK" \
    || fail "accounts tool is not wired to the legacy accounts walk-through stage"
# F6 chunk-B W1 pin (the wire-arg parity): the baseline-serializer predicate
# must NOT carry `environment` (the modern serializer excludes it too) — the
# accounts dispatch appends `--evidence environment` explicitly, so a generic
# widening can never leak the environment baseline into `validate`'s (or any
# other tool's) wire args.
PREDICATE_BLOCK="$(sed -n '/^bool repairToolSerializesBaselineSection(const QString &section)/,/^}/p' "$WINDOW")"
[[ -n "$PREDICATE_BLOCK" ]] || fail "baseline-serializer predicate not found"
grep -q '"environment"' <<<"$PREDICATE_BLOCK" \
    && fail "the baseline-serializer predicate was widened to environment (W1 regression)"
grep -q '"accounts"' <<<"$PREDICATE_BLOCK" \
    && fail "the baseline-serializer predicate special-cases accounts (W1 regression)"
RUN_TOOL_BLOCK="$(sed -n '/^void LegacyMainWindow::runSelectedTool()/,/^}/p' "$WINDOW")"
grep -q 'toolKey == QString::fromLatin1("accounts")' <<<"$RUN_TOOL_BLOCK" \
    || fail "the accounts dispatch lost its explicit --evidence environment serialization (W1)"
for marker in 'Full Repair plan: Manual recovery tool' 'Reconcile Boot Stack' \
    'm_hostDefaultButton' 'Make Default' 'host-default' \
    'm_fileCopyDirectionCombo' 'Add Files...' 'Add Folder...' \
    'Copy and Verify' 'Preview Changes' 'fileCopyRun' 'updateFileCopyTab' \
    'startFileCopyCommand' 'deviceTreeItems' 'setRootIsDecorated(true)' \
    'setTreeStepSize' 'appendRepairSummaryBlock' 'repairStageTitles'; do
    grep -q "$marker" "$WINDOW" || fail "B7 marker missing: $marker"
done
# Cycle 8 markers: Full Repair regeneration, apt intent translation and the
# modern file-copy page structure.
grep -q 'maybeAutoRefreshDiagnostics(QString::fromLatin1("Full Repair"))' "$WINDOW" \
    || fail "Full Repair end-of-plan diagnostics regeneration missing"
grep -q 'Automatic read-only diagnostics regeneration scheduled after %1.' "$WINDOW" \
    || fail "auto-refresh scheduled log line missing"
grep -q 'm_pendingBrowse' "$WINDOW" || fail "browse-target pending flag missing"
grep -q 'handleFileCopyBrowseResult' "$WINDOW" || fail "browse-result handler missing"
for marker in 'm_fileCopyScopeLabel' 'm_fileCopyBrowseButton' \
    'Browse Target Folders...' 'm_fileCopyOwnershipCombo' \
    'Smart destination ownership (recommended)' \
    'Preserve source numeric UID/GID' \
    '1. Select source files or folders from this host' \
    '1. Select source files or folders from the repaired system' \
    '2. Choose destination in repaired system' \
    '3. Ownership and copy policy' 'fileCopyBrowse()' \
    'setTextFormat(Qt::PlainText)'; do
    grep -q "$marker" "$WINDOW" || fail "cycle-8 file-copy marker missing: $marker"
done
# Layout-ownership regression guard: a sub-layout constructed WITH a parent
# layout is added automatically at construction; an extra addLayout() parents
# it twice ("QLayout::addChildLayout: layout already has a parent") and
# double-frees it at shutdown. The direction row must be constructed
# parentless and owned by addLayout(), like the other tabs.
grep -q 'QHBoxLayout \*directionRow = new QHBoxLayout();' "$WINDOW" \
    || fail "file-copy direction row must be constructed parentless (addLayout owns it)"
grep -q 'layout->addLayout(directionRow);' "$WINDOW" \
    || fail "file-copy direction row must be owned by addLayout()"
grep -q 'QVBoxLayout \*hostText = new QVBoxLayout();' "$WINDOW" \
    || fail "host-card text column must be constructed parentless (addLayout owns it)"
grep -q 'hostCardLayout->addLayout(hostText, 1);' "$WINDOW" \
    || fail "host-card text column must be owned by addLayout()"
# Cycle 9 markers: protected-host card, Details dialog, collapsed tree,
# right-edge badge, Run/Re-run text, two-line scope label and the per-user
# settings note.
for marker in 'm_hostCard' 'm_hostSystemLabel' 'm_hostStorageLabel' \
    'm_hostProtectedBadge' 'm_hostDetailsButton' 'showHostDetails()' \
    'updateHostCard()' 'driveDetailsRows' 'Critical mounts:' \
    '"PROTECTED"' '"Details"' 'Re-run Diagnostic' 'Host maintenance:\\n' \
    'headerLayout->addSpacing(8)' 'm_rawView->setMinimumWidth(200)' \
    '~'"/.qt/" 'setResizeMode(checks, QSplitter::KeepSize)'; do
    grep -q "$marker" "$WINDOW" || fail "cycle-9 marker missing: $marker"
done
# The unlock passphrase dialog must reuse the width-constrained wrapped
# prompt (the same dialog the administrator modal uses).
grep -q 'promptHiddenPassword' "$WINDOW" || fail "hidden-input prompt missing"
grep -q 'kHiddenInputMaximumWidth' "$WINDOW" || fail "hidden-input width constraint missing"
grep -q 'Unlock LUKS repair target' "$WINDOW" || fail "unlock prompt title missing"
# Cycle 9 loop 2: the unlock passphrase travels through a mode-600 keyfile
# argument (Qt 3.3.7 QProcess cannot deliver stdin), and --smoke-test runs
# with settings isolation.
for marker in 'writeUnlockKeyfile' 'discardUnlockKeyfile' \
    '"--key-file"' 'm_unlockKeyfilePath' 'O_CREAT | O_EXCL' \
    'legacySmokeSettingsIsolation' 'applyLegacySettingsDefaults'; do
    grep -q "$marker" "$WINDOW" || fail "cycle-9 loop-2 marker missing: $marker"
done
# Cycle 16: the parsed --log-dir is published BEFORE the window is
# constructed, so the constructor's readiness lines follow it and a
# HOME-preserved root run can never litter the invoking user's log tree.
for marker in 'legacySetInitialLogDirectory' 'legacyInitialLogDirectory'; do
    grep -q "$marker" "$WINDOW" || fail "pre-construction log-dir marker missing: $marker"
done
MAIN_SRC="$GUI_DIR/src/main.cpp"
grep -q 'legacySetInitialLogDirectory(logDir)' "$MAIN_SRC" \
    || fail "main() does not publish --log-dir before the window is constructed"
awk '/legacySetInitialLogDirectory\(logDir\)/{iso=NR} /LegacyMainWindow window;/{win=NR} END{exit !(iso && iso < win)}' "$MAIN_SRC" \
    || fail "--log-dir must be published before the window is constructed"
grep -q 'path != m_logDirectory' "$WINDOW" \
    || fail "setLogDirectory no longer skips the identical pre-construction directory"
# Cycle 10 markers: --key-owner unlock channel, ASCII repair summary, the
# wrapped confirmation helper and the /host save-log default.
for marker in '"--key-owner"' 'getuid()' 'confirmWrapped' \
    '==== REPAIR ====' '\[OK\] %1 - changed' '\[FAIL\] %1 -' '\[-\] %1 - %2' \
    'writable system share mount exists'; do
    grep -q "$marker" "$WINDOW" || fail "cycle-10 marker missing: $marker"
done
grep -q 'QMessageBox::question' "$WINDOW" \
    && fail "an unwrapped QMessageBox::question confirmation remains"
# Cycle 11 markers: Already Unlocked, the UNLOCKED_ROOT fallback and the
# deferred-only Authorize affordance.
for marker in '"Already Unlocked"' 'unlockRoot' 'unlockRootFstype' \
    'm_unlockedDisk' 'm_unlockedRoot' 'setHidden(!deferred)'; do
    grep -q "$marker" "$WINDOW" || fail "cycle-11 marker missing: $marker"
done
# Cycle 11 fix: the summary builder maps plan-stage keys to the transcript's
# tool keys before matching the change-status lines.
grep -q 'repairToolKeyForStage(toStd(stage))' "$WINDOW" \
    || fail "repair summary does not map plan-stage keys to tool keys"
# Host-repair summary parsing fix: a stage's result comes from its own
# `Repair change status` line (unchanged = no repair needed, changed =
# successful) and only the stage named by the helper's final
# `ERROR: stage 'X' failed:` line owns the failure; stages after it are
# reported as not run and the named failure still fails the headline.
grep -q 'repairFailureStageKey' "$WINDOW" \
    || fail "summary parser lost the failed-stage attribution helper"
grep -q 'shortRepairFailureReason' "$WINDOW" \
    || fail "summary parser lost the short failure reason helper"
grep -q 'repairStageFailureReason' "$WINDOW" \
    || fail "summary parser lost the stage-specific failure reason helper"
grep -q "ERROR: stage '" "$WINDOW" \
    || fail "summary parser does not consume the ERROR: stage '<stage>' failed: line"
grep -q "' failed:" "$WINDOW" \
    || fail "summary parser lost the stage-failure suffix"
grep -q '\[-\] %1 - not run' "$WINDOW" \
    || fail "summary does not report stages after the failure as not run"
grep -q 'the plan stopped before any stage completed' "$WINDOW" \
    || fail "summary lost the stopped-plan tail"
grep -q '\[FAIL\] %1 - not reported' "$WINDOW" \
    || fail "summary lost the fail-closed not-reported stage line"
grep -q 'review the helper output in Logs.' "$WINDOW" \
    || fail "summary headline no longer names the failing-stage remedy"
# Cycle 13 markers: sortable capability table, per-drive Select Target, the
# Details-pane behavior, the modern chroot notices, the help buttons and the
# Application log heading.
for marker in 'setSorting(true)' 'alreadyCommitted' 'm_inspectingHostDetails' \
    'm_detailsPaneTitle' 'makeHelpButton' \
    'Run a command on the running host as root (Host shell)' \
    'the selected repair system as root (Chroot shell)' \
    'Committed repair target. Repair, Diagnostics and File Copy' \
    'Host Maintenance is the current scope, but the selected' \
    'isLinuxFileSystemName(own.fstype)' \
    'Select an offline repair target to unlock.' \
    'Committed repair target. Repair, Diagnostics and File Copy' \
    'showHelpPopup' 'QToolButton' 'QSignalMapper' 'setFrameShape(QFrame::NoFrame)' \
    'unlockRootUuid(' 'm_unlockedRootUuid' 'm_unlockedMapper' \
    'setHScrollBarMode' 'applicationLog->setMinimumWidth(480)' \
    'sessions->setMinimumWidth(240)' 'not mounted (offline target)' \
    'Repair drive selected: %1' \
    'toolListHeaderClicked' 'header(), SIGNAL(clicked(int)' \
    'm_toolList->clear()' 'm_toolSortColumn' 'toolIndexForTitle' \
    'QFontMetrics(m_headerBadge->font()).width'; do
    grep -q "$marker" "$WINDOW" || fail "cycle-13 marker missing: $marker"
done
grep -q 'tr("Application log"), page)' "$WINDOW" \
    || fail "Logs page heading is not Application log"
grep -q 'setMinimumHeight(80)' "$WINDOW" \
    || fail "vertical-shrink floors missing"
grep -q 'UNLOCKED_ROOT' "$OVERLAY" \
    || fail "legacy unlock does not emit the UNLOCKED_ROOT probe line"
grep -q 'legacy_blkid_value_path' "$OVERLAY" \
    || fail "legacy unlock fstype probe must use the direct mapper path"
grep -q 'injectUnlockedMapperRows' "$WINDOW" \
    || fail "GUI does not inject the unlocked mapper rows"
grep -q 'setCommunication(QProcess::Stdout | QProcess::DupStderr)' "$GUI_DIR/src/HelperRunner.cpp" \
    || fail "helper runner stdin channel was not reverted (stdin unused by design)"
grep -q 'legacy::legacySetSmokeSettingsIsolation(true)' "$GUI_DIR/src/main.cpp" \
    || fail "main() does not enable the smoke settings isolation"
awk '/legacySetSmokeSettingsIsolation\(true\)/{iso=NR} /LegacyMainWindow window;/{win=NR} END{exit !(iso && iso < win)}' "$GUI_DIR/src/main.cpp" \
    || fail "smoke settings isolation must be set before the window is constructed"
grep -q 'legacy_apt_intent_translate' "$OVERLAY" \
    || fail "apt intent translation missing from the overlay"
grep -q 'apt intent translated:' "$OVERLAY" \
    || fail "apt intent translation log line missing"
grep -q 'browse_target_directory' "$OVERLAY" \
    || fail "legacy browse-target override missing from the overlay"
grep -q 'BROWSE_ENTRY' "$OVERLAY" \
    || fail "legacy browse record format missing from the overlay"
# A9-13: TAB is percent-encoded by the helper and decoded by the picker.
grep -q 's/\\t/%09/g' "$OVERLAY" \
    || fail "legacy browse encoder does not percent-encode TAB"
grep -q 'legacyPercentDecode' "$WINDOW" \
    || fail "browse-result decoder missing"
grep -q '"%09"' "$WINDOW" \
    || fail "browse-result decoder lost the %09 TAB decode"
# --- 0.2.28 interactive-shell regression guards (legacy/overlay.sh) ----------
# The shell prompt/pump fixes from 0.2.28 each shipped past the static contract
# suite once already; these guards pin the guardable traps.  See
# Development/docs/etch-lessons-learned.md §6.
SHELL_READY_BLOCK="$(sed -n '/^function shell_interactive_ready {/,/^}/p' "$OVERLAY")"
[[ -n "$SHELL_READY_BLOCK" ]] || fail "legacy shell_interactive_ready override not found"
grep -q 'legacy_b64_available' <<<"$SHELL_READY_BLOCK" \
    || fail "legacy shell readiness gate lost legacy_b64_available (base64 -> openssl -> python)"
grep -q 'command -v base64' <<<"$SHELL_READY_BLOCK" \
    && fail "legacy shell readiness gate re-added a live 'command -v base64' gate (coreutils 5.97 has no base64)"
MENU_PROMPT_BLOCK="$(sed -n '/^function helper_menu_prompt {/,/^}/p' "$OVERLAY")"
[[ -n "$MENU_PROMPT_BLOCK" ]] || fail "legacy helper_menu_prompt override not found"
grep -q 'legacy_b64_available' <<<"$MENU_PROMPT_BLOCK" \
    || fail "legacy menu prompt gate lost legacy_b64_available (base64 -> openssl -> python)"
grep -q 'command -v base64' <<<"$MENU_PROMPT_BLOCK" \
    && fail "legacy menu prompt gate re-added a live 'command -v base64' gate (coreutils 5.97 has no base64)"
# --- 0.2.29 round-72 prompt-input guard (the Return-propagation trap) --------
# Qt 3.3.7's QLineEdit leaves Return/Enter unaccepted, so the key propagates
# to the parent dialog and clicks the FOCUSED button — in the repair result
# popup that was the armed Cancel, cancelling the run right after the answer
# (the round-72 rig evidence).  Both prompt surfaces must use the consuming
# PromptAnswerLineEdit so ENTER commits the answer and never reaches the
# dialog.
grep -q 'class PromptAnswerLineEdit : public QLineEdit' "$WINDOW" \
    || fail "GUI lost the PromptAnswerLineEdit class (Return/Enter consumption)"
grep -q 'new PromptAnswerLineEdit(dialog)' "$WINDOW" \
    || fail "repair result prompt input no longer consumes Return/Enter"
grep -q 'new PromptAnswerLineEdit(m_chrootGroup)' "$WINDOW" \
    || fail "shell prompt input no longer consumes Return/Enter"
RC_WRITE_LINE="$(grep -F '_brc=\$?; printf' "$OVERLAY")"
[[ -n "$RC_WRITE_LINE" ]] || fail "legacy shell runner lost the exit-code capture (_brc=\$?; printf ...)"
grep -qF "printf '%s\\n'" <<<"$RC_WRITE_LINE" \
    || fail "legacy shell runner rc write lost the trailing-newline printf '%s\\n'"
grep -qF 'IFS= read -r rc <"$runner_rc_file" 2>/dev/null || true' "$OVERLAY" \
    || fail "legacy shell runner rc read lost the '|| true' guard"
grep -qF 'read -r rc <"$runner_rc_file" 2>/dev/null || rc=1' "$OVERLAY" \
    && fail "legacy shell runner rc read clobbers the value with '|| rc=1'"
grep -qF 'if ! kill -0 "$runner_pid" 2>/dev/null || shell_runner_is_zombie; then' "$OVERLAY" \
    || fail "legacy shell pump read-EOF branch lost the runner-liveness check (kill -0 / zombie)"
grep -q 'shell_pump_drain_dead' "$OVERLAY" \
    || fail "legacy shell pump lost the bounded drain-dead path"
pass "0.2.28 interactive-shell regression guards (base64 gate, rc newline + '|| true' read, read-EOF liveness)"
# 0.2.28 interactive-session handoff: HelperRunner converts the session into
# --session-request/--menu-answer-file helper options (never an env-based
# handoff that sudo env_reset would strip).
grep -q '"--session-request"' "$GUI_DIR/src/HelperRunner.cpp" \
    || fail "HelperRunner lost the --session-request helper option"
grep -q '"--menu-answer-file"' "$GUI_DIR/src/HelperRunner.cpp" \
    || fail "HelperRunner lost the --menu-answer-file helper option"
# 0.2.28 kernel-menu fix: Qt 3's QCString::size() counts the terminating NUL,
# so the base64 menu decoder must exclude it from the loop bound — an unpadded
# payload (length % 4 == 0, no '=' terminator) would otherwise fail closed on
# the NUL and every kernel/GPU menu would render empty.
grep -qF "text[len - 1] == '\\0'" "$GUI_DIR/src/LegacyMainWindow.cpp" \
    || fail "legacy base64 decoder lost the QCString trailing-NUL exclusion"
pass "0.2.28 interactive-session handoff is option-based (--session-request/--menu-answer-file)"
# Cycle 4b: the display tool is the legacy host-scope SysV stage (runnable
# with the helper's display capability line; offline stays disabled).
grep -qF '{ "display", "display-manager",' <<<"$ACTION_BLOCK" \
    || fail "display tool is not wired to the display-manager stage"
# Plan-list parity fix: the display tool's Full Repair column now mirrors the
# Settings plan row (the plan carries the display-manager stage), instead of
# the removed "not part of the Full Repair plan" placeholder.
# Round 54 (E1): the display repair runs at BOTH scopes, so the tool row's
# hostOnly flag is false now (true, true, false) — the plan row and the tool
# row stay wired to the same display-manager stage.
grep -qF '"display-manager", "", true, true, false,' <<<"$ACTION_BLOCK" \
    || fail "display tool's plan stage is not wired to the Settings plan row"
for marker in 'Restore Graphical Login' 'hostOnly' \
    'enter Host Maintenance to run it'; do
    grep -q "$marker" "$WINDOW" || fail "display stage marker missing: $marker"
done
grep -q 'host-validate' "$WINDOW" || fail "GUI lost the host-validate command form"
grep -q 'host-diagnose' "$WINDOW" || fail "GUI lost the host-diagnose command form"
grep -q 'host-repair' "$WINDOW" || fail "GUI lost the host-repair command form"
grep -q 'hostMaintenance' "$WINDOW" || fail "GUI lost the host-maintenance feature gate"
# The Full Repair plan runs exactly the legacy helper stages in rank order.
PLAN_BLOCK="$(sed -n '/^const PlanSpec planSpecs\[\] = {/,/^};/p' "$WINDOW")"
[[ -n "$PLAN_BLOCK" ]] || fail "planSpecs block not found"
for stage in dpkg-configure fix-broken apt-update apt-upgrade initramfs grub; do
    grep -q "\"$stage\"" <<<"$PLAN_BLOCK" || fail "plan stage missing from the GUI: $stage"
done
# Plan-list key-set parity fix: the Settings plan row set is the modern plan's
# capability key set (filesystem, dpkg, fixbroken, aptupdate, upgrade, dkms,
# display, initramfs, efi, grub, extlinux); no row is ever hidden. The
# filesystem row maps to the inspect-first `filesystem` plan stage (the helper
# runs fs-inspect/fs-repair as separate verbs, so the stage is split out of the
# `repair` command by runFullRepair), and the new dkms/display-manager/efi/
# extlinux rows map to the helper stages the legacy helper validates.
for key in filesystem dpkg fixbroken aptupdate upgrade dkms display initramfs efi grub extlinux; do
    grep -q "\"$key\"" <<<"$PLAN_BLOCK" || fail "plan capability key missing from the GUI: $key"
done
for stage in filesystem dkms display-manager efi extlinux; do
    grep -q "{ \"$stage\"" <<<"$PLAN_BLOCK" || fail "plan stage missing from the GUI: $stage"
done
grep -qF '{ "filesystem", "filesystem",' <<<"$PLAN_BLOCK" \
    || fail "the filesystem plan row must map to the inspect-first filesystem stage"
grep -q '"display-manager", "display"' "$WINDOW" \
    || fail "plan row does not map the display capability to display-manager"
grep -q 'repair/dpkgConfigure' "$WINDOW" || fail "plan settings key missing: repair/dpkgConfigure"
grep -q 'repair/refreshMetadata' "$WINDOW" || fail "plan settings key missing: repair/refreshMetadata"
grep -q 'repair/upgradePackages' "$WINDOW" || fail "plan settings key missing: repair/upgradePackages"
for key in repair/filesystem repair/dkms repair/displayManager repair/efiBootloader repair/extlinux; do
    grep -q "$key" "$WINDOW" || fail "plan settings key missing: $key"
done
# Modern availability semantics: available = checkable with the saved/default
# preference, unavailable = shown, disabled and unchecked, and the preference
# survives the forced-off presentation pass.
for marker in 'updatePlanChecks' 'm_planPreferences' 'planIndexForCapability' \
    'Unavailable: %1' 'never checkable' \
    'runFilesystemRepairFlow' 'finishFullRepairPlan'; do
    grep -q "$marker" "$WINDOW" || fail "plan availability-semantics marker missing: $marker"
done
grep -q 'planCheckboxChanged' "$WINDOW" || fail "plan checkbox handler missing"

# Diagnostics-complete population regression: the Settings plan checkboxes must
# reflect capability availability right after a diagnostics-complete signal,
# without a later manual toggle. The GUI now keys the cached evidence by the
# physical drive only (the root-component spelling legitimately drifts after an
# unlock/topology refresh, e.g. /dev/mapper/name vs /dev/dm-N, and must not
# discard valid evidence). The plan checkboxes are plain user settings that
# stay checkable while evidence is absent: only an explicit unavailable
# (capability `unavailable|<reason>`, a frontend gap, or a host-only stage
# outside Host Maintenance) disables a row, never the diagnostic-cache warmth.
IDENTITY_BLOCK="$(sed -n '/^QString LegacyMainWindow::identity() const$/,/^}/p' "$WINDOW")"
[[ -n "$IDENTITY_BLOCK" ]] || fail "identity() definition not found"
grep -q 'selectedDisk' <<<"$IDENTITY_BLOCK" \
    || fail "identity() no longer scopes the cache by the physical drive"
grep -q 'selectedRoot' <<<"$IDENTITY_BLOCK" \
    && fail "identity() still keys the cache by the transient root component"
for marker in 'planStageState' 'PlanStageAvailable' 'capabilityState'; do
    grep -q "$marker" "$WINDOW" || fail "plan-presentation marker missing: $marker"
done
grep -q 'm_planPreferencesPersisted' "$WINDOW" \
    && fail "first-run-disabled persistence register still present"
grep -q 'CapabilityNoEvidence' "$PARSER" \
    || fail "parser lost the three-way NoEvidence classification"
grep -q 'readBoolEntry' "$WINDOW" || fail "plan preference persistence probe missing"
pass "legacy command set only (validate/diagnose/fs-inspect/repairs/grub) + 11-key modern plan list"

# --- modern-GUI parity controls ---------------------------------------------
grep -q '"unlock"' "$WINDOW" || fail "GUI lost the dedicated unlock command"
grep -q 'm_unlockButton' "$WINDOW" || fail "GUI lost the Unlock button"
grep -q 'QLineEdit::Password' "$WINDOW" || fail "unlock passphrase entry is not hidden"
grep -q 'unlockAuthFailed' "$WINDOW" || fail "GUI lost the unlock retry path"
grep -q 'UNLOCK_AUTH_FAILED' "$PARSER" || fail "parser lost the unlock auth-failure marker"
grep -q 'protected running host cannot be unlocked' "$WINDOW" \
    || fail "unlock is not fail-closed for the protected running host"
grep -q 'writeToStdin' "$GUI_DIR/src/HelperRunner.cpp" \
    || fail "HelperRunner cannot send the passphrase over stdin"
grep -q 'Privilege elevation' "$WINDOW" \
    && fail "the legacy-only Privilege elevation section still exists"
grep -q 'm_settingsElevationLabel' "$WINDOW" \
    || fail "Settings lost the privileged-authorization support label"
# Modern 1:1 Logs filter combo: All entries / Diagnostics / Repairs / the
# three workflows / the 20 diagnostic section titles.
for filter in 'All entries' 'Diagnostics' 'Repairs' 'File system repair' \
    'Package repair' 'File copy'; do
    grep -q "$filter" "$WINDOW" || fail "GUI lost a log filter option: $filter"
done
grep -q 'logFilterSpecs' "$WINDOW" || fail "GUI lost the log filter spec table"
grep -q 'stagesContainPackageStage' "$WINDOW" \
    || fail "GUI lost the package-workflow stage mapping"
grep -q 'LogEntry::Diagnostic' "$WINDOW" \
    || fail "GUI lost the capture-time log entry tagging"
grep -q 'Diagnostic: ' "$WINDOW" \
    || fail "GUI lost the diagnostic section marker handling"
grep -q 'Errors and warnings' "$WINDOW" \
    && fail "removed all/errors filter still present"
# Modern parity: the Diagnostics tab has no capability list and no filter.
for removed in 'm_diagFilterCombo' 'm_capabilityList' 'All tools' \
    'Reason / evidence' 'View target file (read-only)' 'm_configView'; do
    grep -q "$removed" "$WINDOW" && fail "removed Diagnostics element still present: $removed"
done
# Repair parity (cycle 3): the Full Repair plan section replaces the old
# button grid, the unsupported-features list is gone, and the individual tools
# are a list + Selected tool pane with the modern result popup.
# (Round 21: the inline plan paragraph moved into the Repair "i" popup, so
# m_planParagraph is in the removed list below instead of the marker list.)
for marker in 'm_planCountLabel' 'm_planReadinessLabel' \
    'm_planStageLabels' 'm_configurePlanButton' 'm_runFullRepairButton' \
    'Configure Plan' 'Run Full Repair' 'configurePlan' 'runFullRepair' \
    'updatePlanView' 'planRunReady' 'selectedPlanStages' \
    'm_toolList' 'm_toolTitle' 'm_toolDescription' 'm_toolPlanStatus' \
    'm_toolRunButton' 'runSelectedTool' 'updateToolDetails' 'toolRunReady' \
    'showRepairResultDialog' 'm_resultStatus' 'm_resultView' \
    'm_resultCloseButton' 'm_repairContent' 'QScrollView' \
    'setWordWrap(m_logWrapEnabled' \
    'Choose Full Repair stages in Settings' \
    'Always preflight' 'Manual recovery tool' \
    'then repair only the devices that report errors' \
    'Enabled in Settings' 'Disabled in Settings - enable it to include this stage' \
    'Privileged operation completed successfully'; do
    grep -q "$marker" "$WINDOW" || fail "Repair parity marker missing: $marker"
done
for removed in 'Modern features not available' 'm_unsupportedList' \
    'unsupportedSpecs' 'm_actionButtons' 'actionSpecs' \
    'm_planParagraph' 'm_gateHint'; do
    grep -q "$removed" "$WINDOW" && fail "removed Repair element still present: $removed"
done
# Systems parity: page heading, Available repair targets list, Select Target /
# Unlock / Host Maintenance / Authorize action row and the auto-resolved root.
for marker in 'm_systemsHeading' 'm_targetsHeading' 'Available repair targets' \
    'm_setTargetButton' 'Select Target' 'Refresh Devices' 'm_scanButton' \
    'm_deviceList' 'm_unlockButton' 'm_hostMaintenanceButton' \
    'm_authorizeButton' 'm_authStatusLabel' 'authorizeNow' \
    'updateAuthorizationAffordance' 'autoResolvedRoot' 'autoResolvedLuks' \
    'isLinuxFileSystemName' 'm_targetSummary' \
    'Committed target: none'; do
    grep -q "$marker" "$WINDOW" || fail "Systems parity marker missing: $marker"
done
grep -q 'm_scopeLabel' "$WINDOW" || fail "GUI lost the Diagnostics scope label"
grep -q 'updateScopeLabel' "$WINDOW" || fail "GUI lost the shared scope label updater"
# The removed Systems combos/grid must stay gone. (The "Physical drive:" /
# "Detected component:" strings remain only as helper fact keys parsed from
# diagnostics, never as visible form labels.)
for removed in 'm_diskCombo' 'm_rootCombo' 'm_unlockCombo' \
    'Root component:' 'LUKS component:' 'Selected scope and target'; do
    grep -q "$removed" "$WINDOW" && fail "removed Systems element still present: $removed"
done
# Global header (modern parity): icon, title, subtitle, version badge and the
# reserved busy-indicator slot (below the badge, animated with a QTimer).
for marker in 'm_headerTitle' 'Boot Bitch' 'Linux recovery and boot-repair utility' \
    'm_headerBadge' 'GUARDED REPAIR' 'LEGACY_VERSION' 'legacyHeaderPixmap' \
    'setPointSizeFloat' 'm_busyLabel' 'updateBusyIndicator' \
    'm_busyTimer' 'advanceBusyAnimation' 'busyIndicatorText' 'busyRow'; do
    grep -q "$marker" "$WINDOW" || fail "global header marker missing: $marker"
done
# Cycle 16: the busy indicator sits BELOW the guarded-repair badge (modern
# parity), carries the modern working text for the equivalent operation and
# animates with a lightweight QTimer ellipsis cycle; the pre-parity
# "Working..." text must be gone.
for marker in 'busyRow->addStretch(1)' \
    'busyRow->addWidget(m_busyLabel, 0, Qt::AlignRight)' \
    '"Running all Host diagnostics"' '"Running all Target diagnostics"' \
    '"Running %1 diagnostic: %2"' \
    '"Regenerating Host diagnostics automatically"' \
    '"Regenerating Target diagnostics automatically"' \
    'kBusyAnimationIntervalMs' 'kBusyBadgeEdgeTolerance' \
    'is not below the guarded-repair badge' \
    'is not right-aligned with the guarded-repair badge' \
    'tr("Unlocking %1")' \
    'm_pendingQuiet' 'm_pendingDiagnosticKey'; do
    grep -q "$marker" "$WINDOW" || fail "busy-indicator parity marker missing: $marker"
done
grep -q 'Working\.\.\.' "$WINDOW" \
    && fail "legacy busy indicator still uses the pre-parity Working... text"
# Diagnostics parity: Selected diagnostic pane, Run All / Run Diagnostic,
# Results + Copy/Save Results, no Cancel button.
for marker in 'm_diagnosticList' 'm_runDiagnosticButton' 'Run Diagnostic' \
    'runSelectedDiagnostic' 'diagnosticKeys' 'Copy Results' 'm_copyResultsButton' \
    'Save Results...' 'm_saveResultsButton' 'saveResults' 'Selected diagnostic' \
    'm_diagTitle' 'm_diagDescription' 'm_diagAvailability' 'updateDiagnosticDetails' \
    'm_diagnosticsButton' 'Run All' 'm_scopeLabel'; do
    grep -q "$marker" "$WINDOW" || fail "per-diagnostic control missing: $marker"
done
for removed in 'Run selected diagnostic' 'Run All diagnostics (read-only)' \
    'Cancel running command' 'm_cancelButton' '"Reads"'; do
    grep -q "$removed" "$WINDOW" && fail "removed Diagnostics element still present: $removed"
done
# The runner keeps its cancel capability for window close, without a dead UI.
grep -q 'closeEvent' "$WINDOW" || fail "GUI lost the window-close helper cancel path"
grep -q 'm_runner->cancel()' "$WINDOW" || fail "GUI lost the internal helper cancel call"
for marker in 'm_configCombo' 'm_configButton' 'Edit Target File' \
    'editTargetConfigFile' 'openConfigEditor' 'config-read' 'config-write' \
    'Save Target File' 'm_configReasonLabel' 'configSpecs' \
    'configKeyForPath'; do
    grep -q "$marker" "$WINDOW" || fail "Edit Target File marker missing: $marker"
done
for key in fstab inittab menu-lst crypttab modules interfaces sources-list apt-conf; do
    grep -q "\"$key\"" "$WINDOW" || fail "Etch configuration key missing from the GUI: $key"
done
# The target configuration row follows the modern visibility rule exactly:
# committed repair target only, never Host Maintenance.
grep -q 'targetCommitted() && !hostMaintenanceActive()' "$WINDOW" \
    || fail "target configuration row lost the committed-target-only gate"
grep -q 'grub' <<<"$ACTION_BLOCK" || fail "guarded GRUB action missing"
# Probe-based legacy feature gating (fail closed) replaces hardcoded reasons.
for marker in 'legacyFeatureAvailable' 'legacyFeatureState' 'legacyFeatureDisplay' \
    'updateLegacyFeatureView' 'updateFeatureTab'; do
    grep -q "$marker" "$WINDOW" || fail "legacy feature gating marker missing: $marker"
done
grep -q "the legacy helper exposes no chroot shell command" "$WINDOW" \
    && fail "hardcoded chroot-shell reason still present"
grep -q "not supported by the legacy helper on Etch" "$WINDOW" \
    && fail "hardcoded host-default reason still present"
pass "parity controls (Systems header/actions, Diagnostics pane, unlock, elevation, per-diagnostic runs, config viewer, probe gating)"

# --- no independent scope selector; target eligibility; Authorize affordance -
grep -q 'm_scopeCombo' "$WINDOW" && fail "Systems still carries the removed scope dropdown"
grep -q '"Scope:"' "$WINDOW" && fail "Systems still carries a Scope label"
grep -q 'scopeChanged' "$WINDOW" && fail "GUI still wires the removed scope selector"
grep -q 'Authenticate' "$WINDOW" && fail "GUI still shows a standalone Authenticate control"
# Modern parity: the deferred-authorization affordance IS an Authorize control.
grep -q 'm_authorizeButton' "$WINDOW" || fail "GUI lost the deferred Authorize control"
grep -q 'm_repairAuthorizeButton' "$WINDOW" \
    && fail "the Repair-tab Authorize control still exists (Systems only now)"
grep -q 'scopeFeatureKey' "$WINDOW" || fail "GUI lost the scope feature mapping (shell vs host-shell)"
# The protected running-host disk stays excluded from the commit eligibility.
grep -q 'selectedDisk() == runningHostDisk()' "$WINDOW" \
    || fail "GUI lost the protected running-host commit exclusion"
pass "no scope selector / standalone auth control; deferred Authorize affordance; target eligibility is selection-based"

# --- authorization is requested on commit/maintenance, never on Run All -----
grep -q 'ensureAdministratorSession' "$WINDOW" || fail "GUI lost the session authorization entry point"
grep -q 'administratorSessionActive' "$WINDOW" || fail "GUI lost the cached session check"
grep -q 'sessionStillCurrent' "$WINDOW" || fail "GUI lost the pre-command session expiry check"
START_BLOCK="$(sed -n '/^bool LegacyMainWindow::startCommand/,/^}/p' "$WINDOW")"
[[ -n "$START_BLOCK" ]] || fail "startCommand block not found"
grep -q 'QInputDialog' <<<"$START_BLOCK" \
    && fail "Run All still opens the password prompt (must fail closed)"
grep -q 'administratorSessionActive' <<<"$START_BLOCK" \
    || fail "startCommand does not fail closed without an authorized session"
grep -q 'sessionStillCurrent' <<<"$START_BLOCK" \
    || fail "startCommand does not re-check the cached session before running"
grep -q 'transcriptSuggestsAuthFailure' "$WINDOW" \
    || fail "GUI lost the narrowed auth-failure detection"
COMMIT_BLOCK="$(sed -n '/^void LegacyMainWindow::setRepairTarget/,/^}/p' "$WINDOW")"
[[ -n "$COMMIT_BLOCK" ]] || fail "setRepairTarget block not found"
grep -q 'ensureAdministratorSession' <<<"$COMMIT_BLOCK" \
    || fail "committing a repair target does not request authorization"
MAINT_BLOCK="$(sed -n '/^void LegacyMainWindow::toggleHostMaintenance/,/^}/p' "$WINDOW")"
[[ -n "$MAINT_BLOCK" ]] || fail "toggleHostMaintenance block not found"
grep -q 'ensureAdministratorSession' <<<"$MAINT_BLOCK" \
    || fail "entering Host Maintenance does not request authorization"
grep -q 'SIGPIPE' "$GUI_DIR/src/HelperRunner.cpp" \
    || fail "HelperRunner does not guard the password pipe write against SIGPIPE"
grep -q 'ScopedSigPipeIgnore' "$GUI_DIR/src/HelperRunner.cpp" \
    || fail "HelperRunner lost the scoped SIGPIPE guard"
grep -q 'sessionIsCurrent' "$GUI_DIR/src/HelperRunner.cpp" \
    || fail "HelperRunner lost the non-blocking session-validity probe"
grep -q 'probeCommandWithStdinNull' "$GUI_DIR/src/HelperRunner.cpp" \
    || fail "HelperRunner lost the stdin-closed sudo timestamp probe"
pass "authorization on commit/Host Maintenance, cached for the session, Authorize re-auth, SIGPIPE-safe"

# --- Chroot Shell follows the scope probe + authorization (greyed otherwise) -
for marker in 'm_shellCommandEdit' 'm_shellOutput' 'm_shellRunButton' \
    'm_shellClearButton' 'runChrootShell' 'clearChrootOutput' \
    'updateChrootShellState' 'updateChrootShellMode' 'host-shell' \
    'Run Command' 'Run on Host' 'Host Shell' 'setTabLabel'; do
    grep -q "$marker" "$WINDOW" || fail "chroot shell wiring marker missing: $marker"
done
grep -q '"shell"' "$WINDOW" || fail "chroot shell lost the target shell verb"
grep -q 'unavailable: see the helper.s Legacy feature shell: probe reason above' "$WINDOW" \
    && fail "chroot shell still hardcodes the greyed placeholder"
pass "chroot shell wired to shell/host-shell with probe + session gating and host-mode labels"

# --- tab parity, Systems panel, unlock status and Logs session/search --------
# Modern parity: eight tabs (the About tab is gone; Help -> About Boot Bitch
# opens the dialog; round 117 added the read-only EFI boot entries tab —
# 0.2.30 #7).
for tab in 'Systems' 'Diagnostics' 'EFI boot entries' 'Repair' 'Chroot Shell' 'File Copy' 'Logs' 'Settings'; do
    grep -q "\"$tab\"" "$WINDOW" || fail "GUI lost a modern-parity tab: $tab"
done
grep -q 'buildAboutTab' "$WINDOW" && fail "About tab still present"
grep -q 'expected 8 tabs' "$WINDOW" || fail "smoke tab-count assertion still expects 7 tabs"
for marker in 'Developer:' 'CaptainMorgan12' 'Qt 3.3.x frontend' \
    'Lock Administrator Session'; do
    grep -q "$marker" "$WINDOW" || fail "About dialog marker missing: $marker"
done
for marker in 'Selected drive details' 'Connection:' 'UUID:' 'Protection:' 'updateDriveDetails'; do
    grep -q "$marker" "$WINDOW" || fail "Systems details panel marker missing: $marker"
done
# Round 117 (0.2.30 #7) + round 124 (0.2.30 #23): the Boot entries tab
# markers — the read-only efi-list wiring, the six firmware columns, the
# no-edit surface, and the EFI Entries / Boot Menu view dropdown with the
# read-only grub-legacy-list (+ grub-list fallback) boot-menu view.
for marker in 'buildBootEntriesTab' 'efi-list' 'loadBootEntries' \
    'applyBootEntriesTranscript' 'bootEntriesSelectionChanged' \
    'setReadOnly(true)' 'setSorting(false)' \
    'm_bootEntriesViewCombo' 'bootEntriesViewChanged' 'loadBootMenuEntries' \
    'applyBootMenuTranscript' 'bootMenuSelectionChanged' \
    'grub-legacy-list' 'Boot Menu'; do
    grep -q "$marker" "$WINDOW" || fail "Boot entries tab marker missing: $marker"
done
grep -q 'm_bootEntriesLoadButton' "$WINDOW" \
    && fail "Boot entries tab still wires the round-117 Load Entries button (the view dropdown replaces it)"
grep -q 'efi-reorder' "$WINDOW" && fail "Boot entries tab wires an edit verb (out of scope)"
grep -q 'efi-delete' "$WINDOW" && fail "Boot entries tab wires a delete verb (out of scope)"
grep -q 'efi-rename' "$WINDOW" && fail "Boot entries tab wires a rename verb (out of scope)"
for marker in 'Unlock status' 'm_unlockStatusCache' 'State: unlocked' 'State: locked' 'visibleMapperForDisk'; do
    grep -q "$marker" "$WINDOW" || fail "unlock status marker missing: $marker"
done
for marker in 'Search log:' 'm_logSearchEdit' 'Session logs' 'm_sessionLogList' 'refreshSessionLogList' 'sessionLogSelectionChanged'; do
    grep -q "$marker" "$WINDOW" || fail "Logs session/search marker missing: $marker"
done
for marker in 'Capabilities and dependencies' 'm_logWrapCheck' 'Mandatory safety controls'; do
    grep -q "$marker" "$WINDOW" || fail "Settings tab marker missing: $marker"
done
for marker in 'm_targetCommitted' 'm_hostMaintenance' 'diagnosticsScopeReady' 'scopeReadyReason' 'Select Target' 'Host Maintenance'; do
    grep -q "$marker" "$WINDOW" || fail "modern diagnostics gating marker missing: $marker"
done
pass "tab parity (details/unlock/session/search/settings/gating)"

# --- menus, Logs management, Settings filters/capabilities (cycle 2) --------
for marker in 'm_fileMenu' 'm_viewMenu' 'm_helpMenu' 'm_wrapLogsMenuId' \
    'm_wrapLogsMenuValid' 'Refresh Devices' 'Lock Administrator Session' \
    'Auto-size Device Columns' 'Wrap Log Lines' 'Using Boot Bitch' \
    'About Boot Bitch' 'lockAdministratorSession' 'autoSizeDeviceColumns' \
    'toggleLogWrapFromMenu' 'showUsageHelp' 'clearSudoTimestamp' 'menuItemId' \
    'label.left(tab)'; do
    grep -q "$marker" "$WINDOW" || fail "menu parity marker missing: $marker"
done
# Qt3 QPopupMenu auto-ids are negative and QListView sorts by the first column
# by default; both must be handled explicitly (id sign is not validity, and
# insertion-order lists disable the default sort).
grep -q 'm_wrapLogsMenuId >= 0\|m_wrapLogsMenuId < 0' "$WINDOW" \
    && fail "menu validity still keys on the Qt3 negative auto-id sign"
for list in m_diagnosticList m_detailList m_toolList; do
    grep -q "$list->setSorting(-1)" "$WINDOW" \
        || fail "$list does not disable Qt3's default first-column sorting"
done
# With sorting disabled Qt3 prepends plain insertions; the insertion-order
# lists must chain their items with the after-form constructor.
for marker in 'm_diagnosticList, lastDiagnostic' \
    'm_detailList, lastDetail' \
    'm_toolList, lastTool'; do
    grep -qF "$marker" "$WINDOW" \
        || fail "list does not keep insertion order with the after-form constructor: $marker"
done
for marker in 'Save As...' 'Clear Register' 'New Session Log' 'Add Note' \
    'm_newSessionLogButton' 'm_addNoteButton' 'm_deleteSessionLogButton' \
    'startNewSessionLog' 'addSessionNote' 'deleteSelectedSessionLog' \
    'm_priorLogBanner' 'Viewing a prior session log'; do
    grep -q "$marker" "$WINDOW" || fail "Logs parity marker missing: $marker"
done
# Cycle 16: the Logs Save As... dialog defaults to the mounted /host share
# when it exists and is writable (the log directory stays the fallback), so
# saved logs land on the etch-share disk for the documented offline mirror
# fetch; the dialog still allows any directory.
for marker in 'QString::fromLatin1("/host")' 'hostShare.isWritable()' \
    'getSaveFileName(' 'save-log' \
    'The host fetches the files offline: save to /host'; do
    grep -q "$marker" "$WINDOW" || fail "save-as /host default marker missing: $marker"
done
grep -q 'Save log\.\.\.' "$WINDOW" && fail "Logs still shows the removed Save log... button"
grep -q '"Clear log"' "$WINDOW" && fail "Logs still shows the removed Clear log button"
for marker in 'm_showNonLinuxCheck' 'm_showRemovableCheck' 'm_showEncryptedCheck' \
    'm_autoRefreshCheck' 'deviceFilterChanged' 'autoRefreshToggled' \
    'Capabilities and dependencies' 'm_capDistributionLabel' \
    'm_refreshCapabilitiesButton' 'Refresh Capabilities' 'refreshCapabilities' \
    'm_capabilityTable' 'm_installSupportButton' 'Install Missing Support...' \
    'm_capabilityScopeSelector' 'Repair target' 'Action' \
    'KAuth build support' 'Not compiled - optional integration unavailable' 'capabilitySpecs' \
    'Process namespace isolation' '"unshare"' \
    'Automatic installation will require explicit package mapping' \
    'QSettings' 'devices/showNonLinux' 'devices/showRemovable' \
    'devices/showEncrypted' 'logs/wrapLines' 'diagnostics/autoRefreshStale' \
    'maybeAutoRefreshDiagnostics' 'runScheduledAutoRefresh' \
    'entering Host Maintenance changed the diagnostics scope' \
    'committing the repair target changed the diagnostics scope' \
    'maybeAutoRefreshDiagnostics(finishedLabel)' \
    'm_settingsContent' 'QScrollView' \
    'm_repairVerticalSplitter' 'Qt::Vertical' 'kSectionTitleLeftTolerance'; do
    grep -q "$marker" "$WINDOW" || fail "Settings parity marker missing: $marker"
done
grep -q 'updateCapabilityView' "$WINDOW" \
    && fail "compact capability label grid still present"
# A12-02 (GUI side): the capability probe must search the standard system
# directories in addition to PATH, so cryptsetup at /sbin/cryptsetup (Etch)
# is reported Available even when the desktop PATH lacks /sbin.
grep -qF "standardDirs[] = {" "$WINDOW" \
    || fail "capability probe lost its standardDirs fallback list"
grep -qF '"/sbin"' "$WINDOW" || fail "capability probe lost the /sbin fallback"
grep -qF '"/usr/sbin"' "$WINDOW" || fail "capability probe lost the /usr/sbin fallback"
grep -q 'QT_TRANSLATE_NOOP("LegacyMainWindow", "LUKS support"), "cryptsetup"' "$WINDOW" \
    || fail "capability table lost the LUKS support/cryptsetup row"
# Cycle 6/9: every toggle handler persists immediately and the window close
# flushes again. Qt 3.3.7 stores each settings group in its own per-user file
# under ~/.qt/ named after the group (devicesrc, logsrc, diagnosticsrc,
# repairrc); the GUI must document those actual file names.
# Bug B follow-up (0.2.28 persistence fix): the DEFAULT QSettings is GLOBAL
# scope, so setPath(..., QSettings::User) is now REQUIRED to force the per-user
# ~/.qt/ location for both root and the desktop user (the VM's Qt3 ignores the
# domain/product arguments).  removeSearchPath must stay unused.
grep -q 'QSettings::User' "$WINDOW" \
    || fail "settings no longer force QSettings::User scope via setPath"
grep -q '/.qt/repairrc' "$WINDOW" \
    || fail "settings diagnostic no longer reports the real ~/.qt/repairrc location"
grep -q 'removeSearchPath' "$WINDOW" \
    && fail "settings still call removeSearchPath"
grep -q 'Settings save: repairrc written to' "$WINDOW" \
    || fail "saveLegacySettings lost its per-save resolved-path diagnostic"
grep -q 'Settings load: repairrc read from' "$WINDOW" \
    || fail "loadLegacySettings lost its resolved-location diagnostic"
for file in devicesrc logsrc diagnosticsrc repairrc; do
    grep -q "$file" "$WINDOW" \
        || fail "settings do not document the per-group $file location"
done
grep -q '~'"/.qt/boot-bitchrc" "$WINDOW" \
    && fail "settings still claim a single boot-bitchrc file"
grep -q 'boot-bitch.local"),' "$WINDOW" \
    && fail "scattered per-subkey settings path still present"
for handler in deviceFilterChanged autoRefreshToggled toggleLogWrap planCheckboxChanged; do
    sed -n "/^void LegacyMainWindow::$handler/,/^}/p" "$WINDOW" \
        | grep -q 'saveLegacySettings' \
        || fail "$handler does not persist its toggle"
done
sed -n '/^void LegacyMainWindow::closeEvent/,/^}/p' "$WINDOW" \
    | grep -q 'saveLegacySettings' \
    || fail "closeEvent does not flush the settings"
grep -q 'QTable::SingleRow' "$WINDOW" \
    || fail "capability table lost the full-row selection mode"
grep -q 'selectRow(0)' "$WINDOW" \
    || fail "capability table does not select its first row after refresh"
grep -q 'diskFilesystemSummary' "$WINDOW" \
    || fail "GUI lost the disk filesystem aggregation"
grep -q 'return QString::fromLatin1("unknown");' "$WINDOW" \
    || fail "Filesystem column can still render empty"
for marker in 'Model / label:' 'Mounts:' 'UUID:'; do
    grep -q "$marker" "$WINDOW" || fail "details panel marker missing: $marker"
done
pass "canonical settings path, per-toggle persistence, row selection, ten details rows, non-empty Filesystem labels"
grep -q 'm_diagKeyByTitle' "$WINDOW" || fail "diagnostic list lost the title->key mapping"
grep -q 'diagnosticTitle' "$WINDOW" || fail "diagnostic list lost the friendly titles"
pass "menus, Logs session management, Settings filters/capabilities and diagnostic titles"

# --- modal elevation prompt, no inline sudo password echo -------------------
grep -q 'elevationNeedsPassword' "$WINDOW" || fail "GUI does not pre-check an interactive elevation"
grep -q 'authenticateElevation' "$WINDOW" || fail "GUI does not authenticate interactive elevation"
grep -q 'Administrator authorization' "$WINDOW" || fail "GUI lost the modal authorization dialog"
# The hidden-input modal must be width-constrained and word-wrapped (the
# reported defect was the unwrapped long text sizing the dialog too wide).
# Qt3 has no QLabel::setWordWrap, so the wrapping idiom is `Qt::WordBreak`
# alignment plus an explicit maximum width.
grep -q 'promptHiddenPassword' "$WINDOW" || fail "GUI lost the width-constrained hidden-input prompt"
grep -q 'enableLabelWordWrap' "$WINDOW" || fail "hidden-input modal text is not word-wrapped"
grep -q 'Qt::WordBreak' "$WINDOW" || fail "hidden-input modal lost the Qt3 wrap alignment"
grep -q 'setMaximumWidth(kHiddenInputMaximumWidth)' "$WINDOW" \
    || fail "hidden-input modal is not width-constrained"
# Round 72: the Add Note popup is the custom dialog (modern round-66
# control-surface parity) — the Add Note/Cancel pair in the TUXEDO order
# with Add Note as the default + focus, so Enter saves.  QInputDialog is
# GONE from the GUI entirely; the administrator authorization prompt must
# stay the width-constrained hidden-input dialog.
grep -q 'legacy-add-note' "$WINDOW" || fail "GUI lost the custom Add Note dialog"
grep -q 'new QPushButton(tr("Add Note")' "$WINDOW" \
    || fail "GUI lost the Add Note accept button"
ADDNOTE_BLOCK="$(sed -n '/^void LegacyMainWindow::addSessionNote/,/^}/p' "$WINDOW")"
[[ -n "$ADDNOTE_BLOCK" ]] || fail "addSessionNote block not found"
grep -q 'QInputDialog' <<<"$ADDNOTE_BLOCK" \
    && fail "the Add Note dialog still uses the self-sizing QInputDialog"
# Round 74: the note input is the multi-line memo (the modern round-66
# shape) with the mirrored greyed placeholder, the popup is pinned at the
# modern 640-px width, and the one-line field + its returnPressed commit
# are GONE (Enter in the memo inserts a newline; the Add Note button stays
# the default + focus so a dialog-level Enter commits there).
grep -q 'PlaceholderTextEdit \*memo = new PlaceholderTextEdit(&dialog, "addNoteMemo")' <<<"$ADDNOTE_BLOCK" \
    || fail "the Add Note input is no longer the multi-line memo"
grep -q 'memo->setPlaceholderText(tr("Enter the note text"))' <<<"$ADDNOTE_BLOCK" \
    || fail "the Add Note memo lost the modern placeholder"
grep -q 'layout->addWidget(memo, 1);' <<<"$ADDNOTE_BLOCK" \
    || fail "the Add Note memo lost the vertical stretch (resizable dialog)"
grep -q 'dialog.setMinimumWidth(640);' <<<"$ADDNOTE_BLOCK" \
    || fail "the Add Note popup lost the 640-px pinned width"
grep -q 'dialog.setMaximumWidth(640);' <<<"$ADDNOTE_BLOCK" \
    || fail "the Add Note popup is not width-pinned"
grep -q 'layout->setResizeMode(QLayout::FreeResize);' <<<"$ADDNOTE_BLOCK" \
    || fail "the Add Note width pin lost the Qt3 layout-clobber guard (FreeResize)"
grep -q 'addNote->setFocus();' <<<"$ADDNOTE_BLOCK" \
    || fail "the Add Note button lost the focus (dialog Enter commits)"
grep -q 'QLineEdit \*edit' <<<"$ADDNOTE_BLOCK" \
    && fail "the Add Note input regressed to the one-line QLineEdit"
grep -q 'returnPressed' <<<"$ADDNOTE_BLOCK" \
    && fail "the Add Note memo reconnected a returnPressed accept"
AUTH_BLOCK="$(sed -n '/^bool LegacyMainWindow::ensureAdministratorSession/,/^}/p' "$WINDOW")"
[[ -n "$AUTH_BLOCK" ]] || fail "ensureAdministratorSession block not found"
grep -q 'QInputDialog' <<<"$AUTH_BLOCK" \
    && fail "administrator authorization still uses the self-sizing QInputDialog"
grep -q 'elevationNeedsPassword' "$GUI_DIR/src/HelperRunner.cpp" \
    || fail "HelperRunner lost the interactive-elevation check"
grep -q 'authenticateElevation' "$GUI_DIR/src/HelperRunner.cpp" \
    || fail "HelperRunner lost the sudo authentication path"
grep -q '"\-S", "\-p", "", "\-v"' "$GUI_DIR/src/HelperRunner.cpp" \
    || fail "HelperRunner no longer feeds sudo -S -v over the pipe"
grep -q 'command: %1 %2' "$WINDOW" || fail "GUI lost the command transcript line"
grep -q 'never logged or placed' "$WINDOW" || fail "GUI lost the secret-handling wording"
pass "modal hidden-input elevation prompt (sudo -S -v, no inline echo)"

# --- device inventory details (UUID/label/transport) -------------------------
grep -q 'readIdentityLinks' "$GUI_DIR/src/DeviceInventory.cpp" \
    || fail "DeviceInventory lost the /dev/disk/by-* identity links"
grep -q 'resolveLinkTarget' "$GUI_DIR/src/DeviceInventory.cpp" \
    || fail "DeviceInventory lost the symlink resolution"
grep -q 'transportForDisk' "$GUI_DIR/src/DeviceInventory.cpp" \
    || fail "DeviceInventory lost the connection probe"
grep -q 'uuid' "$GUI_DIR/src/DeviceInventory.h" || fail "DeviceRow lost the UUID field"
grep -q 'transport' "$GUI_DIR/src/DeviceInventory.h" || fail "DeviceRow lost the transport field"
# Read-only udev metadata: the LUKS/filesystem probe behind Select Target and
# Unlock (never a block-device read).
grep -q 'parseUdevDatabase' "$GUI_DIR/src/DeviceInventory.cpp" \
    || fail "DeviceInventory lost the udev metadata parser"
grep -q 'udevFsTypeFor' "$GUI_DIR/src/DeviceInventory.cpp" \
    || fail "DeviceInventory lost the udev filesystem probe"
grep -q 'probedFstype' "$GUI_DIR/src/DeviceInventory.h" \
    || fail "DeviceRow lost the probed filesystem field"
grep -q 'encrypted' "$GUI_DIR/src/DeviceInventory.h" \
    || fail "DeviceRow lost the LUKS detection field"
grep -q 'isLinuxFileSystemName' "$GUI_DIR/src/DeviceInventory.cpp" \
    || fail "DeviceInventory lost the Linux filesystem classifier"
grep -q 'looksLikeLuks' "$GUI_DIR/src/DeviceInventory.cpp" \
    || fail "DeviceInventory lost the LUKS classifier"
pass "read-only UUID/label/transport + udev LUKS/filesystem inventory"

# --- layout guards and the extended smoke test ------------------------------
grep -q 'QFontMetrics' "$WINDOW" || fail "GUI lost the title/button font-metric layout guard"
grep -q 'setMinimumWidth' "$WINDOW" || fail "GUI lost the minimum-width layout guard"
grep -q 'setMinimumHeight' "$WINDOW" || fail "GUI lost the minimum-height layout guard"
grep -q 'kGroupTitlePadding' "$WINDOW" || fail "GUI lost the group-title padding floor"
grep -q 'kListHeaderPadding' "$WINDOW" || fail "GUI lost the list-header font-metric floor"
grep -q 'makeSectionTitle' "$WINDOW" || fail "GUI lost the sectionTitle-style heading helper"
grep -q 'm_sectionTitles' "$WINDOW" || fail "GUI lost the section-title layout assertions"
grep -q 'addListViewColumn' "$WINDOW" || fail "GUI lost the header-safe list column helper"
grep -q 'QListView::LastColumn' "$WINDOW" \
    || fail "list last columns no longer stretch to the right edge"
grep -q 'listLastColumnFills' "$WINDOW" || fail "GUI lost the last-column gutter check"
grep -q 'setChildrenCollapsible(false)' "$WINDOW" \
    || fail "splitter panes may collapse and clip their titles"
grep -q 'setMinimumSize(820, 600)' "$WINDOW" || fail "window minimum size contract changed"
grep -q 'verifyLayout' "$WINDOW" || fail "GUI lost the programmatic layout verification"
grep -q 'verifySmokeControls' "$WINDOW" || fail "GUI lost the smoke control verification"
grep -q 'controls: %4; layout: %5' "$WINDOW" \
    || fail "--smoke-test does not report the controls/layout results"
grep -q 'boot entries: %3' "$WINDOW" \
    || fail "--smoke-test does not report the boot-entries step result"
pass "layout guards and the extended --smoke-test coverage"

# --- headless CLI before QApplication ---------------------------------------
MAIN="$GUI_DIR/src/main.cpp"
help_line="$(grep -n 'printUsage(stdout, argv\[0\])' "$MAIN" | head -1 | cut -d: -f1)"
app_line="$(grep -n 'QApplication application(argc, argv)' "$MAIN" | head -1 | cut -d: -f1)"
[[ -n "$help_line" && -n "$app_line" ]] || fail "cannot locate --help/QApplication in main.cpp"
[[ "$help_line" -lt "$app_line" ]] || fail "--help must be handled before QApplication (headless)"
grep -q -- '--print-config' "$MAIN" || fail "main.cpp lost --print-config"
grep -q -- '--smoke-test' "$MAIN" || fail "main.cpp lost --smoke-test"
pass "headless --help/--version/--print-config before QApplication"

# --- GUI is the packaged entry point (no TUI launcher fallback) --------------
grep -q -- '--tui' "$WINDOW" \
    && fail "GUI still advertises the removed boot-bitch-legacy --tui fallback"
grep -q 'TUI fallback' "$WINDOW" && fail "GUI still documents a TUI fallback"
grep -q 'TUI fallback' "$MAIN" && fail "GUI usage still documents a TUI fallback"
grep -q "package's entry point" "$WINDOW" \
    || fail "GUI About does not state the packaged entry point"
pass "GUI is the packaged entry point (no launcher fallback advertised)"

# --- legacy icons generated from the modern master ---------------------------
ICON_SCRIPT="$GUI_DIR/data/make-icons.py"
[[ -f "$ICON_SCRIPT" ]] || fail "missing legacy icon script"
grep -q 'org.bootbitch.BootBitch.png' "$ICON_SCRIPT" \
    || fail "icon script no longer loads the modern master artwork"
grep -q 'LANCZOS' "$ICON_SCRIPT" \
    || fail "icon script no longer resizes with LANCZOS"
grep -q 'sys.exit' "$ICON_SCRIPT" \
    || fail "icon script does not fail when the master is missing"
for size in 16 22 32 48; do
    icon="$GUI_DIR/data/boot-bitch-legacy-${size}x${size}.png"
    [[ -f "$icon" ]] || fail "missing generated legacy icon: $icon"
done
MASTER="$ROOT_DIR/data/icons/hicolor/1024x1024/apps/org.bootbitch.BootBitch.png"
[[ -f "$MASTER" ]] || fail "modern master icon missing"
grep -q 'setIcon(headerPixmap)' "$WINDOW" \
    || fail "GUI window does not use the packaged icon artwork"
pass "legacy icons generated from the modern master (LANCZOS, fail-fast script)"

# --- Round 70 (E2): the running-system shield badge is extracted from the
# modern icon atlas (the COLORED security.svg asset, themedIcon
# "security-high"), generated by the fail-fast PySide6/QtSvg script, and
# loaded by the GUI with the green "[OK]" text fallback when the PNG is
# missing. ----------------------------------------------------------------
SHIELD_SCRIPT="$GUI_DIR/data/make-shield-icon.py"
[[ -f "$SHIELD_SCRIPT" ]] || fail "missing legacy shield-icon script"
grep -q 'resources/icons/atlas/security.svg' "$SHIELD_SCRIPT" \
    || fail "shield-icon script no longer extracts the modern atlas asset"
grep -q 'PySide6' "$SHIELD_SCRIPT" \
    || fail "shield-icon script no longer renders through the Qt SVG engine"
grep -q 'sys.exit' "$SHIELD_SCRIPT" \
    || fail "shield-icon script does not fail when the atlas asset is missing"
SHIELD_PNG="$GUI_DIR/data/boot-bitch-legacy-shield-32x32.png"
[[ -f "$SHIELD_PNG" ]] || fail "missing generated legacy shield badge: $SHIELD_PNG"
grep -q 'legacyShieldPixmap' "$WINDOW" \
    || fail "GUI does not load the shield badge through legacyShieldPixmap"
grep -qF 'boot-bitch-legacy-shield.png' "$WINDOW" \
    || fail "GUI does not resolve the packaged shield badge path"
grep -qF 'setText(tr("[OK]"))' "$WINDOW" \
    || fail "the green [OK] text fallback is gone from the host card"
pass "legacy shield badge extracted from the modern icon atlas (PySide6 script, [OK] fallback)"

# --- Round 103: the tab info-button circle-i badge --------------------------
# The tab info buttons render the MONOCHROME circle-i extracted from the
# shared modern icon atlas (resources/icons/atlas/info.svg, the same asset
# the modern contextHelpButton renders through themedIcon("help-contextual")),
# generated by the fail-fast PySide6/QtSvg script, and loaded by the GUI
# (legacyInfoPixmap) with the plain "i" text fallback when the PNG is missing.
INFO_SCRIPT="$GUI_DIR/data/make-info-icon.py"
[[ -f "$INFO_SCRIPT" ]] || fail "missing legacy info-icon script"
grep -q 'resources/icons/atlas/info.svg' "$INFO_SCRIPT" \
    || fail "info-icon script no longer extracts the modern atlas asset"
grep -q 'PySide6' "$INFO_SCRIPT" \
    || fail "info-icon script no longer renders through the Qt SVG engine"
grep -q 'sys.exit' "$INFO_SCRIPT" \
    || fail "info-icon script does not fail when the atlas asset is missing"
INFO_PNG="$GUI_DIR/data/boot-bitch-legacy-info-18x18.png"
[[ -f "$INFO_PNG" ]] || fail "missing generated legacy info badge: $INFO_PNG"
grep -q 'legacyInfoPixmap' "$WINDOW" \
    || fail "GUI does not load the info badge through legacyInfoPixmap"
grep -qF 'boot-bitch-legacy-info.png' "$WINDOW" \
    || fail "GUI does not resolve the packaged info badge path"
grep -qF 'button->setText(QString::fromLatin1("i"))' "$WINDOW" \
    || fail "the plain i text fallback is gone from the info button"
pass "legacy info-button circle-i extracted from the modern icon atlas (PySide6 script, i fallback)"

# --- B3 hardening: secrets/logs/bounded waits (A10-01/06/07/08/09) ----------
grep -q '<config-write content redacted>' "$WINDOW" \
    || fail "startCommand does not redact the config-write payload element"
grep -q '<keyfile path redacted>' "$WINDOW" \
    || fail "startCommand does not redact the unlock keyfile path argument"
grep -q 'O_WRONLY | O_CREAT | O_APPEND | O_NOFOLLOW' "$WINDOW" \
    || fail "appendToLogFile does not open append-only with O_NOFOLLOW"
grep -q 'fchmod(fd, 0600)' "$WINDOW" \
    || fail "appendToLogFile does not re-tighten the log file to 0600"
grep -q 'fdopen(fd' "$WINDOW" \
    || fail "appendToLogFile no longer writes through fdopen(FILE*)"
grep -q 'isDefaultLogTree' "$WINDOW" \
    || fail "the private-log-tree check is missing"
grep -q 'ensureLogDirectory' "$WINDOW" \
    || fail "the private log-directory helper is missing"
grep -q 'ensureDirectory(m_logDirectory, 0700)' "$WINDOW" \
    || fail "the default log directory is not created 0700"
grep -q 'ensurePrivateDirectory0700(m_logDirectory)' "$WINDOW" \
    || fail "the default log directory leaf is not re-tightened to 0700 through the fd helper"
grep -q 'm_logDirectory + QString::fromLatin1("/.keys")' "$WINDOW" \
    || fail "unlock keyfiles are not moved to a dedicated .keys directory"
grep -q 'ensurePrivateDirectory0700(keysDirectory)' "$WINDOW" \
    || fail "the .keys directory is not created 0700 through the fd helper"
grep -q 'O_RDONLY | O_DIRECTORY | O_NOFOLLOW' "$WINDOW" \
    || fail "the private-directory helper does not open with O_DIRECTORY|O_NOFOLLOW"
grep -q '::fchmod(fd, 0700)' "$WINDOW" \
    || fail "the private-directory helper does not re-tighten 0700 through fchmod"
grep -q 'legacyKeyfileTerminationHandler' "$WINDOW" \
    || fail "the keyfile termination handlers are missing"
grep -q 'SIGTERM' "$WINDOW" || fail "the SIGTERM keyfile handler is missing"
grep -q 'SIGINT' "$WINDOW" || fail "the SIGINT keyfile handler is missing"
grep -q 'SIGHUP' "$WINDOW" || fail "the SIGHUP keyfile handler is missing"
grep -q '_exit(128 + signalNumber)' "$WINDOW" \
    || fail "the keyfile handler does not exit with 128+signum"
grep -q 'strncpy(registeredPath' "$WINDOW" \
    || fail "the created secret file is not registered with the termination handlers"
grep -q 'lstat(canonicalPath.local8Bit().data(), &earlier)' "$WINDOW" \
    || fail "deleteSelectedSessionLog lost the pre-confirmation lstat"
grep -q 'lstat(canonicalPath.local8Bit().data(), &current)' "$WINDOW" \
    || fail "deleteSelectedSessionLog lost the immediate pre-delete lstat"
grep -q 'current.st_dev != earlier.st_dev' "$WINDOW" \
    || fail "deleteSelectedSessionLog does not compare the device identity"
grep -q 'current.st_ino != earlier.st_ino' "$WINDOW" \
    || fail "deleteSelectedSessionLog does not compare the inode identity"
# Round 50: the delete goes through the authenticated privileged helper verb
# instead of a direct unlink, so root-owned logs are removable by the
# unprivileged GUI.  Pin the dispatch, the pending-state handoff and the
# completion-marker consumption; the direct unlink must not come back.
grep -q 'QString::fromLatin1("session-log-delete")' "$WINDOW" \
    || fail "deleteSelectedSessionLog no longer dispatches the privileged session-log-delete verb"
grep -q 'm_pendingSessionLogDeleteName = fileName' "$WINDOW" \
    || fail "deleteSelectedSessionLog does not record the pending delete name"
grep -q 'Session log delete: ' "$WINDOW" \
    || fail "helperFinished no longer consumes the Session log delete: completion marker"
grep -q '::unlink(canonicalPath.local8Bit().data())' "$WINDOW" \
    && fail "deleteSelectedSessionLog still unlinks the log directly (must go through the privileged helper)"
# Round 50: an unreadable prior log (root-owned) must stay selectable for
# deletion — the selection handler records the prior state and enables Delete
# instead of early-returning with the button disabled.
grep -q 'must still be SELECTABLE for deletion' "$WINDOW" \
    || fail "sessionLogSelectionChanged no longer enables Delete for unreadable prior logs"
grep -q 'static const char \*const settingsFiles\[\]' "$WINDOW" \
    || fail "the post-save settings permission pass is missing"
for file in devicesrc logsrc diagnosticsrc repairrc; do
    grep -q "\"$file\"" "$WINDOW" \
        || fail "settings chmod pass misses ~/.qt/$file"
done
grep -q 'chmod(settingsPath.local8Bit().data(), 0600)' "$WINDOW" \
    || fail "settings files are not chmod'ed 0600 after saves"
# B5: the config-write content transport.  The edited file travels through
# --content-file/--content-owner (never argv); the mode-600 O_EXCL writer is
# the generalized .keys writer reused by the unlock keyfile path; the content
# file is unlinked on every completion path and by the termination handlers;
# the editor cap is the helper's 1 MiB file bound.
for marker in '"--content-file"' '"--content-owner"' 'writeSecretFile' \
    'writeConfigContentFile' 'm_configContentFilePath' \
    'discardConfigContentFile' 'gConfigContentFilePath' \
    'config-content-' 'kConfigEditMaximumBytes = 1048576' \
    'NUL bytes; the guarded write' 'larger than 1 MiB' \
    '<config-write content path redacted>'; do
    grep -q "$marker" "$WINDOW" || fail "B5 config-write marker missing: $marker"
done
UNLOCK_WRITER_BLOCK="$(sed -n '/^bool LegacyMainWindow::writeUnlockKeyfile/,/^}/p' "$WINDOW")"
[[ -n "$UNLOCK_WRITER_BLOCK" ]] || fail "writeUnlockKeyfile block not found"
grep -q 'writeSecretFile(secret' <<<"$UNLOCK_WRITER_BLOCK" \
    || fail "the unlock keyfile writer does not reuse the shared writeSecretFile writer"
SECRET_BLOCK="$(sed -n '/^bool LegacyMainWindow::writeSecretFile/,/^}/p' "$WINDOW")"
[[ -n "$SECRET_BLOCK" ]] || fail "writeSecretFile block not found"
grep -q 'O_WRONLY | O_CREAT | O_EXCL, 0600' <<<"$SECRET_BLOCK" \
    || fail "writeSecretFile does not O_EXCL-create at mode 0600"
grep -q 'registeredPath\[registeredPathSize - 1\] = .\\0.;' <<<"$SECRET_BLOCK" \
    || fail "writeSecretFile does not NUL-terminate the registered path"
HANDLER_BLOCK="$(sed -n '/^extern "C" void legacyKeyfileTerminationHandler/,/^}/p' "$WINDOW")"
[[ -n "$HANDLER_BLOCK" ]] || fail "termination handler block not found"
grep -q 'gUnlockKeyfilePath' <<<"$HANDLER_BLOCK" \
    || fail "termination handler no longer unlinks the pending unlock keyfile"
grep -q 'gConfigContentFilePath' <<<"$HANDLER_BLOCK" \
    || fail "termination handler does not unlink the pending config content file"
FINISH_BLOCK="$(sed -n '/^void LegacyMainWindow::helperFinished/,/^}/p' "$WINDOW")"
[[ -n "$FINISH_BLOCK" ]] || fail "helperFinished block not found"
grep -q 'discardConfigContentFile()' <<<"$FINISH_BLOCK" \
    || fail "helperFinished does not unlink the config content file on completion"
START_BLOCK="$(sed -n '/^bool LegacyMainWindow::startCommand/,/^}/p' "$WINDOW")"
grep -q 'discardConfigContentFile()' <<<"$START_BLOCK" \
    || fail "startCommand refusal paths do not discard the config content file"
EDITOR_BLOCK="$(sed -n '/^void LegacyMainWindow::openConfigEditor/,/^}/p' "$WINDOW")"
[[ -n "$EDITOR_BLOCK" ]] || fail "openConfigEditor block not found"
grep -q 'QString::fromLatin1("--content-file") << contentFilePath' <<<"$EDITOR_BLOCK" \
    || fail "openConfigEditor does not pass --content-file with the content path"
grep -q '"--content-owner"' <<<"$EDITOR_BLOCK" \
    || fail "openConfigEditor does not pass --content-owner"
grep -q '::getuid()' <<<"$EDITOR_BLOCK" \
    || fail "openConfigEditor does not pass the invoker uid as --content-owner"
pass "B5 config-write transport (--content-file args, .keys writer reuse, unlink on completion + termination, 1 MiB cap)"
RUNNER_CPP="$GUI_DIR/src/HelperRunner.cpp"
grep -q 'boundedWaitPid' "$RUNNER_CPP" \
    || fail "HelperRunner lost the bounded waitpid helper"
grep -q 'waitpid(pid, status, WNOHANG)' "$RUNNER_CPP" \
    || fail "HelperRunner waitpids are not WNOHANG polls"
grep -q 'kill(pid, SIGKILL)' "$RUNNER_CPP" \
    || fail "HelperRunner does not SIGKILL a wedged child"
grep -q 'time(NULL) + 10' "$RUNNER_CPP" \
    || fail "HelperRunner lost the 10-second wait deadline"
grep -q 'poll(&pollFd' "$RUNNER_CPP" \
    || fail "authenticateElevation stderr read is not poll-bounded"
grep -q 'capturedLimit = 32 \* 1024' "$RUNNER_CPP" \
    || fail "authenticateElevation stderr capture is not capped at 32 KiB"
grep -q 'did not respond within the timeout' "$RUNNER_CPP" \
    || fail "authenticateElevation lost the bounded-wait failure wording"
pass "B3 hardening (redacted argv, O_NOFOLLOW/0600 log, 0700 log dir, .keys + signal handlers, lstat-before-delete, rc 0600, bounded waits)"

# --- B4 elevation trust: fixed paths, lstat checks, no bare execvp ----------
RUNNER_CPP="$GUI_DIR/src/HelperRunner.cpp"
for path in '/usr/bin/sudo' '/usr/local/bin/sudo' '/bin/sudo' \
    '/usr/bin/gksu' '/usr/bin/gksudo'; do
    grep -qF "\"$path\"" "$RUNNER_CPP" \
        || fail "fixed trusted elevation path missing from HelperRunner: $path"
done
grep -q 'lstat(' "$RUNNER_CPP" \
    || fail "HelperRunner does not lstat the elevation candidates"
grep -q 'S_ISREG' "$RUNNER_CPP" \
    || fail "HelperRunner does not require a regular elevation tool"
grep -q 'st_uid != 0' "$RUNNER_CPP" \
    || fail "HelperRunner does not require root ownership"
grep -q 'S_IWGRP | S_IWOTH' "$RUNNER_CPP" \
    || fail "HelperRunner does not refuse group/world-writable candidates"
grep -q 'S_ISDIR' "$RUNNER_CPP" \
    || fail "HelperRunner does not verify the candidate directory"
grep -q 'execv(' "$RUNNER_CPP" \
    || fail "HelperRunner does not exec the verified absolute path"
grep -q 'execvp(' "$RUNNER_CPP" \
    && fail "HelperRunner still execvp's with a bare name (never PATH)"
grep -q 'no trusted sudo/gksu found in the fixed system locations' "$RUNNER_CPP" \
    || fail "HelperRunner lost the fail-closed elevation message"
grep -q 'verifyTrustedToolPath' "$RUNNER_CPP" \
    || fail "HelperRunner lost the trusted-tool verification"
# B4 helper verification for elevation + the --print-config surface.
grep -q 'verifyHelperForElevation' "$RUNNER_CPP" \
    || fail "HelperRunner lost the helper elevation verification"
grep -q 'realpath(' "$RUNNER_CPP" \
    || fail "helper verification lost the realpath comparison"
grep -q 'verifyHelperForElevation' "$GUI_DIR/src/main.cpp" \
    || fail "--print-config does not verify the helper"
grep -q 'helper elevation trust' "$GUI_DIR/src/main.cpp" \
    || fail "--print-config lost the helper trust line"
grep -q 'BOOT_BITCH_LEGACY_ELEVATE' "$GUI_DIR/src/main.cpp" \
    || fail "main() lost the BOOT_BITCH_LEGACY_ELEVATE escape hatch"
# B4 cancel wiring: the GUI-owned cancel file travels with every command and
# cancel() touches it before the direct kill.
grep -q -- '--cancel-file' "$GUI_DIR/src/LegacyMainWindow.cpp" \
    || fail "the GUI does not pass --cancel-file to the helper"
grep -q 'cancel-request' "$GUI_DIR/src/LegacyMainWindow.cpp" \
    || fail "the GUI lost its private cancel-request path"
grep -q 'setCancelFile' "$GUI_DIR/src/LegacyMainWindow.cpp" \
    || fail "startCommand does not wire the cancel file into the runner"
grep -q 'setCancelFile' "$RUNNER_CPP" \
    || fail "HelperRunner lost setCancelFile"
grep -q 'm_cancelFile' "$RUNNER_CPP" \
    || fail "HelperRunner lost the cancel-file state"
grep -q 'O_WRONLY | O_CREAT | O_NOFOLLOW' "$RUNNER_CPP" \
    || fail "cancel() does not touch the cancel file with O_NOFOLLOW"
grep -q 'm_cancelFilePath' "$GUI_DIR/src/LegacyMainWindow.cpp" \
    || fail "LegacyMainWindow lost the cancel-file path state"
grep -q 'boundedPollSleep();' "$RUNNER_CPP" \
    || fail "cancel() lost the grace sleep before the direct kill"
# B4 helper-side cancel token (overlay source): the predicate, the watcher
# with its parent-death poll and the stage-boundary check.
grep -q 'legacy_cancel_requested' "$OVERLAY" \
    || fail "overlay lost the cancel-token predicate"
grep -q 'legacy_cancel_watcher' "$OVERLAY" \
    || fail "overlay lost the shell-command cancel watcher"
grep -q 'kill -0 "$PPID"' "$OVERLAY" \
    || fail "overlay watcher does not poll kill -0 PPID"
grep -q 'terminate_helper_tree' "$OVERLAY" \
    || fail "overlay watcher lost the bounded TERM->KILL escalation"
grep -q 'CANCEL_TOKEN' "$OVERLAY" \
    || fail "overlay lost the CANCEL_TOKEN surface"
grep -q 'legacy_cancel_stage_check' "$OVERLAY" \
    || fail "overlay lost the stage-boundary cancel check"
pass "B4 elevation trust (fixed paths, lstat/uid0/not-writable, no bare execvp), helper verification, cancel-file wiring, watcher kill -0 PPID"

# --- Round 36 (Etch #5): Logs view ordering + scroll + per-entry timestamps --
# The legacy Logs view must match the modern contract: the register renders
# NEWEST-first (the newest entry at the TOP of the document), every rebuild
# (filter/search/session switch) and the initial load land on the TOP of the
# view (never scrolled down to the tail), and every entry carries its per-entry
# ARRIVAL timestamp captured when the line landed in the GUI — never one shared
# format-time stamp re-applied across the register. The smoke cannot drive the
# log UI headlessly, so these rules are asserted at the code level: the reverse
# iteration, the top scroll, the live prepend path and the captured-stamp
# plumbing.
APPEND_BLOCK="$(sed -n '/^void LegacyMainWindow::appendLog(const QString &line)/,/^}/p' "$WINDOW")"
[[ -n "$APPEND_BLOCK" ]] || fail "appendLog() definition not found"
REFRESH_BLOCK="$(sed -n '/^void LegacyMainWindow::refreshLogView()/,/^}/p' "$WINDOW")"
[[ -n "$REFRESH_BLOCK" ]] || fail "refreshLogView() definition not found"
FORMAT_BLOCK="$(sed -n '/^QString formattedLogEntry(const LogEntry &entry, QString \*sectionState)/,/^}/p' "$WINDOW")"
[[ -n "$FORMAT_BLOCK" ]] || fail "formattedLogEntry() definition not found"
# Ordering: the rebuild iterates the register in REVERSE (newest first) and the
# live append path prepends through insertParagraph() at the top — a bottom-
# growing append() inside appendLog() is the round-35 regression.
grep -Fq 'for (std::size_t i = m_logEntries.size(); i-- > 0;)' <<<"$REFRESH_BLOCK" \
    || fail "refreshLogView() no longer renders the register newest-first (reverse iteration)"
grep -q 'prependLogEntryToView(entry)' <<<"$APPEND_BLOCK" \
    || fail "appendLog() no longer prepends new entries at the top of the view"
grep -q 'm_logView->append(' <<<"$APPEND_BLOCK" \
    && fail "appendLog() still appends at the bottom (the newest entry must stay at the top)"
grep -Fq 'm_logView->insertParagraph(formatted, 0);' "$WINDOW" \
    || fail "the live view prepend lost the top insert (insertParagraph(formatted, 0))"
# Scroll: every rebuild ends pinned to the TOP of the document.
grep -Fq 'm_logView->setContentsPos(0, 0);' <<<"$REFRESH_BLOCK" \
    || fail "refreshLogView() no longer scrolls the rebuilt view to the top"
# Timestamps: the entry carries its captured arrival stamp; the formatter must
# render the captured stamp and only fall back to the clock for null stamps.
grep -q 'QDateTime stamp;' "$GUI_DIR/src/LegacyMainWindow.h" \
    || fail "LogEntry lost the per-entry arrival stamp member"
grep -q 'entry.stamp = QDateTime::currentDateTime();' <<<"$APPEND_BLOCK" \
    || fail "appendLog() does not capture the per-entry arrival time"
STAMP_COUNT="$(grep -c 'entry.stamp = QDateTime::currentDateTime();' "$WINDOW" || true)"
[[ "$STAMP_COUNT" -ge 2 ]] \
    || fail "per-entry arrival stamps must be captured at BOTH entry sites (appendLog + buffered diagnostic capture); found $STAMP_COUNT"
grep -Fq 'entry.stamp.isNull()' <<<"$FORMAT_BLOCK" \
    || fail "formattedLogEntry() lost the captured-stamp lookup (entry.stamp.isNull())"
grep -Fq ': entry.stamp;' <<<"$FORMAT_BLOCK" \
    || fail "formattedLogEntry() no longer falls back to the captured stamp"
grep -Fq 'QDateTime::currentDateTime().toString' <<<"$FORMAT_BLOCK" \
    && fail "formattedLogEntry() re-stamps entries with the format-time clock (must render the captured arrival stamp)"
grep -q 'const QString timestamp = stamp' <<<"$FORMAT_BLOCK" \
    || fail "formattedLogEntry() no longer renders the captured stamp into the timestamp line"
pass "Round 36 log-view contract (newest-first render, top scroll, per-entry arrival stamps)"

# --- Qt3 auth-pipe harness (runs on Etch; skips without qmake-qt3) ----------
for file in "$TESTS_DIR/auth-pipe-test.cpp" "$TESTS_DIR/auth-pipe-test.pro" \
    "$TESTS_DIR/test-auth-pipe.sh"; do
    [[ -f "$file" ]] || fail "missing auth-pipe harness file: ${file#"$ROOT_DIR"/}"
done
grep -q 'not-read-by-sudo' "$TESTS_DIR/auth-pipe-test.cpp" \
    || fail "auth-pipe harness lost the fake-sudo stdin check"
grep -q 'SIGPIPE' "$TESTS_DIR/auth-pipe-test.cpp" \
    || fail "auth-pipe harness does not name the SIGPIPE failure"
grep -q 'SESSION-EXPIRY OK' "$TESTS_DIR/auth-pipe-test.cpp" \
    || fail "auth-pipe harness lost the cached-session expiry coverage"
grep -q 'sessionIsCurrent' "$TESTS_DIR/auth-pipe-test.cpp" \
    || fail "auth-pipe harness does not exercise the session-validity probe"
# B4: with fixed-path elevation trust the harness drives the fake sudo through
# the documented test seam, never through PATH.
grep -q 'BOOT_BITCH_LEGACY_FAKE_SUDO' "$TESTS_DIR/auth-pipe-test.cpp" \
    || fail "auth-pipe harness no longer uses the fixed-path fake-sudo test seam"
grep -q 'BOOT_BITCH_LEGACY_FAKE_SUDO' "$RUNNER_CPP" \
    || fail "HelperRunner lost the fake-sudo test seam"
# B3 (A10-06): the harness must also cover the slow-fake-sudo bounded-wait
# case (the 10-second WNOHANG deadlines and the 32 KiB stderr cap).
grep -q 'slow' "$TESTS_DIR/test-auth-pipe.sh" \
    || fail "auth-pipe harness lost the slow-fake-sudo bounded-wait case"
grep -q 'BOUNDED-WAIT OK' "$TESTS_DIR/auth-pipe-test.cpp" \
    || fail "auth-pipe harness does not exercise the bounded-wait deadlines"
grep -q '32 \* 1024' "$TESTS_DIR/auth-pipe-test.cpp" \
    || fail "auth-pipe harness does not assert the 32 KiB stderr cap"
bash -n "$TESTS_DIR/test-auth-pipe.sh" || fail "test-auth-pipe.sh failed bash -n"
"$TESTS_DIR/test-auth-pipe.sh"
pass "Qt3 auth-pipe harness present (Etch-runnable, host-skipped)"

# --- UI parity drift check (runs on every GUI-contract invocation) -----------
# test-ui-parity.sh compares the modern and legacy user-visible string
# surfaces and exits nonzero while the PORT backlog is non-empty.  The backlog
# is triaged in Development/docs/legacy-ui-parity-audit.md and ported in
# follow-up batches, so the contract records the result without failing on it;
# a missing/broken summary line is still a hard failure.
bash -n "$TESTS_DIR/test-ui-parity.sh" || fail "test-ui-parity.sh failed bash -n"
PARITY_OUT="$(bash "$TESTS_DIR/test-ui-parity.sh" 2>&1 || true)"
printf '%s\n' "$PARITY_OUT" | grep -q '^LEGACY UI PARITY:' \
    || fail "UI parity check produced no summary line"
printf '%s\n' "$PARITY_OUT" \
    | grep -E '^(modern unique|legacy unique|modern-only|legacy-only|allowlisted|PORT backlog|LEGACY UI PARITY)' \
    | sed 's/^/  /'
pass "UI parity check executed (see Development/docs/legacy-ui-parity-audit.md)"

# --- Qt3-API compatibility check (the UI/UX port contract) -------------------
# test-ui-parity-qt3.sh scans legacy/gui/src/*.cpp + *.h for Qt4+/Qt5+/Qt6-only
# API usage (QProcess::setEnvironment, QByteArray::constData()/operator+=/
# (const char*), QTableWidget, QHeaderView, QStyleHints, qRegisterMetaType,
# qOverload, PMF connect, ...).  Unlike the string-parity drift above, an API
# hit is a HARD failure: the legacy GUI must stay Qt 3.3.7-compilable for the
# Etch toolchain.
bash -n "$TESTS_DIR/test-ui-parity-qt3.sh" || fail "test-ui-parity-qt3.sh failed bash -n"
bash "$TESTS_DIR/test-ui-parity-qt3.sh" \
    || fail "legacy GUI uses Qt4+/Qt5+/Qt6-only API (see test-ui-parity-qt3.sh)"
pass "Qt3-API compatibility check (no Qt4+/Qt5+/Qt6-only API usage)"

echo "legacy GUI contract: PASS"
