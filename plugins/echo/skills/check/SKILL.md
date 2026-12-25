---
name: check
description: "Check that the voice setup is complete, and find out why voice does not work. Use when voice conversations fail."
user-invocable: true
---

Check the voice setup.

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/check.sh" "${CLAUDE_PLUGIN_ROOT}"
```

If a check fails, show the user the command it suggests.
