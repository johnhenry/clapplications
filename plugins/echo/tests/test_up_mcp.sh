#!/bin/bash
# What up.sh does with a voice-mode MCP configuration that already exists.
set -u
source "$(dirname "$0")/lib.sh"
unset CLAUDE_CONFIG_DIR

# Fake `claude mcp get|remove|add-json` on $HOME/.claude.json. $FAIL_ADD: how
# many add-json calls fail. $FAIL_REMOVE: remove fails.
CONF="$HOME/.claude.json"
cat > "$TMP/bin/claude" <<'EOF'
#!/usr/bin/env python3
import json, os, sys
path = os.path.join(os.environ.get("CLAUDE_CONFIG_DIR", os.environ["HOME"]), ".claude.json")
config = json.load(open(path)) if os.path.exists(path) else {}
servers = config.setdefault("mcpServers", {})
action = sys.argv[2]
if action == "get":
    s = servers.get("voice-mode") or sys.exit(1)
    print("voice-mode:\n  Scope: %s\n  Type: stdio\n  Command: %s\n  Args: %s\n  Environment:"
          % (os.environ.get("SCOPE", "User config"), s["command"], " ".join(s["args"])))
    for pair in s.get("env", {}).items():
        print("    %s=%s" % pair)
    sys.exit()
if action == "remove":
    if os.environ.get("FAIL_REMOVE"):
        sys.exit(1)
    del servers["voice-mode"]
elif action == "add-json":
    count = os.environ["HOME"] + "/adds"
    n = int(open(count).read()) if os.path.exists(count) else 0
    open(count, "w").write(str(n + 1))
    if n < int(os.environ.get("FAIL_ADD", 0)) or "voice-mode" in servers:
        sys.exit(1)
    servers["voice-mode"] = json.loads(sys.argv[4])
json.dump(config, open(path, "w"))
EOF

OLD='{"type":"stdio","command":"uvx","args":["voice-mode"],"env":{"VOICEMODE_STT_BASE_URL":"http://127.0.0.1:2022/v1","VOICEMODE_TTS_BASE_URL":"http://127.0.0.1:8004/v1"}}'
run() { # entry
    printf '{"mcpServers":{"voice-mode":%s,"other":{"command":"x","args":[]}}}' "$1" > "$CONF"
    cp "$CONF" "$TMP/before"
    rm -f "$HOME/adds"
    out="$("$P/scripts/up.sh" "$P" 2>&1)"
}
plural() { grep -q '"VOICEMODE_TTS_BASE_URLS": "http://127.0.0.1:8004/v1"' "$CONF"; }
unchanged() { cmp -s "$CONF" "$TMP/before"; }
same_entries() {
    python3 -c 'import json,sys; a,b=(json.load(open(p)) for p in sys.argv[1:]); sys.exit(a!=b)' "$CONF" "$TMP/before"
}
says() { [[ "$out" == *"$1"* ]]; }

out="$("$P/scripts/up.sh" "$P" 2>&1)"
check "no configuration: written" plural
check "no configuration: asks for a restart" says "RESTART REQUIRED"

run "$OLD"
check "written by an earlier version: replaced" plural
check "written by an earlier version: other servers stay" grep -q '"other"' "$CONF"
check "written by an earlier version: prints the old one" says "$OLD"
check "written by an earlier version: asks for a restart" says "RESTART REQUIRED"

export CLAUDE_CONFIG_DIR="$TMP/elsewhere"; mkdir "$CLAUDE_CONFIG_DIR"
CONF="$CLAUDE_CONFIG_DIR/.claude.json" run "$OLD"
check "other configuration folder: replaced there" grep -q BASE_URLS "$CLAUDE_CONFIG_DIR/.claude.json"
unset CLAUDE_CONFIG_DIR

FAIL_ADD=1 run "$OLD"
check "adding fails: the old one is back" same_entries
check "adding fails: says so" says "put back"
check "adding fails: no restart notice" not says "RESTART REQUIRED"
FAIL_ADD=2 run "$OLD"
check "adding and restoring fail: says how to restore" says "claude mcp add-json voice-mode '$OLD' --scope user"
FAIL_REMOVE=1 run "$OLD"
check "removing fails: kept" unchanged

run "$(sed 's/BASE_URL"/BASE_URLS"/g' <<< "$OLD")"
check "current: kept" unchanged
check "current: no warning" says "already configured"

# Anything the plugin did not write itself is kept, with a warning.
kept() { # description, entry
    run "$2"
    check "$1: kept" unchanged
    check "$1: warns" says "VOICEMODE_TTS_BASE_URLS=http"
}
change() { python3 -c 'import json,sys; c=json.loads(sys.argv[1]); exec(sys.argv[2]); print(json.dumps(c))' "$OLD" "$1"; }
kept "extra variable" "$(change 'c["env"]["OPENAI_API_KEY"]="test"')"
kept "own STT address" "$(change 'c["env"]["VOICEMODE_STT_BASE_URL"]="http://10.0.0.5:2022/v1"')"
kept "own TTS address" "$(change 'c["env"]["VOICEMODE_TTS_BASE_URL"]="http://127.0.0.1:9000/v1"')"
check "own TTS address: names the singular variables" says "add an S"
kept "own version" "$(change 'c["args"]=["voice-mode==8.0.0"]')"
kept "own arguments" "$(change 'c["args"]=["--from","./voice-mode","voice-mode"]')"
kept "two words in one argument" "$(change 'c["args"]=["--refresh voice-mode"]')"
kept "own command" "$(change 'c["command"]="/opt/bin/uvx"')"
kept "own setting" "$(change 'c["timeout"]=60000')"
kept "one variable missing" "$(change 'del c["env"]["VOICEMODE_STT_BASE_URL"]')"
kept "Kokoro on purpose" "$(change 'c["env"]={"VOICEMODE_TTS_BASE_URLS":"http://127.0.0.1:8880/v1"}')"
SCOPE="Project config" kept "another scope is in use" "$OLD"

exit $fail
