#!/usr/bin/env bash
# Run lesson 3 (quantize) from the demo repo. The recorded session may start without HOME,
# so it is resolved from the account at run time, with no literal machine path in any file.
set -eu
HOME="${HOME:-$(getent passwd "$(id -un)" | cut -d: -f6)}"
export HOME
export PATH="$HOME/.cargo/bin:$PATH"
cd "$(dirname "$0")/.."
exec cargo run -q -p ch1-sovereign --bin lesson3_quantize "$@"
