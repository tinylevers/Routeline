#!/usr/bin/env bash
# Build the release file: the iPhone and iPad app with no signature at all, as a zip called Routeline-<version>-unsigned.ipa,
# and its SHA-256.
#
#   tools/make_unsigned_ipa.sh        # writes build/release/
#
# Apple only runs signed apps, so this file does not run as it is: a sideloading tool (AltStore, Sideloadly) signs it with the
# Apple ID of whoever installs it. Nothing of the author's is in it.
#
# The app bundles three data files that are not in Git: the basemap (tools/fetch_basemap.sh), the timetable seed
# (tools/fetch_timetable.sh) and the punctuality statistics (tools/build_punctuality.sh). They must be in data/ first.
set -euo pipefail
cd "$(dirname "$0")/.."

for file in data/maps/madison.pmtiles data/seed/mmt_gtfs.zip data/punctuality/punctuality.json; do
  [ -f "$file" ] || { echo "missing $file: see the tools named at the top of this script"; exit 1; }
done

# A release must not carry a timetable that has run out.
end="$(unzip -p data/seed/mmt_gtfs.zip feed_info.txt |
  python3 -c "import csv, io, sys; print(next(csv.DictReader(io.TextIOWrapper(sys.stdin.buffer, 'utf-8-sig'))).get('feed_end_date', ''))")"
if [ -n "$end" ] && [ "$end" -lt "$(date +%Y%m%d)" ]; then
  echo "error: the timetable in data/seed ended on $end; run tools/fetch_timetable.sh"
  exit 1
fi

version="$(awk -F'"' '/MARKETING_VERSION/ {print $2; exit}' project.yml)"
out="build/release"
rm -rf "$out"
mkdir -p "$out/Payload"

xcodegen generate >/dev/null

# -file-prefix-map keeps the paths of this machine out of the binary.
xcodebuild -project Routeline.xcodeproj -scheme Routeline -configuration Release -destination 'generic/platform=iOS' \
  -archivePath "$out/Routeline.xcarchive" -derivedDataPath build/DerivedRelease archive \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  OTHER_SWIFT_FLAGS="-file-prefix-map $PWD=. -file-prefix-map $HOME=~" \
  OTHER_CFLAGS="-ffile-prefix-map=$PWD=. -ffile-prefix-map=$HOME=~" >"$out/build.log" 2>&1 ||
  { echo "the build failed; see $out/build.log"; exit 1; }

cp -R "$out/Routeline.xcarchive/Products/Applications/Routeline.app" "$out/Payload/"

# Nothing of this machine may be left anywhere in the payload (binaries and frameworks included, which `strings` does not
# show but `grep -a` does). Stop here if something is.
if LC_ALL=C grep -a -r -l -F -e "$HOME" "$out/Payload" >"$out/leftovers.txt"; then
  echo "error: the payload still holds the home folder of this machine:"
  cat "$out/leftovers.txt"
  exit 1
fi
rm -f "$out/leftovers.txt"
(cd "$out" && zip -qry "Routeline-$version-unsigned.ipa" Payload &&
  shasum -a 256 "Routeline-$version-unsigned.ipa" >"Routeline-$version-unsigned.ipa.sha256")
rm -rf "$out/Payload"
echo "$out/Routeline-$version-unsigned.ipa"
cat "$out/Routeline-$version-unsigned.ipa.sha256"
