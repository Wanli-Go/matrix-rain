#!/bin/zsh
# ./build.sh                build (sandboxed, ad-hoc signed) and install to /Applications
# ./build.sh --no-install   just build, into ./build
# ./build.sh --dmg          build the installer for GitHub Releases, with the shared settings only (ignores Local.xcconfig)
# App Store builds: ./release.sh
set -e
cd "${0:A:h}"
xcodegen generate --quiet
extra=()
[[ $1 == --dmg ]] && extra=(PRODUCT_BUNDLE_IDENTIFIER=io.github.wanli-go.matrixrain "MR_COPYRIGHT=© 2026 PandaEMOnium.")
xcodebuild -project MatrixRain.xcodeproj -scheme MatrixRain -configuration Release -destination 'generic/platform=macOS' -quiet \
  SYMROOT="$PWD/build/products" OBJROOT="$PWD/build/obj" CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= $extra build
APP=build/products/Release/MatrixRain.app

if [[ $1 == --dmg ]]; then
  v=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' $APP/Contents/Info.plist)
  S=build/dmg; rm -rf $S build/rw.dmg build/MatrixRain-$v.dmg; mkdir -p $S/.background
  ditto $APP $S/MatrixRain.app && ln -s /Applications $S/Applications && cp dmg/background.tiff $S/.background/
  hdiutil create -quiet -volname MatrixRain -srcfolder $S -fs HFS+ -format UDRW -ov build/rw.dmg
  dev=$(hdiutil attach -readwrite -noverify -noautoopen build/rw.dmg | awk '/Apple_HFS/ {print $1}')
  osascript dmg/layout.applescript
  sync; hdiutil detach -quiet $dev
  hdiutil convert -quiet build/rw.dmg -format UDZO -imagekey zlib-level=9 -o build/MatrixRain-$v.dmg && rm build/rw.dmg
  echo build/MatrixRain-$v.dmg; exit 0
fi

[[ $1 == --no-install ]] && exit 0
pkill -x MatrixRain && sleep 1 || true
rm -rf /Applications/MatrixRain.app && ditto $APP /Applications/MatrixRain.app
echo installed /Applications/MatrixRain.app
