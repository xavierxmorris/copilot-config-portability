---
name: Global defaults
description: Personal cross-repository conventions
applyTo: "**"
---

# Personal defaults

- Never commit credentials, tokens, or secrets.
- Make focused changes; preserve unrelated work.
- Run the smallest relevant test after modifying code.
- Never rewrite git history unless explicitly asked.
- Prefer explicit types over inference in public APIs.

<!--
  `applyTo` is a no-op for Copilot CLI and the Copilot App (both apply user
  instructions unconditionally — verified 2026-08-25) but is load-bearing for
  VS Code, which will NOT auto-apply instructions when `applyTo` is absent.
  Keep it: it costs nothing on two surfaces and silently disables the
  instructions on the third.

  Prefer this location over ~/.copilot/copilot-instructions.md. Both are read
  by CLI and the App, but only this one is read by VS Code.
-->
