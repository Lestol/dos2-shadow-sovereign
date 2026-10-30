#!/bin/sh
# Trailer of the mod for Nexus/YouTube, 60 s on a 96 BPM grid (docs/TRAILER.md): downloads/nexus/trailer.mp4 (H.264)
# from the recordings shots/rec_<name>.mp4 (tests nx_trl_* and nx_gif_* in Tests.lua, 1600x900, ~15 fps, silent).
#   sh tools/trailer.sh             build the trailer + contact sheet shots/trailer_sheet.png (a frame every 1.25 s)
#   sh tools/trailer.sh sheet       only the contact sheet of the ready trailer (look at it before handing out)
#   sh tools/trailer.sh frames      full-size frames at every cut and caption -> shots/trailer_f_<time>.png
#   MUSIC=path/to/track.mp3 sh tools/trailer.sh    lay the track under it (60 s, see docs/TRAILER.md section 4)
#   W=1280 H=720 sh tools/trailer.sh               output size (default 1920x1080)
# FFMPEG – path to ffmpeg.exe. Pick pieces on a recording's contact sheet: sh tools/recsheet.sh <recording> [step] [start].
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
FFMPEG=${FFMPEG:-/c/Users/Daniil/ffmpeg/bin/ffmpeg.exe}
W=${W:-1920}; H=${H:-1080}
FPS=24      # a beat (0.625 s at 96 BPM) is 15 frames: every cut falls on a frame
XF=0.5      # dissolve into the end card, s (the last shot runs XF longer, so the card still starts on its beat)
CARD=2.5    # end card, s; the trailer is 57.5 + CARD = 60 s
OUT=downloads/nexus/trailer.mp4
FONT=tools/fonts/Cinzel.ttf   # relative: a C:/ path breaks the drawtext option parser
GOLD=0xd8b36a; BG=0x120e19
TMP=downloads/nexus/trailer_txt; mkdir -p "$TMP"   # caption files (relative path: drawtext reads it as is)

# Shot list (docs/TRAILER.md section 2): number | recording or "black" | start in the recording, s | length, s (a multiple
# of 0.625) | crop w:h:x:y of the 1600x900 frame, 16:9 (in a fight: y 112..702 – below the turn order, above the
# "turn" banner and the hotbar, x < 1360 – left of the minimap; out of a fight only the portrait (x < 90, y < 139), the
# minimap and the hotbar (y > 790) are on screen) | fade: in / out (to black) or empty for a hard cut
SHOTS="
1|black|0|1.25||
2|trl_open1_v1|1.0|5.0|896:504:560:280|in
3|trl_open2_v1|2.0|2.5|1104:621:100:150|out
4|black|0|1.25||
5|bind2_v5|2.8|3.75|1000:563:120:139|
6|bind_v3|2.4|2.5|896:504:330:160|
7|bind_v3|5.2|3.75|768:432:420:220|
8|trl_kind_SPAWN_v1|5.0|1.25|1104:621:80:130|
9|trl_kind_NECRO_v1|5.0|1.25|1104:621:80:130|
10|trl_kind_BEAST_v1|5.0|1.25|1104:621:80:130|
11|trl_kind_WARLOCK_v1|5.0|1.25|1104:621:80:130|
12|trl_army1_v1|4.9|2.5|896:504:420:150|
13|trl_army2_v1|0.5|2.5|1104:621:250:130|
14|trl_brk1|1.8|2.5|1104:621:250:112|
15|trl_brk2|1.9|1.25|1104:621:250:112|
16|trl_brk3|1.8|1.25|1104:621:250:112|
17|trl_brk3_v1|3.4|2.5|1048:590:150:112|
18|trl_brk4_v1|4.2|2.5|1104:621:250:112|
19|collapse2_v5|3.0|2.5|1048:590:100:112|
20|eclipse2_v5|2.0|2.5|896:504:250:140|
21|trl_ecl|8.0|2.5|896:504:300:180|
22|trl_awk1_v1|1.0|2.5|1048:590:250:112|
23|trl_awk2_v1|4.4|1.25|1048:590:250:112|
24|trl_bat1_v1|2.0|1.25|1048:590:250:112|
25|trl_bat1_v1|5.0|0.625|1048:590:250:112|
26|trl_bat1_v1|10.0|0.625|1048:590:250:112|
27|trl_bat1_v1|17.0|1.25|1048:590:250:112|
28|trl_last|3.6|1.25|1104:621:100:150|
29|trl_rise|4.4|1.25|1104:621:100:150|
"
# Captions over the whole timeline (they run across cuts): from | to | English text (one line, no long dash).
# The Russian lines for a Russian cut are in docs/TRAILER.md section 3.
CAPS="
2.5|8.0|The soul departs. The shadow stays.
11.25|16.0|Bind the fallen to your will.
22.5|27.0|Every victory swells the ranks.
32.5|37.0|Break their armour. The shadows do the rest.
45.0|47.3|Night falls. Only the enemy is blind.
55.0|57.3|The fallen rise again.
"

