// Shared fixtures and helpers for the boot-bitch-ui-tests read-only
// regression suite.  These were moved out of MainWindowUiTest.cpp so the
// 895 KB suite can compile as several parallel translation units; every
// helper stays header-defined (inline) because the QtTest QVERIFY/QCOMPARE
// macros return from the calling test function.
#ifndef BOOT_BITCH_UI_TEST_HELPERS_H
#define BOOT_BITCH_UI_TEST_HELPERS_H

// MainWindow.h pulls in QFileDialog (through <filesystem>/<sstream>); include
// it before the private-access override so the standard headers are not
// rewritten with "private" redefined.
#include <QFileDialog>

#define private public
#include "MainWindow.h"
#undef private

#include <QApplication>
#include <QAbstractButton>
#include <QClipboard>
#include <QCheckBox>
#include <QColor>
#include <QComboBox>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDialog>
#include <QDialogButtonBox>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QGuiApplication>
#include <QInputDialog>
#include <QLayout>
#include <QFileDialog>
#include <QFileSystemModel>
#include <QGroupBox>
#include <QHeaderView>
#include <QListWidget>
#include <QLineEdit>
#include <QLabel>
#include <QMessageBox>
#include <QMetaType>
#include <QPalette>
#include <QPlainTextEdit>
#include <QProcess>
#include <QProgressBar>
#include <QPushButton>
#include <QRegularExpression>
#include <QScrollArea>
#include <QScrollBar>
#include <QSettings>
#include <QSplitter>
#include <QStackedWidget>
#include <QStatusBar>
#include <QStyleOptionViewItem>
#include <QStyleHints>
#include <QTabWidget>
#include <QTabBar>
#include <QTableWidget>
#include <QTemporaryDir>
#include <QTextBlock>
#include <QTextDocument>
#include <QTextFragment>
#include <QTextLayout>
#include <QTextStream>
#include <QTimer>
#include <QTreeWidget>
#include <QToolButton>
#include <QUrl>
#include <QtTest>

#ifdef BOOT_BITCH_HAVE_DBUS
#include <QDBusVariant>
#endif

#include <algorithm>
#include <limits>

#ifdef Q_OS_UNIX
#include <unistd.h>
#endif


