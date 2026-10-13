# Send commands to the game window via the plugin's WinDrive.ps1.
#   powershell -File tools\drive.ps1 "focus" "click 800 450" "key 0x1B"
param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Commands)
$wd = "C:\Users\Daniil\.claude\plugins\cache\universal-modder\universal-modder\5ba8150e27b4\um\ps1\WinDrive.ps1"
($Commands -join "`n") | powershell -NoProfile -ExecutionPolicy Bypass -File $wd -Proc EoCApp
