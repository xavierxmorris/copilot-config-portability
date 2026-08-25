# Hook portability findings

Empirical test of whether user-level hooks in `~/.copilot/hooks/` are shared
between GitHub Copilot CLI and the GitHub Copilot App, and whether a single hook
file can serve CLI, App, and VS Code.

| Item | Value |
| --- | --- |
| Date tested | 2026-08-25 |
| OS | Windows |
| Copilot App | 1.0.80 |
| Copilot CLI | 1.0.81-9 |
| VS Code | 1.134.0 |

## Motivation

GitHub's [hooks reference](https://docs.github.com/en/copilot/reference/hooks-reference)
states hooks are supported in two surfaces: **Copilot CLI** and **Copilot cloud
agent**. The App is not listed. The
[hooks concept page](https://docs.github.com/en/copilot/concepts/agents/hooks)
further scopes the home directory location to the CLI:

> Copilot CLI also supports personal hooks that you store in your home directory
> at `~/.copilot/hooks/*.json`. These apply whenever you use Copilot CLI.

Read literally, personal hooks should not affect the App. That reading turns out
to be wrong in practice.

## Why the docs and the behavior disagree

The App ships its own copy of the CLI runtime and runs it as a child process.

| Surface | Binary |
| --- | --- |
| App shell | `%LOCALAPPDATA%\Programs\GitHub Copilot\github.exe` |
| App agent runtime | `%LOCALAPPDATA%\github-copilot-sdk\cli\1.0.80\copilot.exe` |
| Standalone CLI | `%LOCALAPPDATA%\Microsoft\WinGet\Packages\GitHub.Copilot_*\copilot.exe` |

Observed process ancestry inside a real App session:

```
pwsh.exe <- copilot.exe <- agency.exe <- github.exe
```

The App is the CLI runtime behind a GUI, so it inherits the CLI's hook discovery.
The docs omit the App because they describe products, not because the App skips
`~/.copilot/hooks/`.

> Note the two runtimes are separately versioned. The App was on `1.0.80` while
> the standalone CLI was on `1.0.81-9`. Behavior can drift between them — see the
> `toolArgs` discrepancy below.

## Method

1. Wrote probe hooks to `~/.copilot/hooks/` registering both dialects on
   `sessionStart`/`SessionStart` and `preToolUse`/`PreToolUse`.
2. Each hook invoked a PowerShell script that recorded its own process ancestry,
   the resolving `copilot.exe` image path, and the raw stdin payload.
3. Distinguished surfaces by **runtime image path**, not by ancestry, because
   launching the CLI from inside an App-hosted shell inherits `github.exe` as an
   ancestor and produces a false positive.
4. Ran a standalone CLI session and a genuine App session, then compared.
5. Separately tested whether a `deny` decision actually blocks execution.

## Result 1 — all five hooks fired in both surfaces

| Hook registration | Standalone CLI | App session |
| --- | :---: | :---: |
| `sessionStart` (camel, absolute path) | ✅ | ✅ |
| `sessionStart` (camel, `$env:USERPROFILE`) | ✅ | ✅ |
| `SessionStart` (Pascal, `command`, no `version`) | ✅ | ✅ |
| `preToolUse` (camel, `powershell` field) | ✅ | ✅ |
| `PreToolUse` (Pascal, `command`, no `version`) | ✅ | ✅ |

The App session resolved to `...\github-copilot-sdk\cli\1.0.80\copilot.exe` with
ancestry `pwsh.exe <- copilot.exe <- agency.exe <- github.exe`, confirming a real
App session rather than a nested CLI.

Two incidental confirmations:

- `$env:USERPROFILE` **does** expand inside the `powershell` field. Only
  `cmd.exe`-style `%USERPROFILE%` fails.
- `sessionStart` **command** hooks fire in non-interactive `-p` prompt mode. Only
  `prompt`-*type* hooks are restricted to new interactive sessions.

## Result 2 — deny actually enforces, in both surfaces

A `preToolUse` hook returning:

```json
{ "permissionDecision": "deny", "permissionDecisionReason": "..." }
```

blocked the tool call in both surfaces.

Standalone CLI, launched **with `--allow-all-tools`**:

```
Denied by preToolUse hook: Blocked by personal guardrail: FORBIDDEN_TOKEN is not allowed.
```

App session:

```
Denied by preToolUse hook: Blocked by personal guardrail: FORBIDDEN_TOKEN is not allowed.
```

The CLI case is the important one: the hook **overrode blanket auto-approval**.
That is the core argument for using hooks rather than instructions — instructions
are guidance the model may deviate from, hooks are deterministic.

### Methodology warning

The first App deny attempt failed for a reason unrelated to hooks: the model
**refused the prompt** as a suspicious instruction, so no tool call was ever
made, so the hook had nothing to block. Model refusal is not hook enforcement.
Re-running with a neutral trigger word (`pineapple`) produced a clean result.

If you test this yourself, use an innocuous trigger word.

## Result 3 — one file works, but payloads differ sharply

A single file written in the **VS Code / PascalCase dialect** — PascalCase event
names, **no `version` key**, `command` as cross-platform fallback, `timeout` as
the alias — loaded and executed correctly in the CLI. So the "you must maintain
two files" concern is unfounded.

The real trap is the **payload delivered to your script**. Both dialects fired
for the identical tool call and delivered materially different JSON:

| Field | `PreToolUse` (Pascal) | `preToolUse` (camel) |
| --- | --- | --- |
| Event name | `hook_event_name` | *(absent)* |
| Session | `session_id` | `sessionId` |
| Timestamp | ISO 8601 string | epoch milliseconds |
| Working dir | `cwd` | `cwd` |
| **Tool name** | `tool_name` = **`"Bash"`** | `toolName` = **`"powershell"`** |
| Tool args | `tool_input` | `toolArgs` |

Raw payloads for one `echo` call:

```json
// PreToolUse (Pascal)
{"hook_event_name":"PreToolUse","session_id":"...","timestamp":"2026-08-25T07:11:43.612Z",
 "cwd":"...","tool_name":"Bash","tool_input":{"command":"echo PROBE_CLI_RUN","description":"..."}}
```

```json
// preToolUse (camel)
{"sessionId":"...","timestamp":1787641903612,"cwd":"...",
 "toolName":"powershell","toolArgs":{"command":"echo PROBE_CLI_RUN","description":"..."}}
```

### Two failure modes this creates

1. **The same shell tool is named `Bash` in one dialect and `powershell` in the
   other.** An allowlist or denylist keyed on tool name silently matches nothing
   if written against the wrong dialect. It fails **open** — the guardrail
   appears installed and enforces nothing.

2. **`toolArgs` was an object on CLI `1.0.81-9` but a JSON-encoded string on App
   `1.0.80`.** So `$payload.toolArgs.command` works on one runtime and returns
   null on the other. `tool_input` was an object on both, making PascalCase the
   more stable target — but parse defensively regardless.

See [`examples/hooks/guard.ps1`](../examples/hooks/guard.ps1) for a parser that
handles every observed shape.

## Recommendation

- Write hooks in the **PascalCase dialect**, one file, at `~/.copilot/hooks/`.
- Parse **defensively**: accept `tool_input` or `toolArgs`, object or JSON string.
- **Never** key security logic on tool name alone; inspect the command string.
- Register `~/.copilot/hooks` in VS Code's `chat.hookFilesLocations` — it is not
  in the documented default.
- Emit **exactly one** JSON object on stdout. Two concatenate into invalid JSON
  and are ignored, which fails open.

## Not tested

These remain documented-but-unverified here:

- **Policy hooks** (`C:\ProgramData\GitHub\Copilot\policy.d\`, or
  `/etc/github-copilot/policy.d/`, or `HKLM\Software\Policies\GitHub\Copilot`).
  Documented as loading before all other hooks, not disableable by
  `disableAllHooks`, and requiring elevated privileges. **This — not
  `~/.copilot/hooks/` — is the real enforcement mechanism**, since a user can
  simply delete their own personal hooks.
- **Timeout fail-open.** Docs indicate `preToolUse` hooks fail *closed* on crash
  or non-zero exit but fail *open* on timeout, including for admin policy hooks.
  If you are building a security gate, that is the gap to design around.
- **Plugin-contributed hooks in the App.** Largely moot given user-level hooks
  reach the App directly.
- **App consumption of `~/.copilot/instructions/`.** Now **verified** — see
  [instruction-portability-findings.md](instruction-portability-findings.md).
  Both `~/.copilot/instructions/*.instructions.md` and
  `~/.copilot/copilot-instructions.md` are loaded by the App, with or without
  `applyTo`, despite the App docs mentioning neither.

## What is documented to flow CLI → App

From [Customizing the GitHub Copilot app](https://docs.github.com/en/copilot/how-tos/github-copilot-app/customize-github-copilot-app):

- Skills — "Any skills configured for your repositories or Copilot CLI are
  automatically available in the GitHub Copilot app."
- MCP servers — "Any MCP servers configured for your repositories or Copilot CLI
  are automatically available in the GitHub Copilot app."

Instructions notably do **not** get that sentence; the App routes global
instructions through app settings → General. Despite that omission, the App
**does** load both user-level instruction files — see
[instruction-portability-findings.md](instruction-portability-findings.md).

## Sources

| Topic | URL |
| --- | --- |
| Hooks reference | https://docs.github.com/en/copilot/reference/hooks-reference |
| Hooks concept | https://docs.github.com/en/copilot/concepts/agents/hooks |
| App customization | https://docs.github.com/en/copilot/how-tos/github-copilot-app/customize-github-copilot-app |
| Agent skills | https://docs.github.com/en/copilot/concepts/agents/about-agent-skills |
| Custom agents config | https://docs.github.com/en/copilot/reference/custom-agents-configuration |
| CLI instructions | https://docs.github.com/en/copilot/how-tos/copilot-cli/customize-copilot/add-custom-instructions |
| CLI MCP | https://docs.github.com/en/copilot/how-tos/copilot-cli/customize-copilot/add-mcp-servers |
| VS Code hooks | https://code.visualstudio.com/docs/agent-customization/hooks |
| VS Code MCP | https://code.visualstudio.com/docs/agent-customization/mcp-servers |
| VS Code agent skills | https://code.visualstudio.com/docs/agent-customization/agent-skills |

Docs fetched 2026-08-25; neither site exposes a machine-readable page-updated
date, so treat these as as-fetched rather than dated snapshots.
