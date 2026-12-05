#!/usr/bin/env bash
set -euo pipefail

# Inspect, extract and validate a built .deb without installing it.
#
# Usage: test-deb.sh [path/to/package.deb]

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# package-deb.sh builds into build-release by default; search there so a bare
# `test-deb.sh` after `package-deb.sh` finds the artifact.
BUILD_DIR="${BUILD_DIR:-$ROOT_DIR/build-release}"
DEB="${1:-}"

need()
{
    command -v "$1" >/dev/null 2>&1 || {
        echo "Missing required test command: $1" >&2
        exit 1
    }
}

for cmd in dpkg-deb find mktemp; do
    need "$cmd"
done

if [[ -z "$DEB" ]]
then
    if [[ -d "$BUILD_DIR" ]]
    then
        # D-C33: prefer the MODERN artifact by name.  A bare run after a
        # checkpoint must validate the modern package, never the mirrored
        # legacy deb — `boot-bitch-legacy_…` sorts AFTER `boot-bitch_…`
        # under locale collation, so the old `sort | tail -1` picked the
        # legacy package and failed the modern-Depends checks below.
        # The explicit-argument form still validates whatever deb is named.
        DEB="$(find "$BUILD_DIR" -maxdepth 1 -type f -name 'boot-bitch_[0-9]*_*.deb' -print \
            | LC_ALL=C sort | tail -1)"
    fi
fi

[[ -n "$DEB" && -f "$DEB" ]] || {
    echo "No Debian package found. Run ./scripts/package-deb.sh first." >&2
    exit 1
}

DEB="$(realpath "$DEB")"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/boot-bitch-deb-test.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

echo "========================================"
echo " BOOT BITCH DEB VALIDATION"
echo "========================================"
echo "Package: $DEB"
echo

echo "=== PACKAGE METADATA ==="
dpkg-deb --info "$DEB"
echo

# Qt loads the bundled SVG icon atlas through the SVG image-format plugin, so
# the control file must declare the plugin package. Debian moved the plugin
# out of libqt6svg6 into qt6-svg-plugins in qt6-svg 6.7.2-5; older releases
# (bookworm, Ubuntu 24.04) still ship it inside libqt6svg6, hence the
# versioned alternative.
echo "=== QT SVG RUNTIME DEPENDENCY ==="
deb_depends="$(dpkg-deb -f "$DEB" Depends)"
grep -Fq 'qt6-svg-plugins' <<<"$deb_depends" || {
    echo "FAIL: control Depends does not declare the Qt SVG image-format plugin (qt6-svg-plugins)." >&2
    exit 1
}
grep -Fq 'libqt6svg6 (<< 6.7.2-5~)' <<<"$deb_depends" || {
    echo "FAIL: control Depends is missing the pre-split libqt6svg6 fallback (<< 6.7.2-5~)." >&2
    exit 1
}
echo "PASS: control Depends declares the Qt SVG image-format plugin with the pre-split fallback."
echo

echo "=== PACKAGE CONTENTS ==="
dpkg-deb --contents "$DEB"
echo

echo "=== EXTRACT WITHOUT INSTALLING ==="
dpkg-deb --extract "$DEB" "$TMP/root"

[[ -x "$TMP/root/usr/bin/boot-bitch" ]] || {
    echo "FAIL: /usr/bin/boot-bitch missing from extracted package." >&2
    exit 1
}

[[ -f "$TMP/root/usr/share/applications/org.bootbitch.BootBitch.desktop" ]] || {
    echo "FAIL: desktop entry missing from extracted package." >&2
    exit 1
}

[[ -f "$TMP/root/usr/share/metainfo/org.bootbitch.BootBitch.metainfo.xml" ]] || {
    echo "FAIL: AppStream metadata missing from extracted package." >&2
    exit 1
}

for icon_size in 16 22 24 32 48 64 128 256 512 1024; do
    icon="$TMP/root/usr/share/icons/hicolor/${icon_size}x${icon_size}/apps/org.bootbitch.BootBitch.png"
    [[ -f "$icon" ]] || {
        echo "FAIL: application icon missing from extracted package: $icon" >&2
        exit 1
    }
done

grep -q '^Icon=/usr/share/icons/hicolor/512x512/apps/org.bootbitch.BootBitch.png$' \
    "$TMP/root/usr/share/applications/org.bootbitch.BootBitch.desktop" || {
        echo "FAIL: desktop entry does not reference the installed icon path." >&2
        exit 1
    }

