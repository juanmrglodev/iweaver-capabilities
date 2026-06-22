#!/usr/bin/env bash
# Restores custom Stepwise capabilities, skills and playlists into the registry after a
# `stepwise registry sync` / `stepwise update` wipes them. Run from anywhere.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
REG="$HOME/.ai_pods_stepwise/registry"

[ -d "$REG" ] || { echo "Registry not found at $REG — run stepwise once first."; exit 1; }

echo "Restoring custom artifacts into $REG ..."

# 1) Capabilities
mkdir -p "$REG/capabilities"
cp -v "$HERE"/capabilities/*.yaml "$REG/capabilities/"

# 2) Skills — install into all 3 locations Coda/Stepwise look in
for s in "$HERE"/skills/*/; do
  name="$(basename "$s")"
  for d in skills agents/skills .agents/skills; do
    mkdir -p "$REG/$d/$name"
    cp "$s/SKILL.md" "$REG/$d/$name/SKILL.md"
  done
  echo "  skill: $name (x3)"
done

# 3) Playlists
mkdir -p "$REG/playlists"
cp -v "$HERE"/playlists/*.json "$REG/playlists/"

# 4) Project extension (only if that project still exists)
EXT_DST="$HOME/Documents/stepwise/EndlessClimber/workflow/instances/code-development"
if [ -d "$HOME/Documents/stepwise/EndlessClimber" ]; then
  mkdir -p "$EXT_DST"
  cp -v "$HERE"/extensions/capability_code-development.extension.yaml "$EXT_DST/"
fi

echo ""
echo "Done. Verify:"
echo "  stepwise registry list | grep -E 'mcp-cli-connection|execute-ticket|context-pack-builder|figma-to-code'"
