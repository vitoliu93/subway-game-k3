#!/usr/bin/env zsh
# 一键自检：导入 → 生成场景 → GUT 单元测试 → 内容校验。截图需开窗口，单独跑。
# GUT 遇到解析失败的测试脚本只打「Ignoring script」并跳过，这里把它当失败。
set -euo pipefail
cd "${0:A:h}/.."
godot --headless --path . --import
godot --headless --path . -s tools/build_scenes.gd
godot --headless --path . --import
godot --headless --path . -s tools/check_hotspots.gd
gut_log=$(mktemp)
trap 'rm -f "$gut_log"' EXIT
godot --headless --path . -s addons/gut/gut_cmdln.gd -gexit 2>&1 | tee "$gut_log"
if rg -q "Ignoring script" "$gut_log"; then
  echo "check: GUT skipped a test script that failed to parse" >&2
  exit 1
fi
(cd scripts-ts && bun run validate && bun test)
