#!/bin/sh
# One frame a second (or every STEP s) of a recording -> a contact sheet shots/recsheet_<name>.png, to pick the gif's
# start and length (tools/nexusgif.sh GIFS table).   sh tools/recsheet.sh <name> [step]   (shots/rec_<name>.mp4)
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
FFMPEG=${FFMPEG:-/c/Users/Daniil/ffmpeg/bin/ffmpeg.exe}
STEP=${2:-1}
"$FFMPEG" -nostdin -y -loglevel error -i "shots/rec_$1.mp4" -vf "fps=1/$STEP,scale=400:-1,drawtext=fontfile=/Windows/Fonts/arial.ttf:text='%{pts\:hms}':x=6:y=6:fontsize=18:fontcolor=white:box=1:boxcolor=black@0.6,tile=4x3" -frames:v 1 "shots/recsheet_$1.png"
echo "shots/recsheet_$1.png"
