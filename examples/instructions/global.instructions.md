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
  `applyTo` is a no-op for Copilot CLI (which applies these to all sessions
  unconditionally) but is load-bearing for VS Code, which will NOT auto-apply
  instructions when `applyTo` is absent. Keep it.

  Prefer this location over ~/.copilot/copilot-instructions.md, which is
  CLI-only and is not read by VS Code.

  App consumption of this path is unverified — mirror anything critical into
  App settings -> General.
-->