sheet() {
  "$FFMPEG" -nostdin -y -loglevel error -i "$OUT" -vf "fps=1/1.25,scale=320:-2,drawtext=fontfile=/Windows/Fonts/arial.ttf:text='%{pts\:hms}':x=6:y=6:fontsize=14:fontcolor=white:box=1:boxcolor=black@0.6,tile=6x8" -frames:v 1 shots/trailer_sheet.png
  echo "shots/trailer_sheet.png"
}
# full-size frames: the middle of every shot and of every caption (TIMES="1.0 2.6" – just these)
frames() {
  ts=${TIMES:-$(echo "$SHOTS" | awk -F'|' 'NF > 3 { printf "%.3f ", s + $4 / 2; s += $4 }')$(echo "$CAPS" | awk -F'|' 'NF > 2 { printf "%.3f ", $1 + 0.6 }')}
  for at in $ts; do
    "$FFMPEG" -nostdin -y -loglevel error -ss "$at" -i "$OUT" -frames:v 1 "shots/trailer_f_$at.png"
  done
  echo "shots/trailer_f_*.png: $ts"
}
case "$1" in
  sheet) sheet; exit 0 ;;
  frames) frames; exit 0 ;;
esac

# dark gradient over the lower 30% of the frame: the gold caption stays readable on light ground
"$FFMPEG" -nostdin -y -loglevel error -f lavfi -i "color=black:s=${W}x$H:d=1,format=rgba" -vf "geq=r=0:g=0:b=0:a='if(gt(Y,H*0.7),150*pow((Y-H*0.7)/(H*0.3),1.3),0)'" -frames:v 1 "$TMP/shade.png" || exit 1

inputs=""; fc=""; n=0; total=0; last=$(echo "$SHOTS" | awk -F'|' 'NF > 3 { k = $1 } END { print k }')
while IFS='|' read -r num rec at len crop fx; do
  [ -n "$num" ] || continue
  # the last shot runs XF longer: the card dissolves over it from 57.5 s on
  [ "$num" = "$last" ] && len=$(awk "BEGIN { print $len + $XF }")
  nf=$(awk "BEGIN { printf \"%d\", $len * $FPS + 0.5 }")
  if [ "$rec" = black ]; then
    fc="$fc color=c=black:s=${W}x$H:r=$FPS:d=$len,format=yuv420p,trim=end_frame=$nf,setpts=PTS-STARTPTS[s$n];"
  else
    [ -f "shots/rec_$rec.mp4" ] || { echo "no shots/rec_$rec.mp4 (shot $num)"; exit 1; }
    inputs="$inputs -ss $at -t $(awk "BEGIN { print $len + 1 }") -i shots/rec_$rec.mp4"
    k=$(( $(echo "$inputs" | grep -o ' -i ' | wc -l) - 1 ))
    f=""
    case "$fx" in
      in) f=",fade=t=in:st=0:d=0.6" ;;
      out) f=",fade=t=out:st=$(awk "BEGIN { print $len - 0.4 }"):d=0.4" ;;
    esac
    # fixed frame count per shot: cuts stay on the beat whatever the recording's own timestamps (~15 fps, uneven)
    fc="$fc[$k:v]setpts=PTS-STARTPTS,crop=$crop,scale=$W:$H:flags=lanczos,setsar=1,fps=$FPS,tpad=stop_mode=clone:stop_duration=1,trim=end_frame=$nf,setpts=PTS-STARTPTS,format=yuv420p$f[s$n];"
  fi
  total=$(awk "BEGIN { print $total + $nf / $FPS }")
  n=$((n + 1))
