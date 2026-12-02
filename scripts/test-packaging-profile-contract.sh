#!/usr/bin/env bash
set -euo pipefail

# Contract test: packaging scripts, dependency lists, desktop/AppStream metadata
# and install paths stay consistent across the supported profiles.

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"

for script in setup-dev-deps.sh check-dev-env.sh build.sh package-deb.sh package-rpm.sh test-rpm.sh package-arch.sh package-tarball.sh install.sh; do
    [[ -x "$ROOT_DIR/scripts/$script" ]] || {
        echo "FAIL: packaging script is not executable: $script" >&2
        exit 1
    }
    bash -n "$ROOT_DIR/scripts/$script"
done

grep -q "pacman -Syu --needed" "$ROOT_DIR/scripts/setup-dev-deps.sh"
grep -q "apt-get install --no-install-recommends" "$ROOT_DIR/scripts/setup-dev-deps.sh"
grep -q 'zypper --non-interactive install' "$ROOT_DIR/scripts/setup-dev-deps.sh"
grep -q 'dnf install -y' "$ROOT_DIR/scripts/setup-dev-deps.sh"

# Every setup profile installs the hard filesystem check tools and collects the
# optional ones that the distribution actually ships.
grep -q 'e2fsprogs dosfstools' "$ROOT_DIR/scripts/setup-dev-deps.sh"
grep -q 'btrfs-progs xfsprogs' "$ROOT_DIR/scripts/setup-dev-deps.sh"
grep -q 'btrfsprogs xfsprogs' "$ROOT_DIR/scripts/setup-dev-deps.sh"
grep -q 'exfatprogs ntfs-3g ntfsprogs f2fs-tools jfsutils reiserfsprogs zfsutils-linux' \
    "$ROOT_DIR/scripts/setup-dev-deps.sh"

# Debian control metadata: hard Depends and optional Recommends.
grep -q 'e2fsprogs, dosfstools, btrfs-progs, xfsprogs' "$ROOT_DIR/CMakeLists.txt"
grep -q 'CPACK_DEBIAN_PACKAGE_RECOMMENDS "exfatprogs, ntfs-3g, f2fs-tools, jfsutils, reiserfsprogs, zfsutils-linux"' \
    "$ROOT_DIR/CMakeLists.txt"
grep -q 'CPACK_RPM_PACKAGE_REQUIRES' "$ROOT_DIR/CMakeLists.txt"
grep -q 'e2fsprogs, dosfstools, .*xfsprogs' "$ROOT_DIR/scripts/package-rpm.sh"

# RPM metadata: URL/summary/description, non-relocatable layout, a generated
# changelog, the post-install cache-refresh scriptlet and the /usr/libexec
# ownership exception used by RPM distributions.
grep -q 'CPACK_PACKAGE_HOMEPAGE_URL' "$ROOT_DIR/CMakeLists.txt"
grep -q 'github.com/CaptainMorgan12/Boot_Bitch' "$ROOT_DIR/CMakeLists.txt"
grep -q 'CPACK_RPM_PACKAGE_SUMMARY.*PROJECT_DESCRIPTION' "$ROOT_DIR/CMakeLists.txt"
grep -q 'CPACK_RPM_PACKAGE_DESCRIPTION' "$ROOT_DIR/CMakeLists.txt"
grep -q 'CPACK_PACKAGE_RELOCATABLE FALSE' "$ROOT_DIR/CMakeLists.txt"
grep -q 'CPACK_RPM_PACKAGE_RELOCATABLE FALSE' "$ROOT_DIR/CMakeLists.txt"
grep -q 'CPACK_RPM_CHANGELOG_FILE' "$ROOT_DIR/CMakeLists.txt"
grep -q 'rpm-changelog' "$ROOT_DIR/CMakeLists.txt"
grep -q 'CPACK_RPM_POST_INSTALL_SCRIPT_FILE.*scripts/rpm-postinst.sh' "$ROOT_DIR/CMakeLists.txt"
grep -q 'CPACK_RPM_EXCLUDE_FROM_AUTO_FILELIST_ADDITION "/usr/libexec"' "$ROOT_DIR/CMakeLists.txt"
grep -q 'RPM-DEFAULT' "$ROOT_DIR/CMakeLists.txt"

