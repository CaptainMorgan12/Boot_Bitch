#pragma once

#include "CapabilityChecker.h"
#include "SystemScanner.h"
#include "BootBitchPolkitAgent.h"

#include <QByteArray>
#include <QDateTime>
#include <QDialog>
#include <QElapsedTimer>
#include <QFileDialog>
#include <QHash>
#include <QIcon>
#include <QList>
#include <QMainWindow>
#include <QMap>
#include <QPointer>
#include <QSet>
#include <QStringList>
#include <QStyledItemDelegate>
#include <QTableWidgetItem>
#include <QTreeWidgetItem>
#include <QVariant>

#include <functional>
#include <memory>

class QAction;
class QBoxLayout;
class QGridLayout;
class QCheckBox;
class QCloseEvent;
class QComboBox;
class QEventLoop;
class QFile;
class QFrame;
class QGroupBox;
class QLabel;
class QLayout;
class QLineEdit;
class QListWidget;
class QPlainTextEdit;
class QProcess;
class QPushButton;
class QResizeEvent;
class QScrollArea;
class QSettings;
class QSplitter;
class QStackedWidget;
class QTabWidget;
class QTableWidget;
class QTimer;
class QTreeView;
class QTreeWidget;
class QTreeWidgetItem;
class QToolButton;

// Progress/output dialog for one privileged request. The Close button stays
// disabled (and closeEvent/reject are refused) until the owner enables it, so
// the dialog cannot be dismissed while the request is still running. A Full
// Repair plan shares one plan-owned instance across every request of the plan:
// the dialog appears the moment the plan starts and each stage's output
// streams into the same pane; Close becomes usable only when the plan ends.
class RepairProgressDialog final : public QDialog
{
public:
    explicit RepairProgressDialog(const QString &title, QWidget *parent = nullptr);

    void setCloseAllowed(bool allowed);
    // W2 (the mid-flight Close close-out): the busy gate — while a privileged
    // request is running, the dialog refuses Close (the button, the window X
    // and Esc) regardless of the closeAllowed state, so no path can abandon
    // the request mid-run.  The request frame arms it at the request start
    // and clears it at the request terminal (the DONE record, the session
    // end or the watchdog teardown).
    void setBusyGate(bool busy);
    // A8-04: the Cancel affordance for a running request.  Disabled until the
    // request owner arms it; the click routes to
    // MainWindow::cancelRunningPrivilegedOperation().
    void setCancelEnabled(bool enabled);

    QLabel *statusLabel() const { return m_status; }
    QPlainTextEdit *outputPane() const { return m_output; }
    QPushButton *closeButton() const { return m_closeButton; }
    QPushButton *cancelButton() const { return m_cancelButton; }
    // The persistent prompt input line and its Send affordance.  Disabled while
    // no interactive prompt is waiting; enabled and focused by the request
    // handler when the helper emits a PROMPT record for the Repair kind.
    QLineEdit *promptInputLine() const { return m_promptInput; }
    QPushButton *promptSendButton() const { return m_promptSend; }
    void setStatusText(const QString &text);

    void reject() override;

protected:
    void closeEvent(QCloseEvent *event) override;

private:
    QLabel *m_status = nullptr;
    QPlainTextEdit *m_output = nullptr;
    QPushButton *m_closeButton = nullptr;
    QPushButton *m_cancelButton = nullptr;
    QLineEdit *m_promptInput = nullptr;
    QPushButton *m_promptSend = nullptr;
    bool m_closeAllowed = false;
    bool m_busyGate = false;
};

// Numeric-aware sort support shared by every sortable table and tree in the
// window. Formatted text stays in Qt::DisplayRole; a dedicated role carries the
// underlying number, date or rank so a size/count/date column orders by its
// real value instead of its formatted string. Items without a key fall back to
// a natural-order text comparison, so /dev/sda2 sorts before /dev/sda10.
constexpr int BootBitchSortKeyRole = Qt::UserRole + 64;

// Payload carried by the capabilities table's first (Feature) column item so
// the per-row Install action cell widget can be re-attached to the CORRECT row
// after a header-click sort (QTableWidget's sort moves items, not cell
// widgets): the suggested package and the target/host routing, unit-separated.
constexpr int CapabilityActionPayloadRole = Qt::UserRole + 1;

// QTableWidgetItem with numeric-aware sorting: an optional explicit sort key
// (number, QDateTime or rank) wins over the formatted display text.
class SortableTableItem final : public QTableWidgetItem
{
public:
    explicit SortableTableItem(const QString &text = QString(),
                               const QVariant &sortKey = QVariant());
    bool operator<(const QTableWidgetItem &other) const override;
};

// QTreeWidgetItem with numeric-aware per-column sorting. The comparison uses
// the tree's current sort column, so top-level drives and their partitions are
// each ordered by the clicked column while the item identity (and therefore
// selection and expansion state) is preserved.
class SortableTreeWidgetItem final : public QTreeWidgetItem
{
public:
    using QTreeWidgetItem::QTreeWidgetItem;
    bool operator<(const QTreeWidgetItem &other) const override;
};

// Status-cell delegate for the Available repair targets tree. Qt computes a
// wrapped row's height from the style's size hint and QTreeView passes an
// invalid width while doing so, which made the same status text wrap on one
// style (Breeze) and elide on another (Fusion/Adwaita). This delegate lays the
// text out itself against the live column width, draws at most two lines and
// elides the remainder of the second line, so row heights and painting are
// identical on every style, font and distribution.
class DeviceStatusDelegate final : public QStyledItemDelegate
{
public:
    explicit DeviceStatusDelegate(QTreeView *view, QObject *parent = nullptr);

    void paint(QPainter *painter, const QStyleOptionViewItem &option,
               const QModelIndex &index) const override;
    QSize sizeHint(const QStyleOptionViewItem &option, const QModelIndex &index) const override;

    // Word-wraps text to at most maxLines lines of the given pixel width and
    // elides the last visible line when the text does not fit. The optional
    // height receives the summed wrapped line height. Shared with the UI tests
    // so the two-line/elided contract can be asserted without a real window.
    static QStringList wrappedLines(const QString &text, const QFont &font, int width,
                                    int maxLines = 2, int *height = nullptr);

private:
    QTreeView *m_view = nullptr;
};

// One parsed "SNAPSHOT\t..." helper record. loadSnapshots() parses the
// read-only helper protocol into these rows and populateSnapshotTable()
// renders them into the Snapshots inventory. The type is shared with the UI
// tests so the production row population and its numeric/date sort keys can be
// exercised without a privileged helper.  F5 P1: the scope is the helper's
// additive 8th column (root|home|undo-point); an empty scope means root (the
// untagged historical record).
struct SnapshotInventoryRow {
    QString id;
    QString created;
    QString type;
    QString description;
    QString status;
    QString relativePath;
    QString scope;
    // Round 235 (the stale rollback-staging cleanup): the helper's additive
    // 9th-column per-row delete classification (deletable | current-undo |
    // home-undo | cannot-verify); empty for numeric snapshots (the existing
    // numeric delete path).
    QString deleteClass;
};

// One parsed firmware boot entry from the helper's `efi-list` TAB-separated
// protocol. The `id` is the four-hex Boot#### number (without the `Boot`
// prefix). The type is shared with the UI tests so the production parser and
// row population can be exercised without a privileged helper.
struct BootEntryRow {
    QString id;          // "0000" (uppercase four hex digits)
    QString label;
    QString loader;      // decoded loader path, or "device-path-only"
    QString entryClass;  // host | repair | foreign | unknown
    QString role;        // uki | fallback | wfai | shim | loader | ...
    QString partuuid;    // lowercase GPT PARTUUID, or "unknown"
    QString deviceModel; // drive model annotation, or empty
    bool listed = true;  // present in BootOrder vs appended by firmware
};

// The complete `efi-list` result: the BootCurrent/BootOrder header plus every
// parsed entry row in firmware order.
struct BootEntriesInventory {
    QString bootCurrent;
    QString bootOrder;
    QList<BootEntryRow> rows;
};

// One parsed GRUB boot-menu entry from the helper's read-only `grub-list`
// TAB-separated protocol.  The GRUB menu view is strictly read-only: these
// fields are only ever rendered, never edited.
struct GrubMenuEntry {
    QString title;         // menuentry/submenu title
    QString cls;           // first --class token, or empty
    QString id;            // menuentry id, or empty
    bool foreign = false;  // os-prober "(on /dev/...)" title or "osprober-" id
    bool isDefault = false;
    int depth = 0;         // submenu nesting level (0 = top-level)
    QString kind;          // "menuentry" or "submenu" (helper protocol)
    QString configfile;    // external config the submenu loads, or empty
    bool wrapped = false;  // round 79: inside a depth-0 if/fi wrapper — pinned,
                           // never individually reorderable
};

// The complete `grub-list` result: the GRUB config path, the resolved default,
// the ESP GPT PARTUUID / drive model this menu belongs to (empty when no ESP or
// unresolved), and every menu entry in file order (never sorted or deduped).
struct GrubMenuInventory {
    QString configPath;
    QString defaultEntry;
    QString espPartuuid;
    QString driveModel;
    QString defaultNote;   // round 79: the UKI-first honest-limitation note, or empty
    QList<GrubMenuEntry> rows;
};

// One parsed extlinux/syslinux boot-menu entry from the helper's read-only
// `extlinux-list` TAB-separated protocol.  The boot-menu view is strictly
// read-only: these fields are only ever rendered, never edited.
struct ExtlinuxEntry {
    QString label;       // LABEL block name
    QString menuLabel;   // MENU LABEL text (falls back to the label name)
    QString kernel;      // KERNEL/LINUX path, or empty
    QString initrd;      // INITRD path, or empty
    bool isDefault = false;
};

// The complete `extlinux-list` result: the resolved config path, the MENU TITLE
// header text, the DEFAULT header label (empty when absent), and every LABEL
// block in file order (never sorted or deduped).
struct ExtlinuxInventory {
    QString configPath;
    QString menuTitle;
    QString defaultEntry;
    QList<ExtlinuxEntry> rows;
};

// One parsed GRUB legacy (Debian Etch, GRUB 0.97) boot-menu entry from the
// helper's read-only `grub-legacy-list` TAB-separated protocol.  The boot-menu
// view is strictly read-only: these fields are only ever rendered, never
// edited.  The kernel/initrd fields carry only the path (first token); the
// kernel command line is never surfaced (it can carry secrets).
struct GrubLegacyEntry {
    QString title;       // title line text
    QString kernel;      // kernel path, or empty
    QString initrd;      // initrd path, or empty
    bool isDefault = false;
};

// The complete `grub-legacy-list` result: the resolved config path, the
// resolved default index (empty when none), and every title block in file order
// (never sorted or deduped).
struct GrubLegacyInventory {
    QString configPath;
    QString defaultEntry;
    QList<GrubLegacyEntry> rows;
};

// One parsed "File system check <device>: ..." helper evidence line.  It is
// shared with the repair confirmation dialog, so it lives at namespace scope
// next to MainWindow.
struct FilesystemCheckResult {
    QString device;
    QString fstype;
    QString uuid;
    QString mount;
    QString tool;
    QString result;
    QString detail;
    bool needsRepair() const { return result == QStringLiteral("issues"); }
};

// Confirmation dialog for the File system repair tool.  It lists only the
// devices whose read-only inspection reported issues, lets the user select
// which devices to repair and which filesystem-specific mode to use, and
// returns the confirmed (device, mode) pairs.  The privileged helper repeats
// every safety preflight independently; this dialog only shapes the request.
class FilesystemRepairDialog final : public QDialog
{
public:
    struct Selection {
        QString device;
        QString mode;
    };

    FilesystemRepairDialog(const QString &scopeLabel,
                           const QList<FilesystemCheckResult> &results,
                           const QList<QStringList> &modes,
                           QWidget *parent = nullptr);

    QList<Selection> selections() const;

private:
    void updateRepairButtonState();

    QTableWidget *m_table = nullptr;
    QPushButton *m_repairButton = nullptr;
    QList<FilesystemCheckResult> m_results;
};

// Custom-painted indeterminate busy indicator: the classic striped progress
// bar (a recessed groove with repeating diagonal stripes) restored for the
// global busy state. A QProgressBar with range 0,0 delegates its animation to
// the platform style, which renders as a static solid bar on some
// distributions (for example Fedora/Adwaita) and as different animated shapes
// on others. This widget paints its own palette-derived striped bar instead,
// so the busy state looks and animates identically on every distribution and
// theme. The animation runs only while the widget is visible and the owner
// says the busy state is active.
class BusyIndicatorWidget final : public QWidget
{
    Q_OBJECT

public:
    explicit BusyIndicatorWidget(QWidget *parent = nullptr);

    // True while the striped-bar timer is running. The UI tests use this to
    // pin that the indicator starts and stops with the busy state.
    bool isAnimating() const;
    qreal animationPhase() const;

    // Starts or stops the striped-bar animation. A hidden widget never
    // animates, so showing the owner again resumes a pending busy state.
    void setAnimating(bool animating);

protected:
    void paintEvent(QPaintEvent *event) override;
    void showEvent(QShowEvent *event) override;
    void hideEvent(QHideEvent *event) override;
    void changeEvent(QEvent *event) override;

private:
    QTimer *m_animationTimer = nullptr;
    qreal m_phase = 0.0;
    bool m_shouldAnimate = false;
};

class MainWindow final : public QMainWindow, public BootBitchAgentHost
{
    Q_OBJECT

public:
    // Explicit operation kind recorded with every application-log entry. The
    // kind is chosen by the caller at append time and is written into the
    // entry's display header; the message text is never inspected to classify
    // an entry. The Logs filter dropdown selects entries by this kind.
    enum class LogEntryKind {
        Application,
        Diagnostic,
        Repair,
        Unlock,
        Snapshot,
        FileCopy,
        ChrootShell,
        HostShell
    };

    explicit MainWindow(QWidget *parent = nullptr);
    ~MainWindow() override;

    // Global informational busy indicator shared by every asynchronous
    // operation. beginBusyOperation()/endBusyOperation() are reference-counted
    // by label, so overlapping operations keep the indicator visible until the
    // last one finishes. The most recently started label is displayed. These
    // calls never change what an operation does or how it blocks.
    void beginBusyOperation(const QString &label);
    void endBusyOperation(const QString &label);
    // High-level, non-scrolling async progress line (the current step, e.g.
    // "Diagnostics: kernel (5/16)"). Set/cleared alongside the busy
    // indicator; it is a status label, never a log entry.
    void setProgressDetail(const QString &text);
    void clearProgressDetail();

    // Round 22 (responsiveness sweep): visible deferred-work state.  A
    // user-triggered action whose privileged request is deferred (the
    // scope-change evidence refresh, an unlock or snapshot load behind the
    // single-request gate) arms a preparation label synchronously in the
    // click handler so the indicator flips immediately.  The label is
    // inserted at the FRONT of the busy stack so a currently running
    // operation stays visible until it finishes, and the preparation becomes
    // the visible state the moment nothing else owns the indicator.  The
    // real request's own busy state replaces it at start, and every
    // definitive no-run resolution (refused, nothing-to-do, timeout) disarms
    // it, so a preparation can never become a dead spinner.  The deferred
    // scheduling itself is untouched: only the VISIBLE state moves earlier,
    // and the flush inside armVisiblePreparation() is a bounded
    // processEvents call — never a wait loop — so the unlock-deadlock rule
    // (no nested event loop under the held request gate) stays intact.
    void armVisiblePreparation(QString *slot, const QString &label);
    void disarmVisiblePreparation(QString *slot);

    // Internal desktop color-scheme value. Qt::ColorScheme,
    // QStyleHints::colorScheme() and QStyleHints::colorSchemeChanged exist
    // only on Qt >= 6.5, so the window never names them in its interface and
    // the same code compiles against older Qt 6 releases. On Qt >= 6.5 the
    // platform hint is mapped into this enum; on older Qt the platform palette
    // fallback in resolvedColorScheme() (and the XDG portal/gsettings paths,
    // which work through QtDBus on any Qt 6) supplies the light/dark answer.
    enum class ColorSchemeValue {
        Unknown,
        Light,
        Dark
    };

    // Parses a portal Read/SettingChanged value into a scheme. Handles the
    // GNOME string values ("prefer-dark"/"prefer-light") and the extra variant
    // layer GNOME's Settings portal wraps around them. Public so the UI suite
    // can pin the parsing independently of a running portal.
    static ColorSchemeValue colorSchemeFromPortalValue(const QVariant &value);

    // Portable AppImage runs bundle only part of the desktop integration: the
    // platform themes' native file dialogs (KDE/KIO, GTK3/portal) need worker
    // and portal services the image does not carry, so their listings can come
    // up empty and sidebar places resolve against the process working
    // directory. AppImage runs therefore force Qt's own file dialog through
    // the application attribute and the per-dialog option; installed builds
    // keep the desktop's native dialogs. Public so the UI suite can pin the
    // policy with and without the AppImage runtime's APPIMAGE/APPDIR
    // variables, including the inherited-variable case of an AppImage
    // terminal launching an installed build.
    static bool runsFromAppImage();
    static QFileDialog::Options portableFileDialogOptions();
    static void applyPortableFileDialogPolicy();

    // Splits the helper's shared capability preamble out of one diagnostic
    // result. The preamble carries the `Repair tool <key>` gating contract and
    // is cached under the dedicated capability key so it can never leak into
    // the diagnostic result itself (fstab stays purely fstab); body receives
    // the diagnostic-only output. Public so the file-local capability gate
    // (cachedRepairToolAvailable) can extract the preamble fallback.
    static void splitDiagnosticCapabilityPreamble(const QString &captured,
                                                  QString *body,
                                                  QString *preamble);

    // Caches a fresh capability preamble: a full preamble replaces the cached
    // capability entry, a scoped preamble (the helper's snapshot-domain
    // preamble) is merged over it so the un-emitted capability lines stay
    // valid (the affected-set contract — see the implementation comment).
    void cacheFreshCapabilityPreamble(bool targetScope, const QString &preamble,
                                      const QDateTime &capturedAt);

signals:
    void busyStateChanged(bool busy, const QString &label);

protected:
    void closeEvent(QCloseEvent *event) override;
    bool eventFilter(QObject *watched, QEvent *event) override;
    void resizeEvent(QResizeEvent *event) override;

private:
    // ---- Page construction -------------------------------------------------

    QWidget *buildSystemsPage();
    QWidget *buildDiagnosticsPage();
    QWidget *buildRepairPage();
    QWidget *buildSnapshotsPage();
    QWidget *buildChrootShellPage();
    QWidget *buildFileCopyPage();
    QWidget *buildLogsPage();
    QWidget *buildSettingsPage();

    // ---- Application setup, devices and target selection --------------------

