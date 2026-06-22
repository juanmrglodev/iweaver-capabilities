---
name: building-context-pack
description: >
  Auto-generates and FILLS the recommended Stepwise context-pack files by scanning the project root
  where it runs. Detects language/stack from manifests, reads the README/docs, walks the directory
  tree, and writes real (not stub) content into context-pack/ — tech-stack.md, codebase-map.md,
  arch-standards.md, domain.md, customer-background.md, project-inventory.md — plus the mandatory
  execution-protocol.md. Also detects the project .gitignore and adds the Stepwise-generated paths.
  Marks anything inferred or unknown as a TODO instead of inventing facts.
license: Globant
metadata:
  author: aipods-team
  version: 1.0.0
  category: operations
  tags: context-pack, scaffolding, project-analysis, documentation, gitignore, agent-native
---

# Building Context Pack — Agent-Native Spec

Generate the recommended context-pack for the project at `{{project_root}}`, writing the files into
`{{context_pack_location}}` (resolved relative to the project root where Stepwise was run).

## Parameters
| Name | Type | Required | Description | Default |
|------|------|----------|-------------|---------|
| project_root | string | No | Root of the project to analyze and document | . |
| context_pack_location | string | No | Where to write the context-pack files | ./context-pack |
| overwrite_stubs | boolean | No | Overwrite existing stub/near-empty files (keep files with real content) | true |
| update_gitignore | boolean | No | Detect the project .gitignore and add the Stepwise-generated paths | true |

## Procedure

1. **Scan the project root** `{{project_root}}`:
   - Detect stack from manifests present: `package.json`, `requirements.txt`/`pyproject.toml`,
     `pom.xml`/`build.gradle`, `go.mod`, `Gemfile`, `*.csproj`, `Cargo.toml`, `composer.json`, etc.
   - Read `README*`, `docs/`, and any existing `context-pack/` files for domain/customer context.
   - Walk the directory tree (top 2–3 levels; skip `node_modules`, `.git`, build/dist, caches).

2. **Generate and fill each recommended file** in `{{context_pack_location}}` using ONLY what the
   scan found (mark gaps as `TODO`):

   | File | Content derived from |
   |---|---|
   | `tech-stack.md` | languages, frameworks, runtimes, build tools, key dependencies (from manifests + lockfiles) |
   | `codebase-map.md` | annotated directory tree — purpose of each key folder/module |
   | `project-inventory.md` | apps/services/packages/modules detected, with paths and entry points |
   | `arch-standards.md` | architectural patterns actually observed (layers, DI, ORM, test layout) — label as "observed", note gaps as TODO |
   | `domain.md` | domain entities / ubiquitous-language terms inferred from models, schemas, README |
   | `customer-background.md` | business/customer context from README/docs; if none → a TODO template |

3. **Ensure `execution-protocol.md` exists.** It is the mandatory runtime protocol — do NOT invent it.
   If `{{context_pack_location}}/execution-protocol.md` (or `system/execution-protocol.md`) is missing,
   copy it from the registry context-pack template; if unavailable, write a placeholder noting it must
   be supplied by `registry init`.

4. **Write a manifest** `{{context_pack_location}}/_context-pack.md` listing each generated file, its
   source of truth (which manifest/dir/README), and any `TODO` gaps the human must fill.

5. **Update the project `.gitignore`** (when `update_gitignore` is true). Detect
   `{{project_root}}/.gitignore` (create it if missing) and APPEND, at the very END of the file, this
   exact block inside idempotent managed markers — never duplicate, never delete the user's existing lines:
   ```
   # >>> stepwise (auto-generated) >>>
   .coda
   /artifacts
   /observability
   /workflow
   /context-pack
   .coda/skills/
   source/
   # <<< stepwise (auto-generated) <<<
   ```
   - If the `# >>> stepwise` … `# <<< stepwise` markers already exist, refresh the block in place
     (so re-runs stay clean); otherwise append it once at the very end of the file.
   - Preserve every existing entry above the block.
   - Record in `_context-pack.md` which entries were added vs. already present.

## Constraints
- Resolve all paths against `{{project_root}}` — never write outside it.
- ZERO INVENTION: every statement must trace to something found in the repo. Unknowns become `TODO`,
  never fabricated facts (no made-up customer names, SLAs, versions).
- Preserve files that already contain real content unless `overwrite_stubs` applies and the file is a
  stub (near-empty / template-only).
- Never modify source code — only write into `{{context_pack_location}}` and the `.gitignore` block.
- Do not copy secrets (.env, tokens) into any context-pack file.