# The RPM wrapper keeps the family-specific dependency names (btrfs-progs vs
# btrfsprogs, Qt SVG runtime) and always passes the complete requirement list
# to CPack.
grep -q 'btrfsprogs' "$ROOT_DIR/scripts/package-rpm.sh"
grep -q 'qt6-qtsvg' "$ROOT_DIR/scripts/package-rpm.sh"
grep -q 'libQt6Svg6' "$ROOT_DIR/scripts/package-rpm.sh"
grep -q 'CPACK_RPM_PACKAGE_REQUIRES=' "$ROOT_DIR/scripts/package-rpm.sh"

# The bundled icon atlas is SVG, so every package profile must carry Qt's SVG
# image-format plugin at runtime. Debian moved the plugin out of libqt6svg6
# into qt6-svg-plugins in qt6-svg 6.7.2-5, hence the versioned alternative
# that keeps bookworm/Ubuntu 24.04 installable; the fast icon-atlas contract
# audits the same declarations and the per-artifact validators assert them in
# the built metadata.
grep -q 'qt6-svg-plugins | libqt6svg6 (<< 6.7.2-5~)' "$ROOT_DIR/CMakeLists.txt"
grep -q "'qt6-base' 'qt6-svg'" "$ROOT_DIR/scripts/package-arch.sh"
grep -q 'qt6-qtsvg' "$ROOT_DIR/scripts/package-alpine.sh"
"$ROOT_DIR/scripts/check-icon-atlas.sh" >/dev/null

# AppStream metadata and the desktop entry must stay in sync with the packaged
# application: software centers need remote screenshots, the current release
# version and the package association to list the installed .deb.
project_version="$(sed -n 's/^[[:space:]]*VERSION[[:space:]]\{1,\}\([0-9][0-9.]*\)[[:space:]]*$/\1/p' \
    "$ROOT_DIR/CMakeLists.txt" | head -n1)"
[[ -n "$project_version" ]] || {
    echo 'FAIL: could not read the project version from CMakeLists.txt' >&2
    exit 1
}
grep -q "<release version=\"$project_version\" date=\"" \
    "$ROOT_DIR/data/org.bootbitch.BootBitch.metainfo.xml"
metainfo="$ROOT_DIR/data/org.bootbitch.BootBitch.metainfo.xml"
grep -q '<screenshots>' "$metainfo"
grep -q '<image type="source">https://raw.githubusercontent.com/CaptainMorgan12/Boot_Bitch/main/docs/screenshots/' \
    "$metainfo"

# The public tree ships exactly the documented nine screenshots, the AppStream
# metadata lists every one of them (and nothing that is missing) and the README
# gallery references the same files. A screenshot refresh must update all three.
# Round 69 (2026-10-26): the user replaced the previous eight named captures
# with nine new captures (1.png..9.png); round 70 mapped the captions in the
# user's order (1 Systems, 2 Diagnostics, 3 EFI boot entries, 4 Repair,
# 5 Snapshots, 6 Host Shell, 7 File Copy, 8 Logs, 9 Settings).
documented_screenshots=(
    1.png
    2.png
    3.png
    4.png
    5.png
    6.png
    7.png
    8.png
    9.png
)
mapfile -t public_screenshots < <(
    find "$ROOT_DIR/docs/screenshots" -maxdepth 1 -type f -name '*.png' -printf '%f\n' | LC_ALL=C sort
)
[[ "${#public_screenshots[@]}" -eq "${#documented_screenshots[@]}" ]] || {
    echo "FAIL: expected exactly ${#documented_screenshots[@]} screenshots in docs/screenshots/, found ${#public_screenshots[@]}." >&2
    exit 1
}
for shot in "${public_screenshots[@]}"; do
    [[ " ${documented_screenshots[*]} " == *" $shot "* ]] || {
        echo "FAIL: docs/screenshots/$shot is not part of the documented set." >&2
        exit 1
    }