namespace UiTestDetail {

inline QPushButton *buttonWithText(MainWindow &window, const QString &text)
{
    for (QPushButton *button : window.findChildren<QPushButton *>()) {
        if (button->text() == text) {
            return button;
        }
    }
    return nullptr;
}

inline void prepareRepairScope(MainWindow &window, bool host = false)
{
    DeviceNode component;
    component.path = host ? QStringLiteral("/dev/test-host-root") : QStringLiteral("/dev/test-root");
    component.type = QStringLiteral("part");
    component.fileSystem = QStringLiteral("ext4");
    component.linuxCapableFileSystem = true;
    component.installedLinux = true;
    component.protectedDevice = host;
    DeviceNode disk;
    disk.path = host ? QStringLiteral("/dev/test-host") : QStringLiteral("/dev/test-system");
    disk.type = QStringLiteral("disk");
    disk.protectedDevice = host;
    disk.children.append(component);
    window.m_deviceIndex.insert(disk.path, disk);
    window.m_deviceIndex.insert(component.path, component);
    window.m_hostMaintenanceMode = host;
    if (host) {
        window.m_hostPrimaryPath = disk.path;
        window.m_hostPrimaryComponentPath = component.path;
    } else {
        window.m_previewTargetPath = disk.path;
        window.m_previewTargetComponentPath = component.path;
        window.m_targetDiagnosticCacheIdentity = window.currentTargetDiagnosticCacheIdentity();
    }
}

// Enters the explicit running-host maintenance scope the way the real UI does.
// The Diagnostics scope is derived from the Systems state, so setting Host
// Maintenance active is what switches diagnostics to Running Host. Tests that
// exercise host diagnostics must establish this state first; the production
// transitions are exercised separately through the real
// selectHostForMaintenance()/exitHostMaintenanceMode() handlers.
inline void enterHostDiagnosticScope(MainWindow &window)
{
    window.m_hostMaintenanceMode = true;
    window.updateTargetLabels();
}

inline QTreeWidgetItem *repairItem(MainWindow &window, const QString &key)
{
    for (int row = 0; row < window.m_repairToolTree->topLevelItemCount(); ++row) {
        auto *item = window.m_repairToolTree->topLevelItem(row);
        if (item->data(0, Qt::UserRole).toString() == key) {
            return item;
        }
    }
    return nullptr;
}

// Collects the visible text of every Full Repair plan stage row on the Repair
// tab. The plan stages now live in a ResponsiveColumnsLayout of PlanStageRow
// widgets (icon + wrapping label) rather than a QListWidget, so this walks the
// layout's items and reads each row's text label.
inline QStringList fullRepairPlanStageTexts(MainWindow &window)
{
    QStringList texts;
    if (!window.m_fullRepairStageList) {
        return texts;
    }
    QLayout *layout = window.m_fullRepairStageList->layout();
    for (int index = 0; layout && index < layout->count(); ++index) {
        QLayoutItem *item = layout->itemAt(index);
        QWidget *row = item ? item->widget() : nullptr;
        if (!row) {
            continue;
        }
        const auto labels = row->findChildren<QLabel *>();
        for (QLabel *label : labels) {
            if (!label->text().isEmpty()) {
                texts.append(label->text());
                break;
            }
        }
    }
    return texts;
}

// Add and select a top-level drive row so the scope-confirmation handlers can
// read it exactly like a user selection in the device tree.
inline QTreeWidgetItem *selectTopLevelDisk(MainWindow &window, const QString &diskPath)
{
    window.m_deviceTree->clearSelection();
    auto *item = new QTreeWidgetItem(window.m_deviceTree);
    item->setData(0, Qt::UserRole, diskPath);
    window.m_deviceTree->setCurrentItem(item);
    item->setSelected(true);
    return item;
}

inline QString capabilityEvidence(bool arch, bool dkms)
{
    return QStringLiteral("Distribution family: %1\n"
                          "Package manager backend: %2\n"
                          "Package manager backends: %2\n"
                          "Service manager: systemd\n"
                          "Initramfs backend: %3\n"
                          "Bootloader backend: grub\n"
                          "Repair tool validate: available\n"
                          "Repair tool dpkg: %4\n"
                          "Repair tool fixbroken: available\n"
                          "Repair tool aptupdate: %5\n"
                          "Repair tool upgrade: available\n"
                          "Repair tool dkms: %6\n"
                          "Repair tool display: unavailable|No display manager installed\n"
                          "Repair tool gpu: available\n"
                          "Repair tool initramfs: available\n"
                          "Repair tool efi: available\n"
                          "Repair tool grub: available\n"
                          "Repair tool bootstack: available\n"
                          "Repair tool kernels: available\n")
        .arg(arch ? QStringLiteral("arch") : QStringLiteral("debian"),
             arch ? QStringLiteral("pacman") : QStringLiteral("apt/dpkg"),
             arch ? QStringLiteral("mkinitcpio") : QStringLiteral("initramfs-tools"),
             arch ? QStringLiteral("unavailable|Arch has no dpkg database") : QStringLiteral("available"),
             arch ? QStringLiteral("unavailable|Arch refuses metadata-only transactions") : QStringLiteral("available"),
             dkms ? QStringLiteral("available") : QStringLiteral("unavailable|DKMS is not installed"));
}

// The same capability evidence with the display-manager tool available so the
// scoped-invalidation tests can dispatch the display repair.
inline QString capabilityEvidenceWithDisplay(bool arch, bool dkms)
{
    QString evidence = capabilityEvidence(arch, dkms);
    evidence.replace(QStringLiteral("Repair tool display: unavailable|No display manager installed"),
                     QStringLiteral("Repair tool display: available"));
    return evidence;
}

inline void cacheRepairEvidence(MainWindow &window, const QString &evidence)
{
    // Injected evidence is fresh by definition: clear the scoped invalidation
    // markers so a test that re-caches does not keep a previous repair's
    // stale bookkeeping.
    window.m_targetDiagnosticsStaleSections.clear();
    window.m_hostDiagnosticsStaleSections.clear();
    auto &cache = window.m_hostMaintenanceMode ? window.m_hostDiagnosticCache : window.m_targetDiagnosticCache;
    cache.clear();
    // Mirror the production split: the `Repair tool <key>` gating contract is
    // cached under the dedicated capabilities entry, which the capability gate
    // reads exclusively.
    cache.insert(QStringLiteral("capabilities"), evidence);
    for (const QString &key : {QStringLiteral("report"), QStringLiteral("environment"),
                              QStringLiteral("backend"), QStringLiteral("filesystem"),
                              QStringLiteral("kernel"), QStringLiteral("grub"), QStringLiteral("uki"),
                              QStringLiteral("display"), QStringLiteral("boot"),
                              QStringLiteral("boot-evidence")}) {
        cache.insert(key, QStringLiteral("Diagnostic: %1\n%2").arg(key, evidence));
    }
    // Round 14: mirror the production flow as well — a successful diagnostic
    // run seeds/refreshes the session-persistent per-scope wording state
    // (absorbWordingEvidence), and the dynamic wording consumers (module-build
    // labels, backend-specific descriptions, shell hints) read that pinned
    // state.  Injecting the cache directly must therefore seed the wording
    // state too, or a test that caches akms/alpine evidence keeps seeing the
    // generic "DKMS" label.
    window.absorbWordingEvidence(window.m_hostMaintenanceMode);
}

// Configure a target-scope window for a file-system-only Full Repair plan with
// the filesystem capability available and every other stage unchecked.
inline void prepareFilesystemPlan(MainWindow &window)
{
    prepareRepairScope(window);
    window.m_snapshotPreloadScheduled = true;
    window.m_autoRefreshDiagnostics->setChecked(false);
    QString evidence = capabilityEvidence(false, true);
    evidence += QStringLiteral("Repair tool filesystem: available\n");
    cacheRepairEvidence(window, evidence);
    // Apply the scope's availability to the widgets first: the presentation
    // pass restores the saved preferences, so the explicit setChecked calls
    // below emit toggled and record the new preferences.
    window.updateFullRepairSummary();

    for (QCheckBox *toggle : {window.m_fullRepairDpkg, window.m_fullRepairBrokenPackages,
                              window.m_fullRepairAptUpdate,
                              window.m_fullRepairUpgrade, window.m_fullRepairDkms,
                              window.m_fullRepairDisplayManager, window.m_fullRepairInitramfs,
                              window.m_fullRepairEfi, window.m_fullRepairGrub}) {
        if (toggle) {
            toggle->setChecked(false);
        }
    }
    window.m_fullRepairFilesystem->setChecked(true);
    window.updateFullRepairSummary();
}

// Application-log refreshes are coalesced through a single-shot timer, so
// tests that assert on the rendered view must flush the pending refresh.
inline void flushLogRefresh(MainWindow &window)
{
    if (window.m_logRefreshTimer) {
        window.m_logRefreshTimer->stop();
    }
    window.refreshLogView();
}

// Decodes the ARG records of one captured privileged-session request. The
// capture is written by startFakePrivilegedSession().
inline QStringList capturedHelperArguments(const QString &capturePath)
{
    QFile file(capturePath);
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text)) {
        return QStringList();
    }
    const QStringList lines = QString::fromUtf8(file.readAll())
        .split(QLatin1Char('\n'), Qt::SkipEmptyParts);
    QStringList arguments;
    for (const QString &line : lines) {
        const QStringList fields = line.split(QLatin1Char('\t'));
        if (fields.size() >= 3 && fields.at(0) == QStringLiteral("ARG")) {
            arguments.append(QString::fromUtf8(QByteArray::fromBase64(fields.at(2).toLatin1())));
        }
    }
    return arguments;
}

