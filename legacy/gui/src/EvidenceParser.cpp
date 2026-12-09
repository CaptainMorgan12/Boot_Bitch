// EvidenceParser implementation. C++98, no Qt. See EvidenceParser.h.

#include "EvidenceParser.h"

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <iterator>
#include <set>
#include <sstream>

namespace legacy {

namespace {

std::string trim(const std::string &text)
{
    std::string::size_type begin = text.find_first_not_of(" \t\r\n");
    if (begin == std::string::npos) {
        return std::string();
    }
    std::string::size_type end = text.find_last_not_of(" \t\r\n");
    return text.substr(begin, end - begin + 1);
}

std::vector<std::string> splitLines(const std::string &text)
{
    std::vector<std::string> lines;
    std::string current;
    for (std::string::size_type i = 0; i < text.size(); ++i) {
        if (text[i] == '\n') {
            lines.push_back(current);
            current.clear();
        } else if (text[i] != '\r') {
            current += text[i];
        }
    }
    if (!current.empty()) {
        lines.push_back(current);
    }
    return lines;
}

// True for the key alphabet of the evidence contract ([A-Za-z0-9._-]).
bool validKey(const std::string &key)
{
    if (key.empty()) {
        return false;
    }
    for (std::string::size_type i = 0; i < key.size(); ++i) {
        const char c = key[i];
        if (!((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')
              || (c >= '0' && c <= '9') || c == '.' || c == '_' || c == '-')) {
            return false;
        }
    }
    return true;
}

// Round 102 (slice 2): the change-status key alphabet extends the generic
// contract alphabet with ':' for the interactive sub-action keys
// (`input-devices:load-module`, `gpu:purge-wrong-driver`, `kernels:<step>`)
// — the modern parseRepairChangeStatuses shape
// (`[A-Za-z0-9._:-]+`, non-empty, with at least one non-colon character so a
// bare ":" never parses).
bool validChangeStatusKey(const std::string &key)
{
    if (key.empty()) {
        return false;
    }
    bool sawPlain = false;
    for (std::string::size_type i = 0; i < key.size(); ++i) {
        const char c = key[i];
        if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')
            || (c >= '0' && c <= '9') || c == '.' || c == '_' || c == '-') {
            sawPlain = true;
            continue;
        }
        if (c == ':') {
            continue;
        }
        return false;
    }
    return sawPlain;
}

bool startsWith(const std::string &text, const char *prefix)
{
    const std::size_t length = std::strlen(prefix);
    return text.size() >= length && text.compare(0, length, prefix) == 0;
}

bool parseEvidenceLine(const std::string &line, const char *prefix,
                       std::string *key, std::string *value)
{
    if (!startsWith(line, prefix)) {
        return false;
    }
    const std::string rest = line.substr(std::strlen(prefix));
    const std::string::size_type colon = rest.find(": ");
    if (colon == std::string::npos) {
        return false;
    }
    const std::string candidate = rest.substr(0, colon);
    if (!validKey(candidate)) {
        return false;
    }
    *key = candidate;
    *value = trim(rest.substr(colon + 2));
    return true;
}

bool isDevicePathStart(const std::string &token)
{
    if (startsWith(token, "/dev/")) {
        return true;
    }
    // lsblk NAME columns print kernel names without the /dev prefix.
    static const char *const prefixes[] = {
        "hd", "sd", "vd", "xvd", "nvme", "mmcblk", "dm-", "md", "cciss!"
    };
    for (std::size_t i = 0; i < sizeof(prefixes) / sizeof(prefixes[0]); ++i) {
        if (startsWith(token, prefixes[i])) {
            // Require a digit so prose words ("hard", "sda" is fine) cannot
            // match; kernel names always carry an index.
            for (std::string::size_type j = std::strlen(prefixes[i]); j < token.size(); ++j) {
                if (token[j] >= '0' && token[j] <= '9') {
                    return true;
                }
                if (!((token[j] >= 'a' && token[j] <= 'z') || token[j] == '!')) {
                    break;
                }
            }
            return false;
        }
    }
    return false;
}

void addDevicePath(std::vector<std::string> *paths, std::set<std::string> *seen,
                   const std::string &token)
{
    std::string path = token;
    // Trim punctuation that can trail a path in prose.
    while (!path.empty()) {
        const char last = path[path.size() - 1];
        if (last == ',' || last == ')' || last == '.' || last == ';') {
            path.erase(path.size() - 1);
        } else {
            break;
        }
    }
    if (path.empty()) {
        return;
    }
    if (!startsWith(path, "/dev/")) {
        path = "/dev/" + path;
    }
    if (seen->insert(path).second) {
        paths->push_back(path);
    }
}

bool isFactLabel(const std::string &line)
{
    static const char *const labels[] = {
        "System:", "Physical drive:", "Detected component:", "Root subvolume:",
        "Filesystem:", "Inspection mode:", "Detected target OS:",
        "Target root mount:", "Distribution family:", "Package manager backend:",
        "Package manager backends:", "Initramfs backend:", "Initramfs backends:",
        "Bootloader backend:", "Service manager:", "ESP mount candidate:",
        "Supported modifying backend:", "Repair capability:", "Kernel layout:",
        "Logging backend:", "Display manager backend:", "Backend note:",
        "OS:", "Root:", "Root fs:", "Root filesystem:", "Root mount source:",
        "GRUB config:", "GRUB tools:"
    };
    for (std::size_t i = 0; i < sizeof(labels) / sizeof(labels[0]); ++i) {
        if (startsWith(line, labels[i])) {
            return true;
        }
    }
    // "<Scope> root mount source:" / "<Scope> root mount options:".
    if (line.find(" root mount source:") != std::string::npos
        || line.find(" root mount options:") != std::string::npos) {
        return true;
    }
    return false;
}

} // namespace

std::vector<std::string> capabilityKeys()
{
    static const char *const keys[] = {
        "validate", "filesystem", "dpkg", "fixbroken", "aptupdate", "upgrade",
        "dkms", "display", "gpu", "input-devices", "network", "initramfs",
        "efi", "grub", "extlinux", "bootstack", "kernels", "numlock",
        // F6 chunk A/B (plan-missing-home-repair §1.2): the 21st capability
        // key — the walk-through's run gate reads `Repair tool accounts:`
        // from the cached diagnostic, fail closed without the key.
        "accounts"
    };
    std::vector<std::string> result;
    for (std::size_t i = 0; i < sizeof(keys) / sizeof(keys[0]); ++i) {
        result.push_back(keys[i]);
    }
    return result;
}

std::vector<std::string> diagnosticKeys()
{
    static const char *const keys[] = {
        "environment", "backend", "package", "boot", "boot-evidence", "kernel",
        "grub", "uki", "display", "gpu",
        // Round 99 (ITEM 1b): the input and network diagnostic entries sit
        // DIRECTLY BELOW the graphics driver stack diagnostic (the round-97
        // modern reorder mirrored to the LIVE legacy list — the round-97
        // change had reordered only the diagnosticSpecs display table while
        // this list still drove the Diagnostics-tab check list with the old
        // order).
        "input", "numlock", "network",
        "errors", "usage", "filesystem", "fstab", "btrfs", "mapper", "luks",
        "report"
    };
    std::vector<std::string> result;
    for (std::size_t i = 0; i < sizeof(keys) / sizeof(keys[0]); ++i) {
        result.push_back(keys[i]);
    }
    return result;
}

std::vector<std::string> legacyFeatureKeys()
{
    static const char *const keys[] = {
        "file-copy", "shell", "host-shell", "host-maintenance", "snapshots",
        "host-default"
    };
    std::vector<std::string> result;
    for (std::size_t i = 0; i < sizeof(keys) / sizeof(keys[0]); ++i) {
        result.push_back(keys[i]);
    }
    return result;
}

std::vector<std::string> configFileKeys()
{
    static const char *const keys[] = {
        "fstab", "inittab", "menu-lst", "crypttab", "modules", "interfaces",
        "sources-list", "apt-conf"
    };
    std::vector<std::string> result;
    for (std::size_t i = 0; i < sizeof(keys) / sizeof(keys[0]); ++i) {
        result.push_back(keys[i]);
    }
    return result;
}

std::string repairToolKeyForStage(const std::string &stage)
{
    if (stage == "dpkg-configure") return "dpkg";
    if (stage == "fix-broken") return "fixbroken";
    if (stage == "apt-update") return "aptupdate";
    if (stage == "apt-upgrade") return "upgrade";
    if (stage == "display-manager") return "display";
    if (stage == "boot-stack") return "bootstack";
    // Round 102 (slice 2): the interactive kernel sub-actions roll up to the
    // single `kernels` capability key (the modern repairToolKeyForStage
    // normalization); the other interactive sub-actions (input-devices:<step>,
    // network:<step>) keep their full keys and resolve through the shared
    // map's `:*` prefix rows.
    if (stage.size() > 8 && stage.compare(0, 8, "kernels:") == 0) {
        return "kernels";
    }
    // Round 213 (the interactive-repair alignment — mirrored from the modern
    // normalization): the GPU session's sub-actions (gpu:<step>) and its
    // one-boot nomodeset member fold onto the `gpu` key, so the session's
    // completion/cancel resolve the session's own scoped map row.  The
    // `gpu:*`/`nomodeset` rows keep the round-17 complete-set fail-safe as
    // the MAP data (a direct map lookup still returns the complete set —
    // the gui-parser-test asserts stay true); the fold happens at the stage
    // normalization layer, exactly like the kernel family.
    if (stage == "nomodeset"
        || (stage.size() > 4 && stage.compare(0, 4, "gpu:") == 0)) {
        return "gpu";
    }
    return stage;
}

// ===== The shared repair -> diagnostic invalidation map (round 30) ==========
// Loads data/repair-diagnostic-map.tsv (the round-19/20 table serialized).
// The same file backs the modern Qt6 GUI (embedded at build time); the legacy
// GUI loads the staged copy from /usr/share/boot-bitch-legacy/. See
// EvidenceParser.h and the data-file header for the full contract.
namespace {

const char *const mapTokenList[] = {
    "environment", "backend", "package", "boot", "boot-evidence", "kernel",
    "grub", "uki", "display", "gpu", "input", "network", "errors", "usage",
    "filesystem", "fstab",
    "btrfs", "mapper", "luks", "report", "numlock", "capabilities", "all",
    "-", "union", "shell-class"
};

bool knownMapToken(const std::string &token)
{
    for (std::size_t i = 0; i < sizeof(mapTokenList) / sizeof(mapTokenList[0]); ++i) {
        if (token == mapTokenList[i]) {
            return true;
        }
    }
    return false;
}

// Row keys: lowercase letters, digits, '-' and ':' only; '*' appears only as
// the trailing ":*" prefix marker.
bool validMapRowKey(const std::string &key)
{
    if (key.empty()) {
        return false;
    }
    for (std::size_t i = 0; i < key.size(); ++i) {
        const char c = key[i];
        if ((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-' || c == ':') {
            continue;
        }
        if (c == '*' && i + 1 == key.size() && key.size() >= 2 && key[i - 1] == ':') {
            continue;
        }
        return false;
    }
    return true;
}

// Splits a column on spaces and commas; every token must be in the shared
// vocabulary (an empty column or an unknown token fails the row).
bool splitMapColumn(const std::string &column, std::vector<std::string> *tokens)
{
    tokens->clear();
    std::string current;
    for (std::string::size_type i = 0; i < column.size(); ++i) {
        const char c = column[i];
        if (c == ' ' || c == ',') {
            if (!current.empty()) {
                if (!knownMapToken(current)) {
                    return false;
                }
                tokens->push_back(current);
                current.clear();
            }
            continue;
        }
        current += c;
    }
    if (!current.empty()) {
        if (!knownMapToken(current)) {
            return false;
        }
        tokens->push_back(current);
    }
    return !tokens->empty();
}

std::string readMapFile(const std::string &path, bool *ok)
{
    std::ifstream in(path.c_str(), std::ios::binary);
    if (!in) {
        *ok = false;
        return std::string();
    }
    const std::string contents((std::istreambuf_iterator<char>(in)),
                               std::istreambuf_iterator<char>());
    *ok = true;
    return contents;
}

std::string mapLineError(std::size_t lineNumber, const std::string &problem)
{
    std::ostringstream out;
    out << "line " << lineNumber << ": " << problem;
    return out.str();
}

// The pre-validated column split at runtime; "-" contributes nothing.
std::vector<std::string> sectionTokensOf(const std::string &column)
{
    std::vector<std::string> tokens;
    if (column == "-") {
        return tokens;
    }
    std::string current;
    for (std::string::size_type i = 0; i < column.size(); ++i) {
        const char c = column[i];
        if (c == ' ' || c == ',') {
            if (!current.empty()) {
                tokens.push_back(current);
                current.clear();
            }
            continue;
        }
        current += c;
    }
    if (!current.empty()) {
        tokens.push_back(current);
    }
    return tokens;
}

void appendUniqueSections(std::vector<std::string> *target,
                          const std::vector<std::string> &more)
{
    for (std::size_t i = 0; i < more.size(); ++i) {
        bool present = false;
        for (std::size_t j = 0; j < target->size(); ++j) {
            if ((*target)[j] == more[i]) {
                present = true;
                break;
            }
        }
        if (!present) {
            target->push_back(more[i]);
        }
    }
}

// The shared union rule: requires ∪ affected with the fail-safes (unknown key,
// the rule tokens and "report" -> the complete set).
void unionRowSections(const RepairDiagnosticMap &map, const std::string &key,
                      bool emptyIsComplete, std::vector<std::string> *result)
{
    result->clear();
    const RepairDiagnosticMapRow *row = map.find(key);
    if (!row || row->affectedSections == "all" || row->affectedSections == "union"
        || row->affectedSections == "shell-class"
        || row->requiresSections == "report" || row->requiresSections == "union") {
        result->push_back("all");
        return;
    }
    appendUniqueSections(result, sectionTokensOf(row->requiresSections));
    appendUniqueSections(result, sectionTokensOf(row->affectedSections));
    if (result->empty() && emptyIsComplete) {
        result->push_back("all");
    }
}

} // namespace

RepairDiagnosticMap::RepairDiagnosticMap()
    : m_loaded(false)
{
}

bool RepairDiagnosticMap::load(const std::string &path, std::string *error)
{
    m_rows.clear();
    m_loaded = false;
    bool readOk = false;
    const std::string text = readMapFile(path, &readOk);
    if (!readOk) {
        if (error) {
            *error = "cannot read " + path;
        }
        return false;
    }
    const std::vector<std::string> lines = splitLines(text);
    std::set<std::string> seen;
    for (std::size_t i = 0; i < lines.size(); ++i) {
        const std::string line = trim(lines[i]);
        if (line.empty() || line[0] == '#') {
            continue;
        }
        std::vector<std::string> fields;
        std::string current;
        for (std::string::size_type j = 0; j < line.size(); ++j) {
            if (line[j] == '\t') {
                fields.push_back(current);
                current.clear();
                continue;
            }
            current += line[j];
        }
        fields.push_back(current);
        if (fields.size() != 3) {
            if (error) {
                *error = mapLineError(i + 1, "expected 3 tab-separated columns");
            }
            return false;
        }
        RepairDiagnosticMapRow row;
        row.key = trim(fields[0]);
        row.requiresSections = trim(fields[1]);
        row.affectedSections = trim(fields[2]);
        if (!validMapRowKey(row.key)) {
            if (error) {
                *error = mapLineError(i + 1, "invalid row key '" + row.key + "'");
            }
            return false;
        }
        if (row.key == "all" || row.key == "-" || row.key == "report"
            || row.key == "capabilities" || row.key == "union"
            || row.key == "shell-class") {
            if (error) {
                *error = mapLineError(i + 1, "reserved row key '" + row.key + "'");
            }
            return false;
        }
        std::vector<std::string> requireTokens;
        std::vector<std::string> affectTokens;
        if (!splitMapColumn(row.requiresSections, &requireTokens)
            || !splitMapColumn(row.affectedSections, &affectTokens)) {
            if (error) {
                *error = mapLineError(i + 1,
                                      "malformed requires/affected column for '"
                                          + row.key + "'");
            }
            return false;
        }
        if (!seen.insert(row.key).second) {
            if (error) {
                *error = mapLineError(i + 1, "duplicate row key '" + row.key + "'");
            }
            return false;
        }
        row.prefix = row.key.size() >= 2
            && row.key[row.key.size() - 1] == '*';
        m_rows.push_back(row);
    }
    if (m_rows.empty()) {
        if (error) {
            *error = "the map file carries no data rows";
        }
        return false;
    }
    m_loaded = true;
    return true;
}

const RepairDiagnosticMapRow *RepairDiagnosticMap::find(const std::string &key) const
{
    const RepairDiagnosticMapRow *prefixMatch = 0;
    for (std::size_t i = 0; i < m_rows.size(); ++i) {
        const RepairDiagnosticMapRow &row = m_rows[i];
        if (row.key == key) {
            return &row;
        }
        if (row.prefix && row.key.size() >= 2 && key.size() >= row.key.size() - 1
            && key.compare(0, row.key.size() - 1, row.key, 0,
                           row.key.size() - 1) == 0) {
            if (!prefixMatch || prefixMatch->key.size() < row.key.size()) {
                prefixMatch = &row;
            }
        }
    }
    return prefixMatch;
}

std::vector<std::string> mapRequiredSections(const RepairDiagnosticMap &map,
                                             const std::string &key)
{
    std::vector<std::string> result;
    const RepairDiagnosticMapRow *row = map.find(key);
    if (!row || row->requiresSections == "union") {
        result.push_back("report");
        return result;
    }
    if (row->requiresSections == "-") {
        return result;
    }
    return sectionTokensOf(row->requiresSections);
}

std::vector<std::string> mapAffectedSectionsForTool(const RepairDiagnosticMap &map,
                                                    const std::string &key)
{
    std::vector<std::string> result;
    unionRowSections(map, key, false, &result);
    return result;
}

std::vector<std::string> mapCancelledRepairSections(const RepairDiagnosticMap &map,
                                                    const std::string &key)
{
    std::vector<std::string> result;
    unionRowSections(map, key, true, &result);
    return result;
}

std::vector<std::string> mapShellClassAffectedSections(const RepairDiagnosticMap &map,
                                                       const std::string &shellClass)
{
    std::vector<std::string> result;
    if (shellClass.empty()) {
        result.push_back("all");
        return result;
    }
    const RepairDiagnosticMapRow *row = map.find("shell:" + shellClass);
    if (!row || row->affectedSections == "all" || row->affectedSections == "union"
        || row->affectedSections == "shell-class") {
        result.push_back("all");
        return result;
    }
    if (row->affectedSections == "-") {
        return result;
    }
    return sectionTokensOf(row->affectedSections);
}

bool mapSectionsAreComplete(const std::vector<std::string> &sections)
{
    for (std::size_t i = 0; i < sections.size(); ++i) {
        if (sections[i] == "all") {
            return true;
        }
    }
    return false;
}

ParsedTranscript::ParsedTranscript()
    : capabilityLineCount(0), unknownCapabilityLineCount(0),
      legacyFeatureLineCount(0), unknownLegacyFeatureLineCount(0),
      configFileLineCount(0), unknownConfigFileLineCount(0)
{
}

ParsedTranscript parseTranscript(const std::string &text)
{
    ParsedTranscript parsed;
    const std::vector<std::string> lines = splitLines(text);
    const std::vector<std::string> keys = capabilityKeys();
    std::set<std::string> knownKeys(keys.begin(), keys.end());
    const std::vector<std::string> features = legacyFeatureKeys();
    std::set<std::string> knownFeatures(features.begin(), features.end());
    const std::vector<std::string> configFiles = configFileKeys();
    std::set<std::string> knownConfigFiles(configFiles.begin(), configFiles.end());
    std::set<std::string> seenPaths;

    for (std::size_t i = 0; i < lines.size(); ++i) {
        const std::string line = trim(lines[i]);
        if (line.empty()) {
            continue;
        }
        std::string key;
        std::string value;
        if (parseEvidenceLine(line, "Repair tool ", &key, &value)) {
            ++parsed.capabilityLineCount;
            if (knownKeys.find(key) == knownKeys.end()) {
                ++parsed.unknownCapabilityLineCount;
            }
            parsed.capabilities.push_back(std::make_pair(key, value));
            continue;
        }
        if (parseEvidenceLine(line, "Repair capability evidence ", &key, &value)) {
            parsed.capabilityEvidence.push_back(std::make_pair(key, value));
            continue;
        }
        if (parseEvidenceLine(line, "Legacy feature ", &key, &value)) {
            ++parsed.legacyFeatureLineCount;
            if (knownFeatures.find(key) == knownFeatures.end()) {
                ++parsed.unknownLegacyFeatureLineCount;
            }
            parsed.legacyFeatures.push_back(std::make_pair(key, value));
            continue;
        }
        if (parseEvidenceLine(line, "Legacy config ", &key, &value)) {
            ++parsed.configFileLineCount;
            if (knownConfigFiles.find(key) == knownConfigFiles.end()) {
                ++parsed.unknownConfigFileLineCount;
            }
            parsed.configFiles.push_back(std::make_pair(key, value));
            continue;
        }
        // Round 102 (slice 2, the rig-smoke catch): the change-status keys of
        // the interactive sub-actions (`input-devices:load-module`,
        // `gpu:purge-wrong-driver`, `kernels:<step>`, …) carry a colon, which
        // the generic validKey alphabet rejects — the legacy parse silently
        // DROPPED those lines, so a changed sub-action before a stop was
        // invisible to the invalidation and the aborted-summary tails (the
        // modern parser accepts them: `[A-Za-z0-9._:-]+`).  This branch
        // accepts the sub-action shape directly and folds `kernels:<step>`
        // onto `kernels` (the modern repairToolKeyForStage normalization).
        if (startsWith(line, "Repair change status ")) {
            const std::string rest =
                line.substr(std::strlen("Repair change status "));
            const std::string::size_type colon = rest.find(": ");
            if (colon != std::string::npos) {
                const std::string rawKey = rest.substr(0, colon);
                const std::string value = trim(rest.substr(colon + 2));
                if (validChangeStatusKey(rawKey)) {
                    parsed.changeStatuses.push_back(std::make_pair(
                        repairToolKeyForStage(rawKey), value));
                }
            }
            continue;
        }
        if (isFactLabel(line)) {
            parsed.targetFacts.push_back(line);
            const std::string::size_type colon = line.find(": ");
            if (colon != std::string::npos) {
                std::string token = trim(line.substr(colon + 2));
                const std::string::size_type space = token.find_first_of(" \t");
                if (space != std::string::npos) {
                    token = token.substr(0, space);
                }
                if (isDevicePathStart(token)) {
                    addDevicePath(&parsed.devicePaths, &seenPaths, token);
                }
            }
            continue;
        }
        // Device rows from findmnt/lsblk output: first token starts with a
        // device path (only when the line looks like a listing, i.e. has more
        // than one whitespace-separated token).
        const std::string::size_type space = line.find_first_of(" \t");
        if (space != std::string::npos) {
            const std::string token = line.substr(0, space);
            if (isDevicePathStart(token)
                && (line.find('/') == 0 || startsWith(line, "/dev/"))) {
                addDevicePath(&parsed.devicePaths, &seenPaths, token);
            }
        }
    }
    return parsed;
}

bool capabilityIsAvailable(const std::string &state, std::string *reason)
{
    if (state == "available") {
        if (reason) {
            reason->clear();
        }
        return true;
    }
    std::string text;
    if (startsWith(state, "unavailable|")) {
        text = state.substr(std::strlen("unavailable|"));
    } else if (!state.empty()) {
        text = "unrecognised capability state '" + state + "'";
    } else {
        text = "no capability line was emitted";
    }
    if (reason) {
        *reason = text;
    }
    return false;
}

bool changeStatusIsUnchanged(const std::string &status)
{
    return status == "unchanged" || startsWith(status, "unchanged|");
}

bool legacyFeatureIsAvailable(const std::string &state, std::string *reason)
{
    if (state == "available") {
        if (reason) {
            reason->clear();
        }
        return true;
    }
    std::string text;
    if (startsWith(state, "unavailable|")) {
        text = state.substr(std::strlen("unavailable|"));
    } else if (!state.empty()) {
        text = "unrecognised legacy feature state '" + state + "'";
    } else {
        text = "no legacy feature line was emitted";
    }
    if (reason) {
        *reason = text;
    }
    return false;
}

std::string unlockMapper(const std::string &text)
{
    const std::vector<std::string> lines = splitLines(text);
    for (std::size_t i = 0; i < lines.size(); ++i) {
        const std::string line = trim(lines[i]);
        if (startsWith(line, "UNLOCKED=")) {
            const std::string value = trim(line.substr(std::strlen("UNLOCKED=")));
            if (!value.empty()) {
                return value;
            }
        }
    }
    return std::string();
}

std::string unlockRoot(const std::string &text)
{
    const std::vector<std::string> lines = splitLines(text);
    for (std::size_t i = 0; i < lines.size(); ++i) {
        const std::string line = trim(lines[i]);
        if (startsWith(line, "UNLOCKED_ROOT=")) {
            const std::string value =
                trim(line.substr(std::strlen("UNLOCKED_ROOT=")));
            if (!value.empty()) {
                return value;
            }
        }
    }
    return std::string();
}

std::string unlockRootFstype(const std::string &text)
{
    const std::vector<std::string> lines = splitLines(text);
    for (std::size_t i = 0; i < lines.size(); ++i) {
        const std::string line = trim(lines[i]);
        if (startsWith(line, "UNLOCKED_ROOT_FSTYPE=")) {
            const std::string value =
                trim(line.substr(std::strlen("UNLOCKED_ROOT_FSTYPE=")));
            if (!value.empty()) {
                return value;
            }
        }
    }
    return std::string();
}

std::string unlockRootUuid(const std::string &text)
{
    const std::vector<std::string> lines = splitLines(text);
    for (std::size_t i = 0; i < lines.size(); ++i) {
        const std::string line = trim(lines[i]);
        if (startsWith(line, "UNLOCKED_ROOT_UUID=")) {
            const std::string value =
                trim(line.substr(std::strlen("UNLOCKED_ROOT_UUID=")));
            if (!value.empty()) {
                return value;
            }
        }
    }
    return std::string();
}

bool unlockAuthFailed(const std::string &text)
{
    const std::vector<std::string> lines = splitLines(text);
    for (std::size_t i = 0; i < lines.size(); ++i) {
        if (trim(lines[i]) == "UNLOCK_AUTH_FAILED=1") {
            return true;
        }
    }
    return false;
}

std::string unlockErrorLine(const std::string &text)
{
    const std::vector<std::string> lines = splitLines(text);
    std::string last;
    for (std::size_t i = 0; i < lines.size(); ++i) {
        const std::string line = trim(lines[i]);
        if (startsWith(line, "ERROR:")) {
            last = trim(line.substr(std::strlen("ERROR:")));
        }
    }
    return last;
}

CapabilityModel::CapabilityModel()
    : m_ran(false), m_stale(false)
{
}

void CapabilityModel::clearCapabilities()
{
    m_capabilities.clear();
    m_evidence.clear();
    m_legacyFeatures.clear();
    m_configFiles.clear();
}

void CapabilityModel::clearRepairCapabilities()
{
    m_capabilities.clear();
    m_evidence.clear();
}

void CapabilityModel::reset()
{
    m_identity.clear();
    m_ran = false;
    m_stale = false;
    clearCapabilities();
    m_changes.clear();
    m_invalidatingKeys.clear();
}

void CapabilityModel::beginDiagnostics(const std::string &identity)
{
    m_identity = identity;
}

void CapabilityModel::applyDiagnosticTranscript(const std::string &identity,
                                                const std::string &text,
                                                bool processOk)
{
    m_identity = identity;
    // The scoped capability preamble (the helper's snapshot-domain preamble
    // for the snapshot rows' `btrfs usage capabilities` affected set, marked
    // by its `Scoped capability preamble:` line) carries only the snapshot
    // capability lines.  It is OVERLAID over the existing model — the
    // un-emitted capability lines stay valid per the affected-set contract
    // (the modern merge-or-replace parity).  A full transcript keeps the
    // historical clear-then-rebuild semantics.
    const bool scoped = text.find("Scoped capability preamble:") != std::string::npos;
    if (scoped) {
        if (!processOk) {
            return;
        }
        const ParsedTranscript parsed = parseTranscript(text);
        for (std::size_t i = 0; i < parsed.capabilities.size(); ++i) {
            m_capabilities[parsed.capabilities[i].first] = parsed.capabilities[i].second;
        }
        for (std::size_t i = 0; i < parsed.capabilityEvidence.size(); ++i) {
            m_evidence[parsed.capabilityEvidence[i].first] = parsed.capabilityEvidence[i].second;
        }
        for (std::size_t i = 0; i < parsed.legacyFeatures.size(); ++i) {
            m_legacyFeatures[parsed.legacyFeatures[i].first] = parsed.legacyFeatures[i].second;
        }
        for (std::size_t i = 0; i < parsed.configFiles.size(); ++i) {
            m_configFiles[parsed.configFiles[i].first] = parsed.configFiles[i].second;
        }
        return;
    }
    m_ran = false;
    clearCapabilities();
    if (!processOk) {
        return;
    }
    const ParsedTranscript parsed = parseTranscript(text);
    if (parsed.capabilityLineCount == 0) {
        return;
    }
    for (std::size_t i = 0; i < parsed.capabilities.size(); ++i) {
        // A later line for the same key overrides an earlier one, exactly like
        // the modern GUI's cached capability scan.
        m_capabilities[parsed.capabilities[i].first] = parsed.capabilities[i].second;
    }
    for (std::size_t i = 0; i < parsed.capabilityEvidence.size(); ++i) {
        m_evidence[parsed.capabilityEvidence[i].first] = parsed.capabilityEvidence[i].second;
    }
    for (std::size_t i = 0; i < parsed.legacyFeatures.size(); ++i) {
        // Same last-line-wins rule as the capability map.
        m_legacyFeatures[parsed.legacyFeatures[i].first] = parsed.legacyFeatures[i].second;
    }
    for (std::size_t i = 0; i < parsed.configFiles.size(); ++i) {
        m_configFiles[parsed.configFiles[i].first] = parsed.configFiles[i].second;
    }
    m_ran = true;
    m_stale = false;
}

void CapabilityModel::noteChangeStatusLocked(const std::string &key,
                                             const std::string &status)
{
    m_changes[key] = status;
    if (!changeStatusIsUnchanged(status)) {
        m_stale = true;
        for (std::size_t i = 0; i < m_invalidatingKeys.size(); ++i) {
            if (m_invalidatingKeys[i] == key) {
                return;
            }
        }
        m_invalidatingKeys.push_back(key);
    }
}

void CapabilityModel::applyCommandTranscript(const std::string &text)
{
    const ParsedTranscript parsed = parseTranscript(text);
    for (std::size_t i = 0; i < parsed.changeStatuses.size(); ++i) {
        noteChangeStatusLocked(parsed.changeStatuses[i].first,
                               parsed.changeStatuses[i].second);
    }
}

void CapabilityModel::noteChangeStatus(const std::string &key,
                                       const std::string &status)
{
    noteChangeStatusLocked(key, status);
}

bool CapabilityModel::hasDiagnostics(const std::string &identity) const
{
    return m_ran && m_identity == identity;
}

bool CapabilityModel::isAvailable(const std::string &key,
                                  const std::string &identity,
                                  std::string *reason) const
{
    const std::vector<std::string> keys = capabilityKeys();
    bool known = false;
    for (std::size_t i = 0; i < keys.size(); ++i) {
        if (keys[i] == key) {
            known = true;
            break;
        }
    }
    if (!known) {
        if (reason) {
            *reason = "Unknown repair tool key '" + key + "'; fail closed.";
        }
        return false;
    }
    if (!m_ran || m_identity != identity) {
        if (reason) {
            *reason = "Run diagnostics for the selected scope first.";
        }
        return false;
    }
    if (m_stale) {
        if (reason) {
            std::string names;
            for (std::size_t i = 0; i < m_invalidatingKeys.size(); ++i) {
                if (!names.empty()) {
                    names += ", ";
                }
                names += m_invalidatingKeys[i];
            }
            *reason = "Diagnostics are stale after a repair that was not proven "
                      "unchanged";
            if (!names.empty()) {
                *reason += " (" + names + ")";
            }
            *reason += "; run diagnostics again.";
        }
        return false;
    }
    const std::map<std::string, std::string>::const_iterator it =
        m_capabilities.find(key);
    if (it == m_capabilities.end()) {
        if (reason) {
            *reason = "No 'Repair tool " + key + ":' line was cached; run "
                      "diagnostics for the selected scope.";
        }
        return false;
    }
    return capabilityIsAvailable(it->second, reason);
}

CapabilityModel::CapabilityState CapabilityModel::capabilityState(
    const std::string &key, const std::string &identity, std::string *reason) const
{
    const std::vector<std::string> keys = capabilityKeys();
    bool known = false;
    for (std::size_t i = 0; i < keys.size(); ++i) {
        if (keys[i] == key) {
            known = true;
            break;
        }
    }
    if (!known) {
        if (reason) {
            *reason = "Unknown repair tool key '" + key + "'; fail closed.";
        }
        return CapabilityUnavailable;
    }
    if (!m_ran || m_identity != identity) {
        if (reason) {
            *reason = "Run diagnostics for the selected scope first.";
        }
        return CapabilityNoEvidence;
    }
    if (m_stale) {
        if (reason) {
            std::string names;
            for (std::size_t i = 0; i < m_invalidatingKeys.size(); ++i) {
                if (!names.empty()) {
                    names += ", ";
                }
                names += m_invalidatingKeys[i];
            }
            *reason = "Diagnostics are stale after a repair that was not proven "
                      "unchanged";
            if (!names.empty()) {
                *reason += " (" + names + ")";
            }
            *reason += "; run diagnostics again.";
        }
        return CapabilityUnavailable;
    }
    const std::map<std::string, std::string>::const_iterator it =
        m_capabilities.find(key);
    if (it == m_capabilities.end()) {
        if (reason) {
            *reason = "No 'Repair tool " + key + ":' line was cached; run "
                      "diagnostics for the selected scope.";
        }
        return CapabilityNoEvidence;
    }
    std::string stateReason;
    if (capabilityIsAvailable(it->second, &stateReason)) {
        if (reason) {
            *reason = "Repair tool " + key
                + " is available in the selected scope's cached diagnostics.";
        }
        return CapabilityAvailable;
    }
    if (reason) {
        *reason = stateReason;
    }
    return CapabilityUnavailable;
}

bool CapabilityModel::legacyFeatureAvailable(const std::string &feature,
                                             const std::string &identity,
                                             std::string *reason) const
{
    const std::vector<std::string> keys = legacyFeatureKeys();
    bool known = false;
    for (std::size_t i = 0; i < keys.size(); ++i) {
        if (keys[i] == feature) {
            known = true;
            break;
        }
    }
    if (!known) {
        if (reason) {
            *reason = "Unknown legacy feature '" + feature + "'; fail closed.";
        }
        return false;
    }
    if (!m_ran || m_identity != identity) {
        if (reason) {
            *reason = "Run diagnostics for the selected scope first.";
        }
        return false;
    }
    if (m_stale) {
        if (reason) {
            std::string names;
            for (std::size_t i = 0; i < m_invalidatingKeys.size(); ++i) {
                if (!names.empty()) {
                    names += ", ";
                }
                names += m_invalidatingKeys[i];
            }
            *reason = "Diagnostics are stale after a repair that was not proven "
                      "unchanged";
            if (!names.empty()) {
                *reason += " (" + names + ")";
            }
            *reason += "; run diagnostics again.";
        }
        return false;
    }
    const std::map<std::string, std::string>::const_iterator it =
        m_legacyFeatures.find(feature);
    if (it == m_legacyFeatures.end()) {
        if (reason) {
            *reason = "No 'Legacy feature " + feature + ":' line was cached; "
                      "run diagnostics for the selected scope (fail closed).";
        }
        return false;
    }
    return legacyFeatureIsAvailable(it->second, reason);
}

bool CapabilityModel::configFileAvailable(const std::string &key,
                                          const std::string &identity,
                                          std::string *reason) const
{
    const std::vector<std::string> keys = configFileKeys();
    bool known = false;
    for (std::size_t i = 0; i < keys.size(); ++i) {
        if (keys[i] == key) {
            known = true;
            break;
        }
    }
    if (!known) {
        if (reason) {
            *reason = "Unknown target configuration key '" + key + "'; fail closed.";
        }
        return false;
    }
    if (!m_ran || m_identity != identity) {
        if (reason) {
            *reason = "Run diagnostics for the selected scope first.";
        }
        return false;
    }
    if (m_stale) {
        if (reason) {
            *reason = "Diagnostics are stale; run diagnostics again before "
                      "editing a target configuration file.";
        }
        return false;
    }
    const std::map<std::string, std::string>::const_iterator it =
        m_configFiles.find(key);
    if (it == m_configFiles.end()) {
        if (reason) {
            *reason = "No 'Legacy config " + key + ":' line was cached; run "
                      "diagnostics for the selected target (fail closed).";
        }
        return false;
    }
    if (it->second == "available") {
        if (reason) {
            reason->clear();
        }
        return true;
    }
    if (reason) {
        if (startsWith(it->second, "unavailable|")) {
            *reason = it->second.substr(std::strlen("unavailable|"));
        } else {
            *reason = "unrecognised configuration state '" + it->second + "'";
        }
    }
    return false;
}

std::string CapabilityModel::state(const std::string &key) const
{
    const std::map<std::string, std::string>::const_iterator it =
        m_capabilities.find(key);
    return it == m_capabilities.end() ? std::string() : it->second;
}

std::string CapabilityModel::evidence(const std::string &key) const
{
    const std::map<std::string, std::string>::const_iterator it =
        m_evidence.find(key);
    return it == m_evidence.end() ? std::string() : it->second;
}

std::string CapabilityModel::legacyFeatureState(const std::string &feature) const
{
    const std::map<std::string, std::string>::const_iterator it =
        m_legacyFeatures.find(feature);
    return it == m_legacyFeatures.end() ? std::string() : it->second;
}

std::string CapabilityModel::configFileState(const std::string &key) const
{
    const std::map<std::string, std::string>::const_iterator it =
        m_configFiles.find(key);
    return it == m_configFiles.end() ? std::string() : it->second;
}

std::vector<std::string> CapabilityModel::invalidatingKeys() const
{
    return m_invalidatingKeys;
}

bool CapabilityModel::diagnosticsStale() const
{
    return m_stale;
}

std::string formatSizeKb(unsigned long long blocks)
{
    char buffer[64];
    const double kb = static_cast<double>(blocks);
    if (kb >= 1024.0 * 1024.0) {
        std::snprintf(buffer, sizeof(buffer), "%.1fG", kb / (1024.0 * 1024.0));
    } else if (kb >= 1024.0) {
        std::snprintf(buffer, sizeof(buffer), "%.1fM", kb / 1024.0);
    } else {
        std::snprintf(buffer, sizeof(buffer), "%lluK", blocks);
    }
    return std::string(buffer);
}

} // namespace legacy
