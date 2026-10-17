#!/bin/sh
# Release a version in one go: VERSION in build.js, CHANGELOG "[Unreleased]" -> "[X.Y.Z] – date", build with tests,
# zip for Nexus (downloads/nexus/ShadowSovereign-X.Y.Z.zip), commit, tag, push, GitHub release with the changelog part.
#   sh tools/release.sh 1.5.1
set -e
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
V=$1; [ -n "$V" ] || { echo "usage: sh tools/release.sh X.Y.Z"; exit 2; }
grep -q '^## \[Unreleased\]' CHANGELOG.md || { echo "CHANGELOG has no [Unreleased] section"; exit 2; }
tasklist | grep -qi EoCApp && { echo "close the game first (pak is locked)"; exit 2; }
node tools/release-bump.js "$V"
node tools/build.js > "$TEMP/sm_build.log" 2>&1 || true
tail -4 "$TEMP/sm_build.log"
grep -q "all checks passed" "$TEMP/sm_build.log" || { echo "build checks failed – see $TEMP/sm_build.log"; git checkout tools/build.js CHANGELOG.md; exit 1; }
mkdir -p downloads/nexus; rm -f downloads/nexus/ShadowSovereign-*.zip
(cd build && powershell -NoProfile -Command "Compress-Archive -Path 'ShadowSovereign.pak' -DestinationPath '../downloads/nexus/ShadowSovereign-$V.zip'")
NOTES="$TEMP/sm_notes.md"
sed -n "/^## \[$V\]/,/^## \[/p" CHANGELOG.md | sed '1d;$d' > "$NOTES"
git add -A tools/build.js CHANGELOG.md
git -c user.email=100094002+Lestol@users.noreply.github.com commit -qm "Релиз $V

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
git tag "v$V" && git push -q && git push -q origin "v$V"
gh release create "v$V" build/ShadowSovereign.pak -R Lestol/dos2-shadow-sovereign -t "Повелитель Теней $V" -F "$NOTES"
echo "released $V -> downloads/nexus/ShadowSovereign-$V.zip"