done
[[ "$(grep -cE '<screenshot(>|[[:space:]])' "$metainfo")" -eq "${#documented_screenshots[@]}" ]] || {
    echo "FAIL: AppStream metadata must list exactly ${#documented_screenshots[@]} screenshots." >&2
    exit 1
}
for shot in "${documented_screenshots[@]}"; do
    [[ -f "$ROOT_DIR/docs/screenshots/$shot" ]] || {
        echo "FAIL: documented screenshot docs/screenshots/$shot is missing." >&2
        exit 1
    }
    grep -qF "docs/screenshots/$shot" "$metainfo" || {
        echo "FAIL: AppStream metadata does not list docs/screenshots/$shot." >&2
        exit 1
    }
    grep -qF "docs/screenshots/$shot" "$ROOT_DIR/README.md" || {
        echo "FAIL: README.md gallery does not reference docs/screenshots/$shot." >&2
        exit 1
    }
done
while IFS= read -r url; do
    [[ -n "$url" ]] || continue
    referenced="${url##*/}"
    [[ " ${documented_screenshots[*]} " == *" $referenced "* ]] || {
        echo "FAIL: AppStream metadata references docs/screenshots/$referenced, which is not shipped." >&2
        exit 1
    }
done < <(sed -n 's#.*<image type="source">\([^<]*\)</image>.*#\1#p' "$metainfo")

grep -q '<pkgname>boot-bitch</pkgname>' "$metainfo"
grep -q '<launchable type="desktop-id">org.bootbitch.BootBitch.desktop</launchable>' \
    "$ROOT_DIR/data/org.bootbitch.BootBitch.metainfo.xml"
grep -q '^Icon=org.bootbitch.BootBitch$' "$ROOT_DIR/data/org.bootbitch.BootBitch.desktop"
grep -q '^StartupWMClass=BootBitch$' "$ROOT_DIR/data/org.bootbitch.BootBitch.desktop"

# Packaged desktop entries must hand software centers an installed local icon.
# Discover 6.7.x on KIconThemes 6.28 cannot resolve stock theme icons, so the
# package rewrites the staged desktop entry and refreshes the GTK icon cache.
grep -q 'CPACK_PRE_BUILD_SCRIPTS.*cpack-rewrite-desktop-icon.cmake' "$ROOT_DIR/CMakeLists.txt"
grep -q 'CPACK_DEBIAN_PACKAGE_CONTROL_EXTRA.*scripts/postinst' "$ROOT_DIR/CMakeLists.txt"
grep -q 'gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor' "$ROOT_DIR/scripts/postinst"

# The RPM post-install scriptlet is executed by /bin/sh, so it must stay
# POSIX and refresh both the icon cache and the desktop database.
[[ -x "$ROOT_DIR/scripts/rpm-postinst.sh" ]] || {
    echo 'FAIL: RPM post-install scriptlet is not executable.' >&2
    exit 1
}
sh -n "$ROOT_DIR/scripts/rpm-postinst.sh"
grep -q '^#!/bin/sh$' "$ROOT_DIR/scripts/rpm-postinst.sh"
grep -q 'gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor' "$ROOT_DIR/scripts/rpm-postinst.sh"
grep -q 'update-desktop-database -q /usr/share/applications' "$ROOT_DIR/scripts/rpm-postinst.sh"
if grep -q '\[\[' "$ROOT_DIR/scripts/rpm-postinst.sh"; then
    echo 'FAIL: RPM post-install scriptlet contains a bash-only [[ test.' >&2
    exit 1
fi

rewrite_dir="$(mktemp -d)"
trap 'rm -rf "$rewrite_dir"' EXIT
mkdir -p "$rewrite_dir/usr/share/applications"
cp "$ROOT_DIR/data/org.bootbitch.BootBitch.desktop" \
    "$rewrite_dir/usr/share/applications/org.bootbitch.BootBitch.desktop"
cmake -DCPACK_TEMPORARY_DIRECTORY="$rewrite_dir" -DCPACK_PACKAGING_INSTALL_PREFIX=/usr \
    -P "$ROOT_DIR/scripts/cpack-rewrite-desktop-icon.cmake" >/dev/null