    void buildMenuBar();
    void loadSettings();
    void saveSettings();
    void refreshDevices();
    void refreshCapabilities();
    void resizeCapabilityRows();
    // Re-attaches the capabilities table's per-row Install/Enable cell widgets
    // to the rows their payloads belong to (after a header-click sort or a
    // repopulate).
    void reattachCapabilityActionCells();
    // Creates the per-row Install/Enable button for one capabilities row and
    // attaches it to the Action column (shared by the populate path and the
    // post-sort re-attach).  action: "install" (plain package Install),
    // "enable-config" (the snapshot Enable label, full-enable verb) or
    // "enable-full" (the snapshot Install label routing to the full-enable
    // verb).  routing "host" targets the recovery host regardless of the
    // row's scope (the round-143 filesystem check-tool Install).
    void installMissingCapabilityCellWidget(int row, const QString &suggestedPackage,
                                            bool targetScope, const QString &action,
                                            const QString &routing = QString());
    // Boot capabilities table Install action: install a missing suggested
    // package into the selected repair target (target-scope) or onto the
    // running host (host-scope, Host Maintenance only) through the guarded
    // package backend, simulation-first and fail-closed.
    void installMissingCapability(const QString &package, bool targetScope);
    // Round 143 (ITEM T4): the recovery-host-routed Install action — the
    // filesystem check tools are the RECOVERY HOST's (a target-routed Install
    // would fix the wrong scope), so the guarded install-host-package verb
    // runs with Host Maintenance required regardless of the row's scope.
    void installMissingCapabilityOnHost(const QString &package);
    // Round 142: Boot capabilities table Enable action for the
    // snapshot-rollback row — create the initial Snapper snapshot
    // configuration through the guarded enable-snapshot-config /
    // enable-host-snapshot-config helper verb (the round-134 CONFIRM prompt
    // inside the helper is the single confirmation).
    void enableSnapshotConfigAction(bool targetScope);
    // Round 142: the snapshot-config Enable completion (the round-42 re-probe
    // pattern: changed -> mapped invalidation, proven existing config ->
    // modified=false re-probe, declined -> nothing).
    void handleSnapshotConfigCompletion(const QString &verb, bool hostScope,
                                        const QString &output);
    // D10: the /home snapshot-config Enable action + completion (the home
    // twins of the round-142/145 root pair — the guarded
    // enable-home-snapshot-config / enable-host-home-snapshot-config verbs).
    void enableHomeSnapshotConfigAction(bool targetScope);
    void handleHomeSnapshotConfigCompletion(const QString &verb, bool hostScope,
                                            const QString &output);
    // Dynamic tab visibility (Snapshots and EFI boot entries) from the cached
    // capability evidence. The hidden tabs are REMOVED from the tab bar (never
    // merely greyed out); re-applied on every scope change and after every
    // diagnostics refresh that updates the cached capability preamble. Never
    // raises an authorization prompt of its own.
    void updateTabVisibility();
    // Logical tab visibility (the read-only test seam): true only when the
    // tab has something to show, independent of the tab-bar's actual index.
    bool snapshotsTabVisible() const;
    // Whether the active scope's cached evidence offers the guarded
    // first-snapshot Enable/Install action. This uses the same parser and
    // fail-closed side-channels as the Boot capabilities row, so an empty
    // store stays reachable exactly when that row offers the enable flow.
    bool snapshotScopeCapable() const;
    bool bootEntriesTabVisible() const;
    // The 0.2.35 Kernels tab (the kernel-manager table): visible only when
    // the cached kernel section carries the D9 manager evidence lines
    // (fail closed — an older baseline never guesses a manager surface).
    bool kernelsTabVisible() const;
    QWidget *buildKernelsPage();
    void refreshKernelManagerTable();
    void updateKernelManagerActions();
    // The kernel-manager row-height pass (the capabilities-table discipline):
    // each row's height derives from the wrapped cell content at the CURRENT
    // column widths, so no cell text is cut at any column width.
    void resizeKernelManagerRows();
    // The kernel-manager column pass (the user's review): the columns
    // distribute MORE EVENLY BY CONTENT — each column is sized from its
    // content's natural widths (the sizeHint-driven proportional distribution
    // across the available width), so cells avoid wrapping unless the space
    // genuinely requires it (wrapping only as the last resort at the narrow
    // end).  The right action pane and the minimum-size scroll discipline
    // stay.
    void distributeKernelManagerColumns();
    void dispatchKernelManagerVerb(const QString &verb, const QString &kernelVersion,
                                   const QString &family = QString());
    // The in-place post-action mutation (the user's ruling: the cached rows
    // must stay — only the changed record/fields mutate at the completion
    // marker, from the action's known outcome).  Applies the mutation to the
    // captured pre-invalidation kernel section, writes the honest interim
    // back into the cache and re-renders; an empty captured section renders
    // the gate state (genuinely no cached evidence).  The scheduled
    // regeneration still replaces the mutated state when the fresh
    // diagnostic lands (the single source of truth).
    void applyKernelManagerCompletionMutation(const QString &sectionBefore,
                                              const QString &transcript);
    // The pure text patch: the cached kernel section mutated per the
    // kernels-family change-status lines in the transcript (the raw status
    // keys ARE the verbs — never folded).  `version` is the remembered
    // dispatch identity (the fallback for the bare `changed` statuses that
    // carry no param).
    static QString mutateKernelManagerSectionAfterAction(const QString &section,
                                                         const QString &transcript,
                                                         const QString &version);
    // The additional-kernel install surface (the user's finding): the
    // candidate list dialog (the vendor flavors + the honest mainline row)
    // opened by the Load additional kernels button.
    void showKernelCandidatesDialog();
    QString kernelManagerGateReason() const;
    // Stable logical-tab model. The AppTab enum stays the fixed logical index;
    // these map between the logical identity and the QTabWidget's actual index
    // (which shifts when a dynamic tab is removed/inserted).
    bool logicalTabPresent(int logicalIndex) const;
    void applyTabVisibility(int logicalIndex, bool visible, QWidget *page,
                            const QString &iconName, const QString &title,
                            const QString &tooltip);
    void showLogicalTab(int logicalIndex);
    void resizeSnapshotRows();
    void populateDeviceTree(const QList<DeviceNode> &devices);
    void updateHostSystemSummary(const QList<DeviceNode> &devices);
    void addDeviceItem(QTreeWidgetItem *parent, const DeviceNode &node);
    void indexDevice(const DeviceNode &node);
    void updateDeviceDetails();
    // The Selected-drive-details pane is STICKY (the 2026-12 systems-details
    // ruling): it keeps the last shown drive across tab round-trips and
    // device-tree rebuilds, and only an explicit user selection change or a
    // scope transition re-points it.  A rebuild (a background re-scan or a
    // Settings filter toggle, which can run while another tab is current)
    // therefore re-renders the pane from the recorded identity instead of
    // wiping it to the placeholder state.  Pure display state — never
    // diagnostic evidence; a preview/details render triggers no diagnostics
    // and touches no cache.
    void resyncDeviceDetailsAfterRebuild();
    // The empty-selection placeholder render (labels "—", Select Target and
    // Unlock disabled, the unlock-status hint).
    void clearDeviceDetailsPane();
    // Round 152.1 (Item B): the helper-confirmed tree-row status for a
    // top-level disk ("Linux detected — %1" when the round-152 target facts
    // exist for that disk, empty otherwise — the caller keeps the inventory
    // status).  Presentation only; the device tree stays inventory-based.
    QString treeStatusForDisk(const QString &path) const;
    void showHostDetails();
    void selectHostForMaintenance();
    // Leaves explicit running-host maintenance through the single shared path
    // (button state, scope labels, session scope, authorization affordance).
    // Returns true when maintenance was active and has now been deselected.
    bool exitHostMaintenanceMode();
    void setHostDefaultBootEntry();
    void showDeviceDetails(const DeviceNode &disk, bool allowRepairTarget, const DeviceNode *inspectedNode = nullptr);
    void setPreviewTarget();
    void unlockSelectedTarget();
    void updateTargetLabels();
    void updateCommittedTargetVisual();
    void updateFileCopyDirection();
    void updateFileCopyControls();
    void browseFileCopyDestination();
    void browseFileCopySource();
    void addSourceFiles();
    void addSourceFolder();
    void removeSelectedSources();
    void clearSourceList();
    void runFileCopyPreview();
    void runFileCopy();
    bool fileCopyReady(QString *reason = nullptr) const;
    // The shared read-only repaired-system folder browser (the custom chroot
    // picker): walks the selected repair tree through the helper's per-request
    // temporary mounts, shows the in-chroot directory tree, and returns the
    // chosen ABSOLUTE IN-CHROOT path (empty when cancelled). Used by the
    // Host → Repair destination browse and the Repair → Host source browse.
    QString runRepairFolderBrowser(QWidget *parent, const QString &initialPath);

    // ---- Boot entries (UEFI firmware entry manager; host and target scope) ----

    QWidget *buildBootEntriesPage();
    // allowCachedProof is reserved for the scheduled post-diagnostics refresh:
    // it may render a locally proven empty BIOS firmware inventory. Manual
    // loads always re-probe through the helper.
    void refreshBootEntries(bool allowCachedProof = false);
    void populateBootEntriesTable();
    void updateBootEntriesControls();
    // Clears the live firmware/menu models and every staged mutation without
    // contacting the helper. The scope-cache invalidation wrapper below also
    // cancels a pending automatic refresh and drops the active scope's parked
    // copy so a later scope round-trip cannot resurrect stale actionable rows.
    void clearBootEntriesModels();
    void clearBootEntriesAfterFailedTargetDiagnostics();
    // Round 16 (ITEM 3): re-applies the 65/35 page-budget default (or the
    // content-hugging minimum for a user-adjusted handle) for the CURRENT Boot
    // entries view.  remainingRetries bounds the convergence chase: the first
    // pass after the page becomes visible can still read stale layout geometry
    // (the hidden-tab auto-load), so a pass that could not measure the real
    // budget retries once on the next event-loop turn instead of leaving the
    // comfortable seed in place on the FIRST show.
    void rebalanceBootEntriesCurrentView(int remainingRetries = 2);
    void moveBootEntry(bool up);
    void applyBootEntryOrder();
    // Round 79 (plan-boot-menu-reorder §5): the Boot menu table-only reorder
    // (depth-0 rows only) and the Save committing the order through the
    // verified grub-reorder helper verb.
    void moveGrubMenuEntry(bool up);
    void applyGrubMenuOrder();
    void deleteSelectedBootEntry();
    void renameSelectedBootEntry();
    // Runs the EFI/UKI bootloader repair (`efi` stage) for the active Boot
    // entries scope to re-create or re-label missing firmware entries.
    void restoreBootEntries();
    // Handles the inline Label-cell edit: rejects a blank/whitespace label
    // (reverting the cell), cancels a staged rename when the label is edited
    // back to the persisted value, and otherwise stages the pending rename
    // (no helper write; Save commits it through the verified helper).
    void bootEntryLabelChanged(int row, int column);
    // Read-only GRUB boot-menu view: loads the helper's grub-list protocol for
    // the active scope and renders it without any editing affordance.  When the
    // GRUB menu is absent (BIOS/extlinux systems), it falls back to the helper's
    // extlinux-list protocol and renders the equivalent extlinux/syslinux menu.
    void refreshGrubMenu(bool allowCachedProof = false);
    void populateGrubMenuTable();
    void populateExtlinuxMenuTable();
    void populateGrubLegacyMenuTable();
    // True when the Boot entries actions are usable: either Host Maintenance is
    // active on the resolvable running host, or a repair target is selected and
    // resolvable, with a privileged session established. There is one UEFI
    // firmware (the running host's NVRAM), so both scopes manage the same
    // NVRAM; the selected target's entries are those whose PARTUUID points at
    // the target ESP.
    bool bootEntriesReady(QString *reason = nullptr) const;
    // Resolves the active Boot-entries scope identity: Host Maintenance names
    // the running host (m_hostPrimaryPath/m_hostPrimaryComponentPath); a
    // selected repair target names m_previewTargetPath/m_previewTargetComponentPath.
    void bootEntriesScopeIdentity(bool *isHost, QString *disk, QString *root) const;
    // The per-scope cache key ("host:<disk>" / "target:<disk>", empty when no
    // scope is selected) derived from bootEntriesScopeIdentity().  A single
    // source of truth so refreshBootEntries()/refreshGrubMenu() can capture it
    // before a privileged request and re-validate it afterwards without
    // re-deriving the format from updateBootEntriesControls().
    QString bootEntriesScopeCacheKey() const;
    static BootEntriesInventory parseBootEntriesOutput(const QString &output);
    static GrubMenuInventory parseGrubMenuOutput(const QString &output);
    static ExtlinuxInventory parseExtlinuxOutput(const QString &output);
    static GrubLegacyInventory parseGrubLegacyOutput(const QString &output);

    // ---- Snapshots, shell and File Copy --------------------------------------

    void updateSnapshotControls();
    // Round 232 (the snapshot-tab button gating audit): whether a snapshot-tab
    // operation chain currently owns the single-request gate — the inventory
    // reload, the post-delete/post-create/post-rollback diagnostics
    // regeneration, or any other privileged request.  While busy the snapshot
    // actions are disabled with the honest busy reason instead of being left
    // clickable to hit the request-gate decline; they re-enable at the chain
    // completion (the regeneration-completion hook + the reload completion).
    bool snapshotTabBusy() const;
    QString snapshotTabBusyReason() const;
    void updateSnapshotScopeDetails();
    // F5 B1 (P3/P4): the honest disabled-hint reason for the Home-scope
    // action buttons — the fail-closed home state the inventory reported
    // (no-snapper-home-config / home-config-name-unknown), localized; the
    // fallback text when no honest reason is available (an empty store keeps
    // the neutral wording).
    QString homeScopeDisabledReason(const QString &fallback) const;
    void clearSnapshotResults();
    void scheduleSnapshotPreload();
    void probeSnapshotStorePresence();
    // Round 73 (A1, Fedora stuck-indicator): disarms the armed "queued behind
    // the running operation" snapshot state when a deferred load is resolved
    // WITHOUT dispatching a new request (an already-loaded scope, an in-flight
    // request for the same scope, a scope that was cleared, or a completed
    // matching load), and logs the explicit resolution. Only logs when the
    // queued state was visibly armed, so ordinary bookkeeping stays quiet.
    void resolveDeferredSnapshotQueuedState(const QString &reason);
    // Loads the Btrfs snapshot inventory.  The automatic background preload
    // (background=true) runs silently so a scope switch never flashes the
    // Btrfs busy label over the diagnostics run that owns it; a manual Load
    // Snapshots click (background=false) keeps the normal busy indicator.
    void loadSnapshots(bool background = false);
    // Scope-aware Btrfs inventory accessors. In Host Maintenance they name the
    // running host; otherwise the committed repair target. The helper command
    // follows the scope (host-snapshots vs snapshots) and the identity is the
    // result-cache key the preload/request paths compare against.
    QString snapshotDiskPath() const;
    QString snapshotComponentPath() const;
    QString snapshotHelperCommand() const;
    QString snapshotScopeIdentity() const;
    // Target + resolved component identity of the Btrfs inventory a preload or
    // request serves. Empty when no scope is committed.
    QString snapshotScopeKey() const;
    // Running-host rollback capability from the cached host capability
    // preamble. Fails closed when the host diagnostics have not run.
    bool hostSnapshotRollbackAvailable(QString *reason = nullptr) const;
    // Scope-neutral snapshot-rollback capability: host scope consumes the
    // cached `Host snapshot rollback:` evidence, target scope the cached
    // `Snapshot rollback:` evidence. Fails closed when the active scope's
    // diagnostics have not run.
    bool snapshotRollbackAvailable(QString *reason = nullptr) const;
    // Round 146 (ITEM 2): whether the guarded manual snapshot creation is
    // available for the active scope. Fails closed like the rollback, but
    // only the prerequisites the CREATION needs block it (a rollback-only
    // refusal such as separate-boot does not).
    bool manualSnapshotCreateAvailable(QString *reason = nullptr) const;
    // F5 B1 (D9): the HOME-scope capability gates.  The home rollback gate
    // consumes the cached `Home snapshot rollback:` / `Host home snapshot
    // rollback:` evidence (the second capability row); the home create-gate
    // is the manualSnapshotCreateAvailable twin — only the home action
    // prerequisites (missing packages/config/name/store) block it, so a
    // rollback-only refusal never blocks the home create/delete verbs.  Both
    // fail closed on missing evidence.
    bool homeSnapshotRollbackAvailable(QString *reason = nullptr) const;
    bool manualHomeSnapshotCreateAvailable(QString *reason = nullptr) const;
    // The cached home store-state line for the active scope (the `Snapshot
    // home store state:` / `Host snapshot home store state:` capability
    // evidence — the same single truth the home create-gate consumes); empty
    // when the evidence is absent.  The Home-scope dropdown gating consumes
    // it: a state that PROVES no separate home store disables the Home
    // option with the honest reason (never a Home view that silently rides
    // the root).
    QString cachedHomeStoreStateLine() const;
    // Running-host rollback flow and its persisted reboot-required state.
    void rollbackHostSnapshot(const QString &snapshotId);
    // F5 B2 (P5): the home snapshot rollback flow (the plan/confirm surface,
    // the scoped invalidation and the home staged presentation).
    void rollbackHomeSelectedSnapshot(const QString &snapshotId);
    void setHostRebootRequired(const QString &snapshotId, const QString &undoPoint = QString());
    void clearHostRebootRequired();
    void updateHostRebootBanner();
    // Round 230 (the no-divergence ruling): the shared staged-rollback
    // success popup (Reboot Now / Later) — the host root and host home
    // staging both ride it with their own facts; returns true when the user
    // chose Reboot Now.
    bool runStagedRollbackSuccessPopup(const QString &title, const QString &text,
                                       const QString &informativeText);
    // Round 230 (the no-divergence ruling): the shared startup/tab-entry
    // reconstruction folding BOTH families' persisted staged records into
    // the pending set (idempotent) — the persisted record lights the banner
    // + the Cancel buttons at launch and on Snapshots-tab entry.
    void reconstructStagedRollbackRecords();
    // Round 232 (the stale-record lifecycle): the running-host staged-state
    // probe — the helper's read-only `host-snapshots staged-state` action
    // reports the LIVE three-way verdict for both families; a live staging
    // re-lights the banner + the Cancel even when the persisted record was
    // cleared by an earlier outcome, and a proven resolved state renders the
    // honest stale line.
    void probeHostRollbackStagedState();
    // Round 189 (the robust cancel): true when the persisted rebootRequired
    // record claims a staged rollback but the cached running-host capability
    // evidence reports a canonical running root (no -rollback-before- name) —
    // the staging was already reversed on disk and the record is stale.
    bool hostRebootRecordStaleAgainstEvidence() const;
    // D7 (the home twin): true when the persisted home-rollback pending entry
    // claims a staged home rollback but the cached running-host capability
    // evidence reports a canonical running home (no -rollback-before- name in
    // the helper's `running home` fact) — the home staging was already
    // reversed on disk and the reminder is stale.  Missing or unresolvable
    // evidence fails closed to the record's claim (never a false stale).
    bool homeRebootRecordStaleAgainstEvidence() const;
    // The stale-reminder self-clear: when FRESH running-host capability
    // evidence proves the staged rollback already reversed (the helper's own
    // read-only running-root probe — the round-189 cross-check), the
    // persisted rebootRequired* record clears itself instead of waiting for
    // the user's Cancel click.  Re-renders the banner either way.
    void reconcileStaleHostRollbackReminder();
    // True for either the legacy rollback flag or a generalized rollback entry.
    bool rollbackRebootPending() const;
    void confirmAndRebootHost();
    // Round 231 (plan §1 item 23): the reboot-request core — the busy scope,
    // the `host-reboot` privileged request and the HOST_REBOOT_SCHEDULED=1 /
    // not-scheduled handling.  confirmAndRebootHost() keeps its single
    // confirmation dialog in front of this core (the persistent banner's
    // guard — that path is one prompt, never two); the rollback-success
    // popup's Reboot Now calls it DIRECTLY — the click is the confirmation.
    void requestHostReboot();
    // Round 185 (ITEM 1): the deliberate un-stage of a pending running-host
    // rollback — the Cancel button next to Reboot Now | Later.  The helper's
    // in-window CONFIRM is the single confirmation (the round-134 one-popup
    // invariant); a success clears the staged banner + the rebootRequired
    // record and re-loads the snapshot inventory.
    void confirmAndCancelHostRollback();
    void confirmAndCancelCurrentHostRollback();
    bool homeRollbackCancelRebootPending() const;
    // D7b (the chained home replacement warning): true while a running-host
    // /home rollback is genuinely staged (the banner's numbered-line state);
    // false on a proven resolved state (the stale-line state — a new rollback
    // there is the FRESH staging, never a chained replacement).  A missing or
    // degraded probe verdict fails closed to the record's claim.
    bool hostHomeRollbackStagedPending() const;
    QString currentBootId() const;
    void reconcileHostRebootRequired();
    // F1 (plan-reboot-required-evidence): the generalized reboot-required
    // state.  One entry per pending repair; the host-scope entries persist
    // under rebootRequired/<key> (detail/at/bootId) and render on the
    // existing host banner; the target-scope entries persist note-only under
    // rebootRequired/target/<encoded identity>/<key> (D3 — never the host
    // boot id, no fake detection).  The marker state outlives the diagnostic
    // cache by design (the round-14 class): the banner reads ONLY this store.
    struct PendingRebootEntry {
        QString key;
        QString detail;
        QString at;
        QString bootId;
    };
    void loadPendingReboots();
    // The load-time normalization of persisted reboot-required records (the
    // user's TUXEDO finding): a pre-round-17 record still carries the
    // verbose detail (a generic artifact phrase + the em-dash scope tail).
    // The load path strips the known scope tails and empties the exact
    // round-17 dropped generic phrases — an identifier-bearing detail (the
    // kernel version, the display manager name) or an unknown/future shape
    // is returned as-is (fail-safe: never touch a detail we do not
    // recognize).  The normalized value is persisted back, so the config
    // self-cleans on the next save.
    QString normalizeRebootRequiredDetail(const QString &detail) const;
    void migrateLegacyRollbackKeys();
    void persistPendingReboot(const PendingRebootEntry &entry);
    void persistTargetPendingReboot(const QString &identity,
                                    const PendingRebootEntry &entry);
    void removePersistedReboot(const QString &key);
    void removePersistedTargetReboot(const QString &identity, const QString &key);
    void recordRebootRequired(const QString &key, const QString &detail,
                              bool hostScope);
    void clearRebootRequired(const QString &key, bool hostScope);
    // Returns the host-scope reminder descriptions that remain after the
    // ordered marker/clear records are applied.  A clear-only transcript
    // therefore returns empty and never raises the reboot popup.
    QStringList recordRebootRequiredFromOutput(const QString &output, bool hostScope);
    QString rebootRepairLabel(const QString &key) const;
    // The minimal-label rendering (the user's 2026-12-11 ruling): the
    // reboot-required record's detail carries only a real identifier (the
    // kernel version, the display manager name, ...) or nothing at all —
    // the generic artifact phrases and the scope tail are gone.  An empty
    // detail renders as just "Reboot required for <repair>": the existing
    // translated format string must not dangle its detail separator, so the
    // empty-detail line is trimmed of the trailing separator the empty %2
    // substitution leaves behind (every catalog places %2 last, so the
    // residue is only the colon + surrounding whitespace).
    QString rebootRequiredEntryLine(const QString &key,
                                    const QString &detail) const;
    // F1 (P2): the shared completion popup (Reboot Now / Later) for host
    // markers that survive a completed repair transcript — the same surface
    // the runRepairHelper completion shows; the per-flow completions
    // (boot-entry-save, Make Default) call it with their collected entries.
    void showRepairRebootRequiredPopup(const QStringList &entries);
    // Round 174 (ITEM 1): the target-side staged-rollback informational
    // banner — the host's below-title staged message WITHOUT the reboot
    // affordance (the recovery host never reboots the offline repair target;
    // the round-171 ruling).  Session-scoped: it clears together with the
    // snapshot inventory on a scope change and carries no persisted state.
    // Round 222 (plan §1 item 16): the preserved undo-point NAME rides along
    // (the round-189 record pattern) so the Cancel verb can pass it to the
    // helper.
    void setTargetRollbackStaged(const QString &snapshotId,
                                 const QString &undoPoint = QString());
    void updateTargetRollbackBanner();
    // Renders parsed snapshot rows into the inventory with numeric/date sort
    // keys and the round-146 single-first default ordering; the type filter
    // and the row visibility are applied by applySnapshotFilter().
    void populateSnapshotTable(const QList<SnapshotInventoryRow> &rows);
    // The snapshot-list-integration round: ONE row renderer shared by
    // populateSnapshotTable() and the optimistic create-completion add —
    // identical cells, roles and tooltips, so the reconciliation never
    // produces a different row shape.
    void appendSnapshotTableRow(const SnapshotInventoryRow &snapshot);
    // The optimistic create-completion add: the action's own verified
    // SNAPSHOT_CREATED_ID[_HOME] evidence lists the created snapshot
    // IMMEDIATELY (before the reload); never fabricated, duplicate-safe and
    // re-baselined by the X3 reload.
    void addOptimisticSnapshotRow(const SnapshotInventoryRow &row);
    // The optimistic delete-completion remove: the action's own verified
    // per-id `deleted` outcomes remove the rows IMMEDIATELY; re-baselined
    // by the X3 reload.
    void removeSnapshotRowsByIds(const QStringList &ids);
    // Round 146 (ITEM 2) + F5 P1: applies the All/Single/Pre/Post type filter
    // AND the Root/Home scope filter to the snapshot inventory rows (the raw
    // type stored in the Type column's UserRole, the per-row scope tag in the
    // id column's UserRole + 2).  Row visibility only.
    void applySnapshotFilter();
    // A non-Btrfs repair target has no Btrfs snapshot inventory. This is an
    // informational outcome: the Snapshots page states the applicability and
    // nothing is recorded at ERROR level.
    void showSnapshotInventoryNotApplicable(const QString &fileSystem);
    void inspectSelectedSnapshot();
    void rollbackSelectedSnapshot();
    void deleteSelectedSnapshots();
    // Round 228 (ITEM 2): the staged-state re-resolution probe — dispatched
    // after each completed target-scope inventory load; re-shows the staged
    // banner + Cancel when the helper's read-only probe resolves a pending
    // staged rollback (the round-227 persisted record + the preserved-root
    // scan), so the staged state survives an app restart.  (The round-226
    // curated renderSnapshotDetailsPane() was REMOVED round 228 ITEM 3 — the
    // pane content reverted to the original rich presentation.)
    void probeTargetRollbackStagedState();
    // Round 146 (ITEM 2): the guarded manual snapshot creation flow (the
    // helper's snapshots/host-snapshots create verb with the CONFIRM prompt;
    // a success reloads the snapshot inventory).
    void createSnapshot();
    // Round 12b/13 (the maintainer's UX rulings): the completion
    // auto-inspect — after a successful snapshot CREATE (round 12b) or a
    // successful DELETE (round 13), the pane follows the two-step flow:
    // the concise completion outcome, then the background inventory reload
    // (the bounded poll below), the resolved snapshot's read-only inspect
    // (the shared verb + the BusyOperationScope discipline) and the PURE
    // snapshot details (the round-229 presentation).  The create resolves
    // the newest "Boot Bitch manual snapshot" row; the delete resolves the
    // SELECTED sibling (the visible row above the deleted range — the pane
    // renders the row the list highlights).  The failure paths are HONEST — the
    // concise outcome plus a one-line note (unresolvable / inspect-failed /
    // empty store), never a fabricated dump, never a blocking popup.
    void scheduleSnapshotAutoInspect(const QString &outcomeText,
                                     bool resolveLatestRemaining,
                                     const QString &unresolvedNote,
                                     const QString &inspectFailedNote,
                                     const QString &emptyNote,
                                     const QString &expectedDescription
                                         = QStringLiteral("Boot Bitch manual snapshot"),
                                     const QString &previousSiblingId = QString());
    void cancelSnapshotAutoInspect();
    // Round 14 (item 3): the explicit Load Snapshots press completes with the
    // newest VISIBLE row selected (the table's presentation order — the row
    // the user sees at the top; the selection + the scroll-to) and the
    // read-only inspect filling the pane with its PURE details (the round-229
    // presentation).  The honest fallbacks: an empty store keeps the honest
    // inventory message; a failed or line-less inspect appends the one-line
    // note to the load message — never a fabricated dump, never a blocking
    // popup.  Automatic loads (the scope-entry preload, the X3 reloads and
    // the deferred retry) do NOT auto-select — they keep the honest
    // "Loaded N …" idle state.
    void selectLatestVisibleSnapshotAndInspect();
    // The shared read-only inspect request: the BusyOperationScope
    // discipline, the inspecting log line, the inspect verb and the
    // completion/failure log line.  The caller renders the outcome.  F5 B1
    // (P3): the scope argument routes the HOME inspect through
    // `--scope home` — the same numeric id exists in BOTH stores, so the
    // root verb must never resolve a home row.
    QString runSnapshotInspectRequest(const QString &snapshotId, bool *succeeded,
                                      const QString &scope = QString());
    // The round-229 pure-details render, shared by the manual inspect and
    // the completion auto-inspect: the inspect output from its first
    // "Snapshot: <id>" line onward.  F5 B1 (P3): the "Home snapshot: <id>"
    // anchor of the home inspect is the scope-aware twin.  Returns false
    // when the output carries no such line (the caller chooses the honest
    // fallback presentation).
    bool renderSnapshotInspectDetails(const QString &output);
    void runChrootShellCommand();
    // Session-scoped (in-memory only) command history navigation for the
    // Chroot/Host shell command field. +1 steps Up (toward older entries),
    // -1 steps Down (toward newer entries); -1 also returns to the saved
    // draft once past the newest entry.
    void stepChrootShellHistory(int direction);
    void clearChrootShellOutput();
    // Shared Host/Chroot shell transcript append. The wrapped pane follows the
    // newest output only when it already shows the end, so a user reading
    // earlier output (or selecting text) keeps their position.
    void appendShellOutput(const QString &text);
    bool shellOutputAtBottom() const;
    bool shellCommandReady(QString *reason = nullptr) const;
    // Shared gate for the Chroot/Host Shell Run Command button and its
    // tooltip. While a diagnostics generation/refresh is in flight
    // (m_evidenceRefreshInProgress or m_diagnosticsRunInProgress) the button
    // is disabled with a clear reason so no command can run against a
    // half-refreshed evidence state; it re-enables when the refresh completes.
    void updateShellRunButtonState();
    void updateChrootShellMode();
    // APT release-info-change handling for user-run Chroot/Host shell commands.
    // The metadata-refresh repair stage names the affected repositories and
    // retries once with Acquire::AllowReleaseInfoChange=true; these helpers
    // provide the same detection and retry-command construction for the shell
    // so a vendor Origin/Label/Suite/Codename/Version change is never a dead
    // end. The option is confined to the retried command and never relaxes
    // signature, key or package verification.
    static bool outputHasAptReleaseInfoChange(const QString &output);
    static QStringList aptReleaseInfoChangedRepositories(const QString &output);
    static QString aptReleaseInfoChangeDetails(const QString &output);
    // Returns the command with -o Acquire::AllowReleaseInfoChange=true inserted
    // directly after the apt/apt-get/aptitude executable, or an empty string
    // when the command is not a confidently recognized apt-family command
    // (unknown prefixes, unterminated quotes, unsupported shell wrappers).
    static QString aptReleaseInfoChangeRetryCommand(const QString &command);

