# ShellCheck triage — pinned and fixed findings (D-C3, the debt-cleanup wave P1)

This file is the tracked record of the ShellCheck triage for the helper
scripts (the debt item D-C3).  The standing gate is `shellcheck -S warning`
(what `Development/scripts/dev-check.sh` runs): **zero findings at warning or
error severity on every changed line, and zero findings at all in the helper
scripts** after this triage.

The triage rule (from `Development/docs/plan-carried-debt-cleanup.md` D-C3):
findings on changed lines stay blockers; info-level notes on unchanged lines
are fixed only when a safe one-line solution exists; everything else is fixed
when the fix is safe and worth its cost, otherwise PINNED here with its
per-finding rationale.  Nothing below the gate severity (`-S warning`) fails
the gate — the info-level entries are documented here so the triage is
complete and auditable, not because they block.

Status key: **FIXED** (the finding is gone; the fix shape is named) /
**PINNED** (deliberately carried; the rationale names why a fix is unsafe or
not worth its cost).

## 1. `scripts/boot-bitch-helper.sh` (the modern helper)

### 1.1 FIXED — the warning-level findings (the gate class)

| Finding | Sites | Fix |
| --- | --- | --- |
| SC2155 (declare/assign separately) | numlock dropin (13957), numlock payload pair (14392/14393), grub-reorder state read/write + reapply (61017/61027/61230) | Split `local x="$(cmd)"` into `local x=""` + `x="$(cmd || true)"`. The `|| true` INSIDE the substitution preserves the exact `local`-declaration masking semantics under `set -e` (a failing derivation yields the empty string, exactly like the masked original). |
| SC2115 (`rm -rf "/$rel"`) | safe_rm_tree_target (312) | `"/${rel:?}"` — `rel` is proven non-empty and relative by the guard above, so `:?` is a pure belt-and-braces (never fires, never changes the value). |
| SC2209 (`x=set` reads as a command) | gdm dconf probe (42277) | Quote the RHS: `gdm_dconf='set'` (byte-identical value). |
| SC2034 (assigned-but-unused) | `edited` (numlock preset loop), `payload_placed` (numlock payload), `log_kver` (dkms failure scan), `first_unit_base` (conflict side-name), `skip_start` (grub-reorder range read) | Dead locals removed; `skip_start` becomes `_skip_start` (shellcheck-clean throwaway read target). |
| SC2046 (unquoted `$(tr ',' ' ' <<<"$pkgs")`) | dkms update/remove simulations + argument lists (55238/55434/55474/55485) | The two `$(...)`-capture sites use `IFS=',' read -r -a pkg_args` + `"${pkg_args[@]}"` (a directive cannot sit inside a command substitution); the two argument-list sites carry the established in-script convention `# shellcheck disable=SC2086 # the comma-split is the intended expansion`. |
| SC2086 (the `for x in $(tr …)` loops) | dkms package loops (55211/55492) | `${pkgs//,/ }` — the substitution expansion, which shellcheck treats as an intentional split (same bytes, same split). |
| SC1003 (`'\'` single-quote dance) | shell filter backslash compare (47581) | `[[ "$byte" == \\ ]]` — the escaped pattern form; matches exactly one literal backslash (A/B-verified identical semantics). |
| SC2178/SC2128 (extlinux_conf_with_default) | awk config writer | Fixed for real by renaming the colliding locals (`src`/`out` → `awk_src`/`awk_out`) — a directive cannot be placed inside the multi-line awk string. |

### 1.2 PINNED — SC2178/SC2128, the cross-function local-name type collisions

Status: **PINNED with per-site disables.**  Every remaining site carries
`# shellcheck disable=SC2178,SC2128 # cross-function local-name type
collision (tools/shellcheck-pins.md)` directly above it.

