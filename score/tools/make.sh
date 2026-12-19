#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCORE="${SCORE:-$HOME/Applications/ossia.score-master-linux-x86_64-edu.AppImage}"
BUILD="$ROOT/build"
CONFIG="$BUILD/config"

mkdir -p "$CONFIG/ossia"
if [ ! -f "$CONFIG/ossia/score.conf" ] && [ -f "$HOME/.config/ossia/score.conf" ]; then
  cp "$HOME/.config/ossia/score.conf" "$CONFIG/ossia/score.conf"
fi

run_score() {
  APPIMAGELAUNCHER_DISABLE=1 XDG_CONFIG_HOME="$CONFIG" QT_QPA_PLATFORM=offscreen SCORE_AUDIO_BACKEND=dummy \
    timeout 180 "$SCORE" --no-restore --no-opengl "$@"
}

with_root() {
  printf 'var ROOT = "%s";\n' "$ROOT" | cat - "$1" > "$2"
}

fail_on_errors() {
  if grep -q -e 'Faust error' -e 'BUILD ERROR' -e 'FINALIZE ERROR' -e '^--script' "$1"; then
    grep -e 'Faust error' -e 'BUILD ERROR' -e 'FINALIZE ERROR' -e '^--script' -A3 "$1"
    exit 1
  fi
}

echo "1/3 score builds the document"
with_root "$ROOT/src/build.js" "$BUILD/build.gen.js"
rm -f "$BUILD/stage1.score"
run_score --script "$BUILD/build.gen.js" > "$BUILD/stage1.log" 2>&1 || true
fail_on_errors "$BUILD/stage1.log"
grep -q 'BUILD OK' "$BUILD/stage1.log" || { tail -20 "$BUILD/stage1.log"; exit 1; }

echo "2/3 device nodes, Hasegawa controls, layout"
python3 "$ROOT/src/patch.py" "$BUILD/stage1.score" "$BUILD/stage2.score"

echo "3/3 score reloads and saves freeze.score"
with_root "$ROOT/src/finalize.js" "$BUILD/finalize.gen.js"
run_score --script "$BUILD/finalize.gen.js" "$BUILD/stage2.score" > "$BUILD/stage3.log" 2>&1 || true
fail_on_errors "$BUILD/stage3.log"
grep -q 'FINALIZE OK' "$BUILD/stage3.log" || { tail -20 "$BUILD/stage3.log"; exit 1; }

python3 "$ROOT/tools/check.py" "$BUILD/stage2.score" "$ROOT/freeze.score"
