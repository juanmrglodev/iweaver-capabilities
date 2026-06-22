---
name: validating-azure-user-story
description: >
  Validates and classifies an existing Azure DevOps user story (work item) by querying the
  Azure DevOps MCP server configured in the project's `.coda/.tools/mcp`. Confirms the item
  exists and is well-formed (title, type, state, description, acceptance criteria), detects UI /
  Figma signals (work item type, tags, or figma.com links), and emits a validation + routing
  record. Accepts a work item ID, an Azure DevOps work-item URL, or a Figma URL. Use as a
  precondition step before development, or as the classification step of a ticket router.
license: Globant
metadata:
  author: aipods-team
  version: 1.0.0
  category: operations
  tags: azure-devops, mcp, user-story, validation, classification, figma, routing
---

# Validating Azure User Story — Agent-Native Spec

Validate and classify a user story (UH) using the **Azure DevOps MCP server that is configured in
`{{project_root}}/.coda/.tools/mcp`** (set up by the `mcp-cli-connection` capability). Do not call
Azure DevOps any other way — go through the MCP (with a CLI fallback when the MCP errors).

## Parameters
| Name | Type | Required | Description | Default |
|------|------|----------|-------------|---------|
| azure_user_story | string | Yes | Work item ID, Azure DevOps work-item URL, or a Figma URL | — |
| project_root | string | No | Project root that owns the `.coda/.tools/mcp` directory | . |
| validation_output_path | string | No | Path to the validation + routing record | ./artifacts/outputs/validation/user-story-validation.md |

## Procedure

1. **Confirm the Azure MCP is available.** Check `{{project_root}}/.coda/.tools/mcp/global_default_mcp.json`
   has `server_states["azure-devops"] = true` and that the Azure DevOps MCP tools are reachable.
   - If the input is a **Figma URL** (contains `figma.com`), skip Azure: classify directly as UI/Figma.

2. **Resolve the work item — MCP first, CLI fallback.** From `{{azure_user_story}}` extract the numeric
   work item ID (from a raw ID or a `…/_workitems/edit/<id>` URL), then fetch it:

   a. **Gate the MCP BEFORE calling it — the MCP tool call itself hangs, so you must not invoke it
      blindly.** `@azure-devops/mcp` auths via the `az` session; with no session it blocks on Microsoft
      sign-in and the `mcp_execute` call never returns. So first run a fast, non-blocking check:
      ```bash
      az account show >/dev/null 2>&1 && echo HAS_AZ_SESSION || echo NO_AZ_SESSION
      ```
      - **NO_AZ_SESSION** → DO NOT call the Azure MCP at all (it would hang). Skip straight to step (b),
        the CLI+PAT path.
      - **HAS_AZ_SESSION** → you may try the Azure MCP once; if it errors/returns empty, fall to step (b).
      Never invoke the `mcp_execute` / azure-devops MCP tool when the check says NO_AZ_SESSION.

   b. **Fallback: Azure DevOps CLI with the PAT (non-interactive — this is the reliable path).** The PAT
      makes `az boards` work WITHOUT any Microsoft login. Read the org URL + PAT from
      `{{project_root}}/.coda/.tools/mcp/servers.d/azure-devops.json`, then:
      ```bash
      # org URL = ORGANIZATION only (strip any project path):
      #   https://<org>.visualstudio.com/<proj> → https://<org>.visualstudio.com
      #   https://dev.azure.com/<org>/<proj>    → https://dev.azure.com/<org>
      az extension show --name azure-devops >/dev/null 2>&1 || az extension add --name azure-devops
      export AZURE_DEVOPS_EXT_PAT="<pat from azure-devops.json env.AZURE_DEVOPS_PAT>"
      az boards work-item show --id <id> --org "<normalized_org_url>" --output json
      ```
      Do NOT run `az login` / `az devops login` interactively — the `AZURE_DEVOPS_EXT_PAT` env is enough.
      Parse the JSON as you would the MCP response. Record in `notes` that the CLI fallback was used.

   c. **Only if the CLI ALSO fails** (bad/expired PAT, wrong org, or the item truly doesn't exist) → FAIL
      with the CLI error. If neither MCP nor a PAT is available → FAIL: "Azure DevOps not reachable —
      run mcp-cli-connection first." Never block the run waiting for a Microsoft login.

3. **Validate** the work item:
   - exists and is accessible
   - has a Title, a Work Item Type (User Story / Bug / Task / Feature…), and a State
   - has a Description and Acceptance Criteria (flag if missing — warning, not hard fail)

4. **Classify** (this drives downstream routing):
   - `is_ui` = true if the type is UI-oriented OR a tag/label contains `UI`/`UX`/`Design`
   - `has_figma_link` = true if any field/link/relation contains a `figma.com` URL → capture `figma_url`
   - `is_bug` = true if Work Item Type is `Bug`
   - otherwise treat as feature/backend/task

5. **Recommend a route** (the agreed broad mapping — `code-development` is the DEFAULT):
   | Condition | recommended_capability |
   |---|---|
   | `is_ui` OR `has_figma_link` | `figma-to-code` |
   | `is_bug` | `quick-fix` |
   | anything else / cannot classify | `code-development` (default) |

   There is no `none` outcome — when in doubt, default to `code-development`.

6. **Build a data preview.** Right after fetching, assemble a short human-readable preview of the
   work item so the user can eyeball what was pulled. Include it in the record AND print it in your
   final response:
   ```
   ── Ticket Preview ──────────────────────────────
   #<id> · <type> · <state>
   Title: <title>
   Assigned to: <assignee>   Tags: <tags>
   Acceptance criteria: <present|MISSING>
   Links: <figma_url or other relations, or "none">
   Description: <first ~300 chars, trimmed>
   ────────────────────────────────────────────────
   ```

7. **Write the record** to `{{validation_output_path}}` with the preview above PLUS a structured block:
   ```
   work_item_id: <id or "n/a">
   source: azure | figma-url
   exists: true|false
   valid: true|false           # false if a hard validation check failed
   title: <...>
   type: <...>
   state: <...>
   assigned_to: <...>
   tags: <...>
   has_acceptance_criteria: true|false
   is_ui: true|false
   has_figma_link: true|false
   figma_url: <url or "">
   is_bug: true|false
   recommended_capability: figma-to-code | quick-fix | code-development
   notes: <missing fields / warnings / CLI-fallback used>
   ```

## Constraints
- Query Azure DevOps ONLY through the MCP server in `{{project_root}}/.coda/.tools/mcp` (CLI fallback uses
  the same org+PAT from that config). Never embed PATs into the record.
- Do not modify the work item — this is read-only validation.
- Treat missing acceptance criteria / description as warnings (record them), not hard failures.
- A hard FAIL only when: the item does not exist, is inaccessible, or BOTH the MCP and the CLI fail.
