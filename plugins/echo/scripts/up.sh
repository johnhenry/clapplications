#!/bin/bash

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_DIR="${1:-$(dirname "$SCRIPT_DIR")}"
shift  # Remove plugin dir from args

# Source state management
source "$SCRIPT_DIR/state.sh"

# Parse arguments (stt=sensevoice tts=qwen3-tts)
STT_PROVIDER=$(get_provider "stt")
TTS_PROVIDER=$(get_provider "tts")

for arg in "$@"; do
    case "$arg" in
        stt=*) STT_PROVIDER="${arg#*=}" ;;
        tts=*) TTS_PROVIDER="${arg#*=}" ;;
    esac
done

# Check both names before saving or running anything
if ! is_known_provider "stt" "$STT_PROVIDER"; then
    echo "❌ Unknown STT provider: $STT_PROVIDER (available: $(default_provider stt))"
    exit 1
fi
if ! is_known_provider "tts" "$TTS_PROVIDER"; then
    echo "❌ Unknown TTS provider: $TTS_PROVIDER (available: $(default_provider tts))"
    exit 1
fi

for arg in "$@"; do
    case "$arg" in
        stt=*) set_provider "stt" "$STT_PROVIDER" ;;
        tts=*) set_provider "tts" "$TTS_PROVIDER" ;;
    esac
done

echo "🚀 Starting voice services..."
echo "   STT: $STT_PROVIDER"
echo "   TTS: $TTS_PROVIDER"
echo ""

# Function to ensure provider is installed and started
start_provider() {
    local provider="$1"
    local type="$2"  # stt or tts
    local port="$3"

    local provider_dir="$PLUGIN_DIR/providers/$provider"

    if [ ! -d "$provider_dir" ]; then
        echo "❌ Provider '$provider' not found"
        return 1
    fi

    # Check if already running
    local health_output=$("$provider_dir/health.sh" 2>/dev/null || echo "stopped")
    if [[ "$health_output" =~ ^running ]]; then
        local pid=$(echo "$health_output" | awk '{print $2}')
        echo "⚠️  $provider already running (PID: $pid)"
        return 0
    fi

    # Install if needed
    if [ ! -f "$provider_dir/.installed" ]; then
        echo "📥 Installing $provider..."
        if PORT="$port" "$provider_dir/install.sh"; then
            touch "$provider_dir/.installed"
        else
            echo "❌ Failed to install $provider"
            return 1
        fi
    fi

    # Start server
    echo "▶️  Starting $provider..."
    local pid_output=$(PORT="$port" "$provider_dir/start.sh")
    local exit_code=$?

    if [ $exit_code -eq 0 ]; then
        # Extract PID from output (last line)
        local pid=$(echo "$pid_output" | tail -1 | grep -o '[0-9]\+' | head -1)
        if [ -n "$pid" ]; then
            set_server "$provider" "$pid" "$port" "running"
        fi
        return 0
    else
        echo "❌ Failed to start $provider"
        return 1
    fi
}

# Start STT provider
if ! start_provider "$STT_PROVIDER" "stt" 2022; then
    echo ""
    echo "❌ Failed to start STT provider"
    exit 1
fi

echo ""

# Start TTS provider
if ! start_provider "$TTS_PROVIDER" "tts" 8004; then
    echo ""
    echo "❌ Failed to start TTS provider"
    echo ""
    echo "📋 Check logs: /tmp/qwen3-tts.log"
    exit 1
fi

# Configure voice-mode MCP server
echo "🔧 Configuring voice-mode MCP..."

# Track if MCP configuration status
MCP_NEEDS_RESTART=false

MCP_CONFIG=$(cat <<'EOF'
{
  "type": "stdio",
  "command": "uvx",
  "args": ["voice-mode==9.3.0"],
  "env": {
    "VOICEMODE_STT_BASE_URLS": "http://127.0.0.1:2022/v1",
    "VOICEMODE_TTS_BASE_URLS": "http://127.0.0.1:8004/v1"
  }
}
EOF
)

# Add voice-mode MCP server with environment variables
add_voice_mode() {
    if claude mcp add-json voice-mode "$MCP_CONFIG" --scope user; then
        echo "✓ voice-mode MCP configured"
        MCP_NEEDS_RESTART=true
    else
        echo "⚠️  Failed to configure voice-mode MCP (you may need to configure manually)"
        return 1
    fi
}