// Starts a fake privileged-session process for the BOOT_BITCH_UI_TEST build.
// It records the six protocol records of one request (BEGIN, four ARG, END)
// into capturePath, then emits a canned response:
//   success   - one OUT line followed by DONE with exit code 0
//   aptfail   - a failed-fetch OUT line followed by DONE with exit code 100
//   truncated - one OUT line and an exit with no DONE record at all
//   prompt    - a delayed interactive-prompt abort with the helper's
//               non-interactive hint, followed by DONE with exit code 1
//   aptupgrade - the helper's distribution-disabled apt-upgrade mapping line
//               and a successful full-upgrade retry, followed by DONE 0
//   shellpromptsecret - a passphrase prompt; reads one ANSWER record
//   promptburst - two prompt records, the second arriving while the first
//                 dialog is open; reads two ANSWER records
//   promptbudget - seventeen sequential PROMPT records, one ANSWER read each
//     (the budget-boundary shape: the first sixteen are answered with
//     payloads, the seventeenth trips the PROMPT budget)
//   menupromptbudget - the G1 kernel-menu session shape: 16 rounds of a MENU
//     re-display followed by the dispatch CONFIRM PROMPT (32 records), one
//     ANSWER read each (the legitimate multi-round session class)
//   promptafterdone - DONE followed by a stray PROMPT; never expects an answer
//   promptslow - a delayed prompt and a short post-answer delay before DONE
//   bigout - one ~2.3 MiB OUT payload followed by DONE
//   repairprompt - consumes the full request record-by-record (any shape),
//     emits one CONFIRM PROMPT, reads one ANSWER record, then DONE 0
// The process is parented to the window so MainWindow owns its lifetime.
inline QProcess *startFakePrivilegedSession(MainWindow &window, const QString &capturePath,
                                     const QString &mode)
{
    auto *session = new QProcess(&window);
    const QString script = QStringLiteral(
        "capture=\"%1\"\n"
        // The repairprompt mode consumes the request records itself (any
        // request shape) BEFORE the shared `head -n 6` prefix below runs, so
        // its PROMPT/ANSWER exchange never depends on how many records the
        // request carries or on `head`'s pipe-buffer consumption.  The
        // records are read with plain reads (no `read -t`: /bin/sh is dash
        // here, which rejects the -t option), one line per record until the
        // END record, exactly like the production broker's input pump.
        "case \"%2\" in\n"
        "  repairprompt)\n"
        "    IFS= read -r begin || exit 9\n"
        "    printf '%s\\n' \"$begin\" >> \"$capture\"\n"
        "    id=$(printf '%s' \"$begin\" | cut -f2)\n"
        "    while IFS= read -r line; do\n"
        "      printf '%s\\n' \"$line\" >> \"$capture\"\n"
        "      case \"$line\" in END*) break ;; esac\n"
        "    done\n"
        "    promptb64=$(printf 'Continue? [y/N] ' | base64 | tr -d '\\n')\n"
        "    printf 'PROMPT\\t%s\\t%s\\n' \"$id\" \"$promptb64\"\n"
        "    IFS= read -r answer || exit 9\n"
        "    printf '%s\\n' \"$answer\" >> \"$capture\"\n"
        "    printf 'DONE\\t%s\\t0\\n' \"$id\"\n"
        "    exit 0\n"
        "    ;;\n"
        "esac\n"
        "head -n 6 > \"$capture\"\n"
        "id=$(head -n 1 \"$capture\" | cut -f2)\n"
        "case \"%2\" in\n"
        "  success) printf 'OUT\\t%s\\tmock host command output\\n' \"$id\"; printf 'DONE\\t%s\\t0\\n' \"$id\"; exit 0 ;;\n"
        "  aptfail) printf 'OUT\\t%s\\tTemporary failure resolving archive.example\\n' \"$id\"; printf 'DONE\\t%s\\t100\\n' \"$id\"; exit 100 ;;\n"
        "  truncated) printf 'OUT\\t%s\\tpartial helper output\\n' \"$id\"; exit 7 ;;\n"
        "  prompt) sleep 0.3; printf 'OUT\\t%s\\tIs this ok [y/N]: \\n' \"$id\"; "
        "printf 'OUT\\t%s\\tBoot Bitch: the command asked an interactive question; re-run it with the non-interactive flag, for example dnf update -y, apt-get -y upgrade or pacman --noconfirm -Syu.\\n' \"$id\"; "
        "printf 'DONE\\t%s\\t1\\n' \"$id\"; exit 1 ;;\n"
        "  aptupgrade) printf 'OUT\\t%s\\t[12:00:00] apt upgrade is disabled by this distribution; running '\\''apt full-upgrade'\\'' instead\\n' \"$id\"; "
        "printf 'OUT\\t%s\\tmock full-upgrade completed\\n' \"$id\"; printf 'DONE\\t%s\\t0\\n' \"$id\"; exit 0 ;;\n"
        "  shellprompt) promptb64=$(printf 'Continue? [Y/n] ' | base64 | tr -d '\\n'); "
        "printf 'OUT\\t%s\\tContinue? [Y/n] \\n' \"$id\"; "
        "printf 'PROMPT\\t%s\\t%s\\n' \"$id\" \"$promptb64\"; "
        "IFS= read -r answer; printf '%s\\n' \"$answer\" >> \"$capture\"; "
        "printf 'DONE\\t%s\\t0\\n' \"$id\"; exit 0 ;;\n"
        "  shellpromptsecret) promptb64=$(printf 'Please enter the LUKS passphrase: ' | base64 | tr -d '\\n'); "
        "printf 'OUT\\t%s\\tPlease enter the LUKS passphrase: \\n' \"$id\"; "
        "printf 'PROMPT\\t%s\\t%s\\n' \"$id\" \"$promptb64\"; "
        "IFS= read -r answer; printf '%s\\n' \"$answer\" >> \"$capture\"; "
        "printf 'DONE\\t%s\\t0\\n' \"$id\"; exit 0 ;;\n"
        "  promptburst) promptb64=$(printf 'Continue? [y/N] ' | base64 | tr -d '\\n'); "
        "printf 'OUT\\t%s\\tContinue? [y/N] \\n' \"$id\"; "
        "printf 'PROMPT\\t%s\\t%s\\n' \"$id\" \"$promptb64\"; "
        "sleep 0.5; printf 'PROMPT\\t%s\\t%s\\n' \"$id\" \"$promptb64\"; "
        "IFS= read -r answer; printf '%s\\n' \"$answer\" >> \"$capture\"; "
        "IFS= read -r answer; printf '%s\\n' \"$answer\" >> \"$capture\"; "
        "printf 'DONE\\t%s\\t0\\n' \"$id\"; exit 0 ;;\n"
        "  promptbudget) promptb64=$(printf 'Continue? [y/N] ' | base64 | tr -d '\\n'); "
        "i=0; while [ \"$i\" -lt 17 ]; do "
        "printf 'PROMPT\\t%s\\t%s\\n' \"$id\" \"$promptb64\"; "
        "IFS= read -r answer; printf '%s\\n' \"$answer\" >> \"$capture\"; "
        "i=$((i+1)); done; "
        "printf 'DONE\\t%s\\t0\\n' \"$id\"; exit 0 ;;\n"
        "  menupromptbudget) menub64=$(printf 'Select an action: ' | base64 | tr -d '\\n'); "
        "promptb64=$(printf 'Continue? [y/N] ' | base64 | tr -d '\\n'); "
        "i=0; while [ \"$i\" -lt 16 ]; do "
        "printf 'MENU\\t%s\\t%s\\n' \"$id\" \"$menub64\"; "
        "IFS= read -r answer; printf '%s\\n' \"$answer\" >> \"$capture\"; "
        "printf 'PROMPT\\t%s\\t%s\\n' \"$id\" \"$promptb64\"; "
        "IFS= read -r answer; printf '%s\\n' \"$answer\" >> \"$capture\"; "
        "i=$((i+1)); done; "
        "printf 'DONE\\t%s\\t0\\n' \"$id\"; exit 0 ;;\n"
        "  promptoversize) big=$(head -c 900 /dev/zero | tr '\\0' 'x'); "
        "promptb64=$(printf '%s' \"$big\" | base64 | tr -d '\\n'); "
        "printf 'OUT\\t%s\\tContinue? [y/N] \\n' \"$id\"; "
        "printf 'PROMPT\\t%s\\t%s\\n' \"$id\" \"$promptb64\"; "
        "IFS= read -r answer; printf '%s\\n' \"$answer\" >> \"$capture\"; "
        "printf 'DONE\\t%s\\t0\\n' \"$id\"; exit 0 ;;\n"
        "  promptafterdone) promptb64=$(printf 'Continue? [y/N] ' | base64 | tr -d '\\n'); "
        "printf 'DONE\\t%s\\t0\\n' \"$id\"; "
        "printf 'PROMPT\\t%s\\t%s\\n' \"$id\" \"$promptb64\"; "
        "IFS= read -r answer || true; "
        "[ -n \"$answer\" ] && printf '%s\\n' \"$answer\" >> \"$capture\"; "
        "exit 0 ;;\n"
        "  promptslow) promptb64=$(printf 'Continue? [y/N] ' | base64 | tr -d '\\n'); "
        "sleep 0.25; printf 'OUT\\t%s\\tContinue? [y/N] \\n' \"$id\"; "
        "printf 'PROMPT\\t%s\\t%s\\n' \"$id\" \"$promptb64\"; "
        "IFS= read -r answer; printf '%s\\n' \"$answer\" >> \"$capture\"; "
        "sleep 0.15; printf 'DONE\\t%s\\t0\\n' \"$id\"; exit 0 ;;\n"
        "  bigout) big=$(head -c 2300000 /dev/zero | tr '\\0' 'x'); "
        "printf 'OUT\\t%s\\t%s\\n' \"$id\" \"$big\"; "
        "printf 'DONE\\t%s\\t0\\n' \"$id\"; exit 0 ;;\n"
        "esac\n"
        "exit 9\n")
        .arg(capturePath, mode);
    session->start(QStringLiteral("/usr/bin/stdbuf"),
                    {QStringLiteral("-o0"), QStringLiteral("/bin/sh"), QStringLiteral("-c"), script});
    if (!session->waitForStarted(5000)) {
        delete session;
        return nullptr;
    }
    window.m_privilegedSession = session;
    window.m_privilegedSessionReady = true;
    return session;
}

