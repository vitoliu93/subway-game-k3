#!/usr/bin/env zsh
# 导出 Xcode 工程，编译真机版，装到用数据线连着的 iPad 并启动。
# 用法：tools/ipad.sh            签名、安装、启动（需要 iPad 已连接并打开开发者模式）
#       tools/ipad.sh --build-only  不签名，只验证真机版能编译（不需要 iPad）
set -euo pipefail
cd "${0:A:h}/.."

OUT=build/ios
DD=$OUT/dd
mkdir -p $OUT
TEAM=$(rg -o --replace '$1' 'app_store_team_id="([^"]+)"' export_presets.cfg)
BUNDLE=$(rg -o --replace '$1' 'bundle_identifier="([^"]+)"' export_presets.cfg)

godot --headless --path . --import >/dev/null 2>&1
godot --headless --path . --export-debug "iPad" $OUT/MetroMuseum.ipa

if [[ "${1:-}" == "--build-only" ]]; then
  xcodebuild -quiet -project $OUT/MetroMuseum.xcodeproj -scheme MetroMuseum -configuration Debug \
    -destination 'generic/platform=iOS' -derivedDataPath $DD CODE_SIGNING_ALLOWED=NO build
  echo "build OK (unsigned)"
  exit 0
fi

LIST=$(mktemp)
xcrun devicectl list devices --json-output $LIST >/dev/null
read DEVICE UDID < <(bun -e '
  const d = (await Bun.file(process.argv[1]).json()).result.devices
    .find((x) => x.hardwareProperties?.deviceType === "iPad" && x.hardwareProperties?.reality === "physical" && x.connectionProperties?.pairingState === "paired");
  console.log(d ? `${d.identifier} ${d.hardwareProperties.udid}` : "");
' $LIST)
rm -f $LIST
if [[ -z "${DEVICE:-}" ]]; then
  echo "没有找到连着的 iPad：插上数据线，在 iPad 上信任这台电脑，并打开 设置 → 隐私与安全性 → 开发者模式。" >&2
  exit 1
fi

xcodebuild -quiet -project $OUT/MetroMuseum.xcodeproj -scheme MetroMuseum -configuration Debug \
  -destination "platform=iOS,id=$UDID" -derivedDataPath $DD -allowProvisioningUpdates \
  DEVELOPMENT_TEAM=$TEAM CODE_SIGN_STYLE=Automatic build
xcrun devicectl device install app --device $DEVICE $DD/Build/Products/Debug-iphoneos/MetroMuseum.app
xcrun devicectl device process launch --device $DEVICE $BUNDLE
echo "已安装并启动 $BUNDLE"
