// Part of the boot-bitch-ui-tests read-only regression suite: core layout and diagnostics.
// The class declaration lives in MainWindowUiTest.h and the shared
// fixtures/helpers in UiTestHelpers.h; this file holds the core layout and diagnostics test
// implementations so the suite compiles as parallel translation units.
#include "MainWindowUiTest.h"
#include "UiTestHelpers.h"

using namespace UiTestDetail;

void MainWindowUiTest::initTestCase()
{
    QCoreApplication::setOrganizationName(QStringLiteral("BootBitch"));
    QCoreApplication::setOrganizationDomain(QStringLiteral("bootrepair.org"));
    QCoreApplication::setApplicationName(QStringLiteral("BootBitchUiTests"));
    QCoreApplication::setApplicationVersion(QStringLiteral(BOOT_BITCH_VERSION));

    QSettings settings(QStringLiteral("BootBitch"), QStringLiteral("BootBitch"));
    settings.clear();
    settings.sync();
}

// Clear Register must keep the cached diagnostic evidence and the on-screen
// register coherent: with warm caches it confirms first, then clears both the
// register and the diagnostic caches so every repair tool fails closed.
void MainWindowUiTest::clearRegisterClearsDiagnosticCachesWithConfirmation()
{
    ScopedSessionLogDir logDir;
    QVERIFY(logDir.isValid());

    MainWindow window;
    window.show();
    QVERIFY(QTest::qWaitForWindowExposed(&window));
    window.m_snapshotPreloadScheduled = true;
    prepareRepairScope(window);
    // Warm both scopes' caches so the confirmation path is exercised.
    cacheRepairEvidence(window, capabilityEvidence(false, true));
    QVERIFY(!window.m_targetDiagnosticCache.isEmpty());
    window.m_hostDiagnosticCache.insert(QStringLiteral("report"),
                                        QStringLiteral("Diagnostic: report\nhost evidence"));
    QVERIFY(!window.m_hostDiagnosticCache.isEmpty());
    QVERIFY(window.repairToolAvailable(QStringLiteral("gpu")));

    QPushButton *clearRegister = buttonWithText(window, QStringLiteral("Clear Register"));
    QVERIFY(clearRegister);
    acceptNextMessageBoxByText(&window, QStringLiteral("Clear"));
    clearRegister->click();

    QVERIFY2(window.m_targetDiagnosticCache.isEmpty(), "target cache must be cleared");
    QVERIFY2(window.m_hostDiagnosticCache.isEmpty(), "host cache must be cleared");
    QVERIFY2(window.m_targetDiagnosticsNeedRegeneration,
             "target diagnostics must be marked for regeneration");
    QVERIFY2(window.m_logView->toPlainText().contains(
                 QStringLiteral("repair tools are disabled")),
             "the clear must log that repair tools are disabled");
    // The repair tools now fail closed on the cleared single source of truth.
    QString reason;
    QVERIFY2(!window.repairToolAvailable(QStringLiteral("gpu"), &reason),
             "repair tools must be unavailable after the clear");
    QTreeWidgetItem *gpu = repairItem(window, QStringLiteral("gpu"));
    QVERIFY(gpu);
    QVERIFY2(gpu->text(1).startsWith(QStringLiteral("Unavailable:")),
             qPrintable(gpu->text(1)));
}

// The repair tool detail pane must name the missing diagnostic by its
// human-readable title, never the raw programmatic key.
void MainWindowUiTest::repairToolStatusLineNamesMissingDiagnosticByTitle()
{
    MainWindow window;
    window.show();
    QVERIFY(QTest::qWaitForWindowExposed(&window));
    window.m_snapshotPreloadScheduled = true;
    prepareRepairScope(window);
    // GPU capability evidence is available, but the gpu diagnostic section is
    // not cached, so the tool is gated only by the missing diagnostic.
    cacheRepairEvidence(window, capabilityEvidence(false, true));
    QVERIFY(window.m_targetDiagnosticCache.value(QStringLiteral("gpu")).trimmed().isEmpty());
    QVERIFY(window.repairToolAvailable(QStringLiteral("gpu")));

    QTreeWidgetItem *gpu = repairItem(window, QStringLiteral("gpu"));
    QVERIFY(gpu);
    window.m_repairToolTree->setCurrentItem(gpu);
    window.updateRepairToolDetails();

    QVERIFY(window.m_repairToolPlanStatus);
    const QString status = window.m_repairToolPlanStatus->text();
    QVERIFY2(status.contains(QStringLiteral("missing diagnostic: Graphics / GPU driver stack")),
             qPrintable(status));
    QVERIFY2(!status.contains(QStringLiteral("missing diagnostic: gpu")),
             qPrintable(status));
    QVERIFY2(!window.m_repairToolButton->isEnabled(),
             "the Run action must stay disabled while the diagnostic is missing");
}

// Each Diagnostics list item carries a short one-sentence tooltip, never the
// full detail-pane description (which is still shown via m_diagnosticDescription).
void MainWindowUiTest::diagnosticListItemTooltipsAreShort()
{
    MainWindow window;
    window.show();
    QVERIFY(QTest::qWaitForWindowExposed(&window));
    QVERIFY(window.m_diagnosticList);
    QCOMPARE(window.m_diagnosticList->count(), 21);

    const QHash<QString, QString> expected = {
        {QStringLiteral("environment"), QStringLiteral("Summarize the selected system, protection state and inspection readiness.")},
        {QStringLiteral("backend"), QStringLiteral("Detect the distribution, bootloader, ESP and current repair capability.")},
        {QStringLiteral("package"), QStringLiteral("Summarize pending configuration and broken dependency state read-only.")},
        {QStringLiteral("boot"), QStringLiteral("Show boot mounts, /boot and EFI contents read-only.")},
        {QStringLiteral("boot-evidence"), QStringLiteral("Correlate the boot chain, loader, kernel/initramfs and unlock evidence.")},
        {QStringLiteral("kernel"), QStringLiteral("Verify kernel files and matching initramfs images read-only.")},
        {QStringLiteral("grub"), QStringLiteral("Review GRUB configuration and /etc/default/grub read-only.")},
        {QStringLiteral("uki"), QStringLiteral("Inspect the ESP, UKI images and firmware entries.")},
        {QStringLiteral("display"), QStringLiteral("Review the configured display manager and login target.")},
        {QStringLiteral("gpu"), QStringLiteral("Review the kernel GPU driver and per-kernel DKMS build status read-only.")},
        {QStringLiteral("errors"), QStringLiteral("Read recent boot error-priority journal entries.")},
        {QStringLiteral("usage"), QStringLiteral("Summarize filesystem capacity and free space.")},
        {QStringLiteral("filesystem"), QStringLiteral("Run the read-only file system check and report each device's result.")},
        {QStringLiteral("fstab"), QStringLiteral("Display the selected system's fstab read-only.")},
        {QStringLiteral("btrfs"), QStringLiteral("Show Btrfs filesystem and subvolume information.")},
        {QStringLiteral("mapper"), QStringLiteral("Show device-mapper ancestry and cryptsetup state.")},
        {QStringLiteral("luks"), QStringLiteral("Show LUKS ancestry plus crypttab and fstab mapper references.")},
        {QStringLiteral("input"), QStringLiteral("Review keyboard, mouse and touchpad devices, modules and layout read-only.")},
        {QStringLiteral("network"), QStringLiteral("Review adapters, drivers, firmware and the live route/DNS state read-only.")},
        {QStringLiteral("numlock"), QStringLiteral("Review the per-stage Num Lock state and mechanisms read-only.")},
        {QStringLiteral("report"), QStringLiteral("Combine every read-only diagnostic for the selected scope.")}
    };

    for (int i = 0; i < window.m_diagnosticList->count(); ++i) {
        QListWidgetItem *item = window.m_diagnosticList->item(i);
        const QString key = item->data(Qt::UserRole).toString();
        const QString tooltip = item->toolTip();
        QVERIFY2(expected.contains(key), qPrintable(QStringLiteral("unexpected diagnostic key: %1").arg(key)));
        QCOMPARE(tooltip, expected.value(key));
        // The tooltip must be a single concise sentence, far shorter than the
        // detail-pane description it replaced (all are well under 80 chars).
        QVERIFY2(tooltip.size() < 80,
                 qPrintable(QStringLiteral("tooltip for %1 is not short: %2").arg(key, tooltip)));
    }
}