// Persistent fake privileged session for multi-device file system repairs. The
// read-only inspection reports issues on two unmounted ext4 devices; every
// fs-repair request is answered for the device named in the request. The
// inspection response is delayed by inspectDelay (seconds, "0" for none) so a
// test can act while the flow is still in flight, and a non-zero repairExit
// makes the first repair request fail and end the session like a real helper
// failure. All requests are recorded so a blocked second attempt can be
// distinguished from an accepted one.
inline QProcess *startMultiDeviceFilesystemFakePrivilegedSession(MainWindow &window,
                                                          const QString &capturePath,
                                                          const QString &inspectDelay = QStringLiteral("0"),
                                                          int repairExit = 0)
{
    auto *session = new QProcess(&window);
    QString script = QStringLiteral(R"SCRIPT(
capture="$1"
inspect_delay="$2"
repair_exit="$3"
while IFS= read -r line; do
  tag="${line%%$'\t'*}"
  [ "$tag" = "BEGIN" ] || continue
  rest="${line#*$'\t'}"
  id="${rest%%$'\t'*}"
  rest="${rest#*$'\t'}"
  count="${rest%%$'\t'*}"
  printf '%s\n' "$line" >> "$capture"
  args=""
  i=0
  while [ "$i" -lt "$count" ]; do
    IFS= read -r argline
    printf '%s\n' "$argline" >> "$capture"
    payload="${argline##*$'\t'}"
    args="$args $(printf '%s' "$payload" | base64 -d)"
    i=$((i+1))
  done
  IFS= read -r endline
  printf '%s\n' "$endline" >> "$capture"
  case "$args" in
    *fs-inspect*)
      [ "$inspect_delay" = "0" ] || sleep "$inspect_delay"
      printf 'OUT\t%s\tFile system check /dev/test-root: ext4 uuid=11111111-2222-3333-4444-555555555555 mount=unmounted tool=e2fsck result=issues\n' "$id"
      printf 'OUT\t%s\tFile system check detail /dev/test-root: tool=e2fsck output=Filesystem is not clean; errors found\n' "$id"
      printf 'OUT\t%s\tFile system check /dev/test-data: ext4 uuid=66666666-7777-8888-9999-000000000000 mount=unmounted tool=e2fsck result=issues\n' "$id"
      printf 'OUT\t%s\tFile system check detail /dev/test-data: tool=e2fsck output=Filesystem is not clean; errors found\n' "$id"
      printf 'DONE\t%s\t0\n' "$id"
      ;;
    *fs-repair*)
      case "$args" in
        */dev/test-data*) dev=/dev/test-data ;;
        *) dev=/dev/test-root ;;
      esac
      printf 'OUT\t%s\tFile system repair %s: ext4 uuid=11111111-2222-3333-4444-555555555555 mount=unmounted tool=e2fsck mode=repair result=clean\n' "$id" "$dev"
      printf 'OUT\t%s\tRepair change status filesystem: changed\n' "$id"
      printf 'DONE\t%s\t%s\n' "$id" "$repair_exit"
      [ "$repair_exit" = "0" ] || exit "$repair_exit"
      ;;
    *)
      printf 'DONE\t%s\t0\n' "$id"
      ;;
  esac
