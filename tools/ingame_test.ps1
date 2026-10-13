# In-game check through the dev bridge (game running, save loaded, ShadowSovereign_dev.txt present).
#   powershell -File tools\ingame_test.ps1 -Phase setup|bugs|skills|shadows
param([string]$Phase = "setup")
$od = "$env:USERPROFILE\Documents\Larian Studios\Divinity Original Sin 2 Definitive Edition\Osiris Data"
$root = Split-Path $PSScriptRoot -Parent
function Cmd($t, $ms = 2500) { [IO.File]::WriteAllText("$od\ShadowSovereign_cmd.txt", $t + "`n"); Start-Sleep -Milliseconds $ms }
function Shot($name) {
  $p = "$root\shots\v\$name.png"
  powershell -NoProfile -ExecutionPolicy Bypass -File "$root\tools\shot.ps1" $p -Scale 0.5 | Out-Null
  Add-Type -AssemblyName System.Drawing
  $b = [System.Drawing.Bitmap]::FromFile($p); $c = $b.Clone((New-Object System.Drawing.Rectangle 400, 150, 800, 560), $b.PixelFormat); $b.Dispose()
  $c.Save($p); $c.Dispose()
}
$H = "local h=Osi.CharacterGetHostCharacter()"
$KILL = "Osi.CharacterDie(DT,0,'Physical','NULL_00000000-0000-0000-0000-000000000000')"
$HUMAN = '7212fd4c-a5ec-42ef-b637-9b1d72da5656'
New-Item -ItemType Directory -Force "$root\shots\v" | Out-Null

