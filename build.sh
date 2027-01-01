#!/bin/bash
# ./build.sh        builds dist/ (Mac app, its zip, and the web page)
# ./build.sh test   also runs the Mac self-test
# SIGN_ID="Developer ID Application: ..." ./build.sh   signs with that identity
# RELAY_KEY=... ./build.sh   lets the app send messages to support. Without it, the app offers email instead.
set -euo pipefail
cd "$(dirname "$0")"
NAME="Brimlook"; MIN=13.3; SIGN_ID="${SIGN_ID:--}"
for d in build/locked build/tree/locked; do [ ! -d $d ] || chmod 755 $d; done
rm -rf build dist; mkdir -p build dist
python3 tools/package.py
bundle() { mkdir -p "$1/Contents/MacOS" "$1/Contents/Resources"; cp build/index.html mac/AppIcon.icns "$1/Contents/Resources/"; cp mac/Info.plist "$1/Contents/"; }
APP="dist/$NAME.app"; bundle "$APP"
[ -z "${RELAY_KEY:-}" ] || plutil -insert BLRelayEnrolmentKey -string "$RELAY_KEY" "$APP/Contents/Info.plist"
for a in arm64 x86_64; do xcrun swiftc -O -swift-version 5 -target "$a-apple-macosx$MIN" mac/*.swift -o "build/pv-$a"; done
lipo -create build/pv-arm64 build/pv-x86_64 -output "$APP/Contents/MacOS/PrintViewer"
STAMP=(); [ "$SIGN_ID" = "-" ] || STAMP=(--timestamp)
codesign --force --options runtime ${STAMP[@]+"${STAMP[@]}"} -s "$SIGN_ID" "$APP"
codesign --verify --strict "$APP"
ditto -c -k --keepParent "$APP" "dist/$NAME for Mac.zip"
echo "built dist/"
if [ "${1:-}" = test ]; then
  T=build/SelfTest.app; bundle "$T"
  plutil -replace CFBundleIdentifier -string com.longroadsoftware.print-viewer.selftest "$T/Contents/Info.plist"
  xcrun swiftc -D SELFTEST -swift-version 5 -target "$(uname -m)-apple-macosx$MIN" mac/*.swift -o "$T/Contents/MacOS/PrintViewer"
  codesign --force -s - "$T"
  # A tree for the search: 7 levels deep, one hidden folder, one app, one locked folder, and 320 files to page through
  R=build/tree; F=tests/fixtures; mkdir -p $R/a/b/c/d/e/f $R/.hidden $R/Some.app/Contents $R/locked $R/many
  cp $F/binary.stl $R/top.stl; cp $F/binary.stl $R/a/b/c/d/e/f/deep.STL; cp $F/two-plates-two-colors.3mf $R/a/b/plates.3mf
  cp $F/binary.stl $R/.hidden/no.stl; cp $F/binary.stl $R/Some.app/Contents/no.stl; echo x > $R/a/notes.txt
  for i in $(seq 320); do cp $F/ascii.stl $R/many/m$i.stl; done; chmod 000 $R/locked
  mkdir -p build/locked; chmod 000 build/locked
  JS=$(sed -e "s|__FIX__|$PWD/tests/fixtures|g" -e "s|__LOCK__|$PWD/build/locked|g" -e "s|__TREE__|$PWD/build/tree|g" tests/selftest.js)
  "$T/Contents/MacOS/PrintViewer" "$PWD/build" "$JS" > build/selftest.log 2>&1 & P=$!
  for _ in $(seq 80); do kill -0 $P 2>/dev/null || break; sleep .5; done
  kill $P 2>/dev/null || true
  rmdir build/locked; chmod 755 build/tree/locked; rm -rf build/tree
  rm -rf ~/Library/{WebKit,Caches,HTTPStorages}/com.longroadsoftware.print-viewer.selftest
  cat build/test.txt; echo
  grep -q '^ALL PASS' build/test.txt
fi