void MainWindowUiTest::filesystemRepairToolRowIsGatedByCapabilityEvidence()
{
    MainWindow window;
    window.show();
    QVERIFY(QTest::qWaitForWindowExposed(&window));
    window.m_snapshotPreloadScheduled = true;

    prepareRepairScope(window);
    QVERIFY(window.m_repairToolTree);
    QTreeWidgetItem *filesystemItem = repairItem(window, QStringLiteral("filesystem"));
    QVERIFY2(filesystemItem, "the File system repair tool row must exist");
    QCOMPARE(filesystemItem->text(0), QStringLiteral("File system repair"));

    // Unavailable evidence disables the row and surfaces the helper's reason.
    QString evidence = capabilityEvidence(false, true);
    evidence += QStringLiteral("Repair tool filesystem: unavailable|No supported file system check tool is installed in the recovery environment\n");
    cacheRepairEvidence(window, evidence);
    window.updateFullRepairSummary();
    filesystemItem = repairItem(window, QStringLiteral("filesystem"));
    QVERIFY(filesystemItem);
    QVERIFY2(!window.repairToolAvailable(QStringLiteral("filesystem")),
             "an unavailable filesystem capability must fail closed");
    QVERIFY(filesystemItem->text(1).contains(QStringLiteral("No supported file system check tool")));
    QVERIFY(window.m_fullRepairFilesystem);
    QVERIFY2(!window.m_fullRepairFilesystem->isEnabled(),
             "the Settings stage must be disabled with the unavailable capability");
    QVERIFY2(window.m_fullRepairFilesystem->toolTip().contains(
                 QStringLiteral("No supported file system check tool")),
             "the disabled Settings stage must surface the helper's reason");
    QVERIFY2(!window.selectedRepairStages().contains(QStringLiteral("filesystem")),
             "an unavailable filesystem stage must never enter the execution plan");

    // Available evidence enables the row.
    evidence = capabilityEvidence(false, true);
    evidence += QStringLiteral("Repair tool filesystem: available\n");
    cacheRepairEvidence(window, evidence);
    window.updateFullRepairSummary();
    QVERIFY2(window.repairToolAvailable(QStringLiteral("filesystem")),
             "available filesystem capability evidence must enable the tool");
    QVERIFY(window.m_fullRepairFilesystem->isEnabled());

    window.m_repairToolTree->setCurrentItem(repairItem(window, QStringLiteral("filesystem")));
    window.updateRepairToolDetails();
    QVERIFY(window.m_repairToolTitle);
    QVERIFY(window.m_repairToolTitle->text().contains(QStringLiteral("File system repair")));
    QVERIFY(window.m_repairToolButton);
    QVERIFY2(window.m_repairToolButton->isEnabled(),
             "the Check File Systems action must be enabled for an available filesystem capability");
    QVERIFY(window.m_repairToolDescription->text().contains(QStringLiteral("read-only")));
    QVERIFY(window.m_repairToolDescription->text().contains(QStringLiteral("still-mounted file systems")));
}

void MainWindowUiTest::kernelRepairActionsDeriveFromEvidenceAndProtectRunning()
{
    MainWindow window;
    window.show();
    QVERIFY(QTest::qWaitForWindowExposed(&window));
    prepareRepairScope(window);

    // Evidence with every action class present (running != latest so the newest
    // kernel is removable too).
    const QString fullEvidence =
        QStringLiteral("Kernel running: 7.1.8.2-tuxedo-amd64\n")
        + QStringLiteral("Kernel latest: 7.1.9.1-tuxedo-amd64\n")
        + QStringLiteral("Kernel repository latest: 7.1.9.3-tuxedo-amd64\n")
        + QStringLiteral("Kernel removable: 7.1.7.0-tuxedo-amd64 size=1048576 "
                         "pkgs=linux-image-7.1.7.0-tuxedo-amd64\n")
        + QStringLiteral("Kernel orphaned headers: 6.2.0-1000-generic\n")
        + QStringLiteral("Kernel orphaned kernel: 7.0.0-0-tuxedo-amd64\n")
        + QStringLiteral("Kernel orphaned build support: 7.1.10.2 pkg=linux-kbuild-7.1.10.2\n")
        + QStringLiteral("Kernel incomplete: 7.1.9.1-tuxedo-amd64\n")
        + QStringLiteral("Kernel missing headers: 7.1.9.1-tuxedo-amd64\n");
    const QList<QPair<QString, QString>> actions = MainWindow::kernelRepairActionsFor(fullEvidence);
    QStringList labels;
    for (const QPair<QString, QString> &action : actions) {
        labels << action.first;
    }
    QVERIFY2(labels.contains(QStringLiteral("Remove oldest/superseded kernel(s)")),
             qPrintable(labels.join(QLatin1Char('|'))));
    QVERIFY2(labels.contains(QStringLiteral("Remove newest kernel")),
             qPrintable(labels.join(QLatin1Char('|'))));
    QVERIFY2(labels.contains(QStringLiteral("Remove orphaned headers")),
             qPrintable(labels.join(QLatin1Char('|'))));
    QVERIFY2(labels.contains(QStringLiteral("Remove orphaned kernel components")),
             qPrintable(labels.join(QLatin1Char('|'))));
    QVERIFY2(labels.contains(QStringLiteral("Remove orphaned kernel build support")),
             qPrintable(labels.join(QLatin1Char('|'))));
    QVERIFY2(labels.contains(QStringLiteral("Install missing headers")),
             qPrintable(labels.join(QLatin1Char('|'))));
    QVERIFY2(labels.contains(QStringLiteral("Reinstall/complete a kernel")),
             qPrintable(labels.join(QLatin1Char('|'))));
    QVERIFY2(labels.contains(QStringLiteral("Install repository-latest kernel")),
             qPrintable(labels.join(QLatin1Char('|'))));

    // The running kernel is never offered for removal: no action label names it
    // and no stage for a removal action carries the running version. The newest
    // is removable here (running != latest) but the running kernel must never
    // appear in any action.
    QVERIFY2(!labels.join(QLatin1Char(' ')).contains(QStringLiteral("7.1.8.2-tuxedo-amd64")),
             qPrintable(labels.join(QLatin1Char('|'))));

    // When the newest kernel IS the running kernel, "Remove newest kernel" is
    // never offered.
    const QString runningIsNewest =
        QStringLiteral("Kernel running: 7.1.9.1-tuxedo-amd64\n")
        + QStringLiteral("Kernel latest: 7.1.9.1-tuxedo-amd64\n")
        + QStringLiteral("Kernel removable: 7.1.7.0-tuxedo-amd64 size=1048576 "
                         "pkgs=linux-image-7.1.7.0-tuxedo-amd64\n");
    const QList<QPair<QString, QString>> runningNewest = MainWindow::kernelRepairActionsFor(runningIsNewest);
    for (const QPair<QString, QString> &action : runningNewest) {
        QVERIFY2(action.first != QStringLiteral("Remove newest kernel"),
                 "the running kernel must never be offered as the newest to remove");
    }

    // A repair target has no running kernel ("Kernel running: none" or empty),
    // so "remove newest" is offered only when an older (removable) kernel exists
    // to fall back to -- never merely because the newest differs from a host
    // kernel.
    const QString targetWithOlder =
        QStringLiteral("Kernel running: none\n")
        + QStringLiteral("Kernel latest: 7.1.9.1-tuxedo-amd64\n")
        + QStringLiteral("Kernel removable: 7.1.8.2-tuxedo-amd64 size=1048576 "
                         "pkgs=linux-image-7.1.8.2-tuxedo-amd64\n");
    bool targetOffersRemoveNewest = false;
    for (const QPair<QString, QString> &action : MainWindow::kernelRepairActionsFor(targetWithOlder)) {
        if (action.first == QStringLiteral("Remove newest kernel")) {
            targetOffersRemoveNewest = true;
        }
    }
    QVERIFY2(targetOffersRemoveNewest,
             "a target with an older kernel must offer remove-newest");

    const QString targetSingle =
        QStringLiteral("Kernel running: none\n")
        + QStringLiteral("Kernel latest: 7.1.9.1-tuxedo-amd64\n");
    for (const QPair<QString, QString> &action : MainWindow::kernelRepairActionsFor(targetSingle)) {
        QVERIFY2(action.first != QStringLiteral("Remove newest kernel"),
                 "a target with a single kernel must never offer remove-newest");
    }

    // No evidence yields no actions (the menu then reports nothing actionable).
    const QList<QPair<QString, QString>> empty = MainWindow::kernelRepairActionsFor(QString());
    QVERIFY2(empty.isEmpty(), "no evidence must derive no actions");

    // Each individual evidence line maps to exactly its own action (no
    // auto-removal: an action only fires when its evidence exists).
    QVERIFY2(MainWindow::kernelRepairActionsFor(QStringLiteral("Kernel removable: 6.2.0-1000-generic pkgs=linux-image-6.2.0-1000-generic\n")).size() == 1,
             "only the removable evidence must produce one action");
    QVERIFY2(MainWindow::kernelRepairActionsFor(QStringLiteral("Kernel running: a\nKernel latest: b\n")).size() == 1,
             "a broken newest (running != latest) must produce exactly the remove-newest action");
    QVERIFY2(MainWindow::kernelRepairActionsFor(QStringLiteral("Kernel orphaned kernel: 1.0\n")).size() == 1,
             "an orphaned kernel must produce exactly one action");
    QVERIFY2(MainWindow::kernelRepairActionsFor(
                 QStringLiteral("Kernel orphaned build support: 7.1.10.2 pkg=linux-kbuild-7.1.10.2\n")).size() == 1,
             "an orphaned build-support package must produce exactly one action");
    QVERIFY2(MainWindow::kernelRepairActionsFor(QStringLiteral("Kernel incomplete: 1.0\n")).size() == 1,
             "an incomplete kernel must produce exactly one action");
    QVERIFY2(MainWindow::kernelRepairActionsFor(
                 QStringLiteral("Kernel latest: a\nKernel repository latest: b\n")).size() == 1,
             "repo-latest newer than installed must produce exactly one action");
}

