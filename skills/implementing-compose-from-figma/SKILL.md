---
name: implementing-compose-from-figma
description: >
  Determines the target platform (Android / iOS) from an Azure DevOps story plus the Figma component
  inventory, and — for Android — implements the UI in Jetpack Compose: creates new composables with
  best practices (stateless, Material 3, hoisted state) or integrates the new component into existing
  Kotlin screens, then adds an @Preview to validate it renders. Outputs the path(s) of the Kotlin
  file(s) created/modified. Uses the Azure DevOps MCP in `.coda/.tools/mcp` (CLI fallback) for the story.
license: Globant
metadata:
  author: aipods-team
  version: 1.0.0
  category: engineering
  tags: android, jetpack-compose, swiftui, figma, design-to-code, azure-devops, preview
---

# Implementing Compose From Figma — Agent-Native Spec

Decide the platform from the Azure story + component inventory, and implement the Android Jetpack
Compose UI (or record an iOS handoff), adding an `@Preview` to validate.

## Parameters
| Name | Type | Required | Description | Default |
|------|------|----------|-------------|---------|
| ticket_metadata_path | string | No | execute-ticket metadata doc; when set, the work item + description are read from it | — |
| azure_user_story | string | No | Azure DevOps work item ID/URL (used when no ticket_metadata_path) | — |
| project_root | string | No | Stepwise project root that owns `.coda/.tools/mcp` (where stepwise runs) | . |
| source_path | string | Yes | Root of the Android/KMP code repository to write into | . |
| component_inventory_path | string | No | Inventory from fetching-figma-component (exists vs to-create) | ./artifacts/outputs/figma-to-code/component-inventory.md |
| implementation_report_path | string | No | Report with platform, files changed, and the preview | ./artifacts/outputs/figma-to-code/implementation-report.md |

## Resolve the story first
- If `ticket_metadata_path` is set, read that markdown (the execute-ticket metadata record) and take the
  work item + description from it. Otherwise use the explicit `azure_user_story`.
- The description guides which screen/component to build or modify.

## Procedure

1. **Read the inventory** at `{{component_inventory_path}}` (components, `exists` vs `to-create`, tokens).

2. **Detect the platform.** Read the Azure story `{{azure_user_story}}` via the Azure DevOps MCP in
   `{{project_root}}/.coda/.tools/mcp` (the Stepwise project root's `.coda`, where stepwise runs — not
   source_path). If the MCP errors/returns nothing, fall back to
   `az boards work-item show --id <id> --org "<normalized_org_url>"` — normalize the org URL to the
   organization only (strip any project path) and ensure the extension
   (`az extension show --name azure-devops || az extension add --name azure-devops`), with `AZURE_DEVOPS_EXT_PAT` exported.
   Determine `target_platform` = `android` | `ios` from work-item type/tags/description (e.g. tags
   `Android`/`iOS`, "Jetpack Compose", "SwiftUI"), combined with what the repo actually contains
   (`*.kt` + Compose ⇒ android). If still ambiguous and the repo is Android/KMP → default `android`.

3. **If `android`:** implement with Jetpack Compose best practices:
   - For each `to-create` component → add a new `@Composable` (stateless, state hoisted to caller,
     Material 3 components, no business logic inside the composable, tokens mapped to theme).
   - For each `exists` component → integrate the new piece into the existing Kotlin screen file
     (compose the existing composable, wire the new element, keep the screen stateless).
   - Add an `@Preview` (with realistic sample data) for the created/modified screen so it renders
     in Android Studio — this is the visual validation.
   - Follow the project's package layout and naming; do not duplicate an existing composable.

4. **If `ios`:** do NOT generate Kotlin. Record `target_platform: ios` in the report, note that this
   capability implements Android only, and recommend the SwiftUI path. Leave `modified_kotlin_path` empty.

5. **Write the report** to `{{implementation_report_path}}` and surface the key fields:
   ```
   target_platform: android | ios
   modified_kotlin_path: <primary .kt file created/modified, or "">
   files_changed: [<path>, ...]
   preview_added: true | false
   preview_function: <@Preview fun name or "">
   notes: <decisions / TODO>
   ```

## Definition of done (do NOT skip)
The step is NOT complete until you have ACTUALLY written the `.kt` file(s) to disk (write/edit tools —
not just described them) AND written the implementation report with `modified_kotlin_path`. Never end
your turn after only announcing "now let me create…". A run with zero files written = FAILED.

## Context discipline (avoid blowing the prompt)
- Do NOT read the entire repository. Use targeted grep by component/screen name, then open only the few
  files you will edit. Never cat large/generated files. Work from the step-1 inventory.

## Constraints
- Detect the platform from real signals (story + repo) — do not assume; record the evidence used.
- Android only writes Kotlin/Compose. NEVER fabricate APIs — use Material 3 and the project's stack.
- Stateless composables, state hoisted, no business logic in UI; every created/modified screen gets an `@Preview`.
- Write only inside `{{source_path}}`; do not touch secrets or `.coda/`.
- Set `modified_kotlin_path` to the primary Kotlin file to open for reviewing the preview.
