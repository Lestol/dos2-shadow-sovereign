#!/bin/sh
# Short trailer of the mod for Nexus/YouTube (downloads/nexus/trailer.mp4, H.264, no game, no fal) from the
# recordings shots/rec_<name>.mp4 that tools/nexusgif.sh already made (1600x900, ~15 fps, silent).
#   sh tools/trailer.sh             build the trailer + contact sheet shots/trailer_sheet.png (a frame every 1.5 s)
#   sh tools/trailer.sh sheet       only the contact sheet of the ready trailer (look at it before handing out)
#   MUSIC=path/to/track.mp3 sh tools/trailer.sh    lay a track under it (fade in/out, volume 0.5); none by default
#   W=1920 H=1080 sh tools/trailer.sh              output size (default 1280x720)
# FFMPEG – path to ffmpeg.exe. Pick pieces on a recording's contact sheet: sh tools/recsheet.sh <recording> [step].
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
FFMPEG=${FFMPEG:-/c/Users/Daniil/ffmpeg/bin/ffmpeg.exe}
W=${W:-1280}; H=${H:-720}; FPS=30
XF=0.3      # crossfade between pieces, s
CARD=2.5    # end card, s
OUT=downloads/nexus/trailer.mp4
FONT=tools/fonts/Cinzel.ttf   # relative: a C:/ path breaks the drawtext option parser
GOLD=0xd8b36a; BG=0x120e19
TMP=downloads/nexus/trailer_txt; mkdir -p "$TMP"   # caption files (relative path: drawtext reads it as is)

# recording | one continuous piece a-b, s | crop w:h:x:y of the 1600x900 frame, 16:9 (below the name line, above the
# turn banner and the hotbar, left of the minimap: y 112..702, x < 1360) | caption (English, one line, no long dash)
# The first piece is the hook: straight into the shadows rising. Keep clear of the portrait (top-left, x < 90, y < 139).
SEGS="
bind2_v5|2.8-6.4|1000:563:120:139|Raise the fallen as your shadows
bind_v3|2.2-7.4|896:504:330:160|Every shadow joins your army
collapse_v5|0.5-4.8|1048:590:280:112|Shadow Collapse shatters their armour
collapse2_v5|1.6-6.6|1048:590:100:112|Break the armour, then break the line
eclipse_v5|1.8-6.0|840:472:380:184|Eclipse blinds every enemy
eclipse2_v5|1.8-6.8|896:504:250:140|Night falls, your shadows strike harder
aura_sovereign_v2|0.3-3.8|1048:590:250:112|The aura of the Sovereign
"

sheet() {
  "$FFMPEG" -nostdin -y -loglevel error -i "$OUT" -vf "fps=1/1.5,scale=400:-2,drawtext=fontfile=/Windows/Fonts/arial.ttf:text='%{pts\:hms}':x=6:y=6:fontsize=16:fontcolor=white:box=1:boxcolor=black@0.6,tile=4x6" -frames:v 1 shots/trailer_sheet.png
  echo "shots/trailer_sheet.png"
}
[ "$1" = sheet ] && { sheet; exit 0; }