    // ---- Application log and session logs ------------------------------------

    void saveLogAs();
    // Clears the on-screen action register and, when cached diagnostics are
    // warm (with confirmation), also clears the diagnostic caches so the repair
    // tool gates fail closed until diagnostics are regenerated.
    void clearActionRegister();
    void appendLog(const QString &message, const QString &level = QStringLiteral("INFO"),
                   LogEntryKind kind = LogEntryKind::Application);
    // Appends a recurring one-line status (device scan, diagnostic run framing,
    // automatic regeneration, authorization, stale notice) under a stable
    // identity. A repeat replaces the previous entry for the same identity at
    // the newest position instead of accumulating a copy per cycle, while
    // everything else keeps append-only history.
    void appendStatusLog(const QString &identity, const QString &message,
                         const QString &level = QStringLiteral("INFO"),
                         LogEntryKind kind = LogEntryKind::Application);
    QString trackedEntryIdentity(const QString &entry) const;
    // Round 58 (the Fedora env-validation trace): stamps one phase marker
    // ("[EVAL-TIMING] <phase> (+<ms> since process start)") into the app
    // session log.  Armed only when BOOT_BITCH_EVAL_TIMING=1 — the real-app
    // measurement path (the user's Run All click), never active in ordinary
    // use.
    void evalTimingLog(const QString &phase);
    QString currentLogScopeKey() const;
    // Diagnostic status identities are derived from exactly the fields the
    // status text contains, so two identities can never share an entry text
    // (which would make text-based replacement ambiguous).
    QString diagnosticRequestTitle(bool hostScope, const QString &key) const;
    // Stable English machine-readable identity for a diagnostic request's
    // status-log entry. It deliberately mirrors the pre-localization titles
    // (the four exact "Run … diagnostics" / "Read-only … diagnostic" strings)
    // so the status replacement key is locale-independent; the displayed
    // message uses diagnosticRequestTitle() instead.
    QString diagnosticRequestIdentity(bool hostScope, const QString &key) const;
    QString diagnosticStartStatusIdentity(bool hostScope, const QString &key) const;
    QString diagnosticCompletionStatusIdentity(bool hostScope, const QString &key) const;
    QString diagnosticRequestStatusIdentity(bool hostScope, const QString &key) const;
    void appendDiagnosticRunStartStatus(bool hostScope, const QString &key);
    void appendDiagnosticRunCompletionStatus(bool hostScope, const QString &key,
                                             bool succeeded);
    QString sessionLogDirectory() const;
    QStringList sessionLogFiles() const;
    QString sessionLogLabel(const QString &path) const;
    QString sessionLogScopeSummary(const QString &path) const;
    QString sessionLogGenerationTime(const QString &path) const;
    QString detectedDistributionFamily() const;
    // Backend detection parsed from the cached read-only diagnostics.  Stage
    // labels and Settings text derive from these detected backends, never from
    // the distribution family.
    QString currentScopeEvidence() const;
    // Round 13: the session-persistent per-scope wording evidence.  Backend
    // wording reads from this once evidence has landed for a scope (it is
    // never invalidated with the diagnostic cache); capability gates keep
    // reading the cache itself and fail closed as before.
    QString wordingEvidence() const;
    void absorbWordingEvidence(bool hostScope);
    void resetTargetWordingForIdentityChange();
    QStringList detectedPackageManagers() const;
    QString detectedServiceManager() const;
    QString detectedInitramfsBackend() const;
    QString detectedBootloaderBackend() const;
    // True when the cached evidence names the guarded rpm/dnf package backend
    // (Fedora/RPM family).  The package stage labels use the Fedora wording
    // only for a single detected manager; mixed-manager targets keep the
    // generic wording.
    bool detectedRpmBackend() const;
    // Short example commands for the Shell tab's command-field hint, derived
    // from the current scope's detected package-manager backends (native-first
    // order): apt/dpkg -> "apt update, apt upgrade", pacman -> "pacman -Syu",
    // apk -> "apk update, apk upgrade", rpm/dnf -> "dnf check-update, dnf
    // upgrade".  Empty when the cached evidence names no backend (the caller
    // keeps its generic hint).
    QString shellExampleCommands() const;
    // True when the detected GRUB backend uses Fedora's grub2 tooling and
    // paths (grub2-mkconfig, /boot/grub2, grub2-editenv) rather than the
    // Debian/Arch grub-* names.
    bool detectedGrub2Backend() const;
    // Name of the detected graphical login manager ("GDM", "GDM3", "SDDM",
    // ...) parsed from the cached display evidence; empty when the evidence
    // names no specific manager.
    QString detectedDisplayManagerName() const;
    // Display name of the detected kernel-module build system ("akmods" for
    // Fedora/rpm, "AKMS" for Alpine/apk, otherwise "DKMS"), parsed from the
    // cached backend profile's `Module build system:` evidence line.  The
    // capability gate itself stays on the `Repair tool dkms:` line; this label
    // only selects the user-visible wording and falls back to DKMS with no
    // evidence.
    QString detectedModuleBuildSystemLabel() const;
    // Localizes a helper transcript for DISPLAY: the helper's `msg:` lines plus
    // a rewrite of the stable `dkms` module-build key token to the detected
    // build-system name (AKMS / AKMODS / DKMS). The cached evidence and every
    // parser keep the machine-read `dkms` key; this is the display layer only.
    QString displayLocalizedHelperOutput(const QString &raw) const;
    // Round 34 (translation completeness): the diagnostic REPORT pane's display
    // form — displayLocalizedHelperOutput() plus the report boilerplate and
    // static section headings translated at the rendering layer. Display-only:
    // the raw cache, the session log and every parser keep the machine
    // contract untouched.
    QString localizedDiagnosticReport(const QString &raw) const;
    // Short-action labels that name the detected module-build system verbatim:
    // "Rebuild DKMS modules"/"Rebuild akmods modules"/"Rebuild AKMS modules"
    // and the button form "Rebuild DKMS"/"Rebuild akmods"/"Rebuild AKMS".
    QString rebuildModuleStageText() const;
    QString rebuildModuleActionText() const;
    // Package-manager family key ("debian", "arch", "fedora", "alpine") for
    // the missing-Polkit-agent hint. The active scope's detected backend
    // profile is authoritative; the running host's own /etc/os-release is the
    // fallback so a failure before the first diagnostic run still names the
    // local package manager. Empty means no supported family was detected and
    // the hint must stay generic.
    QString detectedAuthorizationFamily() const;
    // Desktop environment key ("xfce", "mate", "lxde", "gnome") from the
    // running session's environment. The Polkit agent is a desktop-session
    // component, so this evidence is deliberately host-local and never taken
    // from the repair target's profile.
    QString authorizationDesktopKey() const;
    // Distribution/desktop-aware fix appended to a missing-agent
    // authorization failure. Never names another distribution's package
    // command; no detected family keeps the generic package-free wording.
    QString authorizationAgentHint() const;
    // Composes the user-facing authorization failure (stable prefix, last
    // pkexec output line, agent hint) for the current scope.
    QString authorizationFailureMessage(const QString &detail) const;
    bool adoptActiveSessionLog();
    void restoreSessionScopeFromLog(const QString &logText);
    void flushPendingSessionEntries();
    void updateSessionScope();
    void createSessionLogFile(const QString &scopeLabel, const QString &disk,
                              const QString &component, const QString &family);
    void appendSessionScopeMarker(const QString &scopeLabel, const QString &disk,
                                  const QString &component, const QString &family);
    void writeSessionLogEntry(const QString &entry);
    void closeSessionLogFile();
    void refreshSessionLogList();
    void displaySessionLog(const QString &path);
    void startNewSessionLog();
    void addSessionNote();
    void deleteSelectedSessionLog();
    // Round 75 (mid-run log deletion): a genuinely concurrent one-shot
    // privileged helper invocation for the session-log-delete housekeeping
    // verb.  The helper broker answers one request at a time, so while
    // another request holds the single-request gate the delete cannot use
    // the established session; this runs an independent helper process
    // instead (the verb needs no target mount, no per-disk lock and no
    // session state, so a concurrent run is safe).  Bounded wait, fail
    // closed; returns the captured transcript (the `Session log delete:`
    // markers included).
    QString runOneShotSessionLogDelete(const QStringList &arguments);
    // Builds the pkexec/helper invocation (program + arguments) shared by the
    // persistent session launch and the concurrent one-shot runs.  Returns
    // false with *error set when the helper cannot be resolved.
    bool buildPrivilegedInvocation(const QStringList &verbArguments,
                                   QString *program,
                                   QStringList *processArguments,
                                   QString *error);
    void pruneSessionLogs();
    // Round 51 (modern-side log deletion): flushes the startup-retention
    // queue — session files pruneSessionLogs() could not remove with the
    // unprivileged GUI process (root-owned logs from elevated sessions) —
    // through the authenticated session-log-delete helper verb, once the
    // privileged channel is established and free.  Never prompts for
    // authorization itself; a failure keeps the queue for the next attempt.
    void flushPendingPruneLogDeletes();
    static QStringList parseSessionLogEntries(const QString &text);
    void appendDiagnosticLog(const QString &key, const QString &title,
                             const QString &scope, const QString &result,
                             bool succeeded);
    // Adopts the component named by the helper's "Root component fallback"
    // evidence when a privileged target diagnostic had to move away from the
    // committed component. Keeps the committed target, later requests and the
    // log on the one resolved system.
    bool reconcileResolvedTargetComponent(const QString &output);
    // Round 152 (Item B): absorbs the helper-confirmed target facts from a
    // successful read-only "Repair Target" diagnostic result (the environment
    // section's byte-stable fact lines).  Merge-on-match: a run without these
    // lines never clears previously stored facts.  Returns true when at least
    // one fact line was stored (the caller re-renders the Systems details
    // pane for the current selection).
    bool absorbHelperTargetFacts(const QString &output);
    void rebuildDiagnosticLogIndex();
    // Replaceable repair sections. repairLogSectionIdentity() namespaces a
    // repair tool/stage key with the active host/target scope so the same tool
    // re-run replaces its previous block while a different tool or scope stays
    // a separate block. beginRepairLogSection()/finishRepairLogSection()
    // bracket one repair cycle; every entry appended in between (start notice,
    // privileged completion line and captured helper output) is captured.
    QString repairLogSectionIdentity(const QString &key) const;
    void beginRepairLogSection(const QString &section);
    void finishRepairLogSection(const QString &section);
    void showAboutDialog();
    void showUsageHelp();

    // ---- Diagnostics and evidence gating -------------------------------------

    void updateDiagnosticDetails();
    // Diagnostics follow the Systems page: the protected Running Host while
    // Host Maintenance is active, otherwise the committed Repair Target. The
    // scope is derived, never independently selectable, so the cached results
    // and the run actions can never disagree with Systems.
    bool diagnosticHostScope() const;
    // Single actionable refusal for a running-host diagnostic request outside
    // the explicit host-maintenance scope. Returns true while host maintenance
    // is active; otherwise fills reason with the user-facing instruction.
    bool hostDiagnosticScopeAllowed(QString *reason = nullptr) const;
    void runSelectedDiagnostic();
    void runAllDiagnostics();
    void copyDiagnosticResults();
    void saveDiagnosticResults();
    void editTargetConfig();
    // A9-01: writes the edited target-file content to a private, mode-600,
    // O_EXCL-created temporary file under the GUI's log directory (never argv,
    // never the session log). The caller passes the path to the helper as
    // --content-file and unlinks the file on every completion path. Fails
    // closed: an existing file, an unwritable directory or a partial write
    // leaves nothing behind.
    bool writeConfigContentFile(const QByteArray &content, QString *path);
    QString diagnosticResultForKey(const QString &key) const;
    QString runTargetDiagnosticHelper(const QString &key, bool *succeeded = nullptr,
                                      bool showProgressDialog = false,
                                      const std::function<void(const QString &)> &outputLineSink = {});
    QString runHostDiagnosticHelper(const QString &key, bool *succeeded = nullptr,
                                    bool showProgressDialog = false,
                                    const std::function<void(const QString &)> &outputLineSink = {});
    // Round 108 (0.2.30 #10 — the round-54 M5 progressive-cache design):
    // commits one completed diagnostic section into the scope's per-section
    // register while the combined run is still streaming, and re-renders the
    // Diagnostics list rows so the section appears the moment it completes.
    // Purely progressive display: guarded by the running run and the
    // unchanged scope/identity, and the authoritative end-of-run commit
    // overwrites the value with an identical slice (the completion signal and
    // the invalidation model are unchanged).  Returns whether the commit
    // landed.
    bool commitProgressiveDiagnosticSection(bool targetScope, const QString &key,
                                            const QString &section);
    // Undoes the progressive commits (the failure/scope-change paths of a
    // combined run restore the exact pre-run cache state).
    void revertProgressiveDiagnosticSections(bool targetScope, const QSet<QString> &keys);
    // Round 200 (ITEM 3): the display walk-through re-emits its scoped
    // diagnostic sections at the per-switch/restore success marker (the
    // helper holds the single-request gate for the whole menu session, so
    // the regeneration runs inside the helper and lands here as a framed
    // block).  Commits exactly the display-switch map row's set (display,
    // package, backend, usage + the capability preamble) into the scope's
    // cache while the walk-through stays open; a section missing from the
    // block keeps its previous entry (fail closed).
    void commitWalkthroughScopedRegen(const QString &block, const QString &sessionKey = QString());
    // Round 118 (performance UX): paints the Diagnostics list row as running
    // (title + " …") while its section streams, restored to the plain title
    // when the section commits or the run ends.  The row state is display
    // only; the cache register and the gating never read it.
    void setDiagnosticRowRunning(const QString &key, bool running);
    void cacheTargetDiagnosticBundle(const QString &bundle);
    void cacheHostDiagnosticBundle(const QString &bundle);
    QString currentTargetDiagnosticCacheIdentity() const;
    void clearTargetDiagnosticCache();
    bool currentDiagnosticScopeReady(QString *reason = nullptr) const;
    bool currentScopeEvidenceStale(QString *reason = nullptr) const;
    // Optional proof consumed only by the scheduled boot-entry refresh. The
    // current-scope boot-evidence register must be fresh and contain the exact
    // legacy firmware line; the optional backend line must match exactly too.
    bool cachedBiosBootEvidence(QString *bootloaderBackend = nullptr) const;
    bool shouldScheduleEvidenceRefresh(QString *reason = nullptr, bool force = false) const;
    // Responsiveness batch 2: on a forced scope re-entry, ask the helper for
    // the cheap explicit freshness proof and reuse the preserved cache only
    // when it matches byte-for-byte.  Any uncertainty returns false and keeps
    // the existing full-refresh path.
    bool reuseCachedScopeEvidenceIfFresh();
    void scheduleEvidenceRefresh(const QString &reason, bool force = false);
    // Round 34 (translation completeness): maps a stable evidence-refresh
    // reason KEY to its localized display phrase (the reason keys stay the
    // locale-independent status-entry identity; only the displayed sentence
    // translates). Unknown keys and pre-localized phrases pass through.
    static QString localizedEvidenceRefreshReason(const QString &reason);
    void handlePrivilegedSessionEstablished();
    void runScheduledEvidenceRefresh();
    // Coalescing asynchronous boot-entries refresh that runs after successful
    // diagnostics (manual Run All, individual diagnostic, or automatic evidence
    // regeneration after a boot-affecting repair or scope change). A failed or
    // cancelled TARGET run clears the active inventory instead of repeating the
    // same failed target preparation. Read-only
    // (`efi-list`/`grub-list`/`extlinux-list`/`grub-legacy-list`); never raises
    // its own Polkit prompt and never runs while a privileged operation owns
    // the gate.
    void scheduleBootEntriesRefresh(const QString &reason);
    void runScheduledBootEntriesRefresh();
    // Round 31 (TUXEDO post-diagnostics race): true while any piece of the
    // deferred post-diagnostics background chain is still pending or in
    // flight — the boot-entries/GRUB-menu refresh (timer armed or request in
    // flight) and the Btrfs snapshot preload (deferred behind the gate or in
    // flight). While true, the repair gates stay closed so a repair can never
    // be dispatched against the gate a background request still holds (which
    // used to fail the repair with a refusal and force a full diagnostic
    // regeneration).
    bool postDiagnosticsChainPending() const;
    // Runs the work that arrived while a privileged request owned the gate:
    // one deferred Btrfs snapshot preload and at most one coalesced automatic
    // diagnostics regeneration for the current scope. Both were refused as
    // requests while the gate was held; neither is queued on the gate.
    void runDeferredPrivilegedWork();