grep -q '^Icon=/usr/share/icons/hicolor/512x512/apps/org.bootbitch.BootBitch.png$' \
    "$rewrite_dir/usr/share/applications/org.bootbitch.BootBitch.desktop" || {
    echo 'FAIL: CPack desktop icon rewrite did not produce the installed icon path.' >&2
    exit 1
}

# Arch PKGBUILD metadata: hard depends and optdepends naming each filesystem.
grep -q "'e2fsprogs' 'dosfstools' 'btrfs-progs' 'xfsprogs'" "$ROOT_DIR/scripts/package-arch.sh"
grep -q 'optdepends=' "$ROOT_DIR/scripts/package-arch.sh"
grep -q 'exfatprogs: exFAT file system check and repair' "$ROOT_DIR/scripts/package-arch.sh"
grep -q 'ntfs-3g: NTFS mount and read-write support' "$ROOT_DIR/scripts/package-arch.sh"
grep -q 'ntfsprogs: NTFS file system check and dirty-state repair' "$ROOT_DIR/scripts/package-arch.sh"
grep -q 'f2fs-tools: F2FS file system repair' "$ROOT_DIR/scripts/package-arch.sh"
grep -q 'jfsutils: JFS file system check and repair' "$ROOT_DIR/scripts/package-arch.sh"
grep -q 'reiserfsprogs: ReiserFS file system check and repair' "$ROOT_DIR/scripts/package-arch.sh"
grep -q 'zfsutils-linux: ZFS pool status and scrub' "$ROOT_DIR/scripts/package-arch.sh"

# Alpine APKBUILD metadata: the elogind Polkit build is required because the
# plain polkit package pulls the ConsoleKit libraries and cannot register a
# session authentication agent (pkexec then falls back to a textual agent and
# fails without a controlling terminal). The helper also uses GNU coreutils and
# findutils at runtime, and a session Polkit agent is documented as an optional
# dependency because pkexec cannot show an authorization prompt without one.
grep -q "depends='qt6-qtbase qt6-qtsvg polkit-elogind coreutils findutils" \
    "$ROOT_DIR/scripts/package-alpine.sh"
grep -q 'xfce-polkit: .*authentication agent.*pkexec' "$ROOT_DIR/scripts/package-alpine.sh"
grep -q 'polkit-gnome' "$ROOT_DIR/scripts/package-alpine.sh"
grep -q 'host_is_debian' "$ROOT_DIR/scripts/build.sh"
grep -q 'Debian-family packaging hosts' "$ROOT_DIR/scripts/package-deb.sh"
grep -q 'cpack -G RPM' "$ROOT_DIR/scripts/package-rpm.sh"
grep -q 'test-rpm.sh' "$ROOT_DIR/scripts/package-rpm.sh"

# The RPM validation script inspects, extracts and lints the artifact without
# installing it.
grep -q 'rpm -qpi' "$ROOT_DIR/scripts/test-rpm.sh"
grep -q 'rpm -qpl' "$ROOT_DIR/scripts/test-rpm.sh"
grep -q 'rpm -qpR' "$ROOT_DIR/scripts/test-rpm.sh"
grep -q 'rpm2cpio' "$ROOT_DIR/scripts/test-rpm.sh"
grep -q 'rpmkeys -K' "$ROOT_DIR/scripts/test-rpm.sh"
grep -q 'rpmlint' "$ROOT_DIR/scripts/test-rpm.sh"
grep -q 'python3 -m py_compile' "$ROOT_DIR/scripts/test-rpm.sh"
grep -q 'sudo apt install rpm rpmlint' "$ROOT_DIR/scripts/test-rpm.sh"
grep -q 'makepkg' "$ROOT_DIR/scripts/package-arch.sh"
grep -q 'options=(!debug)' "$ROOT_DIR/scripts/package-arch.sh"
# The generated PKGBUILD references an install script that refreshes the
# hicolor icon cache and the desktop database on install and upgrade so
# launchers resolve the packaged icon. makepkg only embeds the hooks when the
# PKGBUILD declares install=.
grep -q '^install=boot-bitch.install$' "$ROOT_DIR/scripts/package-arch.sh"
grep -q '^post_install()' "$ROOT_DIR/scripts/package-arch.sh"
grep -q '^post_upgrade()' "$ROOT_DIR/scripts/package-arch.sh"
grep -q 'gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor' "$ROOT_DIR/scripts/package-arch.sh"
grep -q 'update-desktop-database -q /usr/share/applications' "$ROOT_DIR/scripts/package-arch.sh"
# The sanitizer repacks the payload and regenerates .MTREE with root ownership;
# otherwise pacman -Qkk reports UID/GID mismatches for every installed file.
grep -q -- '--uid 0 --gid 0' "$ROOT_DIR/scripts/package-arch.sh"
grep -q 'MTREE does not record root ownership' "$ROOT_DIR/scripts/package-arch.sh"
grep -q -- '--source' "$ROOT_DIR/scripts/install.sh"
grep -q 'pacman -U' "$ROOT_DIR/scripts/install.sh"
grep -q 'zypper --non-interactive install' "$ROOT_DIR/scripts/install.sh"
grep -q 'boot-bitch-source-install-manifest.txt' "$ROOT_DIR/scripts/install.sh"
grep -q 'INSTALL_MANIFEST' "$ROOT_DIR/scripts/uninstall.sh"

