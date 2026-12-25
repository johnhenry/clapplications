---
name: up
description: "Start the local voice services (speech-to-text and text-to-speech) and set up the voice-mode MCP server. Use when the user asks to start or turn on voice services."
argument-hint: "[stt=sensevoice] [tts=qwen3-tts]"
user-invocable: true
---

Start the voice services. Installs them first if needed, which can take several minutes.

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/up.sh" "${CLAUDE_PLUGIN_ROOT}" $ARGUMENTS
```

Show the output. If it says a restart is required, tell the user.