done
)SCRIPT");
    session->start(QStringLiteral("/bin/bash"),
                   {QStringLiteral("-c"), script, QStringLiteral("fake-multi-fs-session"),
                    capturePath, inspectDelay, QString::number(repairExit)});
    if (!session->waitForStarted(5000)) {
        delete session;
        return nullptr;
    }
    window.m_privilegedSession = session;
    window.m_privilegedSessionReady = true;
    return session;
}

// Persistent fake privileged session that answers every request with the
// helper's stable evidence-driven invalidation line. Each plan entry is
// "<helper-stage>=<state>"; a stage missing from the plan gets no status line
// (which the GUI must treat as changed/fail safe). Stage names are mapped to
// capability keys exactly like the helper does. A non-zero exitCode makes the
// session report DONE with that code and stop, like a failed helper run.
inline QProcess *startChangeStatusFakePrivilegedSession(MainWindow &window, const QString &capturePath,
                                                 const QStringList &plan, int exitCode = 0,
                                                 const QString &failedStage = QString(),
                                                 const QString &failureDetail = QString(),
                                                 const QString &earlyError = QString())
{
    auto *session = new QProcess(&window);
    QString script = QStringLiteral(R"SCRIPT(
capture="@CAPTURE@"
plan="@PLAN@"
failed_stage="@FAILED_STAGE@"
failure_detail="@FAILURE_DETAIL@"
early_error="@EARLY_ERROR@"
while IFS= read -r line; do
  tag="${line%%$'\t'*}"
  [ "$tag" = "BEGIN" ] || continue
  rest="${line#*$'\t'}"
  id="${rest%%$'\t'*}"
  rest="${rest#*$'\t'}"
  count="${rest%%$'\t'*}"
  printf '%s\n' "$line" >> "$capture"
  args=""
  i=0
  while [ "$i" -lt "$count" ]; do
    IFS= read -r argline
    printf '%s\n' "$argline" >> "$capture"
    payload="${argline##*$'\t'}"
    args="$args $(printf '%s' "$payload" | base64 -d)"
    i=$((i+1))
  done
  IFS= read -r endline
  printf '%s\n' "$endline" >> "$capture"
  printf 'OUT\t%s\tREPAIR_OUTPUT captured\n' "$id"
  if [ -n "$early_error" ]; then
    printf 'OUT\t%s\t%s\n' "$id" "$early_error"
  fi
  while IFS= read -r entry; do
    [ -n "$entry" ] || continue
    stage="${entry%%=*}"
    state="${entry#*=}"
    case " $args " in
      *" $stage "*) ;;
      *) continue ;;
    esac
    key="$stage"
    case "$stage" in
      dpkg-configure) key=dpkg ;;
      fix-broken) key=fixbroken ;;
      apt-update) key=aptupdate ;;
      apt-upgrade) key=upgrade ;;
      display-manager) key=display ;;
      boot-stack) key=bootstack ;;
      fs-repair|host-fs-repair) key=filesystem ;;
    esac
    printf 'OUT\t%s\tRepair change status %s: %s\n' "$id" "$key" "$state"
  done <<< "$plan"
  if [ -n "$failed_stage" ]; then
    printf 'OUT\t%s\t[00:00:00] ERROR: stage %s failed: %s\n' "$id" "'$failed_stage'" "$failure_detail"
  fi
  printf 'DONE\t%s\t@EXIT@\n' "$id"
  [ "@EXIT@" = "0" ] || exit @EXIT@
