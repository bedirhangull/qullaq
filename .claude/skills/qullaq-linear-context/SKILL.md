---
name: qullaq-linear-context
description: Work on how Qullaq connects to Linear and Claude and turns a meeting transcript into per-issue task context — Linear OAuth/personal key, GraphQL queries, comment/issue writing, Claude Code CLI vs API mode, TranscriptChunker and TaskContextExtractor prompts and JSON schemas. Use when changing prompts, schemas, Linear queries, auth, or when analysis results look wrong.
---

# Linear + Claude task context

Files: `Qullaq/Integrations/Linear/*` (`LinearService`), `Qullaq/Integrations/Claude/*` (`ClaudeService`),
`Qullaq/Intelligence/*` (`TranscriptChunker`, `TaskContextExtractor`, `LinearCommentFormatter`,
`TranscriptFormatter`), result types in `Qullaq/Meeting/Models.swift` (`MeetingAnalysis`, `TaskContext`,
`TaskSuggestion`, `LinearIssue`).

## Linear auth

| Mode | Header | Stored in Keychain |
| --- | --- | --- |
| OAuth (PKCE) | `Authorization: Bearer <access_token>` | `linear.accessToken`, `linear.refreshToken`, `linear.tokenExpiry`, optional `linear.clientSecret` |
| Personal API key | `Authorization: <key>` (no `Bearer`) | `linear.personalKey` |

OAuth flow: open `https://linear.app/oauth/authorize?client_id=…&redirect_uri=http://localhost:53682/callback&response_type=code&scope=read,comments:create,issues:create&state=…&code_challenge=…&code_challenge_method=S256`
in the default browser → loopback `NWListener` on 127.0.0.1:53682 receives `?code&state` → POST form to
`https://api.linear.app/oauth/token` (`grant_type=authorization_code`, `code_verifier`) → refresh with
`grant_type=refresh_token` before expiry. Client ID comes from `AppSettings.linearClientID`.

## GraphQL (POST https://api.linear.app/graphql)

- Viewer: `viewer { id name email organization { name } }`, teams via `teams { nodes { id key name } }`.
- Candidates = viewer's active assigned issues + (if `AppSettings.includeAttendeeIssues`) active issues
  assigned to calendar attendees by email:
  `issues(filter: { assignee: { email: { in: $emails } }, state: { type: { nin: ["completed","canceled"] } } })`.
  Dedupe by `id`. Fields: `id identifier title description url priority state { name type } team { id key }
  project { name } assignee { name } labels { nodes { name } }`.
- Writes (only after a user click): `commentCreate(input: { issueId, body })`,
  `issueCreate(input: { teamId, title, description })`.

**Never call `postComment` / `createIssue` from tests or prompt experiments.** Use fixture issues.

## Claude modes (`AppSettings.claudeMode`)

- `.claudeCode`: runs the official CLI with the user's login, prompt on stdin:
  `claude -p --output-format json --model <claudeModel> --effort <claudeEffort> --system-prompt <sys>
   --json-schema <schema> --tools "" --safe-mode --strict-mcp-config --disable-slash-commands --no-session-persistence`
  from a temp working directory. Parse `structured_output` (fallback: `result`). Status from
  `claude auth status` (JSON, `loggedIn`). Without `--safe-mode`/`--strict-mcp-config` one call loads
  the user's whole config (~650k tokens) — keep the flags.
- `.apiKey`: raw `POST https://api.anthropic.com/v1/messages`, headers `x-api-key`,
  `anthropic-version: 2026-10-21`, `anthropic-beta: server-side-fallback-2026-07-01`; body
  `model: claude-opus-5-5`, `max_tokens: 16000`, `output_config: { effort, format: { type: "json_schema", schema } }`,
  `fallbacks: "default"`. Check `stop_reason` (`refusal`, `max_tokens`) before parsing. Opus 5.5 rejects
  `thinking: disabled`, `budget_tokens`, sampling params and forced `tool_choice` — don't send them.
- Schemas: every object `additionalProperties: false`, all keys in `required`, optional values as
  `anyOf [type, null]`; no min/max constraints.

## Analysis pipeline (`TaskContextExtractor.analyze`)

1. `TranscriptChunker.chunks(...)` — lines like `[12:34] Ben: …` / `[12:40] Sara: …`, ~2,500 words
   per chunk at segment boundaries, 2-segment overlap.
2. One chunk → single call with the final `MeetingAnalysis` schema.
3. Several → **map** (parallel, ≤4): per chunk, which candidate issues are discussed + evidence quotes,
   decisions, requirements, open questions, action items, unmatched work → **reduce**: merge per issue,
   write each `TaskContext.summary`, meeting `summary`, `decisions`, `newTaskSuggestions`.
4. Only identifiers from the candidate list may appear; drop anything else after parsing.
   Output language follows the meeting (usually Turkish).

## Testing prompts cheaply

- Unit-test formatting/parsing with fixture JSON in `QullaqTests` — no network.
- For a live prompt check, use a short fixture transcript and fixture issues, Claude Code mode with
  `--model claude-haiku-5-5` (or `--effort low`), from a temp dir, outside the app:
  ```bash
  cd "$(mktemp -d)" && cat transcript.txt | claude -p --output-format json --model claude-haiku-5-5 \
    --tools "" --safe-mode --strict-mcp-config --disable-slash-commands --no-session-persistence \
    --system-prompt "$(cat system.txt)" --json-schema "$(cat schema.json)" | jq '.structured_output'
  ```
  Compare against the default model only once the shape is right. Every run costs quota/money.
- Results look wrong? Check, in order: candidate issues actually fetched (Linear connected, attendee
  emails present), transcript speakers/timestamps sane, chunk count, then the prompt.
