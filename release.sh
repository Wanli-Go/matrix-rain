#!/bin/zsh
# App Store build: archives with automatic signing for the team in Local.xcconfig and exports a signed .pkg to build/export.
# --upload sends it to App Store Connect instead (the app record must exist there). Bump CURRENT_PROJECT_VERSION in project.yml per upload.
set -e
cd "${0:A:h}"
xcodegen generate --quiet
rm -rf build/MatrixRain.xcarchive build/export
xcodebuild -project MatrixRain.xcodeproj -scheme MatrixRain -configuration Release -archivePath build/MatrixRain.xcarchive \
  -allowProvisioningUpdates -quiet OBJROOT="$PWD/build/obj" archive
cat > build/ExportOptions.plist <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
	<key>method</key><string>app-store-connect</string>
	<key>signingStyle</key><string>automatic</string>
	<key>destination</key><string>$([[ $1 == --upload ]] && echo upload || echo export)</string>
</dict></plist>
EOF
xcodebuild -exportArchive -archivePath build/MatrixRain.xcarchive -exportPath build/export \
  -exportOptionsPlist build/ExportOptions.plist -allowProvisioningUpdates
ls build/export
