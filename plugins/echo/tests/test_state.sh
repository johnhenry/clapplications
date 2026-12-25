#!/bin/bash
# state.sh passes values as data: nothing in them is run as Python.
set -u
source "$(dirname "$0")/lib.sh"

# Run one state.sh function in the temporary plugin. $0 is what state.sh uses
# to find the plugin.
state() { bash -c 'source "$(dirname "$0")/state.sh"; "$@"' "$P/scripts/up.sh" "$@"; }
is() { [ "$1" = "$2" ] || { echo "     got: $1"; return 1; }; }

EVIL="x'] = 1; open('$TMP/pwned', 'w'); state['y"

state set_server "$EVIL" 12 2022 running > /dev/null 2>&1
check "set_server: a quote in the name is data" [ ! -e "$TMP/pwned" ]
check "set_server: the name is stored as given" is "$(state get_server "$EVIL")" '{"pid": 12, "port": 2022, "status": "running"}'
check "set_server: a pid that is code is refused" not state set_server a "open('$TMP/pwned','w')" 1 running 2> /dev/null
check "set_server: ... and is not run" [ ! -e "$TMP/pwned" ]
state remove_server "$EVIL"
check "remove_server: removes it" is "$(state get_server "$EVIL")" "{}"

state set_server sensevoice 7 2022 running
check "get_running_servers" is "$(state get_running_servers)" sensevoice

state set_model qwen3-tts True 3GB "/models/it's here"
check "set_model: a path with a quote works" is "$(state has_model qwen3-tts)" True
check "has_model: unknown model" is "$(state has_model other)" False

state set_provider stt sensevoice
check "set_provider, get_provider" is "$(state get_provider stt)" sensevoice
check "no temporary files left" [ -z "$(find "$P" -maxdepth 1 -name '.state-*')" ]

# A plugin folder with a quote in its path
mv "$P" "$TMP/it's here"; P="$TMP/it's here"
check "a quote in the plugin path works" is "$(state get_provider tts)" qwen3-tts

echo "not json" > "$P/state.json"
check "a damaged state.json reads as empty" is "$(state get_provider stt)" ""

exit $fail
