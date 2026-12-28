$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Join-Path $env:RUNNER_TEMP 'rubezh-beta10-public-smoke'
if (Test-Path -LiteralPath $root) { throw 'Refusing to reuse a profile' }
$portable=Join-Path $root 'portable'
$out=Join-Path $root 'evidence'
$env:APPDATA=Join-Path $root 'AppData\Roaming'
$env:LOCALAPPDATA=Join-Path $root 'AppData\Local'
foreach ($dir in @($portable,$out,$env:APPDATA,$env:LOCALAPPDATA)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
$lp=Join-Path $portable 'RubezhLauncher.exe'
$gp=Join-Path $portable 'Rubezh.exe'
$meta=Join-Path $portable '.rubezh-updater'
$base='https://github.com/mirsh1b/offline-mmorpg-text-vk/releases/download/'
$oldURL=$base+'beta-v0.2.0-beta.8-launcher-v1.0.0-beta.2/RubezhLauncher.exe'
$ptr='https://raw.githubusercontent.com/mirsh1b/offline-mmorpg-text-vk/refs/heads/beta-channel/update.json'
$ver=$base+'beta-v0.2.0-beta.10-launcher-v1.0.0-beta.3/'
$nick='QA-Win-Beta10'
function Require($ok,[string]$why) { if (-not $ok) { throw $why } }
function Digest([string]$p) { (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLowerInvariant() }
function Wait-For([string]$label,[int]$seconds,[scriptblock]$probe) {
    $clock=[Diagnostics.Stopwatch]::StartNew()
    do { $found=& $probe; if ($found) { return $found }; Start-Sleep -Milliseconds 500 } while ($clock.Elapsed.TotalSeconds -lt $seconds)
    throw "Not verified: $label ($seconds seconds)"
}
function Public-Get([string]$url,[string]$dest) {
    & curl.exe -fsSL --proto '=https' --proto-redir '=https' --max-time 150 --output $dest $url
    if ($LASTEXITCODE -ne 0) { throw "Public download failed: $url" }
}
function Own-Window([string]$path) {
    $name=[IO.Path]::GetFileNameWithoutExtension($path)
    $pset=@(Get-Process -Name $name -ErrorAction SilentlyContinue | Where-Object { !$_.HasExited -and $_.Path -eq $path -and $_.MainWindowHandle -ne [IntPtr]::Zero })
    if ($pset.Count -gt 1) { throw "Multiple windows for $name" }
    if ($pset.Count -eq 1) { return $pset[0] }
}
function UI-Root($process) {
    $process.Refresh()
    if ($process.HasExited -or $process.MainWindowHandle -eq [IntPtr]::Zero) { return }
    [Windows.Automation.AutomationElement]::FromHandle($process.MainWindowHandle)
}
function Find-Named($proc,[string]$name,[switch]$button) {
    $rootUI=UI-Root $proc
    if ($null -eq $rootUI) { return }
    $cond=[Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::NameProperty,$name)
    $hits=@($rootUI.FindAll([Windows.Automation.TreeScope]::Descendants,$cond) | Where-Object {
        !$_.Current.IsOffscreen -and $_.Current.IsEnabled -and (!$button -or ($_.Current.ControlType -eq [Windows.Automation.ControlType]::Button -and $_.Current.BoundingRectangle.Width -gt 0 -and $_.Current.BoundingRectangle.Height -gt 0))
    })
    if ($button -and $hits.Count -gt 1) { throw "Ambiguous visible control: $name" }
    if ($hits.Count -gt 0) { return $hits[0] }
}
function Press-Unique($proc,[string]$name) {
    $item=Wait-For "visible UIA button $name in process $($proc.Id)" 50 { Find-Named $proc $name -button }
    $inv=$item.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern)
    Require ($null -ne $inv) "No real InvokePattern for $name"
    $inv.Invoke()
    Write-Output "Invoked actual visible UIA control '$name' in process $($proc.Id)"
}
function Save-Proof {
    $saves=@(Get-ChildItem -LiteralPath $env:APPDATA -Filter rubezh_beta_v4.save -File -Recurse)
    if ($saves.Count -gt 1) { throw 'More than one synthetic beta save' }
    if ($saves.Count -eq 1 -and $saves[0].Length -gt 0) { return $saves[0] }
}
function Verify-Installed([string]$path,$spec) {
    Require ((Get-Item -LiteralPath $path).Length -eq $spec.size_bytes) "Wrong installed size: $path"
    Require ((Digest $path) -eq $spec.sha256) "Wrong installed SHA-256: $path"
}
Start-Transcript -Path (Join-Path $out 'actual-windows-smoke.log') | Out-Null
try {
    Require ($env:RUNNER_OS -eq 'Windows' -and $env:GITHUB_ACTIONS -eq 'true') 'Hosted Windows only'
    Write-Output "Windows $([Environment]::OSVersion.Version); interactive=$([Environment]::UserInteractive); session=$([Diagnostics.Process]::GetCurrentProcess().SessionId)"
    Add-Type -AssemblyName System.Windows.Forms,UIAutomationClient,UIAutomationTypes
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class SmokeDesktop {
 [DllImport("user32.dll",SetLastError=true)] public static extern IntPtr OpenInputDesktop(uint f,bool inherit,uint access);
 [DllImport("user32.dll")] public static extern bool CloseDesktop(IntPtr h);
}
'@
    Require ([Environment]::UserInteractive) 'Hosted agent is not interactive; Windows GUI path not verified'
    $handle=[SmokeDesktop]::OpenInputDesktop(0,$false,1)
    Require ($handle -ne [IntPtr]::Zero) 'Real input desktop unavailable; Windows GUI path not verified'
    [void][SmokeDesktop]::CloseDesktop($handle)
    $screen=[System.Windows.Forms.Screen]::PrimaryScreen
    Require ($null -ne $screen -and $screen.Bounds.Width -gt 0) 'No display on this hosted runner'
    Write-Output "Actual screen $($screen.Bounds); disposable APPDATA=$env:APPDATA"
    Public-Get $ptr (Join-Path $out 'public-pointer.json')
    Public-Get ($ver+'update.json') (Join-Path $out 'public-version.json')
    Require ((Digest (Join-Path $out 'public-pointer.json')) -eq (Digest (Join-Path $out 'public-version.json'))) 'Public pointer differs from immutable asset'
    $manifest=Get-Content -Raw -Encoding UTF8 (Join-Path $out 'public-pointer.json') | ConvertFrom-Json
    Require ($manifest.game.version -eq '0.2.0-beta.10' -and $manifest.launcher.version -eq '1.0.0-beta.3') 'Unexpected public versions'
    Require ($manifest.game.url -eq ($ver+'Rubezh.exe') -and $manifest.game.sha256 -eq '0d19a1869c7c19fa731733a838f1cef405f74fcd1c033d09ca2e1f7defd578a2' -and $manifest.launcher.sha256 -eq '7de0698ed2202911e2a34e1dd920dbdc718b23a890b002b807b7e83ee55ceb4c') 'Published hashes do not match review'
    Public-Get $oldURL $lp
    Require ((Digest $lp) -eq '483d857e74ba6022edc5ed2eeb63148126578e5979ed2a6429a716d407eb93d6' -and (Get-Item $lp).Length -eq 106635600) 'Wrong immutable prior launcher'
    Require (!(Test-Path $gp) -and !(Test-Path $meta) -and !(Save-Proof)) 'Install or save was not fresh'
    $old=Start-Process -FilePath $lp -WorkingDirectory $portable -ArgumentList '--accessibility','always' -PassThru
    [void](Wait-For 'old launcher window' 50 { if ($old.HasExited) { throw "Prior launcher exited $($old.ExitCode) before UI; check real Godot display/driver log" }; Own-Window $lp })
    Press-Unique $old 'УСТАНОВИТЬ И ИГРАТЬ'
    $game=Wait-For 'actual automatically launched Rubezh window' 225 { Own-Window $gp }
    $new=Wait-For 'updated launcher window' 25 { $p=Own-Window $lp; if ($p -and $p.Id -ne $old.Id) { $p } }
    $old.Refresh(); Require $old.HasExited 'Original process did not exit'
    Verify-Installed $lp $manifest.launcher; Verify-Installed $gp $manifest.game
    $ready=Get-Content -Raw -Encoding UTF8 (Join-Path $meta 'self-ready.json') | ConvertFrom-Json
    $gamepid=Get-Content -Raw -Encoding UTF8 (Join-Path $meta 'game-process.json') | ConvertFrom-Json
    Require ($ready.phase -eq 'launcher' -and $ready.pid -eq $new.Id -and $gamepid.pid -eq $game.Id) 'Self-update/readiness/process receipt mismatch'
    Write-Output "TRUE_PUBLIC_UPDATE old_pid=$($old.Id) new_launcher_pid=$($new.Id) game_pid=$($game.Id) installed_game=$(Digest $gp) installed_launcher=$(Digest $lp)"
    [void](Wait-For 'creation form on automatically launched game' 45 { Find-Named $game 'ВОЙТИ В МИР' -button })
    $u=UI-Root $game
    $ec=[Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::ControlTypeProperty,[Windows.Automation.ControlType]::Edit)
    $nickFields=@(foreach($e in $u.FindAll([Windows.Automation.TreeScope]::Descendants,$ec)) {
        $pattern=$null
        if (!$e.Current.IsOffscreen -and $e.TryGetCurrentPattern([Windows.Automation.ValuePattern]::Pattern,[ref]$pattern) -and $pattern.Current.Value -eq 'Странник') { $pattern }
    })
    Require ($nickFields.Count -eq 1) 'No unique editable actual nickname; cannot verify creation'
    $nickFields[0].SetValue($nick)
    Require ($nickFields[0].Current.Value -eq $nick) 'Synthetic nickname did not reach actual control'
    Press-Unique $game 'ВОЙТИ В МИР'
    $save=Wait-For 'durable game-created beta save' 55 { Save-Proof }
    [void](Wait-For 'live hero name in shell' 30 { Find-Named $game $nick })
    Write-Output "TRUE_CREATE save_bytes=$($save.Length) visible_hero=$nick"
    Require ($game.CloseMainWindow()) 'Real OS close request was not delivered'
    Require ($game.WaitForExit(30000) -and $game.ExitCode -eq 0) 'Original game did not close normally'
    $save=Save-Proof; Require ($null -ne $save) 'No durable save after actual close'
    $closedHash=Digest $save.FullName
    $reopened=Start-Process -FilePath $gp -WorkingDirectory $portable -ArgumentList '--accessibility','always' -PassThru
    [void](Wait-For 'reopened game window' 45 { Own-Window $gp })
    [void](Wait-For 'same saved hero in fresh process' 45 { Find-Named $reopened $nick })
    Require ($reopened.Id -ne $game.Id -and $null -eq (Find-Named $reopened 'ВОЙТИ В МИР' -button)) 'Reopened game did not enter same playable world'
    Write-Output "TRUE_CLOSE_REOPEN old_pid=$($game.Id) new_pid=$($reopened.Id) save_sha256_after_close=$closedHash same_hero=$nick"
    Require ($reopened.CloseMainWindow() -and $reopened.WaitForExit(30000) -and $reopened.ExitCode -eq 0) 'Final ordinary game close failed'
    Write-Output 'BETA10_WINDOWS_SMOKE PASS genuine updater+game+save+OS close+reopen'
} finally {
    # Never upload saves or machine profiles. Only fresh Godot product logs.
    Get-ChildItem -LiteralPath $env:APPDATA -Filter godot.log -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object {
        $id=[Guid]::NewGuid().ToString('N'); Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $out ("godot-"+$id+".log"))
    }
    Stop-Transcript | Out-Null
}
