#!/bin/bash
# 아이폰 새 버전을 한 줄로 App Store Connect에 올린다 (맥 미니에서만 돈다).
#   cd ~/toesa && npm run release -- 1.0.2
# 하는 일: git pull → 웹 파일 만들기 → cap sync → Archive → 업로드
# 버전(Version)은 인자로 받고, 빌드 번호(Build)는 날짜·시각으로 자동으로 정한다(늘 커지니까 겹치지 않는다).
# 서명은 Xcode에 로그인된 계정을 그대로 쓴다(비밀값 필요 없음). 심사 제출은 App Store Connect에서 직접 한다.
set -euo pipefail
cd "$(dirname "$0")/.."

VER="${1:-}"
if [[ ! "$VER" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]]; then
  echo "버전을 적어 줘. 예: npm run release -- 1.0.2" >&2
  exit 1
fi
BUILD="$(date +%y%m%d.%H%M)"
PBX=ios/App/App.xcodeproj/project.pbxproj

# 팀 ID: TOESA_TEAM 환경변수 → 없으면 Xcode에서 Team을 골라 둔 값(커밋 안 된 로컬 값)을 읽는다
TEAM="${TOESA_TEAM:-$(grep -m1 'DEVELOPMENT_TEAM = ' "$PBX" | sed -E 's/.*= *"?([A-Z0-9]+)"?;.*/\1/' || true)}"
if [[ -z "$TEAM" ]]; then
  echo "팀 ID를 못 찾았어. Xcode에서 Signing & Capabilities → Team을 한 번 골라 두거나," >&2
  echo "TOESA_TEAM=팀ID npm run release -- $VER 로 돌려 줘." >&2
  exit 1
fi

OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT

echo "▶ 1/4 최신 코드 받기"
git pull --ff-only
npm ci --silent

echo "▶ 2/4 웹 파일 넣기"
npm run build --silent
npx cap sync ios

echo "▶ 3/4 Archive (버전 $VER · 빌드 $BUILD)"
xcodebuild archive -quiet \
  -project ios/App/App.xcodeproj -scheme App -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$OUT/App.xcarchive" \
  -allowProvisioningUpdates \
  DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_STYLE=Automatic \
  MARKETING_VERSION="$VER" CURRENT_PROJECT_VERSION="$BUILD"

echo "▶ 4/4 App Store Connect에 업로드"
cat > "$OUT/export.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>teamID</key><string>${TEAM}</string>
  <key>signingStyle</key><string>automatic</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict></plist>
PLIST
xcodebuild -exportArchive \
  -archivePath "$OUT/App.xcarchive" \
  -exportOptionsPlist "$OUT/export.plist" \
  -exportPath "$OUT/export" \
  -allowProvisioningUpdates

echo ""
echo "✅ 퇴사할게요 $VER ($BUILD) 업로드 끝"
echo "   10~30분 뒤 App Store Connect → 퇴사할게요 → + 버전 $VER → 빌드 고르기 → 심사 제출"
