<#
    Defensive preToolUse guard for GitHub Copilot CLI / App / VS Code.

    Handles every payload shape observed on 2026-08-25:
      PascalCase dialect : tool_name / tool_input   (tool_input = object)
      camelCase dialect  : toolName / toolArgs      (object on CLI 1.0.81-9,
                                                     JSON string on App 1.0.80)

    Contract:
      - Emit EXACTLY ONE JSON object on stdout, or none.
      - Emitting nothing = fall through to normal permission flow.
      - Two objects concatenate into invalid JSON and are ignored (fails open).
#>

$ErrorActionPreference = 'SilentlyContinue'

$raw = ''
try { $raw = [Console]::In.ReadToEnd() } catch { }
if (-not $raw) { return }

$evt = $null
try { $evt = $raw | ConvertFrom-Json } catch { return }

# --- Extract the command string, whichever dialect/shape we were handed -------
function Get-ToolArgs($e) {
    foreach ($candidate in @($e.tool_input, $e.toolArgs)) {
        if ($null -eq $candidate) { continue }
        # App 1.0.80 delivered toolArgs as a JSON-encoded string
        if ($candidate -is [string]) {
            try { return $candidate | ConvertFrom-Json } catch { continue }
        }
        return $candidate
    }
    return $null
}

$toolArgs = Get-ToolArgs $evt
$command = ''
if ($toolArgs) {
    foreach ($field in @('command', 'cmd', 'script')) {
        if ($toolArgs.$field) { $command = [string]$toolArgs.$field; break }
    }
}

# NOTE: do NOT gate on tool name alone. The same shell tool is reported as
# "Bash" in the PascalCase dialect and "powershell" in the camelCase dialect,
# so a name-keyed allowlist silently matches nothing and fails OPEN.
if (-not $command) { return }

# --- Policy ------------------------------------------------------------------
$denyPatterns = @(
    'rm\s+-rf\s+/',
    'git\s+push\s+.*--force(?!-with-lease)',
    'git\s+reset\s+--hard\s+origin',
    'DROP\s+TABLE',
    'curl\s+[^|]*\|\s*(ba)?sh'
)

foreach ($pattern in $denyPatterns) {
    if ($command -match $pattern) {
        @{
            permissionDecision       = 'deny'
            permissionDecisionReason = "Blocked by personal guardrail: matched /$pattern/"
        } | ConvertTo-Json -Compress | Write-Output
        return
    }
}

# Emit nothing: defer to the normal permission flow.