done <<EOF
$SHOTS
EOF
cat=""; i=0; while [ $i -lt $n ]; do cat="$cat[s$i]"; i=$((i + 1)); done
k=$(echo "$inputs" | grep -o ' -i ' | wc -l)
inputs="$inputs -loop 1 -framerate $FPS -i $TMP/shade.png"
fc="$fc${cat}concat=n=$n:v=1:a=0[cat];[cat][$k:v]overlay=shortest=1:format=auto,format=yuv420p"

# captions by the timeline, Cinzel gold bottom left: fade in 0.35 s, out 0.3 s
fs=$((H * 40 / 720)); c=0
while IFS='|' read -r a b text; do
  [ -n "$a" ] || continue
  printf '%s' "$text" > "$TMP/cap$c.txt"
  fc="$fc,drawtext=fontfile=$FONT:textfile=$TMP/cap$c.txt:fontsize=$fs:fontcolor=$GOLD:borderw=1:bordercolor=black@0.5:shadowcolor=black@0.8:shadowx=2:shadowy=2:x=$((H * 48 / 720)):y=h-th-$((H * 44 / 720)):enable='between(t,$a,$b)':alpha='min(1,max(0,min((t-$a)/0.35,($b-t)/0.3)))'"
  c=$((c + 1))
done <<EOF
$CAPS
EOF
fc="$fc[main];"

# end card: title, line, link on the house background, fades out to black
printf 'Shadow Sovereign' > "$TMP/c1.txt"
printf 'a summoner class for Divinity: Original Sin 2 DE' > "$TMP/c2.txt"
printf 'https://lestol.github.io/shadow-sovereign/' > "$TMP/c3.txt"
fc="$fc color=c=$BG:s=${W}x$H:r=$FPS:d=$CARD,format=yuv420p,\
drawtext=fontfile=$FONT:textfile=$TMP/c1.txt:fontsize=$((H * 84 / 720)):fontcolor=$GOLD:shadowcolor=black@0.8:shadowx=3:shadowy=3:x=(w-tw)/2:y=h/2-th-$((H * 30 / 720)),\
drawtext=fontfile=$FONT:textfile=$TMP/c2.txt:fontsize=$((H * 30 / 720)):fontcolor=0xe8dcc0:x=(w-tw)/2:y=h/2+$((H * 6 / 720)),\
drawtext=fontfile=$FONT:textfile=$TMP/c3.txt:fontsize=$((H * 26 / 720)):fontcolor=$GOLD:x=(w-tw)/2:y=h/2+$((H * 62 / 720)),\
fade=t=out:st=$(awk "BEGIN { print $CARD - 0.7 }"):d=0.7[card];"
o=$(awk "BEGIN { print $total - $XF }")
total=$(awk "BEGIN { print $o + $CARD }")
fc="$fc[main]fps=$FPS,settb=1/$FPS[m2];[card]settb=1/$FPS[c2];[m2][c2]xfade=transition=fade:duration=$XF:offset=$o,format=yuv420p[v]"

if [ -n "$MUSIC" ]; then
  [ -f "$MUSIC" ] || { echo "no $MUSIC"; exit 1; }
  inputs="$inputs -i $MUSIC"; k=$((k + 1))
  # the track carries its own silence and tail: no fade in, only the last 0.7 s with the picture
  fc="$fc;[$k:a]atrim=0:$total,asetpts=PTS-STARTPTS,afade=t=out:st=$(awk "BEGIN { print $total - 0.7 }"):d=0.7[a]"
  amap="-map [a] -c:a aac -b:a 192k"
else amap="-an"
fi

# shellcheck disable=SC2086
"$FFMPEG" -nostdin -y -loglevel error $inputs -filter_complex "$fc" -map "[v]" $amap -t "$total" -r $FPS \
  -c:v libx264 -preset slow -crf 20 -pix_fmt yuv420p -movflags +faststart "$OUT" || exit 1
echo "$OUT: ${total} s, ${W}x$H, $(( $(stat -c %s "$OUT") / 1024 )) KB"
sheet
