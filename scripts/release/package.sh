#!/bin/zsh
# Builds a Release Kapt.app, signs it, and packages build/Kapt.dmg (+ .sha256).
#
# Environment:
#   KAPT_SIGN_IDENTITY   codesign identity (default "-": ad-hoc). Use "Developer ID Application" for releases.
#   KAPT_BUILD_NUMBER    CFBundleVersion (default: commit count, so it always increases)
#   KAPT_NOTARY_KEY      path to an App Store Connect API key (.p8); with KAPT_NOTARY_KEY_ID and
#   KAPT_NOTARY_ISSUER   KAPT_NOTARY_ISSUER, the disk image is notarized and stapled.
set -euo pipefail
root=${0:A:h:h:h}
cd $root

identity=${KAPT_SIGN_IDENTITY:--}
build_number=${KAPT_BUILD_NUMBER:-$(git rev-list --count HEAD)}
derived=build/release
app=$derived/Build/Products/Release/Kapt.app
dmg=build/Kapt.dmg
stage=build/dmg

[[ -x App/Resources/Helpers/gifski ]] || { echo "App/Resources/Helpers/gifski is missing: run 'make gifski'" >&2; exit 1; }
# Regenerate after the helper exists: project.yml only copies Helpers/ if it was there at generation time.
xcodegen generate

# Sign by hand afterwards: one place controls flags for the app and the bundled helper.
xcodebuild -project Kapt.xcodeproj -scheme Kapt -configuration Release -derivedDataPath $derived \
  CODE_SIGNING_ALLOWED=NO CURRENT_PROJECT_VERSION=$build_number build

flags=(--force --options runtime)
[[ $identity == - ]] || flags+=(--timestamp)
codesign $flags --sign $identity $app/Contents/Helpers/gifski
codesign $flags --sign $identity --entitlements App/Resources/Kapt.entitlements $app
codesign --verify --strict --deep --verbose=2 $app
[[ $(lipo -archs $app/Contents/MacOS/Kapt) == arm64 ]]

rm -rf $stage $dmg
mkdir -p $stage
ditto --norsrc --noextattr $app $stage/Kapt.app
ln -s /Applications $stage/Applications
# hdiutil sometimes fails with "Resource busy" on CI runners; retry.
for i in 1 2 3; do
  hdiutil create -volname Kapt -srcfolder $stage -fs HFS+ -format UDZO -ov $dmg && break
  sleep 3
done
[[ -f $dmg ]]
rm -rf $stage

if [[ $identity != - ]]; then
  codesign --force --timestamp --sign $identity $dmg
fi
if [[ -n ${KAPT_NOTARY_KEY:-} ]]; then
  xcrun notarytool submit $dmg --key $KAPT_NOTARY_KEY --key-id $KAPT_NOTARY_KEY_ID \
    --issuer $KAPT_NOTARY_ISSUER --wait
  xcrun stapler staple $dmg
  spctl --assess --type open --context context:primary-signature --verbose=2 $dmg
fi

(cd build && shasum -a 256 Kapt.dmg > Kapt.dmg.sha256)
version=$(defaults read $root/$app/Contents/Info CFBundleShortVersionString)
echo "Kapt $version ($build_number) signed with '$identity': $dmg"