// The interactive kernel repair must hand the cached `kernel` diagnostic
// section to the helper as its --baseline (serialized to base64), so the menu
// consumes the single cached source of truth instead of re-collecting.
void MainWindowUiTest::kernelRepairSessionSerializesCachedBaseline()
{
    ScopedSessionLogDir logDir;
    QVERIFY(logDir.isValid());

    MainWindow window;
    window.show();
    QVERIFY(QTest::qWaitForWindowExposed(&window));
    prepareRepairScope(window);
    window.m_snapshotPreloadScheduled = true;
    window.m_autoRefreshDiagnostics->setChecked(false);
    cacheRepairEvidence(window, capabilityEvidence(false, true));
    const QString kernelSection = QStringLiteral(
        "Kernel running: 7.1.9.1-tuxedo-amd64\n"
        "Kernel latest: 7.1.9.1-tuxedo-amd64\n"
        "Kernel removable: 7.1.8.2-tuxedo-amd64 size=1048576 "
        "pkgs=linux-image-7.1.8.2-tuxedo-amd64\n");
    window.m_targetDiagnosticCache.insert(QStringLiteral("kernel"), kernelSection);

    QTemporaryDir requestDir;
    QVERIFY(requestDir.isValid());
    const QString capturePath = requestDir.filePath(QStringLiteral("kernels-request.log"));
    QVERIFY2(startChangeStatusFakePrivilegedSession(window, capturePath, QStringList()),
             "the scripted privileged session must start");
    closeRepairProgressDialogWhenDone(&window);

    QTreeWidgetItem *item = repairItem(window, QStringLiteral("kernels"));
    QVERIFY(item);
    window.m_repairToolTree->setCurrentItem(item);
    window.runSelectedRepairTool();

    const QStringList args = capturedHelperArguments(capturePath);
    QVERIFY2(args.contains(QStringLiteral("kernels")),
             qPrintable(args.join(QLatin1Char(' '))));
    const int baselineIndex = args.indexOf(QStringLiteral("--baseline"));
    QVERIFY2(baselineIndex >= 0 && baselineIndex + 1 < args.size(),
             "the kernel repair must serialize the cached section as --baseline <base64>");
    const QString decoded = QString::fromUtf8(
        QByteArray::fromBase64(args.at(baselineIndex + 1).toLatin1()));
    QCOMPARE(decoded, kernelSection);
}

// The interactive GPU repair must hand the cached `gpu` diagnostic section to
// the helper as --gpu-baseline and the cached `kernel` section as --baseline
// (both serialized to base64), so the GPU menu and the kernel-dependent GPU
// actions consume the single cached sources of truth instead of re-collecting.
void MainWindowUiTest::gpuRepairSessionSerializesGpuAndKernelBaselines()
{
    ScopedSessionLogDir logDir;
    QVERIFY(logDir.isValid());

    MainWindow window;
    window.show();
    QVERIFY(QTest::qWaitForWindowExposed(&window));
    prepareRepairScope(window);
    window.m_snapshotPreloadScheduled = true;
    window.m_autoRefreshDiagnostics->setChecked(false);
    cacheRepairEvidence(window, capabilityEvidence(false, true));
    const QString gpuSection = QStringLiteral(
        "GPU hardware: 10de:24b0 (10de:24b0) [driver-in-use=nvidia]\n"
        "GPU hardware note: recovery-host\n"
        "GPU kernel module loaded: nvidia\n"
        "GPU installed driver packages: nvidia-driver@560.28.03\n"
        "GPU expected driver: nvidia (source=hardware-pciid)\n"
        "GPU driver mismatch: nvidia vs nouveau (reason=expected nvidia but the installed driver is nouveau)\n");
    const QString kernelSection = QStringLiteral(
        "Kernel running: 7.1.9.1-tuxedo-amd64\n"
        "Kernel latest: 7.1.9.1-tuxedo-amd64\n"
        "Kernel removable: 7.1.8.2-tuxedo-amd64 size=1048576 "
        "pkgs=linux-image-7.1.8.2-tuxedo-amd64\n");
    window.m_targetDiagnosticCache.insert(QStringLiteral("gpu"), gpuSection);
    window.m_targetDiagnosticCache.insert(QStringLiteral("kernel"), kernelSection);

    QTemporaryDir requestDir;
    QVERIFY(requestDir.isValid());
    const QString capturePath = requestDir.filePath(QStringLiteral("gpu-request.log"));
    QVERIFY2(startChangeStatusFakePrivilegedSession(window, capturePath, QStringList()),
             "the scripted privileged session must start");
    closeRepairProgressDialogWhenDone(&window);

    QTreeWidgetItem *item = repairItem(window, QStringLiteral("gpu"));
    QVERIFY(item);
    window.m_repairToolTree->setCurrentItem(item);
    window.runSelectedRepairTool();

    const QStringList args = capturedHelperArguments(capturePath);
    QVERIFY2(args.contains(QStringLiteral("gpu")),
             qPrintable(args.join(QLatin1Char(' '))));
    const int gpuBaselineIndex = args.indexOf(QStringLiteral("--gpu-baseline"));
    QVERIFY2(gpuBaselineIndex >= 0 && gpuBaselineIndex + 1 < args.size(),
             "the GPU repair must serialize the cached section as --gpu-baseline <base64>");
    const QString decodedGpu = QString::fromUtf8(
        QByteArray::fromBase64(args.at(gpuBaselineIndex + 1).toLatin1()));
    QCOMPARE(decodedGpu, gpuSection);

    const int kernelBaselineIndex = args.indexOf(QStringLiteral("--baseline"));
    QVERIFY2(kernelBaselineIndex >= 0 && kernelBaselineIndex + 1 < args.size(),
             "the GPU repair must serialize the cached kernel section as --baseline <base64>");
    const QString decodedKernel = QString::fromUtf8(
        QByteArray::fromBase64(args.at(kernelBaselineIndex + 1).toLatin1()));
    QCOMPARE(decodedKernel, kernelSection);
}

