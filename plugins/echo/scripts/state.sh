#!/bin/bash
# State management helpers for echo plugin

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_DIR="$(dirname "$SCRIPT_DIR")"
STATE_FILE="$PLUGIN_DIR/state.json"

# All JSON work happens in state.py. Values are passed as arguments, never
# placed inside Python code.
run_state() {
    init_state
    python3 "$(dirname "${BASH_SOURCE[0]}")/state.py" "$STATE_FILE" "$@"
}

# Initialize state file if it doesn't exist
init_state() {
    if [ ! -f "$STATE_FILE" ]; then
        cat > "$STATE_FILE" << 'EOF'
{
  "version": "2.0.0",
  "providers": {
    "stt": "sensevoice",
    "tts": "qwen3-tts"
  },
  "servers": {},
  "models": {}
}
EOF
    fi
}

# Providers this plugin ships. A provider name becomes a path under providers/,
# so only these names are accepted, from the command line and from state.json.
default_provider() {
    case "$1" in
        stt) echo "sensevoice" ;;
        tts) echo "qwen3-tts" ;;
    esac
}

# Is $2 a known provider for type $1 (stt or tts)?
is_known_provider() {
    case "$1:$2" in
        stt:sensevoice|tts:qwen3-tts) return 0 ;;
        *) return 1 ;;
    esac
}

# Get current provider for a type (stt or tts). A name in state.json that is
# not a known provider is ignored, with a warning, in favor of the default.
get_provider() {
    local type="$1"
    local provider
    provider="$(read_provider "$type")"
    if [ -n "$provider" ] && ! is_known_provider "$type" "$provider"; then
        echo "⚠️  Ignoring unknown $type provider in state.json" >&2
        provider="$(default_provider "$type")"
    fi
    echo "$provider"
}

read_provider() { # type
    run_state get_provider "$1" 2>/dev/null || echo ""
}

# Set provider for a type
set_provider() {
    local type="$1"
    local provider="$2"
    if ! is_known_provider "$type" "$provider"; then
        echo "❌ Unknown $type provider: $provider" >&2
        return 1
    fi
    run_state set_provider "$type" "$provider" || { echo "Failed to update state"; return 1; }
}

# Get server info
get_server() { # provider
    run_state get_server "$1" 2>/dev/null || echo "{}"
}

# Set server info
set_server() { # provider, pid, port, status
    run_state set_server "$1" "$2" "$3" "$4"
}

# Remove server info
remove_server() { # provider
    run_state remove_server "$1"
}

# Get all running servers
get_running_servers() {
    run_state get_running_servers
}

# Set model info
set_model() { # provider, downloaded (True or False), size, path
    run_state set_model "$1" "$2" "$3" "$4"
}

# Check if model is downloaded
has_model() { # provider
    run_state has_model "$1"
}
