<# :
@echo off
setlocal
set "RONMC_SELF=%~f0"
title RoN Mod Cleaner
powershell -NoProfile -ExecutionPolicy Bypass -Command "$s=[IO.File]::ReadAllText($env:RONMC_SELF); & ([ScriptBlock]::Create($s))"
exit /b %errorlevel%
#>

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$Version = '1.1.0'
$AppId = '1144200'
$UeUrl = 'https://github.com/UE4SS-RE/RE-UE4SS/releases/download/v4.0.0/UE4SS_v4.0.0.zip'
$UeSha = '251AD0D1381A241750E036F5918CBF2B5D7EC58EBC608CB2DD09D459D0C81E45'
$Test = $env:RON_TEST

$Script:KeyQueue = $null
if ($env:RON_KEYS) {
    $Script:KeyQueue = New-Object System.Collections.Queue
    foreach ($k in ($env:RON_KEYS -split ',')) { $Script:KeyQueue.Enqueue($k.Trim()) }
}

if ($Test) {
    $LocalDir = Join-Path $Test 'local'
    $ModIoDir = Join-Path $Test 'modio'
    $DeskDir = Join-Path $Test 'desk'
    $CfgDir = Join-Path $Test 'appdata'
} else {
    $LocalDir = $env:LOCALAPPDATA
    $ModIoDir = 'C:\Users\Public\mod.io'
    $DeskDir = [Environment]::GetFolderPath('Desktop')
    $CfgDir = Join-Path $env:APPDATA 'RoN Mod Cleaner'
}
if (-not $DeskDir) { $DeskDir = Join-Path $env:USERPROFILE 'Desktop' }
$OutRoot = Join-Path $DeskDir 'RoN Mod Cleaner'
$SavedDir = Join-Path $LocalDir 'ReadyOrNot\Saved'
$CfgFile = Join-Path $CfgDir 'settings.json'

$Banner = @'
 ____       _   _   __  __           _    ____ _
