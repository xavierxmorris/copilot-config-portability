# Instruction portability findings

Empirical test of whether the GitHub Copilot App consumes user-level instruction
files from `~/.copilot/`, and whether the `applyTo` frontmatter key affects
loading.

| Item | Value |
| --- | --- |
| Date tested | 2026-08-25 |
| OS | Windows |
| Copilot App | 1.0.80 |
| Copilot CLI | 1.0.81-9 |

## Motivation

[Customizing the GitHub Copilot app](https://docs.github.com/en/copilot/how-tos/github-copilot-app/customize-github-copilot-app)
explicitly states that skills and MCP servers configured for Copilot CLI are
automatically available in the App. **Instructions get no such sentence.** The
App documents global instructions as set "in the app settings under **General**"
and repository instructions under the Projects section — it never mentions
`~/.copilot/instructions/` or `~/.copilot/copilot-instructions.md`.

That omission is easy to read as "the App does not load these files." Both are
in fact loaded.

## Result 1 — `~/.copilot/copilot-instructions.md` IS loaded by the App

Verified by direct comparison, no test files required.

An existing `~/.copilot/copilot-instructions.md` (2877 bytes, first line
`# Global Copilot instructions`) was compared against the `<custom_instruction>`
block present in a running App session's own system prompt. The contents were a
**byte-for-byte match**, including section headings and bullet wording.

The App therefore reads this file, contrary to the natural reading of the docs.

## Result 2 — `~/.copilot/instructions/*.instructions.md` IS loaded by the App

Instructions are injected into model context rather than executed, so they need
a canary test rather than a process probe.

### Method

`~/.copilot/instructions/` did not previously exist. Two files were created:

| File | Frontmatter | Token |
| --- | --- | --- |
| `canary-applyto.instructions.md` | includes `applyTo: "**"` | `CANARYALPHA7F3A` |
| `canary-noapplyto.instructions.md` | **no** `applyTo` | `CANARYBETA9K2M` |

Each instructed the agent to emit its token when asked to list CANARY tokens.

A **CLI control run** established that the method works at all — if the control
had failed, an App negative result would have been meaningless.

Because session transcripts did not flush to the session store promptly, the App
session was instead asked to **write its answer to a file**, making the result
independent of transcript timing. The prompt explicitly forbade filesystem
search, so the tokens could only come from the model's own context.

### Results

CLI discovery listed all three user instruction sources:

```json
{ "kind": "instruction", "name": "Home copilot-instructions.md",      "scope": "user" }
{ "kind": "instruction", "name": "canary-applyto.instructions.md",    "scope": "user" }
{ "kind": "instruction", "name": "canary-noapplyto.instructions.md",  "scope": "user" }
```

CLI session output:

```
CANARYALPHA7F3A
CANARYBETA9K2M
```

App session file output:

```
CANARYALPHA7F3A
CANARYBETA9K2M
```

| Location | CLI | App |
| --- | :---: | :---: |
| `instructions/*.instructions.md` **with** `applyTo` | ✅ | ✅ |
| `instructions/*.instructions.md` **without** `applyTo` | ✅ | ✅ |
| `copilot-instructions.md` | ✅ | ✅ |

## Result 3 — `applyTo` is optional for CLI and App, required for VS Code

Both canaries loaded in both surfaces regardless of `applyTo`, confirming the
CLI documentation's statement that user instructions apply to all sessions
unconditionally. The App behaves the same way.

VS Code is the outlier. Its documentation states that when `applyTo` is not
specified, "the instructions are not applied automatically." So:

> Keep `applyTo: "**"`. It is a **no-op for CLI and App**, and **load-bearing for
> VS Code**. Omitting it costs nothing on two surfaces and silently disables the
> instructions on the third.

## Recommendation

Use `~/.copilot/instructions/*.instructions.md` as the single personal
instruction location:

- Loaded by CLI ✅, App ✅, and VS Code ✅.
- `~/.copilot/copilot-instructions.md` is loaded by CLI and App but **not by
  VS Code**, so it is strictly less portable.
- Always include `applyTo: "**"` for VS Code compatibility.
- Treat App support as **verified but undocumented** — it is not a contract and
  could change.

## Caveats

- App consumption of both locations is undocumented. It likely follows from the
  App embedding the CLI runtime (see
  [hook findings](hook-portability-findings.md)), and could change without notice.
- Nothing here reaches GitHub-hosted cloud agents, whose sandbox ships without
  user-level configuration.
- Nothing here roams by GitHub account; it is machine-local.
- The App's own settings → General instructions are a separate mechanism and were
  not tested here.

## Sources

| Topic | URL |
| --- | --- |
| App customization | https://docs.github.com/en/copilot/how-tos/github-copilot-app/customize-github-copilot-app |
| CLI custom instructions | https://docs.github.com/en/copilot/how-tos/copilot-cli/customize-copilot/add-custom-instructions |
| Instruction support matrix | https://docs.github.com/en/copilot/reference/custom-instructions-support |
| VS Code custom instructions | https://code.visualstudio.com/docs/agent-customization/custom-instructions |

Docs fetched 2026-08-25.
