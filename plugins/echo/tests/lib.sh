# shellcheck shell=bash
# Shared by the tests: a temporary copy of the plugin with stub providers and a
# fake `claude`, so no test starts a server or touches the real configuration.
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP/home" RAN="$TMP/ran"
P="$TMP/plugin"
mkdir -p "$HOME" "$P/providers" "$TMP/bin"
cp -R "$SRC/scripts" "$P/scripts"

stub_provider() { # directory
    mkdir -p "$1"
    printf '#!/bin/bash\necho "running 1"\necho "$0" >> "$RAN"\n' > "$1/health.sh"
    cp "$1/health.sh" "$1/stop.sh"
    cp "$1/health.sh" "$1/clean.sh"
    chmod +x "$1"/*.sh
}
stub_provider "$P/providers/sensevoice"
stub_provider "$P/providers/qwen3-tts"

# Fake `claude`: nothing is configured, and add-json writes what it was given.
cat > "$TMP/bin/claude" <<'EOF'
#!/bin/bash
[ "$2" = add-json ] && { echo "$4" > "$HOME/mcp-added.json"; exit 0; }
exit 1
EOF
chmod +x "$TMP/bin/claude"
export PATH="$TMP/bin:$PATH"

fail=0
check() { # description, command...
    local d="$1"; shift
    if "$@"; then echo "ok   $d"; else echo "FAIL $d"; fail=1; fi
}
not() { ! "$@"; }
