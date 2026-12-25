---
name: clean
description: "Remove installed voice servers, downloaded voice models, or both. Use only when the user asks to remove them."
argument-hint: "servers|models|all"
user-invocable: true
---

Remove installed voice components. Without an argument, this removes the servers and keeps the models.

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/clean.sh" "${CLAUDE_PLUGIN_ROOT}" $ARGUMENTS
```
