#!/bin/bash
# Every documented /echo: command has a skill, and its script exists.
set -u
source "$(dirname "$0")/lib.sh"

for name in up down status check clean; do
    file="$SRC/skills/$name/SKILL.md"
    check "$name: skill exists" [ -f "$file" ]
    check "$name: named after its folder" grep -qx "name: $name" "$file"
    check "$name: runs its script" grep -qF "\${CLAUDE_PLUGIN_ROOT}/scripts/$name.sh" "$file"
    check "$name: script can run" [ -x "$SRC/scripts/$name.sh" ]
done

exit $fail
