#!/bin/bash
# voice-mode is pinned to one exact version, the same one in both places.
set -u
source "$(dirname "$0")/lib.sh"

pin() { grep -o 'voice-mode==[0-9][0-9.]*' "$1"; }

"$P/scripts/up.sh" "$P" > /dev/null 2>&1
check "mcp.json: exact version" [ -n "$(pin "$SRC/mcp.json")" ]
check "up.sh: configures an exact version" [ -n "$(pin "$HOME/mcp-added.json")" ]
check "both are the same version" [ "$(pin "$SRC/mcp.json")" = "$(pin "$HOME/mcp-added.json")" ]

exit $fail
