#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GEN="$SCRIPT_DIR/../generate_media_file.sh"

# -h should exit successfully
"$GEN" -h > /dev/null 2>&1

# --help should also exit successfully
"$GEN" --help > /dev/null 2>&1

# No args is an error and must exit non-zero
if "$GEN" > /dev/null 2>&1; then
    echo "FAIL: expected nonzero exit for no args"
    exit 1
fi