[[ -x "$TMP/root/usr/libexec/boot-bitch/boot-bitch-helper" ]] || {
    echo "FAIL: privileged repair helper missing from extracted package." >&2
    exit 1
}

[[ -x "$TMP/root/usr/libexec/boot-bitch/boot-bitch-efi-label.py" ]] || {
    echo "FAIL: EFI label updater missing from extracted package." >&2
    exit 1
}

[[ -x "$TMP/root/usr/libexec/boot-bitch/numlock-on" ]] || {
    echo "FAIL: Num Lock payload missing from extracted package." >&2
    exit 1
}


grep -q '<id>org.bootbitch.BootBitch</id>' \
    "$TMP/root/usr/share/metainfo/org.bootbitch.BootBitch.metainfo.xml" || {
        echo "FAIL: AppStream metadata has the wrong component ID." >&2
        exit 1
    }
grep -q '<launchable type="desktop-id">org.bootbitch.BootBitch.desktop</launchable>' \
    "$TMP/root/usr/share/metainfo/org.bootbitch.BootBitch.metainfo.xml" || {
        echo "FAIL: AppStream metadata does not link the desktop entry." >&2
        exit 1
    }
grep -q '<binary>boot-bitch</binary>' \
    "$TMP/root/usr/share/metainfo/org.bootbitch.BootBitch.metainfo.xml" || {
        echo "FAIL: AppStream metadata does not advertise the installed binary." >&2
        exit 1
    }

bash -n "$TMP/root/usr/libexec/boot-bitch/boot-bitch-helper"
python3 -m py_compile "$TMP/root/usr/libexec/boot-bitch/boot-bitch-efi-label.py"

echo "PASS: executable, desktop entry, application icons and privileged helper are present."

echo
echo "=== DYNAMIC LIBRARIES ==="
if command -v ldd >/dev/null 2>&1
then
    ldd "$TMP/root/usr/bin/boot-bitch" || true
else
    echo "SKIP: ldd not installed."
fi

echo
echo "=== DESKTOP ENTRY ==="
if command -v desktop-file-validate >/dev/null 2>&1
then
    desktop-file-validate "$TMP/root/usr/share/applications/org.bootbitch.BootBitch.desktop"
    echo "PASS: desktop entry validation completed."
else
    echo "SKIP: desktop-file-validate not installed (optional: desktop-file-utils)."
fi

echo
echo "=== APPSTREAM METADATA ==="
if command -v xmllint >/dev/null 2>&1
then
    xmllint --noout \
        "$TMP/root/usr/share/metainfo/org.bootbitch.BootBitch.metainfo.xml"
    echo "PASS: AppStream metadata is well-formed XML."
else
    echo "SKIP: xmllint not installed (optional XML QA tool)."
fi
if command -v appstreamcli >/dev/null 2>&1
then
    if appstreamcli validate \
        "$TMP/root/usr/share/metainfo/org.bootbitch.BootBitch.metainfo.xml"
    then
        echo "PASS: AppStream metadata validation completed."
    else
        echo "WARN: AppStream metadata has advisory validation findings; metadata is present and structurally checked."
    fi
else
    echo "SKIP: appstreamcli not installed (optional AppStream QA tool)."
fi

echo
echo "=== APT INSTALL SIMULATION ==="
if command -v apt-get >/dev/null 2>&1
then
    # -s / --simulate performs dependency resolution without installing anything.
    if apt-get -s -o Debug::NoLocking=1 install "$DEB"
    then
        echo "PASS: apt dependency/install simulation completed."
    else
        echo "WARN: apt simulation reported an issue. No installation occurred." >&2
    fi
else
    echo "SKIP: apt-get not available on this host."
fi

echo
echo "=== DPKG DRY RUN ==="
if command -v dpkg >/dev/null 2>&1
then
    if dpkg --log=/dev/null --dry-run --install "$DEB"
    then
        echo "PASS: dpkg dry-run completed."
    else
        echo "WARN: dpkg dry-run reported an issue. No installation occurred." >&2
    fi
else
    echo "SKIP: dpkg not available on this host."
fi

echo
echo "=== LINTIAN ==="
if command -v lintian >/dev/null 2>&1
then
    lintian "$DEB" || true
else
    echo "SKIP: lintian not installed (optional packaging QA tool)."
fi

echo
echo "========================================"
echo " VALIDATION COMPLETE - NOTHING INSTALLED"
echo "========================================"