// Round 86 (defect B): the round-85 interactive input-device and network
// repair sessions must DISPATCH — the GUI's privileged-argument allow-list
// accepts --input-baseline / --network-baseline (the round-85 wiring missed
// the registration and both tools were refused before dispatch) — and hand
// the cached `input`/`network` diagnostic sections to the helper as
// --input-baseline <base64> / --network-baseline <base64> (the single cached
// sources of truth, the gpu pattern).
void MainWindowUiTest::inputNetworkRepairSessionsSerializeBaselinesAndDispatch()
{
    ScopedSessionLogDir logDir;
    QVERIFY(logDir.isValid());

    MainWindow window;
    window.show();
    QVERIFY(QTest::qWaitForWindowExposed(&window));
    prepareRepairScope(window);
    window.m_snapshotPreloadScheduled = true;
    window.m_autoRefreshDiagnostics->setChecked(false);
    QString evidence = capabilityEvidence(false, true);
    // The two round-85 capability rows must be available for the session gates.
    evidence += QStringLiteral(
        "Repair tool input-devices: available\n"
        "Repair tool network: available\n");
    cacheRepairEvidence(window, evidence);
    const QString inputSection = QStringLiteral(
        "Input device (boot log): AT Translated Set 2 keyboard\n"
        "Input verdict: initramfs-keyboard-missing\n");
    const QString networkSection = QStringLiteral(
        "Network config backend: NetworkManager\n"
        "Network classification: blacklist-removal\n");
    window.m_targetDiagnosticCache.insert(QStringLiteral("input"), inputSection);
    window.m_targetDiagnosticCache.insert(QStringLiteral("network"), networkSection);

    QTemporaryDir requestDir;
    QVERIFY(requestDir.isValid());
    const QString capturePath = requestDir.filePath(QStringLiteral("input-network-request.log"));
    QVERIFY2(startChangeStatusFakePrivilegedSession(
                 window, capturePath,
                 {QStringLiteral("input-devices=unchanged|reason:input-verified"),
                  QStringLiteral("network=unchanged|reason:network-verified")}),
             "the scripted privileged session must start");

    // The input-device session: dispatch + the serialized input baseline.
    closeRepairProgressDialogWhenDone(&window);
    QTreeWidgetItem *inputItem = repairItem(window, QStringLiteral("input-devices"));
    QVERIFY(inputItem);
    window.m_repairToolTree->setCurrentItem(inputItem);
    window.runSelectedRepairTool();

    {
        const QStringList args = capturedHelperArguments(capturePath);
        QVERIFY2(args.contains(QStringLiteral("input-devices")),
                 qPrintable(args.join(QLatin1Char(' '))));
        const int baselineIndex = args.indexOf(QStringLiteral("--input-baseline"));
        QVERIFY2(baselineIndex >= 0 && baselineIndex + 1 < args.size(),
                 "the input repair must dispatch with --input-baseline <base64>");
        const QString decoded = QString::fromUtf8(
            QByteArray::fromBase64(args.at(baselineIndex + 1).toLatin1()));
        QCOMPARE(decoded, inputSection);
    }

    // The network session: dispatch + the serialized network baseline.
    // (The completed first repair re-scanned the device tree — re-seed the
    // synthetic scope for the second dispatch.)
    prepareRepairScope(window);
    closeRepairProgressDialogWhenDone(&window);
    QTreeWidgetItem *networkItem = repairItem(window, QStringLiteral("network"));
    QVERIFY(networkItem);
    window.m_repairToolTree->setCurrentItem(networkItem);
    window.runSelectedRepairTool();

    {
        const QStringList args = capturedHelperArguments(capturePath);
        QVERIFY2(args.contains(QStringLiteral("network")),
                 qPrintable(args.join(QLatin1Char(' '))));
        const int baselineIndex = args.indexOf(QStringLiteral("--network-baseline"));
        QVERIFY2(baselineIndex >= 0 && baselineIndex + 1 < args.size(),
                 "the network repair must dispatch with --network-baseline <base64>");
        const QString decoded = QString::fromUtf8(
            QByteArray::fromBase64(args.at(baselineIndex + 1).toLatin1()));
        QCOMPARE(decoded, networkSection);
    }
}

// The boot-stack reconciliation must hand its four component baselines to the
// helper as --evidence <section> <base64> (mapper/crypttab boot-evidence,
// initramfs kernel, EFI/UKI uki, GRUB grub), so the reconciliation reuses the
// cached evidence instead of re-collecting it.
void MainWindowUiTest::bootstackSerializesComponentBaselines()
{
    ScopedSessionLogDir logDir;
    QVERIFY(logDir.isValid());

    MainWindow window;
    window.show();
    QVERIFY(QTest::qWaitForWindowExposed(&window));
    prepareRepairScope(window);
    window.m_snapshotPreloadScheduled = true;
    window.m_autoRefreshDiagnostics->setChecked(false);
    cacheRepairEvidence(window, capabilityEvidence(false, true));

    QTemporaryDir requestDir;
    QVERIFY(requestDir.isValid());
    const QString capturePath = requestDir.filePath(QStringLiteral("bootstack-request.log"));
    QVERIFY2(startChangeStatusFakePrivilegedSession(window, capturePath, QStringList()),
             "the scripted privileged session must start");
    closeRepairProgressDialogWhenDone(&window);
    acceptNextMessageBox(&window, QMessageBox::Yes);

    QTreeWidgetItem *item = repairItem(window, QStringLiteral("bootstack"));
    QVERIFY(item);
    window.m_repairToolTree->setCurrentItem(item);
    window.runSelectedRepairTool();

    const QStringList args = capturedHelperArguments(capturePath);
    QVERIFY2(args.contains(QStringLiteral("boot-stack")),
             qPrintable(args.join(QLatin1Char(' '))));
    for (const QString &section : {QStringLiteral("boot-evidence"), QStringLiteral("kernel"),
                                   QStringLiteral("uki"), QStringLiteral("grub")}) {
        int found = -1;
        for (int i = 0; i + 2 < args.size(); ++i) {
            if (args.at(i) == QStringLiteral("--evidence") && args.at(i + 1) == section) {
                found = i;
                break;
            }
        }
        QVERIFY2(found >= 0,
                 qPrintable(QStringLiteral("missing --evidence %1 in %2")
                                .arg(section, args.join(QLatin1Char(' ')))));
        QVERIFY2(!QByteArray::fromBase64(args.at(found + 2).toLatin1()).isEmpty(),
                 qPrintable(QStringLiteral("empty %1 baseline payload").arg(section)));
    }
}

