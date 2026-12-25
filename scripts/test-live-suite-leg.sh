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
for f in curl apr; do printf '#!/usr/bin/env bash\nexit 0\n' > "$tmp/bin/$f"; done
printf '#!/usr/bin/env bash\ncat >/dev/null\n' > "$tmp/bin/sha256sum" # reads, or the echo into it can die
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

# A cut leg leaves nothing behind. Each leg's own command from live.yml runs as a step shell
# does: the shell is signalled as a cancelled run signals it, then the leg runs into its limit
# (shortened here). cargo hangs, and the apr server ignores TERM.
export PIDS="$tmp/pids" GITHUB_RUN_ID=7
cat > "$tmp/bin/cargo" <<'EOF'
#!/usr/bin/env bash
echo "$$ $PPID" >> "$PIDS"; exec sleep 40
EOF
cat > "$tmp/bin/apr" <<'EOF'
#!/usr/bin/env bash
[ "$1" = serve ] || exit 0
echo $$ >> "$PIDS"; trap "" TERM; exec sleep 40
EOF
left() { # live processes and containers that were not removed
  sleep 1
  tr ' ' '\n' < "$PIDS" | while read -r p; do kill -0 "$p" 2>/dev/null && printf ' pid %s' "$p"; done
  sed -n 's/^docker create --name \([^ ]*\) .*/\1/p' "$LOG" | while read -r n; do grep -qx "docker rm -f $n" "$LOG" || printf ' %s' "$n"; done
}
mapfile -t steps < <(sed -n 's/^ *run: \(.*RLL_LEG=.*\)/\1/p' .github/workflows/live.yml)
[ "${#steps[@]}" -eq 4 ] || fail "live.yml: ${#steps[@]} leg steps, not 4"
for step in "${steps[@]}"; do
  : > "$LOG"; : > "$PIDS"
  printf "%s\n" "$step" > "$tmp/step.sh" # from a file, as the runner does
  bash -e "$tmp/step.sh" >"$tmp/step.log" 2>&1 & shell=$!
  for _ in {1..300}; do grep -q ' ' "$PIDS" && break; sleep 0.2; done # cut once cargo hangs
  kill -INT "$shell"; sleep 1; kill -TERM "$shell" 2>/dev/null; wait "$shell"
  out=$(left); [[ -s $PIDS && -z $out ]] || fail "cancelled, left:$out ($step) $(tail -n 3 "$tmp/step.log")"
  short=$(printf '%s' "$step" | sed -E 's/-k [0-9]+ [0-9]+m /-k 20 8 /')
  [ "$short" != "$step" ] || fail "no limit of its own: $step"
  : > "$LOG"; : > "$PIDS"
  printf "%s\n" "$short" > "$tmp/step.sh"; bash -e "$tmp/step.sh" >"$tmp/step.log" 2>&1; rc=$?
  out=$(left); [[ $rc -eq 124 && -s $PIDS && -z $out ]] || fail "at its limit rc=$rc, left:$out ($step) $(tail -n 3 "$tmp/step.log")"
done
# Each step limit is above its leg's limit, and the job's above their sum.
awk '/^  live:/{on=1} /^  whisper:/{on=0} on && $1=="timeout-minutes:"{if(!job)job=$2; else{t=$2; sum+=$2}}
  on && /run: exec timeout/{m=$0; sub(/.*-k [0-9]+ /,"",m); if(t<m+2)bad=1} END{exit bad || job<sum+5}' \
  .github/workflows/live.yml || fail "live.yml: a step or job limit is too tight"
# The check step: an unknown leg is red, a one-leg run says ONE LEG in its summary.
printf '#!/usr/bin/env bash\nexit 0\n' > "$tmp/bin/apr"
check=$(awk '/id: check/{c=1} c && /run: \|/{r=1; next} r && /^      [-#]/{exit} r' .github/workflows/live.yml)
for leg in bogus apr all; do
  : > "$tmp/summary"
  out=$(LEG=$leg HOME=$tmp GITHUB_PATH=$tmp/path GITHUB_STEP_SUMMARY=$tmp/summary bash -e -c "$check" 2>&1); rc=$?
  case $leg in
    bogus) [ "$rc" -ne 0 ] ;;
    apr) [ "$rc" -eq 0 ] && grep -q 'ONE LEG (apr)' "$tmp/summary" ;;
    all) [ "$rc" -eq 0 ] && [ ! -s "$tmp/summary" ] ;;
  esac || fail "check step with leg $leg: rc=$rc: $out"
done
echo "live-suite leg falsifier: OK (3 runtime legs, together, whole suite, unknown leg, 4 cut legs, limits, check step)"