    // ---- Privileged session and authorization --------------------------------

    // True when a usable privileged helper session exists: the ready flag is
    // set and any attached session process is still running. The UI-test seam
    // grants a session without a QProcess, so a missing process stays usable.
    bool privilegedSessionUsable() const;
    bool ensurePrivilegedSession(QString *errorMessage = nullptr);
    void requestPrivilegedSessionForScope(const QString &scopeKey);
    void authorizePrivilegedSessionNow();
    void updateAuthorizationAffordance();
    QString currentPrivilegedScopeKey() const;
    // Round 16 (0.2.32 — the user's Sparky same-session finding): the ONE
    // automatic in-place re-prompt for the wrong-password class.  Dispatched
    // from the authorization failure site AFTER the attempt's single popup
    // closes; mirrors authorizePrivilegedSessionNow minus the windowless
    // failure surfacing, and clears m_authorizationAutomaticRetryActive on
    // every exit so its own failure stays quiet (no second popup, no further
    // automatic retry — the Authorize button is the path back).
    void startAuthorizationAutomaticRetry();
    // Round 17 (0.2.32 — the in-app PolkitQt1 agent, BootBitchAgentHost):
    // builds the conversation's password dialog (the §4 ui-guide styling, the
    // LUKS locked-icon pattern); the agent owns + closes it.  The other
    // callbacks carry the per-attempt outcome: the deliberate dismissal
    // (quiet), the wrong password (the ONE popup + the ONE dialog re-open),
    // and a foreign action answered while registered (logged).
    QDialog *polkitAgentCreatePasswordDialog(const QString &message,
                                             const QString &identityName) override;
    void polkitAgentDismissed() override;
    void polkitAgentWrongPassword() override;
    void polkitAgentForeignAction(const QString &actionId) override;
    void polkitAgentConversationReceived(const QString &actionId, bool retry) override;
    // Round 11 (0.2.32 — the user's Sparky double-reprompt finding): a failed
    // or cancelled authorization publishes the deferred state for the scope
    // current at failure time.  Called from the failure site of
    // ensurePrivilegedSession (production + UI-test seam) and from the
    // scope-commit request's completion, so the FIRST failed attempt already
    // defers — every later automatic caller is refused by the
    // deferred-scope guard and the Authorize button stays the only path that
    // starts a fresh Polkit conversation.  A no-op while no scope is
    // committed or when the scope is already deferred.
    void publishAuthorizationDeferral();
    // Argument classes for the privileged-session request protocol. The class
    // is decided structurally (request kind + argument position), never from
    // the value itself, so a payload can never pick its own validation level.
    // Exposed for the UI regression tests.
    enum class HelperArgumentClass {
        Verb,    // the helper command name (arguments[0])
        Path,    // device paths, destination and source file paths
        Command, // the user-supplied Chroot/Host shell command
        Id,      // stage keys, snapshot ids, config keys, modes, directions
        Flag,    // hardcoded helper options such as --post-efi
        Content  // the config-write payload: arbitrary file text
    };
    static HelperArgumentClass helperArgumentClassFor(const QStringList &arguments, int index);
    // A7-03: argument-class-aware validation for one privileged request.
    // NUL is rejected in every class (the line-oriented session protocol
    // cannot carry it). Verb/PATH/COMMAND/ID-class arguments additionally
    // reject C0/C1 control characters, the bidi control characters
    // (U+202A-U+202E, U+2066-U+2069) and a leading '-' (option injection).
    // CONTENT-class arguments (the config-write payload) may contain
    // tabs/newlines and are only checked for NUL. FLAG-class arguments are
    // restricted to the known hardcoded helper options (an allow-list, not a
    // shape check).
    static bool safeHelperArgument(const QStringList &arguments, int index,
                                   QString *reason = nullptr);
    QString runPrivilegedRequest(const QString &title, const QStringList &arguments,
                                 QByteArray secret = QByteArray(), bool *succeeded = nullptr,
                                 bool showProgressDialog = true,
                                 LogEntryKind kind = LogEntryKind::Application,
                                 const QString &statusIdentity = QString(),
                                 RepairProgressDialog *sharedProgressDialog = nullptr,
                                 bool quiet = false,
                                 int *exitCodeOut = nullptr,
                                 const std::function<void(const QString &)> &outputLineSink = {},
                                 // Round 119 (ITEM 1): the individual-repair success
                                 // terminal.  A non-empty key list + hook arm the
                                 // at-DONE gate release: when the transcript proves a
                                 // change, the gate is released at the DONE record and
                                 // the hook is invoked deferred to the next event-loop
                                 // turn (the unlock-deferral pattern), scheduling the
                                 // scoped regeneration while the review popup is still
                                 // open.  A proven no-op terminal keeps the gate
                                 // released at frame end (the pre-round-119 lifetime).
                                 const QStringList &repairSuccessTerminalKeys = QStringList(),
                                 const std::function<void(const QString &)> &repairSuccessTerminalHook = {},
                                 // Round 120 (ITEM 3): when true, the success
                                 // terminal ALSO fires for a proven no-op
                                 // (unchanged/skipped verdicts) — used by the
                                 // capability-table Install actions, whose
                                 // round-42 completion re-probes the capability
                                 // evidence on BOTH verdicts.  Every other
                                 // armed request keeps the round-119
                                 // no-change-terminal skip.
                                 bool terminalHookOnProvenNoOp = false,
                                 // Round 194 (ITEM 3): the individual-repair
                                 // FAILURE terminal.  A non-empty hook arms the
                                 // at-DONE gate release for a FAILED request:
                                 // when the transcript explicitly reports a
                                 // changed stage, the gate is released at the
                                 // DONE record and the hook is invoked deferred
                                 // to the next event-loop turn, applying the
                                 // scoped failure invalidation + the coalesced
                                 // regeneration while the failure popup stays
                                 // open.  A failure with no changed stage
                                 // keeps the gate released at frame end.
                                 const std::function<void(const QString &)> &repairFailureTerminalHook = {});
    void closePrivilegedSession();
    // A8-04: the single user-facing Cancel affordance for a RUNNING privileged
    // operation (the progress dialog's Cancel for repairs, the Shell page's
    // Cancel for shell commands, the Diagnostics page's Cancel for
    // diagnostics).  A read-only diagnostic maps onto the EXISTING SIGUSR1
    // cancel machinery (cancelInFlightDiagnostic); a mutating request
    // (repair/shell) is a deliberate force-stop: the same SIGUSR1 makes the
    // broker relay a process-group SIGTERM to the running request child (its
    // EXIT-trap teardown detaches helper-owned mounts first and refuses the
    // recursive session delete while mounted), and the run is then reported
    // aborted fail-closed with the scope's diagnostic cache invalidated.
    // The single-request gate is never dropped early: the active request's
    // wait loop keeps running (bounded by the helper teardown grace) until
    // the helper's DONE record arrives.  A no-op when no operation runs.
    void cancelRunningPrivilegedOperation();
    // Aborts the in-flight read-only diagnostic so the application close can
    // proceed promptly: sends the helper the QUIT/close signal it already
    // understands and marks the request aborted so its non-modal wait loop
    // stops waiting. Only called for LogEntryKind::Diagnostic requests;
    // mutating requests (repairs, file copy, unlock, snapshots, shells) are
    // never aborted through the window-close path.
    void abortInFlightDiagnostic();
    // Cancels the in-flight read-only diagnostic without closing the privileged
    // session: sends the helper SIGUSR1 so it stops the current request early
    // (returning partial output + a normal DONE) and continues its request
    // loop, letting the new scope's diagnostic reuse the existing authorization.
    // Unlike abortInFlightDiagnostic(), this never writes QUIT and never sets
    // m_privilegedRequestAbortRequested. Used by the scope-change paths
    // (selectHostForMaintenance / exitHostMaintenanceMode) only.
    void cancelInFlightDiagnostic();

    // ---- Repair tools and result reporting -----------------------------------

