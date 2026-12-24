#!/bin/zsh
# Builds a Developer ID signed Cone Player and a signed DMG in build/release.
#
#   scripts/release.sh              build, sign and verify (nothing leaves this Mac)
#   scripts/release.sh --notarize   also submit the DMG to Apple's notary service and staple it
#   scripts/release.sh --publish    notarize, tag the commit, create the GitHub Release with
#                                   the DMG, then publish the in-app update feed
#                                   (jeffevertse/cone-player-releases on GitHub Pages)
#   scripts/release.sh --feed       only publish the feed, for a version whose GitHub
#                                   Release exists (to finish a --publish that stopped there)
#
# The feed's downloads are the DMGs on the GitHub Releases; the feed repository holds
# only appcast.xml, so it doesn't grow with every release.
# Publishing signs the feed with the Sparkle EdDSA key stored in the login Keychain
# under the account "cone-player" (created once with Sparkle's generate_keys), and uses
# release-notes/<version>.html as the notes shown in the update window.
#
# Notarizing uses the "ConePlayer" Keychain profile created with:
#   xcrun notarytool store-credentials "ConePlayer" --apple-id <apple-id> --team-id 2C39YHVFA2
set -euo pipefail
cd "$(dirname "$0")/.."

notarize=false
publish=false
feed_only=false
case "${1:-}" in
  --notarize) notarize=true ;;
  --publish) notarize=true; publish=true ;;
  --feed) feed_only=true ;;
  "") ;;
  *) echo "usage: $0 [--notarize | --publish | --feed]" >&2; exit 2 ;;
esac

version=$(awk -F'"' '/MARKETING_VERSION/ { print $2; exit }' project.yml)
out=build/release
archive=$out/ConePlayer.xcarchive
app=$out/export/ConePlayer.app
dmg=$out/ConePlayer-$version.dmg
identity="Developer ID Application: Jeff Evertse (2C39YHVFA2)"
sparkle_version=2.11.0
feed_repo=jeffevertse/cone-player-releases
feed_base=https://jeffevertse.github.io/cone-player-releases
notes=release-notes/$version.html
source_repo=jeffevertse/cone-player
bundle_id=com.jeffevertse.ConePlayer
tag=v$version

if ($publish || $feed_only) && [[ ! -f "$notes" ]]; then
  echo "error: write the update notes in $notes first" >&2
  exit 1
fi

# Check everything the GitHub Release needs before building, so a release doesn't stop
# halfway after the slow part.
if $publish; then
  echo "==> Checking the source repository"
  if [[ -n "$(git status --porcelain)" ]]; then
    echo "error: commit or stash your changes first; the release is tagged on HEAD" >&2
    exit 1
  fi
  git fetch -q origin main --tags
  if [[ "$(git rev-parse HEAD)" != "$(git rev-parse origin/main)" ]]; then
    echo "error: HEAD isn't origin/main; push (or pull) first so the tag matches GitHub" >&2
    exit 1
  fi
  if git rev-parse -q --verify "refs/tags/$tag" >/dev/null \
     && [[ "$(git rev-parse "$tag^{commit}")" != "$(git rev-parse HEAD)" ]]; then
    echo "error: tag $tag already exists on another commit" >&2
    exit 1
  fi
  if gh release view "$tag" -R "$source_repo" >/dev/null 2>&1; then
    echo "error: GitHub Release $tag already exists" >&2
    exit 1
  fi
fi

