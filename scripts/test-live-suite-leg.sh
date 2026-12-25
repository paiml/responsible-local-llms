#!/usr/bin/env bash
# Falsifier for RLL_LEG in scripts/live-suite.sh (one CI step per leg): a runtime leg runs that
# runtime's four tests and nothing else, "together" runs only lesson 1.2 with all three up, and
# neither prints the suite's PASS. docker, cargo, curl, sha256sum and apr are fakes.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"
export LOG="$tmp/log"
cat > "$tmp/bin/docker" <<'EOF'
#!/usr/bin/env bash
echo "docker $*" >> "$LOG"
case $1 in inspect) echo 10.0.0.5 ;; esac
EOF
cat > "$tmp/bin/cargo" <<'EOF'
#!/usr/bin/env bash
echo "cargo ${RLL_RUNTIME:-three} $*" >> "$LOG"
[ "${FAKE_RED:-}" != "${RLL_RUNTIME:-three}" ]
EOF
for f in curl sha256sum apr; do printf '#!/usr/bin/env bash\nexit 0\n' > "$tmp/bin/$f"; done
chmod +x "$tmp/bin"/*
export PATH="$tmp/bin:$PATH" RLL_MODEL_DIR="$tmp/models"
[ "$(command -v docker)$(command -v cargo)" = "$tmp/bin/docker$tmp/bin/cargo" ] || { echo "FAIL: fakes are not first in PATH"; exit 1; }

fail() { echo "FAIL: $*"; cat "$LOG"; exit 1; }
run() { : > "$LOG"; out=$(RLL_LEG=$1 scripts/live-suite.sh 2>&1); rc=$?; }
count() { grep -c -- "$1" "$LOG"; }

for rt in apr llamacpp ollama; do
  run "$rt"
  [ "$rc" -eq 0 ] || fail "leg $rt exited $rc: $out"
  [ "$(count '^cargo')/$(count "^cargo $rt .*--test configured_runtime")" = 4/4 ] || fail "leg $rt: not its four tests"
  case $rt in apr) want=0 ;; *) want=1 ;; esac
  [ "$(count '^docker create')" -eq "$want" ] || fail "leg $rt: containers started != $want"
  case $out in *"live-suite: PASS ("* | *"lesson 1.2 PASS"*) fail "leg $rt printed the suite's PASS" ;; esac
  FAKE_RED=$rt run "$rt"
  [ "$rc" -ne 0 ] || fail "leg $rt is green with a red test"
done
run together
[ "$rc/$(count '^cargo')/$(count 'three_runtimes_live')/$(count '^docker create')" = 0/1/1/2 ] || fail "together: $out"
case $out in *"live-suite: PASS ("*) fail "together printed the suite's PASS" ;; esac
run ""
[ "$rc/$(count '^cargo')" = 0/13 ] || fail "whole suite: rc=$rc: $out"
case $out in *"live-suite: PASS (apr llamacpp ollama)"*) ;; *) fail "whole suite printed no PASS" ;; esac
run bogus
[ "$rc" -ne 0 ] || fail "an unknown leg exited 0"
[ "$(count '^cargo')" -eq 0 ] || fail "an unknown leg ran tests"
echo "live-suite leg falsifier: OK (3 runtime legs, together, whole suite, unknown leg)"
