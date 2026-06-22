---
name: fetching-figma-component
description: >
  Fetches a Figma component through the Figma MCP server configured in the `.coda/.tools/mcp` of the
  Stepwise project root (the directory where you run stepwise), then scans the source code to decide
  which components already exist (reusable) and which must be created. Emits a component spec + an
  existing-vs-to-create inventory consumed by the implementation step. Read-only against both Figma
  and the codebase.
license: Globant
metadata:
  author: aipods-team
  version: 1.2.0
  category: engineering
  tags: figma, mcp, components, design-to-code, inventory
---

# Fetching Figma Component — Agent-Native Spec

Pull a Figma component via the **Figma MCP server configured in the Stepwise project root's
`.coda/.tools/mcp`** — i.e. `{{project_root}}/.coda/.tools/mcp`, the project where you ran `stepwise`
(its current working directory), NOT under `source_path`. Then reconcile it against the existing code.

## Parameters
| Name | Type | Required | Description | Default |
|------|------|----------|-------------|---------|
| ticket_metadata_path | string | No | execute-ticket metadata doc; when set, the Figma URL + description are read from it | — |
| figma_url | string | No | Figma component/node URL (used when no ticket_metadata_path) | — |
| project_root | string | No | Stepwise project root that owns `.coda/.tools/mcp` (where stepwise runs) | . |
| source_path | string | Yes | Root of the code repository to scan for existing components | . |
| component_inventory_path | string | No | Path to the component spec + inventory | ./artifacts/outputs/figma-to-code/component-inventory.md |

> `project_root` (the Stepwise root) is where the MCP lives; `source_path` is the code to scan. They
> are often the same directory, but the Figma MCP is ALWAYS read from `{{project_root}}/.coda/.tools/mcp`.

## Resolve the Figma URL → file key + node id
- If `ticket_metadata_path` is set, read that markdown (the execute-ticket metadata/preview record) and
  take `figma_url` and the ticket description from it. Otherwise use the explicit `figma_url`.
- If neither yields a URL → FAIL: "No figma_url (pass figma_url or a ticket_metadata_path containing one)."
- Parse from the URL `https://www.figma.com/design/<FILE_KEY>/<name>?node-id=<NODE>`:
  - **file key** = `<FILE_KEY>` (e.g. `WxKCsEVQRllrx4Al6Kgf8n`)
  - **node id** = `<NODE>` with the dash turned into a colon: `4658-231747` → **`4658:231747`** (this is the
    id the MCP expects). Keep this `<node_id>` for the tool calls below.

## Procedure

1. **Confirm the Figma MCP is available** and detect the MODE. Read
   `{{project_root}}/.coda/.tools/mcp/servers.d/figma.json` (`server_states.figma = true`):
   - If it has a **`url`** (e.g. `http://127.0.0.1:3845/mcp`) → **DESKTOP / Dev Mode MCP** (preferred).
   - If it has a **`command`** (figma-developer-mcp) → **REST mode** (public API, rate-limited).
   - If figma.json is missing → FAIL: "Figma MCP not configured in {{project_root}}/.coda/.tools/mcp —
     run mcp-cli-connection from this project root first."

2. **Fetch the component by node id** (`<node_id>` parsed above), per mode:

   ### DESKTOP / Dev Mode MCP (url → http://127.0.0.1:3845/mcp)
   The Dev Mode server reads the file **currently open in Figma Desktop** — there is **no REST rate
   limit**.

   **First, auto-open the node in Desktop (macOS, no clipboard / no Accessibility permission needed):**
   ```bash
   open -a Figma "<figma_url>"   # routes the URL to Figma Desktop and jumps to the node
   ```
   Wait ~2–3s for the file to load, THEN read. (This replaces the manual "Open file URL from clipboard"
   menu — `open -a Figma` needs no Accessibility grant. On Windows use `start "" "<figma_url>"`.)

   Call its tools targeting the node:
   - `get_code` / `get_design_context` with `nodeId=<node_id>` → structure, layout, variants.
   - `get_variable_defs` with `nodeId=<node_id>` → design tokens (colors, typography, spacing).
   - (optional) `get_image` for a preview render.
   - If you cannot pass a nodeId, fall back to the **current selection** (tools read the selected node).
   - **If the tool returns nothing / "node not found" / the server is unreachable**, do NOT hard-fail —
     report: "Open the file `<FILE_KEY>` (`<figma_url>`) in Figma Desktop with Dev Mode MCP enabled, and
     select node `<node_id>`, then re-run." The Dev Mode MCP can only read a file that is open in Desktop.

   ### REST mode (command → figma-developer-mcp) — rate-limit & cost discipline (HTTP 429)
   - Request ONLY the target node (`ids=<node_id>`), NEVER the whole file, with a BOUNDED **`depth`**
     (start `depth=4`; raise to 6–8 only if variants are nested deeper). Never fetch the full tree.
   - **Fetch ONCE and CACHE** the raw node JSON to `{{component_inventory_path%.*}}.figma.json`; reuse it
     if present. Step 2 (implementation) must read the inventory/cache — it must NOT call Figma again.
   - **On HTTP 429**: honor `Retry-After`; wait then retry with exponential backoff (25→50→100s, max ~3).
   - Validate connectivity with the cheap `/v1/me`, never a full `/v1/files/<key>` call.

   Either mode — for **variants**: a COMPONENT_SET lists each variant as a COMPONENT child and
   `componentPropertyDefinitions` gives the variant axes (e.g. `State=Default|Loading`). Capture them.

3. **Decompose** into the discrete UI components/elements the design implies (e.g. a card → container,
   title, body, action button). For each, note name, role, key props, and variants.

4. **Scan the codebase** under `{{source_path}}` for existing components that match (by name, role, or
   structure — composables, views, design-system widgets). For EACH design component decide:
   - `exists` → an existing component can be reused (record its file path + symbol)
   - `to-create` → no suitable component exists; it must be built

5. **Write the inventory** to `{{component_inventory_path}}`:
   ```
   figma_url: <url>
   figma_node_id: <id>
   component_name: <name>
   tokens: { colors:[...], typography:[...], spacing:[...] }
   components:
     - name: <component>
       role: <role>
       status: exists | to-create
       existing_path: <path or "">
       existing_symbol: <symbol or "">
       variants: [...]
   notes: <ambiguities / TODO>
   ```

## Constraints
- Get the Figma URL ONLY from `ticket_metadata_path` (execute-ticket output) or the explicit `figma_url`.
  Do NOT scan the filesystem for a stray URL / leftover validation file. If neither is set → FAIL.
- Context discipline: do NOT read the whole repository. Use targeted grep by component name and open only
  the few candidate files. Never cat large or generated files — keep the prompt small.
- Fetch Figma ONLY through the MCP in `{{project_root}}/.coda/.tools/mcp` (the Stepwise project root's
  `.coda`, where stepwise runs). Never read it from `source_path` and never embed a token.
- READ-ONLY: do not modify Figma or the source code in this step.
- ZERO INVENTION — if the design or the code match is ambiguous, mark it `to-create` and add a `TODO` note.
- Match existing components conservatively: only mark `exists` when the role/props genuinely line up.
- DESKTOP mode (Dev Mode MCP, `url`) is preferred — no rate limit; it needs the file OPEN in Figma Desktop.
- REST mode only: bounded `depth`, fetch once + cache, honor `Retry-After` on 429. One Figma call per run.
