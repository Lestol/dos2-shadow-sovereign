# Замок стенда: игру и тестовый профиль SMTest держит один агент за раз.
#   powershell -File tools\stand.ps1 acquire -OwnerPid 1234 -Note "regress"
#   powershell -File tools\stand.ps1 release -OwnerPid 1234
#   powershell -File tools\stand.ps1 status
#   powershell -File tools\stand.ps1 force          снять замок принудительно
# Замок – work\stand.lock (work/ в .gitignore): строка owner=<pid>, started=<время>, note=<что за работа>.
# Код выхода: 0 – свободно/взято/снято, 3 – стенд занят, 4 – ошибка или чужой замок.
param(
  [ValidateSet('acquire', 'release', 'status', 'force')][string]$Action = 'status',
  [int]$OwnerPid = 0,
  [string]$Note = ''
)

$root = Split-Path $PSScriptRoot
$lockFile = Join-Path $root 'work\stand.lock'

function Read-Lock {
  if (-not (Test-Path -LiteralPath $lockFile)) { return $null }
  $data = @{}
  foreach ($line in Get-Content -LiteralPath $lockFile -ErrorAction SilentlyContinue) {
    $i = $line.IndexOf('=')
    if ($i -gt 0) { $data[$line.Substring(0, $i)] = $line.Substring($i + 1) }
  }
  return $data
}

function Test-Alive([int]$Id) {
  if ($Id -le 0) { return $false }
  return [bool](Get-Process -Id $Id -ErrorAction SilentlyContinue)
}

function Describe-Lock($Data) {
  if (-not $Data) { return $null }
  $alive = if (Test-Alive ([int]$Data['owner'])) { 'жив' } else { 'уже не жив' }
  return "pid $($Data['owner']) ($alive), с $($Data['started']), задача: $($Data['note'])"
}

switch ($Action) {
  'status' {
    $current = Read-Lock
    if (-not $current) { Write-Output 'стенд свободен'; exit 0 }
    Write-Output "стенд занят: $(Describe-Lock $current)"
    exit 0
  }
  'acquire' {
    if ($OwnerPid -le 0) { Write-Output 'нужен -OwnerPid (pid процесса, который держит стенд)'; exit 4 }
    $current = Read-Lock
    if ($current) {
      if (Test-Alive ([int]$current['owner'])) {
        Write-Output "СТЕНД ЗАНЯТ: $(Describe-Lock $current)"
        Write-Output 'второй тест не запускаем: дождитесь конца работы или снимайте замок через tools\stand.ps1 force'
        exit 3
      }
      Write-Output "снял устаревший замок ($(Describe-Lock $current))"
      Remove-Item -LiteralPath $lockFile -Force
    }
    New-Item -ItemType Directory -Force -Path (Split-Path $lockFile) | Out-Null
    $lines = @("owner=$OwnerPid", "started=$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')", "note=$Note")
    Set-Content -LiteralPath $lockFile -Value $lines -Encoding UTF8
    Write-Output "стенд взят: pid $OwnerPid"
    exit 0
  }
  'release' {
    $current = Read-Lock
    if (-not $current) { exit 0 }
    if ($OwnerPid -gt 0 -and [int]$current['owner'] -ne $OwnerPid) {
      Write-Output "замок чужой: $(Describe-Lock $current)"
      exit 4
    }
    Remove-Item -LiteralPath $lockFile -Force
    Write-Output 'стенд освобождён'
    exit 0
  }
  'force' {
    if (Test-Path -LiteralPath $lockFile) {
      Write-Output "снят принудительно: $(Describe-Lock (Read-Lock))"
      Remove-Item -LiteralPath $lockFile -Force
    } else {
      Write-Output 'стенд свободен'
    }
    exit 0
  }
}
