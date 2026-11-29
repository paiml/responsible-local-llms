#!/usr/bin/env bash
# Run lesson 3 (quantize) from the demo repo. cargo is found at run time from $HOME,
# so the recorded session needs no machine path in its environment.
set -eu
export PATH="$HOME/.cargo/bin:$PATH"
cd "$(dirname "$0")/.."
exec cargo run -q -p ch1-sovereign --bin lesson3_quantize "$@"
