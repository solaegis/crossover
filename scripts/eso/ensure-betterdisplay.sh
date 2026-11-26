#!/usr/bin/env bash
# Start BetterDisplay if installed and not running (task eso:start / g95nc-mode).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

# shellcheck source=../../lib/log.sh
source "${REPO_ROOT}/lib/log.sh"
# shellcheck source=../../lib/eso_runtime.sh
source "${REPO_ROOT}/lib/eso_runtime.sh"

eso_ensure_betterdisplay