switch ($Phase) {
  'setup' {
    Cmd "lua $H local n=0 for _,g in pairs(Ext.GetAllCharacters()) do if Osi.CharacterIsDead(g)==0 and Osi.CharacterIsEnemy(g,h)==1 then Osi.CharacterDie(g,0,'Physical','NULL_00000000-0000-0000-0000-000000000000') n=n+1 end end return 'SETUP killed '..n" 4000
    Cmd "learn" 2000
    Cmd "lua $H Osi.CharacterLevelUpTo(h,6) Osi.CharacterAddSourcePoints(h,3) return 'SETUP level 6'" 2500
  }
  'skills' {
    # Every Monarch skill on a fresh armourless dummy: screenshot mid-cast, then report HP/status change.
    $skills = @(
      @('Target_SM_CrushingGrip','DT','SM_SHATTERED'), @('Target_SM_RulersAuthority','DT','KNOCKED_DOWN'),
      @('Target_SM_Repulse','DT',''), @('Rush_SM_ShadowRush','DT',''), @('Target_SM_ShadowClaws','DT','BLEEDING'),
      @('Target_SM_ArmorBreak','DT','SM_SHATTERED'), @('Shout_SM_ShadowBurst','h',''), @('Shout_SM_KillingIntent','h','FEAR'),
      @('Target_SM_Execute','DT',''), @('Target_SM_MarkOfMonarch','DT','SM_MARKED'), @('Shout_SM_Stealth','h','INVISIBLE'),
      @('Shout_SM_ShadowArmor','h','SM_SHADOW_ARMOR'), @('Shout_SM_DarkVeil','h','BLIND'), @('Shout_SM_Command','h',''),
      @('Shout_SM_DarkRestoration','h',''), @('Shout_SM_MonarchDomain','h','SM_MONARCH_DOMAIN'), @('Shout_SM_Devotion','h',''),
      @('Shout_SM_Awakening','h',''), @('Shout_SM_Recall','h',''), @('Shout_SM_ShadowArmy','h','')
    )
    foreach ($s in $skills) {
      $name = $s[0]; $tgt = $s[1]; $st = $s[2]
      Cmd "lua $H local x,y,z=Osi.GetPosition(h) local vx,vy,vz=Osi.FindValidPosition(x+2.5,y,z+0.5,3.0,h) DT=Osi.CharacterCreateAtPosition(vx or x+2.5,vy or y,vz or z,'$HUMAN',0) return 'dummy'" 1800
      Cmd "lua $H Osi.CharacterLevelUpTo(DT,8) Osi.SetFaction(DT,'Evil NPC') Osi.NRD_CharacterSetStatInt(DT,'CurrentArmor',0) Osi.NRD_CharacterSetStatInt(DT,'CurrentMagicArmor',0) HP0=Ext.GetCharacter(DT).Stats.CurrentVitality Osi.CharacterResetCooldowns(h) Osi.CharacterAddSourcePoints(h,2) Osi.CharacterUseSkill(h,'$name',$tgt,1,1,1) return 'cast $name'" 1500
      Shot $name
      Start-Sleep -Milliseconds 3200
      $stCheck = if ($st) { "..' status=${st}:'..Osi.HasActiveStatus($tgt,'$st')" } else { "" }
      Cmd ("lua $H local c=Ext.GetCharacter(DT) return 'SKILL $name hp '..HP0..'->'..tostring(c and c.Stats.CurrentVitality)" + $stCheck) 1200
      Cmd "lua $KILL Osi.RemoveStatus(Osi.CharacterGetHostCharacter(),'INVISIBLE') return 'x'" 1200
    }
  }  'shadows' {
    # One shadow of every type casts its own skill on a dummy (or on the Monarch for heals/buffs).
    $types = @(
      @('WARRIOR','7212fd4c-a5ec-42ef-b637-9b1d72da5656','Target_SMS_Cleave','DT'),
      @('HUNTER','04866ad8-3d06-444c-8596-6bb609de0e50','Target_SMS_Arrow','DT'),
      @('GUARDIAN','161f3058-ea45-4cf7-ba6c-d945cbd35daa','Shout_SMS_Bulwark','SH'),
      @('WARLOCK','123dedc0-f4c7-4979-9c2f-22706ba50247','Target_SMS_Corrode','DT'),
      @('NECRO','05077899-85fa-4b30-97f6-4cd312b434bc','Target_SMS_Mend','h'),
      @('SPAWN','5c702815-5a42-43fd-83f8-f6a321803ebe','Target_SMS_Devour','DT'),
      @('BEAST','1e024c1e-45be-4492-bcaf-39a47f20e682','Rush_SMS_Pounce','DT')
    )
    foreach ($ty in $types) {
      $type = $ty[0]; $tpl = $ty[1]; $skill = $ty[2]; $tgt = $ty[3]
      Cmd "lua $H Osi.CharacterUseSkill(h,'Shout_SM_Dismiss',h,1,1,1) return 'dismiss'" 2500
      Cmd "corpse $tpl" 2500
      Cmd "arise" 4000
      Cmd "lua $H SH=nil for _,g in pairs(Ext.GetAllCharacters()) do if Osi.IsTagged(g,'SM_SHADOW')==1 and Osi.CharacterIsDead(g)==0 then SH=g end end local x,y,z=Osi.GetPosition(h) local vx,vy,vz=Osi.FindValidPosition(x+2,y,z-1,3.0,h) DT=Osi.CharacterCreateAtPosition(vx or x+2,vy or y,vz or z,'$HUMAN',0) Osi.CharacterSetHitpointsPercentage(h,50) return 'SHADOW $type shadow '..tostring(SH)..' type-status '..Osi.HasActiveStatus(SH,'SMT_$type')..' hasSkill '..Osi.CharacterHasSkill(SH,'$skill')" 2000
      Cmd "lua $H Osi.CharacterLevelUpTo(DT,8) Osi.SetFaction(DT,'Evil NPC') HP0=Ext.GetCharacter(DT).Stats.CurrentVitality HH0=Ext.GetCharacter(h).Stats.CurrentVitality local dx,dy,dz=Osi.GetPosition(DT) Osi.TeleportToPosition(SH,dx+1.2,dy,dz,'',0,0) Osi.CharacterUseSkill(SH,'$skill',$tgt,1,1,1) return 'cast'" 1500
      Shot "shadow_$type"
      Start-Sleep -Milliseconds 3000
      Cmd "lua $H local c=Ext.GetCharacter(DT) return 'SHADOW $type $skill dummy hp '..HP0..'->'..tostring(c and c.Stats.CurrentVitality)..' shattered='..Osi.HasActiveStatus(DT,'SM_SHATTERED')..' bleeding='..Osi.HasActiveStatus(DT,'BLEEDING')..' hostHp '..HH0..'->'..Ext.GetCharacter(h).Stats.CurrentVitality..' armorbuff='..Osi.HasActiveStatus(SH,'SM_SHADOW_ARMOR')" 1200
      Cmd "lua $KILL return 'x'" 1000
    }
  }  'fight' {
    # Full army vs three enemies; only the Monarch's turns are ended by hand.
    Cmd "lua $H Osi.CharacterAddAbility(h,'Summoning',6) Osi.CharacterSetHitpointsPercentage(h,45) return 'FIGHT prep'" 1500
    Cmd "army" 6000
    Cmd "lua local ok=pcall(function() Ext.RegisterOsirisListener('SkillCast',4,'after',function(c,s) local g=string.sub(c,-36) if Osi.IsTagged(g,'SM_SHADOW')==1 then SHADOWCASTS=(SHADOWCASTS or '')..' '..s end end) end) return 'FIGHT listener '..tostring(ok)" 1500
    Cmd "lua $H local x,y,z=Osi.GetPosition(h) EN={} for i=1,3 do local vx,vy,vz=Osi.FindValidPosition(x+4,y,z+(i-2)*2,4.0,h) EN[i]=Osi.CharacterCreateAtPosition(vx or x+4,vy or y,vz or z,'$HUMAN',0) end return 'FIGHT enemies'" 2500
    Cmd "lua $H for i=1,3 do Osi.CharacterLevelUpTo(EN[i],6) Osi.SetFaction(EN[i],'Evil NPC') end Osi.EnterCombat(EN[1],h) return 'FIGHT start'" 3000
    $t0 = Get-Date
    while (((Get-Date) - $t0).TotalSeconds -lt 180) {
      $last = (Get-Content "$od\ShadowSovereign_log.txt" -Encoding UTF8 | Select-String '\] TURN START' -CaseSensitive | Select -Last 1).Line
      if ($last -match 'Красный') { powershell -NoProfile -File "$root\tools\drive.ps1" focus "click 800 686" "sleep 300" "click 540 240" "sleep 300" "click 1110 816" "sleep 2500" | Out-Null } else { Start-Sleep -Milliseconds 2500 }
      [IO.File]::WriteAllText("$od\ShadowSovereign_cmd.txt", "lua local n=0 for i=1,3 do if Osi.CharacterIsDead(EN[i])==0 then n=n+1 end end return 'FIGHTSTATE alive enemies '..n`n"); Start-Sleep -Milliseconds 1500
      if ((Get-Content "$od\ShadowSovereign_log.txt" -Encoding UTF8 | Select -Last 1) -match 'alive enemies 0') { break }
    }
    Cmd "lua local hp={} for i=1,3 do local c=Ext.GetCharacter(EN[i]) hp[#hp+1]=tostring(c and c.Stats.CurrentVitality) end local h=Ext.GetCharacter(Osi.CharacterGetHostCharacter()) return 'FIGHT RESULT enemies '..table.concat(hp,'/')..' host '..h.Stats.CurrentVitality..'/'..h.Stats.MaxVitality..' incombat '..Osi.CharacterIsInCombat(h.MyGuid)..' casts:'..tostring(SHADOWCASTS)" 2500
  }  'bugs' {
    # Dismiss / army
    Cmd "army" 5000
    Cmd "lua $H local n=0 for _,g in pairs(Ext.GetAllCharacters()) do if Osi.IsTagged(g,'SM_SHADOW')==1 and Osi.CharacterIsDead(g)==0 then n=n+1 end end Osi.CharacterUseSkill(h,'Shout_SM_Dismiss',h,1,1,1) return 'BUG dismiss: live before '..n" 5000
    Cmd "lua local n=0 for _,g in pairs(Ext.GetAllCharacters()) do if Osi.IsTagged(g,'SM_SHADOW')==1 and Osi.CharacterIsDead(g)==0 then n=n+1 end end return 'BUG after dismiss live '..n" 2000
    # Arise a corpse killed by nobody we know (neutral NPC killed by script)
    Cmd "lua $H local x,y,z=Osi.GetPosition(h) NEU=Osi.CharacterCreateAtPosition(x+2,y,z+1,'$HUMAN',0) return 'BUG neutral '..tostring(NEU)" 2500
    Cmd "lua Osi.CharacterDie(NEU,0,'Physical','NULL_00000000-0000-0000-0000-000000000000') return 'BUG neutral killed by script'" 2500
    Cmd "lua $H Osi.CharacterResetCooldowns(h) Osi.CharacterUseSkill(h,'Target_SM_Arise',NEU,1,1,0) return 'BUG cast arise on neutral'" 5000
    Cmd "lua $H local out={} for _,g in pairs(Ext.GetAllCharacters()) do if Osi.IsTagged(g,'SM_SHADOW')==1 and Osi.CharacterIsDead(g)==0 then out[#out+1]=string.sub(g,1,8)..' faction='..tostring(Osi.GetFaction(g))..' crimeAssault='..tostring(Osi.CharacterIsCrimeEnabled(g,'Assault'))..' enemyToHost='..Osi.CharacterIsEnemy(g,h)..' attitude='..tostring(Osi.CharacterGetAttitudeTowardsPlayer(g,h)) end end return 'BUG shadows: '..table.concat(out,' | ')..' hostFaction='..tostring(Osi.GetFaction(h))" 2500
  }
}
Get-Content "$od\ShadowSovereign_log.txt" -Encoding UTF8 | Select-String '\] (SETUP|BUG|SKILL|SHADOW|FIGHT|summoned|Arise |AI |TURN|.*error)' -CaseSensitive | Select -Last 60 | ForEach-Object { $_.Line }