    void runSelectedRepairTool();
    void runFullRepair();
    // Creates and shows the plan-owned progress dialog right after the plan
    // confirmation so the user sees it immediately (before the read-only file
    // system check pre-stage completes); a stale dialog from an earlier plan
    // is closed first. Every privileged request the plan runs streams into
    // this one dialog instead of opening its own. W3 (the mid-plan re-click
    // wedge): returns false when a full repair plan is already running —
    // the running dialog is left untouched and the caller must abort without
    // starting a second plan.
    bool beginFullRepairProgressDialog();
    // Ends the plan-owned progress dialog: final status, Close enabled. The
    // dialog stays open until the user closes it so the streamed output can
    // be reviewed (WA_DeleteOnClose).
    void finalizeFullRepairProgressDialog(bool planFailed);
    // Refuses a new repair entry point while runFilesystemRepairFlow() owns the
    // read-only check and the sequential per-device repairs. Returns true when
    // the request was refused: a clear modal message was shown and the refusal
    // recorded in the repair log, and the caller must stop immediately instead
    // of queueing behind the running flow.
    bool repairBlockedByFilesystemFlow(const QString &actionTitle);
    // Ends a Full Repair plan execution and performs the single post-plan
    // invalidation and evidence regeneration (success, failure or abort).
    void finishFullRepairPlan();
    bool efiRepairReuseAvailable() const;
    // File system repair inspect/repair plumbing.  Inspection is read-only and
    // parses the helper's stable "File system check ..." evidence lines; a
    // repair only ever runs for a device that the inspection reported as
    // needing one and that the user explicitly selected. partOfFullRepair
    // selects the plan's pre-stage identity and title; a standalone run gets
    // its own replaceable section so it can never overwrite the plan's audit
    // trail in the live register.
    static QList<FilesystemCheckResult> parseFilesystemCheckOutput(const QString &output);
    // Human-readable audit detail for the parsed file system check evidence:
    // issue, skipped, unsupported/tool-missing and clean counts with the
    // affected devices, so the plan summary can never claim "no repair needed"
    // for a filesystem whose offline-only check was skipped.
    static QString filesystemCheckDetail(const QList<FilesystemCheckResult> &results);
    static QStringList filesystemRepairModes(const QString &fstype, bool mounted);
    QString runFilesystemInspect(bool partOfFullRepair);
    bool runFilesystemRepairFlow(bool partOfFullRepair = false);
    // Runs the read-only fs-inspect/host-fs-inspect helper command as the
    // dedicated "File systems" diagnostic. Shares the diagnostic status and
    // caching contract with every other diagnostic; the result is the helper's
    // per-device "File system check ..." evidence.
    QString runFilesystemDiagnostic(bool hostScope, bool *succeeded = nullptr,
                                    bool showProgressDialog = false);
    // Merges one freshly captured diagnostic section into the scope's cached
    // combined report. The report keeps its shared capability preamble and
    // every other section, so an individual re-run leaves the Full report
    // usable instead of blank. A missing or key-less report is left untouched;
    // the Diagnostics pane then shows the explicit re-run notice.
    void mergeDiagnosticReportSection(bool hostScope, const QString &key,
                                      const QString &section,
                                      const QDateTime &capturedAt);
    // Ordered privileged-helper resolution candidates for one application
    // directory, each with the reason it would be chosen. Installed layouts
    // (/usr/bin, /usr/local/bin) prefer the libexec helper; build/portable
    // layouts prefer the helper beside or above the executable. Exposed for
    // the UI regression tests so the resolution order can be asserted without
    // touching the host.
    struct HelperPathCandidate {
        QString path;
        QString reason;
    };
    static QList<HelperPathCandidate> repairHelperCandidates(const QString &appDir,
                                                             const QByteArray &explicitOverride);
    // Resolves the privileged helper: explicit override first, then the
    // ordered candidates; resolution names the chosen reason.
    static QString resolveRepairHelperPath(const QString &appDir,
                                           const QByteArray &explicitOverride,
                                           QString *resolution = nullptr);
    QString repairHelperPath(QString *resolution = nullptr) const;
    // A7-01: trust gate for non-installed helper candidates (the helper is
    // executed by pkexec as root, so it must not be replaceable by another
    // local user): the canonicalized path must name a regular file owned by
    // the invoking user or by root (root = the AppImage's read-only squashfs
    // presentation of the embedded helper) and writable by neither group nor
    // others. Installed /usr/libexec/ and /usr/lib/ helpers pass
    // unconditionally.
    static bool helperPathTrusted(const QString &candidatePath);
    // A helper prepared for a privileged pkexec launch. AppImage FUSE mounts
    // are only accessible to the user who mounted them (root gets EACCES) and
    // noexec mounts refuse execution, so those helpers are copied into a
    // private, user-only runtime directory before pkexec sees them. Regular
    // installed/usr/libexec paths are returned unchanged.
    struct StagedHelper {
        QString path;        // helper path to execute (the copy when staged)
        QString sourcePath;  // resolved helper before staging
        QString stagedPath;  // private copy path, empty when nothing was staged
        QString stagingDir;  // private directory created for the copy
        QString reason;      // why the private copy was required
        QString error;       // non-empty when staging was required but failed
    };
    // Parses /proc/self/mountinfo (injectable path for the UI tests).
    static QList<QByteArray> readMountInfo(const QString &path = QStringLiteral("/proc/self/mountinfo"));
    // True when the resolved helper cannot be read/executed by pkexec as root:
    // an AppImage/FUSE mount without allow_other or a noexec mount.
    static bool helperNeedsPrivateCopy(const QString &helperPath,
                                       const QList<QByteArray> &mountInfo,
                                       QString *reason = nullptr);
    // Copies the helper into <runtimeBase>/boot-bitch/helper-XXXXXX/ with
    // mode 0700, verifies the sha256 of the copy and returns the staged path.
    static StagedHelper stageHelperForPrivilegedSession(const QString &helperPath,
                                                        const QString &runtimeBase,
                                                        const QList<QByteArray> &mountInfo);
    // Resolves the helper for a pkexec launch and stages the private copy when
    // required. `runtimeBase`/`mountInfo` are injectable for the UI tests.
    QString privilegedSessionHelper(QString *resolution = nullptr,
                                    const QString &runtimeBase = QString(),
                                    const QList<QByteArray> &mountInfo = QList<QByteArray>());
    // Removes every private helper copy staged by this window.
    void cleanupStagedHelpers();
    QStringList selectedRepairStages() const;
    bool repairTargetReady(QString *reason = nullptr) const;
    bool hostBootTargetReady(QString *reason = nullptr) const;
    bool hostMaintenanceReady(QString *reason = nullptr) const;
    // Host-default readiness from the helper's dedicated running-host
    // default-entry capability evidence: the stable
    // `Host default: available|unavailable|<reason>` line, its probe
    // decisions (`Host default probe: … candidate=…`) and the renamed
    // `Repair tool host-default:` shape. The coarse `efi` capability is
    // deliberately not the gate; missing or unrecognised evidence fails closed
    // with an actionable reason.
    bool hostDefaultBootReady(QString *reason = nullptr) const;
    void updateHostDefaultButtonState();
    // Loader-generic wording for the active scope's default boot path,
    // derived from the helper's host-default candidate evidence first and the
    // detected backend probes second: "UKI", "shim chain", "GRUB EFI",
    // "Fedora BLS" or "extlinux". An empty result keeps the generic
    // "default boot entry" wording instead of guessing a loader.
    // hostDefaultLoaderName()/hostDefaultUsesEfiFirmware() read only the
    // running-host evidence so a target scope can never change Make Default's
    // wording.
    QString currentBootLoaderName() const;
    QString hostDefaultLoaderName() const;
    bool currentDefaultUsesEfiFirmware() const;
    bool hostDefaultUsesEfiFirmware() const;
    bool repairToolAvailable(const QString &key, QString *reason = nullptr) const;
    // Three-way capability classification for the Settings → Full Repair
    // presentation pass. repairToolAvailable() fails closed and stays the
    // single gate for the repair tools, the plan list and the Run actions;
    // this accessor additionally distinguishes "no evidence at all" from
    // "fresh evidence explicitly reports unavailable|<reason>" so the
    // checkboxes can keep showing persisted user selections while evidence is
    // still pending (see updateRepairScopeControls()).
    enum class CapabilityState {
        Available,     // `Repair tool <key>: available` in the cached scope evidence
        Unavailable,   // explicit `unavailable|<reason>` line (fail closed)
        NoEvidence     // no capability line for the key in the current scope
    };
    CapabilityState capabilityState(const QString &key, QString *reason = nullptr) const;
    // True when a previous session persisted this stage's Settings key
    // (QSettings contains it). saveSettings() writes every stage key, so this
    // is false only on the very first run of a fresh install.
    bool fullRepairStagePreferencePersisted(const QString &key) const;
    bool repairEvidenceReadyForTool(const QString &toolKey, QString *reason = nullptr) const;
    // Raw `reason:<key>` token for a repair tool's unavailable capability from
    // the cached scope evidence (empty when available, no evidence, or a legacy
    // prose reason). Drives the missing-tool install guidance in the detail pane.
    QString rawCapabilityReasonKey(const QString &toolKey) const;
    // Concise install-guidance one-liner for a tool that is unavailable because
    // a required tool/package is missing; empty when the reason does not name a
    // missing prerequisite. Names the missing tool + suggested package and
    // points at the Boot capabilities table.
    QString missingToolGuidance(const QString &toolKey, const QString &reasonKey) const;
    // Human-readable titles of the required diagnostic sections missing from
    // the active scope's cache, in mapping order (deduplicated). Empty when
    // every required section is cached; drives the pre-repair popup alert and
    // the gating reason.
    QStringList missingRequiredDiagnosticTitles(const QString &toolKey) const;
    // Read-only "current kernel state" preview rendered from the cached
    // kernel diagnostic section (Kernel running:/latest:/repository latest:/
    // removable:/missing headers:/orphaned headers:/orphaned kernel:/incomplete:
    // evidence lines). Returns an empty string when no evidence is cached.
    QString kernelsRemovalPreview() const;
    // The per-repair top-level evidence blocks (the kernel facts pattern, the
    // user's 2026-12-08 finding): each interactive repair's detail view renders
    // a simplified evidence block derived from ITS cached diagnostic section —
    // never invented facts, an empty block when the evidence is absent.
    QString displayRepairEvidencePreview() const;
    QString dkmsRepairEvidencePreview() const;
    QString inputRepairEvidencePreview() const;
    QString networkRepairEvidencePreview() const;
    // The snapshot rollback plan's evidence block: the cached snapshot
    // capability verdict plus the root/home store-state lines, localized for
    // the rollback plan dialog's top-level readout.
    QString rollbackPlanEvidencePreview() const;
    // Prepends the rollback plan's evidence block to the plan dialog's output
    // pane (pane-only presentation — the captured transcript stays raw).
    void prependRollbackPlanEvidence(RepairProgressDialog *dialog);
    // Derives the concrete kernel-repair actions available from one cached
    // kernel diagnostic section: each action is offered only when its
    // evidence exists, and the running kernel is never offered for removal.
    // Returns an ordered list of (button label, helper stage) pairs.
    static QList<QPair<QString, QString>> kernelRepairActionsFor(const QString &section);
    // Single explicit mapping from a repair tool/stage key to the diagnostic
    // sections whose cached evidence that repair invalidates. "all" is the
    // combined-report pseudo-section and means the complete set; an empty list
    // means the action is read-only. Unknown keys map to "all" (fail safe).
    // The documented table lives in MainWindow.cpp; every invalidation decision
    // must go through this function.
    QStringList diagnosticSectionsForRepair(const QString &toolKey) const;
    QString diagnosticSectionTitle(const QString &key) const;
    // Required diagnostic sections per repair tool: the cached sections whose
    // evidence that repair consumes (the repair-run gate and the baseline
    // serialization both use this list). "report" means the combined report.
    static QStringList requiredDiagnosticSectionsForTool(const QString &toolKey);
    // Evidence-driven invalidation. Every successful modifying helper action
    // ends with one stable "Repair change status <tool-key>: changed" or
    // "Repair change status <tool-key>: unchanged|<reason>" line. The GUI reads
    // the transcript and skips cached-evidence invalidation only for a proven
    // unchanged action; a missing or malformed status keeps the fail-safe
    // changed behavior. repairToolKeyForStage() normalizes helper stage names
    // (dpkg-configure, fix-broken, ...) to capability/UI keys.
    static QString repairToolKeyForStage(const QString &stage);
    static QMap<QString, QString> parseRepairChangeStatuses(const QString &output);
    static bool repairChangeStatusIsUnchanged(const QString &status);
    // A10-02: true when the transcript contains at least one
    // `Repair change status <key>: changed` line — the conditional
    // cache-invalidation rule for a cancelled repair (only a proven change
    // before the abort invalidates the scope's cached diagnostics).
    static bool repairTranscriptHasChangedStatus(const QString &output);
    // Round 98 (ITEM 1): true when the transcript carries a menu-abort status —
    // `Repair change status <key>: unchanged|reason:<tool>-aborted` (the
    // interactive menu's Abort option; the helper exits 0).  The session ended
    // aborted, so the result is never a ✓ success and never a plain no-op.
    static bool repairTranscriptHasAbortStatus(const QString &output);
    // Round 98 (ITEM 1): the number of distinct stages that reported
    // `changed` in the transcript — the applied-changes count the
    // menu-abort summary tail names.
    static int repairTranscriptChangedStageCount(const QString &output);
    // Round 98 (ITEM 1): the stop-evidence tail for an aborted repair — the
    // force-stop wording (round 97) and the menu-abort wording with the
    // applied-changes stage count.  Empty when the stop was neither.
    QString repairAbortDetail(bool userCancelled, bool menuAborted,
                              const QString &output);
    // True for `skipped|<reason>`: the stage ran its safety preflights but the
    // user declined the confirmation, so nothing was changed (the plan
    // continues).  Treated like unchanged for invalidation and rendered as the
    // "not checked" category.
    static bool repairChangeStatusIsSkipped(const QString &status);
    // Tool keys that must invalidate their mapped sections: every requested key
    // without an explicit unchanged status, plus any additional key the helper
    // reported changed (for example the GRUB follow-up of an EFI repair).
    static QStringList invalidatingRepairToolKeys(const QStringList &requestedKeys,
                                                  const QString &output);
    // Round 194 (ITEM 3): the keys whose status the helper EXPLICITLY reported
    // changed (a bare `changed` or `changed|<reason>`) — never the
    // missing-status fail-safe of invalidatingRepairToolKeys().  The failure
    // and cancel completions derive their scoped invalidation from exactly
    // this evidence: a failure/abort with no explicit changed status changed
    // nothing and invalidates NOTHING.
    static QStringList explicitlyChangedRepairToolKeys(const QString &output);
    // Repair-result categorization. Every repair action result is reported as
    // exactly one of: success (exit 0 with a proven change), failed (non-zero
    // exit or an issue that could not be repaired), aborted (round 97: a
    // mutating repair the user force-stopped — cancel/session force-stop,
    // helper exit 143 — it is neither a success nor a failure and never
    // carries the failed-repair invalidation semantics unless a stage reported
    // a change before the stop; round 98: also the interactive menu's Abort
    // option, which ends the session with helper exit 0 and an
    // `unchanged|reason:<tool>-aborted` status — the summary then names the
    // changes that WERE applied before the stop, never "no changes were
    // made" and never the ✓-successful glyph), no-repair-needed (exit 0 with
    // a proven no-op or a read-only preflight), skipped (the stage ran no
    // check or repair at all, for example a mounted filesystem whose
    // offline-only check was skipped) or not-run (a Full Repair stage the
    // plan never reached because an earlier stage failed or was aborted; it
    // is not a failure of its own). The categorization uses the same
    // change-status evidence and the same fail-safe default as
    // invalidatingRepairToolKeys(), so no-repair-needed always implies no
    // cached-evidence invalidation.
    enum class RepairResultCategory {
        Success,
        Failed,
        Aborted,
        NoRepairNeeded,
        Skipped,
        NotRun
    };
    // One categorized Full Repair stage. The plan summary is built from the
    // ordered list so it stays auditable even though each stage's captured
    // output lives in its own replaceable section. reason carries the helper's
    // short failure reason; detail carries the proven-unchanged helper reason
    // or the file system check evidence.
    struct RepairStageResult {
        QString toolKey;
        RepairResultCategory category = RepairResultCategory::NoRepairNeeded;
        QString reason;
        QString detail;
    };
    static RepairResultCategory categorizeRepairResult(bool processSucceeded,
                                                       const QStringList &requestedKeys,
                                                       const QString &output,
                                                       bool userCancelled);
    // "Repair result: ✓ <action-accurate phrase>" and its sibling forms. The
    // phrase comes from the shared per-tool vocabulary table so the
    // single-action summary and the plan stage lines can never drift; an empty
    // toolKey selects the generic fallback. The reason is only used for the
    // failed form; the detail (the helper's proven-unchanged reason or the
    // held-back/skipped package-manager feedback appended to a change status)
    // is appended for the non-failed forms so kept-back package names stay
    // visible in the result summary.
    QString repairResultSummary(RepairResultCategory category,
                                const QString &toolKey = QString(),
                                const QString &reason = QString(),
                                const QString &detail = QString());
    static QString repairResultSymbol(RepairResultCategory category);
    QString repairResultStageLine(const RepairStageResult &stage);
    // Short, single-line failure reason extracted from the helper transcript
    // (last "ERROR:" line, else the last line mentioning a failure).
    static QString shortRepairFailureReason(const QString &output);
    // Tool key of the stage the helper named in its last
    // "ERROR: stage '<stage>' failed:" line, normalized like
    // repairToolKeyForStage(). Empty when the helper failed before naming a
    // stage (for example a preflight failure). A decorated stage label such as
    // "grub (EFI follow-up)" resolves to its base tool key.
    static QString repairFailureStageKey(const QString &output);
    // Failure reason for one Full Repair stage row: the helper's own
    // "ERROR: stage '<name>' failed: <reason>" line for that stage (decorated
    // labels resolve to their base tool key), so an unrelated ERROR line
    // elsewhere in the transcript can never become the stage's displayed
    // reason. Falls back to shortRepairFailureReason() when the helper failed
    // without naming the stage.
    static QString repairStageFailureReason(const QString &output, const QString &toolKey);
    // "Full Repair results: ✓ n successful · ✗ n failed · ▪ n no repair
    // needed [· ▪ n not checked — see the <tool> stage line] [· ▪ n not run
    // — see the <tool> stage line] [· ▫ n aborted — stopped at your
    // request]" plus one auditable result line per stage.
    // The not-checked reference names the skipped stage(s) so the aggregate
    // stays traceable to the stage line that carries the affected device
    // list; the not-run reference names the stages an earlier failure stopped
    // before, so they are never confused with the failed stage; the aborted
    // reference names the stage the user's stop interrupted (round 97).
    QString fullRepairPlanSummary(const QList<RepairStageResult> &stages);
    // Records one Full Repair stage result; a no-op outside a running plan.
    void recordPlanStageResult(const QString &toolKey, RepairResultCategory category,
                               const QString &reason = QString(),
                               const QString &detail = QString());
    void appendRepairResultSummary(RepairResultCategory category, const QString &reason,
                                   LogEntryKind kind,
                                   const QString &toolKey = QString(),
                                   const QString &detail = QString());
    // Colors the ✓/✗/▪ symbols of repair-result summary lines in the log view
    // with character formats only (the document stays plain text). text is the
    // just-written content and documentOffset its start position in the
    // document (0 for a prepend or a full rebuild).
    void applyRepairResultColoring(const QString &text, int documentOffset = 0);
    // True while the active scope has invalidated diagnostic sections (or the
    // full target set) that the next coalesced regeneration must refresh.
    bool diagnosticsInvalidationPending() const;
    void clearHostDiagnosticCache();
    void invalidateAllActiveScopeDiagnostics();
    void invalidateAllTargetDiagnostics();
    void markDiagnosticSectionsStale(bool hostScope, const QStringList &sections);
    // Marks the mapped sections stale in the active scope, updates the
    // readiness controls and schedules one coalesced regeneration. Never called
    // while a Full Repair plan owns the repairs; the plan accumulates instead.
    // `modified` is false for the round-42 Install-button no-op re-probe: the
    // helper proved no package changed, but the capability evidence is still
    // re-resolved so the row flips once the prerequisite is genuinely
    // satisfied (the status wording then says "re-probed" instead of
    // "modified").  Round 210 (ITEM 2): `freshSections` names scoped sections
    // the in-terminal walk-through regeneration already committed for the
    // CURRENT session — the completion subtracts them from the mapped stale
    // set instead of re-marking them stale (the post-close double-run fix);
    // a completion whose mapped set is fully covered by the fresh sections
    // invalidates NOTHING and schedules NO regeneration (the committed cache
    // is reused).  Only the display walk-through's completion passes a
    // non-empty set; every other caller keeps the default.
    void invalidateDiagnosticsForRepair(const QStringList &toolKeys, bool failed,
                                        const QString &reason, LogEntryKind kind,
                                        bool modified = true,
                                        const QSet<QString> &freshSections = QSet<QString>());
    // Round 119 (ITEM 1/2): the single completion-side entry point for a
    // FINISHED individual repair — shared by the success terminal (invoked from
    // the DONE record while the review popup is still open) and by the
    // genuine-failure completion (after the request frame, or at the round-194
    // failure terminal).  Round 194 (ITEM 3): a failed run invalidates exactly
    // the map's scoped set for the stages the transcript EXPLICITLY reported
    // changed, and NOTHING when no stage reported a change before the failure
    // (the unit-file-refusal class — the failure happened before any
    // mutation); the pre-round-194 fail-safe complete set is retired.  A
    // successful run invalidates exactly the map's scoped set for the stages
    // the transcript proves changed and a proven no-op terminal invalidates
    // nothing (the map's conditional invalidation semantics — the evidence is
    // still fresh by definition).
    void scheduleRepairCompletionRegeneration(const QStringList &toolKeys,
                                              const QString &transcript,
                                              LogEntryKind kind, bool failed,
                                              const QString &reason);
    // Round 119 (ITEM 1): the success-terminal handler invoked from the DONE
    // record (deferred one event-loop turn after the finishing request
    // released the single-request gate).  It latches
    // m_repairSuccessTerminalHandled and routes through the shared completion
    // helper so the post-frame completion path does not apply the invalidation
    // twice.
    void handleIndividualRepairSuccessTerminal(const QStringList &toolKeys,
                                               const QString &transcript,
                                               LogEntryKind kind);
    // Round 194 (ITEM 3): the failure-terminal handler — the round-188
    // pattern applied to the FAILURE marker: the failed request's DONE record
    // releases the gate early (the failure popup stays open for review) and
    // this hook, deferred one event-loop turn, applies the scoped invalidation
    // + the coalesced regeneration while the popup is still open.  Latches
    // m_repairSuccessTerminalHandled so the post-frame failure completion
    // does not apply it twice.
    void handleIndividualRepairFailureTerminal(const QStringList &toolKeys,
                                               const QString &transcript,
                                               LogEntryKind kind);
    // Round 69 (ITEM 3, the error-marker regeneration lag): the host-default
    // FAILURE terminal — the Make Default failure's complete-set invalidation
    // + the coalesced regeneration fire at the ERROR marker (the DONE record)
    // while the failure popup stays open for review — the at-marker contract
    // on the error path (the round-194/195 pattern).  The host-default row is
    // deliberately broad (the complete running-host set), and a failed Make
    // Default reports no explicit changed stage (the transaction rolled
    // back), so this handler does NOT gate on the transcript's change lines
    // — the boot-default state must re-verify fresh regardless.  Latches
    // m_repairSuccessTerminalHandled so the post-frame completion does not
    // apply the invalidation twice.
    void handleHostDefaultFailureTerminal();
    // Round 196 (ITEM 3): the cancel/abort-marker terminal handler — the
    // round-188 pattern applied to the CANCEL marker: a user force-stop's
    // DONE-143 record (the session force-stop / the CANCEL record / the
    // abort_mutating_request exit) releases the gate early while the abort
    // popup stays open, and this hook, deferred one event-loop turn, applies
    // the cancelled-repair scoped invalidation (the verb-derived set refined
    // by the transcript's explicitly-changed keys, the round-194/195 cancel
    // rule) + the coalesced regeneration at the marker — the coordinator's
    // standing rule: the scope diagnostics always start right away on the
    // success, failure and abort markers, never waiting for the terminal
    // close.  Latches m_repairCancelTerminalHandled so the post-frame cancel
    // completion does not apply the invalidation twice.
    void handleIndividualRepairCancelTerminal(const QStringList &toolKeys,
                                              const QString &transcript,
                                              LogEntryKind kind);
    // Round 120 (ITEM 2): the Boot entries Save batch's success-terminal
    // handler — invoked from the last sub-request's DONE record.  A partially
    // failed batch (an earlier sub-request failed) does nothing (the
    // completion path keeps the pending state); a fully successful batch
    // latches the terminal and applies the boot-entry-save map row's scoped
    // set (uki grub boot-evidence) while the result popup is still open.
    void handleBootEntrySaveTerminal(const std::shared_ptr<bool> &batchAllSucceeded,
                                     bool isHost);
    // Round 120 (ITEM 2): the boot-entry-save scoped invalidation + the
    // coalesced-regeneration scheduling — shared by the success terminal and
    // the post-close batch completion (which skips when the terminal already
    // handled it).
    void invalidateBootEntrySaveDiagnostics(bool isHost);
    // Round 188 (the success-marker timing fix): the host-rollback-cancel
    // completion — shared by the round-119/120 success terminal (fired at the
    // DONE record while the terminal window stays open) and the post-close
    // completion (which skips when the terminal already handled it).  Applies
    // the round-187/187.1/187.2 scoped set (btrfs usage boot-evidence + the
    // capability preamble) and schedules the coalesced regeneration.  Every
    // terminal outcome shape (SUCCESS / ALREADY_UNSTAGED / NOT_STAGED) runs
    // the same completion (the user's alignment ruling); a proven-gone shape
    // (changed=false) re-probes the same sections with the truthful wording
    // instead of the modified-by-repair claim.
    void handleHostRollbackCancelTerminal(const QString &transcript);
    void invalidateHostRollbackCancelDiagnostics(bool changed = true);
    // The ONE shared staged-rollback-cancel completion — every outcome shape
    // of every cancel family (running-host root, target root, running-host
    // home, target home) runs the same work so the families cannot diverge:
    // the terminal-latch consumption (the marker-time terminal already
    // applied the invalidation when it fired), the family's own scoped
    // invalidation (the proven-gone shapes re-probe the live evidence), ONLY
    // that family's staged-reminder teardown, and the snapshot-controls
    // recompute + the inventory reload.  changed=false carries the truthful
    // re-probed wording for the ALREADY_UNSTAGED / NOT_STAGED shapes.
    void finishRollbackCancelOutcome(bool hostScope, bool home, bool changed);
    // Round 222 (plan §1 item 16): the target-scoped staged-rollback Cancel
    // flow — the round-189 host cancel machinery extended to the target
    // scope.  The helper's in-window CONFIRM is the single confirmation (the
    // round-134 one-popup invariant); a success clears the staged banner and
    // re-loads the snapshot inventory; the declined/cancelled paths keep the
    // staging.  The terminal hook fires the scoped invalidation at the DONE
    // record (the round-188 timing) and the record-clear + banner teardown
    // at the success marker.
    void confirmAndCancelTargetRollback();
    // D7b (the one-cancel-path ruling, target twin): the banner's single
    // Abbrechen dispatches the un-stage for the CURRENT staged state — the
    // home staging when one is staged (home-first), else the root staging.
    void confirmAndCancelCurrentTargetRollback();
    void handleTargetRollbackCancelTerminal(const QString &transcript);
    void clearTargetRollbackStaged();
    // D7 (the home cancel): the /home staged-state setters (the home twins
    // of the round-222 target staged state) + the un-stage actions +
    // completion for the HOME_ROLLBACK_CANCEL_RESULT markers.
    void setTargetHomeRollbackStaged(const QString &snapshotId, const QString &undoPoint);
    void clearTargetHomeRollbackStaged();
    void setHostHomeRollbackStaged(const QString &snapshotId, const QString &undoPoint);
    void clearHostHomeRollbackStaged();
    void confirmAndCancelHostHomeRollback();
    void confirmAndCancelTargetHomeRollback();
    void handleHomeRollbackCancelTerminal(const QString &transcript);
    void invalidateHomeRollbackCancelDiagnostics(bool hostScope,
                                                 bool changed = true);
    // Round 188: the rollback-success scoped invalidation + regeneration
    // scheduling — the shared {btrfs, usage, boot-evidence} + capability
    // preamble set (the round-187.2 cancel rationale applies identically to
    // the staging: the default subvolume is re-pointed, the .snapshots store
    // migrates and the boot-stack reconcile re-generates the GRUB
    // configuration, while the running system keeps executing the same root).
    // hostScope selects the host/target stale-sections set; the regeneration
    // reason is the existing "snapshot rollback completed".  changed=false
    // (the proven-gone cancel shapes) re-probes the same sections with the
    // truthful wording.
    void invalidateRollbackSuccessDiagnostics(bool hostScope, bool changed = true);
    // F5 B2 (P5): the home rollback's scoped invalidation (btrfs usage
    // capabilities); scheduleRegeneration carries the round-134 host
    // no-auto-regen semantics.  changed=false re-probes with the truthful
    // wording (the proven-gone home-cancel shapes).
    void invalidateHomeRollbackSuccessDiagnostics(bool hostScope,
                                                  bool scheduleRegeneration,
                                                  bool changed = true);
    // Round 120 (ITEM 3): the capability-table Install completion — shared by
    // the success terminal (fired on BOTH verdicts via
    // terminalHookOnProvenNoOp) and the post-close completion (which skips
    // when the terminal already handled it).  A changed install invalidates
    // the map's scoped set; a proven no-op keeps the round-42 re-probe
    // (the modified=false "re-probed" wording).
    void handleInstallCompletion(const QString &verb, const QString &package,
                                 bool hostScope, const QString &output);
    // Accumulates the union of sections invalidated by a Full Repair plan so
    // the plan regenerates them once at the end.
    void accumulatePlanInvalidation(const QStringList &toolKeys, bool failed);
    // Round 16 (ITEM 1): the diagnostic sections a CANCELLED/aborted repair may
    // have affected — the union of the sections the tool CONSUMES
    // (requiredDiagnosticSectionsForTool) and the sections its completed
    // mapping invalidates (diagnosticSectionsForRepair, "could affect").
    // "all" means the complete set (unknown tools fail safe).
    QStringList cancelledRepairAffectedSections(const QString &toolKey) const;
    // The per-tool affected sections of a cancelled repair REQUEST, derived
    // from its helper arguments (repair/host-repair stages, fs-repair, the
    // install-* package verbs — round 19).  A non-repair verb or an
    // unparsable stage list maps to "all" (fail safe).
    QStringList cancelledRepairAffectedSectionsForArguments(const QStringList &arguments) const;
    // Round 20 (ITEM 3): the affected diagnostic sections of a CANCELLED shell
    // command that reported a change before the abort — the same class map as a
    // completed shell command (package-manager -> package/backend/usage/
    // capabilities; boot-config -> boot/grub/uki/kernel; a missing or
    // unclassifiable class line -> the conservative complete set).
    QStringList cancelledShellAffectedSections(const QString &output) const;
    // Invalidates an explicit diagnostic-section list in the active scope (the
    // round-16 shell-command class mapping) with the same presentation and
    // coalesced-regeneration scheduling as invalidateDiagnosticsForRepair().
    // "capabilities" is the dedicated capability cache entry, cleared directly
    // (the regenerating section runs re-insert it); it is never a runnable
    // section.  An empty runnable section list with nothing else to clear is a
    // no-op.
    void invalidateDiagnosticSections(const QStringList &sections, bool failed,
                                      const QString &reason, LogEntryKind kind);
    // Sequentially regenerates only the requested sections in the active scope
    // through the existing per-section helper path and replaces only their
    // cached entries and log blocks.
    void runDiagnosticSections(const QStringList &sections);
    bool confirmRepairAction(const QString &title, const QStringList &operations);
    void runRepairHelper(const QString &title, const QStringList &arguments,
                         LogEntryKind kind = LogEntryKind::Repair,
                         const QString &sectionKey = QString(),
                         RepairProgressDialog *sharedProgressDialog = nullptr);
    // Interactive GPU driver repair session: the helper presents the evidence-
    // driven decision tree as a terminal-style PROMPT/ANSWER menu.
    void runGpuRepairSession();
    // Interactive kernel repair session: the helper presents the evidence-
    // driven menu as a terminal-style PROMPT/ANSWER menu and dispatches exactly
    // the action the user chooses.  Nothing is removed or modified until an
    // action is picked; the running kernel is never offered for removal.
    void runKernelRepairSession();
    // Interactive input-device repair session: the helper presents the
    // evidence-driven action menu (apply → the same-window re-verify →
    // fixed/not-fixed → the next option) as a terminal-style menu.
    void runInputDevicesRepairSession();
    // Interactive network repair session: the same evidence-guided menu flow
    // (the module/driver/firmware actions; live connectivity mutations are
    // never run through a repair-target chroot).
    void runNetworkRepairSession();
    // Interactive graphical-login walk-through (round 193): the helper walks
    // the restore-default / switch menus (the vendor default derived from
    // vendor package evidence, the switch behind the terminal from->to
    // confirmation) over the shared PROMPT/ANSWER channel.
    void runDisplayRepairSession();
    // F6 (the user-accounts walk-through): the helper renders the Found block
    // from the cached environment section, walks the backup-first re-create /
    // backup-recovery menus (the forensic verdict preamble, the one CONFIRM)
    // over the shared PROMPT/ANSWER channel, and a Boot Bitch rollback
    // evidenced as the cause routes to the home rollback.
    void runAccountsRepairSession();

    // ---- Presentation and responsive layout ----------------------------------

    // Where the applied desktop scheme came from. The source is logged with
    // the scheme so the runtime resolution stays diagnosable: Qt auto-loads
    // the GTK3 platform theme on GNOME and that theme reports Adwaita's light
    // scheme even in a prefer-dark session, so the portal/gsettings evidence
    // is what actually decides.
    enum class ColorSchemeSource {
        TestOverride,
        Platform,
        Portal,
        GSettings,
        Palette
    };

