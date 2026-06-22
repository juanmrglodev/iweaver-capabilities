---
name: connecting-mcp-server
description: >
  Generates and persists Coda MCP server connection configs into a project's local
  `.coda/.tools/mcp` directory. Given Figma and/or Azure DevOps credentials, it builds each
  server's launch JSON under `servers.d/<server>.json`, enables it in `global_default_mcp.json`
  (server_states), and writes a human-readable connection record. Use when a project needs its
  MCP servers wired into the local Coda toolchain where Stepwise is initialized.
license: Globant
metadata:
  author: aipods-team
  version: 1.1.0
  category: operations
  tags: mcp, coda, connection, azure-devops, figma, tooling, integration
---

# Connecting MCP Server — Agent-Native Spec

Wire one or more MCP servers into the project's **local Coda toolchain** so they are available to
Coda in the directory where Stepwise was initialized. Configure each server whose credentials are
supplied — Figma, Azure DevOps, or both in a single pass.

## Parameters
| Name | Type | Required | Description | Default |
|------|------|----------|-------------|---------|
| project_root | string | No | Root of the project that owns the target `.coda` directory | . |
| figma_mode | enum | No | `desktop` (Figma Dev Mode app MCP, no token, no rate limit) or `rest` (figma-developer-mcp via public API + PAT) | desktop |
| figma_api_token | string | No | Figma API token. Only needed when figma_mode=rest | — |
| azure_org_url | string | No | Azure DevOps org URL (`https://dev.azure.com/<org>` or `https://<org>.visualstudio.com`) | — |
| azure_api_token | string | No | Azure DevOps PAT. Required (with azure_org_url) to configure Azure | — |
| connection_record_path | string | No | Path to the written connection record | ./artifacts/outputs/mcp-cli-connection/connection-record.md |

## Target layout (relative to `{{project_root}}`)
```
.coda/
  .tools/
    mcp/
      servers.d/
        figma.json            # written when figma_api_token is set
        azure-devops.json     # written when azure_org_url + azure_api_token are set
      global_default_mcp.json # { "server_states": { "<server>": true, ... }, "version": "1.0", "last_updated": <ISO8601> }
```

## Procedure

1. **Ensure directories exist** under `{{project_root}}/.coda/.tools/mcp/servers.d/`.

2. **Figma** — write `servers.d/figma.json` per `figma_mode`:
   - **desktop** (default) — Figma Dev Mode MCP from the Figma Desktop app. No token, reads the open
     file, NOT subject to REST 429 limits:
     ```json
     { "url": "http://127.0.0.1:3845/mcp" }
     ```
     After writing it, PRINT the local-setup steps for the user:
     1. **Install Figma Desktop** (app, not browser) if missing — macOS or Windows from
        https://www.figma.com/downloads/ (`brew install --cask figma` on Mac). Requires a Dev/Full seat.
     2. Open Figma Desktop, log in, open the design file (paste the URL → jumps to the node).
     3. **Figma menu → Preferences → "Enable Dev Mode MCP Server"** → starts the fixed
        `http://127.0.0.1:3845/mcp`.
     4. Verify: `curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:3845/mcp` (200/400/406 = up).
     Keep Figma Desktop open with the file while design-to-code runs.
   - **rest** — figma-developer-mcp via the public API (requires `figma_api_token`; FAIL if empty):
     ```json
     { "command": "npx", "args": ["-y", "figma-developer-mcp", "--figma-api-key=<figma_api_token>", "--stdio"] }
     ```

3. **Azure DevOps** — only if BOTH `azure_org_url` and `azure_api_token` are non-empty. Derive the
   **organization** from the URL (`…/dev.azure.com/<org>` or `https://<org>.visualstudio.com` → `<org>`)
   and write `servers.d/azure-devops.json` with the PAT passed via environment (not echoed in args):
   ```json
   {
     "command": "npx",
     "args": ["-y", "@azure-devops/mcp", "<org>"],
     "env": { "AZURE_DEVOPS_PAT": "<azure_api_token>" }
   }
   ```

4. **Enable each configured server** in `{{project_root}}/.coda/.tools/mcp/global_default_mcp.json`.
   - If the file exists: read it, set `server_states.<server> = true` for each server you wrote,
     refresh `last_updated` (ISO-8601), keep `version`, and PRESERVE every other server already present.
   - If it does not exist: create it as
     `{ "server_states": { <servers you wrote>: true }, "version": "1.0", "last_updated": "<now>" }`.