# dark gradient over the lower 30% of the frame: the gold caption stays readable on light sand
"$FFMPEG" -nostdin -y -loglevel error -f lavfi -i "color=black:s=${W}x$H:d=1,format=rgba" -vf "geq=r=0:g=0:b=0:a='if(gt(Y,H*0.7),165*pow((Y-H*0.7)/(H*0.3),1.3),0)'" -frames:v 1 "$TMP/shade.png" || exit 1
fs=$((H * 40 / 720))   # caption size at 720p: 40
inputs=""; fc=""; n=0; offs=0; prev=""
while IFS='|' read -r rec piece crop cap; do
  [ -n "$rec" ] || continue
  [ -f "shots/rec_$rec.mp4" ] || { echo "no shots/rec_$rec.mp4"; exit 1; }
  a=${piece%-*}; b=${piece#*-}; d=$(awk "BEGIN { print $b - $a }")
  printf '%s' "$cap" > "$TMP/cap$n.txt"
  inputs="$inputs -ss $a -t $d -i shots/rec_$rec.mp4 -loop 1 -i $TMP/shade.png"; g=$((n * 2 + 1))
  # caption fades in after the crossfade and out before the next one
  fc="$fc[$((n * 2)):v]crop=$crop,scale=$W:$H:flags=lanczos,setsar=1,fps=$FPS,setpts=PTS-STARTPTS[r$n];[r$n][$g:v]overlay=shortest=1,format=yuv420p,drawtext=fontfile=$FONT:textfile=$TMP/cap$n.txt:fontsize=$fs:fontcolor=$GOLD:borderw=1:bordercolor=black@0.5:shadowcolor=black@0.8:shadowx=2:shadowy=2:x=$((H * 48 / 720)):y=h-th-$((H * 44 / 720)):alpha='min(1,max(0,min((t-0.35)/0.4,($d-0.25-t)/0.3)))'[s$n];"
  if [ $n -eq 0 ]; then prev="s0"; offs=$d
  else
    o=$(awk "BEGIN { print $offs - $XF }")
    fc="$fc[$prev][s$n]xfade=transition=fade:duration=$XF:offset=$o[x$n];"; prev="x$n"
    offs=$(awk "BEGIN { print $o + $d }")
  fi
  n=$((n + 1))
done <<EOF
$SEGS
EOF

# end card: title, line, link on the house background, fades out to black
printf 'Shadow Sovereign' > "$TMP/c1.txt"
printf 'a summoner class for Divinity: Original Sin 2 DE' > "$TMP/c2.txt"
printf 'https://lestol.github.io/shadow-sovereign/' > "$TMP/c3.txt"
fc="$fc color=c=$BG:s=${W}x$H:r=$FPS:d=$CARD,format=yuv420p,\
drawtext=fontfile=$FONT:textfile=$TMP/c1.txt:fontsize=$((H * 84 / 720)):fontcolor=$GOLD:shadowcolor=black@0.8:shadowx=3:shadowy=3:x=(w-tw)/2:y=h/2-th-$((H * 30 / 720)),\
drawtext=fontfile=$FONT:textfile=$TMP/c2.txt:fontsize=$((H * 30 / 720)):fontcolor=0xe8dcc0:x=(w-tw)/2:y=h/2+$((H * 6 / 720)),\
drawtext=fontfile=$FONT:textfile=$TMP/c3.txt:fontsize=$((H * 26 / 720)):fontcolor=$GOLD:x=(w-tw)/2:y=h/2+$((H * 62 / 720)),\
fade=t=out:st=$(awk "BEGIN { print $CARD - 0.7 }"):d=0.7[card];"
o=$(awk "BEGIN { print $offs - $XF }")
total=$(awk "BEGIN { print $o + $CARD }")
fc="$fc[$prev][card]xfade=transition=fade:duration=$XF:offset=$o,fade=t=in:st=0:d=0.3[v]"

if [ -n "$MUSIC" ]; then
  [ -f "$MUSIC" ] || { echo "no $MUSIC"; exit 1; }
  inputs="$inputs -i $MUSIC"; n=$((n * 2))
  fc="$fc;[$n:a]atrim=0:$total,asetpts=PTS-STARTPTS,volume=0.5,afade=t=in:d=1,afade=t=out:st=$(awk "BEGIN { print $total - 1.5 }"):d=1.5[a]"
  amap="-map [a] -c:a aac -b:a 160k"
else amap="-an"
fi

# shellcheck disable=SC2086
"$FFMPEG" -nostdin -y -loglevel error $inputs -filter_complex "$fc" -map "[v]" $amap -t "$total" \
  -c:v libx264 -preset slow -crf 19 -pix_fmt yuv420p -movflags +faststart "$OUT" || exit 1
echo "$OUT: ${total} s, $(( $(stat -c %s "$OUT") / 1024 )) KB"
sheet
