#!/bin/bash
# What up.sh does with a voice-mode MCP configuration that already exists.
# Runs on a copy of the plugin with stub providers and a fake `claude`:
# it starts no server and does not touch the real Claude Code configuration.
set -u
SRC="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/plugin/providers/sensevoice" "$TMP/plugin/providers/qwen3-tts" "$TMP/bin"
cp -R "$SRC/scripts" "$TMP/plugin/scripts"
for p in sensevoice qwen3-tts; do
    printf '#!/bin/bash\necho "running 1"\n' > "$TMP/plugin/providers/$p/health.sh"
    chmod +x "$TMP/plugin/providers/$p/health.sh"
done

# Fake `claude mcp get|remove|add-json`: the configuration is the file $CONF.
export CONF="$TMP/conf"
cat > "$TMP/bin/claude" <<'EOF'
#!/bin/bash
case "$2" in
    get) [ -f "$CONF" ] && cat "$CONF" ;;
    remove) rm "$CONF" ;;
    add-json) [ ! -f "$CONF" ] && echo "$4" > "$CONF" ;;
esac
EOF
chmod +x "$TMP/bin/claude"

existing() { # scope, then NAME=value...
    printf 'voice-mode:\n  Scope: %s\n  Type: stdio\n  Command: uvx\n  Args: voice-mode\n  Environment:\n' "$1" > "$CONF"
    shift
    printf '    %s\n' "$@" >> "$CONF"
    printf '\nTo remove this server, run: claude mcp remove voice-mode -s user\n' >> "$CONF"
}
up() { PATH="$TMP/bin:$PATH" "$TMP/plugin/scripts/up.sh" "$TMP/plugin" 2>&1; }

fail=0
check() { # description, command...
    local d="$1"; shift
    if "$@"; then echo "ok   $d"; else echo "FAIL $d"; fail=1; fi
}
plural() { grep -q '"VOICEMODE_TTS_BASE_URLS": "http://127.0.0.1:8004/v1"' "$CONF"; }
unchanged() { cmp -s "$CONF" "$TMP/before"; }
says() { [[ "$out" == *"$1"* ]]; }

rm -f "$CONF"; out="$(up)"
check "no configuration: written" plural
check "no configuration: asks for a restart" says "RESTART REQUIRED"

STT=http://127.0.0.1:2022/v1 TTS=http://127.0.0.1:8004/v1
existing "User config" "VOICEMODE_STT_BASE_URL=$STT" "VOICEMODE_TTS_BASE_URL=$TTS"; out="$(up)"
check "written by an earlier version: replaced" plural
check "written by an earlier version: asks for a restart" says "RESTART REQUIRED"

existing "User config" "VOICEMODE_STT_BASE_URLS=$STT" "VOICEMODE_TTS_BASE_URLS=$TTS"; cp "$CONF" "$TMP/before"; out="$(up)"
check "current: kept" unchanged
check "current: no warning" says "already configured"

existing "User config" "VOICEMODE_STT_BASE_URL=$STT" "VOICEMODE_TTS_BASE_URL=$TTS" "OPENAI_API_KEY=[REDACTED]"; cp "$CONF" "$TMP/before"; out="$(up)"
check "has the user's own variables: kept" unchanged
check "has the user's own variables: warns" says "VOICEMODE_TTS_BASE_URLS=http"

existing "User config" "VOICEMODE_TTS_BASE_URLS=http://127.0.0.1:8880/v1"; cp "$CONF" "$TMP/before"; out="$(up)"
check "points at Kokoro on purpose: kept" unchanged
check "points at Kokoro on purpose: warns" says "not for the TTS server"

exit $fail
