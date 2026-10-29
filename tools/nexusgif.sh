#!/bin/sh
# Gifs for the Nexus description (downloads/nexus/description/gif_*.gif), free (ffmpeg, no fal).
#   sh tools/nexusgif.sh            English game: scene tests record shots/rec_<name>.mp4 (t:Rec in Tests.lua,
#                                   intest.sh runs ffmpeg gdigrab on the game window), language back, game closed, gifs made
#   sh tools/nexusgif.sh gif        only make the gifs from the recordings (ONLY="gif_bind2 gif_eclipse2" – just these)
#   sh tools/nexusgif.sh frames     3 frames of every gif -> shots/gifcheck_<gif>_<n>.png (look at them before handing out)
#   NX_GIFS="nx_gif_bind" sh tools/nexusgif.sh     only these scene tests; BUILD=1 – build the mod first
# FFMPEG – path to ffmpeg.exe (not in PATH, not in the repo). A gif over 5 MB is made again narrower and slower.
# Pick the pieces of a recording on its contact sheet: sh tools/recsheet.sh <recording> [step].
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
FFMPEG=${FFMPEG:-/c/Users/Daniil/ffmpeg/bin/ffmpeg.exe}
OUT=downloads/nexus/description
mkdir -p "$OUT"

# gif name | recording | one piece a-b in seconds | crop w:h:x:y of the
# 1600x900 frame (below the name line, above the turn banner and the hotbar, left of the minimap: y 112..702, x < 1360)
# A gif is ONE continuous piece: a splice (a-b,c-d still works) shows as a jump – the user did not like it (2026-10-29).
# Fit 5 MB by width (down to 640) and fps (10), not by cutting. Start right before the cast, end when the effect is done.
GIFS="
gif_bind|bind_v3|2.0-7.9|1000:590:300:112
gif_collapse|collapse_v5|0.0-4.5|800:590:540:72
gif_eclipse|eclipse_v5|1.8-6.3|800:472:400:184
gif_aura|aura_sovereign_v2|0.4-3.9|760:590:420:112
gif_bind2|bind2_v5|2.5-12.5|960:590:30:112
gif_collapse2|collapse2_v2|1.6-7.6|900:590:150:112
gif_eclipse2|eclipse2_v5|1.8-7.8|820:500:300:140
"

makegif() { # name rec pieces crop width fps colors
  # each piece trimmed to start at 0, then joined (gdigrab gives ~16 frames a second with real timestamps)
  fc=$(echo "$3" | tr ',' '\n' | awk -F- '{ printf "[0:v]trim=%s:%s,setpts=PTS-STARTPTS[p%d];", $1, $2, NR; n = NR }
    END { for (i = 1; i <= n; i++) printf "[p%d]", i; printf "concat=n=%d:v=1[j];", n }')
  "$FFMPEG" -nostdin -y -loglevel error -i "shots/rec_$2.mp4" -filter_complex \
    "${fc}[j]crop=$4,hqdn3d=1:1:6:6,fps=$6,scale=$5:-2:flags=lanczos,split[a][b];[a]palettegen=max_colors=$7:stats_mode=full[p];[b][p]paletteuse=dither=none" \
    "$OUT/$1.gif"
}

gifs() {
  echo "$GIFS" | while IFS='|' read -r name rec pieces crop; do
    [ -n "$name" ] || continue
    [ -z "$ONLY" ] || case " $ONLY " in *" $name "*) ;; *) continue ;; esac
    [ -f "shots/rec_$rec.mp4" ] || { echo "$name: no shots/rec_$rec.mp4"; continue; }
    # game footage changes in every pixel (foliage, sparkles): few colours without dithering keep it under 5 MB
    for try in "800 15 96" "800 12 64" "800 12 48" "800 10 40" "720 12 48" "720 10 40" "640 12 48" "640 10 40" "640 10 32"; do
      set -- $try; makegif "$name" "$rec" "$pieces" "$crop" $1 $2 $3
      size=$(stat -c %s "$OUT/$name.gif" 2>/dev/null || echo 0)
      [ "$size" -le 5000000 ] && break  # 5 MB in decimal: the strict reading of the Nexus limit
    done
    echo "$name: $(( size / 1024 )) KB, width $1, $2 fps, $3 colours"
  done
}

frames() {
  echo "$GIFS" | while IFS='|' read -r name rec pieces crop; do
    [ -f "$OUT/$name.gif" ] || continue
    nf=$("$FFMPEG" -nostdin -i "$OUT/$name.gif" -map 0:v -f null - 2>&1 | grep -ao "frame= *[0-9]*" | tail -1 | grep -o "[0-9]*")
    n=0
    for at in 0.15 0.5 0.9; do
      n=$((n + 1)); k=$(awk "BEGIN { print int($nf * $at) }")
      "$FFMPEG" -nostdin -y -loglevel error -i "$OUT/$name.gif" -vf "select=eq(n\,$k)" -frames:v 1 "shots/gifcheck_${name}_$n.png"
    done
    echo "shots/gifcheck_${name}_1..3.png ($nf frames)"
  done
}

case "$1" in
  gif) gifs; exit 0 ;;
  frames) frames; exit 0 ;;
esac

G="/c/Program Files (x86)/Steam/steamapps/common/Divinity Original Sin 2/DefEd/Data/Localization/language.lsx"
cp "$G" backups/language.lsx.before_nexusgif
sed -i 's|<attribute id="Value" value="[A-Za-z]*" type="20" />|<attribute id="Value" value="English" type="20" />|' "$G"
taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 3
FFMPEG="$FFMPEG" SHOT_SCALE=1 TEST_TIMEOUT=1500 sh tools/intest.sh ${NX_GIFS:-nx_gif_aura nx_gif_ult nx_gif_bind} 2>&1 | grep -av "^  ok "
sleep 3  # the last recording finishes
taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 2
cp backups/language.lsx.before_nexusgif "$G"
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null
ls -la shots/rec_*.mp4
gifs