done
)SCRIPT");
    script.replace(QStringLiteral("@CAPTURE@"), capturePath);
    // One entry per line so a proven-unchanged reason may contain spaces.
    script.replace(QStringLiteral("@PLAN@"), plan.join(QLatin1Char('\n')));
    script.replace(QStringLiteral("@EXIT@"), QString::number(exitCode));
    script.replace(QStringLiteral("@FAILED_STAGE@"), failedStage);
    script.replace(QStringLiteral("@FAILURE_DETAIL@"), failureDetail);
    script.replace(QStringLiteral("@EARLY_ERROR@"), earlyError);
    session->start(QStringLiteral("/bin/bash"),
                   {QStringLiteral("-c"), script, QStringLiteral("fake-change-status-session")});
    if (!session->waitForStarted(5000)) {
        delete session;
        return nullptr;
    }
    window.m_privilegedSession = session;
    window.m_privilegedSessionReady = true;
    return session;
}

// The privileged repair path shows a modal progress dialog whose Close button
// only becomes usable once the helper's DONE record has been consumed. The
// offscreen tests therefore dismiss the dialog as soon as it reports that the
// request completed, so a repair cycle can run without user interaction.
inline void closeRepairProgressDialogWhenDone(QObject *context)
{
    QTimer *poll = new QTimer(context);
    poll->setInterval(5);
    QObject::connect(poll, &QTimer::timeout, context, [poll] {
        for (QWidget *top : QApplication::topLevelWidgets()) {
            auto *dialog = qobject_cast<QDialog *>(top);
            if (!dialog || !dialog->isVisible()) {
                continue;
            }
            auto *buttons = dialog->findChild<QDialogButtonBox *>();
            if (!buttons) {
                continue;
            }
            QPushButton *close = buttons->button(QDialogButtonBox::Close);
            if (!close || !close->isEnabled()) {
                continue;
            }
            poll->stop();
            dialog->reject();
            poll->deleteLater();
            return;
        }
    });
    poll->start();
}

// Fills the modal LUKS passphrase dialog (objectName "luksUnlockDialog") with
// the given passphrase and clicks Unlock, so a headless test can drive
// unlockSelectedTarget()'s blocking prompt without user interaction.
inline void fillUnlockPassphrase(QObject *context, const QString &passphrase)
{
    QTimer *poll = new QTimer(context);
    poll->setInterval(5);
    QObject::connect(poll, &QTimer::timeout, context, [poll, passphrase] {
        for (QWidget *top : QApplication::topLevelWidgets()) {
            auto *dialog = qobject_cast<QDialog *>(top);
            if (!dialog || !dialog->isVisible()
                || dialog->objectName() != QStringLiteral("luksUnlockDialog")) {
                continue;
            }
            auto *edit = dialog->findChild<QLineEdit *>();
            if (!edit) {
                continue;
            }
            edit->setText(passphrase);
            // Round 54 (M1/M2): the dialog buttons are explicit QPushButtons
            // now (theme-independent order/icons); click the accept button.
            if (QPushButton *ok = dialog->findChild<QPushButton *>(
                    QStringLiteral("uniformDialogAcceptButton"))) {
                ok->click();
            } else {
                dialog->accept();
            }
            poll->stop();
            poll->deleteLater();
            return;
        }
    });
    poll->start();
}

// The scheduler's repair/invalidation coalescing delay is 200 ms; tests that
// observe a real automatic run shorten it through
// MainWindow::m_evidenceRefreshDelayMs and wait long enough that a second
// (unwanted) run would have fired.  The first scope-entry timer is zero-delay.
constexpr int kEvidenceRefreshTestDelayMs = 50;

// Route every test window's session files into a throwaway directory so real
// user logs under AppDataLocation are never touched.
class ScopedSessionLogDir
{
public:
    ScopedSessionLogDir()
        : m_previous(qgetenv("BOOT_BITCH_LOG_DIR"))
    {
        qputenv("BOOT_BITCH_LOG_DIR", m_dir.path().toUtf8());
    }
    ~ScopedSessionLogDir()
    {
        qputenv("BOOT_BITCH_LOG_DIR", m_previous);
    }

    bool isValid() const
    {
        return m_dir.isValid();
    }

    QString path() const
    {
        return m_dir.path();
    }

private:
    QTemporaryDir m_dir;
    QByteArray m_previous;
};

