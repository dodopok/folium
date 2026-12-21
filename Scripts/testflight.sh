#!/bin/zsh
# Archives the app and sends it to TestFlight with the Apple account that is signed in to Xcode.
#
#   Scripts/testflight.sh            archives and uploads
#   Scripts/testflight.sh --check    only archives and signs, to see that everything is in place
set -euo pipefail
source "${0:A:h}/lib/common.sh"

require xcodegen xcodebuild
[[ -n "$(read_setting DEVELOPMENT_TEAM)" ]] || fail "Falta DEVELOPMENT_TEAM em App/Config/Secrets.xcconfig"

destination="upload"
if [[ "${1:-}" == "--check" ]]; then
  destination="export"
elif [[ -z "$(read_setting FOLIUM_APP_TOKEN)" ]]; then
  fail "Guarde a chave do Claude primeiro (Scripts/set-claude-key.sh), para esta versão já sair com o servidor."
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
# Always higher than the last one sent.
build="$(date +%Y%m%d%H%M)"

cat > "$work/options.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>$destination</string>
  <key>teamID</key><string>$(read_setting DEVELOPMENT_TEAM)</string>
  <key>iCloudContainerEnvironment</key><string>Production</string>
</dict></plist>
PLIST

cd "$root"
xcodegen generate --quiet

run() {
  "$@" > "$work/log.txt" 2>&1 || { grep -E "error:|error " "$work/log.txt" | sort -u | head -20 >&2; fail "Não deu certo." }
}

print "Compilando a versão $build"
run xcodebuild archive -project Folium.xcodeproj -scheme Folium -destination "generic/platform=iOS" \
  -archivePath "$work/Folium.xcarchive" -derivedDataPath "${FOLIUM_DERIVED_DATA:-$work/DerivedData}" \
  -allowProvisioningUpdates CURRENT_PROJECT_VERSION="$build"

print "Assinando${${destination:#export}:+ e enviando}"
run xcodebuild -exportArchive -archivePath "$work/Folium.xcarchive" -exportPath "$work/export" \
  -exportOptionsPlist "$work/options.plist" -allowProvisioningUpdates

if [[ "$destination" == "export" ]]; then
  [[ -f "$work/export/Folium.ipa" ]] || fail "O arquivo assinado não foi criado."
  print "Tudo certo: o app foi assinado para a App Store ($(du -h "$work/export/Folium.ipa" | cut -f1 | tr -d ' '))."
else
  print "Enviado. A versão $build aparece no TestFlight depois que a Apple terminar de processar."
fi
