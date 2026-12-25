#!/bin/bash
# Provider names are checked against the known providers before they are used.
set -u
source "$(dirname "$0")/lib.sh"

# A directory outside providers/ that a traversing name would reach.
stub_provider "$P/outside"

for bad in 'stt=../outside' 'tts=../outside' 'stt=' 'tts=sensevoice' 'stt=nope'; do
    rm -f "$RAN" "$P/state.json"
    out="$("$P/scripts/up.sh" "$P" "$bad" 2>&1)"; code=$?
    check "up $bad: fails" [ "$code" -ne 0 ]
    check "up $bad: says the provider is unknown" grep -q "Unknown" <<< "$out"
    check "up $bad: runs nothing" [ ! -e "$RAN" ]
    check "up $bad: is not saved" not grep -qE 'outside|nope|"stt": ""|"tts": "sensevoice"' "$P/state.json"
done

rm -f "$P/state.json"
out="$("$P/scripts/up.sh" "$P" stt=sensevoice tts=qwen3-tts 2>&1)"; code=$?
check "up with the known providers: works" [ "$code" -eq 0 ]

# A name that is already in state.json is not used either.
for script in up down status check clean; do
    rm -f "$RAN"
    echo '{"providers": {"stt": "../outside", "tts": "../outside"}, "servers": {}, "models": {}}' > "$P/state.json"
    "$P/scripts/$script.sh" "$P" > /dev/null 2>&1
    check "$script with a bad name in state.json: stays in providers/" not grep -q outside "$RAN"
    check "$script with a bad name in state.json: uses the default" grep -q providers/sensevoice/ "$RAN"
done

exit $fail
