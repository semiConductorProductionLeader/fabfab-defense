#!/bin/bash
# 헤드리스 테스트 실행. 인자는 GUT 옵션으로 넘긴다 (예: -gtest=res://tests/sim/test_det_rng.gd)
set -uo pipefail
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
cd "$(dirname "$0")"
"$GODOT" --headless --path . --import >/dev/null 2>&1
"$GODOT" --headless --path . -s addons/gut/gut_cmdln.gd "$@"
