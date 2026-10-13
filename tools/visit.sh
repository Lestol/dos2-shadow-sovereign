#!/bin/sh
# Teleport the host next to an object (guid) and take a screenshot: sh tools/visit.sh <guid> <shotName>
sh "$(dirname "$0")/cmd.sh" "lua local h=Osi.CharacterGetHostCharacter() local x,y,z=Osi.GetPosition('$1') local vx,vy,vz=Osi.FindValidPosition(x+2.5,y,z+2.5,5,h) Osi.TeleportToPosition(h,vx or x,vy or y,vz or z,'',0,0) return 'visit $1 at '..x..','..y..','..z..' onstage '..Osi.ObjectIsOnStage('$1')" 6 | grep visit | tail -1
powershell -NoProfile -ExecutionPolicy Bypass -File "$(dirname "$0")/shot.ps1" "shots/$2.png" -Scale 0.5 >/dev/null