// A repair tool must refuse to run — with a warning naming the missing
// diagnostic section by its human-readable title and without launching the
// privileged helper — when any required cached section is absent. The DKMS
// repair requires the `kernel` section, so dropping it must abort.
void MainWindowUiTest::repairToolRefusesRunWhenRequiredDiagnosticMissing()
{
    ScopedSessionLogDir logDir;
    QVERIFY(logDir.isValid());

    MainWindow window;
    window.show();
    QVERIFY(QTest::qWaitForWindowExposed(&window));
    prepareRepairScope(window);
    window.m_snapshotPreloadScheduled = true;
    window.m_autoRefreshDiagnostics->setChecked(false);
    cacheRepairEvidence(window, capabilityEvidence(false, true));
    // DKMS requires the `kernel` section; remove it so the run must refuse.
    window.m_targetDiagnosticCache.remove(QStringLiteral("kernel"));

    QString reason;
    QVERIFY2(!window.repairEvidenceReadyForTool(QStringLiteral("dkms"), &reason),
             "the DKMS repair must refuse when its required kernel section is missing");
    QVERIFY2(reason.contains(QStringLiteral("Kernel / initramfs")),
             qPrintable(reason));

    QTemporaryDir requestDir;
    QVERIFY(requestDir.isValid());
    const QString capturePath = requestDir.filePath(QStringLiteral("refused-requests.log"));
    QVERIFY2(startChangeStatusFakePrivilegedSession(window, capturePath, QStringList()),
             "the scripted privileged session must start");
    closeRepairProgressDialogWhenDone(&window);
    acceptNextMessageBox(&window, QMessageBox::Ok);

    QTreeWidgetItem *item = repairItem(window, QStringLiteral("dkms"));
    QVERIFY(item);
    window.m_repairToolTree->setCurrentItem(item);
    window.runSelectedRepairTool();

    // The refusal must have aborted before the helper was launched: no request
    // record exists (the fake session only writes once it reads a BEGIN line).
    QFile file(capturePath);
    if (file.open(QIODevice::ReadOnly | QIODevice::Text)) {
        const QString captured = QString::fromUtf8(file.readAll());
        QVERIFY2(!captured.contains(QStringLiteral("BEGIN")),
                 "a missing required diagnostic must abort before launching the helper");
    }
}