    // Applies the resolved desktop color scheme to the application palette
    // whenever the current palette does not match it, so a GNOME/Fedora dark
    // desktop can never render the app light. Reacts to the platform scheme
    // change signal at runtime (QStyleHints::colorSchemeChanged on Qt >= 6.5)
    // and re-renders every palette-derived custom color (log text/selection,
    // stale highlighting, repair-result glyphs, committed-target highlight,
    // scroll fades).
    void applyColorScheme();
    void updateThemeDependentColors();
    // Coalesces a deferred scheme re-resolution into one event-loop turn.
    void scheduleColorSchemeRefresh();
    // Re-resolves the scheme after startup: the platform palette can be
    // replaced after the first paint and the portal reply can arrive late, so
    // every deferred check re-applies the best evidence.
    void refreshColorScheme();
    // Resolves the desktop scheme through the XDG portal before the first
    // paint (short synchronous timeout) and subscribes to SettingChanged so a
    // runtime GNOME appearance switch is picked up even when the platform
    // theme emits no ThemeChange.
    void queryPortalColorScheme();
    void requestPortalColorScheme(const QString &settingsNamespace, const QString &key);
    // Read-only gsettings fallback used when the portal is unreachable or
    // answers nothing. Never runs on the offscreen/minimal test platform.
    void queryGsettingsColorScheme();
    // One application-log + stderr line per scheme/source change.
    void logColorSchemeResolution(ColorSchemeValue scheme, ColorSchemeSource source);
    static ColorSchemeValue effectiveColorScheme();
    ColorSchemeValue resolvedColorScheme(ColorSchemeSource *source = nullptr) const;
    // Test-only override so the offscreen suite can exercise both schemes
    // deterministically. Unknown means "use the desktop scheme".
    static void setColorSchemeOverrideForTests(ColorSchemeValue scheme);
    static ColorSchemeValue colorSchemeOverrideForTests();
    static ColorSchemeValue s_colorSchemeOverride;

private slots:
    // Portal SettingChanged hook. The signal carries (namespace, key, value)
    // but this slot intentionally takes no arguments: the value is re-read
    // through the normal portal path so the parsing and fallback chain stay in
    // one place. Any settings change is rare enough to re-check on.
    void portalSettingsChanged();

private:
    void updateBusyIndicator();
    void updateResponsiveLayout();
    // Round 222 (plan §1 item 14): the Diagnostics stacked scroll-content
    // minimum — the round-218 construction-time constant as the BASE, raised
    // to the REAL laid-out requirement at the current width (the wrapped
    // header's live height + the splitter panes' real minimums), re-measured
    // on every wrap-state change.  Only the page scroll area's trigger timing
    // moves: the 480x500 window minimum and the splitter's 350/330 floors
    // stay byte-unchanged.
    void applyDiagnosticsStackedContentFloor();
    // Round 9 + round 10 (T3.22/T3.20, Repair-only): the Repair scroll-content
    // minimum raised to the REAL laid-out requirement at the current width —
    // every visible row plus BOTH splitter levels' live content floors. The
    // wrapped reboot banner and the bottom Selected-tool description/status
    // stay fully reachable; no shared layout/height/splitter code is touched.
    void applyRepairScrollContentFloor();
    void updateFullRepairSummary();
    void updateFullRepairPlanHeight();
    void updateSettingsSplitterDefaults();
    void updateRepairScopeControls();
    // The Settings Full Repair plan checkboxes in plan order paired with the
    // capability key each stage gates: the single list shared by the Settings
    // page connections, the settings load/save pass and the scope-dependent
    // availability presentation pass.
    QList<QPair<QCheckBox *, QString>> fullRepairStageCheckboxes() const;
    void updateRepairToolDetails();
    void setLogWrapEnabled(bool enabled);
    void refreshLogView();
    void scheduleLogRefresh();
    void autoSizeDeviceColumns();
    void applyDeviceColumnLayout();
    void updateDeviceTreeHeight();
    void normalizeButtonSizing();
    bool devicePassesTopLevelFilters(const DeviceNode &device) const;

    static QString combinedModel(const DeviceNode &node);
    static QIcon iconForDevice(const DeviceNode &node);

    // ---- Data members --------------------------------------------------------

    SystemScanner *m_scanner = nullptr;
    QSettings *m_settings = nullptr;
    QStringList m_actionLogEntries;
    // Diagnostic sections are indexed by (scope, key) so a newer result can
    // replace the previous section in place instead of accumulating
    // duplicates across repeated automatic regenerations.
    QMap<QString, QString> m_diagnosticLogEntries;
    // Repair output blocks are indexed by the same kind of stable
    // (scope, tool/stage key) identity. Each value is the ordered list of
    // application-log entries that make up one repair cycle; a re-run replaces
    // the whole list instead of appending a second copy.
    QMap<QString, QStringList> m_repairLogEntries;
    // Recurring one-line status entries are indexed by a stable identity so a
    // repeat updates the existing entry in place. Values are the current
    // register entry text; the reverse map lets the incremental renderer
    // recognize a tracked entry from the register text alone.
    QMap<QString, QString> m_statusLogEntries;
    QHash<QString, QString> m_statusEntryIdentities;
    // Identity of the repair section currently being captured, and the entries
    // appended while it is active. appendLog() records into this pair.
    QString m_activeRepairSection;
    QStringList m_activeRepairEntries;
    // Deferred incremental view updates: entries prepended since the last
    // refresh, and rendered replaceable entries (diagnostic sections and
    // tracked status lines) whose replacement must remove the old block range
    // before the new entry is prepended.
    QStringList m_pendingLogEntries;
    QSet<QString> m_pendingEntryRemovals;
    // Character ranges (start, end) of the replaceable entries currently in
    // the rendered document, keyed by their stable identity.
    QHash<QString, QPair<int, int>> m_renderedEntryRanges;
    QTimer *m_logRefreshTimer = nullptr;
    quint64 m_logRefreshCount = 0;
    bool m_logViewRendered = false;
    bool m_logModelTrimmed = false;
    bool m_staleHighlightValid = false;
    bool m_staleHighlightFlag = false;
    QSet<QString> m_staleHighlightSections;
    QString m_renderedLogQuery;
    QString m_renderedLogFilter;
    bool m_renderedPriorLog = false;

    // Desktop color scheme resolution state. Desktop evidence (the XDG portal,
    // then the GNOME gsettings value) wins over QStyleHints when they
    // disagree, because the GTK3 platform theme Qt auto-loads on GNOME reports
    // Adwaita light in a dark session. The last applied scheme plus the
    // coalescing/reentrancy guards keep the deferred re-checks from
    // re-rendering or re-applying a palette that already matches.
    ColorSchemeValue m_portalColorScheme = ColorSchemeValue::Unknown;
    ColorSchemeValue m_gsettingsColorScheme = ColorSchemeValue::Unknown;
    ColorSchemeValue m_lastAppliedColorScheme = ColorSchemeValue::Unknown;
    // Last "scheme|source" pair written to the application log, so repeated
    // palette events do not spam the register with identical lines.
    QString m_lastLoggedColorScheme;
    bool m_portalColorSchemeQueryStarted = false;
    bool m_gsettingsColorSchemeQueryStarted = false;
    bool m_colorSchemeRefreshScheduled = false;
    bool m_applyingColorScheme = false;

    QTabWidget *m_tabs = nullptr;
    // Stable logical-tab page widgets. The AppTab enum keeps its fixed logical
    // index even when a dynamic tab (Boot entries / Snapshots) is removed from
    // the tab bar; every tab-bar lookup goes through indexOf(page) instead of
    // the enum value so the actual indices can shift freely.
    QWidget *m_systemsPage = nullptr;
    QWidget *m_diagnosticsPage = nullptr;
    QWidget *m_kernelsPage = nullptr;
    QWidget *m_bootEntriesPage = nullptr;
    // Round 218 (plan §1 item 9): the Diagnostics page's scroll-area content
    // widget and its stacked content floor (a construction-time constant that
    // feeds the internal vertical scrollbar's trigger timing only — applied
    // in the stacked branch of updateResponsiveLayout, cleared side-by-side).
    QWidget *m_diagnosticsScrollContent = nullptr;
    int m_diagnosticsStackedContentFloor = 0;
    // Round 9 (the T3.22 class): the Repair page's scroll-area content
    // widget — the repair-side floor pass target (the wrapped reboot banner).
    QWidget *m_repairScrollContent = nullptr;
    QWidget *m_repairPage = nullptr;
    QWidget *m_snapshotsPage = nullptr;
    QWidget *m_chrootShellPage = nullptr;
    QWidget *m_fileCopyPage = nullptr;
    QWidget *m_logsPage = nullptr;
    QWidget *m_settingsPage = nullptr;
    QToolButton *m_tabScrollLeftButton = nullptr;
    QToolButton *m_tabScrollRightButton = nullptr;
    QAction *m_wrapLogsAction = nullptr;
    QAction *m_lockAuthorizationAction = nullptr;
    QWidget *m_busyIndicator = nullptr;
    BusyIndicatorWidget *m_busyProgress = nullptr;
    QLabel *m_busyStatusLabel = nullptr;
    QLabel *m_progressDetailLabel = nullptr;
    QStringList m_activeBusyOperations;
    // True while the high-level progress-detail label carries a non-empty
    // text; updateBusyIndicator() then blanks the reference-counted busy label
    // so exactly one concise progress text is visible at a time.
    bool m_progressDetailActive = false;
    // Round 22: one preparation slot per deferred-work class.  Each holds the
    // label currently armed for that class (empty when none), managed by
    // armVisiblePreparation()/disarmVisiblePreparation().
    QString m_refreshPreparationLabel;
    QString m_unlockPreparationLabel;
    QString m_snapshotPreparationLabel;
    // Round 23 (ITEM 2): every (re-)arm of the refresh preparation bumps
    // m_refreshPreparationGeneration, and a scheduled regeneration records the
    // generation it was armed for in m_scheduledRunPrepGeneration.  A run only
    // disarms a preparation that still belongs to IT — a NEWER pending
    // schedule's preparation is never wiped by an older run's disarm (the
    // rapid host->target switch dead gap: the first run's entry disarm erased
    // the second switch's just-armed preparing state, leaving ~1.2 s with no
    // indicator at all).
    int m_refreshPreparationGeneration = 0;
    int m_scheduledRunPrepGeneration = 0;

    QTreeWidget *m_deviceTree = nullptr;
    // Guards the viewport-resize -> column policy -> relayout chain so a
    // programmatic width change cannot re-enter the layout handler.
    bool m_deviceColumnLayoutInProgress = false;
    // The Kernels table's twin of m_deviceColumnLayoutInProgress: guards the
    // viewport-resize -> column distribution -> relayout chain.
    bool m_kernelColumnLayoutInProgress = false;
    QSplitter *m_systemSplitter = nullptr;
    QPushButton *m_refreshDevicesButton = nullptr;
    QPushButton *m_setTargetButton = nullptr;
    QPushButton *m_unlockTargetButton = nullptr;
    QLabel *m_systemTargetLabel = nullptr;
    QGroupBox *m_unlockStatusBox = nullptr;
    QPlainTextEdit *m_unlockStatusView = nullptr;
    QMap<QString, QString> m_unlockStatusCache;
    // Monotonic start time of the LUKS unlock's deferral while another request
    // owns the single-request gate. Invalid while no unlock is deferred; it
    // bounds the deferral to kPrivilegedQueueWaitTimeoutMs so a wedged owner
    // can never make the unlock wait forever.
    QElapsedTimer m_unlockDeferralStarted;
    // Round 58 (the Fedora env-validation trace): the monotonic start time of
    // the process, used by evalTimingLog() to stamp the environment-validation
    // phases into the app session log.  Inert unless BOOT_BITCH_EVAL_TIMING=1
    // is set in the environment (the bounded trace shape for the real-app
    // measurement).
    QElapsedTimer m_evalPhaseTimer;
    bool m_evalTimingArmed = false;
    bool m_targetDiagnosticsNeedRegeneration = false;
    // Scoped invalidation: sections whose cached evidence was invalidated by a
    // repair action but not yet regenerated. The full flag above supersedes
    // this set, and the host set covers the same bookkeeping in host mode.
    QSet<QString> m_targetDiagnosticsStaleSections;
    QSet<QString> m_hostDiagnosticsStaleSections;
    // Round 41: per-key USER-RUN latch — the set of diagnostic keys the user
    // has run successfully at least once in this application session. It
    // drives the per-diagnostic Run button wording ("Run Diagnostic" until
    // the user runs that diagnostic, "Re-run Diagnostic" afterwards) and is
    // deliberately NOT the cache presence: an auto-refresh (Run All) that
    // populates the cache never flips an individual button, a cancelled or
    // failed run produces no evidence and never flips, and the latch survives
    // cache invalidation for the whole session (a monotone per-session latch).
    QSet<QString> m_userRunDiagnosticKeys;

    QLabel *m_hostSystemLabel = nullptr;
    QLabel *m_hostStorageLabel = nullptr;
    QLabel *m_hostMountsLabel = nullptr;
    QPushButton *m_hostDetailsButton = nullptr;
    QPushButton *m_hostMaintenanceButton = nullptr;
    QPushButton *m_hostDefaultButton = nullptr;
    QBoxLayout *m_hostCardLayout = nullptr;
    QGridLayout *m_hostActionsLayout = nullptr;
    QLabel *m_hostProtectedBadge = nullptr;
    bool m_hostActionsStacked = false;

    QLabel *m_detailPath = nullptr;
    QLabel *m_detailResolvedTarget = nullptr;
    QLabel *m_detailModel = nullptr;
    QLabel *m_detailSize = nullptr;
    QLabel *m_detailTransport = nullptr;
    QLabel *m_detailFilesystem = nullptr;
    QLabel *m_detailUuid = nullptr;
    QLabel *m_detailMounts = nullptr;
    QLabel *m_detailStatus = nullptr;
    QLabel *m_detailProtection = nullptr;
    // The sticky details identity: the last drive (top-level path) rendered
    // in the Selected-drive-details pane plus the inspected child row when
    // the user drilled into one.  Recorded by showDeviceDetails(), consumed
    // by resyncDeviceDetailsAfterRebuild() so a device-tree rebuild can
    // never empty the pane; cleared by an explicit scope transition that
    // leaves no selection (exiting Host Maintenance with no committed
    // target).  Display state only — never diagnostic evidence.
    QString m_lastShownDetailsPath;
    QString m_lastShownDetailsInspectedPath;
    QGroupBox *m_selectedDriveDetailsBox = nullptr;

    QLabel *m_repairTargetLabel = nullptr;
    QLabel *m_snapshotTargetLabel = nullptr;
    QLabel *m_fileCopyTargetLabel = nullptr;
    QLabel *m_chrootShellTargetLabel = nullptr;
    QLabel *m_chrootShellHeading = nullptr;
    QToolButton *m_chrootShellHelpButton = nullptr;
    QPushButton *m_chrootShellClearButton = nullptr;
    // Shell-unavailable reason line (legacy parity): a small label directly
    // below the command row, shown only while the shell cannot run — it names
    // the exact gate (no target committed, read-only scope refusal, missing
    // authorization, diagnostics still generating) so the greyed Run button
    // is explained by visible text, not only its tooltip. Hidden when ready.
    QLabel *m_chrootShellReasonLabel = nullptr;
    QLineEdit *m_chrootShellCommandEdit = nullptr;
    QPlainTextEdit *m_chrootShellOutput = nullptr;
    QPushButton *m_chrootShellRunButton = nullptr;
    // Persistent prompt input line + Send button for the shell transcript pane.
    // Disabled while no shell command is waiting for input; the PROMPT/ANSWER
    // handler enables and focuses them while a ChrootShell/HostShell prompt is
    // pending, mirroring the repair progress dialog's prompt surface.
    QLineEdit *m_shellPromptInput = nullptr;
    QPushButton *m_shellPromptSend = nullptr;
    // A8-04: Cancel affordance for a running shell command (there is no
    // progress dialog for the shell; the command streams into this pane).
    // Enabled only while a ChrootShell/HostShell request owns the gate.
    QPushButton *m_shellCancelButton = nullptr;
    // In-memory shell command history (oldest → newest), never written to
    // disk. The index is -1 while editing a fresh line; the draft holds the
    // user's in-progress text saved when navigating Up away from that line.
    QStringList m_chrootShellHistory;
    int m_chrootShellHistoryIndex = -1;
    QString m_chrootShellHistoryDraft;
    // Scope-owned terminal (TUXEDO #2): the displayed shell transcript is
    // parked per scope key ("host:<disk>" / "target:<disk>", the same key
    // space as the boot-entries per-scope cache) and restored on a scope
    // switch, so host output never leaks into the target shell and a
    // host↔target round-trip re-renders each scope's own transcript. The
    // cache is session-only and cleared only by an application launch or when
    // the scope's disk actually changes (a different key misses the cache and
    // resets to empty); the explicit Clear Output button also drops the
    // current scope's cached copy.
    QString m_shellTranscriptScopeKey;
    QHash<QString, QString> m_shellTranscriptCache;

    QSplitter *m_diagnosticSplitter = nullptr;
    QListWidget *m_diagnosticList = nullptr;
    // Standard top-right scope line shared with the other tabs. Diagnostics
    // follow the Systems page: the protected Running Host while Host
    // Maintenance is active, otherwise the committed Repair Target. There is
    // deliberately no independent scope selector.
    QLabel *m_diagnosticScopeLabel = nullptr;
    QLabel *m_diagnosticTitle = nullptr;
    QLabel *m_diagnosticDescription = nullptr;
    QLabel *m_diagnosticAvailability = nullptr;
    QLabel *m_diagnosticResultsTitle = nullptr;
    QPlainTextEdit *m_diagnosticResults = nullptr;
    QPushButton *m_runDiagnosticButton = nullptr;
    QPushButton *m_runAllDiagnosticsButton = nullptr;
    // A8-04: Cancel affordance for a running read-only diagnostics run.
    // Enabled only while a Diagnostic request owns the gate; the click maps
    // onto the existing SIGUSR1 cancel machinery.
    QPushButton *m_diagnosticsCancelButton = nullptr;
    QPushButton *m_copyDiagnosticButton = nullptr;
    QPushButton *m_saveDiagnosticButton = nullptr;
    QLabel *m_targetConfigLabel = nullptr;
    QComboBox *m_targetConfigCombo = nullptr;
    QPushButton *m_editTargetConfigButton = nullptr;

    QSplitter *m_repairVerticalSplitter = nullptr;
    bool m_repairPlanSplitterUserAdjusted = false;
    QSplitter *m_repairSplitter = nullptr;
    QTreeWidget *m_repairToolTree = nullptr;
    QLabel *m_repairToolTitle = nullptr;
    QLabel *m_repairToolDescription = nullptr;
    QLabel *m_repairToolPlanStatus = nullptr;
    QPushButton *m_repairToolButton = nullptr;
    QLabel *m_fullRepairCountLabel = nullptr;
    // True while the Full Repair plan has NO selected stage rows (only the
    // "No Full Repair stages selected" info row).  Drives the empty-plan
    // comfort minimum in updateFullRepairPlanHeight() so the empty section
    // never hugs a single tight text line with a scrollbar sliver.
    bool m_fullRepairPlanEmpty = true;
    QLabel *m_fullRepairReadinessLabel = nullptr;
    QGroupBox *m_fullRepairPlanBox = nullptr;
    // Container hosting the ResponsiveColumnsLayout that lays out the read-only
    // Full Repair plan stage rows in two-column dynamic wrapping (the scroll
    // area above it keeps the vertical-splitter shrink behavior).
    QWidget *m_fullRepairStageList = nullptr;
    QScrollArea *m_fullRepairStageScroll = nullptr;
    QPushButton *m_runFullRepairButton = nullptr;

    QTableWidget *m_snapshotTable = nullptr;
    QPlainTextEdit *m_snapshotDetails = nullptr;
    QSplitter *m_snapshotSplitter = nullptr;
    QGridLayout *m_snapshotButtonLayout = nullptr;
    QPushButton *m_snapshotLoadButton = nullptr;
    QPushButton *m_snapshotInspectButton = nullptr;
    QPushButton *m_snapshotRollbackButton = nullptr;
    QPushButton *m_snapshotCreateButton = nullptr;
    QPushButton *m_snapshotDeleteButton = nullptr;
    QComboBox *m_snapshotFilterCombo = nullptr;
    // F5 P1: the Scope dropdown (Root / Home, ROOT the default).  Both items
    // are always present (D5) — the Home view renders the honest missing
    // state instead of hiding the item.  The filter composes (AND) with the
    // type filter and is row-visibility ONLY (the round-146 invariant).
    QComboBox *m_snapshotScopeCombo = nullptr;
    // F5 P1: the helper's honest home-scope state from the last inventory
    // (SNAPSHOT_HOME_INVENTORY_STATE=): "ok", "reason:no-snapper-home-config",
    // "reason:home-config-name-unknown", or "none"/empty when the helper
    // reported nothing (an older helper, or a target whose config cannot be
    // read).
    QString m_snapshotHomeState;
    bool m_snapshotHomeStorePresent = false;
    bool m_snapshotPreloadScheduled = false;
    // The snapshot-list-integration round (the section-streamed
    // reconciliation): set by the snapshot create/delete success
    // completions; the scoped re-gen's completion arms the authoritative
    // inventory reload the moment its btrfs (snapshot-evidence) section
    // committed — never behind the other sections' completion bookkeeping.
    bool m_snapshotReconciliationPending = false;
    // Btrfs inventory dedupe. m_snapshotScopeGeneration is bumped on every
    // target/scope change (see updateSnapshotControls()); a completed
    // automatic preload records the generation it served in
    // m_snapshotLoadedGeneration, so re-scheduling within the same scope is a
    // no-op while a scope change still gets exactly one load. The in-flight
    // request identity deduplicates re-entrant requests for the same
    // target+component. The generation starts at 1 so an unloaded scope can
    // never compare equal to the zero-initialized loaded generation.
    quint64 m_snapshotScopeGeneration = 1;
    quint64 m_snapshotLoadedGeneration = 0;
    bool m_snapshotInventoryInFlight = false;
    QString m_snapshotRequestScopeKey;
    // Round 12b/13: the completion auto-inspect state (the bounded poll
    // that resolves the snapshot after the X3 reload).
    QTimer *m_snapshotAutoInspectTimer = nullptr;
    QString m_snapshotAutoInspectScope;
    int m_snapshotAutoInspectTicks = 0;
    // The auto-inspect's captured outcome parameters, stored so the reload's
    // completion can dispatch the inspect INLINE (the details-of-latest leg
    // renders as soon as the inventory lands, not behind the staged-state
    // resolve and the firmware listing).
    QString m_snapshotAutoInspectOutcomeText;
    bool m_snapshotAutoInspectResolveLatestRemaining = false;
    QString m_snapshotAutoInspectUnresolvedNote;
    QString m_snapshotAutoInspectInspectFailedNote;
    QString m_snapshotAutoInspectEmptyNote;
    QString m_snapshotAutoInspectExpectedDescription;
    QString m_snapshotAutoInspectPreviousSiblingId;
    // Resolves and dispatches the pending completion auto-inspect (the
    // bounded poll's satisfied branch, shared with the reload's completion
    // hook so the inspect never serializes behind unrelated chain legs).
    void runPendingSnapshotAutoInspect();