5. **Verify connectivity for real — do BOTH paths and report BOTH.** Writing the file is not proof of
   connection. For Azure, run TWO steps in order; for Figma, test the MCP:

   - **Azure — Prep (do this BEFORE any az call):**
     a. **Normalize the org URL** — `az --org` needs the ORGANIZATION only, never a project path. From the
        configured URL strip everything after the org:
        - `https://<org>.visualstudio.com/<anything>` → `https://<org>.visualstudio.com`
        - `https://dev.azure.com/<org>/<anything>` → `https://dev.azure.com/<org>`
        (e.g. `https://carnivalcruiselines.visualstudio.com/GT%20HUB%20Too` → `https://carnivalcruiselines.visualstudio.com`).
        Use this normalized value as `<org_url>` everywhere below.
     b. **Ensure the CLI extension** is present (the commands don't exist without it):
        ```bash
        az extension show --name azure-devops >/dev/null 2>&1 || az extension add --name azure-devops
        ```

   - **Azure — Step 1: test the MCP, but GATE it first (the MCP call hangs without an `az` session).**
     A read-only call through `@azure-devops/mcp` BLOCKS forever when there is no Microsoft session.
     So check first:
     ```bash
     az account show >/dev/null 2>&1 && echo HAS_AZ_SESSION || echo NO_AZ_SESSION
     ```
     - **NO_AZ_SESSION** → do NOT call the MCP (it would hang). Set `azure_mcp = skipped(no az session)`
       and rely on the CLI test below.
     - **HAS_AZ_SESSION** → make one lightweight read-only MCP call → `azure_mcp = ok | failed(reason)`.
     NEVER run `az login` or wait for an interactive Microsoft sign-in. The CLI test (Step 2, PAT) is the reliable path.

   - **Azure — Step 2: CLI test (ALWAYS run, not conditional).** Run this EVERY time — even if the MCP
     test in Step 1 succeeded — so the CLI result is always measured and reported. Do not skip it.
     ```bash
     az devops project list --org "<org_url>" --output json   # normalized org, uses AZURE_DEVOPS_EXT_PAT
     ```
     Success → `azure_cli = ok`, else `azure_cli = failed(reason)`. This is the value that proves Azure
     is usable when the MCP cannot authenticate — it MUST appear in your final summary.

   - **Figma test:**
     - desktop → `curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:3845/mcp`. Reachable means
       Figma Desktop is running with the Dev Mode MCP enabled → `figma_mcp = ok`; connection refused →
       `figma_mcp = failed(Figma Desktop not running / Dev Mode MCP not enabled)`.
     - rest → lightweight `/v1/me` call (cheap, avoids 429) → `figma_mcp = ok | failed(reason)`.

   Derive: `azure_connected = ok if (azure_mcp ok OR azure_cli ok)`, `figma_connected = ok if figma_mcp ok`.

6. **MANDATORY final summary.** The LAST thing you output (and a block in
   `{{connection_record_path}}`) MUST be this table, with BOTH the `mcp:` and `cli:` cells filled for
   Azure from the tests you actually ran — never omit the CLI cell, never leave it blank:
   ```
   AZURE   mcp: ok|failed(reason)   cli: ok|failed(reason)   => connected: YES|NO (via mcp|cli)
   FIGMA   mcp: ok|failed(reason)                            => connected: YES|NO
   ```
   - If `azure_mcp = failed` but `azure_cli = ok`, the line MUST read `connected: YES (via cli)` — make it
     explicit that Azure connected through the CLI, not just that the MCP failed.
   - Do NOT report only the MCP result. A summary missing the `cli:` outcome is incomplete — go run it.
   - Do NOT write raw tokens into the record (a last-4 suffix for matching is fine).

## Validation
- If NEITHER Figma nor Azure has the credentials it needs → FAIL:
  "Provide figma_api_token and/or azure_org_url + azure_api_token."
- If exactly one of `azure_org_url` / `azure_api_token` is provided → FAIL naming the missing Azure field.

## Constraints
- Write **only** inside `{{project_root}}/.coda/.tools/mcp/`. Never touch `~/.coda` or any other project.
- Overwrite an existing `<server>.json` in place if present, and report that it was replaced.
- Raw tokens belong ONLY in the server config JSON (and the azure `env` block) — never in the record, logs,
  or any other artifact.
- Preserve unrelated entries already present in `global_default_mcp.json`.
- Do not invent additional server arguments beyond the per-tool templates above.