// Round 41 (the user's Fedora regression): typing the answer + Enter at a
// repair CONFIRM prompt must SEND the answer.  The historical prompt-input
// discipline (the round-72 Enter-consumption subclass + the input focus —
// the legacy round-72/round-27 work, the modern round-E4 focus) requires:
// (1) the armed prompt input holds the focus so the typed answer lands in
// the line; (2) the Enter commits through returnPressed -> the ANSWER
// record, never the dialog's Cancel (the round-72 trap: the Return key
// propagated to the parent dialog and clicked the armed Cancel).  The
// focused-Cancel + Enter case is the INTENDED cancel and must keep working.
// The repair-dialog prompt surface drives the user's exact Fedora CONFIRM
// case (the shell surface shares the same prompt loop and answer commit).
void MainWindowUiTest::promptInputEnterSendsAnswerAndCancelFocusStillCancels()
{
    ScopedSessionLogDir logDir;
    QVERIFY(logDir.isValid());

    // ---- Part 1: the prompt -> type y -> Enter -> the SEND ----
    {
        MainWindow window;
        window.show();
        QVERIFY(QTest::qWaitForWindowExposed(&window));
        prepareRepairScope(window);
        window.m_snapshotPreloadScheduled = true;
        window.m_autoRefreshDiagnostics->setChecked(false);
        cacheRepairEvidence(window, capabilityEvidence(false, true));
        const QString gpuSection = QStringLiteral(
            "GPU hardware: 10de:24b0 (10de:24b0) [driver-in-use=nvidia]\n"
            "GPU expected driver: nvidia (source=hardware-pciid)\n");
        const QString kernelSection = QStringLiteral(
            "Kernel running: 7.1.9.1-tuxedo-amd64\n"
            "Kernel latest: 7.1.9.1-tuxedo-amd64\n");
        window.m_targetDiagnosticCache.insert(QStringLiteral("gpu"), gpuSection);
        window.m_targetDiagnosticCache.insert(QStringLiteral("kernel"), kernelSection);

        QTemporaryDir requestDir;
        QVERIFY(requestDir.isValid());
        const QString capturePath = requestDir.filePath(QStringLiteral("prompt-request.log"));
        QVERIFY2(startFakePrivilegedSession(window, capturePath, QStringLiteral("repairprompt")),
                 "the scripted privileged session must start");
        closeRepairProgressDialogWhenDone(&window);

        // The deferred interaction: the runSelectedRepairTool call below
        // blocks inside the request's nested prompt loop, so the typing runs
        // from a poll timer once the prompt input arms.  No widget context on
        // the connection: driver timers must keep ticking inside nested modal
        // exec loops (the round-47 rule).
        QTimer *promptDriver = new QTimer(&window);
        promptDriver->setInterval(20);
        bool promptSawFocus = false;
        QObject::connect(promptDriver, &QTimer::timeout,
                         [promptDriver, &window, &promptSawFocus] {
            QLineEdit *input = qobject_cast<QLineEdit *>(window.m_activePromptInput.data());
            if (!input || !input->isEnabled()) {
                return;
            }
            promptDriver->stop();
            // The regression's marker: the input must hold the focus so the
            // typed answer lands in the line (the historical discipline).
            promptSawFocus = input->hasFocus();
            if (!promptSawFocus) {
                input->setFocus();
                QTest::qWait(10);
                promptSawFocus = input->hasFocus();
            }
            QTest::keyClicks(input, QStringLiteral("y"));
            QTest::keyClick(input, Qt::Key_Return);
            promptDriver->deleteLater();
        });
        promptDriver->start();

        // Fail-fast bound (§0/§16 of the traps doc): the prompt exchange must
        // complete within the deadline.  A wedge must fail the slot loudly
        // naming the wait, never ride the QtTest 5-minute watchdog — the
        // D-C17 stall shape (a settling machine widened a dialog's
        // show()->exec-arming window and the one-click dialog drivers left
        // the nested loop stuck until the watchdog killed the function).
        bool promptExchangeStalled = false;
        QString promptStallDetail;
        QTimer *promptBackstop = new QTimer(&window);
        promptBackstop->setSingleShot(true);
        promptBackstop->setInterval(15000);
        QObject::connect(promptBackstop, &QTimer::timeout, [promptBackstop, &window,
                                                            &promptExchangeStalled, &promptStallDetail] {
            promptExchangeStalled = true;
            QLineEdit *input = qobject_cast<QLineEdit *>(window.m_activePromptInput.data());
            promptStallDetail = QStringLiteral(
                "the prompt exchange did not complete within 15 s (input armed=%1, enabled=%2)")
                .arg(input != nullptr)
                .arg(input ? input->isEnabled() : false);
            // Unwind the nested request wait so the assertions below fail
            // fast instead of hanging: send the record-level cancel the
            // production confirm path would write (the fake session reads it
            // as its answer and finishes the request), and dismiss any
            // visible modal dialog when the session is already gone.
            if (window.m_privilegedSession
                && window.m_privilegedSession->state() == QProcess::Running
                && !window.m_privilegedRequestId.isEmpty()) {
                window.m_privilegedSession->write(
                    "CANCEL\t" + window.m_privilegedRequestId + "\t\n");
            }
            for (QWidget *top : QApplication::topLevelWidgets()) {
                auto *dialog = qobject_cast<QDialog *>(top);
                if (dialog && dialog->isVisible()) {
                    dialog->reject();
                }
            }
            promptBackstop->deleteLater();
        });
        promptBackstop->start();

        QTreeWidgetItem *item = repairItem(window, QStringLiteral("gpu"));
        QVERIFY(item);
        window.m_repairToolTree->setCurrentItem(item);
        window.runSelectedRepairTool();

        QVERIFY2(!promptExchangeStalled,
                 qPrintable(QStringLiteral("the prompt exchange stalled: %1").arg(promptStallDetail)));
        QVERIFY2(promptSawFocus,
                 "the armed prompt input must hold the focus (the round-41 regression)");

        // The ANSWER record must carry the typed answer "y" — the Enter must
        // never have resolved the prompt as cancelled.
        QFile file(capturePath);
        QVERIFY(file.open(QIODevice::ReadOnly | QIODevice::Text));
        const QStringList lines = QString::fromUtf8(file.readAll())
            .split(QLatin1Char('\n'), Qt::SkipEmptyParts);
        QString sentAnswer;
        for (const QString &line : lines) {
            const QStringList fields = line.split(QLatin1Char('\t'));
            if (fields.size() >= 3 && fields.at(0) == QStringLiteral("ANSWER")) {
                sentAnswer = QString::fromUtf8(QByteArray::fromBase64(fields.at(2).toLatin1()));
            }
        }
        QCOMPARE(sentAnswer, QStringLiteral("y"));
        flushLogRefresh(window);
        QVERIFY2(!window.m_logView->toPlainText().contains(QStringLiteral("[prompt cancelled]")),
                 "the Enter must not resolve the answered prompt as cancelled");
        QVERIFY2(window.m_logView->toPlainText().contains(QStringLiteral(">> y")),
                 "the answer echo must appear in the transcript");
    }

    // ---- Part 2: the focus on Cancel + Enter = the intended cancel ----
    {
        MainWindow window;
        window.show();
        QVERIFY(QTest::qWaitForWindowExposed(&window));
        prepareRepairScope(window);
        window.m_snapshotPreloadScheduled = true;
        window.m_autoRefreshDiagnostics->setChecked(false);
        cacheRepairEvidence(window, capabilityEvidence(false, true));
        const QString gpuSection = QStringLiteral(
            "GPU hardware: 10de:24b0 (10de:24b0) [driver-in-use=nvidia]\n");
        const QString kernelSection = QStringLiteral(
            "Kernel running: 7.1.9.1-tuxedo-amd64\n");
        window.m_targetDiagnosticCache.insert(QStringLiteral("gpu"), gpuSection);
        window.m_targetDiagnosticCache.insert(QStringLiteral("kernel"), kernelSection);

        QTemporaryDir requestDir;
        QVERIFY(requestDir.isValid());
        const QString capturePath = requestDir.filePath(QStringLiteral("prompt-cancel-request.log"));
        QVERIFY2(startFakePrivilegedSession(window, capturePath, QStringLiteral("repairprompt")),
                 "the scripted privileged session must start");
        closeRepairProgressDialogWhenDone(&window);
        acceptNextMessageBox(&window, QMessageBox::Yes);
        acceptNextUniformOkDialog(&window);

        // Same driver discipline as Part 1: no widget context on the
        // connection, and the cancel click is deferred out of the tick (the
        // round-47 rule: a click whose handler opens the cancel-confirmation
        // exec must not block the tick's signal emission).
        QTimer *cancelDriver = new QTimer(&window);
        cancelDriver->setInterval(20);
        bool cancelButtonArmed = false;
        QObject::connect(cancelDriver, &QTimer::timeout,
                         [cancelDriver, &window, &cancelButtonArmed] {
            QLineEdit *input = qobject_cast<QLineEdit *>(window.m_activePromptInput.data());
            if (!input || !input->isEnabled()) {
                return;
            }
            cancelDriver->stop();
            QPointer<QPushButton> cancel;
            for (QWidget *top : QApplication::topLevelWidgets()) {
                cancel = top->findChild<QPushButton *>(QStringLiteral("repairProgressCancelButton"));
                if (cancel) {
                    break;
                }
            }
            cancelButtonArmed = cancel && cancel->isEnabled();
            if (cancelButtonArmed) {
                QTimer::singleShot(0, [cancel] {
                    if (cancel) {
                        cancel->setFocus();
                        cancel->click();
                    }
                });
            }
            cancelDriver->deleteLater();
        });
        cancelDriver->start();

        // Fail-fast bound, same contract as Part 1's backstop.
        bool cancelExchangeStalled = false;
        QString cancelStallDetail;
        QTimer *cancelBackstop = new QTimer(&window);
        cancelBackstop->setSingleShot(true);
        cancelBackstop->setInterval(15000);
        QObject::connect(cancelBackstop, &QTimer::timeout, [cancelBackstop, &window,
                                                            &cancelExchangeStalled, &cancelStallDetail] {
            cancelExchangeStalled = true;
            QLineEdit *input = qobject_cast<QLineEdit *>(window.m_activePromptInput.data());
            cancelStallDetail = QStringLiteral(
                "the cancel exchange did not complete within 15 s (input armed=%1, enabled=%2)")
                .arg(input != nullptr)
                .arg(input ? input->isEnabled() : false);
            if (window.m_privilegedSession
                && window.m_privilegedSession->state() == QProcess::Running
                && !window.m_privilegedRequestId.isEmpty()) {
                window.m_privilegedSession->write(
                    "CANCEL\t" + window.m_privilegedRequestId + "\t\n");
            }
            for (QWidget *top : QApplication::topLevelWidgets()) {
                auto *dialog = qobject_cast<QDialog *>(top);
                if (dialog && dialog->isVisible()) {
                    dialog->reject();
                }
            }
            cancelBackstop->deleteLater();
        });
        cancelBackstop->start();

        QTreeWidgetItem *item = repairItem(window, QStringLiteral("gpu"));
        QVERIFY(item);
        window.m_repairToolTree->setCurrentItem(item);
        window.runSelectedRepairTool();

        QVERIFY2(!cancelExchangeStalled,
                 qPrintable(QStringLiteral("the cancel exchange stalled: %1").arg(cancelStallDetail)));
        QVERIFY2(cancelButtonArmed,
                 "the Cancel button must be armed while a CONFIRM prompt waits (round 153.4)");
        QVERIFY2(window.m_activePromptInput.data() == nullptr
                     || !window.m_activePromptInput->isEnabled(),
                 "the cancel path must have disabled the prompt input (the A10-01 gate)");
        // The prompt input must be disabled after the cancel (A10-01): the
        // cancelled request must never accept a late answer.
        QLineEdit *cancelledInput = qobject_cast<QLineEdit *>(window.m_activePromptInput.data());
        QVERIFY2(!cancelledInput || !cancelledInput->isEnabled(),
                 "the prompt input must be disabled once the cancel was requested");
    }
}

