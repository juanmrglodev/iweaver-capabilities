---
name: orchestrating-ticket-capability
description: >
  Orchestrates which Stepwise capability to run for a validated/classified ticket, then initializes
  it via the Stepwise CLI. Reads the routing record produced by validating-azure-user-story, maps the
  classification to a target capability (figma-to-code for UI/Figma, quick-fix for bugs,
  code-development otherwise), builds that capability's init params, and runs `stepwise registry init`
  + `stepwise session create` for it. Use as the launch step of a ticket-router capability, after a
  human approval gate.
license: Globant
metadata:
  author: aipods-team
  version: 1.0.0
  category: operations
  tags: orchestration, routing, stepwise-cli, capability-launch, azure-devops, figma
---

# Orchestrating Ticket Capability — Agent-Native Spec

Given the routing record for a ticket, **initialize the chosen downstream capability through the
Stepwise CLI**. This is how one capability orchestrates the initialization of another.

## Parameters
| Name | Type | Required | Description | Default |
|------|------|----------|-------------|---------|
| ticket | string | Yes | Work item ID / Azure URL / Figma URL the routing was based on | — |
| project_name | string | Yes | Project name passed to the downstream capability | — |
| project_root | string | No | Project root (where Stepwise + .coda live) | . |
| validation_output_path | string | No | Routing record from validating-azure-user-story | ./artifacts/outputs/validation/user-story-validation.md |
| routing_decision_path | string | No | Where to write the final routing decision | ./artifacts/outputs/execute-ticket/routing-decision.md |
| launch_mode | enum | No | `launch` (init the capability via CLI) or `decide-only` (just write the decision; a playlist orchestrates) | launch |

## Launch mode
- **decide-only**: do steps 1–3 (resolve capability + params, write the routing decision) and STOP. Do
  NOT run any `stepwise` CLI — the playlist will launch the next capability. Report what WOULD be launched.
- **launch** (default): do all steps including the CLI init + session create in step 4.

## Procedure

1. **Read the routing record** at `{{validation_output_path}}` and take `recommended_capability`
   plus the classification fields (`is_ui`, `has_figma_link`, `figma_url`, `is_bug`, `title`, …).

2. **Resolve the target capability + its init params** (broad mapping):

   | recommended_capability | init params to build |
   |---|---|
   | `figma-to-code` | `project_name={{project_name}}`, `source_path={{project_root}}`, `azure_user_story={{ticket}}`, `ticket_metadata_path={{validation_output_path}}` (the metadata md already holds the Figma URL + description, so `figma_url` is not needed) |
   | `quick-fix` | `project_name={{project_name}}`, `task_description_path=<ticket reference>` (+ source path if required) |
   | `code-development` | `project_name={{project_name}}`, `source_path={{project_root}}`, `scope_type=feature-impl` |

   `code-development` is the DEFAULT — if the record has no usable `recommended_capability`, or it is
   empty/unknown, route to `code-development`. There is no "do nothing" outcome.

   If a required param for the chosen capability cannot be resolved, FAIL clearly naming it
   (the approval gate is expected to have confirmed the plan first).

3. **Write the routing decision** to `{{routing_decision_path}}`:
   ```
   ticket: <id/url>
   recommended_capability: <cap>
   session: auto-<ticket-id>
   init_params:
     <key>: <value>
     ...
   ```

4. **Initialize the target capability** via the Stepwise CLI from `{{project_root}}` (do NOT modify
   the registry; just init + create a session):
   ```bash
   stepwise registry init <cap> --no-interactive --force \
     --param <key>=<value> --param <key>=<value> ...
   stepwise session create <cap> --session auto-<ticket-id>
   ```
   Capture stdout. If `registry init` reports missing required params, FAIL and surface them.

5. **Report**: the chosen capability, the new session name, and the exact
   `stepwise start <cap> --session auto-<ticket-id>` command to run it. The downstream capability runs
   as its OWN session — it is initialized here, not executed inside this session.

## Constraints
- Only `init` + `create` the downstream capability — do not auto-execute its agentic steps from here
  (that would chain token spend uncontrolled). Initialization is the orchestration boundary.
- Never edit registry capability files. Use the CLI with `--param` only.
- When the recommendation is empty/unknown, DEFAULT to `code-development` — never skip launching.
- Pass tokens/secrets through neither params nor logs; downstream capabilities read their own creds
  (e.g. via the Azure MCP already configured in `.coda/.tools/mcp`).
