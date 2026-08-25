#!/usr/bin/env bash
# Defensive preToolUse guard for GitHub Copilot CLI / App (macOS / Linux).
#
# Handles both payload dialects observed on 2026-08-25:
#   PascalCase : tool_name / tool_input  (object)
#   camelCase  : toolName  / toolArgs    (object OR JSON-encoded string)
#
# Contract: emit EXACTLY ONE JSON object on stdout, or none.
# Requires: jq

set -uo pipefail

RAW="$(cat)"
[ -z "$RAW" ] && exit 0

# tool_input is an object on both runtimes; toolArgs may be an object or a
# JSON-encoded string, so re-parse it when it comes back as a string.
COMMAND="$(
  printf '%s' "$RAW" | jq -r '
    def unwrap:
      if type == "string" then (try fromjson catch {}) else . end;
    ((.tool_input // .toolArgs) | unwrap | .command? // .cmd? // .script? // "")
  ' 2>/dev/null
)"

[ -z "$COMMAND" ] && exit 0

# NOTE: do NOT gate on tool name alone — the same shell tool is reported as
# "Bash" in one dialect and "powershell" in the other, so a name-keyed
# allowlist silently matches nothing and fails OPEN.

DENY_PATTERNS=(
  'rm[[:space:]]+-rf[[:space:]]+/'
  'git[[:space:]]+push[[:space:]].*--force([^-]|$)'
  'git[[:space:]]+reset[[:space:]]+--hard[[:space:]]+origin'
  'DROP[[:space:]]+TABLE'
  'curl[[:space:]][^|]*\|[[:space:]]*(ba)?sh'
)

for pattern in "${DENY_PATTERNS[@]}"; do
  if printf '%s' "$COMMAND" | grep -Eq "$pattern"; then
    jq -nc --arg p "$pattern" '{
      permissionDecision: "deny",
      permissionDecisionReason: ("Blocked by personal guardrail: matched /" + $p + "/")
    }'
    exit 0
  fi
done

# Emit nothing: defer to the normal permission flow.
exit 0