    // ---- Boot entries (running-host UEFI firmware entry manager) -----------
    QComboBox *m_bootEntriesViewCombo = nullptr;
    QStackedWidget *m_bootEntriesStack = nullptr;
    QTableWidget *m_bootEntriesTable = nullptr;
    QPlainTextEdit *m_bootEntriesDetails = nullptr;
    QSplitter *m_bootEntriesSplitter = nullptr;
    // True once the user dragged the EFI/UKI splitter handle: the 70/30
    // default is not re-applied from then on (a width change clears it, like
    // the Repair/Settings splitter flags).  The content-hugging table minimum
    // still tracks the content.
    bool m_bootEntriesSplitterUserAdjusted = false;
    QLayout *m_bootEntriesButtonLayout = nullptr;
    QPushButton *m_bootEntriesLoadButton = nullptr;
    QPushButton *m_bootEntriesMoveUpButton = nullptr;
    QPushButton *m_bootEntriesMoveDownButton = nullptr;
    QPushButton *m_bootEntriesSaveOrderButton = nullptr;
    QPushButton *m_bootEntriesDeleteButton = nullptr;
    QPushButton *m_bootEntriesRestoreButton = nullptr;
    QLabel *m_bootEntriesScopeLabel = nullptr;
    QLabel *m_bootEntriesStatusLabel = nullptr;
    // The page heading ("EFI boot entries" vs "GRUB boot entries") so the view
    // selector can update it in place; the tab label itself stays unchanged.
    QLabel *m_bootEntriesHeading = nullptr;
    // The last parsed efi-list inventory, kept as the single source of truth
    // for the rendered table (row order, BootCurrent marker and listed flag).
    BootEntriesInventory m_bootEntriesInventory;
    // Host identity the loaded inventory belongs to ("host:<disk>"); a scope
    // change clears the table so one host's rows are never shown for another.
    QString m_bootEntriesScopeKey;
    bool m_bootEntriesLoaded = false;
    // Re-entrancy guard: set while the table is populated programmatically so
    // the inline Label-edit handler never treats a programmatic setText as a
    // user rename.
    bool m_bootEntriesUpdating = false;
    // Staged firmware boot-entry mutations, committed together by the single
    // Save action. The reorder is already reflected in
    // m_bootEntriesInventory.rows order (staged by Move Up/Move Down), while
    // delete and rename are staged separately until Save runs the verified
    // helper. m_bootEntriesSavedOrder records the id order the last successful
    // load/save produced, so Save only enables when the order actually changed.
    QSet<QString> m_bootEntriesPendingDelete;
    QHash<QString, QString> m_bootEntriesPendingRename; // id -> trimmed new label
    QStringList m_bootEntriesSavedOrder;

    // ---- Kernel manager (the 0.2.35 dedicated Kernels table) ---------------
    // The D1 surface: the per-kernel rows (installed state + hold state + the
    // module-build availability matrix cells + the would-build repository-
    // latest pseudo-row), the capability-row hold state, and the three
    // actions (install-older / boot-into / hold-release) plus the removal +
    // cleanup actions wired from the kernel-repair machinery (the
    // coordinator's steer).  The table is the graphical layer; the kernel
    // walk-through keeps the existing menu verbs.
    QTableWidget *m_kernelManagerTable = nullptr;
    QLabel *m_kernelManagerStatusLabel = nullptr;
    QLabel *m_kernelManagerScopeLabel = nullptr;
    QPushButton *m_kernelHoldChainButton = nullptr;
    QPushButton *m_kernelCleanupHeadersButton = nullptr;
    QPushButton *m_kernelCleanupKernelsButton = nullptr;
    QPushButton *m_kernelCleanupSupportButton = nullptr;
    QPushButton *m_kernelInstallOlderButton = nullptr;
    QPushButton *m_kernelBootIntoButton = nullptr;
    QPushButton *m_kernelHoldButton = nullptr;
    QPushButton *m_kernelRemoveButton = nullptr;
    // The additional-kernel install surface (the user's finding): the Load
    // button opens the candidate list dialog; the parsed candidates render
    // there (kind=flavor/mainline, the family token, the exact package pair,
    // the version and the honest availability state).
    QPushButton *m_kernelLoadAdditionalButton = nullptr;
    struct KernelManagerCandidate {
        QString kind;    // "flavor" | "mainline"
        QString family;  // the family token (tuxedo/oem/hwe/lowlatency/debug/lts/...)
        QString pkgs;    // the comma-joined exact package pair
        QString version; // the resolved version ("-" when unknown)
        QString status;  // the honest state token (installable / not-installable: ...)
    };
    QList<KernelManagerCandidate> m_kernelManagerCandidates;
    // The parsed per-row model (the cached kernel section only — fail closed).
    struct KernelManagerRow {
        QString version;        // empty for the repository-latest pseudo-row
        bool repoLatest = false;
        QString role;           // running|latest|older (display)
        QString state;          // the installed-state summary
        QString holdState;      // the localized hold cell (the concise form)
        // Round N (the user's refinement): the FULL hold package set — the
        // Hold-cell tooltip carries it while the cell shows the concise
        // "held (count)" form (the label-budget rule).
        QString holdStateFull;
        bool held = false;
        bool removable = false; // removable/stale/broken/incomplete candidates
        bool hasIncompat = false;
        // Round N (the "Boot into it" gating generalization — the user's
        // TUXEDO finding): the helper's per-kernel boot-selection evidence —
        // "available", "unavailable|reason:..." or empty when an older
        // baseline lacks the lines (the button fails closed either way).
        QString bootSelection;
        // The Default column (the user's "Boot default" design): the honest
        // per-row markers — "explicit" (the saved selection names this
        // kernel — the "Standard kernel" marker) and "running" (the running
        // kernel — the "Running kernel" marker; the target's boot-history
        // fallback basis rides the same kind), both shown when both apply,
        // or empty (the honest blank).  The stronger "explicit" marker wins
        // when the same row is both.
        // defaultBootSource names the evidence basis for the tooltip:
        // saved-entry | bls-default | running | boot-history.
        QString defaultBootKind;
        QString defaultBootSource;
        // Round N (the install-older gating — the user's TUXEDO finding):
        // the prior-compatible candidate the helper resolved for this kernel
        // from the same evidence as the additional-candidate probe (the
        // "Kernel prior compatible candidate:" evidence line — SOFT, absent
        // in an older baseline).
        QString priorCandidateVersion; // empty when none resolves
        QString priorCandidatePkgs;
        QHash<QString, QString> cells; // module -> matrix state token
    };
    QList<KernelManagerRow> m_kernelManagerRows;
    QHash<QString, QString> m_kernelManagerMatrixCells; // "version\u001fmodule" -> state
    QString m_kernelManagerHoldBackend;
    QString m_kernelManagerHoldUnsupported;
    QStringList m_kernelManagerHeldPackages;
    // The D-round distinct chain-hold evidence: the unversioned metas held
    // (parsed from `Kernel metapackage held:`) — the global chain state, never
    // the per-kernel Hold column.
    QStringList m_kernelManagerHeldMetas;
    // The chain-held state driving the mutating Hold-kernel-upgrades /
    // Release-kernel-upgrades button (all metas held).
    bool m_kernelManagerChainHeld = false;
    QStringList m_kernelManagerModules;
    QStringList m_kernelManagerMetas;
    QStringList m_kernelManagerOrphanedHeaders;
    QStringList m_kernelManagerOrphanedKernels;
    QStringList m_kernelManagerOrphanedSupport;
    // The scope identity the rendered rows belong to; a scope change
    // re-renders from the incoming scope's cache.
    QString m_kernelManagerScopeKey;
    // The in-flight single-verb kernel action (the completion-side in-place
    // mutation's remembered identity input): the selected kernel version of
    // the dispatched verb.  Set on every Kernels-tab dispatch (the
    // single-request gate keeps one action live), consumed and cleared by
    // the completion mutation; the walk-through session dispatch clears it
    // too (its in-terminal commit carries the fresh section instead).
    QString m_kernelManagerLastActionVersion;

    // ---- GRUB boot-menu view (host and target scope) -----------------------
    QTreeWidget *m_grubMenuTree = nullptr;
    QPlainTextEdit *m_grubMenuDetails = nullptr;
    QSplitter *m_grubMenuSplitter = nullptr;
    // True once the user dragged the Boot menu splitter handle: the 70/30
    // default is not re-applied from then on (a width change clears it).  The
    // content-hugging tree minimum still tracks the content.
    bool m_grubMenuSplitterUserAdjusted = false;
    QPushButton *m_grubMenuLoadButton = nullptr;
    // Round 79 (plan-boot-menu-reorder §5): the Boot menu reorder controls —
    // Move Up / Move Down / Save, the EFI-view shape.  Table-only reorder;
    // Save commits through the verified grub-reorder helper verb.
    QPushButton *m_grubMenuMoveUpButton = nullptr;
    QPushButton *m_grubMenuMoveDownButton = nullptr;
    QPushButton *m_grubMenuSaveOrderButton = nullptr;
    // The depth-0 anchor order captured at load time; a differing current
    // order arms Save.
    QStringList m_grubMenuSavedOrder;
    GrubMenuInventory m_grubMenuInventory;
    ExtlinuxInventory m_extlinuxInventory;
    GrubLegacyInventory m_grubLegacyInventory;
    // One-shot compound response from efi-list --include-grub, consumed by the
    // immediately following refreshGrubMenu() for the same scope.  This is a
    // request-scoped handoff, not a freshness/TTL cache: any scope change,
    // failed compound load or consumption clears it before a fallback request.
    QString m_compoundGrubMenuOutput;
    QString m_compoundGrubMenuScopeKey;
    // True when the boot-menu tree currently renders extlinux rows (the fallback
    // path) rather than GRUB menuentry rows.  The selection/details handlers use
    // it to pick the right inventory for the rendered rows.
    bool m_bootMenuShowingExtlinux = false;
    // True when the boot-menu tree currently renders GRUB legacy (menu.lst)
    // rows rather than GRUB menuentry or extlinux rows.
    bool m_bootMenuShowingGrubLegacy = false;
    bool m_grubMenuLoaded = false;
    // Round 79: the reorder controls apply to the conventional-GRUB menu only
    // (never extlinux/grub-legacy — the verb fails closed there anyway).
    bool m_grubMenuReorderable() const {
        return m_grubMenuLoaded && !m_bootMenuShowingExtlinux
            && !m_bootMenuShowingGrubLegacy;
    }

    // Per-scope cache of the firmware boot entries and boot-menu inventories,
    // keyed by the boot-entries scope key ("host:<disk>" / "target:<disk>").
    // A scope switch parks the outgoing scope's parsed inventories plus its
    // staged mutation state here and restores the incoming scope's, so a
    // host↔target round-trip re-renders the previously loaded entries from
    // cache instead of clearing the table — mirroring the per-scope
    // diagnostic/capability cache. A scope whose diagnostics are regenerated
    // (stale) re-fetches via the post-diagnostics boot-entries refresh and
    // overwrites this cache on the next scope switch; a manual Load Entries /
    // Load Menu refresh likewise repopulates the live members, which are
    // parked here when the scope is next left.
    // Every member is a VALUE type (strings, lists, flags) — the inventory
    // structs own their QStrings and never hold QTableWidgetItem/QTreeWidgetItem
    // or raw widget pointers — so parking an entry here and restoring it after
    // the table/tree has been cleared is a plain value copy that can never
    // dangle on a deleted item. The tables are re-derived from these copies by
    // populateBootEntriesTable()/populateGrubMenuTable()/... on restore.
    struct BootEntriesScopeCache
    {
        BootEntriesInventory entries;
        QSet<QString> pendingDelete;
        QHash<QString, QString> pendingRename;
        QStringList savedOrder;
        bool entriesLoaded = false;

        GrubMenuInventory grubMenu;
        ExtlinuxInventory extlinux;
        GrubLegacyInventory grubLegacy;
        bool menuShowingExtlinux = false;
        bool menuShowingGrubLegacy = false;
        bool menuLoaded = false;
        QStringList grubMenuSavedOrder;  // round 79: the staged reorder state
    };
    QHash<QString, BootEntriesScopeCache> m_bootEntriesCache;

    // Persistent "Reboot required" state for a staged running-host rollback.
    // The flag survives an application restart but is cleared by the kernel
    // boot-id reconciliation after a real reboot.
    QFrame *m_hostRebootBanner = nullptr;
    QLabel *m_hostRebootBannerLabel = nullptr;
    QPushButton *m_hostRebootNowButton = nullptr;
    QPushButton *m_hostRebootLaterButton = nullptr;
    QPushButton *m_hostRebootCancelButton = nullptr;
    // D7 (the home cancel): the host banner's home un-stage button — shown
    // only while a home-rollback pending entry exists (the home staging is
    // the pendingReboot key "home-rollback").
    QPushButton *m_hostHomeRollbackCancelButton = nullptr;
    bool m_hostRebootRequired = false;
    bool m_hostRebootBannerDismissed = false;
    QString m_hostRebootSnapshotId;
    QString m_hostRebootRequiredAt;
    QString m_hostRebootBootId;
    // D7 (the home banner number): the staged running-host /home rollback's
    // source snapshot id — the host twin of m_hostRebootSnapshotId, persisted
    // at staging time so the persistent home banner names the snapshot across
    // application restarts (the root banner's numbered pattern).
    QString m_hostHomeRollbackSnapshotId;
    // D7 (the home undo-point record): the preserved HOME undo-point NAME the
    // home rollback transcript recorded at staging time (the helper's stable
    // `rollback-preserved-name` line, the root's round-189 record pattern,
    // home scope) — persisted so the stale home reminder can name the real
    // preserved home subvolume (the number present, never a wildcard) and
    // the cancel verb can pass the record to the helper.
    QString m_hostHomeRollbackUndoPoint;
    // Round 232 (the stale-record lifecycle): the helper's live staged-state
    // verdict for the running-host HOME family (the last probe result):
    // empty = not probed yet, "staged" = the live /home mount resolves the
    // undo name, "none" = the staging is proven resolved, "cannot-verify" =
    // the degraded-read verdict.  The banner renders the honest home line
    // from this state; a record-only claim fails closed to the pending
    // wording when the verdict is absent.
    QString m_hostHomeStagedLiveState;
    // Round 189 (the robust cancel): the preserved undo-point NAME the
    // rollback transcript recorded at staging time (the round-152.3
    // `rollback-preserved-name` line) — persisted so the cancel verb can pass
    // the GUI's staged record to the helper even when the on-disk staging is
    // older/chained and the strict re-detection alone cannot resolve it.
    QString m_hostRebootUndoPoint;
    // F1 (plan-reboot-required-evidence): the generalized pending-reboot
    // sets.  The ROLLBACK entry renders on m_hostRebootBanner (the
    // Snapshots tab — its own rollback-only meaning, the round-6-follow-up
    // split); the generalized per-repair entries render on
    // m_repairRebootBanner (the Repair tab, inline with its Reboot
    // Now/Later buttons — the user's ruling: a system without Btrfs
    // snapshots has no Snapshots tab, so the evidence must be visible on
    // Repair); the target map is keyed by the TARGET identity (the scope
    // state) and is never touched by the host boot-id reconciliation.
    QList<PendingRebootEntry> m_pendingReboots;
    QHash<QString, QList<PendingRebootEntry>> m_targetPendingReboots;
    QFrame *m_repairRebootBanner = nullptr;
    QLabel *m_repairRebootBannerLabel = nullptr;
    QPushButton *m_repairRebootNowButton = nullptr;
    QPushButton *m_repairRebootLaterButton = nullptr;
    // Later hides only the current Repair-tab reminder.  Every newly recorded
    // non-rollback host marker clears this latch and re-arms the banner.
    bool m_repairRebootBannerDismissed = false;
    // Round 174 (ITEM 1): the target-scoped staged-rollback banner state
    // (session-scoped, no persistence — the round-171 evaluation).
    QFrame *m_targetRollbackBanner = nullptr;
    QLabel *m_targetRollbackBannerLabel = nullptr;
    // Round 222 (plan §1 item 16): the target banner's Cancel button — the
    // deliberate un-stage (the round-189 host cancel machinery, target
    // scope).  The Reboot Now affordance stays HOST-only (the
    // round-171/174 ruling): the recovery host never reboots the offline
    // target, and the CANCEL (the un-stage) is not a reboot.
    QPushButton *m_targetRollbackCancelButton = nullptr;
    // D7b (the one-cancel-path ruling, target twin): the banner's button row
    // is the SINGLE Cancel — the Abbrechen routes the un-stage by the current
    // staged state (the hidden home button below carries the busy-state
    // gating only).  No Later here: the recovery host never reboots the
    // offline target, so the reboot-reminder dismissal has no meaning on
    // the target scope (the follow-up TUXEDO finding; the host keeps its
    // Reboot Now | Later pair unchanged).
    bool m_targetRollbackStaged = false;
    QString m_targetRollbackSnapshotId;
    // D7 (the home cancel): the target banner's home un-stage button + the
    // session-scoped home staged state (the home twin of the round-222 root
    // staged state; set by the home rollback completion, cleared on the
    // scope-change teardown).
    QPushButton *m_targetHomeRollbackCancelButton = nullptr;
    bool m_targetHomeRollbackStaged = false;
    QString m_targetHomeRollbackSnapshotId;
    // D7 (the home undo-point record, target twin): the preserved HOME
    // undo-point NAME recorded at the target home staging (the round-222
    // record pattern, home scope) — session-scoped like the target staged
    // state; the cancel verb prefers it over the snapshot id.
    QString m_targetHomeRollbackUndoPoint;
    // D7: the staged home snapshot record both scopes' Cancel verbs pass to
    // the helper (the round-189/222 record pattern; session-scoped — the
    // helper's newest-stamp home undo detection stays authoritative).
    QString m_homeRollbackStagedSnapshotId;
    // Round 222 (plan §1 item 16): the preserved undo-point NAME the target
    // rollback transcript recorded at staging time (the helper's stable
    // `msg:snapshot-previous-root|param:<name>` line) — the target twin of
    // the round-189 host record, passed to the cancel verb so an
    // older/chained staging resolves even when the strict re-detection
    // alone cannot resolve it.
    QString m_targetRollbackUndoPoint;
    QLabel *m_fileCopyHeading = nullptr;
    QComboBox *m_fileCopyDirectionCombo = nullptr;
    QSplitter *m_fileCopySectionSplitter = nullptr;
    QGroupBox *m_fileCopySourceBox = nullptr;
    QGroupBox *m_fileCopyDestinationBox = nullptr;
    QListWidget *m_sourceList = nullptr;
    QPushButton *m_fileCopyAddFilesButton = nullptr;
    QPushButton *m_fileCopyAddFolderButton = nullptr;
    QPushButton *m_fileCopyBrowseSourceButton = nullptr;
    QPushButton *m_fileCopyBrowseDestinationButton = nullptr;
    QPushButton *m_fileCopyPreviewButton = nullptr;
    QPushButton *m_fileCopyRunButton = nullptr;
    QLineEdit *m_destinationEdit = nullptr;
    QComboBox *m_ownershipCombo = nullptr;

    QPlainTextEdit *m_logView = nullptr;
    QLineEdit *m_logSearchEdit = nullptr;
    QComboBox *m_logFilterCombo = nullptr;
    QSplitter *m_sessionLogSplitter = nullptr;
    QWidget *m_sessionLogPanel = nullptr;
    QWidget *m_sessionLogViewer = nullptr;
    QListWidget *m_sessionLogList = nullptr;
    // Round 217 (the round-216 revert + the minimal fix): the stacked
    // session-log splitter's floor — its panes' worst-case content floors
    // (the two-row wrapped filter row + a few mono log lines + the session
    // panel's fixed content) plus the handle.  Computed once at construction
    // (no dynamic budget pass), applied while the splitter is stacked so the
    // handle always sits cleanly below the log's visible content; the page's
    // vertical scroll area provides the room on short windows instead of
    // squeezing a pane below its content (the m_repairSplitter pattern).
    int m_logsStackedSplitterFloor = 0;
    QLabel *m_priorLogBanner = nullptr;
    QPushButton *m_newSessionLogButton = nullptr;
    QPushButton *m_addNoteButton = nullptr;
    QPushButton *m_deleteSessionLogButton = nullptr;
    QPushButton *m_refreshSessionLogsButton = nullptr;
    QFile *m_sessionLogFile = nullptr;
    QString m_sessionLogPath;
    // Path of the session file owned by this process's current run. Empty on a
    // fresh launch until the first scope identification creates the file; a
    // second MainWindow in the same process adopts this path instead of
    // starting another session or loading a prior file.
    static QString s_activeSessionPath;
    QStringList m_pendingSessionEntries;
    QString m_sessionScopeKey;
    QString m_sessionScopeLabel;
    QString m_sessionScopeDisk;
    // True once this window has identified (or re-confirmed) a scope for the
    // current session file itself. A scope restored from an adopted file stays
    // false so construction-time device refreshes never write a "No scope"
    // marker for a scope this window has not touched.
    bool m_sessionScopeIdentifiedHere = false;
    QString m_viewedLogPath;
    QStringList m_viewedLogEntries;
    bool m_viewingPriorLog = false;
    // Round 51: prior session files the startup retention prune could not
    // remove unprivileged (root-owned logs), waiting for the privileged
    // helper channel.  Flushed by flushPendingPruneLogDeletes().
    QStringList m_pendingPruneLogDeletes;
    // True while flushPendingPruneLogDeletes() owns its own helper request,
    // so the post-request flush hook never re-schedules the flush from
    // inside the flush's own completion (a failed flush stays queued for
    // the next genuine privileged request instead of looping).
    bool m_pruneFlushInProgress = false;
    QTableWidget *m_capabilityTable = nullptr;
    QLabel *m_distributionLabel = nullptr;
    QLabel *m_packageManagerLabel = nullptr;
    QLabel *m_authBuildLabel = nullptr;
    QComboBox *m_capabilityScopeSelector = nullptr;
    // Settings lower-pane pieces kept as members so the splitter's default
    // minimum can be computed from their FIXED minimums (the capabilities
    // table's 8-row floor plus the refresh button and the mandatory safety
    // controls) instead of the table's content-derived minimumSizeHint, which
    // is tiny while the table is empty.
    QPushButton *m_capabilityRefreshButton = nullptr;
    QGroupBox *m_safetyControlsBox = nullptr;
    // Settings page splitter: separates the upper sections (device-discovery /
    // diagnostics preferences and the Full Repair plan) from the Boot
    // capabilities region below, so the user can drag-resize the two regions
    // independently. The default keeps the upper pane at its content height
    // (the pre-splitter visible size) until the user drags the divider.
    QSplitter *m_settingsSplitter = nullptr;
    // True once the user has dragged the Settings splitter divider, so the
    // content-height default is no longer re-applied on resize (mirrors
    // m_repairPlanSplitterUserAdjusted for the Repair vertical splitter).
    bool m_settingsSplitterUserAdjusted = false;

