#!/bin/sh
# One frame a second (or every STEP s, from START s) of a recording -> a contact sheet shots/recsheet_<name>.png (12
# frames), to pick the pieces of a gif or the trailer.   sh tools/recsheet.sh <name> [step] [start]   (shots/rec_<name>.mp4)
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
FFMPEG=${FFMPEG:-/c/Users/Daniil/ffmpeg/bin/ffmpeg.exe}
STEP=${2:-1}; START=${3:-0}
"$FFMPEG" -nostdin -y -loglevel error -ss "$START" -i "shots/rec_$1.mp4" -vf "setpts=PTS+$START/TB,fps=1/$STEP,scale=400:-1,drawtext=fontfile=/Windows/Fonts/arial.ttf:text='%{pts\:hms}':x=6:y=6:fontsize=18:fontcolor=white:box=1:boxcolor=black@0.6,tile=4x3" -frames:v 1 "shots/recsheet_$1.png"
echo "shots/recsheet_$1.png"
