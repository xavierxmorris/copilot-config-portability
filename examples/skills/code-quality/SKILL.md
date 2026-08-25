---
name: code-quality
description: Reviews code for correctness, security, tests, and maintainability. Use when asked to review code or check quality.
---

# Code quality review

1. Inspect the complete change and its relevant callers.
2. Prioritize correctness and security defects over style.
3. Check whether behavior changes require new or updated tests.
4. Provide concrete file and line references.
5. Report only actionable findings — skip praise and summary padding.

<!--
  Constraints (both fields required):
    name        lowercase letters, numbers, hyphens only; max 64 chars;
                MUST match the parent directory name exactly.
                Invalid characters cause SILENT load failure.
    description max 1024 chars; state what it does AND when to use it.

  Do not add namespace prefixes like "myorg/skillname" — plugins add their
  own prefix automatically.

  Skills are the most portable customization: documented for Copilot CLI,
  the Copilot App, and VS Code.
-->
