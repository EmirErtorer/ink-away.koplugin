#!/usr/bin/env bash
# #97: drawing as hatching fills a drawing (tests/performance/hatch.lua) on three
# screens: the Elipsa's size grey, Kindle size grey, Kobo colour. Needs the
# KOReader emulator built (see tests/README.md). Results go to $OUT
# (tests/performance/out/hatch by default).
#   tests/performance/hatch.sh
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="${ROOT:-$(cd "$HERE/../.." && pwd)}"
KO_SRC=${KO_SRC:-$HOME/koreader-emulator}
KO=${KO_EMU:-$(ls -d "$KO_SRC"/koreader-emulator-*/koreader 2>/dev/null | head -1)}
if [ ! -x "$KO/luajit" ]; then echo "No emulator found; set KO_SRC or KO_EMU." >&2; exit 1; fi
OUT=${OUT:-$HERE/out/hatch}
mkdir -p "$OUT"; OUT="$(cd "$OUT" && pwd)"
for cfg in "grey:0 1404x1872 grey-1404x1872" "grey:0 1072x1448 grey-1072x1448" "colour:0 1264x1680 colour-1264x1680"; do
    set -- $cfg
    ( cd "$KO" && BENCH_JITOPT="sizemcode=4096,maxmcode=4096,maxtrace=8000" \
        ./luajit "$HERE/hatch.lua" "$ROOT" "$HERE/../mock" "$1" "$OUT/$3.txt" "$2" >"$OUT/$3.log" 2>&1 )
    echo "== $3 (exit $?)"
done