// The round-204 split-verification budget fixture, updated for the
// 2026-12-04 G1 PROMPT-budget raise (8 -> 16, the MENU-48 unchanged).  The
// slot drives BOTH classes the per-request budgets protect, through the REAL
// request/prompt machinery (the fake session emits the exact wire shape):
// (1) the legitimate multi-round session — the G1 kernel-menu shape: 16
// confirmed actions in ONE privileged request = 16 MENU re-displays + 16
// dispatch CONFIRM PROMPTs, all 32 records answered with real payloads and
// NO budget error anywhere.  Under the pre-raise 8-prompt bound the 9th
// CONFIRM already failed closed — the discriminating pre-fix shape (the
// round-204 control reproduced it: the 9th ANSWER empty, premature
// user-declined).
// (2) the ordinary budget trip at the NEW boundary — 17 sequential PROMPT
// records: the first 16 are answered with payloads, the 17th is answered
// EMPTY with the budget-error line in the captured transcript (fail closed,
// the same path the round-204 fixture asserted at the old bound).
void MainWindowUiTest::promptBudgetBoundaryTripAndMenuSession()
{
    ScopedSessionLogDir logDir;
    QVERIFY(logDir.isValid());

    // ---- Drive 1: the legitimate multi-round kernel-menu session ----
    {
        MainWindow window;
        window.show();
        QVERIFY(QTest::qWaitForWindowExposed(&window));
        prepareRepairScope(window);
        window.m_snapshotPreloadScheduled = true;
        window.m_autoRefreshDiagnostics->setChecked(false);
        cacheRepairEvidence(window, capabilityEvidence(false, true));
        const QString gpuSection = QStringLiteral(
            "GPU hardware: 10de:24b0 (10de:24b0) [driver-in-use=nvidia]\n"
            "GPU expected driver: nvidia (source=hardware-pciid)\n");
        const QString kernelSection = QStringLiteral(
            "Kernel running: 7.1.9.1-tuxedo-amd64\n"
            "Kernel latest: 7.1.9.1-tuxedo-amd64\n");
        window.m_targetDiagnosticCache.insert(QStringLiteral("gpu"), gpuSection);
        window.m_targetDiagnosticCache.insert(QStringLiteral("kernel"), kernelSection);

        QTemporaryDir requestDir;
        QVERIFY(requestDir.isValid());
        const QString capturePath = requestDir.filePath(QStringLiteral("budget-menu-session.log"));
        QVERIFY2(startFakePrivilegedSession(window, capturePath, QStringLiteral("menupromptbudget")),
                 "the scripted privileged session must start");
        closeRepairProgressDialogWhenDone(&window);

        // The deferred interaction (the round-47 discipline): the request
        // call below blocks inside the nested prompt loop, so the answers are
        // typed from a poll timer the moment the prompt input arms.
        QTimer *promptDriver = new QTimer(&window);
        promptDriver->setInterval(20);
        int answersSent = 0;
        QObject::connect(promptDriver, &QTimer::timeout,
                         [promptDriver, &window, &answersSent] {
            if (answersSent >= 32) {
                return;
            }
            QLineEdit *input = qobject_cast<QLineEdit *>(window.m_activePromptInput.data());
            if (!input || !input->isEnabled()) {
                return;
            }
            // The round-41 focus discipline: re-assert the focus before the
            // keystrokes so the answer always lands in the armed line.
            if (!input->hasFocus()) {
                input->setFocus();
                QTest::qWait(10);
            }
            QTest::keyClicks(input, QStringLiteral("y"));
            QTest::keyClick(input, Qt::Key_Return);
            ++answersSent;
        });
        promptDriver->start();

        // Fail-fast bound (§0/§16 of the traps doc): the 32-record exchange
        // must complete within the deadline or the slot fails loudly naming
        // the wait, never riding the QtTest 5-minute watchdog.
        bool exchangeStalled = false;
        QString stallDetail;
        QTimer *backstop = new QTimer(&window);
        backstop->setSingleShot(true);
        backstop->setInterval(20000);
        QObject::connect(backstop, &QTimer::timeout, [backstop, &window,
                                                      &exchangeStalled, &stallDetail] {
            exchangeStalled = true;
            QLineEdit *input = qobject_cast<QLineEdit *>(window.m_activePromptInput.data());
            stallDetail = QStringLiteral(
                "the 32-record menu session did not complete within 20 s (input armed=%1, enabled=%2)")
                .arg(input != nullptr)
                .arg(input ? input->isEnabled() : false);
            if (window.m_privilegedSession
                && window.m_privilegedSession->state() == QProcess::Running
                && !window.m_privilegedRequestId.isEmpty()) {
                window.m_privilegedSession->write(
                    "CANCEL\t" + window.m_privilegedRequestId + "\t\n");
            }
            for (QWidget *top : QApplication::topLevelWidgets()) {
                auto *dialog = qobject_cast<QDialog *>(top);
                if (dialog && dialog->isVisible()) {
                    dialog->reject();
                }
            }
            backstop->deleteLater();
        });
        backstop->start();

        QTreeWidgetItem *item = repairItem(window, QStringLiteral("gpu"));
        QVERIFY(item);
        window.m_repairToolTree->setCurrentItem(item);
        window.runSelectedRepairTool();

        QVERIFY2(!exchangeStalled,
                 qPrintable(QStringLiteral("the menu session stalled: %1").arg(stallDetail)));
        QCOMPARE(answersSent, 32);

        QFile file(capturePath);
        QVERIFY(file.open(QIODevice::ReadOnly | QIODevice::Text));
        int payloadAnswers = 0;
        int emptyAnswers = 0;
        for (const QString &line : QString::fromUtf8(file.readAll())
                                       .split(QLatin1Char('\n'), Qt::SkipEmptyParts)) {
            const QStringList fields = line.split(QLatin1Char('\t'));
            if (fields.size() >= 3 && fields.at(0) == QStringLiteral("ANSWER")) {
                if (fields.at(2).isEmpty()) {
                    ++emptyAnswers;
                } else {
                    ++payloadAnswers;
                    QCOMPARE(QString::fromUtf8(QByteArray::fromBase64(fields.at(2).toLatin1())),
                             QStringLiteral("y"));
                }
            }
        }
        QCOMPARE(payloadAnswers, 32);
        QCOMPARE(emptyAnswers, 0);
        flushLogRefresh(window);
        QVERIFY2(!window.m_logView->toPlainText().contains(
                     QStringLiteral("exceeded the interactive prompt budget")),
                 "the legitimate 16-action kernel-menu session must not trip the raised PROMPT budget");
    }

    // ---- Drive 2: the ordinary budget trip at the new boundary ----
    {
        MainWindow window;
        window.show();
        QVERIFY(QTest::qWaitForWindowExposed(&window));
        prepareRepairScope(window);
        window.m_snapshotPreloadScheduled = true;
        window.m_autoRefreshDiagnostics->setChecked(false);
        cacheRepairEvidence(window, capabilityEvidence(false, true));
        const QString gpuSection = QStringLiteral(
            "GPU hardware: 10de:24b0 (10de:24b0) [driver-in-use=nvidia]\n");
        const QString kernelSection = QStringLiteral(
            "Kernel running: 7.1.9.1-tuxedo-amd64\n");
        window.m_targetDiagnosticCache.insert(QStringLiteral("gpu"), gpuSection);
        window.m_targetDiagnosticCache.insert(QStringLiteral("kernel"), kernelSection);

        QTemporaryDir requestDir;
        QVERIFY(requestDir.isValid());
        const QString capturePath = requestDir.filePath(QStringLiteral("budget-trip.log"));
        QVERIFY2(startFakePrivilegedSession(window, capturePath, QStringLiteral("promptbudget")),
                 "the scripted privileged session must start");
        closeRepairProgressDialogWhenDone(&window);

        // Same driver discipline as Drive 1: answer every armed prompt until
        // the expected 16 payload answers are sent; the 17th record is
        // answered EMPTY by the budget path itself (it never arms the input).
        QTimer *promptDriver = new QTimer(&window);
        promptDriver->setInterval(20);
        int answersSent = 0;
        QObject::connect(promptDriver, &QTimer::timeout,
                         [promptDriver, &window, &answersSent] {
            if (answersSent >= 16) {
                return;
            }
            QLineEdit *input = qobject_cast<QLineEdit *>(window.m_activePromptInput.data());
            if (!input || !input->isEnabled()) {
                return;
            }
            if (!input->hasFocus()) {
                input->setFocus();
                QTest::qWait(10);
            }
            QTest::keyClicks(input, QStringLiteral("y"));
            QTest::keyClick(input, Qt::Key_Return);
            ++answersSent;
        });
        promptDriver->start();

        bool exchangeStalled = false;
        QString stallDetail;
        QTimer *backstop = new QTimer(&window);
        backstop->setSingleShot(true);
        backstop->setInterval(20000);
        QObject::connect(backstop, &QTimer::timeout, [backstop, &window,
                                                      &exchangeStalled, &stallDetail] {
            exchangeStalled = true;
            QLineEdit *input = qobject_cast<QLineEdit *>(window.m_activePromptInput.data());
            stallDetail = QStringLiteral(
                "the 17-record budget trip did not complete within 20 s (input armed=%1, enabled=%2)")
                .arg(input != nullptr)
                .arg(input ? input->isEnabled() : false);
            if (window.m_privilegedSession
                && window.m_privilegedSession->state() == QProcess::Running
                && !window.m_privilegedRequestId.isEmpty()) {
                window.m_privilegedSession->write(
                    "CANCEL\t" + window.m_privilegedRequestId + "\t\n");
            }
            for (QWidget *top : QApplication::topLevelWidgets()) {
                auto *dialog = qobject_cast<QDialog *>(top);
                if (dialog && dialog->isVisible()) {
                    dialog->reject();
                }
            }
            backstop->deleteLater();
        });
        backstop->start();

        QTreeWidgetItem *item = repairItem(window, QStringLiteral("gpu"));
        QVERIFY(item);
        window.m_repairToolTree->setCurrentItem(item);
        window.runSelectedRepairTool();

        QVERIFY2(!exchangeStalled,
                 qPrintable(QStringLiteral("the budget trip stalled: %1").arg(stallDetail)));
        QCOMPARE(answersSent, 16);

        QFile file(capturePath);
        QVERIFY(file.open(QIODevice::ReadOnly | QIODevice::Text));
        int payloadAnswers = 0;
        int emptyAnswers = 0;
        for (const QString &line : QString::fromUtf8(file.readAll())
                                       .split(QLatin1Char('\n'), Qt::SkipEmptyParts)) {
            const QStringList fields = line.split(QLatin1Char('\t'));
            if (fields.size() >= 3 && fields.at(0) == QStringLiteral("ANSWER")) {
                if (fields.at(2).isEmpty()) {
                    ++emptyAnswers;
                } else {
                    ++payloadAnswers;
                    QCOMPARE(QString::fromUtf8(QByteArray::fromBase64(fields.at(2).toLatin1())),
                             QStringLiteral("y"));
                }
            }
        }
        QCOMPARE(payloadAnswers, 16);
        QCOMPARE(emptyAnswers, 1);
        flushLogRefresh(window);
        QVERIFY2(window.m_logView->toPlainText().contains(
                     QStringLiteral("exceeded the interactive prompt budget")),
                 "the 17th sequential PROMPT record must trip the raised budget with the error line in the captured transcript");
    }
}