# Exercise install.sh's no-package path without building or invoking a package
# manager. This checks that an Arch/SUSE host receives the native-package and
# source-install guidance instead of an unconditional apt-get failure.
# D-C1 (2026-12-01): the fixture points install.sh at a THROWAWAY capture
# directory through the BOOT_BITCH_PACKAGE_SEARCH_DIRS override, so a
# populated Development/release-* capture can never satisfy find_one and the
# guidance is asserted in every environment.
search_override_dir="$(mktemp -d)"
trap 'rm -rf "$rewrite_dir" "$search_override_dir"' EXIT
output="$(env BOOT_BITCH_PACKAGE_FAMILY=arch BOOT_BITCH_PACKAGE_SEARCH_DIRS="$search_override_dir" \
    PATH=/usr/bin:/bin "$ROOT_DIR/scripts/install.sh" </dev/null 2>&1 || true)"
grep -q 'package-arch.sh' <<<"$output"
grep -q -- '--source' <<<"$output"

# The override must be live, not decorative: with a package sitting in the
# pointed-at capture directory, install.sh takes the native-package path and
# suppresses the guidance (the behavioral A/B for the search-dir override).
: > "$search_override_dir/boot-bitch-9.9.9-x86_64.pkg.tar.zst"
override_hit="$(env BOOT_BITCH_PACKAGE_FAMILY=arch BOOT_BITCH_PACKAGE_SEARCH_DIRS="$search_override_dir" \
    PATH=/usr/bin:/bin "$ROOT_DIR/scripts/install.sh" </dev/null 2>&1 || true)"
grep -q 'Boot Bitch package for arch host' <<<"$override_hit"
grep -qF 'boot-bitch-9.9.9-x86_64.pkg.tar.zst' <<<"$override_hit"
if grep -q 'package-arch.sh' <<<"$override_hit"; then
    echo 'FAIL: the package-search override did not take the native-package path.' >&2
    exit 1
fi
rm -f -- "$search_override_dir/boot-bitch-9.9.9-x86_64.pkg.tar.zst"

# Negative control: with the override removed, find_one's default roots still
# include the Development captures, so an artifact there takes the package
# path and suppresses the guidance (the pre-D-C1 trap).  The fixture plants
# its own artifact under Development/release-* so the control holds on a
# clean clone too; the real release captures coexist with it.
trap_capture="$ROOT_DIR/Development/release-9.9.9-packaging-contract-trap.$$"
mkdir -p "$trap_capture"
: > "$trap_capture/boot-bitch-9.9.9-x86_64.pkg.tar.zst"
trap 'rm -rf "$rewrite_dir" "$search_override_dir" "$trap_capture"' EXIT
trap_output="$(env BOOT_BITCH_PACKAGE_FAMILY=arch PATH=/usr/bin:/bin \
    "$ROOT_DIR/scripts/install.sh" </dev/null 2>&1 || true)"