inline void acceptNextMessageBox(QObject *context, QMessageBox::StandardButton button)
{
    QTimer *poll = new QTimer(context);
    poll->setInterval(5);
    // The round-11 arming-order self-heal (§1 of the traps doc): QDialog::exec()
    // shows the dialog BEFORE arming its exec loop, so a single synthetic click
    // can land in that window — done() then hides the box with a null loop and
    // exec() runs forever with no way to close it.  The driver therefore holds
    // a QPointer to the box it detected and re-clicks it once per tick while
    // the pointer stays non-null; a pre-arm click is healed by the next tick's
    // click inside the armed loop, and the driver stops when the box is gone.
    // (D-C17: the parallel-pool prompt-slot stall was exactly this window,
    // widened by the settling machine, with the old one-click-then-stop shape.)
    // No widget context on the connection: driver timers must keep ticking
    // inside nested modal exec loops (the round-47 rule).
    QPointer<QMessageBox> boxGuard;
    QPointer<QDialog> dialogGuard;
    bool seen = false;
    QObject::connect(poll, &QTimer::timeout, [poll, button, boxGuard, dialogGuard, seen]() mutable {
        for (QWidget *top : QApplication::topLevelWidgets()) {
            if (auto *box = qobject_cast<QMessageBox *>(top)) {
                if (!box->isVisible()) {
                    continue;
                }
                boxGuard = box;
                dialogGuard.clear();
                seen = true;
                if (QAbstractButton *target = box->button(button)) {
                    target->click();
                } else {
                    box->done(button);
                }
                return;
            }
            // Round 54 (M1/M2): the uniform confirm dialogs are plain QDialogs
            // (theme-independent order/default/icons), not QMessageBoxes.  Map
            // the requested standard button onto the dialog's action/cancel
            // buttons so the existing acceptNextMessageBox() call sites keep
            // working.
            if (top->objectName() == QStringLiteral("uniformConfirmDialog")) {
                if (!top->isVisible()) {
                    continue;
                }
                dialogGuard = qobject_cast<QDialog *>(top);
                boxGuard.clear();
                seen = true;
                QPushButton *target = top->findChild<QPushButton *>(
                    (button == QMessageBox::Yes || button == QMessageBox::Ok
                     || button == QMessageBox::Retry || button == QMessageBox::Save)
                        ? QStringLiteral("uniformConfirmActionButton")
                        : QStringLiteral("uniformConfirmCancelButton"));
                if (!target) {
                    continue;
                }
                target->click();
                return;
            }
            // Round 54b (OK-only icon audit): the single-button notices are
            // uniform QDialogs as well; any standard button maps onto the
            // sole OK button.
            if (top->objectName() == QStringLiteral("uniformOkDialog")) {
                if (!top->isVisible()) {
                    continue;
                }
                dialogGuard = qobject_cast<QDialog *>(top);
                boxGuard.clear();
                seen = true;
                QPushButton *target = top->findChild<QPushButton *>(
                    QStringLiteral("uniformOkButton"));
                if (!target) {
                    continue;
                }
                target->click();
                return;
            }
        }
        // Re-click the previously detected box while it still exists: if the
        // first click landed pre-arm, the box hides but its exec loop keeps
        // running, and the next tick's click lands inside the armed loop and
        // exits it.  The driver stops once the box is destroyed (the handler
        // returned and the loop ended) — but only when a box was actually
        // seen: the poll is armed before the dialog exists and must keep
        // waiting for it in the meantime.
        bool reClicked = false;
        if (boxGuard) {
            if (QAbstractButton *target = boxGuard->button(button)) {
                target->click();
            } else {
                boxGuard->done(button);
            }
            reClicked = true;
        } else if (dialogGuard) {
            QPushButton *target = nullptr;
            if (dialogGuard->objectName() == QStringLiteral("uniformOkDialog")) {
                target = dialogGuard->findChild<QPushButton *>(
                    QStringLiteral("uniformOkButton"));
            } else {
                target = dialogGuard->findChild<QPushButton *>(
                    (button == QMessageBox::Yes || button == QMessageBox::Ok
                     || button == QMessageBox::Retry || button == QMessageBox::Save)
                        ? QStringLiteral("uniformConfirmActionButton")
                        : QStringLiteral("uniformConfirmCancelButton"));
            }
            if (target) {
                target->click();
                reClicked = true;
            }
        }
        if (seen && !reClicked) {
            poll->stop();
            poll->deleteLater();
        }
    });
    poll->start();
}

// Clicks the custom-named button (matched by text) on the next visible modal
// message box. Mirrors acceptNextMessageBox() but targets a custom button text
// (e.g. the confirmation dialog's "Clear" button) rather than a standard one.
// Round 41: the targeted poll for the runOkDialog family (the
// uniformOkDialog) — the generic acceptNextMessageBox matches the
// uniformConfirmDialog FIRST (its Ok maps onto the confirm's action
// button), which consumes a cancel confirmation instead of the post-run OK
// dialog.  This poll only ever clicks the uniformOkButton.
inline void acceptNextUniformOkDialog(QObject *context)
{
    QTimer *poll = new QTimer(context);
    poll->setInterval(5);
    // Same round-11 arming-order self-heal as acceptNextMessageBox() (see the
    // comment there): click once per tick while a QPointer to the dialog stays
    // non-null, so a pre-arm click cannot leave the dialog's exec loop stuck.
    QPointer<QDialog> dialogGuard;
    bool seen = false;
    QObject::connect(poll, &QTimer::timeout, [poll, dialogGuard, seen]() mutable {
        for (QWidget *top : QApplication::topLevelWidgets()) {
            if (top->objectName() != QStringLiteral("uniformOkDialog")
                || !top->isVisible()) {
                continue;
            }
            dialogGuard = qobject_cast<QDialog *>(top);
            seen = true;
            QPushButton *target = top->findChild<QPushButton *>(
                QStringLiteral("uniformOkButton"));
            if (!target) {
                continue;
            }
            target->click();
            return;
        }
        if (dialogGuard) {
            if (QPushButton *target = dialogGuard->findChild<QPushButton *>(
                    QStringLiteral("uniformOkButton"))) {
                target->click();
                return;
            }
        }
        // Stop only once a dialog was seen and then disappeared; the poll is
        // armed before the dialog exists and must keep waiting until then.
        if (seen) {
            poll->stop();
            poll->deleteLater();
        }
    });
    poll->start();
}