    QCheckBox *m_showNonLinux = nullptr;
    QCheckBox *m_showRemovable = nullptr;
    QCheckBox *m_showEncrypted = nullptr;
    // Device-discovery filter for snap-style squashfs loop devices (default
    // off: they are hidden from the Systems list and target selectability).
    QCheckBox *m_showSquashfsLoops = nullptr;
    QCheckBox *m_autoRefreshDiagnostics = nullptr;
    QCheckBox *m_fullRepairFilesystem = nullptr;
    QCheckBox *m_fullRepairDpkg = nullptr;
    QCheckBox *m_fullRepairBrokenPackages = nullptr;
    QCheckBox *m_fullRepairAptUpdate = nullptr;
    QCheckBox *m_fullRepairUpgrade = nullptr;
    QCheckBox *m_fullRepairDkms = nullptr;
    QCheckBox *m_fullRepairDisplayManager = nullptr;
    QCheckBox *m_fullRepairInitramfs = nullptr;
    QCheckBox *m_fullRepairEfi = nullptr;
    QCheckBox *m_fullRepairGrub = nullptr;
    QCheckBox *m_fullRepairExtlinux = nullptr;

    // Persisted per-stage user preference for the Settings Full Repair plan.
    // The checkbox widgets only show the current scope's usable state: an
    // unavailable stage is displayed disabled and unchecked, so its saved
    // preference lives here instead of in the widget's checked state and
    // survives scope switches and window restarts.
    QHash<QString, bool> m_fullRepairStagePreferences;

    QList<DeviceNode> m_lastDevices;
    QMap<QString, DeviceNode> m_deviceIndex;
    QString m_hostPrimaryPath;
    QString m_hostPrimaryComponentPath;
    bool m_hostMaintenanceMode = false;
    QString m_previewTargetPath;
    QString m_previewTargetComponentPath;
    // The committed repair target parked while Host Maintenance is active. On
    // entering maintenance the preview target is cleared (so the Systems tree
    // and target-only controls stop pointing at it) but remembered here; the
    // shared exit path restores it so its cached diagnostics re-render without
    // a re-diagnosis.
    QString m_rememberedTargetPath;
    QString m_rememberedTargetComponentPath;
    QString m_snapshotResultIdentity;
    int m_snapshotInventoryCount = 0;
    bool m_snapshotStorePresent = false;

    QMap<QString, QString> m_targetDiagnosticCache;
    QMap<QString, QDateTime> m_targetDiagnosticTimes;
    QMap<QString, QString> m_hostDiagnosticCache;
    QMap<QString, QDateTime> m_hostDiagnosticTimes;
    // Responsiveness batch 2: the helper's explicit scope/boot/mount/package/
    // boot-config proof captured with the last successful FULL report.  Scoped
    // or individual runs deliberately do not advance it, so they cannot mask an
    // external change in an un-refreshed section.  Empty means "not provable"
    // and always takes the full-refresh path.
    QString m_hostDiagnosticFingerprint;
    QString m_targetDiagnosticFingerprint;
    QString m_targetDiagnosticCacheIdentity;

    // Round 152 (Item B): helper-confirmed target facts from the last
    // successful read-only "Repair Target" diagnostic (the environment
    // section's byte-stable fact lines — "Physical drive:", "Detected
    // component:", "System:", "Filesystem:").  Cleared by
    // invalidateAllTargetDiagnostics() so a target commit/change can never
    // carry the previous disk's facts; the Systems "Selected drive details"
    // pane renders them only for the matching top-level disk (never a child
    // row or the host pane) — the legacy updateFactView/driveDetailsRows
    // parity.
    QString m_helperFactDisk;
    QString m_helperFactComponent;
    QString m_helperFactSystem;
    QString m_helperFactFilesystem;

    // Round 13: session-persistent per-scope backend/distribution wording
    // evidence.  Seeded from the cached diagnostic evidence when it first
    // lands for a scope, updated when fresh evidence arrives, and NEVER
    // cleared by cache invalidation, a cancelled diagnostic or a host/target
    // scope switch — once the backend evidence is known for a scope it keeps
    // driving the backend-specific wording for the rest of the session.
    // Each scope keeps its own copy; the target copy stays tied to the
    // target diagnostic cache identity so wording from a different physical
    // target never applies to the newly selected one.
    QHash<QString, QString> m_hostWordingEvidence;
    QHash<QString, QString> m_targetWordingEvidence;
    QString m_targetWordingIdentity;

    QTimer *m_evidenceRefreshTimer = nullptr;
    // Coalescing delay for repair/invalidation bursts.  The first scope-entry
    // request is dispatched with a zero-delay timer; only a burst restarts this
    // short adaptive window.  UI tests shorten it for deterministic assertions.
    int m_evidenceRefreshDelayMs = 200;
    QString m_evidenceRefreshReason;
    QTimer *m_bootEntriesRefreshTimer = nullptr;
    // Coalescing delay for the asynchronous boot-entries refresh that runs
    // after diagnostics complete. Short (near-immediate) so the reload appears
    // prompt, but still long enough to coalesce a burst of completion signals
    // into one read-only reload. The UI regression tests shorten it like
    // m_evidenceRefreshDelayMs.
    int m_bootEntriesRefreshDelayMs = 150;
    QString m_bootEntriesRefreshReason;
    // Round 31 (TUXEDO post-diagnostics race): true from the moment the
    // scheduled boot-entries refresh issues its first read-only request until
    // both refreshBootEntries() and refreshGrubMenu() have returned — the
    // window in which a repair click would be refused by the single-request
    // gate and fail (forcing a full diagnostic regeneration).
    bool m_bootEntriesRefreshInFlight = false;
    // The 0.2.35 universal async-chain tightening: set when the scheduled
    // boot-entries refresh (the diagnostic→boot-evidence handoff) fired while
    // a privileged request or diagnostics still owned the gate.  The refresh
    // then defers to the request's COMPLETION hook (the single-request gate
    // release dispatches runDeferredPrivilegedWork) instead of re-arming the
    // coalescing timer and polling the next tick.
    bool m_bootEntriesRefreshPending = false;
    bool m_evidenceRefreshPending = false;
    bool m_evidenceRefreshInProgress = false;
    // The gate-busy twin of m_evidenceRefreshPending (which waits for
    // administrator authorization): set when the scheduled evidence refresh
    // fired while a privileged request or another diagnostics run owned the
    // gate — the re-dispatch rides the request's completion hook instead of
    // re-arming the coalescing timer.
    bool m_evidenceRefreshGatePending = false;
    // Set when a scope switch (host↔target or a repair-target selection)
    // requests an automatic diagnostics regeneration that must run even though
    // the current scope's cached evidence is still fresh. It latches across the
    // deferred / pending / coalesced scheduler paths and is consumed by
    // runScheduledEvidenceRefresh(), which forces a full report instead of the
    // no-op section refresh the freshness gate would otherwise choose.
    bool m_forceScopeEvidenceRefresh = false;
    bool m_diagnosticsRunInProgress = false;
    bool m_runAllDiagnosticsQueued = false;
    // Round 118 (performance UX): the diagnostic section whose list row is
    // currently painted as running ("…"); empty when no row is marked.
    QString m_progressiveRunningKey;
    bool m_privilegedOperationActive = false;
    // The activity-indicator invariant (the user's 2026-12-10 ruling): the
    // shared async-activity predicate — the indicator's active state derives
    // from this ONE sum (the gate's busy state, the chain legs, deferred
    // work, latched pending flags, armed coalescing timers and waiting
    // loops), the same source of truth as the request gate's busy state.
    // The indicator is active exactly while the sum is non-zero, and rolls
    // continuously across a chain: a blank indicator while the gate refuses
    // requests — or while any other activity form is pending — is a bug.
    bool asyncActivityPending() const;
    // Set by runPrivilegedRequest()'s DONE-record terminals the moment a
    // scoped-regeneration completion chain is armed (BEFORE the gate
    // releases), cleared when the chain's invalidation funnel runs.  The
    // latch keeps the indicator continuous across the deferred-hook turn
    // between the finishing request and its regeneration (the roll-over
    // continuity clause: no idle tick in between).
    bool m_repairCompletionRegenPending = false;
    // The last ACTUAL operation's label, remembered so a chain leg or
    // waiting loop whose own operation is unnamed (a quiet reload, an armed
    // coalescing timer, a pending latch) keeps showing the chain's real
    // operation name instead of a generic or empty text (the user's
    // "the label names the actual operation" ruling — no new strings).
    QString m_lastActivityLabel;
    // True while the request that owns the single-request gate is a read-only
    // diagnostic. Diagnostics are the only kind the close path may abort: they
    // are non-critical and read-only, so sending the helper QUIT and
    // interrupting the wait loop terminates them safely. Mutating requests
    // (repairs, file copy, unlock, snapshots, shells) never set this and keep
    // their existing close gates.
    bool m_privilegedOperationIsDiagnostic = false;
    // Set by abortInFlightDiagnostic() while a diagnostic owns the gate. The
    // request's non-modal wait loop observes it and stops waiting immediately,
    // then reports the request as aborted instead of a protocol failure.
    bool m_privilegedRequestAbortRequested = false;
    // A8-04: set when the user force-stopped the running MUTATING request via
    // cancelRunningPrivilegedOperation().  When the request's DONE record then
    // arrives with a non-zero exit code, the run is reported aborted
    // fail-closed (never success) and the scope's diagnostic cache is
    // invalidated; a request that completed before the cancel landed keeps
    // its real result.
    bool m_privilegedRequestUserCancelled = false;
    // Round 16 (ITEM 1): the cancel flag above is cleared by the request-frame
    // gate guard the moment runPrivilegedRequest() returns, so the repair
    // callers (runRepairHelper/runFilesystemRepairFlow) could never see it.
    // This latch records the most recent request's user-cancel decision for
    // the caller's completion path; it is reset when the next request starts.
    bool m_lastPrivilegedRequestUserCancelled = false;
    // Round 119 (ITEM 1): set by the success-terminal handler (the DONE record
    // of an individual dialog-backed repair) after it invalidated the mapped
    // sections and scheduled the scoped regeneration while the review popup
    // was still open.  The repair completion path (runRepairHelper) consumes it
    // so the post-frame invalidation is not applied twice; it is reset when
    // the next request starts (like m_lastPrivilegedRequestUserCancelled).
    bool m_repairSuccessTerminalHandled = false;
    // Round 196 (ITEM 3): set by the cancel/abort-marker terminal handler (the
    // DONE-143 record of a user force-stop) after it applied the scoped
    // invalidation + scheduled the regeneration while the abort popup was
    // still open.  The post-frame cancel completion inside
    // runPrivilegedRequest consumes it so the invalidation is not applied
    // twice; it is reset when the next request starts (like
    // m_lastPrivilegedRequestUserCancelled).
    bool m_repairCancelTerminalHandled = false;
    // Round 210 (ITEM 3): re-entrancy guard for the device-tree height pass
    // (the same pattern as m_deviceColumnLayoutInProgress): the pass applies
    // a fixed height whose viewport resize re-enters the width-change hook.
    bool m_deviceTreeHeightPassInProgress = false;
    // Round 210 (ITEM 2, the post-close double-run fix): the scoped diagnostic
    // sections the walk-through's in-terminal re-generation COMMITTED during
    // the current walk-through session (commitWalkthroughScopedRegen records
    // them, runDisplayRepairSession clears them for a fresh session).  The
    // walk-through completion passes this set as the fresh sections so the
    // post-close stale-marking/autoRefresh reuses the already-refreshed cache
    // instead of re-running the same sections.  It is consulted ONLY for a
    // completion whose requested tool is `display-walkthrough`, so a stale
    // set can never leak into another repair's invalidation.
    QSet<QString> m_walkthroughCommittedSections;
    // A8-04: set when the user cancelled a read-only diagnostics run.  The
    // per-section and single-diagnostic run loops observe it after the
    // interrupted section returns: they stop the run and invalidate the
    // scope's cache (a cancelled run must never cache partial evidence).
    // Reset at the start of every diagnostics run path.
    bool m_diagnosticsUserCancelled = false;
    // A10-01: the protocol request id of the request that currently owns the
    // privileged gate.  cancelRunningPrivilegedOperation() writes the
    // record-level CANCEL\t<id> record for the mutating kinds: on the real
    // pkexec topology the unprivileged GUI cannot signal the root helper
    // (kill EPERM), so the CANCEL record over the session pipe is the only
    // reliable cancel channel.
    QByteArray m_privilegedRequestId;
    // A10-01: the active request's prompt input/send widgets (the progress
    // dialog's or the Shell pane's persistent line).  After the user clicks
    // Cancel on a mutating request the input line is disabled so an answer
    // can no longer continue the plan; the pointers are cleared when the
    // request frame ends (GateGuard).
    QPointer<QWidget> m_activePromptInput;
    QPointer<QWidget> m_activePromptSend;
    // A10-03: the diagnostic key of the in-flight diagnostic run ("" when
    // none): "report" for the Run All/all-sections runs, the section key for
    // an individual run.  cancelRunningPrivilegedOperation() invalidates
    // that section AT CANCEL INITIATION so no path can re-retrieve the
    // doomed cached section during the cancel window.
    QString m_inFlightDiagnosticKey;
    // Scope identity (the request's disk-path argument) of the request that
    // owns the gate above; empty when no request is active. A request that
    // finds the gate held is re-entrant by definition and must never block on
    // it; a request for a different disk is dropped as superseded instead.
    QString m_privilegedOperationScopeKey;
    // Title of the request that owns the gate, used in refusal log lines.
    QString m_privilegedOperationTitle;
    // Bounded safety net for a privileged request: after this many
    // milliseconds the wait is aborted, the unresponsive helper session is
    // closed and the request is reported as failed, so the UI can never stay
    // busy indefinitely. The default is deliberately generous (two hours) so
    // a legitimate long package/repair transaction is never aborted; the UI
    // regression tests shorten it.
    int m_privilegedRequestTimeoutMs = 2 * 60 * 60 * 1000;
    // Set when a Btrfs snapshot preload was requested while the gate was
    // held. The gate release re-runs it once for the then-current target; the
    // request itself is never queued on the gate.
    bool m_snapshotPreloadDeferred = false;
    // Set when a scope change invalidated diagnostics while the gate was
    // held. The gate release schedules exactly one coalesced regeneration for
    // the then-current scope instead of dropping the invalidation.
    bool m_scopeChangeRefreshPending = false;
    QString m_scopeChangeRefreshReason;
    // True while runFullRepair() owns the complete plan. Modifying stages keep
    // the evidence they were approved with and do not schedule their own
    // regeneration; finishFullRepairPlan() invalidates and regenerates once
    // after the last stage, including aborted and failed plans.
    bool m_fullRepairPlanInProgress = false;
    // Plan-owned progress dialog, shown the moment a Full Repair plan starts
    // and shared by every privileged request the plan runs (the file system
    // pre-stage inspect/repairs and the remaining helper stages). Its Close
    // button stays disabled until finishFullRepairPlan(); it is deleted when
    // the user closes it after the plan ends.
    QPointer<RepairProgressDialog> m_fullRepairProgressDialog;
    // True from the read-only file system check through the last selected
    // device's repair. Repair entry points refuse a second request with a
    // clear message while it is set, and the global busy indicator stays
    // visible until the complete flow ends (success, failure or cancel).
    bool m_filesystemRepairFlowActive = false;
    bool m_fullRepairPlanModified = false;
    // True when the plan executed at least one modifying stage, even if every
    // one of them reported unchanged. finishFullRepairPlan() uses it to log the
    // no-change notice instead of staying silent for a read-only-only plan.
    bool m_fullRepairPlanModifyingStageRan = false;
    // Union of the diagnostic sections invalidated by the plan's stages and
    // whether any stage required the complete set. Applied exactly once by
    // finishFullRepairPlan().
    QSet<QString> m_fullRepairPlanInvalidatedSections;
    bool m_fullRepairPlanRequiresFullInvalidation = false;
    // Ordered result of every Full Repair plan stage (the file system
    // pre-stage first, then the helper stages) plus whether its summary was
    // already written into the plan's log section. finishFullRepairPlan()
    // writes the summary for plans that never reached the helper (for example
    // a file-system-only plan) and clears both.
    QList<RepairStageResult> m_fullRepairPlanStageResults;
    bool m_fullRepairPlanSummaryLogged = false;
    // True when the EFI / UKI bootloader stage repaired the current scope in
    // this session. Reconcile boot stack then passes the explicit --post-efi
    // hint so the helper skips the second UKI rebuild and the duplicate GRUB
    // regeneration instead of guessing from the stage list.
    bool m_efiBootloaderRepaired = false;
    QString m_efiBootloaderRepairedScope;

    QProcess *m_privilegedSession = nullptr;
    // Private helper copies staged for pkexec (AppImage/FUSE or noexec mount),
    // the private directory each copy lives in, and the resolved source plus
    // the verified SHA-256 each copy was made from (the hash is what makes a
    // later reuse safe: the staged file is re-hashed against it). All copies
    // are removed when the window closes.
    struct StagedHelperSource {
        QString sourcePath;
        QString sha256;
    };
    QStringList m_stagedHelperPaths;
    QStringList m_stagedHelperDirs;
    QHash<QString, StagedHelperSource> m_stagedHelperSources;
    // Non-modal wait loop owned by the current ensurePrivilegedSession() call;
    // null unless a pkexec/Polkit authorization is being awaited. The session
    // QProcess handlers end the wait as soon as the outcome is known.
    QEventLoop *m_privilegedSessionWaitLoop = nullptr;
    quint64 m_privilegedRequestCounter = 0;
    bool m_privilegedSessionReady = false;
    // True while one ensurePrivilegedSession() call owns the single Polkit
    // conversation. Concurrent callers coalesce onto that request instead of
    // launching a second pkexec prompt.
    bool m_privilegedSessionRequestInFlight = false;
    // Set as soon as an in-flight authorization request is known to have
    // failed or been cancelled, so coalescing callers can stop waiting instead
    // of blocking until the authorization wait loop ends.
    bool m_privilegedSessionRequestFailed = false;

    QLabel *m_authorizationStatusLabel = nullptr;
    QPushButton *m_authorizeNowButton = nullptr;
    QString m_authorizationScopeRequested;
    QString m_authorizationDeferredScope;
    // Last explicit Authorize retry failure, surfaced in the scope controls so
    // a failed click can never look like a no-op. Cleared when a new attempt
    // starts or a session becomes usable.
    QString m_authorizationFailureText;
    bool m_authorizationRequestInFlight = false;
    // Round 16 (0.2.32 — the one-popup/one-retry contract): true once the
    // failure site has handled a FRESH attempt's outcome (the single popup,
    // the quiet cancel, or the automatic re-prompt); a caller that observes
    // the deferred-scope guard refusal instead owns its own outcome and the
    // guard resets the flag so that caller's dialog is never suppressed.
    bool m_authorizationOutcomePublished = false;
    // Round 16 (0.2.32): true while the automatic single re-prompt (the
    // wrong-password class) is in flight — its own failure stays quiet and
    // never re-arms another automatic retry.
    bool m_authorizationAutomaticRetryActive = false;
    // Round 16b (0.2.32 — the user's re-test): the CHAIN-WIDE popup latch —
    // the first failure popup of a failed-session cycle sets it, and every
    // popup site (the failure site for any later attempt — the automatic
    // re-prompt, the Authorize retry — and the deferred-action caller's
    // dialog) honors it, so the second popup physically cannot render after
    // the first in the same attempt chain, whatever the class.  Reset only
    // when the session becomes established (a fresh cycle), when the user
    // locks the session, or when a deliberate scope re-entry/commit resets
    // the chain (the round-15/15b resets).
    bool m_authorizationFailurePopupShown = false;
    // Round 17 (0.2.32 — the in-app agent): true once the agent's password
    // dialog was DISMISSED by the user during the current conversation; the
    // failure site maps it to the quiet cancel class (no popup, no
    // re-prompt — the deliberate dismissal must never be reported).  Cleared
    // when the next conversation registers.
    bool m_polkitAgentConversationDismissed = false;
    // Round 17f (0.2.32): true once the agent's conversation completed with
    // a FAILED authentication AFTER a submitted response — the positive
    // wrong-password evidence (the dismissal is the separate quiet path).
    // The failure site maps it to the WrongPassword class: the ONE popup
    // with the correct wording + the ONE automatic re-prompt.  Cleared when
    // the next conversation registers, on success, and when the failure site
    // consumes it.
    bool m_polkitAgentWrongPasswordPending = false;
#ifdef BOOT_BITCH_HAVE_POLKIT_AGENT
    // The registered in-app authentication agent for the current
    // session-establishment conversation (null outside the busy window).
    class BootBitchPolkitAgent *m_polkitAgent = nullptr;
#endif
    // Round 17 (0.2.32 — the UI-test seam): when set, the seam's failed
    // authorization simulates the agent's wrong-password conversation — the
    // ONE popup + the ONE automatic re-prompt (the first attempt carries the
    // failure detail, the retry resolves by the granted flag).
    bool m_uiTestPolkitAgentWrongPassword = false;
    quint64 m_privilegedSessionRequestCount = 0;
    bool m_uiTestPrivilegedSessionGranted = false;
    // Test-only hold time that keeps the UI-test authorization request
    // "in flight" so concurrency/coalescing can be exercised offscreen.
    int m_uiTestPrivilegedSessionDelayMs = 0;
    // Test-only per-key diagnostic result overrides so the offscreen suite can
    // inject realistic helper output (including the shared capability
    // preamble) without a privileged session.
    QMap<QString, QString> m_uiTestDiagnosticResults;
    // Test-only explicit freshness proof for the scope-entry reuse seam.  The
    // production path obtains the same line from diagnostic-fingerprint.
    QString m_uiTestEvidenceFingerprint;
    // Test-only one-shot launcher: when set, the concurrent session-log-delete
    // invocation runs this program (with the verb arguments appended) instead
    // of the resolved pkexec/helper, so the offscreen suite can prove the
    // gate-exempt mid-run delete without a real Polkit conversation.
    QString m_uiTestOneShotProgram;
};