# The only entry that earlier versions of this script wrote and that does not
# work: voice-mode does not read the singular names, so it ignores our servers
# and tries Kokoro.
OLD_MCP_CONFIG='{"type":"stdio","command":"uvx","args":["voice-mode"],"env":{"VOICEMODE_STT_BASE_URL":"http://127.0.0.1:2022/v1","VOICEMODE_TTS_BASE_URL":"http://127.0.0.1:8004/v1"}}'

# Is the user's entry that one, with nothing added or changed? Reads the
# configuration file, because `claude mcp get` does not show every setting.
# When in doubt (no file, not readable), the answer is no.
is_old_config() {
    python3 - "${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json" "$OLD_MCP_CONFIG" 2>/dev/null <<'EOF'
import json, sys
with open(sys.argv[1], encoding="utf-8") as f:
    entry = json.load(f)["mcpServers"]["voice-mode"]
sys.exit(entry != json.loads(sys.argv[2]))
EOF
}

# Never leave the user without an entry: print it first, put it back on failure.
replace_old_config() {
    echo "🔁 Replacing the voice-mode configuration of an earlier version (it did not reach the TTS server)."
    echo "   The old one was: $OLD_MCP_CONFIG"
    if ! claude mcp remove voice-mode --scope user; then
        echo "⚠️  Could not remove the old voice-mode configuration"
    elif ! add_voice_mode; then
        if claude mcp add-json voice-mode "$OLD_MCP_CONFIG" --scope user; then
            echo "   The old configuration was put back. Run /echo:up again to retry."
        else
            echo "⚠️  The old configuration could not be put back either. To do it yourself:"
            echo "     claude mcp add-json voice-mode '$OLD_MCP_CONFIG' --scope user"
        fi
    fi
}

# Check if voice-mode is already configured
if mcp_current=$(claude mcp get voice-mode 2>/dev/null); then
    if echo "$mcp_current" | grep -q 'VOICEMODE_TTS_BASE_URLS=.*127\.0\.0\.1:8004'; then
        echo "✓ voice-mode MCP already configured"
        # Even if configured, it might not be loaded if Claude Code hasn't been restarted
        # We'll check this below by trying to detect if the session has access to voice tools
    elif echo "$mcp_current" | grep -q 'Scope: User' && is_old_config; then
        replace_old_config
    else
        # Not written by this plugin, or changed since: leave it alone, but say what will happen.
        echo "⚠️  voice-mode MCP is configured, but not for the TTS server started here."
        echo "   Unless VOICEMODE_TTS_BASE_URLS is set elsewhere, voice-mode tries Kokoro (port 8880) first."
        echo "   To use $TTS_PROVIDER, set this in its environment and restart Claude Code:"
        echo "     VOICEMODE_TTS_BASE_URLS=http://127.0.0.1:8004/v1"
        if echo "$mcp_current" | grep -q 'VOICEMODE_[ST]T[ST]_BASE_URL='; then
            echo "   voice-mode does not read VOICEMODE_STT_BASE_URL and VOICEMODE_TTS_BASE_URL: add an S to the names."
        fi
        echo "   Or start over, without your own settings: claude mcp remove voice-mode, then /echo:up"
    fi
else
    add_voice_mode
fi

echo ""
echo "✅ Voice services ready!"
echo ""

# Always show restart reminder if MCP was just configured OR if we can't verify it's loaded
# Since we can't reliably detect if MCP is loaded in the current session, we show the
# restart reminder whenever MCP is configured but this might be first run
if [ "$MCP_NEEDS_RESTART" = true ]; then
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "⚠️  IMPORTANT: RESTART REQUIRED"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo ""
    echo "   Voice-mode MCP server was just configured."
    echo "   You MUST restart Claude Code for it to load."
    echo ""
    echo "   Steps:"
    echo "   1. Exit Claude Code (type /exit or close the application)"
    echo "   2. Restart Claude Code"
    echo "   3. Ask Claude: \"Let's have a voice conversation\""
    echo ""
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
else
    echo "💡 To start a voice conversation, just ask Claude naturally:"
    echo "   \"Let's have a voice conversation\""
    echo ""
    echo "   Note: If voice tools aren't available, you may need to restart"
    echo "   Claude Code. MCP servers only load on startup."
fi