inline void acceptNextMessageBoxByText(QObject *context, const QString &text)
{
    QTimer *poll = new QTimer(context);
    poll->setInterval(5);
    // Same round-11 arming-order self-heal as acceptNextMessageBox() (see the
    // comment there): click once per tick while a QPointer to the detected
    // box stays non-null, so a pre-arm click cannot leave the dialog's exec
    // loop stuck; stop only once the box is gone.  No widget context on the
    // connection (the round-47 rule).
    QPointer<QMessageBox> boxGuard;
    QPointer<QDialog> dialogGuard;
    QPointer<QAbstractButton> buttonGuard;
    bool seen = false;
    bool missingButton = false;
    QObject::connect(poll, &QTimer::timeout,
                     [poll, text, boxGuard, dialogGuard, buttonGuard, seen, missingButton]() mutable {
        for (QWidget *top : QApplication::topLevelWidgets()) {
            if (auto *box = qobject_cast<QMessageBox *>(top)) {
                if (!box->isVisible()) {
                    continue;
                }
                boxGuard = box;
                dialogGuard.clear();
                buttonGuard.clear();
                seen = true;
                QAbstractButton *match = nullptr;
                for (QAbstractButton *candidate : box->buttons()) {
                    if (candidate->text() == text) {
                        match = candidate;
                        break;
                    }
                }
                if (match) {
                    missingButton = false;
                    match->click();
                } else {
                    // The named button is absent: dismiss rather than hang the test.
                    missingButton = true;
                    box->reject();
                }
                return;
            }
            // Round 54 (M1/M2): the uniform confirm dialogs are plain QDialogs
            // (see acceptNextMessageBox); match the button by its text.
            if (top->objectName() == QStringLiteral("uniformConfirmDialog")
                && top->isVisible()) {
                boxGuard.clear();
                dialogGuard = qobject_cast<QDialog *>(top);
                seen = true;
                QPushButton *match = nullptr;
                QPushButton *cancel = nullptr;
                for (const QByteArray &name : {QByteArrayLiteral("uniformConfirmActionButton"),
                                               QByteArrayLiteral("uniformConfirmCancelButton")}) {
                    QPushButton *candidate = top->findChild<QPushButton *>(name);
                    if (!candidate) {
                        continue;
                    }
                    if (name == QByteArrayLiteral("uniformConfirmCancelButton")) {
                        cancel = candidate;
                    }
                    if (candidate->text() == text) {
                        match = candidate;
                    }
                }
                if (match) {
                    buttonGuard = match;
                    missingButton = false;
                    match->click();
                } else if (cancel) {
                    // The named button is absent: dismiss rather than hang the test.
                    buttonGuard = cancel;
                    missingButton = true;
                    cancel->click();
                }
                return;
            }
        }
        // Re-click the previously detected box while it still exists: if the
        // first click landed pre-arm, the box hides but its exec loop keeps
        // running, and the next tick's click lands inside the armed loop and
        // exits it.
        bool reClicked = false;
        if (boxGuard) {
            if (missingButton) {
                boxGuard->reject();
            } else {
                for (QAbstractButton *candidate : boxGuard->buttons()) {
                    if (candidate->text() == text) {
                        candidate->click();
                        break;
                    }
                }
            }
            reClicked = true;
        } else if (dialogGuard && buttonGuard) {
            buttonGuard->click();
            reClicked = true;
        }
        // Stop only once a box was seen and then disappeared; the poll is
        // armed before the dialog exists and must keep waiting until then.
        if (seen && !reClicked) {
            poll->stop();
            poll->deleteLater();
        }
    });
    poll->start();
}

// Dismisses a sequence of modal message boxes with the same standard button.
// The round-11 pattern applied to the sequence: each NEW visible box consumes
// one of the count slots and is clicked once per tick while it stays alive (a
// pre-arm click is healed by the next tick's re-click inside the armed loop);
// the poll stops once every box in the sequence is gone.  No widget context on
// the connection (the round-47 rule).
inline void acceptNextMessageBoxes(QObject *context, int count, QMessageBox::StandardButton button)
{
    QTimer *poll = new QTimer(context);
    poll->setInterval(5);
    QPointer<QMessageBox> boxGuard;
    int remaining = count;
    QObject::connect(poll, &QTimer::timeout, [poll, button, boxGuard, remaining]() mutable {
        for (QWidget *top : QApplication::topLevelWidgets()) {
            auto *box = qobject_cast<QMessageBox *>(top);
            if (!box || !box->isVisible()) {
                continue;
            }
            if (boxGuard != box) {
                // A new box in the sequence consumes one slot, counted once
                // per box (never per tick, so a slowly closing box cannot
                // swallow the slots of the boxes that follow it).
                if (remaining > 0) {
                    --remaining;
                }
                boxGuard = box;
            }
            if (QAbstractButton *target = box->button(button)) {
                target->click();
            } else {
                box->done(button);
            }
            return;
        }
        // No visible box this tick: re-click the tracked box while it exists
        // (the arming-order heal — a pre-arm click hid it but its loop runs).
        if (boxGuard) {
            if (QAbstractButton *target = boxGuard->button(button)) {
                target->click();
            } else {
                boxGuard->done(button);
            }
            return;
        }
        if (remaining <= 0) {
            poll->stop();
            poll->deleteLater();
        }
    });
    poll->start();
}

} // namespace UiTestDetail

#endif // BOOT_BITCH_UI_TEST_HELPERS_H