# Creates the tag and the GitHub Release for $dmg, then checks the uploaded file.
create_github_release() {
  echo "==> Creating GitHub Release $tag"
  local sha body
  sha=$(shasum -a 256 "$dmg" | cut -d' ' -f1)
  body=$out/github-release-$version.md
  {
    echo "## Download"
    echo
    echo "**ConePlayer-$version.dmg**: signed with Developer ID and notarized by Apple. Requires a Mac with Apple silicon and macOS 26 or later. Macs on macOS 15 can keep using 0.4.2, and Intel Macs 0.3.4. If you have 0.2.0 or later, choose *Cone Player › Check for Updates…* to update in-app."
    echo
    echo "SHA-256: \`$sha\`"
    echo
    echo "## What's new in $version"
    echo
    # The update notes, from HTML list items to Markdown.
    perl -0777 -pe 's/<h2>.*?<\/h2>\s*//s; s/<\/?ul>\s*//g; s/\s*<li>\s*/\n- /g; s/<\/li>//g;
      s/<\/?strong>/**/g; s/<\/?em>/*/g; s/<[^>]+>//g; s/&amp;/&/g; s/^\s+//; s/[ \t]+$//mg; s/\s*$/\n/' "$notes"
  } > "$body"

  if ! git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
    git tag -a "$tag" -m "Cone Player $version"
  fi
  git push -q origin "refs/tags/$tag"
  gh release create "$tag" "$dmg" -R "$source_repo" --verify-tag \
    --title "Cone Player $version" --notes-file "$body"

  echo "==> Checking the uploaded DMG"
  local check
  check=$(mktemp -d)
  gh release download "$tag" -R "$source_repo" -p "ConePlayer-$version.dmg" -D "$check"
  if [[ "$(shasum -a 256 "$check/ConePlayer-$version.dmg" | cut -d' ' -f1)" != "$sha" ]]; then
    echo "error: the DMG on GitHub doesn't match $dmg" >&2
    rm -rf "$check"
    exit 1
  fi
  rm -rf "$check"
  echo "GitHub Release is live: https://github.com/$source_repo/releases/tag/$tag"
}

# Publishes appcast.xml for this version and the two before it. generate_appcast signs
# each DMG with the Keychain key; the download URLs then point at the GitHub Releases,
# so the feed is signed again after that change.
publish_feed() {
  echo "==> Publishing to the update feed"
  # One folder per version, so bumping sparkle_version fetches matching tools.
  local sparkle_dir=build/sparkle-$sparkle_version
  local tools=$sparkle_dir/bin
  if [[ ! -x $tools/generate_appcast ]]; then
    mkdir -p "$sparkle_dir"
    curl -sfL -o "$sparkle_dir/Sparkle.tar.xz" \
      "https://github.com/sparkle-project/Sparkle/releases/download/$sparkle_version/Sparkle-$sparkle_version.tar.xz"
    tar -xf "$sparkle_dir/Sparkle.tar.xz" -C "$sparkle_dir" ./bin/generate_appcast ./bin/sign_update ./bin/generate_keys
  fi

  local pages=build/pages-checkout feed=$out/feed
  rm -rf "$pages" "$feed"
  gh repo clone "$feed_repo" "$pages" -- --quiet
  mkdir -p "$feed"
  # Start from the live feed so earlier entries keep their dates.
  cp "$pages/appcast.xml" "$feed/appcast.xml"
  # This version's DMG, and the published DMGs of the two versions before it (only the
  # exact files on GitHub match their signatures).
  cp "$dmg" "$feed/"
  cp "$notes" "$feed/ConePlayer-$version.html"
  local v
  for v in $(grep -o '<sparkle:shortVersionString>[^<]*' "$feed/appcast.xml" | sed 's/.*>//' | grep -vxF "$version" | head -2); do
    gh release download "v$v" -R "$source_repo" -p "ConePlayer-$v.dmg" -D "$feed"
    cp "release-notes/$v.html" "$feed/ConePlayer-$v.html"
  done

  # No deltas (they'd need publishing too).
  $tools/generate_appcast --account cone-player \
    --download-url-prefix "https://github.com/$source_repo/releases/download/" \
    --embed-release-notes --maximum-deltas 0 --maximum-versions 3 \
    "$feed"
  local appcast=$feed/appcast.xml
  perl -pi -e 's{url="[^"]*/ConePlayer-([0-9][^"/]*)\.dmg"}{url="https://github.com/'"$source_repo"'/releases/download/v$1/ConePlayer-$1.dmg"}g' "$appcast"
  $tools/sign_update --account cone-player "$appcast"
  $tools/sign_update --account cone-player --verify "$appcast"

  # The app is Apple silicon only: its entry must say so, or Sparkle would offer it to
  # Intel Macs that can't run it.
  if ! perl -0ne 'exit !(/<item>(?:(?!<\/item>).)*?<sparkle:shortVersionString>\Q'"$version"'\E<(?:(?!<\/item>).)*?<sparkle:hardwareRequirements>arm64</s)' "$appcast"; then
    echo "error: the $version entry in appcast.xml doesn't require arm64; not publishing" >&2
    exit 1
  fi

  # The app requires a signed feed naming its bundle ID (SURequireSignedFeed,
  # SURequireFeedBundleIdentifier); never push one that would be rejected.
  if ! grep -q "sparkle-signatures:" "$appcast"; then
    echo "error: appcast.xml is not signed; not publishing" >&2
    exit 1
  fi
  if ! grep -q "<sparkle:bundleIdentifier>$bundle_id</sparkle:bundleIdentifier>" "$appcast"; then
    echo "error: appcast.xml does not name $bundle_id; not publishing" >&2
    exit 1
  fi
  local url
  for url in $(grep -o 'enclosure url="[^"]*"' "$appcast" | sed 's/enclosure url="//; s/"$//'); do
    if [[ $url != https://github.com/$source_repo/releases/download/* ]] || ! curl -sfIL -o /dev/null "$url"; then
      echo "error: $url can't be downloaded; not publishing" >&2
      exit 1
    fi
  done

  cp "$appcast" "$pages/appcast.xml"
  git -C "$pages" rm -r -q --ignore-unmatch releases
  git -C "$pages" add -A
  git -C "$pages" commit -q -m "Cone Player $version"
  git -C "$pages" push -q

  echo "==> Waiting for the feed to show $version"
  for attempt in {1..30}; do
    if curl -sf "$feed_base/appcast.xml?$(date +%s)" | grep -q "<sparkle:shortVersionString>$version</sparkle:shortVersionString>"; then
      echo "Feed is live: $feed_base/appcast.xml"
      break
    elif [[ $attempt == 30 ]]; then
      echo "warning: the feed doesn't show $version yet; GitHub Pages may still be deploying" >&2
    fi
    sleep 10
  done
}

if $feed_only; then
  if ! gh release view "$tag" -R "$source_repo" >/dev/null 2>&1; then
    echo "error: GitHub Release $tag doesn't exist; run --publish" >&2
    exit 1
  fi
  # Use the DMG that was released, whatever is in build/release now.
  dmg=$out/published/ConePlayer-$version.dmg
  rm -rf "$out/published"
  gh release download "$tag" -R "$source_repo" -p "ConePlayer-$version.dmg" -D "$out/published"
  xcrun stapler validate "$dmg"
  publish_feed
  exit 0
fi

# Clear only this version's build products; DMGs of earlier versions are kept.
rm -rf "$archive" "$out/export" "$out/dmg" "$dmg"
mkdir -p "$out"

# A rejected profile (for example a new developer agreement to accept) fails here,
# not after the slow build.
if $notarize; then
  echo "==> Checking the notary profile"
  if ! xcrun notarytool history --keychain-profile "ConePlayer" >/dev/null; then
    echo "error: the \"ConePlayer\" notary profile doesn't work; if Apple reports 403, accept the new agreement at developer.apple.com" >&2
    exit 1
  fi
fi

echo "==> Generating project"
xcodegen generate --quiet

echo "==> Archiving Release $version"
xcodebuild archive -quiet \
  -project ConePlayer.xcodeproj -scheme ConePlayer -configuration Release \
  -archivePath "$archive" -destination 'generic/platform=macOS' \
  -clonedSourcePackagesDirPath build/SourcePackages -allowProvisioningUpdates

echo "==> Exporting with Developer ID"
xcodebuild -exportArchive -quiet \
  -archivePath "$archive" -exportPath "$out/export" \
  -exportOptionsPlist scripts/ExportOptions.plist -allowProvisioningUpdates

echo "==> Checking the version"
app_version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
build_number=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$app/Contents/Info.plist")
if [[ "$app_version" != "$version" ]]; then
  echo "error: the app says version $app_version but project.yml says $version" >&2
  exit 1
fi
echo "Version $app_version (build $build_number)"
if [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")" != "$bundle_id" ]]; then
  echo "error: the app's bundle ID isn't $bundle_id" >&2
  exit 1
fi

echo "==> Checking it's Apple silicon only"
for binary in "$app/Contents/MacOS/ConePlayer" "$app/Contents/Frameworks/VLCKit.framework/Versions/A/VLCKit"; do
  if [[ "$(lipo -archs "$binary")" != arm64 ]]; then
    echo "error: ${binary#$app/} has $(lipo -archs "$binary"), not only arm64" >&2
    exit 1
  fi
done

echo "==> Verifying the app's signature"
codesign --verify --deep --strict --verbose=2 "$app"
codesign -dv --verbose=2 "$app" 2>&1 | grep -E "^(Authority=Developer ID Application|TeamIdentifier|Runtime Version|Timestamp)"
if codesign -d --entitlements - "$app" 2>/dev/null | grep -q "get-task-allow"; then
  echo "error: release build still has get-task-allow" >&2
  exit 1
fi

echo "==> Building the DMG"
staging=$out/dmg
mkdir -p "$staging"
cp -R "$app" "$staging/Cone Player.app"
ln -s /Applications "$staging/Applications"
# Give hdiutil an explicit size: when it estimates one from the folder it can guess too
# small and fail with "device full". It can also fail with "Resource busy", so retry.
size_mb=$(( $(du -sm "$staging" | cut -f1) * 13 / 10 + 20 ))
for attempt in 1 2 3; do
  # LZMA (ULMO, macOS 10.15+): about 28% smaller than the usual zlib (UDZO).
  if hdiutil create -quiet -volname "Cone Player" -srcfolder "$staging" -size "${size_mb}m" -ov -format ULMO "$dmg"; then
    break
  elif [[ $attempt == 3 ]]; then
    echo "error: couldn't create the DMG" >&2
    exit 1
  fi
  echo "hdiutil failed (attempt $attempt), retrying…"
  sleep 3
done
codesign --sign "$identity" --timestamp "$dmg"
codesign --verify --verbose=2 "$dmg"

if $notarize; then
  echo "==> Submitting to Apple's notary service (this can take a few minutes)"
  xcrun notarytool submit "$dmg" --keychain-profile "ConePlayer" --wait
  echo "==> Stapling the notarization ticket"
  xcrun stapler staple "$dmg"
  xcrun stapler validate "$dmg"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$dmg"
else
  echo "==> Not notarized. Gatekeeper's verdict until then:"
  spctl --assess --type execute --verbose=2 "$app" 2>&1 || true
fi

if $publish; then
  create_github_release
  publish_feed
fi

echo "==> Done: $dmg"
