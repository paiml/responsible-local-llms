#!/usr/bin/env bash
# Falsifier for lab/check.sh (the C6 lab gate). Runs the lab check's own self-test: the
# starter must fail on its planted tests, the solution must pass, and every wrong answer
# (tampered tests, a tampered Cargo.toml, a missing test file, a build script, a cargo config
# directory, cargo config in the cargo home or above the grading copy, a 0-test crate) must be
# refused by the check's own message; a compiler wrapper in the environment must not reach cargo.
# It also proves the shasum fallback agrees with sha256sum.
# Runs under `make test` (the `test` step of .github/workflows/ci.yml), so the grader cannot rot
# unnoticed. The host needs `shasum` and a cargo home with no config.toml (the lab image and the
# hosted CI runner both qualify); a host with one fails here, by design, with the path named.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
out=$(mktemp) || exit 1
trap 'rm -f "$out"' EXIT
if ! sh lab/check.sh --self-test > "$out" 2>&1; then
  cat "$out"
  echo "FAIL: lab/check.sh --self-test failed"
  exit 1
fi
cat "$out"
