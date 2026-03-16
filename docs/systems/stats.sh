#!/usr/bin/env bash
# stats.sh — Live statistics report for Windward World specs and source code.
# Run from anywhere; it cd's to the project root automatically.
# Usage: ./stats.sh [--verbose]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$ROOT"

VERBOSE=0
[[ "${1:-}" == "--verbose" ]] && VERBOSE=1

# --- Colors ---
RED='\033[0;31m'; GRN='\033[0;32m'
CYN='\033[0;36m'; BLD='\033[1m'; RST='\033[0m'

WARNINGS=0
warn()  { WARNINGS=$((WARNINGS + 1)); echo -e "  ${RED}WARNING${RST} $1"; }
ok()    { echo -e "  ${GRN}OK${RST} $1"; }
info()  { echo -e "  ${CYN}$1${RST}"; }
header(){ echo -e "\n${BLD}=== $1 ===${RST}"; }

REQUIRED_SECTIONS=(
  "1. Purpose and Design Intent"  "2. Source Files"
  "3. State Variables"            "4. Constants and Magic Numbers"
  "5. Formulas and Algorithms"    "6. Signal Contract"
  "7. State Machines and Transitions" "8. Edge Cases and Boundary Behavior"
  "9. Data Format"                "10. Configuration and Tuning Guide"
  "11. Dependencies"              "12. Known Limitations and Future Work"
)

SPEC_DIR="docs/systems"
DOMAINS=$(find "$SPEC_DIR" -mindepth 1 -maxdepth 1 -type d | sort)

# Pre-cache: concatenate all specs into one temp file for fast lookups
SPEC_CACHE=$(mktemp)
trap 'rm -f "$SPEC_CACHE"' EXIT
cat "$SPEC_DIR"/**/*.md > "$SPEC_CACHE"

# ============================================================
# 1. Spec Coverage
# ============================================================
header "1. Spec Coverage"
total_specs=0; total_lines=0; missing_sections_count=0

for domain_dir in $DOMAINS; do
  domain=$(basename "$domain_dir")
  specs=( "$domain_dir"/*.md )
  count=${#specs[@]}
  lines=0
  for f in "${specs[@]}"; do lines=$(( lines + $(wc -l < "$f") )); done
  total_specs=$(( total_specs + count ))
  total_lines=$(( total_lines + lines ))
  printf "  %-16s %2d specs  %5d lines\n" "$domain" "$count" "$lines"

  for spec in "${specs[@]}"; do
    missing=()
    for section in "${REQUIRED_SECTIONS[@]}"; do
      grep -q "## $section" "$spec" 2>/dev/null || missing+=("$section")
    done
    if (( ${#missing[@]} > 0 )); then
      missing_sections_count=$(( missing_sections_count + ${#missing[@]} ))
      warn "$(basename "$spec") missing ${#missing[@]} section(s)"
      if [[ $VERBOSE -eq 1 ]]; then for m in "${missing[@]}"; do echo "         - $m"; done; fi
    fi
  done
done
echo ""
info "Total: $total_specs specs, $total_lines lines, $missing_sections_count missing sections"

# ============================================================
# 2. Signal Audit
# ============================================================
header "2. Signal Audit"
EVENTS_FILE="systems/game_events.gd"
mapfile -t signals < <(grep '^signal ' "$EVENTS_FILE" | sed 's/signal \([a-z_]*\).*/\1/')
signal_count=${#signals[@]}
orphan_signals=0

echo -e "  Declared signals: ${BLD}$signal_count${RST}"

for sig in "${signals[@]}"; do
  if ! grep -q "$sig" "$SPEC_CACHE"; then
    warn "Signal '$sig' not mentioned in any spec"
    orphan_signals=$((orphan_signals + 1))
  elif [[ $VERBOSE -eq 1 ]]; then
    matches=$(grep -c "$sig" "$SPEC_CACHE" || true)
    ok "'$sig' referenced ($matches mention(s))"
  fi
done
[[ $orphan_signals -eq 0 ]] && ok "All signals documented"

# ============================================================
# 3. Constants Audit
# ============================================================
header "3. Constants Audit"
mapfile -t const_entries < <(
  grep -rhn '^[[:space:]]*const [A-Za-z_]' --include='*.gd' systems/ scenes/ 2>/dev/null \
  | sed -n 's/.*const \([A-Za-z_][A-Za-z_0-9]*\).*/\1/p' | sort -u
)
const_count=${#const_entries[@]}
undoc_consts=0

echo -e "  Unique constants: ${BLD}$const_count${RST}"

for name in "${const_entries[@]}"; do
  if ! grep -q "$name" "$SPEC_CACHE"; then
    undoc_consts=$((undoc_consts + 1))
    [[ $VERBOSE -eq 1 ]] && warn "Constant '$name' not in any spec"
  fi
done
if (( undoc_consts > 0 )); then
  warn "$undoc_consts constant(s) not documented in any spec"
else
  ok "All constants documented"
fi

# ============================================================
# 4. Source File Coverage
# ============================================================
header "4. Source File Coverage"
mapfile -t gd_files < <(find systems/ scenes/ -name '*.gd' 2>/dev/null | sort)
gd_count=${#gd_files[@]}
uncovered=0

echo -e "  GDScript files: ${BLD}$gd_count${RST}"

for gd in "${gd_files[@]}"; do
  if ! grep -q "$gd" "$SPEC_CACHE"; then
    uncovered=$((uncovered + 1))
    [[ $VERBOSE -eq 1 ]] && warn "$gd not referenced in any spec"
  fi
done
if (( uncovered > 0 )); then
  warn "$uncovered source file(s) not referenced in any spec"
else
  ok "All source files covered"
fi

# ============================================================
# 5. Freshness Check
# ============================================================
header "5. Freshness Check"
stale=0

for spec in "$SPEC_DIR"/**/*.md; do
  spec_mtime=$(stat -c %Y "$spec" 2>/dev/null || echo 0)
  mapfile -t src_refs < <(
    grep -oP '`(systems/[^`]+\.gd|scenes/[^`]+\.gd)`' "$spec" 2>/dev/null \
    | tr -d '`' | sort -u
  )
  for src in "${src_refs[@]}"; do
    [[ -f "$src" ]] || continue
    src_mtime=$(stat -c %Y "$src" 2>/dev/null || echo 0)
    if (( src_mtime > spec_mtime )); then
      stale=$((stale + 1))
      if [[ $VERBOSE -eq 1 ]]; then
        spec_date=$(date -d "@$spec_mtime" '+%Y-%m-%d %H:%M')
        src_date=$(date -d "@$src_mtime" '+%Y-%m-%d %H:%M')
        warn "$(basename "$spec") ($spec_date) older than $src ($src_date)"
      fi
    fi
  done
done
if (( stale > 0 )); then
  warn "$stale spec/source pair(s) may be stale"
else
  ok "All specs are up to date with their source files"
fi

# ============================================================
# Summary
# ============================================================
header "Summary"
printf "  Specs: %d | Lines: %d | Signals: %d | Constants: %d | Source files: %d\n" \
  "$total_specs" "$total_lines" "$signal_count" "$const_count" "$gd_count"
if (( WARNINGS > 0 )); then
  echo -e "  ${RED}${BLD}$WARNINGS warning(s)${RST} — run with ${BLD}--verbose${RST} for details"
  exit 1
else
  echo -e "  ${GRN}${BLD}All clean${RST}"
  exit 0
fi