Rationale: shellcheck's type tracking is GLOBAL across function boundaries,
so a generic local name that is `local -a <name>=()` in one function and a
plain string (`local <name>=""` / `<name>="$(cmd)"`) in another gets flagged
at the string sites.  Every flagged site declares the variable
FUNCTION-LOCAL, so there is no runtime interference: the array and the
string never alias (verified per site — each function declares its own
local; dynamic scoping only shadows during a nested call and restores on
return).  The colliding names are `names`, `found`, `failures`, `pkgs`,
`pkg`, `class`, `bound`, `lines`, `out`, `img`, `stray`, `part`.  Renaming
every one of the ~30 string sites to unique names is pure churn with zero
correctness gain, and the per-site disables keep the gate meaningful
everywhere else: a NEW array/string conflict on any other line still fires.

Sites (the disabled lines): 15779, 15797, 15799, 20627, 20630, 20634,
20640, 20642, 23359, 23365, 23369, 24130/24138 (fixed by rename, §1.1),
30386, 30392, 30394, 43561, 43583, 44099, 44121, 54179, 54183, 54192,
54280, 54287, 54293.

### 1.3 PINNED — the info-level notes (below the gate severity)

These are all on unchanged lines and none of them fails the gate; each is
pinned with its reason rather than churned.

| Finding | Sites | Rationale |
| --- | --- | --- |
| SC2016 (single-quoted `$`) — the literal grep/format pins | 671, 7063, 15331, 16206, 18285, 21879, 24609, 28633, 31194, 34044, 34167, 34181, 59470, 62654, 62666 | The single quotes ARE the semantics: dpkg `-f='${db:Status-…}'` format strings (the `$` must reach dpkg-query literally), awk/sed programs, `sh -c 'zcat -- "$1" …'` literals and the shell-expansion marker `'${SHELL'`.  "Fixing" them to double quotes would expand the `$` and break the command. |
| SC2295 (expansion inside `${..}` used as pattern) | 16480, 16481, 16664, 18258, 20025, 20198, 20299, 30480, 30743 | Intentional pattern-position expansions (the trim idiom `value="${value#"${value%%[![:space:]]*}"}"`): the inner expansion IS the glob pattern the outer `${#/%%}` applies — quoting a pattern is meaningless there and the sites are correct as-is. |
| SC2094 (read+write same file in a pipeline) | 16408, 19794, 19799, 22952, 23458 | False positives: the backup fingerprints run `(cd "$backup" && find . -type f ! -name SHA256SUMS -exec sha256sum {} + > SHA256SUMS)` — the `! -name SHA256SUMS` exclusion proves the file is never read while written; the autologin loop reads `$conf` and writes a DIFFERENT `$tmp` file. |
| SC2015 (`A && B \|\| C`) | 702, 3186, 3319, 3395, 16600, 43408, 50224, 50257, 50340, 51196, 52215 | Idiomatic short-circuits where B is a simple non-failing builtin/assignment (or the `\|\|` arm is the intended non-zero guard).  Converting to if/else adds churn for zero correctness gain; each site's B was reviewed as non-failing. |
| SC2086 (unquoted `$display_locale`) | 7491, 7523, 8780, 8796, 8933, 61671, 61681, 61765 | `display_locale` is the two-word env-prefix pair (`LC_ALL=<x> LANG=<y>`); the unquoted expansion IS the intended word split into the two env assignments.  Same convention as the existing in-script comma-split disables. |
| SC2012 (`ls` instead of `find`) | 21153, 27968, 27972, 27979 | Cosmetic portability notes on system directories whose entries are machine-generated (no non-alphanumeric names possible); `find` here would be churn without behavior change. |

## 2. `legacy/boot-bitch-helper.sh` (the generated port)

The legacy helper is generated by `legacy/port.sh` from the modern helper +
`legacy/compat.sh` + `legacy/overlay.sh` — it is never hand-edited.  After
this triage it reports **zero findings at `-S warning`** (verified), and its
info-level notes are the ported copies of the §1.3 set (72 notes, the same
classes — pinned by the same rationales).

