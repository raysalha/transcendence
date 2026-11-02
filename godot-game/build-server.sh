#!/usr/bin/env bash

# Builds the headless Godot game server.
#
# Usage: ./build-server.sh
# Output: godot-game/build/server/game-server.x86_64

set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUTPUT_DIR="$PROJECT_DIR/build/server"
OUTPUT="$OUTPUT_DIR/game-server.x86_64"

GODOT="${GODOT:-godot}"

mkdir -p "$OUTPUT_DIR"
"$GODOT" --headless --path "$PROJECT_DIR" --export-release "LinuxServer" "$OUTPUT"

echo "built $OUTPUT"
