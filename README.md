# Copilot Config Portability

How to share hooks, skills, instructions, agents, and MCP config across
**GitHub Copilot App**, **Copilot CLI**, and **VS Code** — with the parts that
actually work separated from the parts that only look like they work.

Findings are **empirically tested**, not inferred from documentation. See
[`docs/hook-portability-findings.md`](docs/hook-portability-findings.md) for the
test method and raw evidence.

> Tested 2026-08-25 on Windows: Copilot App `1.0.80`, Copilot CLI `1.0.81-9`, VS Code `1.134.0`.

## TL;DR

- **User-level hooks in `~/.copilot/hooks/` fire *and enforce* in both Copilot CLI
  and the Copilot App**, even though GitHub's docs list hooks as CLI + cloud agent
  only. The App embeds the CLI runtime, so it inherits hook loading.
- **One hook file can serve CLI, App, and VS Code** — if you write it in the
  PascalCase dialect. The CLI accepts both dialects natively.
- **The real portability trap is not the config file, it is the payload your
  script parses.** The two dialects disagree on field names *and* on the value of
  the tool name for the very same tool call.
- **Personal hooks are not enforcement.** A user can delete them. For real
  enforcement use policy hooks (admin) or repository CI.

## The golden path

Write hooks once, in the PascalCase dialect, and parse defensively.

```
~/.copilot/
├── hooks/
│   ├── guardrails.json          # PascalCase — loads in CLI, App, and VS Code
│   └── guard.ps1                # parse defensively, see examples/hooks
├── instructions/
│   └── global.instructions.md   # CLI + VS Code (App: unverified)
├── agents/
│   └── reviewer.agent.md        # CLI + App + VS Code
├── skills/
│   └── code-quality/SKILL.md    # CLI + App + VS Code (documented)
└── mcp-config.json              # CLI + App + VS Code Agent Host
```

Copy [`examples/`](examples/) into `~/.copilot/` to adopt it.

VS Code additionally needs the location registered, because `~/.copilot/hooks`
is **not** in the documented default of `chat.hookFilesLocations`:

```jsonc
// VS Code settings.json
"chat.hookFilesLocations": {
  "~/.copilot/hooks": true
}
```

## What is portable

| Config | CLI | App | VS Code | Notes |
| --- | :---: | :---: | :---: | --- |
| `skills/<name>/SKILL.md` | ✅ | ✅ | ✅ | Documented on all three. Best portability. |
| `agents/*.agent.md` | ✅ | ✅ | ✅ | App support observed, not documented. |
| `hooks/*.json` | ✅ | ✅ | ⚠️ | App observed. VS Code needs opt-in setting + is Preview. |
| `mcp-config.json` | ✅ | ✅ | ⚠️ | VS Code **Agent Host** only, not extension host. |
| `instructions/*.instructions.md` | ✅ | ❓ | ✅ | App consumption unverified. |
| `copilot-instructions.md` | ✅ | ❓ | ❌ | CLI-only. Prefer `instructions/`. |
| `installed-plugins/` | ✅ | ✅ | ⚠️ | Files shared; enable state is per-client. |

Legend: ✅ works · ⚠️ works with caveats · ❓ unverified · ❌ not read

**Nothing above reaches GitHub-hosted cloud agents.** The cloud sandbox ships
without user-level hooks, settings, or installed plugins. Anything needed there
belongs in the repo (`.github/hooks/`, `.github/skills/`).

**Nothing above roams by GitHub account.** It is machine-local. Sync a
secret-free dotfiles repo to use it on multiple machines.

## Repo contents

| Path | What |
| --- | --- |
| [`docs/hook-portability-findings.md`](docs/hook-portability-findings.md) | Test method, raw evidence, dialect reference |
| [`examples/hooks/`](examples/hooks/) | Portable hook config + defensive parser |
| [`examples/skills/`](examples/skills/) | Personal skill template |
| [`examples/agents/`](examples/agents/) | Personal agent template |
| [`examples/instructions/`](examples/instructions/) | Cross-client instructions template |
| [`tools/probe-hooks.ps1`](tools/probe-hooks.ps1) | Reproduce the tests yourself |

## Reproducing

```powershell
# installs probe hooks, prints instructions, does not modify any repo
pwsh -File tools/probe-hooks.ps1 -Install

# after running a CLI session and an App session:
pwsh -File tools/probe-hooks.ps1 -Report

pwsh -File tools/probe-hooks.ps1 -Uninstall
```

## Caveats

- App hook support is an **undocumented implementation detail** of the App
  embedding the CLI runtime. It could change without notice.
- VS Code hooks are **Preview**; format and behavior may change.
- Testing a deny hook via a model prompt can be confounded by the model refusing
  the prompt outright. Model refusal is not hook enforcement — use a neutral
  trigger word.