// The required-sections mapping is the single list the repair-run gate and the
// baseline serialization both consume; every tool maps to its documented set.
void MainWindowUiTest::requiredDiagnosticSectionsMapping()
{
    QCOMPARE(MainWindow::requiredDiagnosticSectionsForTool(QStringLiteral("validate")),
             QStringList({QStringLiteral("environment")}));
    QCOMPARE(MainWindow::requiredDiagnosticSectionsForTool(QStringLiteral("filesystem")),
             QStringList({QStringLiteral("filesystem")}));
    for (const QString &key : {QStringLiteral("dpkg"), QStringLiteral("fixbroken"),
                               QStringLiteral("aptupdate"), QStringLiteral("upgrade")}) {
        QCOMPARE(MainWindow::requiredDiagnosticSectionsForTool(key),
                 QStringList({QStringLiteral("package")}));
    }
    QCOMPARE(MainWindow::requiredDiagnosticSectionsForTool(QStringLiteral("dkms")),
             QStringList({QStringLiteral("kernel")}));
    QCOMPARE(MainWindow::requiredDiagnosticSectionsForTool(QStringLiteral("display")),
             QStringList({QStringLiteral("display")}));
    QCOMPARE(MainWindow::requiredDiagnosticSectionsForTool(QStringLiteral("initramfs")),
             QStringList({QStringLiteral("kernel")}));
    QCOMPARE(MainWindow::requiredDiagnosticSectionsForTool(QStringLiteral("efi")),
             QStringList({QStringLiteral("uki")}));
    QCOMPARE(MainWindow::requiredDiagnosticSectionsForTool(QStringLiteral("grub")),
             QStringList({QStringLiteral("grub")}));
    QCOMPARE(MainWindow::requiredDiagnosticSectionsForTool(QStringLiteral("extlinux")),
             QStringList({QStringLiteral("boot-evidence")}));
    QCOMPARE(MainWindow::requiredDiagnosticSectionsForTool(QStringLiteral("bootstack")),
             QStringList({QStringLiteral("boot-evidence"), QStringLiteral("kernel"),
                          QStringLiteral("uki"), QStringLiteral("grub")}));
    QCOMPARE(MainWindow::requiredDiagnosticSectionsForTool(QStringLiteral("kernels")),
             QStringList({QStringLiteral("kernel")}));
    QCOMPARE(MainWindow::requiredDiagnosticSectionsForTool(QStringLiteral("gpu")),
             QStringList({QStringLiteral("gpu"), QStringLiteral("kernel")}));
}

void MainWindowUiTest::reasonKeyTokensMapToLocalizedStringsAndUnknownKeysPassThrough()
{
    MainWindow window;
    window.show();
    QVERIFY(QTest::qWaitForWindowExposed(&window));
    window.m_snapshotPreloadScheduled = true;
    prepareRepairScope(window);

    // A known reason key maps to its translatable source (the English fallback
    // renders when no translator is loaded) and still fails closed.
    QString evidence = capabilityEvidence(false, true);
    evidence += QStringLiteral("Repair tool dpkg: unavailable|reason:missing-dpkg\n");
    cacheRepairEvidence(window, evidence);
    QString reason;
    QVERIFY2(!window.repairToolAvailable(QStringLiteral("dpkg"), &reason),
             "a reason-key unavailable state must fail closed");
    QCOMPARE(reason, QStringLiteral("dpkg is not installed in the target."));

    // An unknown reason key passes through verbatim (raw fallback), never a
    // fabricated string, and still fails closed.
    evidence = capabilityEvidence(false, true);
    evidence += QStringLiteral("Repair tool dpkg: unavailable|reason:totally-unknown-key\n");
    cacheRepairEvidence(window, evidence);
    QVERIFY2(!window.repairToolAvailable(QStringLiteral("dpkg"), &reason),
             "an unknown reason key must fail closed");
    QCOMPARE(reason, QStringLiteral("reason:totally-unknown-key"));

    // A legacy English-prose reason passes through verbatim (backward
    // compatibility for a mixed helper/GUI rollout).
    evidence = capabilityEvidence(false, true);
    evidence += QStringLiteral("Repair tool dpkg: unavailable|dpkg is not installed in the target\n");
    cacheRepairEvidence(window, evidence);
    QVERIFY2(!window.repairToolAvailable(QStringLiteral("dpkg"), &reason),
             "a legacy English reason must fail closed");
    QCOMPARE(reason, QStringLiteral("dpkg is not installed in the target"));
}

int main(int argc, char **argv)
{
    QTemporaryDir config;
    QTemporaryDir sessionLogs;
    if (!config.isValid() || !sessionLogs.isValid()) {
        return 2;
    }
    qputenv("XDG_CONFIG_HOME", config.path().toUtf8());
    qputenv("BOOT_BITCH_LOG_DIR", sessionLogs.path().toUtf8());
    qputenv("QT_QPA_PLATFORM", "offscreen");
    QApplication application(argc, argv);
    MainWindowUiTest test;
    return QTest::qExec(&test, argc, argv);
}