### 2.1 FIXED — the port-artifact findings

| Finding | Sites | Fix |
| --- | --- | --- |
| SC1087 (unbraced `$BASH_REMATCH[n]`) | the `,,`/`^^`/`^` case-conversion rewrite outputs | `legacy/port.sh` now emits `$(legacy_lc "${NAME[i]}")` (braces preserved) — the old rewrite dropped the braces and produced the error-level unbraced expansion. |
| SC2178/SC2128 (composition collisions) | ported-modern strings vs legacy-side arrays (`cmd` in compat.sh/overlay.sh; `missing`, `files` arrays in the ported-modern sections) | Root-fixed by renaming the LEGACY-side locals (`cmd` → `cmd_parts` in both watchdog shims, `missing` → `missing_decls` in the grub guard/relax functions, `files` → `file_count` in `legacy_run_copy_item`) — the collision only existed in the generated composition, so the renames live in the legacy SOURCES and survive regeneration. |

The port contract (`legacy/tests/test-port-contract.sh`) was re-baselined for
the D-C4(a) unlock-probe arrays: `array [@] expansions (all forms)` 1229 →
1234 (the `host_roots` exclusion loop + the `root_candidates`
collection/decision loops in `legacy/overlay.sh`).  No other audited count
changed (verified by `legacy/port.sh --check`).

## 3. `Development/scripts/local-refresh.sh`

| Finding | Site | Status |
| --- | --- | --- |
| SC1003 (the `'\''`-dance in `META_RE`) | the shell-metacharacter gate (line ~380) | **FIXED** — the class is written in the double-quoted escaped form (`"[\\\\'\"\`;&|()<>*\$ ]"`), byte-identical to the original regex (A/B-verified: the same values refuse/accept). |

The file reports zero findings at every severity (verified).

## 3b. `scripts/test-chroot-shell-contract.sh`

| Finding | Site | Status |
| --- | --- | --- |
| SC2115 (`rm -rf "$TARGET_ROOT/home"`) | the absent-mountpoint browse fixture (2101) | **FIXED** — `rm -rf "${TARGET_ROOT:?}/home"` (the fixture root is always set; `:?` is the same belt as the helper fix at §1.1). |

The full gate surface (every `scripts/*.sh` and `Development/scripts/**/*.sh`
file) now reports zero findings at `-S warning` — verified file-by-file.

## 4. `legacy/overlay.sh` and `legacy/port.sh` (info-level only)

| Finding | Sites | Rationale |
| --- | --- | --- |
| SC2016 (overlay.sh) | the usage/header block (163–223) | The single-quoted usage text documents literal `$`-forms — the quotes are the text. |
| SC2016 (port.sh) | every `apply_sed` program line, including the D-C3-edited case-conversion lines (296–298) | The sed programs are single-quoted BY CONTRACT — `${\1[\2]}` and friends must reach sed literally; double-quoting them would rewrite what sed receives (the same pinned class as §1.3's literal grep pins).  The D-C3 edit changed these lines' TEXT but not their class: the finding remains info-level, below the gate, and pinned here. |


### `scripts/test-chroot-shell-contract.sh` (the CI full-set run, 2026-12-10)

| Finding | Sites | Triage |
| --- | --- | --- |
| SC2140 (`"A"B"C"`) | the D10 home-store fixture paths (5 sites) | FIXED — the mixed-quoting forms rewritten to the relative-suffix-variable form `"$d10_root/$d10_home_store_rel"` (the same value, shellcheck-clean). |
| SC2294 (`eval "$@"`) | the d10_run/d10_cancel_run dispatch helpers (2 sites) | PINNED with the inline disable + the rationale: the fixture callers construct env-prefixed compound command strings (`'D10_HOME_FSTAB=@home; …; enable_home_snapshot_config'`) — arrays cannot carry that shell syntax, so the eval is the deliberate dispatch mechanism. |
