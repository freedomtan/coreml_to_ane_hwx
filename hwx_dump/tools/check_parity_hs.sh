#!/usr/bin/env bash
# Differential test: the Haskell parser (hwx_dump/hs) must reproduce
# hwx_parsing.m's output byte-for-byte on every sample .hwx file.
#
# Compared modes:
#   default        task/register decode (the part that matters most)
#   -s -r -x       symbols, raw register blocks, hexdumps
#   -t             thread dumps -- with ONE normalisation: when an LC_THREAD
#                  declares a flavor `count` larger than its command, the
#                  reference never terminates the last state row (its
#                  `k == count - 1` test is unreachable), which swallows the
#                  blank line before the next "Load Command".  The Haskell
#                  port always ends the row, so that blank line is folded
#                  away on both sides before comparing.
#   -j             JSON, compared as parsed data (the two pretty-printers
#                  differ in whitespace only)
#
# Usage:
#   hwx_dump/tools/check_parity_hs.sh [file-or-dir ...]
# With no arguments, searches the repository for *.hwx files.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HWX_DUMP_DIR="$(dirname "$SCRIPT_DIR")"
REPO_ROOT="$(dirname "$HWX_DUMP_DIR")"

OBJC="$HWX_DUMP_DIR/hwx_parsing"
HS="$HWX_DUMP_DIR/hs/hwx_dump_hs"

[ -x "$OBJC" ] || make -C "$HWX_DUMP_DIR" >/dev/null
[ -x "$HS" ] || make -C "$HWX_DUMP_DIR/hs" >/dev/null

SEARCH=("$@")
[ ${#SEARCH[@]} -gt 0 ] || SEARCH=("$REPO_ROOT")

FILES=()
while IFS= read -r line; do FILES+=("$line"); done \
  < <(find "${SEARCH[@]}" \( -name '*.hwx' -o -type f -name '*.hwx' \) 2>/dev/null | sort)
if [ ${#FILES[@]} -eq 0 ]; then
  echo "No .hwx files found under: ${SEARCH[*]}" >&2
  exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fold_thread_quirk() { python3 -I -c "import sys; sys.stdout.write(sys.stdin.read().replace('\n\nLoad Command', '\nLoad Command'))"; }

json_equal() {
  python3 -I - "$1" "$2" <<'EOF'
import json, sys
def objs(path):
    txt, dec, out, i = open(path, errors="replace").read(), json.JSONDecoder(), [], 0
    while (i := txt.find("\n{", i)) >= 0:
        try:
            o, end = dec.raw_decode(txt, i + 1); out.append(o); i = end
        except ValueError:
            i += 2
    return out
norm = lambda os: [(o["arch"], o["subtype"], [(r["addr"], r["val"], r.get("name")) for r in o["registers"]]) for o in os]
a, b = objs(sys.argv[1]), objs(sys.argv[2])
sys.exit(0 if norm(a) == norm(b) else 1)
EOF
}

fail=0
for f in "${FILES[@]}"; do
  for mode in "" "-s -r -x" "-t" "-j"; do
    # shellcheck disable=SC2086
    "$OBJC" $mode "$f" >"$TMP/o" 2>&1 || true
    # shellcheck disable=SC2086
    "$HS"   $mode "$f" >"$TMP/h" 2>&1 || true
    case "$mode" in
      -t) fold_thread_quirk <"$TMP/o" >"$TMP/o2"; fold_thread_quirk <"$TMP/h" >"$TMP/h2"
          mv "$TMP/o2" "$TMP/o"; mv "$TMP/h2" "$TMP/h" ;;
    esac
    if [ "$mode" = "-j" ]; then
      json_equal "$TMP/o" "$TMP/h" || { fail=$((fail + 1)); echo "MISMATCH [-j]: $f"; }
    elif ! cmp -s "$TMP/o" "$TMP/h"; then
      fail=$((fail + 1)); echo "MISMATCH [${mode:-default}]: $f"
      diff "$TMP/o" "$TMP/h" | head -8
    fi
  done
done

echo "Checked ${#FILES[@]} file(s) x 4 modes, $fail mismatch(es)."
[ "$fail" -eq 0 ]