|  _ \ ___ | \ | | |  \/  | ___   __| |  / ___| | ___  __ _ _ __   ___ _ __
| |_) / _ \|  \| | | |\/| |/ _ \ / _` | | |   | |/ _ \/ _` | '_ \ / _ \ '__|
|  _ < (_) | |\  | | |  | | (_) | (_| | | |___| |  __/ (_| | | | |  __/ |
|_| \_\___/|_| \_| |_|  |_|\___/ \__,_|  \____|_|\___|\__,_|_| |_|\___|_|
'@ -split "`r?`n"

function New-Opt($Key, $Group, $Title, $Help, $On) {
    [pscustomobject]@{ Key = $Key; Group = $Group; Title = $Title; Help = $Help; On = $On }
}

$Options = @(
    (New-Opt 'paks' 'Move out' 'Pak mods' 'Anything in Content\Paks the game did not ship with: ~mods, LogicMods, loose .pak .utoc .ucas files.' $true)
    (New-Opt 'loaders' 'Move out' 'UE4SS and loader DLLs' 'The ue4ss and Mods folders, dwmapi.dll, xinput1_3.dll, version.dll, dsound.dll and similar.' $true)
    (New-Opt 'reshade' 'Move out' 'ReShade' 'dxgi.dll, ReShade.ini, presets, .addon files and the reshade-shaders folder.' $true)
    (New-Opt 'win64' 'Move out' 'Other extra files in Win64' 'Anything else in Binaries\Win64 that is not part of the game.' $true)
    (New-Opt 'extra' 'Move out' 'Other extra files in the game folder' 'Checked against the list of files the game ships with. Anything in Engine, Content or the main folder that is not on it.' $true)
    (New-Opt 'banks' 'Move out' 'Modded sound banks' 'The FMOD ModBanks folder used by sound mods.' $true)
    (New-Opt 'modio' 'Move out' 'In-game mod.io downloads' 'Mods subscribed to from the in-game mod browser.' $true)
    (New-Opt 'saved' 'Move out' 'Settings and caches' 'Config, logs and shader caches. Graphics and key bindings go back to default. Save games are always kept.' $true)
    (New-Opt 'list' 'Also' 'Save a mod list first' 'Writes mod list.txt into the cleanup folder before anything moves.' $true)
    (New-Opt 'report' 'Also' 'Make a crash report first' 'Zips the game log, the newest crash and a file listing into the cleanup folder.' $true)
    (New-Opt 'launch' 'Also' 'Clear Steam launch options' 'Removes launch options such as -dx11 set for the game in Steam. Steam has to be closed for this.' $true)
    (New-Opt 'steam' 'Also' 'Repair with Steam afterwards' 'Asks Steam to verify the game files. This restores anything missing and undoes edits mods made to the game''s own files.' $true)
    (New-Opt 'ue4ss' 'Also' 'Install UE4SS 4.0.0 afterwards' 'Fresh UE4SS from the official GitHub release, set up for Ready or Not.' $false)
)

$Win64Keep = @('ReadyOrNotSteam-Win64-Shipping.exe', 'OpenImageDenoise.dll', 'dbgcore.dll', 'dbgeng.dll', 'dbghelp.dll', 'tbb.dll', 'tbb12.dll', 'tbbmalloc.dll', 'steam_appid.txt')
$Win64KeepDirs = @('D3D12', 'RedpointEOS')
$LoaderNames = @('ue4ss', 'Mods', 'dwmapi.dll', 'xinput1_3.dll', 'UE4SS.dll', 'UE4SS-settings.ini', 'UE4SS.log', 'version.dll', 'dsound.dll', 'winmm.dll', 'dinput8.dll')
$ReShadeNames = @('dxgi.dll', 'd3d9.dll', 'd3d10.dll', 'd3d11.dll', 'd3d12.dll', 'opengl32.dll', 'ReShade.ini', 'ReShade.log', 'ReShadePreset.ini', 'ShaderToggler.ini', 'reshade-shaders', 'reshade-presets')
$RootKeep = @('ReadyOrNot.exe', 'ReadyOrNotSteam.exe', 'EpicOnlineServicesInstaller.exe', 'InstallEOSServices.bat', 'UninstallEOSServices.bat', 'installscript.vdf', 'Manifest_DebugFiles_Win64.txt', 'Manifest_NonUFSFiles_Win64.txt', 'Manifest_UFSFiles_Win64.txt')
$KeepRel = @('Engine\Binaries\Win64\CrashReporter.exe', 'Engine\Binaries\Win64\System.IO.Compression.dll')
$SkipRel = @('Saved', 'ReadyOrNot\Saved', 'ReadyOrNot\Ready Or Not', 'ReadyOrNot\Content\Paks', 'ReadyOrNot\Binaries\Win64', 'ReadyOrNot\Content\FMOD\Desktop\ModBanks', 'Engine\Programs', 'Engine\Content\SlateDebug')
$KeepPattern = '(?i)^vortex\.deployment.*\.json$|\.vortex_backup$|_loadOrder\.json$'
$AllCats = @('paks', 'loaders', 'reshade', 'win64', 'extra', 'banks', 'modio', 'saved')

function Opt($Key) { [bool](($Options | Where-Object { $_.Key -eq $Key }).On) }
function Title-Of($Key) { ($Options | Where-Object { $_.Key -eq $Key }).Title }

function Load-Settings {
    if (-not (Test-Path -LiteralPath $CfgFile)) { return }
    try {
        $j = Get-Content -LiteralPath $CfgFile -Raw | ConvertFrom-Json
        foreach ($o in $Options) {
            $p = $j.PSObject.Properties[$o.Key]
            if ($p) { $o.On = [bool]$p.Value }
        }
        if ($j.game) { $Script:SavedGame = [string]$j.game }
    } catch {}
}

function Save-Settings {
    $h = [ordered]@{}
    foreach ($o in $Options) { $h[$o.Key] = $o.On }
    if ($Script:Game) { $h['game'] = $Script:Game }
    New-Item -ItemType Directory -Force -Path $CfgDir | Out-Null
    ($h | ConvertTo-Json) | Set-Content -LiteralPath $CfgFile -Encoding UTF8
}

function Test-Game($Path) {
    if (-not $Path) { return $false }
    Test-Path -LiteralPath (Join-Path $Path 'ReadyOrNot\Binaries\Win64')
}

function Find-Game {
    if ($Test) { return (Join-Path $Test 'game') }
    if (Test-Game $Script:SavedGame) { return $Script:SavedGame }
    foreach ($k in @("HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Steam App $AppId", "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Steam App $AppId")) {
        try {
            $g = (Get-ItemProperty -Path $k -ErrorAction Stop).InstallLocation
            if (Test-Game $g) { return $g }
        } catch {}
    }
    $sp = $null
    try { $sp = (Get-ItemProperty -Path 'HKCU:\Software\Valve\Steam' -ErrorAction Stop).SteamPath } catch {}
    if ($sp) { $sp = $sp -replace '/', '\' } else { $sp = 'C:\Program Files (x86)\Steam' }
    $libs = New-Object System.Collections.Generic.List[string]
    $libs.Add($sp)
    $libs.Add('C:\Program Files (x86)\Steam')
    $vdf = Join-Path $sp 'steamapps\libraryfolders.vdf'
    if (Test-Path -LiteralPath $vdf) {
        foreach ($m in [regex]::Matches((Get-Content -LiteralPath $vdf -Raw), '"path"\s+"([^"]+)"')) {
            $libs.Add(($m.Groups[1].Value -replace '\\\\', '\'))
        }
    }
    foreach ($l in $libs) {
        $g = Join-Path $l 'steamapps\common\Ready Or Not'
        if (Test-Game $g) { return $g }
    }
    return $null
}

function Test-Running {
    if ($Test) { return $false }
    [bool](Get-Process -Name 'ReadyOrNot*' -ErrorAction SilentlyContinue)
}

function Fmt-Size([double]$Bytes) {
    if ($Bytes -ge 1GB) { return ('{0:N1} GB' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N1} MB' -f ($Bytes / 1MB)) }
    if ($Bytes -ge 1KB) { return ('{0:N0} KB' -f ($Bytes / 1KB)) }
    return ('{0} B' -f $Bytes)
}

function Get-Size($Item) {
    if (-not $Item.PSIsContainer) { return [double]$Item.Length }
    $s = (Get-ChildItem -LiteralPath $Item.FullName -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
    if ($s) { return [double]$s }
    return 0
}

function Get-Items {
    $list = New-Object System.Collections.Generic.List[object]
    $g = $Script:Game
    $add = {
        param($Cat, $Fi, $Dest, $Label)
        $list.Add([pscustomobject]@{ Cat = $Cat; Path = $Fi.FullName; Name = $Label; IsDir = $Fi.PSIsContainer; Size = (Get-Size $Fi); Dest = $Dest })
    }
    $rel = { param($Full) 'game\' + $Full.Substring($g.Length).TrimStart('\') }

    $p = Join-Path $g 'ReadyOrNot\Content\Paks'
    if (Test-Path -LiteralPath $p) {
        foreach ($f in Get-ChildItem -LiteralPath $p -Force) {
            if ($f.PSIsContainer) {
                if ($f.Name -eq 'mod.io') { & $add 'modio' $f (& $rel $f.FullName) ('Paks\' + $f.Name) }
                else { & $add 'paks' $f (& $rel $f.FullName) ('Paks\' + $f.Name) }
            } elseif ($f.Name -notmatch '^pakchunk\d+-Windows\.(pak|sig)$') {
                & $add 'paks' $f (& $rel $f.FullName) ('Paks\' + $f.Name)
            }
        }
    }

    $w = Join-Path $g 'ReadyOrNot\Binaries\Win64'
    foreach ($f in Get-ChildItem -LiteralPath $w -Force) {
        if ($f.PSIsContainer -and ($Win64KeepDirs -contains $f.Name)) { continue }
        if ((-not $f.PSIsContainer) -and ($Win64Keep -contains $f.Name)) { continue }
        $label = 'Win64\' + $f.Name
        if (($ReShadeNames -contains $f.Name) -or ($f.Extension -in @('.addon', '.addon64'))) { & $add 'reshade' $f (& $rel $f.FullName) $label }
        elseif ($LoaderNames -contains $f.Name) { & $add 'loaders' $f (& $rel $f.FullName) $label }
        else { & $add 'win64' $f (& $rel $f.FullName) $label }
    }

    foreach ($f in Get-ChildItem -LiteralPath $g -Force) {
        if (($ReShadeNames -contains $f.Name) -or ((-not $f.PSIsContainer) -and ($f.Extension -in @('.addon', '.addon64')))) { & $add 'reshade' $f (& $rel $f.FullName) $f.Name }
        elseif ((-not $f.PSIsContainer) -and ($f.Extension -eq '.dll') -and ($LoaderNames -contains $f.Name)) { & $add 'loaders' $f (& $rel $f.FullName) $f.Name }
    }

    $b = Join-Path $g 'ReadyOrNot\Content\FMOD\Desktop\ModBanks'
    if (Test-Path -LiteralPath $b) { & $add 'banks' (Get-Item -LiteralPath $b -Force) (& $rel $b) 'FMOD\Desktop\ModBanks' }

    if (Test-Path -LiteralPath $ModIoDir) {
        foreach ($d in Get-ChildItem -LiteralPath $ModIoDir -Directory -Force) {
            $hit = $d.Name -eq '3791'
            if (-not $hit) {
                $st = Join-Path $d.FullName 'state.json'
                if (Test-Path -LiteralPath $st) { $hit = (Get-Content -LiteralPath $st -Raw) -match 'ready-or-not' }
            }
            if ($hit) { & $add 'modio' $d ('mod.io\' + $d.Name) ('mod.io\' + $d.Name) }
        }
    }

    $mf = Join-Path $g 'Manifest_NonUFSFiles_Win64.txt'
    if (Test-Path -LiteralPath $mf) {
        $known = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        $dirs = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        foreach ($line in [IO.File]::ReadAllLines($mf)) {
            $p = ($line -split "`t")[0].Trim().Replace('/', '\')
            if (-not $p) { continue }
            [void]$known.Add($p)
            $parts = $p.Split('\')
            for ($n = 1; $n -lt $parts.Count; $n++) { [void]$dirs.Add(($parts[0..($n - 1)] -join '\')) }
        }
        foreach ($k in $KeepRel) { [void]$known.Add($k) }
        $taken = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        foreach ($i in $list) { [void]$taken.Add($i.Path) }
        $stack = New-Object System.Collections.Stack
        $stack.Push('')
        while ($stack.Count) {
            $relDir = [string]$stack.Pop()
            $full = if ($relDir) { Join-Path $g $relDir } else { $g }
            foreach ($f in Get-ChildItem -LiteralPath $full -Force -ErrorAction SilentlyContinue) {
                $r = if ($relDir) { $relDir + '\' + $f.Name } else { $f.Name }
                if ($taken.Contains($f.FullName)) { continue }
                if ($SkipRel -contains $r) { continue }
                if ($f.Name -match $KeepPattern) { continue }
                if ($f.PSIsContainer) {
                    if ($dirs.Contains($r)) { $stack.Push($r) }
                    elseif (@(Get-ChildItem -LiteralPath $f.FullName -Recurse -Force -File -ErrorAction SilentlyContinue).Count) { & $add 'extra' $f ('game\' + $r) $r }
                } elseif (-not $known.Contains($r)) {
                    if ((-not $relDir) -and ($RootKeep -contains $f.Name)) { continue }
                    & $add 'extra' $f ('game\' + $r) $r
                }
            }
        }
    }

    if (Test-Path -LiteralPath $SavedDir) {
        foreach ($f in Get-ChildItem -LiteralPath $SavedDir -Force) {
            if ($f.PSIsContainer -and $f.Name -eq 'SaveGames') { continue }
            & $add 'saved' $f ('appdata\Saved\' + $f.Name) ('Saved\' + $f.Name)
        }
    }
    return , $list
}

function Get-LuaMods($ModsDir) {
    $out = @()
    if (-not (Test-Path -LiteralPath $ModsDir)) { return $out }
    $state = @{}
    $txt = Join-Path $ModsDir 'mods.txt'
    if (Test-Path -LiteralPath $txt) {
        foreach ($line in Get-Content -LiteralPath $txt) {
            if ($line -match '^\s*([^;:]+?)\s*:\s*([01])') { $state[$Matches[1]] = ($Matches[2] -eq '1') }
        }
    }
    foreach ($d in Get-ChildItem -LiteralPath $ModsDir -Directory -Force) {
        $on = (Test-Path -LiteralPath (Join-Path $d.FullName 'enabled.txt')) -or ($state[$d.Name] -eq $true)
        if ($on) { $out += ('    ' + $d.Name + '  (on)') } else { $out += ('    ' + $d.Name + '  (off)') }
    }
    return $out
}

function Write-ModList($Items, $Path) {
    $L = New-Object System.Collections.Generic.List[string]
    $L.Add('Ready or Not mod list')
    $L.Add('Made ' + (Get-Date -Format 'yyyy-MM-dd HH:mm') + ' by RoN Mod Cleaner ' + $Version)
    $L.Add('Game: ' + $Script:Game)
    $L.Add('')
    $any = $false
    foreach ($cat in ($AllCats | Where-Object { $_ -ne 'saved' })) {
        $set = @($Items | Where-Object { $_.Cat -eq $cat })
        if ($set.Count -eq 0) { continue }
        $any = $true
        $L.Add('== ' + (Title-Of $cat) + ' ==')
        foreach ($i in $set) {
            $L.Add('  ' + $i.Name + '   ' + (Fmt-Size $i.Size))
            if ($i.IsDir) {
                if ($i.Name -like '*ue4ss') { foreach ($x in Get-LuaMods (Join-Path $i.Path 'Mods')) { $L.Add($x) } }
                elseif ($i.Name -like '*\Mods') { foreach ($x in Get-LuaMods $i.Path) { $L.Add($x) } }
                else {
                    $files = Get-ChildItem -LiteralPath $i.Path -Recurse -Force -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in @('.pak', '.utoc', '.ucas', '.bank', '.lua', '.dll') }
                    foreach ($f in $files) { $L.Add('    ' + $f.FullName.Substring($i.Path.Length).TrimStart('\') + '   ' + (Fmt-Size $f.Length)) }
                }
            }
        }
        $L.Add('')
    }
    if (-not $any) { $L.Add('No mods found. The game folder looks clean.'); $L.Add('') }
    if (Get-ChildItem -LiteralPath $Script:Game -Filter 'vortex.deployment*.json' -Force -ErrorAction SilentlyContinue) {
        $L.Add('Vortex manages mods in this game folder.')
    }
    foreach ($c in @(Get-LaunchConfigs)) { $L.Add('Steam launch options: ' + $c.Value) }
    New-Item -ItemType Directory -Force -Path (Split-Path $Path) | Out-Null
    Set-Content -LiteralPath $Path -Value $L -Encoding UTF8
}

function Get-SteamDir {
    if ($Test) { return (Join-Path $Test 'steam') }
    $sp = $null
    try { $sp = (Get-ItemProperty -Path 'HKCU:\Software\Valve\Steam' -ErrorAction Stop).SteamPath } catch {}
    if ($sp) { return ($sp -replace '/', '\') }
    return 'C:\Program Files (x86)\Steam'
}

function Test-SteamOpen {
    if ($Test) { return [bool]$env:RON_STEAM_OPEN }
    [bool](Get-Process -Name 'steam' -ErrorAction SilentlyContinue)
}

function Find-AppBlock($Text) {
    $m = [regex]::Match($Text, '"' + $AppId + '"\s*\{')
    while ($m.Success) {
        $i = $m.Index + $m.Length
        $depth = 1
        while ($i -lt $Text.Length -and $depth -gt 0) {
            $c = $Text[$i]
            if ($c -eq '{') { $depth++ } elseif ($c -eq '}') { $depth-- }
            $i++
        }
        $block = $Text.Substring($m.Index, $i - $m.Index)
        if ($block -match '"LaunchOptions"') { return @($m.Index, $i) }
        $m = $m.NextMatch()
    }
    return $null
}

function Get-LaunchConfigs {
    $out = @()
    $ud = Join-Path (Get-SteamDir) 'userdata'
    if (-not (Test-Path -LiteralPath $ud)) { return $out }
    foreach ($u in Get-ChildItem -LiteralPath $ud -Directory -Force -ErrorAction SilentlyContinue) {
        $f = Join-Path $u.FullName 'config\localconfig.vdf'
        if (-not (Test-Path -LiteralPath $f)) { continue }
        try { $t = [IO.File]::ReadAllText($f) } catch { continue }
        $span = Find-AppBlock $t
        if (-not $span) { continue }
        $m = [regex]::Match($t.Substring($span[0], $span[1] - $span[0]), '"LaunchOptions"\s+"((?:[^"\\]|\\.)*)"')
        if ($m.Success -and $m.Groups[1].Value.Trim()) {
            $out += [pscustomobject]@{ File = $f; Value = $m.Groups[1].Value; Start = $span[0] + $m.Groups[1].Index; Length = $m.Groups[1].Length }
        }
    }
    return $out
}

function Set-LaunchOption($File, $Value) {
    if (-not (Test-Path -LiteralPath $File)) { return $false }
    $t = [IO.File]::ReadAllText($File)
    $span = Find-AppBlock $t
    if (-not $span) { return $false }
    $m = [regex]::Match($t.Substring($span[0], $span[1] - $span[0]), '"LaunchOptions"\s+"((?:[^"\\]|\\.)*)"')
    if (-not $m.Success) { return $false }
    $at = $span[0] + $m.Groups[1].Index
    $t = $t.Remove($at, $m.Groups[1].Length).Insert($at, $Value)
    [IO.File]::WriteAllText($File, $t)
    return $true
}

function Clear-LaunchOptions($Dir, $Entries) {
    $cfgs = @(Get-LaunchConfigs)
    if ($cfgs.Count -eq 0) { return }
    Step 'Clearing Steam launch options'
    if (Test-SteamOpen) {
        foreach ($c in $cfgs) { Say ('Steam launch options: ' + $c.Value) 'Yellow' }
        Say 'Steam is open, so they were left alone. Clear them in Steam:' 'Yellow'
        Say 'right-click Ready or Not > Properties > General > Launch options.' 'Yellow'
        return
    }
    foreach ($c in $cfgs) {
        $bak = Join-Path $Dir ('steam\' + (Split-Path (Split-Path (Split-Path $c.File)) -Leaf) + '\localconfig.vdf')
        New-Item -ItemType Directory -Force -Path (Split-Path $bak) | Out-Null
        Copy-Item -LiteralPath $c.File -Destination $bak -Force
        if (Set-LaunchOption $c.File '') {
            $Entries.Add([pscustomobject]@{ From = $null; To = $null; Cat = 'launch'; File = $c.File; Value = $c.Value })
            Say ('cleared ' + $c.Value) 'DarkGray'
        } else {
            Say ('Could not clear ' + $c.Value) 'Red'
        }
    }
}

function New-Report($Items, $ZipPath) {
    $tmp = Join-Path $env:TEMP ('ronmc_report_' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    try {
        $log = Join-Path $SavedDir 'Logs\ReadyOrNot.log'
        if (Test-Path -LiteralPath $log) { Copy-Item -LiteralPath $log -Destination $tmp }
        $cr = Join-Path $SavedDir 'Crashes'
        if (Test-Path -LiteralPath $cr) {
            $last = Get-ChildItem -LiteralPath $cr -Directory | Sort-Object LastWriteTime -Descending | Select-Object -First 1
            if ($last) { Copy-Item -LiteralPath $last.FullName -Destination (Join-Path $tmp $last.Name) -Recurse }
        }
        $g = $Script:Game
        $lines = New-Object System.Collections.Generic.List[string]
        $flat = @($g, (Join-Path $g 'ReadyOrNot\Content'), (Join-Path $g 'ReadyOrNot\Content\FMOD\Desktop'))
        $deep = @((Join-Path $g 'ReadyOrNot\Content\Paks'), (Join-Path $g 'ReadyOrNot\Binaries'))
        foreach ($d in $flat + $deep) {
            if (-not (Test-Path -LiteralPath $d)) { continue }
            $lines.Add('')
            $lines.Add('[' + $d + ']')
            $kids = if ($deep -contains $d) { Get-ChildItem -LiteralPath $d -Recurse -Force -ErrorAction SilentlyContinue } else { Get-ChildItem -LiteralPath $d -Force -ErrorAction SilentlyContinue }
            foreach ($k in $kids) {
                $sz = if ($k.PSIsContainer) { '<dir>' } else { Fmt-Size $k.Length }
                $lines.Add(('{0,12}  {1:yyyy-MM-dd HH:mm}  {2}' -f $sz, $k.LastWriteTime, $k.FullName.Substring($g.Length)))
            }
        }
        Set-Content -LiteralPath (Join-Path $tmp 'files.txt') -Value $lines -Encoding UTF8
        Write-ModList $Items (Join-Path $tmp 'mod list.txt')
        New-Item -ItemType Directory -Force -Path (Split-Path $ZipPath) | Out-Null
        Compress-Archive -Path (Join-Path $tmp '*') -DestinationPath $ZipPath -Force
    } finally {
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Move-Thing($From, $To) {
    New-Item -ItemType Directory -Force -Path (Split-Path $To) | Out-Null
    if (Test-Path -LiteralPath $From -PathType Container) {
        try { Move-Item -LiteralPath $From -Destination $To -ErrorAction Stop }
        catch {
            & robocopy.exe $From $To /E /MOVE /NFL /NDL /NJH /NJS /NP /R:1 /W:1 | Out-Null
            if (Test-Path -LiteralPath $From) {
                if (@(Get-ChildItem -LiteralPath $From -Recurse -Force -File).Count -eq 0) { Remove-Item -LiteralPath $From -Recurse -Force }
                else { return $false }
            }
        }
    } else {
        Move-Item -LiteralPath $From -Destination $To -Force -ErrorAction Stop
    }
    return $true
}

function Save-Manifest($Dir, $Entries) {
    $json = if ($Entries.Count -eq 0) { '[]' } else { ConvertTo-Json -InputObject ([object[]]$Entries.ToArray()) -Depth 3 }
    Set-Content -LiteralPath (Join-Path $Dir 'manifest.json') -Value $json -Encoding UTF8
}

function Stamp { Get-Date -Format 'yyyy-MM-dd HH.mm.ss' }

function Say($Text, $Color = 'Gray') { Write-Host ('  ' + $Text) -ForegroundColor $Color }
function Step($Text) { Write-Host ''; Write-Host ('  >> ' + $Text) -ForegroundColor Yellow }

function Invoke-Clean {
    if (Test-Running) { Say 'Ready or Not is running. Close it first. Nothing was changed.' 'Red'; return }
    $items = Get-Items
    $dir = Join-Path $OutRoot ('Cleanup ' + (Stamp))
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    if (Opt 'list') {
        Step 'Saving your mod list'
        Write-ModList $items (Join-Path $dir 'mod list.txt')
        Say 'mod list.txt' 'DarkGray'
    }
    if (Opt 'report') {
        Step 'Making a crash report'
        New-Report $items (Join-Path $dir 'crash report.zip')
        Say 'crash report.zip' 'DarkGray'
    }
    Step 'Moving mods out of the game'
    $entries = New-Object System.Collections.Generic.List[object]
    $moved = 0
    $failed = 0
    foreach ($cat in $AllCats) {
        if (-not (Opt $cat)) { continue }
        foreach ($i in @($items | Where-Object { $_.Cat -eq $cat })) {
            $to = Join-Path $dir $i.Dest
            $ok = $false
            try { $ok = Move-Thing $i.Path $to } catch { $ok = $false }
            if ($ok) {
                $entries.Add([pscustomobject]@{ From = $i.Path; To = $to; Cat = $cat })
                $moved++
                Say ('moved   ' + $i.Name) 'DarkGray'
            } else {
                $failed++
                Say ('FAILED  ' + $i.Name + '  (in use? close other programs and run again)') 'Red'
            }
            Save-Manifest $dir $entries
        }
    }
    if ($moved -eq 0 -and $failed -eq 0) { Say 'Nothing to move. The game folder is already clean.' 'Green' }
    if (Opt 'launch') { Clear-LaunchOptions $dir $entries }
    Save-Manifest $dir $entries
    if ((Opt 'steam') -and -not $Test) {
        Step 'Asking Steam to repair the game files'
        try { Start-Process "steam://validate/$AppId" } catch { Say 'Could not reach Steam. Verify the game files from Steam yourself.' 'Red' }
    }
    if (Opt 'ue4ss') { Install-UE4SS | Out-Null }
    Write-Host ''
    Write-Hazard
    Say ("Done. Moved $moved item(s). Nothing was deleted.") 'Green'
    if ($failed) { Say ("$failed item(s) could not be moved.") 'Red' }
    Say 'Everything is in:' 'Gray'
    Say ('  ' + $dir) 'White'
    if ((Opt 'steam') -and -not $Test) { Say 'Wait until Steam finishes checking the files, then start the game.' 'Yellow' }
    Say 'Use "Put a cleanup back" to undo it.' 'DarkGray'
}

function Install-UE4SS {
    if (Test-Running) { Say 'Ready or Not is running. Close it first. Nothing was changed.' 'Red'; return $false }
    Step 'Installing UE4SS 4.0.0'
    $w = Join-Path $Script:Game 'ReadyOrNot\Binaries\Win64'
    $tmp = Join-Path $env:TEMP ('ronmc_ue4ss_' + [guid]::NewGuid().ToString('N'))
    $zip = Join-Path $tmp 'UE4SS_v4.0.0.zip'
    $out = Join-Path $tmp 'out'
    New-Item -ItemType Directory -Force -Path $out | Out-Null
    try {
        $local = $null
        if ($env:RONMC_SELF) { $local = Join-Path (Split-Path $env:RONMC_SELF) 'UE4SS_v4.0.0.zip' }
        if ($local -and (Test-Path -LiteralPath $local)) {
            Copy-Item -LiteralPath $local -Destination $zip
            Say 'Using UE4SS_v4.0.0.zip found next to this file' 'DarkGray'
        } else {
            Say 'Downloading from GitHub, about 9 MB' 'DarkGray'
            try {
                [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
                Invoke-WebRequest -UseBasicParsing -Uri $UeUrl -OutFile $zip
            } catch {
                & curl.exe -L --fail --silent --show-error -o $zip $UeUrl 2>$null
            }
        }
        if (-not (Test-Path -LiteralPath $zip)) { Say 'Download failed. Check your connection and try again. Nothing was changed.' 'Red'; return $false }
        if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $UeSha) { Say 'The download did not arrive intact. Try again. Nothing was changed.' 'Red'; return $false }
        Expand-Archive -LiteralPath $zip -DestinationPath $out -Force
        $ini = Join-Path $out 'ue4ss\UE4SS-settings.ini'
        if (-not (Test-Path -LiteralPath (Join-Path $out 'ue4ss\UE4SS.dll'))) { Say 'Could not unpack the download. Nothing was changed.' 'Red'; return $false }
        $s = [IO.File]::ReadAllText($ini)
        $s = $s -replace '(?m)^MajorVersion[ \t]*=[^\r\n]*', 'MajorVersion = 5' -replace '(?m)^MinorVersion[ \t]*=[^\r\n]*', 'MinorVersion = 3'
        [IO.File]::WriteAllText($ini, $s)
        $mt = Join-Path $out 'ue4ss\Mods\mods.txt'
        if (Test-Path -LiteralPath $mt) { [IO.File]::WriteAllText($mt, ([IO.File]::ReadAllText($mt) -replace ':[ \t]*1', ': 0')) }

        $old = @('dwmapi.dll', 'xinput1_3.dll', 'UE4SS.dll', 'UE4SS-settings.ini', 'ue4ss') | Where-Object { Test-Path -LiteralPath (Join-Path $w $_) }
        if ($old) {
            $dir = Join-Path $OutRoot ('Cleanup ' + (Stamp) + ' old UE4SS')
            $entries = New-Object System.Collections.Generic.List[object]
            foreach ($n in $old) {
                $from = Join-Path $w $n
                $to = Join-Path $dir ('game\' + $from.Substring($Script:Game.Length).TrimStart('\'))
                if (Move-Thing $from $to) { $entries.Add([pscustomobject]@{ From = $from; To = $to; Cat = 'loaders' }) }
            }
            Save-Manifest $dir $entries
            Say ('Old UE4SS moved to ' + $dir) 'DarkGray'
        }
        Copy-Item -Path (Join-Path $out '*') -Destination $w -Recurse -Force
        if ((Test-Path -LiteralPath (Join-Path $w 'dwmapi.dll')) -and (Test-Path -LiteralPath (Join-Path $w 'ue4ss\UE4SS.dll'))) {
            Say 'UE4SS 4.0.0 is installed.' 'Green'
            return $true
        }
        Say 'Something went wrong: UE4SS is not in the game folder.' 'Red'
        return $false
    } finally {
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Get-Cleanups {
    if (-not (Test-Path -LiteralPath $OutRoot)) { return @() }
    @(Get-ChildItem -LiteralPath $OutRoot -Directory | Where-Object { ($_.Name -like 'Cleanup *') -and (Test-Path -LiteralPath (Join-Path $_.FullName 'manifest.json')) } | Sort-Object Name -Descending)
}

function Invoke-Restore($Dir) {
    if (Test-Running) { Say 'Ready or Not is running. Close it first. Nothing was changed.' 'Red'; return }
    $m = ConvertFrom-Json (Get-Content -LiteralPath (Join-Path $Dir 'manifest.json') -Raw); $m = @($m)
    Step ('Putting back ' + (Split-Path $Dir -Leaf))
    $back = 0
    $kept = 0
    $gone = 0
    for ($i = $m.Count - 1; $i -ge 0; $i--) {
        $e = $m[$i]
        if ($e.Cat -eq 'launch') {
            if (Test-SteamOpen) { Say ('Steam is open. Set the launch options back in Steam yourself: ' + $e.Value) 'Yellow' }
            elseif (Set-LaunchOption $e.File $e.Value) { $back++; Say ('back    Steam launch options: ' + $e.Value) 'DarkGray' }
            else { Say ('Could not set the Steam launch options back: ' + $e.Value) 'Red' }
            continue
        }
        if (-not $e.From) { continue }
        if (-not (Test-Path -LiteralPath $e.To)) { $gone++; continue }
        if (Test-Path -LiteralPath $e.From) { $kept++; Say ('skipped ' + $e.From + '  (a newer one is there)') 'DarkGray'; continue }
        try {
            if (Move-Thing $e.To $e.From) { $back++; Say ('back    ' + $e.From) 'DarkGray' } else { Say ('FAILED  ' + $e.From) 'Red' }
        } catch { Say ('FAILED  ' + $e.From) 'Red' }
    }
    Write-Host ''
    Say ("Put back $back item(s).") 'Green'
    if ($kept) { Say ("$kept item(s) were skipped because the game already has a newer copy.") 'Yellow' }
    if ($gone) { Say ("$gone item(s) were no longer in the cleanup folder.") 'Yellow' }
}

function Write-Hazard {
    Write-Host '  ' -NoNewline
    for ($i = 0; $i -lt 19; $i++) {
        if ($i % 2 -eq 0) { Write-Host '////' -NoNewline -ForegroundColor Black -BackgroundColor Yellow }
        else { Write-Host '////' -NoNewline -ForegroundColor DarkYellow -BackgroundColor Black }
    }
    Write-Host ''
}

function Show-Header {
    if (-not $Script:KeyQueue) { try { Clear-Host } catch {} }
    Write-Host ''
    foreach ($l in $Banner) { Write-Host ('  ' + $l) -ForegroundColor Yellow }
    Write-Host ''
    Write-Hazard
    Write-Host ('  v' + $Version + '   ') -NoNewline -ForegroundColor DarkYellow
    Write-Host 'Moves mods out of Ready or Not. Nothing is ever deleted.' -ForegroundColor DarkGray
    Write-Host '  Game   ' -NoNewline -ForegroundColor DarkGray
    if ($Script:Game) { Write-Host $Script:Game -ForegroundColor Gray } else { Write-Host 'not found' -ForegroundColor Red }
    if (Test-Running) { Write-Host '  Ready or Not is running. Close it before cleaning.' -ForegroundColor Red }
    Write-Host ''
}

function Read-Nav {
    if ($Script:KeyQueue) {
        if ($Script:KeyQueue.Count -eq 0) { return 'Quit' }
        return [string]$Script:KeyQueue.Dequeue()
    }
    while ($true) {
        $k = [Console]::ReadKey($true)
        switch ($k.Key) {
            'UpArrow' { return 'Up' }
            'DownArrow' { return 'Down' }
            'W' { return 'Up' }
            'S' { return 'Down' }
            'Enter' { return 'Enter' }
            'Spacebar' { return 'Space' }
            'Escape' { return 'Escape' }
            'Backspace' { return 'Escape' }
            'Home' { return 'Home' }
            'End' { return 'End' }
        }
    }
}

function Wait-Key {
    Write-Host ''
    Write-Host '  Press any key to go back' -ForegroundColor DarkGray
    if ($Script:KeyQueue) { if ($Script:KeyQueue.Count) { $Script:KeyQueue.Dequeue() | Out-Null }; return }
    [Console]::ReadKey($true) | Out-Null
}

function Show-Menu($Title, $Entries, [int]$Sel = 0, [scriptblock]$Above = $null) {
    while ($true) {
        Show-Header
        if ($Above) { & $Above }
        Write-Host ('  ' + $Title) -ForegroundColor White
        Write-Host ''
        for ($i = 0; $i -lt $Entries.Count; $i++) {
            if ($i -eq $Sel) {
                Write-Host '  ' -NoNewline
                Write-Host (' > ' + $Entries[$i].Label).PadRight(46) -ForegroundColor Black -BackgroundColor Yellow
            } else {
                Write-Host ('    ' + $Entries[$i].Label) -ForegroundColor Gray
            }
        }
        Write-Host ''
        Write-Host ('  ' + $Entries[$Sel].Help) -ForegroundColor DarkGray
        Write-Host ''
        Write-Host '  Up/Down move   Enter select   Esc back' -ForegroundColor DarkGray
        switch (Read-Nav) {
            'Up' { $Sel = ($Sel - 1 + $Entries.Count) % $Entries.Count }
            'Down' { $Sel = ($Sel + 1) % $Entries.Count }
            'Home' { $Sel = 0 }
            'End' { $Sel = $Entries.Count - 1 }
            'Enter' { return $Sel }
            'Escape' { return -1 }
            'Quit' { return -2 }
        }
    }
}

function E($Label, $Help) { [pscustomobject]@{ Label = $Label; Help = $Help } }

function Show-Options {
    $sel = 0
    $n = $Options.Count
    while ($true) {
        Show-Header
        Write-Host '  Options' -ForegroundColor White
        Write-Host '  What "Clean my game" does. Saved for next time.' -ForegroundColor DarkGray
        $grp = ''
        for ($i = 0; $i -le $n; $i++) {
            if ($i -lt $n) {
                $o = $Options[$i]
                if ($o.Group -ne $grp) { $grp = $o.Group; Write-Host ''; Write-Host ('  ' + $grp) -ForegroundColor DarkYellow }
                $box = if ($o.On) { '[x] ' } else { '[ ] ' }
                $label = $box + $o.Title
            } else {
                Write-Host ''
                $label = 'Back'
            }
            if ($i -eq $sel) {
                Write-Host '  ' -NoNewline
                Write-Host (' > ' + $label).PadRight(46) -ForegroundColor Black -BackgroundColor Yellow
            } elseif ($i -lt $n -and $Options[$i].On) {
                Write-Host ('    ' + $label) -ForegroundColor White
            } else {
                Write-Host ('    ' + $label) -ForegroundColor DarkGray
            }
        }
        Write-Host ''
        if ($sel -lt $n) { Write-Host ('  ' + $Options[$sel].Help) -ForegroundColor DarkGray } else { Write-Host '  Save and go back.' -ForegroundColor DarkGray }
        Write-Host ''
        Write-Host '  Up/Down move   Space/Enter switch on or off   Esc back' -ForegroundColor DarkGray
        $k = Read-Nav
        if ($k -eq 'Up') { $sel = ($sel - 1 + $n + 1) % ($n + 1) }
        elseif ($k -eq 'Down') { $sel = ($sel + 1) % ($n + 1) }
        elseif ($k -eq 'Home') { $sel = 0 }
        elseif ($k -eq 'End') { $sel = $n }
        elseif ($k -in @('Enter', 'Space')) {
            if ($sel -lt $n) { $Options[$sel].On = -not $Options[$sel].On }
            elseif ($k -eq 'Enter') { Save-Settings; return }
        }
        elseif ($k -in @('Escape', 'Quit')) { Save-Settings; return }
    }
}

function Show-Clean {
    while ($true) {
        $items = Get-Items
        $vortex = [bool](Get-ChildItem -LiteralPath $Script:Game -Filter 'vortex.deployment*.json' -Force -ErrorAction SilentlyContinue)
        $launch = @(Get-LaunchConfigs)
        $above = {
            Write-Host '  Found in your game' -ForegroundColor White
            Write-Host ''
            foreach ($cat in $AllCats) {
                $set = @($items | Where-Object { $_.Cat -eq $cat })
                $size = ($set | Measure-Object -Property Size -Sum).Sum
                if (-not $size) { $size = 0 }
                $txt = (Title-Of $cat).PadRight(38) + ('{0} item(s)' -f $set.Count).PadRight(12) + (Fmt-Size $size)
                if (Opt $cat) {
                    if ($set.Count) { Write-Host ('    [x] ' + $txt) -ForegroundColor White } else { Write-Host ('    [x] ' + $txt) -ForegroundColor DarkGray }
                } else {
                    Write-Host ('    [ ] ' + $txt + '   kept') -ForegroundColor DarkGray
                }
            }
            $extra = @()
            foreach ($k in @('list', 'report', 'launch', 'steam', 'ue4ss')) { if (Opt $k) { $extra += (Title-Of $k) } }
            foreach ($c in $launch) {
                Write-Host ''
                if (Opt 'launch') { Write-Host ('    [x] Steam launch options: ' + $c.Value) -ForegroundColor White }
                else { Write-Host ('    [ ] Steam launch options: ' + $c.Value + '   kept') -ForegroundColor DarkGray }
            }
            if ($extra.Count) { Write-Host ''; Write-Host ('    Also: ' + ($extra -join ', ')) -ForegroundColor DarkGray }
            if ($vortex) {
                Write-Host ''
                Write-Host '    Vortex manages this game. Open Vortex, click Purge on the Mods page,' -ForegroundColor Red
                Write-Host '    then close it, or Vortex will put the mods straight back.' -ForegroundColor Red
            }
            Write-Host ''
        }
        $r = Show-Menu 'Ready?' @(
            (E 'Start cleaning' 'Move everything marked [x] into a folder on your Desktop.')
            (E 'Change options' 'Choose what gets moved and what else happens.')
            (E 'Back' 'Change nothing.')
        ) 0 $above
        if ($r -eq 0) { Show-Header; Invoke-Clean; Wait-Key; return }
        elseif ($r -eq 1) { Show-Options }
        else { return }
    }
}

function Show-Restore {
    $list = Get-Cleanups
    if ($list.Count -eq 0) { Show-Header; Say 'No cleanups found yet.' 'Yellow'; Wait-Key; return }
    $entries = @()
    foreach ($d in $list) {
        $c = ConvertFrom-Json (Get-Content -LiteralPath (Join-Path $d.FullName 'manifest.json') -Raw); $c = @($c).Count
        $entries += (E ($d.Name.Substring(8)) ("$c item(s) in " + $d.FullName))
    }
    $entries += (E 'Back' 'Change nothing.')
    $r = Show-Menu 'Put which cleanup back?' $entries
    if ($r -lt 0 -or $r -ge $list.Count) { return }
    Show-Header
    Invoke-Restore $list[$r].FullName
    Wait-Key
}

function Ask-Game {
    Show-Header
    Say 'Could not find Ready or Not.' 'Yellow'
    Say 'In Steam: right-click Ready or Not > Manage > Browse local files,' 'Gray'
    Say 'then copy the folder path from the top of that window.' 'Gray'
    Write-Host ''
    if ($Script:KeyQueue) { return }
    try { [Console]::CursorVisible = $true } catch {}
    $p = (Read-Host '  Paste it here and press Enter').Trim().Trim('"')
    try { [Console]::CursorVisible = $false } catch {}
    if (Test-Game $p) { $Script:Game = $p; Save-Settings; return }
    Say 'That is not the Ready or Not folder. It needs to contain ReadyOrNot\Binaries\Win64.' 'Red'
    Wait-Key
}

function Need-Game {
    if (-not $Script:Game) { Ask-Game }
    return [bool]$Script:Game
}

function Open-Out {
    New-Item -ItemType Directory -Force -Path $OutRoot | Out-Null
    if (-not $Test) { Start-Process explorer.exe $OutRoot }
}

function Main-Menu {
    $sel = 0
    while ($true) {
        $r = Show-Menu 'Main menu' @(
            (E 'Clean my game' 'Move mods out so the game runs like a fresh install. Shows what it found first.')
            (E 'Options' 'Choose what gets cleaned: ReShade, UE4SS, settings, mod.io downloads and more.')
            (E 'Save my mod list' 'Write a .txt of every mod installed right now. Changes nothing.')
            (E 'Make a crash report' 'Zip the game log and newest crash so you can send it to someone. Changes nothing.')
            (E 'Install UE4SS 4.0.0' 'The Lua mod loader, from the official GitHub release, set up for Ready or Not.')
            (E 'Put a cleanup back' 'Move everything from an earlier cleanup back into the game.')
            (E 'Open output folder' ('Cleanups, mod lists and reports go to ' + $OutRoot))
            (E 'Change game folder' 'Pick a different Ready or Not install.')
            (E 'Quit' 'Close the cleaner.')
        ) $sel
        if ($r -lt 0) {
            if ($r -eq -2) { return }
            $r = 8
        }
        $sel = $r
        switch ($r) {
            0 { if (Need-Game) { Show-Clean } }
            1 { Show-Options }
            2 {
                if (Need-Game) {
                    Show-Header
                    $p = Join-Path $OutRoot ('Mod list ' + (Stamp) + '.txt')
                    Write-ModList (Get-Items) $p
                    Say 'Saved:' 'Green'
                    Say ('  ' + $p) 'White'
                    if (-not $Test) { Start-Process notepad.exe ('"' + $p + '"') }
                    Wait-Key
                }
            }
            3 {
                if (Need-Game) {
                    Show-Header
                    Step 'Making a crash report'
                    $p = Join-Path $OutRoot ('Crash report ' + (Stamp) + '.zip')
                    New-Report (Get-Items) $p
                    Say 'Saved:' 'Green'
                    Say ('  ' + $p) 'White'
                    Wait-Key
                }
            }
            4 { if (Need-Game) { Show-Header; Install-UE4SS | Out-Null; Wait-Key } }
            5 { if (Need-Game) { Show-Restore } }
            6 { Open-Out }
            7 { $Script:Game = $null; $Script:SavedGame = $null; Ask-Game; if (-not $Script:Game) { $Script:Game = Find-Game } }
            8 { return }
        }
    }
}

try {
    Load-Settings
    $Script:Game = Find-Game
    if ($env:RON_MODE) {
        switch ($env:RON_MODE) {
            'scan' {
                Write-Host ('game ' + $Script:Game)
                $all = Get-Items; foreach ($i in $all) { Write-Host ('{0,-8} {1,10}  {2}' -f $i.Cat, (Fmt-Size $i.Size), $i.Name) }
                foreach ($c in @(Get-LaunchConfigs)) { Write-Host ('launch   ' + $c.Value) }
            }
            'clean' { Invoke-Clean }
            'list' { Write-ModList (Get-Items) (Join-Path $OutRoot 'Mod list.txt') }
            'report' { New-Report (Get-Items) (Join-Path $OutRoot 'Crash report.zip') }
            'restore' { Invoke-Restore (Get-Cleanups)[0].FullName }
            'ue4ss' { Install-UE4SS | Out-Null }
        }
        exit 0
    }
    try { [Console]::CursorVisible = $false } catch {}
    try { $Host.UI.RawUI.WindowTitle = 'RoN Mod Cleaner' } catch {}
    if (-not $Script:Game) { Ask-Game }
    Main-Menu
    try { [Console]::CursorVisible = $true } catch {}
    exit 0
} catch {
    try { [Console]::CursorVisible = $true } catch {}
    Write-Host ''
    Write-Host ('  Something went wrong: ' + $_.Exception.Message) -ForegroundColor Red
    Write-Host ('  ' + $_.InvocationInfo.PositionMessage) -ForegroundColor DarkGray
    Write-Host ''
    if (-not $Script:KeyQueue -and -not $env:RON_MODE) { Write-Host '  Press any key to close' -ForegroundColor DarkGray; [Console]::ReadKey($true) | Out-Null }
    exit 1
}
