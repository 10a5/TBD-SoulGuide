#!/bin/sh
# Rebuilds the Soul Guide .blend/.glb and reimports it in Godot. Run from anywhere.
cd "$(dirname "$0")/../.." || exit 1
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python tools/blender/build_soul_guide.py 2>&1 | grep -E "SOUL_GUIDE_BUILD|Error|Traceback"
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import 2>&1 | grep -E "ERROR" | head -5
