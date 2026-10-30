#!/bin/sh
# Player web pages -> GitHub Pages (public repo Lestol/shadow-sovereign, https://lestol.github.io/shadow-sovereign/).
# sh tools/pages.sh            build every page from the mod sources, commit and push the public repo
# PAGES_DIR=...  local clone (default: ../shadow-sovereign-pages next to the mod folder); NEXUS=<mod url> for the footer
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
W=${PAGES_DIR:-$ROOT/../shadow-sovereign-pages}
NEXUS=${NEXUS:-https://www.nexusmods.com/divinityoriginalsin2definitiveedition/mods/557}
[ -d "$W/.git" ] || { git clone -q https://github.com/Lestol/shadow-sovereign.git "$W"; git -C "$W" config user.name "$(git -C "$ROOT" config user.name)"; git -C "$W" config user.email "$(git -C "$ROOT" config user.email)"; }
win() { cygpath -w "$1" 2>/dev/null || echo "$1"; }
cd "$ROOT"
node tools/skillsheet.js "$(win "$W/skills.html")"
for p in item:items shadow:bestiary guide:guide change:changelog; do
  s=${p%%:*}; o=${p##*:}
  [ -f "tools/${s}sheet.js" ] && node "tools/${s}sheet.js" "$(win "$W/$o.html")"
done
sed "s#__NEXUS__#$NEXUS#g" tools/pagesindex.html > "$W/index.html"
cp tools/pagesnav.js "$W/nav.js"
# cache-bust: browsers keep nav.js, so every page asks for nav.js?v=<hash of its content>
NAVV=$(git hash-object tools/pagesnav.js | cut -c1-8)
for f in "$W"/*.html; do sed -i "s|src=\"nav.js[^\"]*\"|src=\"nav.js?v=$NAVV\"|" "$f"; done
: > "$W/.nojekyll"
cd "$W"
git add -A
if git diff --cached --quiet; then echo "pages: nothing changed"; exit 0; fi
git commit -qm "Pages: rebuild from mod sources" && git push -q -u origin HEAD:main
echo "pages: pushed -> https://lestol.github.io/shadow-sovereign/"
