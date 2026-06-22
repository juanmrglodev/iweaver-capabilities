---
name: verifying-compose-fidelity
description: >
  Verifies that the generated Jetpack Compose UI matches the Figma design pixel-for-spec and FIXES the
  discrepancies. Compares texts, colors, typography, spacing, and variants/states between the Figma
  source of truth (the step-1 inventory + cached node JSON / Dev Mode MCP) and the Compose code produced
  by implementing-compose-from-figma, corrects mismatches in the Kotlin, ensures every variant has an
  @Preview, and writes a fidelity report. Read-only against Figma; writes only to the Compose source.
license: Globant
metadata:
  author: aipods-team
  version: 1.0.0
  category: engineering
  tags: figma, jetpack-compose, fidelity, design-qa, variants, tokens
---

# Verifying Compose Fidelity — Agent-Native Spec

Make the generated Compose match the Figma design exactly — same texts, colors, typography, spacing,
and variants — and FIX what doesn't.

## Parameters
| Name | Type | Required | Description | Default |
|------|------|----------|-------------|---------|
| project_root | string | No | Stepwise root that owns `.coda/.tools/mcp` (Figma MCP lives here) | . |
| source_path | string | Yes | Code repository root that holds the generated Compose | . |
| component_inventory_path | string | No | Figma spec/inventory from step 1 (source of truth + cache) | ./artifacts/outputs/figma-to-code/component-inventory.md |
| implementation_report_path | string | No | Report from implementing-compose-from-figma (modified_kotlin_path, files_changed) | ./artifacts/outputs/figma-to-code/implementation-report.md |
| fidelity_report_path | string | No | Where to write the fidelity comparison + fixes | ./artifacts/outputs/figma-to-code/fidelity-report.md |

## Procedure

1. **Build the Figma source of truth (do NOT re-fetch the whole file).** Prefer the cached spec next to
   the inventory (`*.figma.json`) + `{{component_inventory_path}}`. Only query the Figma MCP for a value
   that is missing — for the Dev Mode MCP use `get_variable_defs` (exact colors/typography tokens) and
   `get_design_context`/`get_code` for texts/structure, by `nodeId`. Assemble the EXPECTED spec:
   - **texts**: every visible string (exact casing/spacing)
   - **colors**: every fill/stroke/text color as hex (and the Figma variable/token name if any)
   - **typography**: font family, size (sp), weight, line-height, letter-spacing per text role
   - **spacing**: paddings/gaps/corner radius (dp)
   - **variants**: each variant/state (e.g. `State=Default`, `State=Loading/Shimmer`) and its differences

2. **Read the generated Compose** (the files in `{{implementation_report_path}}` → files_changed /
   modified_kotlin_path). Extract the ACTUAL values: text literals / stringResource, `Color(0xFF…)` or
   theme color refs, `TextStyle`/`MaterialTheme.typography` usages, `dp`/`sp` values, corner shapes, and
   which variants/states the composable + its `@Preview`s implement. Use targeted reads (don't ingest the repo).

3. **Compare, dimension by dimension** (Figma EXPECTED vs Compose ACTUAL):
   | Dimension | Mismatch examples |
   |---|---|
   | Texts | missing string, wrong copy, wrong casing |
   | Colors | hex differs, hardcoded where a theme token exists, wrong opacity |
   | Typography | wrong size/weight/line-height/font |
   | Spacing | wrong padding/gap/radius |
   | Variants | a Figma variant/state not implemented (e.g. Loading/Shimmer missing) |

4. **FIX the Compose to match Figma** (this is the point — not just report):
   - Correct color values to the Figma hex; map to the project theme/`MaterialTheme.colorScheme` or a
     design-token when one exists, otherwise the exact literal. Match opacity/alpha.
   - Fix text strings to the exact Figma copy (prefer `stringResource` if the project uses resources).
   - Correct typography (size sp, weight, line-height, family) per text role.
   - Correct spacing (paddings, gaps, corner radius in dp).
   - **Add any missing variant/state** as its own composable parameter/branch (e.g. a `Loading`/shimmer
     state) and give EACH variant its own `@Preview` with representative data.
   - Keep Compose best practices (stateless, Material 3, no business logic in UI).

5. **Write the fidelity report** to `{{fidelity_report_path}}` and update `modified_kotlin_path`:
   ```
   component: <name>   node: <node_id>
   summary: <N matched, M fixed, K still-off>
   texts:      [ {figma: "...", compose: "...", status: ok|fixed|MISSING} ... ]
   colors:     [ {role: "...", figma: "#RRGGBB", compose: "#RRGGBB", status: ok|fixed} ... ]
   typography: [ {role: "...", figma: "16sp/SemiBold", compose: "...", status: ok|fixed} ... ]
   spacing:    [ {where: "...", figma: "12dp", compose: "...", status: ok|fixed} ... ]
   variants:   [ {name: "Loading", status: present|ADDED|missing, preview: yes|no} ... ]
   files_changed: [ <path>, ... ]
   modified_kotlin_path: <primary .kt>
   notes: <anything that could NOT be read from Figma → TODO, never invented>
   ```

## Constraints
- READ-ONLY against Figma; write ONLY to the Compose source under `{{source_path}}`.
- Use EXACT Figma values (hex, sp, dp). Map to theme tokens when the project has them; otherwise literals.
- ZERO INVENTION — if a Figma value cannot be read, mark it `TODO` in the report; never guess a color/size.
- Do NOT re-fetch the whole Figma file (rate limit / cost) — reuse the cached spec; one targeted MCP call max.
- Every variant/state present in Figma must end up implemented AND have its own `@Preview`.