grep -q 'Boot Bitch package for arch host' <<<"$trap_output"
if grep -q 'package-arch.sh' <<<"$trap_output"; then
    echo 'FAIL: the no-override negative control still printed the source-install guidance.' >&2
    exit 1
fi
rm -rf -- "$trap_capture"

# D-C22 (2026-12-02): an aborted/EOF confirmation is a graceful cancel — the
# typed-INSTALL prompt must exit 0 with "Installation cancelled." on BOTH an
# EOF stdin (the failed read tripped `set -e` in the pre-fix shape: rc 1 and
# no message) and an explicit decline.  The fixture drives the package path
# (the planted package) so the prompt is actually reached, and never types
# INSTALL, so no package-manager invocation can occur.
: > "$search_override_dir/boot-bitch-9.9.9-x86_64.pkg.tar.zst"
if eof_cancel="$(env BOOT_BITCH_PACKAGE_FAMILY=arch BOOT_BITCH_PACKAGE_SEARCH_DIRS="$search_override_dir" \
    PATH=/usr/bin:/bin "$ROOT_DIR/scripts/install.sh" </dev/null 2>&1)"; then
    eof_rc=0
else
    eof_rc=$?
fi
if (( eof_rc != 0 )); then
    echo "FAIL: install.sh exited $eof_rc on an EOF confirmation instead of the graceful cancel (rc 0)." >&2
    exit 1
fi
grep -q 'Installation cancelled.' <<<"$eof_cancel" \
    || { echo "FAIL: the EOF confirmation path did not print 'Installation cancelled.'" >&2; exit 1; }
if decline_cancel="$(printf 'NO\n' | env BOOT_BITCH_PACKAGE_FAMILY=arch BOOT_BITCH_PACKAGE_SEARCH_DIRS="$search_override_dir" \
    PATH=/usr/bin:/bin "$ROOT_DIR/scripts/install.sh" 2>&1)"; then
    decline_rc=0
else
    decline_rc=$?
fi
if (( decline_rc != 0 )); then
    echo "FAIL: install.sh exited $decline_rc on an explicit decline instead of the graceful cancel (rc 0)." >&2
    exit 1
fi
grep -q 'Installation cancelled.' <<<"$decline_cancel" \
    || { echo "FAIL: the explicit-decline path did not print 'Installation cancelled.'" >&2; exit 1; }
rm -f -- "$search_override_dir/boot-bitch-9.9.9-x86_64.pkg.tar.zst"

# install.sh reports missing filesystem check tools (and the filesystems they
# cover) as a non-fatal warning. Stub availability so the outcome does not
# depend on the tools installed on the test host.
grep -q '^report_filesystem_check_tools()' "$ROOT_DIR/scripts/install.sh"
grep -q '^report_filesystem_check_tools$' "$ROOT_DIR/scripts/install.sh"
preflight_source="$(sed -n '/^report_filesystem_check_tools()/,/^}/p' "$ROOT_DIR/scripts/install.sh")"
[[ -n "$preflight_source" ]] || {
    echo 'FAIL: install.sh filesystem check tool preflight is missing' >&2
    exit 1
}
missing_output="$(
    filesystem_check_tool_available() { return 1; }
    eval "$preflight_source"
    report_filesystem_check_tools
)"
grep -q 'WARNING: Missing file system check tools:.*e2fsck' <<<"$missing_output"
grep -q 'WARNING: File systems that cannot be checked without them:.*ext2/ext3/ext4' <<<"$missing_output"
grep -q 'WARNING: Missing file system check tools:.*zpool' <<<"$missing_output"
grep -q 'WARNING: File systems that cannot be checked without them:.*zfs' <<<"$missing_output"
present_output="$(
    filesystem_check_tool_available() { return 0; }
    eval "$preflight_source"
    report_filesystem_check_tools
)"
[[ -z "$present_output" ]] || {
    echo 'FAIL: install.sh warned although every filesystem check tool is available' >&2
    exit 1
}

echo "PASS: package-manager-aware build, native-package and source-install contracts are wired."
