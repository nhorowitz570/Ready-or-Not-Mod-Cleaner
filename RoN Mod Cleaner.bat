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
$Version = '2.0.0'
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
    $todo = @($items | Where-Object { Opt $_.Cat }).Count
    $Script:Progress = @(0, $todo)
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
            $Script:Progress = @(($moved + $failed), $todo)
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
    Say ''
    Say ("Done. Moved $moved item(s). Nothing was deleted.") 'Green'
    if ($failed) { Say ("$failed item(s) could not be moved.") 'Red' }
    Say 'Everything is in:' 'Gray'
    Say ('  ' + $dir) 'White'
    if ((Opt 'steam') -and -not $Test) { Say 'Wait until Steam finishes checking the files, then start the game.' 'Yellow' }
    Say 'Use Undo a cleanup to put it back.' 'DarkGray'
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
            if (Move-Thing $e.To $e.From) { $back++; Say ('back    ' + (Short $e.From)) 'DarkGray' } else { Say ('FAILED  ' + (Short $e.From)) 'Red' }
        } catch { Say ('FAILED  ' + $e.From) 'Red' }
    }
    Say ''
    Say ("Put back $back item(s).") 'Green'
    if ($kept) { Say ("$kept item(s) were skipped because the game already has a newer copy.") 'Yellow' }
    if ($gone) { Say ("$gone item(s) were no longer in the cleanup folder.") 'Yellow' }
}

$RepakUrl = 'https://github.com/trumank/repak/releases/download/v0.2.3/repak_cli-x86_64-pc-windows-msvc.zip'
$RepakSha = '6720D602144D75DF477A99D5BEDB6EA780997546AFC335901D4937CAFEAA73FA'
$ToolsDir = Join-Path $CfgDir 'tools'
$DisabledRoot = Join-Path $CfgDir 'disabled'
$BuiltInLua = @('BPModLoaderMod', 'BPML_GenericFunctions', 'CheatManagerEnablerMod', 'ConsoleCommandsMod', 'ConsoleEnablerMod', 'SplitScreenMod', 'LineTraceMod', 'Keybinds', 'jsbLuaProfilerMod')
$GameModules = @('ReadyOrNotSteam-Win64-Shipping', 'ntdll', 'kernel32', 'KERNELBASE', 'ucrtbase', 'msvcrt', 'user32', 'VCRUNTIME140', 'VCRUNTIME140_1', 'MSVCP140', 'D3D12Core', 'd3d12', 'dxgi', 'tbbmalloc', 'tbb', 'tbb12', 'EOSSDK-Win64-Shipping', 'fmod', 'fmodstudio', 'UnknownFunction', 'steam_api64')

$Script:Cache = @{}
$Script:Conflicts = $null
$Script:Findings = $null

function Invalidate { $Script:Cache = @{} }
function Get-CachedItems { if (-not $Script:Cache.ContainsKey('items')) { $Script:Cache['items'] = Get-Items }; return , $Script:Cache['items'] }
function Get-CachedMods { if (-not $Script:Cache.ContainsKey('mods')) { $Script:Cache['mods'] = Get-Mods }; return , $Script:Cache['mods'] }

function Get-BuildDate {
    $mf = Join-Path $Script:Game 'Manifest_NonUFSFiles_Win64.txt'
    $best = $null
    if (Test-Path -LiteralPath $mf) {
        foreach ($line in [IO.File]::ReadAllLines($mf)) {
            $t = ($line -split "`t")
            if ($t.Count -lt 2) { continue }
            $d = [datetime]::MinValue
            if ([datetime]::TryParse($t[1].Trim(), [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal, [ref]$d)) {
                if (-not $best -or $d -gt $best) { $best = $d }
            }
        }
    }
    if (-not $best) {
        $exe = Join-Path $Script:Game 'ReadyOrNot\Binaries\Win64\ReadyOrNotSteam-Win64-Shipping.exe'
        if (Test-Path -LiteralPath $exe) { $best = (Get-Item -LiteralPath $exe).LastWriteTimeUtc }
    }
    return $best
}

function Clean-Name($Name) {
    $n = $Name -creplace '^[A-Z]{3}-', ''
    $n = $n -replace '\s\d+\s\S+\s\d{4}-\d{2}-\d{2}T\d{2}-\d{2}Z\s\S+$', ''
    $n = $n -replace '-\d{2,6}-.*-\d{9,}$', ''
    return $n.Trim()
}

function Get-LuaDir {
    $w = Join-Path $Script:Game 'ReadyOrNot\Binaries\Win64'
    foreach ($d in @((Join-Path $w 'ue4ss\Mods'), (Join-Path $w 'Mods'))) { if (Test-Path -LiteralPath $d) { return $d } }
    return $null
}

function Read-ModsTxt($Dir) {
    $state = @{}
    $txt = Join-Path $Dir 'mods.txt'
    if (Test-Path -LiteralPath $txt) {
        foreach ($line in Get-Content -LiteralPath $txt) {
            if ($line -match '^\s*([^;:]+?)\s*:\s*([01])') { $state[$Matches[1]] = ($Matches[2] -eq '1') }
        }
    }
    return $state
}

function Get-Mods {
    $list = New-Object System.Collections.Generic.List[object]
    if (-not $Script:Game) { return , $list }
    $build = Get-BuildDate
    $roots = @(@{ Root = $Script:Game; On = $true }, @{ Root = (Join-Path $DisabledRoot 'game'); On = $false })
    foreach ($rt in $roots) {
        $paks = Join-Path $rt.Root 'ReadyOrNot\Content\Paks'
        if (-not (Test-Path -LiteralPath $paks)) { continue }
        $groups = New-Object System.Collections.Generic.List[object]
        foreach ($sub in @('~mods', 'LogicMods', 'mod.io')) {
            $d = Join-Path $paks $sub
            if (-not (Test-Path -LiteralPath $d)) { continue }
            foreach ($f in Get-ChildItem -LiteralPath $d -Force -ErrorAction SilentlyContinue) {
                if ($f.PSIsContainer) { $groups.Add(@{ Where = $sub; Name = (Clean-Name $f.Name); Paths = @($f.FullName) }) }
            }
            $loose = @(Get-ChildItem -LiteralPath $d -File -Force -ErrorAction SilentlyContinue | Group-Object BaseName)
            foreach ($gr in $loose) { $groups.Add(@{ Where = $sub; Name = $gr.Name; Paths = @($gr.Group | ForEach-Object { $_.FullName }) }) }
        }
        $rootLoose = @(Get-ChildItem -LiteralPath $paks -File -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch '^pakchunk\d+-Windows\.(pak|sig)$' } | Group-Object BaseName)
        foreach ($gr in $rootLoose) { $groups.Add(@{ Where = 'Paks'; Name = $gr.Name; Paths = @($gr.Group | ForEach-Object { $_.FullName }) }) }
        foreach ($gr in $groups) {
            $files = @()
            foreach ($p in $gr.Paths) {
                if (Test-Path -LiteralPath $p -PathType Container) { $files += @(Get-ChildItem -LiteralPath $p -Recurse -File -Force -ErrorAction SilentlyContinue) }
                else { $files += @(Get-Item -LiteralPath $p -Force) }
            }
            $pk = @($files | Where-Object { $_.Extension -eq '.pak' })
            if ($pk.Count -eq 0) { continue }
            $newest = ($pk | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1).LastWriteTimeUtc
            $size = ($files | Measure-Object -Property Length -Sum).Sum
            $rel = @($gr.Paths | ForEach-Object { $_.Substring($rt.Root.Length).TrimStart('\') })
            $list.Add([pscustomobject]@{
                Kind = 'pak'; Name = $gr.Name; Where = $gr.Where; On = $rt.On; Rel = $rel; Root = $rt.Root
                Paks = @($pk | ForEach-Object { $_.FullName }); Size = [double]$size; Date = $newest
                Old = [bool]($build -and $newest -and $newest -lt $build); BuiltIn = $false
            })
        }
    }
    $lua = Get-LuaDir
    if ($lua) {
        $state = Read-ModsTxt $lua
        foreach ($d in Get-ChildItem -LiteralPath $lua -Directory -Force -ErrorAction SilentlyContinue) {
            if ($d.Name -eq 'shared') { continue }
            $on = (Test-Path -LiteralPath (Join-Path $d.FullName 'enabled.txt')) -or ($state[$d.Name] -eq $true)
            $size = (Get-ChildItem -LiteralPath $d.FullName -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
            $newest = (Get-ChildItem -LiteralPath $d.FullName -Recurse -File -Force -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1)
            $list.Add([pscustomobject]@{
                Kind = 'lua'; Name = $d.Name; Where = 'UE4SS'; On = $on; Rel = @(); Root = $d.FullName; Paks = @()
                Size = [double]$size; Date = $(if ($newest) { $newest.LastWriteTimeUtc } else { $null }); Old = $false; BuiltIn = ($BuiltInLua -contains $d.Name)
            })
        }
    }
    return , $list
}

function Set-ModOn($Mod, [bool]$On) {
    if (Test-Running) { return 'Close Ready or Not first.' }
    if ($Mod.Kind -eq 'lua') {
        $dir = $Mod.Root
        $lua = Split-Path $dir
        $en = Join-Path $dir 'enabled.txt'
        $off = Join-Path $dir 'enabled.txt.off'
        $txt = Join-Path $lua 'mods.txt'
        $lines = @()
        if (Test-Path -LiteralPath $txt) { $lines = @(Get-Content -LiteralPath $txt) }
        $found = $false
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -match ('^\s*' + [regex]::Escape($Mod.Name) + '\s*:\s*[01]')) {
                $lines[$i] = $Mod.Name + ' : ' + $(if ($On) { '1' } else { '0' })
                $found = $true
            }
        }
        if ($On) {
            if (Test-Path -LiteralPath $off) { Move-Item -LiteralPath $off -Destination $en -Force }
            elseif (-not $found -and -not (Test-Path -LiteralPath $en)) { $lines += ($Mod.Name + ' : 1'); $found = $true }
        } else {
            if (Test-Path -LiteralPath $en) { Move-Item -LiteralPath $en -Destination $off -Force }
        }
        if ($found -or (Test-Path -LiteralPath $txt)) { Set-Content -LiteralPath $txt -Value $lines -Encoding ASCII }
        return $null
    }
    $from = $Mod.Root
    $to = if ($On) { $Script:Game } else { Join-Path $DisabledRoot 'game' }
    foreach ($r in $Mod.Rel) {
        $a = Join-Path $from $r
        $b = Join-Path $to $r
        if (Test-Path -LiteralPath $b) { return ('Already there: ' + $r) }
        if (-not (Move-Thing $a $b)) { return ('Could not move ' + $r) }
    }
    return $null
}

function Ensure-Repak {
    $exe = Join-Path $ToolsDir 'repak.exe'
    if (Test-Path -LiteralPath $exe) { return $exe }
    Step 'Getting repak, the free pak reader (about 2 MB, one time)'
    $tmp = Join-Path $env:TEMP ('ronmc_repak_' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    try {
        $zip = Join-Path $tmp 'repak.zip'
        $local = $null
        if ($env:RONMC_SELF) { $local = Join-Path (Split-Path $env:RONMC_SELF) 'repak_cli-x86_64-pc-windows-msvc.zip' }
        if ($local -and (Test-Path -LiteralPath $local)) { Copy-Item -LiteralPath $local -Destination $zip }
        else {
            try {
                [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
                Invoke-WebRequest -UseBasicParsing -Uri $RepakUrl -OutFile $zip
            } catch { & curl.exe -L --fail --silent --show-error -o $zip $RepakUrl 2>$null }
        }
        if (-not (Test-Path -LiteralPath $zip)) { Say 'Download failed. Check your connection.' 'Red'; return $null }
        if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $RepakSha) { Say 'The download did not arrive intact. Try again.' 'Red'; return $null }
        Expand-Archive -LiteralPath $zip -DestinationPath (Join-Path $tmp 'out') -Force
        $found = Get-ChildItem -LiteralPath (Join-Path $tmp 'out') -Recurse -Filter 'repak.exe' | Select-Object -First 1
        if (-not $found) { Say 'Could not unpack repak.' 'Red'; return $null }
        New-Item -ItemType Directory -Force -Path $ToolsDir | Out-Null
        Copy-Item -LiteralPath $found.FullName -Destination $exe -Force
        Say 'repak is ready.' 'Green'
        return $exe
    } finally {
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Find-Conflicts {
    $rp = Ensure-Repak
    if (-not $rp) { return $null }
    $mods = @((Get-CachedMods) | Where-Object { $_.Kind -eq 'pak' -and $_.On })
    Step ('Reading ' + $mods.Count + ' pak mod(s)')
    $own = New-Object 'System.Collections.Generic.Dictionary[string,System.Collections.Generic.List[int]]' ([StringComparer]::OrdinalIgnoreCase)
    $bad = @()
    for ($m = 0; $m -lt $mods.Count; $m++) {
        $Script:Progress = @($m, $mods.Count)
        foreach ($pak in $mods[$m].Paks) {
            $out = & { $ErrorActionPreference = 'Continue'; & $rp list $pak 2>$null }
            if ($LASTEXITCODE -ne 0) { $bad += (Split-Path $pak -Leaf); continue }
            foreach ($line in $out) {
                $k = $line.Trim()
                if (-not $k) { continue }
                $l = $null
                if (-not $own.TryGetValue($k, [ref]$l)) { $l = New-Object 'System.Collections.Generic.List[int]'; $own[$k] = $l }
                if (-not $l.Contains($m)) { $l.Add($m) }
            }
        }
        Say ('read    ' + $mods[$m].Name) 'DarkGray'
    }
    $Script:Progress = @($mods.Count, $mods.Count)
    $groups = @{}
    foreach ($kv in $own.GetEnumerator()) {
        if ($kv.Value.Count -lt 2) { continue }
        $key = (($kv.Value | Sort-Object) -join ',')
        if (-not $groups.ContainsKey($key)) { $groups[$key] = @{ Mods = @($kv.Value | Sort-Object); Count = 0; Samples = New-Object System.Collections.Generic.List[string] } }
        $groups[$key].Count++
        if ($groups[$key].Samples.Count -lt 3) { $groups[$key].Samples.Add($kv.Key) }
    }
    $res = New-Object System.Collections.Generic.List[object]
    foreach ($gr in $groups.Values) {
        $names = @($gr.Mods | ForEach-Object { $mods[$_].Name })
        $win = $gr.Mods | Sort-Object @{ Expression = { if ((Split-Path $mods[$_].Paks[0] -Leaf) -match '_P\.pak$') { 1 } else { 0 } } }, @{ Expression = { $mods[$_].Paks[0].Substring($mods[$_].Root.Length) } } | Select-Object -Last 1
        $res.Add([pscustomobject]@{ Mods = $names; Count = $gr.Count; Samples = @($gr.Samples); Winner = $mods[$win].Name })
    }
    $sorted = @($res | Sort-Object Count -Descending)
    if ($bad.Count) { Say ('Could not read: ' + ($bad -join ', ')) 'Yellow' }
    if ($sorted.Count) { Say ("Found $($sorted.Count) conflict(s).") 'Yellow' } else { Say 'No conflicts. No two mods replace the same file.' 'Green' }
    return , $sorted
}

function Get-CrashInfo {
    $cr = Join-Path $SavedDir 'Crashes'
    if (-not (Test-Path -LiteralPath $cr)) { return $null }
    $last = Get-ChildItem -LiteralPath $cr -Directory -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $last) { return $null }
    $info = [pscustomobject]@{ When = $last.LastWriteTime; Error = ''; Stack = @(); Modules = @(); Dir = $last.FullName }
    $xml = Get-ChildItem -LiteralPath $last.FullName -Filter '*.runtime-xml' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($xml) {
        $t = [IO.File]::ReadAllText($xml.FullName)
        $m = [regex]::Match($t, '<ErrorMessage>(.*?)</ErrorMessage>', 'Singleline')
        if ($m.Success) { $info.Error = [System.Net.WebUtility]::HtmlDecode($m.Groups[1].Value).Trim() }
        foreach ($m in [regex]::Matches($t, '<(PCallStack|CallStack)>(.*?)</\1>', 'Singleline')) {
            $st = @(([System.Net.WebUtility]::HtmlDecode($m.Groups[2].Value) -split "`r?`n") | ForEach-Object { ($_ -replace '\s+', ' ').Trim() } | Where-Object { $_ })
            if ($st.Count) { $info.Stack = $st; break }
        }
        $info.Modules = @($info.Stack | ForEach-Object { if ($_ -match '^([^!\s]+)(!| 0x)') { $Matches[1] } } | Select-Object -Unique)
    }
    return $info
}

function New-Finding($Sev, $Title, $Detail) { [pscustomobject]@{ Sev = $Sev; Title = $Title; Detail = $Detail } }

function Get-Diagnosis {
    $f = New-Object System.Collections.Generic.List[object]
    $w = Join-Path $Script:Game 'ReadyOrNot\Binaries\Win64'
    $mods = Get-CachedMods
    $crash = Get-CrashInfo
    if ($crash) {
        $err = ($crash.Error -split "`n")[0]
        if (-not $err) { $err = 'no error message saved' }
        $f.Add((New-Finding 'info' ('Last crash: ' + $crash.When.ToString('yyyy-MM-dd HH:mm')) $err))
        $odd = @($crash.Modules | Where-Object { $GameModules -notcontains $_ })
        foreach ($mod in $odd) {
            $why = switch -regex ($mod) {
                '^(UE4SS|dwmapi|xinput1_3|version|dsound|winmm|dinput8)$' { 'UE4SS or a mod loader DLL. Update UE4SS or turn off Lua mods.'; break }
                '^(ReShade|ReShade64|d3d11|opengl32)$' { 'ReShade or a shader injector. Try without it.'; break }
                '^(nvwgf2umx|nvoglv64|nvapi64|nvngx_dlss|sl\..*)$' { 'the NVIDIA driver or DLSS. Update the driver, or turn DLSS or frame generation off.'; break }
                '^(amdxx64|amdxc64|atiumd.*)$' { 'the AMD driver. Update the driver.'; break }
                '^(igd.*|igc64)$' { 'the Intel graphics driver. Update the driver.'; break }
                default { 'not part of the game. Find what installed it.' }
            }
            $f.Add((New-Finding 'high' ('The crash went through ' + $mod) ('That is ' + $why)))
        }
    } else {
        $f.Add((New-Finding 'info' 'No crash reports found' 'The game has not saved a crash report, or the reports were cleaned out.'))
    }
    $old = @($mods | Where-Object { $_.On -and $_.Old })
    if ($old.Count) {
        $f.Add((New-Finding 'warn' ("$($old.Count) pak mod(s) are older than the last game update") ('After an update, old pak mods are the most common crash cause: ' + (($old | Select-Object -First 6 | ForEach-Object { $_.Name }) -join ', ') + $(if ($old.Count -gt 6) { ', ...' } else { '' }))))
    }
    if ($Script:Conflicts) {
        $f.Add((New-Finding 'warn' ("$($Script:Conflicts.Count) mod conflict(s)") 'Two or more mods replace the same files. Only one wins. See Conflicts.'))
    }
    $luaOn = @($mods | Where-Object { $_.Kind -eq 'lua' -and $_.On -and -not $_.BuiltIn })
    $ue = Join-Path $w 'ue4ss\UE4SS.dll'
    if (-not (Test-Path -LiteralPath $ue)) { $ue = Join-Path $w 'UE4SS.dll' }
    $hasUe = Test-Path -LiteralPath $ue
    if ($luaOn.Count -and -not $hasUe) { $f.Add((New-Finding 'high' 'Lua mods are installed but UE4SS is not' 'Install UE4SS 4.0.0 from the UE4SS page.')) }
    if ($hasUe) {
        if (-not (Test-Path -LiteralPath (Join-Path $w 'dwmapi.dll'))) { $f.Add((New-Finding 'warn' 'UE4SS is there but dwmapi.dll is missing' 'UE4SS will not load. Reinstall it from the UE4SS page.')) }
        $ini = Join-Path (Split-Path $ue) 'UE4SS-settings.ini'
        if (Test-Path -LiteralPath $ini) {
            $t = [IO.File]::ReadAllText($ini)
            $maj = [regex]::Match($t, '(?m)^MajorVersion\s*=\s*(\d+)').Groups[1].Value
            $min = [regex]::Match($t, '(?m)^MinorVersion\s*=\s*(\d+)').Groups[1].Value
            if (($maj -and $maj -ne '5') -or ($min -and $min -ne '3')) { $f.Add((New-Finding 'warn' "UE4SS is set for engine $maj.$min" 'Ready or Not runs on 5.3. Reinstall UE4SS from the UE4SS page.')) }
        }
        $ulog = Join-Path (Split-Path $ue) 'UE4SS.log'
        if (Test-Path -LiteralPath $ulog) {
            $errs = @(Get-Content -LiteralPath $ulog -Tail 3000 -ErrorAction SilentlyContinue | Where-Object { $_ -match '\[(Error|Fatal)\]|Fatal error|failed to' } | Select-Object -Last 3)
            if ($errs.Count) { $f.Add((New-Finding 'warn' 'UE4SS logged errors' (($errs | ForEach-Object { $_.Trim() }) -join ' | '))) }
        }
    }
    $dupe = @($mods | Where-Object { $_.On -and $_.Kind -eq 'pak' } | ForEach-Object { foreach ($p in $_.Paks) { Split-Path $p -Leaf } } | Group-Object | Where-Object { $_.Count -gt 1 })
    foreach ($d in $dupe) { $f.Add((New-Finding 'warn' ('Installed twice: ' + $d.Name) 'The same pak is in two places, often once from the in-game browser and once by hand. Keep one.')) }
    if (Test-Path -LiteralPath (Join-Path $Script:Game 'dxgi.dll')) { $f.Add((New-Finding 'info' 'ReShade is installed' 'If crashes mention dxgi or the GPU, try without it (Clean my game, ReShade only).')) }
    elseif (Test-Path -LiteralPath (Join-Path $w 'dxgi.dll')) { $f.Add((New-Finding 'info' 'ReShade is installed' 'If crashes mention dxgi or the GPU, try without it (Clean my game, ReShade only).')) }
    $glog = Join-Path $SavedDir 'Logs\ReadyOrNot.log'
    if (Test-Path -LiteralPath $glog) {
        $hits = @(Get-Content -LiteralPath $glog -Tail 6000 -ErrorAction SilentlyContinue | Where-Object { ($_ -match 'Error:|Fatal|Assertion failed') -and ($_ -match '/Game/Mods/|~mods|LogicMods|_P\.pak|mod\.io') } | Select-Object -Last 4)
        foreach ($h in $hits) { $f.Add((New-Finding 'warn' 'The game log names a mod in an error' $h.Trim())) }
    }
    if (-not @($f | Where-Object { $_.Sev -ne 'info' }).Count) {
        $f.Add((New-Finding 'ok' 'No obvious cause found' 'Try Copy for AI, or turn half your mods off on the Mods page and test, then narrow it down.'))
    }
    return , $f
}

function Mask($Text) {
    $t = [string]$Text
    if ($env:USERPROFILE) { $t = $t.Replace($env:USERPROFILE, '%USERPROFILE%') }
    if ($env:USERNAME) { $t = $t -replace [regex]::Escape($env:USERNAME), '<user>' }
    return $t
}

function Short($Path) {
    $t = [string]$Path
    if ($Script:Game -and $t.StartsWith($Script:Game, 'OrdinalIgnoreCase')) { return $t.Substring($Script:Game.Length).TrimStart('\') }
    return (Mask $t)
}

function Build-AIPrompt {
    $L = New-Object System.Collections.Generic.List[string]
    $L.Add('I play Ready or Not (Unreal Engine 5.3) on PC with mods, and the game is crashing or misbehaving. Using the information below, tell me which mod or file is the most likely cause and exactly what to remove, update or change. If more than one thing could be the cause, rank them.')
    $L.Add('')
    $b = Get-BuildDate
    $L.Add('Game build date: ' + $(if ($b) { $b.ToString('yyyy-MM-dd') } else { 'unknown' }))
    $mods = Get-CachedMods
    $L.Add('')
    $L.Add('Installed mods (name | type | on/off | date | note):')
    foreach ($m in $mods) {
        $note = @()
        if ($m.Old) { $note += 'older than game update' }
        if ($m.BuiltIn) { $note += 'built into UE4SS' }
        $L.Add(('- {0} | {1} | {2} | {3} | {4}' -f $m.Name, $(if ($m.Kind -eq 'lua') { 'UE4SS Lua' } else { 'pak in ' + $m.Where }), $(if ($m.On) { 'on' } else { 'off' }), $(if ($m.Date) { $m.Date.ToString('yyyy-MM-dd') } else { '?' }), ($note -join ', ')))
    }
    foreach ($c in @(Get-LaunchConfigs)) { $L.Add('Steam launch options: ' + $c.Value) }
    if ($Script:Conflicts) {
        $L.Add('')
        $L.Add('Mod conflicts (mods replacing the same files):')
        foreach ($c in $Script:Conflicts) { $L.Add('- ' + ($c.Mods -join ' vs ') + ': ' + $c.Count + ' files, e.g. ' + ($c.Samples -join ', ')) }
    }
    $L.Add('')
    $L.Add('Automatic checks found:')
    foreach ($x in (Get-Diagnosis)) { $L.Add('- [' + $x.Sev + '] ' + $x.Title + ': ' + $x.Detail) }
    $crash = Get-CrashInfo
    if ($crash) {
        $L.Add('')
        $L.Add('Last crash, ' + $crash.When.ToString('yyyy-MM-dd HH:mm') + ':')
        $L.Add('Error: ' + $crash.Error)
        $L.Add('Call stack:')
        foreach ($s in ($crash.Stack | Select-Object -First 30)) { $L.Add('  ' + $s) }
    }
    $glog = Join-Path $SavedDir 'Logs\ReadyOrNot.log'
    if (Test-Path -LiteralPath $glog) {
        $L.Add('')
        $L.Add('Last 120 lines of ReadyOrNot.log:')
        foreach ($s in (Get-Content -LiteralPath $glog -Tail 120 -ErrorAction SilentlyContinue)) { $L.Add('  ' + $s) }
    }
    $w = Join-Path $Script:Game 'ReadyOrNot\Binaries\Win64'
    foreach ($ul in @((Join-Path $w 'ue4ss\UE4SS.log'), (Join-Path $w 'UE4SS.log'))) {
        if (-not (Test-Path -LiteralPath $ul)) { continue }
        $errs = @(Get-Content -LiteralPath $ul -Tail 3000 -ErrorAction SilentlyContinue | Where-Object { $_ -match 'rror|atal|fail' } | Select-Object -Last 40)
        if ($errs.Count) {
            $L.Add('')
            $L.Add('Error lines from UE4SS.log:')
            foreach ($s in $errs) { $L.Add('  ' + $s) }
        }
        break
    }
    return (Mask ($L -join "`r`n"))
}

function Get-UE4SSInfo {
    $w = Join-Path $Script:Game 'ReadyOrNot\Binaries\Win64'
    $dll = Join-Path $w 'ue4ss\UE4SS.dll'
    if (-not (Test-Path -LiteralPath $dll)) { $dll = Join-Path $w 'UE4SS.dll' }
    if (-not (Test-Path -LiteralPath $dll)) { return $null }
    $v = (Get-Item -LiteralPath $dll).VersionInfo
    $ver = if ($v.ProductVersion) { $v.ProductVersion } elseif ($v.FileVersion) { $v.FileVersion } else { 'unknown version' }
    return [pscustomobject]@{ Path = $dll; Version = $ver; Loader = (Test-Path -LiteralPath (Join-Path $w 'dwmapi.dll')) }
}

$Code = @'
using System;
using System.Runtime.InteropServices;
public static class RonCon {
    [StructLayout(LayoutKind.Explicit, Size = 20)]
    public struct REC {
        [FieldOffset(0)] public ushort Type;
        [FieldOffset(4)] public int KeyDown;
        [FieldOffset(8)] public ushort Repeat;
        [FieldOffset(10)] public ushort VK;
        [FieldOffset(12)] public ushort Scan;
        [FieldOffset(14)] public ushort Ch;
        [FieldOffset(16)] public uint KState;
        [FieldOffset(4)] public short MX;
        [FieldOffset(6)] public short MY;
        [FieldOffset(8)] public uint MButtons;
        [FieldOffset(12)] public uint MKState;
        [FieldOffset(16)] public uint MFlags;
    }
    [DllImport("kernel32.dll")] static extern IntPtr GetStdHandle(int n);
    [DllImport("kernel32.dll")] static extern bool GetConsoleMode(IntPtr h, out uint m);
    [DllImport("kernel32.dll")] static extern bool SetConsoleMode(IntPtr h, uint m);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool ReadConsoleInputW(IntPtr h, [Out] REC[] b, uint n, out uint r);
    [DllImport("kernel32.dll")] static extern bool FlushConsoleInputBuffer(IntPtr h);
    static IntPtr hIn, hOut;
    static uint oldIn, oldOut;
    public static bool Start() {
        hIn = GetStdHandle(-10);
        hOut = GetStdHandle(-11);
        if (!GetConsoleMode(hIn, out oldIn) || !GetConsoleMode(hOut, out oldOut)) return false;
        SetConsoleMode(hOut, (oldOut | 0x1 | 0x4) & ~0x2u);
        return SetConsoleMode(hIn, 0x80 | 0x10 | 0x8);
    }
    public static void Stop() { SetConsoleMode(hIn, oldIn); SetConsoleMode(hOut, oldOut); }
    public static REC Read() { REC[] b = new REC[1]; uint r; ReadConsoleInputW(hIn, b, 1, out r); return b[0]; }
    public static void Flush() { FlushConsoleInputBuffer(hIn); }
}
'@

$Esc = [char]27
$RST = "$Esc[0m"
function Fg($r, $g, $b) { "$Esc[38;2;$r;$g;${b}m" }
function Bk($r, $g, $b) { "$Esc[48;2;$r;$g;${b}m" }
$Pal = @{
    Y = (Fg 255 214 10); A = (Fg 255 159 28); O = (Fg 255 105 45); R = (Fg 255 85 85); G = (Fg 90 230 140); C = (Fg 110 200 255)
    T = (Fg 225 225 230); D = (Fg 125 125 138); DD = (Fg 72 72 84); W = (Fg 255 255 255); K = (Fg 14 14 16); Sh = (Fg 125 80 20)
    BY = (Bk 255 214 10); BA = (Bk 255 159 28); BK = (Bk 14 14 16); BS = (Bk 52 46 24); BH = (Bk 44 44 54); BR = (Bk 120 30 30)
    Bold = "$Esc[1m"
}
$Gl = @{
    H = [string][char]0x2500; V = [string][char]0x2502; TL = [string][char]0x256D; TR = [string][char]0x256E; BL = [string][char]0x2570; BR = [string][char]0x256F
    Full = [string][char]0x2588; Shade = [string][char]0x2591; Mid = [string][char]0x2592; On = [string][char]0x25A0; Off = [string][char]0x25A1
    Arrow = [string][char]0x25B8; Dot = [string][char]0x25CF; Up = [string][char]0x2191; Dn = [string][char]0x2193; LR = [string][char]0x2194
}
$Art = @(
    '###7   ###7 ######7 ######7      ######7##7     #######7 #####7 ###7   ##7#######7######7'
    '####7 ####|##F===##7##F==##7    ##F====J##|     ##F====J##F==##7####7  ##|##F====J##F==##7'
    '##F####F##|##|   ##|##|  ##|    ##|     ##|     #####7  #######|##F##7 ##|#####7  ######FJ'
    '##|L##FJ##|##|   ##|##|  ##|    ##|     ##|     ##F==J  ##F==##|##|L##7##|##F==J  ##F==##7'
    '##| L=J ##|L######FJ######FJ    L######7#######7#######7##|  ##|##| L####|#######7##|  ##|'
    'L=J     L=J L=====J L=====J      L=====JL======JL======JL=J  L=JL=J  L===JL======JL=J  L=J'
)
$ArtMap = @{ [char]'#' = [char]0x2588; [char]'7' = [char]0x2557; [char]'F' = [char]0x2554; [char]'=' = [char]0x2550; [char]'|' = [char]0x2551; [char]'J' = [char]0x255D; [char]'L' = [char]0x255A }

$Menu = @(
    [pscustomobject]@{ Key = 'clean'; Label = 'Clean my game'; Help = 'Move mods out so the game runs like a fresh install.' }
    [pscustomobject]@{ Key = 'mods'; Label = 'Mods'; Help = 'Turn single mods on or off. See which are older than the last update.' }
    [pscustomobject]@{ Key = 'conflicts'; Label = 'Conflicts'; Help = 'Find mods that replace the same game files.' }
    [pscustomobject]@{ Key = 'diag'; Label = 'Diagnose a crash'; Help = 'Check logs and crash reports for known causes. Copy everything for an AI.' }
    [pscustomobject]@{ Key = 'ue4ss'; Label = 'UE4SS'; Help = 'See or install the Lua mod loader.' }
    [pscustomobject]@{ Key = 'restore'; Label = 'Undo a cleanup'; Help = 'Put an earlier cleanup back into the game.' }
    [pscustomobject]@{ Key = 'game'; Label = 'Game folder'; Help = 'Pick a different Ready or Not install.' }
    [pscustomobject]@{ Key = 'out'; Label = 'Output folder'; Help = 'Cleanups, mod lists, reports and AI prompts.' }
    [pscustomobject]@{ Key = 'quit'; Label = 'Quit'; Help = 'Close the cleaner.' }
)

$Script:UI = $false
$Script:Log = New-Object System.Collections.Generic.List[object]
$Script:MenuSel = 0
$Script:Focus = 'menu'
$Script:PanelSel = 0
$Script:HoverMenu = -1
$Script:HoverPanel = -1
$Script:Scroll = 0
$Script:View = 'clean'
$Script:Busy = $false
$Script:Progress = $null
$Script:Prev = $null
$Script:Hits = @()
$Script:PanelItems = @()
$Script:Quit = $false
$Script:Edit = $false
$Script:EditText = ''
$Script:Toast = $null
$Script:RestorePick = -1
$Script:Spin = 0
$Script:LastBtn = 0
$Script:Console = $false
$Script:W = 110
$Script:H = 40
$Script:Sw = [Diagnostics.Stopwatch]::StartNew()
$Script:LastDraw = -1000
$Script:StatusAt = -10000
$Script:Status = @{ Running = $false; Steam = $false }

function Say($Text, $Color = 'Gray') {
    if ($Script:UI) { $Script:Log.Add(@([string]$Text, [string]$Color)); Render-Soon; return }
    Write-Host ('  ' + $Text) -ForegroundColor $Color
}
function Step($Text) {
    if ($Script:UI) { $Script:Log.Add(@('', 'Gray')); $Script:Log.Add(@(($Gl.Arrow + ' ' + $Text), 'Step')); Render-Soon; return }
    Write-Host ''
    Write-Host ('  >> ' + $Text) -ForegroundColor Yellow
}
function Toast($Text, $Color = 'Green') { $Script:Toast = @($Text, $Color, $Script:Sw.ElapsedMilliseconds) }

function LogColor($Name) {
    switch ($Name) {
        'DarkGray' { return $Pal.D }
        'Red' { return $Pal.R }
        'Green' { return $Pal.G }
        'Yellow' { return $Pal.Y }
        'White' { return $Pal.W }
        'Step' { return ($Pal.A + $Pal.Bold) }
        default { return $Pal.T }
    }
}

function Txt($Parts, [int]$Width) {
    $sb = New-Object System.Text.StringBuilder
    $used = 0
    for ($i = 0; $i + 1 -lt $Parts.Count; $i += 2) {
        if ($used -ge $Width) { break }
        $t = [string]$Parts[$i]
        if ($used + $t.Length -gt $Width) { $t = $t.Substring(0, $Width - $used) }
        [void]$sb.Append([string]$Parts[$i + 1]).Append($t).Append($RST)
        $used += $t.Length
    }
    if ($used -lt $Width) { [void]$sb.Append(' ' * ($Width - $used)) }
    return $sb.ToString()
}

function Fit($Text, [int]$Width) {
    $t = [string]$Text
    if ($t.Length -le $Width) { return $t.PadRight($Width) }
    if ($Width -le 1) { return $t.Substring(0, [Math]::Max(0, $Width)) }
    return $t.Substring(0, $Width - 1) + [char]0x2026
}

function Wrap($Text, [int]$Width) {
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($para in ([string]$Text -split "`n")) {
        $line = ''
        foreach ($word in ($para -split ' ')) {
            if ($line.Length -eq 0) { $line = $word }
            elseif ($line.Length + 1 + $word.Length -le $Width) { $line += ' ' + $word }
            else { $out.Add($line); $line = $word }
            while ($line.Length -gt $Width) { $out.Add($line.Substring(0, $Width)); $line = $line.Substring($Width) }
        }
        $out.Add($line)
    }
    return , $out
}

function PNew {
    $Script:PLines = New-Object System.Collections.Generic.List[object]
    $Script:PItems = New-Object System.Collections.Generic.List[object]
    $Script:PCur = New-Object System.Collections.Generic.List[object]
    $Script:PCurW = 0
}
function PT($Text, $Color) { $Script:PCur.Add([string]$Text); $Script:PCur.Add([string]$Color); $Script:PCurW += ([string]$Text).Length }
function PL { $Script:PLines.Add($Script:PCur.ToArray()); $Script:PCur = New-Object System.Collections.Generic.List[object]; $Script:PCurW = 0 }
function PBlank { PL }
function PHead($Text) { PT ($Text.ToUpper()) ($Pal.A + $Pal.Bold); PL }
function PWrap($Text, $Color, [int]$Indent = 0) {
    foreach ($l in (Wrap $Text ($Script:CW - $Indent))) { PT ((' ' * $Indent) + $l) $Color; PL }
}
function PItem($Label, [scriptblock]$Action, $Help = '', $Kind = 'row', $Parts = $null, $Arg = $null) {
    $idx = $Script:PItems.Count
    $focus = ($Script:Focus -eq 'panel' -and $Script:PanelSel -eq $idx -and -not $Script:Busy)
    $hover = ($Script:HoverPanel -eq $idx)
    $text = [string]$Label
    if ($Kind -eq 'button') {
        $text = ' ' + $text + ' '
        if ($focus) { PT $text ($Pal.BY + $Pal.K + $Pal.Bold) }
        elseif ($hover) { PT $text ($Pal.BA + $Pal.K + $Pal.Bold) }
        else { PT $text ($Pal.BS + $Pal.Y + $Pal.Bold) }
    } else {
        if ($focus) { PT $text ($Pal.BY + $Pal.K) }
        elseif ($hover) { PT $text ($Pal.BH + $Pal.W) }
        elseif ($Parts) { for ($i = 0; $i + 1 -lt $Parts.Count; $i += 2) { PT $Parts[$i] $Parts[$i + 1] } }
        else { PT $text $Pal.T }
    }
    $Script:PItems.Add([pscustomobject]@{ Line = $Script:PLines.Count; Col = $Script:PCurW - $text.Length; Len = $text.Length; Action = $Action; Help = $Help; Arg = $Arg })
}

function Check-Row($On, $Name, $Right, [int]$Width) {
    $box = if ($On) { $Gl.On } else { $Gl.Off }
    $nw = [Math]::Max(8, $Width - 2 - $Right.Length - 1)
    return ($box + ' ' + (Fit $Name $nw) + ' ' + $Right)
}

function View-Clean {
    if (-not $Script:Game) { View-NoGame; return 'Clean my game' }
    $items = Get-CachedItems
    PWrap 'Moves mods out so the game runs like a fresh install. Nothing is deleted: everything goes to a dated folder on your Desktop and Undo a cleanup puts it back.' $Pal.D
    PBlank
    PHead 'What to move'
    foreach ($cat in $AllCats) {
        $o = $Options | Where-Object { $_.Key -eq $cat }
        $set = @($items | Where-Object { $_.Cat -eq $cat })
        $size = ($set | Measure-Object -Property Size -Sum).Sum
        if (-not $size) { $size = 0 }
        $right = ('{0,3} item(s) {1,9}' -f $set.Count, (Fmt-Size $size))
        $label = Check-Row $o.On $o.Title $right $Script:CW
        $boxC = if ($o.On) { $Pal.G } else { $Pal.DD }
        $nameC = if (-not $o.On) { $Pal.D } elseif ($set.Count) { $Pal.W } else { $Pal.T }
        $cntC = if ($set.Count) { $Pal.Y } else { $Pal.DD }
        $parts = @($label.Substring(0, 2), $boxC, $label.Substring(2, $label.Length - 2 - $right.Length), $nameC, $right, $cntC)
        PItem $label { param($x) Toggle-Opt $x } $o.Help 'row' $parts $cat
        PL
    }
    PBlank
    PHead 'Also'
    foreach ($k2 in @('list', 'report', 'launch', 'steam', 'ue4ss')) {
        $o = $Options | Where-Object { $_.Key -eq $k2 }
        $label = Check-Row $o.On $o.Title '' $Script:CW
        $boxC = if ($o.On) { $Pal.G } else { $Pal.DD }
        $parts = @($label.Substring(0, 2), $boxC, $label.Substring(2), $(if ($o.On) { $Pal.T } else { $Pal.D }))
        PItem $label { param($x) Toggle-Opt $x } $o.Help 'row' $parts $k2
        PL
    }
    foreach ($c in @(Get-LaunchConfigs)) { PBlank; PT ('Steam launch options: ' + $c.Value) $Pal.C; PL }
    if (Get-ChildItem -LiteralPath $Script:Game -Filter 'vortex.deployment*.json' -Force -ErrorAction SilentlyContinue) {
        PBlank
        PWrap 'Vortex manages this game. Open Vortex, click Purge on the Mods page and close it first, or Vortex puts the mods straight back.' $Pal.R
    }
    PBlank
    PItem 'START CLEANING' { Run-Op 'Cleaning' { Invoke-Clean } } 'Move everything ticked above.' 'button'
    PT '   ' ''
    PItem 'Rescan' { Invalidate; Toast 'Rescanned.' } 'Look at the game folder again.' 'button'
    PL
    return 'Clean my game'
}

function Toggle-Opt($Key) {
    $o = $Options | Where-Object { $_.Key -eq $Key }
    $o.On = -not $o.On
    Save-Settings
}

function View-Mods {
    if (-not $Script:Game) { View-NoGame; return 'Mods' }
    $mods = Get-CachedMods
    $b = Get-BuildDate
    PWrap ('Click a mod to turn it on or off. Pak mods that are off wait in ' + (Mask $DisabledRoot) + ' until you turn them back on.') $Pal.D
    if ($b) { PT ('Last game update: ' + $b.ToString('yyyy-MM-dd') + '.  ') $Pal.D; PT ('! = made before it') $Pal.O; PL }
    if (Get-ChildItem -LiteralPath $Script:Game -Filter 'vortex.deployment*.json' -Force -ErrorAction SilentlyContinue) {
        PWrap 'Vortex manages this game: changes made here show up in Vortex as external changes. For Vortex mods, use Vortex.' $Pal.Y
    }
    foreach ($grp in @(@{ K = 'pak'; T = 'Pak mods' }, @{ K = 'lua'; T = 'UE4SS Lua mods' })) {
        $set = @($mods | Where-Object { $_.Kind -eq $grp.K } | Sort-Object @{ Expression = { -not $_.On } }, Name)
        PBlank
        PHead ($grp.T + '  (' + @($set | Where-Object { $_.On }).Count + ' on, ' + @($set | Where-Object { -not $_.On }).Count + ' off)')
        if ($set.Count -eq 0) { PT 'none' $Pal.DD; PL; continue }
        foreach ($m in $set) {
            $date = if ($m.Date) { $m.Date.ToLocalTime().ToString('yyyy-MM-dd') } else { '' }
            $flag = if ($m.Old) { '!' } elseif ($m.BuiltIn) { '*' } else { ' ' }
            $right = ('{0,9}  {1,10} {2}' -f (Fmt-Size $m.Size), $date, $flag)
            $label = Check-Row $m.On $m.Name $right $Script:CW
            $boxC = if ($m.On) { $Pal.G } else { $Pal.DD }
            $nameC = if ($m.On) { $Pal.T } else { $Pal.D }
            $flagC = if ($m.Old) { $Pal.O } else { $Pal.DD }
            $parts = @($label.Substring(0, 2), $boxC, $label.Substring(2, $label.Length - 2 - $right.Length), $nameC, $right.Substring(0, $right.Length - 1), $Pal.D, $flag, $flagC)
            $help = if ($m.Old) { 'Made before the last game update. Old pak mods are the most common crash cause.' } elseif ($m.BuiltIn) { 'Comes with UE4SS.' } elseif ($m.Kind -eq 'lua') { 'UE4SS Lua mod.' } else { 'Pak mod in ' + $m.Where + '.' }
            PItem $label { param($mm) $err = Set-ModOn $mm (-not $mm.On); Invalidate; if ($err) { Toast $err 'Red' } elseif ($mm.On) { Toast ('Turned off: ' + $mm.Name) 'Yellow' } else { Toast ('Turned on: ' + $mm.Name) 'Green' } } $help 'row' $parts $m
            PL
        }
    }
    PBlank
    PItem 'Rescan' { Invalidate; Toast 'Rescanned.' } 'Look at the game folder again.' 'button'
    PT '   ' ''
    PItem 'Save mod list' { $p = Join-Path $OutRoot ('Mod list ' + (Stamp) + '.txt'); Write-ModList (Get-CachedItems) $p; Toast ('Saved ' + (Split-Path $p -Leaf)) } 'Write a .txt of every mod into the output folder.' 'button'
    PL
    return 'Mods'
}

function View-Conflicts {
    if (-not $Script:Game) { View-NoGame; return 'Conflicts' }
    PWrap 'Lists mods that replace the same game files. Only one of them can win, so the other one partly does nothing, or the mix breaks things.' $Pal.D
    if (-not (Test-Path -LiteralPath (Join-Path $ToolsDir 'repak.exe'))) {
        PBlank
        PWrap 'The first scan downloads repak (free, open source, about 2 MB) from its official GitHub release to read the pak files. It is checked against a known fingerprint before use.' $Pal.DD
    }
    PBlank
    PItem $(if ($null -eq $Script:Conflicts) { 'SCAN FOR CONFLICTS' } else { 'SCAN AGAIN' }) { Run-Op 'Scanning for conflicts' { $Script:Conflicts = Find-Conflicts } 'conflicts' } 'Read every pak mod that is on and compare what they contain.' 'button'
    PL
    if ($null -ne $Script:Conflicts) {
        PBlank
        if ($Script:Conflicts.Count -eq 0) { PT ($Gl.Dot + ' No conflicts. No two mods replace the same file.') $Pal.G; PL }
        foreach ($c in $Script:Conflicts) {
            PT ($Gl.Dot + ' ') $Pal.O
            PT ($c.Mods -join '  vs  ') ($Pal.W + $Pal.Bold)
            PL
            PT ('  ' + $c.Count + ' shared file(s). Probably wins: ') $Pal.D
            PT $c.Winner $Pal.Y
            PL
            foreach ($s in $c.Samples) { PT ('    ' + (Fit $s ($Script:CW - 4)).TrimEnd()) $Pal.DD; PL }
        }
        if ($Script:Conflicts.Count) {
            PBlank
            PWrap 'Probably wins = loads last: a name ending in _P beats one without, then the name that sorts last. If two mods fight, keep the one you want and turn the other off on the Mods page.' $Pal.D
        }
    }
    return 'Conflicts'
}

function View-Diag {
    if (-not $Script:Game) { View-NoGame; return 'Diagnose a crash' }
    PWrap 'Reads the newest crash report, the game log and the UE4SS log, and checks your mods for the usual crash causes.' $Pal.D
    PBlank
    PItem 'RUN CHECKS' { Run-Op 'Checking' { Step 'Reading crash reports, logs and mods'; $Script:Findings = Get-Diagnosis; Say ("$($Script:Findings.Count) finding(s).") 'Green' } 'diag' } 'Look for known crash causes.' 'button'
    PT '  ' ''
    PItem 'COPY FOR AI' { Copy-AI } 'Copy a ready-made question with your logs and mod list. Paste it into ChatGPT, Claude or similar.' 'button'
    PT '  ' ''
    PItem 'Crash report' { Run-Op 'Making a crash report' { Step 'Making a crash report'; $p = Join-Path $OutRoot ('Crash report ' + (Stamp) + '.zip'); New-Report (Get-CachedItems) $p; Say ('Saved ' + $p) 'Green' } } 'Zip the log and newest crash to send to someone.' 'button'
    PL
    if ($Script:Findings) {
        foreach ($x in $Script:Findings) {
            PBlank
            $c = switch ($x.Sev) { 'high' { $Pal.R } 'warn' { $Pal.O } 'ok' { $Pal.G } default { $Pal.C } }
            PT ($Gl.Dot + ' ') $c
            PT $x.Title ($Pal.W + $Pal.Bold)
            PL
            PWrap $x.Detail $Pal.T 2
        }
    }
    PBlank
    PWrap 'Copy for AI replaces your Windows user name in paths before copying. Read it before you paste it anywhere.' $Pal.DD
    return 'Diagnose a crash'
}

function Copy-AI {
    try {
        $t = Build-AIPrompt
        New-Item -ItemType Directory -Force -Path $OutRoot | Out-Null
        $p = Join-Path $OutRoot ('AI prompt ' + (Stamp) + '.txt')
        Set-Content -LiteralPath $p -Value $t -Encoding UTF8
        if (-not $Test) { Set-Clipboard -Value $t }
        Toast ('Copied. Paste it into your AI chat. Also saved as ' + (Split-Path $p -Leaf)) 'Green'
    } catch { Toast ('Could not build it: ' + $_.Exception.Message) 'Red' }
}

function View-UE4SS {
    if (-not $Script:Game) { View-NoGame; return 'UE4SS' }
    $u = Get-UE4SSInfo
    PWrap 'UE4SS loads Lua mods and Blueprint mods (LogicMods). Ready or Not needs it set for Unreal 5.3.' $Pal.D
    PBlank
    if ($u) {
        PT 'Installed:  ' $Pal.D; PT $u.Version $Pal.G; PL
        PT 'Loader:     ' $Pal.D; if ($u.Loader) { PT 'dwmapi.dll present' $Pal.G } else { PT 'dwmapi.dll missing, UE4SS will not start' $Pal.R }; PL
    } else {
        PT 'Not installed.' $Pal.Y; PL
    }
    PBlank
    PItem 'INSTALL UE4SS 4.0.0' { Run-Op 'Installing UE4SS' { Install-UE4SS | Out-Null } } 'Downloads the official RE-UE4SS 4.0.0 release, checks it, sets it up for 5.3. An old UE4SS is moved out first.' 'button'
    PL
    PBlank
    PWrap 'Put UE4SS_v4.0.0.zip next to this file to install without internet.' $Pal.DD
    return 'UE4SS'
}

function View-Restore {
    $list = @(Get-Cleanups)
    PWrap 'Pick a cleanup, then put it back. Files the game already has a newer copy of are skipped.' $Pal.D
    PBlank
    if ($list.Count -eq 0) { PT 'No cleanups yet.' $Pal.Y; PL; return 'Undo a cleanup' }
    for ($i = 0; $i -lt $list.Count; $i++) {
        $d = $list[$i]
        $n = @(ConvertFrom-Json (Get-Content -LiteralPath (Join-Path $d.FullName 'manifest.json') -Raw)).Count
        $sel = ($Script:RestorePick -eq $i)
        $label = Check-Row $sel ($d.Name.Substring(8)) ("$n item(s)") $Script:CW
        PItem $label { param($x) $Script:RestorePick = $x } $d.FullName 'row' @($label, $(if ($sel) { $Pal.Y } else { $Pal.T })) $i
        PL
    }
    if ($Script:RestorePick -ge 0 -and $Script:RestorePick -lt $list.Count) {
        PBlank
        $pick = $list[$Script:RestorePick].FullName
        PItem 'PUT IT BACK' { param($x) $Script:RestoreDir = $x; Run-Op 'Putting a cleanup back' { Invoke-Restore $Script:RestoreDir } } 'Move everything from this cleanup back into the game.' 'button' $null $pick
        PL
    }
    return 'Undo a cleanup'
}

function View-Game {
    PWrap 'The Ready or Not folder this works on. It is found on its own in any Steam library.' $Pal.D
    PBlank
    if ($Script:Game) { PT $Script:Game $Pal.G } else { PT 'Not found yet.' $Pal.R }
    PL
    PBlank
    if ($Script:Edit) {
        PT 'Paste or type the folder, then Enter:' $Pal.Y; PL
        $field = Fit ($Script:EditText + [char]0x2588) $Script:CW
        if ($Script:EditText.Length + 1 -gt $Script:CW) { $field = ($Script:EditText + [char]0x2588).Substring($Script:EditText.Length + 1 - $Script:CW) }
        PT $field ($Pal.BH + $Pal.W); PL
        PT 'Enter = use it   Esc = cancel   Ctrl+V or right-click = paste' $Pal.DD; PL
        return 'Game folder'
    }
    PItem 'Find it again' { $Script:SavedGame = $null; $g = Find-Game; if ($g) { $Script:Game = $g; Save-Settings; Invalidate; Toast 'Found it.' } else { Toast 'Not found. Use Browse or Type it.' 'Red' } } 'Search the Steam libraries.' 'button'
    PT '  ' ''
    PItem 'Browse...' { Browse-Game } 'Pick the folder in a Windows folder picker.' 'button'
    PT '  ' ''
    PItem 'Type or paste' { $Script:Edit = $true; $Script:EditText = '' } 'Enter the folder path by hand.' 'button'
    PL
    PBlank
    PWrap 'In Steam: right-click Ready or Not > Manage > Browse local files shows the folder.' $Pal.DD
    return 'Game folder'
}

function Set-GamePath($Path) {
    $p = ([string]$Path).Trim().Trim('"')
    if (Test-Game $p) { $Script:Game = $p; Save-Settings; Invalidate; $Script:Conflicts = $null; $Script:Findings = $null; Toast 'Game folder set.'; return $true }
    Toast 'That folder has no ReadyOrNot\Binaries\Win64 in it.' 'Red'
    return $false
}

function Browse-Game {
    try {
        Add-Type -AssemblyName System.Windows.Forms
        $d = New-Object System.Windows.Forms.FolderBrowserDialog
        $d.Description = 'Pick the Ready Or Not folder'
        $owner = New-Object System.Windows.Forms.Form -Property @{ TopMost = $true }
        if ($d.ShowDialog($owner) -eq 'OK') { [void](Set-GamePath $d.SelectedPath) }
        $owner.Dispose()
    } catch { Toast 'The folder picker did not open. Use Type or paste.' 'Red' }
    $Script:Prev = $null
}

function View-Out {
    PWrap 'Cleanups, mod lists, crash reports and AI prompts are saved here:' $Pal.D
    PBlank
    PT $OutRoot $Pal.G; PL
    PBlank
    PItem 'OPEN FOLDER' { New-Item -ItemType Directory -Force -Path $OutRoot | Out-Null; if (-not $Test) { Start-Process explorer.exe $OutRoot } } 'Open it in Explorer.' 'button'
    PL
    if (Test-Path -LiteralPath $OutRoot) {
        PBlank
        PHead 'Latest'
        foreach ($f in (Get-ChildItem -LiteralPath $OutRoot -Force | Sort-Object LastWriteTime -Descending | Select-Object -First 12)) {
            PT ($f.LastWriteTime.ToString('yyyy-MM-dd HH:mm') + '  ') $Pal.D; PT $f.Name $Pal.T; PL
        }
    }
    return 'Output folder'
}

function View-Quit {
    PWrap 'Close the cleaner. Your options are saved.' $Pal.D
    PBlank
    PItem 'QUIT' { $Script:Quit = $true } 'Close the cleaner.' 'button'
    PL
    return 'Quit'
}

function View-NoGame {
    PT 'Ready or Not was not found.' $Pal.R; PL
    PBlank
    PItem 'Set the game folder' { $Script:MenuSel = 6; $Script:View = 'game'; $Script:PanelSel = 0 } 'Go to Game folder.' 'button'
    PL
}

function View-Log {
    if ($Script:Progress) {
        $done = $Script:Progress[0]; $total = [Math]::Max(1, $Script:Progress[1])
        $bw = [Math]::Max(10, $Script:CW - 14)
        $fill = [int][Math]::Round($bw * [Math]::Min(1, $done / $total))
        PT ($Gl.Full * $fill) $Pal.Y; PT ($Gl.Shade * ($bw - $fill)) $Pal.DD; PT ('  ' + $done + '/' + $Script:Progress[1]) $Pal.D; PL
    }
    foreach ($l in $Script:Log) { PT (Fit $l[0] $Script:CW).TrimEnd() (LogColor $l[1]); PL }
    if (-not $Script:Busy) {
        PBlank
        PItem 'BACK' { $Script:View = $Menu[$Script:MenuSel].Key; $Script:PanelSel = 0; $Script:Scroll = 0 } 'Back to the menu page.' 'button'
        PT '  ' ''
        PItem 'Open output folder' { New-Item -ItemType Directory -Force -Path $OutRoot | Out-Null; if (-not $Test) { Start-Process explorer.exe $OutRoot } } 'Open it in Explorer.' 'button'
        PL
    }
    if ($Script:Busy) { return ($Script:LogTitle + ' ...') }
    return $Script:LogTitle
}

function Build-View {
    PNew
    $title = switch ($Script:View) {
        'log' { View-Log }
        'clean' { View-Clean }
        'mods' { View-Mods }
        'conflicts' { View-Conflicts }
        'diag' { View-Diag }
        'ue4ss' { View-UE4SS }
        'restore' { View-Restore }
        'game' { View-Game }
        'out' { View-Out }
        'quit' { View-Quit }
    }
    if ($Script:PCur.Count) { PL }
    $Script:PanelItems = $Script:PItems.ToArray()
    return [string]$title
}

function Run-Op($Title, [scriptblock]$Body, $ReturnTo = '') {
    $Script:View = 'log'
    $Script:LogTitle = $Title
    $Script:Log.Clear()
    $Script:Busy = $true
    $Script:Progress = $null
    $Script:Scroll = 0
    $Script:Focus = 'panel'
    $Script:PanelSel = 0
    Render
    $ok = $true
    try { & $Body } catch { $ok = $false; Say ('Error: ' + $_.Exception.Message) 'Red' }
    $Script:Busy = $false
    $Script:Progress = $null
    Invalidate
    if ($ok -and $ReturnTo) { $Script:View = $ReturnTo; $Script:Scroll = 0 }
    $Script:PanelSel = 0
    if ($Script:Console) { [RonCon]::Flush() }
    Render
}

function Refresh-Status {
    if ($Script:Sw.ElapsedMilliseconds - $Script:StatusAt -lt 2000) { return }
    $Script:StatusAt = $Script:Sw.ElapsedMilliseconds
    $Script:Status.Running = Test-Running
    $Script:Status.Steam = Test-SteamOpen
}

function Get-BannerRows([int]$W) {
    if ($Script:BannerW -eq $W -and $Script:BannerRows) { return $Script:BannerRows }
    $rows = @()
    $aw = ($Art | Measure-Object -Property Length -Maximum).Maximum
    $pad = [Math]::Max(0, [int](($W - $aw) / 2))
    for ($r = 0; $r -lt $Art.Count; $r++) {
        $sb = New-Object System.Text.StringBuilder
        [void]$sb.Append(' ' * $pad)
        $line = $Art[$r].PadRight($aw)
        for ($x = 0; $x -lt $aw; $x++) {
            $ch = $line[$x]
            if ($ch -eq ' ') { [void]$sb.Append(' '); continue }
            $t = ($r / 5.0) * 0.55 + ($x / [double]$aw) * 0.45
            if ($ch -eq '#') {
                $cr = 255
                $cg = [int](232 - 150 * $t)
                $cb = [int](70 - 40 * $t)
                [void]$sb.Append((Fg $cr $cg $cb)).Append($ArtMap[$ch])
            } else {
                [void]$sb.Append((Fg ([int](150 - 40 * $t)) ([int](95 - 45 * $t)) 25)).Append($ArtMap[$ch])
            }
        }
        [void]$sb.Append($RST)
        $vis = $pad + $aw
        if ($vis -lt $W) { [void]$sb.Append(' ' * ($W - $vis)) }
        $rows += $sb.ToString()
    }
    $Script:BannerW = $W
    $Script:BannerRows = $rows
    return $rows
}

function Hazard([int]$W, [int]$Shift) {
    $sb = New-Object System.Text.StringBuilder
    for ($x = 0; $x -lt $W; $x++) {
        if (((($x + $Shift) / 4) -band 1) -eq 0) { [void]$sb.Append($Pal.BY + $Pal.K + '/') } else { [void]$sb.Append($Pal.BK + $Pal.DD + '/') }
    }
    [void]$sb.Append($RST)
    return $sb.ToString()
}

function Box-Top($W, $Title, $Focused) {
    $bc = if ($Focused) { $Pal.Y } else { $Pal.DD }
    $t = ' ' + $Title + ' '
    if ($t.Length -gt $W - 4) { $t = $t.Substring(0, $W - 4) }
    $ts = if ($Focused) { $Pal.BY + $Pal.K + $Pal.Bold } else { $Pal.A + $Pal.Bold }
    return ($bc + $Gl.TL + $Gl.H + $RST + $ts + $t + $RST + $bc + ($Gl.H * ($W - 3 - $t.Length)) + $Gl.TR + $RST)
}
function Box-Bottom($W, $Focused, $Note = '') {
    $bc = if ($Focused) { $Pal.Y } else { $Pal.DD }
    if ($Note -and $Note.Length -lt $W - 6) {
        return ($bc + $Gl.BL + ($Gl.H * ($W - 4 - $Note.Length)) + $RST + $Pal.D + $Note + $RST + $bc + $Gl.H + $Gl.BR + $RST)
    }
    return ($bc + $Gl.BL + ($Gl.H * ($W - 2)) + $Gl.BR + $RST)
}

function Build-Frame {
    $W = $Script:W
    $H = $Script:H
    $rows = New-Object 'string[]' $H
    $hits = New-Object System.Collections.Generic.List[object]
    for ($i = 0; $i -lt $H; $i++) { $rows[$i] = ' ' * $W }
    if ($W -lt 84 -or $H -lt 22) {
        $msg = "Make this window bigger: at least 84 x 22 (now $W x $H)."
        $rows[[int]($H / 2)] = Txt @($msg, $Pal.Y) $W
        return @{ Rows = $rows; Hits = $hits }
    }
    Refresh-Status
    $big = ($H -ge 38 -and $W -ge 96)
    $y = 0
    $verTxt = 'v' + $Version + ' '
    if ($big) {
        $rows[1] = Txt @('  R E A D Y   O R   N O T  ', ($Pal.A + $Pal.Bold), (' ' * [Math]::Max(0, $W - 29 - $verTxt.Length)), '', $verTxt, $Pal.DD) $W
        $br = Get-BannerRows $W
        for ($r = 0; $r -lt $br.Count; $r++) { $rows[2 + $r] = $br[$r] }
        $rows[9] = Hazard $W 0
        $y = 10
    } else {
        $rows[0] = Txt @(' RoN ', ($Pal.BY + $Pal.K + $Pal.Bold), ' MOD CLEANER ', ($Pal.BK + $Pal.Y + $Pal.Bold), (' ' * [Math]::Max(0, $W - 18 - $verTxt.Length)), '', $verTxt, $Pal.DD) $W
        $rows[1] = Hazard $W 0
        $y = 2
    }
    $gp = if ($Script:Game) { $Script:Game } else { 'not found' }
    $mods = $null
    if ($Script:Game -and $Script:Cache.ContainsKey('mods')) { $mods = $Script:Cache['mods'] }
    $right = @()
    $rw = 0
    $add = { param($t, $c) $script:rightParts += @($t, $c) }
    $rp = New-Object System.Collections.Generic.List[object]
    if ($Script:Status.Running) { $rp.Add($Gl.Dot + ' GAME RUNNING'); $rp.Add($Pal.R) } else { $rp.Add($Gl.Dot + ' game closed'); $rp.Add($Pal.G) }
    $rp.Add('   '); $rp.Add('')
    if ($Script:Status.Steam) { $rp.Add($Gl.Dot + ' steam open'); $rp.Add($Pal.C) } else { $rp.Add($Gl.Dot + ' steam closed'); $rp.Add($Pal.D) }
    if ($mods) {
        $on = @($mods | Where-Object { $_.On }).Count
        $old = @($mods | Where-Object { $_.On -and $_.Old }).Count
        $rp.Add('   '); $rp.Add('')
        $rp.Add("$on mods on"); $rp.Add($Pal.Y)
        if ($old) { $rp.Add("  $old outdated"); $rp.Add($Pal.O) }
    }
    $rp.Add(' '); $rp.Add('')
    for ($i = 0; $i -lt $rp.Count; $i += 2) { $rw += ([string]$rp[$i]).Length }
    $gw = [Math]::Max(10, $W - $rw - 9)
    $left = @(' GAME ', ($Pal.BA + $Pal.K + $Pal.Bold), ' ', '', (Fit $gp $gw), $(if ($Script:Game) { $Pal.T } else { $Pal.R }), ' ', '')
    $rows[$y] = Txt ($left + $rp.ToArray()) $W
    $y += 2
    $MW = 26
    $PW = $W - $MW - 3
    $top = $y
    $bot = $H - 2
    $ih = $bot - $top - 1
    $menuFocus = ($Script:Focus -eq 'menu' -and -not $Script:Edit)
    $panelFocus = -not $menuFocus
    $Script:CW = $PW - 4
    $title = Build-View
    $lines = $Script:PLines
    $items = $Script:PanelItems
    if ($Script:View -eq 'log' -and $Script:Busy) { $Script:Scroll = [Math]::Max(0, $lines.Count - $ih) }
    if ($Script:Focus -eq 'panel' -and $items.Count -and $Script:PanelSel -lt $items.Count) {
        $ln = $items[$Script:PanelSel].Line
        if ($ln -lt $Script:Scroll) { $Script:Scroll = $ln }
        if ($ln -ge $Script:Scroll + $ih) { $Script:Scroll = $ln - $ih + 1 }
    }
    $maxScroll = [Math]::Max(0, $lines.Count - $ih)
    if ($Script:Scroll -gt $maxScroll) { $Script:Scroll = $maxScroll }
    if ($Script:Scroll -lt 0) { $Script:Scroll = 0 }
    $thumbA = -1; $thumbB = -1
    if ($lines.Count -gt $ih) {
        $th = [Math]::Max(1, [int]($ih * $ih / $lines.Count))
        $thumbA = [int](($ih - $th) * $Script:Scroll / [Math]::Max(1, $maxScroll))
        $thumbB = $thumbA + $th - 1
    }
    $mb = if ($menuFocus) { $Pal.Y } else { $Pal.DD }
    $pb = if ($panelFocus) { $Pal.Y } else { $Pal.DD }
    $note = if ($lines.Count -gt $ih) { ' ' + ($Script:Scroll + 1) + '-' + [Math]::Min($lines.Count, $Script:Scroll + $ih) + ' of ' + $lines.Count + ' ' } else { '' }
    for ($r = 0; $r -le $bot - $top; $r++) {
        $yy = $top + $r
        if ($r -eq 0) { $mPart = Box-Top $MW 'MENU' $menuFocus; $pPart = Box-Top $PW $title $panelFocus }
        elseif ($yy -eq $bot) { $mPart = Box-Bottom $MW $menuFocus; $pPart = Box-Bottom $PW $panelFocus $note }
        else {
            $li = $r - 1
            $mi = $li - 1
            if ($mi -ge 0 -and $mi -lt $Menu.Count) {
                $m = $Menu[$mi]
                $num = if ($m.Key -eq 'quit') { 'Q' } else { [string]($mi + 1) }
                $sel = ($Script:MenuSel -eq $mi)
                $txt = '  ' + $num + '  ' + $m.Label
                if ($sel -and $menuFocus) { $inner = Txt @((' ' + $Gl.Arrow + $txt.Substring(2)), ($Pal.BY + $Pal.K + $Pal.Bold)) ($MW - 2) }
                elseif ($sel) { $inner = Txt @((' ' + $Gl.Arrow), $Pal.Y, ($txt.Substring(2)), ($Pal.BS + $Pal.Y + $Pal.Bold)) ($MW - 2) }
                elseif ($Script:HoverMenu -eq $mi) { $inner = Txt @($txt, ($Pal.BH + $Pal.W)) ($MW - 2) }
                else { $inner = Txt @(('  ' + $num), $Pal.DD, ('  ' + $m.Label), $Pal.T) ($MW - 2) }
                $hits.Add(@{ Y = $yy; X1 = 2; X2 = $MW - 1; Kind = 'menu'; Index = $mi })
            } elseif ($mi -eq $Menu.Count + 1 -and $Script:Busy) {
                $sp = @('|', '/', '-', '\')[$Script:Spin % 4]
                $inner = Txt @((' ' + $sp + ' working'), $Pal.Y) ($MW - 2)
            } else { $inner = ' ' * ($MW - 2) }
            $mPart = $mb + $Gl.V + $RST + $inner + $mb + $Gl.V + $RST
            $pl = $Script:Scroll + $li
            if ($pl -lt $lines.Count) { $content = Txt $lines[$pl] $Script:CW } else { $content = ' ' * $Script:CW }
            $sbc = $pb + $Gl.V
            if ($thumbA -ge 0) { if ($li -ge $thumbA -and $li -le $thumbB) { $sbc = $Pal.Y + $Gl.Full } else { $sbc = $Pal.DD + $Gl.Shade } }
            $pPart = $pb + $Gl.V + $RST + ' ' + $content + ' ' + $sbc + $RST
            for ($k = 0; $k -lt $items.Count; $k++) {
                if ($items[$k].Line -eq $pl) {
                    $x1 = $MW + 2 + 2 + $items[$k].Col
                    $hits.Add(@{ Y = $yy; X1 = $x1; X2 = $x1 + $items[$k].Len - 1; Kind = 'item'; Index = $k })
                }
            }
            if ($li -ge 0) { $hits.Add(@{ Y = $yy; X1 = $MW + 1; X2 = $W - 1; Kind = 'panel'; Index = -1 }) }
        }
        $rows[$yy] = ' ' + $mPart + ' ' + $pPart + ' '
    }
    $foot = New-Object System.Collections.Generic.List[object]
    $help = ''
    if ($Script:Toast -and ($Script:Sw.ElapsedMilliseconds - $Script:Toast[2]) -lt 6000) {
        $foot.Add(' ' + $Script:Toast[0] + ' '); $foot.Add(($(if ($Script:Toast[1] -eq 'Red') { $Pal.BR + $Pal.W } elseif ($Script:Toast[1] -eq 'Yellow') { $Pal.BA + $Pal.K } else { (Bk 30 90 55) + $Pal.W })))
    } else {
        if ($panelFocus -and $items.Count -and $Script:PanelSel -lt $items.Count) { $help = $items[$Script:PanelSel].Help }
        elseif ($Script:HoverPanel -ge 0 -and $Script:HoverPanel -lt $items.Count) { $help = $items[$Script:HoverPanel].Help }
        elseif ($menuFocus) { $help = $Menu[$Script:MenuSel].Help }
        if ($Script:Edit) { $keys = @(@('Enter', 'use it'), @('Esc', 'cancel'), @('Ctrl+V', 'paste')) }
        elseif ($menuFocus) { $keys = @(@(($Gl.Up + $Gl.Dn), 'move'), @('Enter', 'open'), @('1-8', 'jump'), @('Q', 'quit')) }
        else { $keys = @(@(($Gl.Up + $Gl.Dn + $Gl.LR), 'move'), @('Enter', 'select'), @('Esc', 'menu'), @('PgUp/Dn', 'scroll')) }
        foreach ($k in $keys) { $foot.Add(' ' + $k[0] + ' '); $foot.Add($Pal.BH + $Pal.W + $Pal.Bold); $foot.Add(' ' + $k[1] + '  '); $foot.Add($Pal.D) }
        $foot.Add(' ' + $Gl.Dot + ' mouse works '); $foot.Add($Pal.DD)
        if ($help) { $foot.Add('  ' + $help); $foot.Add($Pal.A) }
    }
    $rows[$H - 1] = Txt (@(' ', '') + $foot.ToArray()) $W
    return @{ Rows = $rows; Hits = $hits }
}

function Update-Size {
    $w = $Script:W; $h = $Script:H
    if ($Script:Console) {
        try { $w = [Console]::WindowWidth; $h = [Console]::WindowHeight } catch {}
    }
    if ($w -ne $Script:W -or $h -ne $Script:H) {
        $Script:W = $w; $Script:H = $h; $Script:Prev = $null
        if ($Script:Console) { [Console]::Out.Write("$Esc[2J") }
    }
}

function Render {
    Update-Size
    $Script:Spin++
    $f = Build-Frame
    $sb = New-Object System.Text.StringBuilder
    for ($y = 0; $y -lt $f.Rows.Count; $y++) {
        if ($null -eq $Script:Prev -or $y -ge $Script:Prev.Count -or $Script:Prev[$y] -ne $f.Rows[$y]) {
            [void]$sb.Append("$Esc[$($y + 1);1H").Append($f.Rows[$y])
        }
    }
    if ($sb.Length) {
        if ($Script:Console) { [Console]::Out.Write($sb.ToString()); [Console]::Out.Flush() }
        elseif ($env:RON_FRAMES) {
            $plain = ($f.Rows | ForEach-Object { $_ -replace "$Esc\[[0-9;?]*[A-Za-z]", '' }) -join "`n"
            [IO.File]::AppendAllText($env:RON_FRAMES, "=== frame $($Script:Spin)`n" + $plain + "`n", [Text.Encoding]::UTF8)
        }
    }
    $Script:Prev = $f.Rows
    $Script:Hits = $f.Hits
    $Script:LastDraw = $Script:Sw.ElapsedMilliseconds
}

function Render-Soon {
    if ($Script:Sw.ElapsedMilliseconds - $Script:LastDraw -ge 60) { Render }
}

function Read-Event {
    if ($Script:KeyQueue) {
        if ($Script:KeyQueue.Count -eq 0) { return @{ Kind = 'quit' } }
        $t = [string]$Script:KeyQueue.Dequeue()
        $p = $t -split ':'
        switch ($p[0]) {
            'click' { return @{ Kind = 'mouse'; Btn = 'left'; X = [int]$p[1]; Y = [int]$p[2] } }
            'rclick' { return @{ Kind = 'mouse'; Btn = 'right'; X = [int]$p[1]; Y = [int]$p[2] } }
            'move' { return @{ Kind = 'mouse'; Btn = 'move'; X = [int]$p[1]; Y = [int]$p[2] } }
            'wheel' { return @{ Kind = 'mouse'; Btn = 'wheel'; X = [int]$p[1]; Y = [int]$p[2]; Delta = $(if ($p[3] -eq 'up') { 1 } else { -1 }) } }
            'type' { return @{ Kind = 'text'; Text = $t.Substring(5) } }
            'size' { $Script:W = [int]$p[1]; $Script:H = [int]$p[2]; $Script:Prev = $null; return @{ Kind = 'resize' } }
            default { if ($t.Length -eq 1) { return @{ Kind = 'key'; Key = ''; Char = [char]$t; Ctrl = $false } }; return @{ Kind = 'key'; Key = $t; Char = [char]0; Ctrl = $false } }
        }
    }
    while ($true) {
        $r = [RonCon]::Read()
        if ($r.Type -eq 1) {
            if ($r.KeyDown -eq 0) { continue }
            $ctrl = ($r.KState -band 0xC) -ne 0
            $name = switch ($r.VK) {
                0x26 { 'Up' } 0x28 { 'Down' } 0x25 { 'Left' } 0x27 { 'Right' } 0x0D { 'Enter' } 0x20 { 'Space' } 0x1B { 'Escape' }
                0x09 { 'Tab' } 0x21 { 'PgUp' } 0x22 { 'PgDn' } 0x24 { 'Home' } 0x23 { 'End' } 0x08 { 'Backspace' }
                default { '' }
            }
            if ($ctrl -and $r.VK -eq 0x43) { $name = 'CtrlC' }
            if ($ctrl -and $r.VK -eq 0x56) { $name = 'CtrlV' }
            if ($ctrl -and $name -eq '') { continue }
            if (-not $name -and $r.Ch -lt 32) { continue }
            return @{ Kind = 'key'; Key = $name; Char = [char]$r.Ch; Ctrl = $ctrl }
        }
        if ($r.Type -eq 2) {
            $btn = [uint32]$r.MButtons
            $fl = [uint32]$r.MFlags
            $x = [int]$r.MX; $y = [int]$r.MY
            if ($fl -band 4) {
                $hi = ($btn -shr 16) -band 0xFFFF
                return @{ Kind = 'mouse'; Btn = 'wheel'; X = $x; Y = $y; Delta = $(if ($hi -ge 0x8000) { -1 } else { 1 }) }
            }
            if ($fl -band 1) { $Script:LastBtn = $btn; return @{ Kind = 'mouse'; Btn = 'move'; X = $x; Y = $y } }
            $was = $Script:LastBtn
            $Script:LastBtn = $btn
            if (($btn -band 1) -and -not ($was -band 1)) { return @{ Kind = 'mouse'; Btn = 'left'; X = $x; Y = $y } }
            if (($btn -band 2) -and -not ($was -band 2)) { return @{ Kind = 'mouse'; Btn = 'right'; X = $x; Y = $y } }
            continue
        }
        if ($r.Type -eq 4) { return @{ Kind = 'resize' } }
    }
}

function Hit($X, $Y) {
    $best = $null
    foreach ($h in $Script:Hits) {
        if ($h.Y -eq $Y -and $X -ge $h.X1 -and $X -le $h.X2) {
            if ($h.Kind -ne 'panel') { return $h }
            $best = $h
        }
    }
    return $best
}

function Select-Menu($Index) {
    if ($Script:Busy) { return }
    $Script:MenuSel = $Index
    $Script:View = $Menu[$Index].Key
    $Script:PanelSel = 0
    $Script:Scroll = 0
    $Script:Edit = $false
    $Script:HoverPanel = -1
}

function Activate-Item($Index) {
    if ($Script:Busy) { return }
    if ($Index -lt 0 -or $Index -ge $Script:PanelItems.Count) { return }
    $Script:Focus = 'panel'
    $Script:PanelSel = $Index
    $a = $Script:PanelItems[$Index].Action
    if ($a) {
        try { & $a $Script:PanelItems[$Index].Arg } catch { Toast ('Error: ' + $_.Exception.Message) 'Red' }
    }
    if ($Script:PanelSel -ge $Script:PanelItems.Count) { $Script:PanelSel = 0 }
}

function Move-Panel($Dir) {
    $items = $Script:PanelItems
    if ($items.Count -eq 0) { $Script:Scroll += 3 * $Dir; return }
    $cur = [Math]::Min($Script:PanelSel, $items.Count - 1)
    if ($Dir -gt 0) {
        for ($i = $cur + 1; $i -lt $items.Count; $i++) { if ($items[$i].Line -ne $items[$cur].Line) { $Script:PanelSel = $i; return } }
        $Script:Scroll += 3
    } else {
        for ($i = $cur - 1; $i -ge 0; $i--) {
            if ($items[$i].Line -ne $items[$cur].Line) {
                $ln = $items[$i].Line
                $j = $i
                while ($j - 1 -ge 0 -and $items[$j - 1].Line -eq $ln) { $j-- }
                $Script:PanelSel = $j
                return
            }
        }
        $Script:Scroll = 0
    }
}

function Handle($Ev) {
    if ($Ev.Kind -eq 'resize' -or $Ev.Kind -eq 'quit') { return }
    if ($Script:Edit) {
        if ($Ev.Kind -eq 'text') { $Script:EditText += $Ev.Text; return }
        if ($Ev.Kind -eq 'mouse') {
            if ($Ev.Btn -eq 'right') { try { $Script:EditText += ((Get-Clipboard -Raw) -replace "[`r`n]", '') } catch {} }
            return
        }
        switch ($Ev.Key) {
            'Escape' { $Script:Edit = $false; return }
            'Enter' { if (Set-GamePath $Script:EditText) { $Script:Edit = $false }; return }
            'Backspace' { if ($Script:EditText.Length) { $Script:EditText = $Script:EditText.Substring(0, $Script:EditText.Length - 1) }; return }
            'CtrlV' { try { $Script:EditText += ((Get-Clipboard -Raw) -replace "[`r`n]", '') } catch {}; return }
            'CtrlC' { $Script:Edit = $false; return }
        }
        if ([int]$Ev.Char -ge 32) { $Script:EditText += [string]$Ev.Char }
        return
    }
    if ($Ev.Kind -eq 'mouse') {
        $h = Hit $Ev.X $Ev.Y
        switch ($Ev.Btn) {
            'move' {
                $Script:HoverMenu = -1; $Script:HoverPanel = -1
                if ($h -and $h.Kind -eq 'menu') { $Script:HoverMenu = $h.Index }
                if ($h -and $h.Kind -eq 'item') { $Script:HoverPanel = $h.Index }
            }
            'left' {
                if (-not $h) { return }
                if ($h.Kind -eq 'menu') {
                    if ($Menu[$h.Index].Key -eq 'quit') { $Script:Quit = $true; return }
                    Select-Menu $h.Index
                    $Script:Focus = 'menu'
                } elseif ($h.Kind -eq 'item') { Activate-Item $h.Index }
                elseif ($h.Kind -eq 'panel' -and $Script:PanelItems.Count) { $Script:Focus = 'panel' }
            }
            'wheel' {
                if ($h -and $h.Kind -eq 'menu') {
                    $n = $Script:MenuSel - $Ev.Delta
                    if ($n -ge 0 -and $n -lt $Menu.Count) { Select-Menu $n }
                } else { $Script:Scroll -= 3 * $Ev.Delta; $Script:Focus = 'panelscroll'; $Script:Focus = 'panel'; if ($Script:PanelItems.Count) { Fix-SelToView } }
            }
        }
        return
    }
    if ($Ev.Kind -ne 'key') { return }
    $k = $Ev.Key
    if ($k -eq 'CtrlC') { $Script:Quit = $true; return }
    if ($Script:Busy) { return }
    if ($Script:Focus -eq 'menu') {
        switch ($k) {
            'Up' { Select-Menu (($Script:MenuSel - 1 + $Menu.Count) % $Menu.Count); return }
            'Down' { Select-Menu (($Script:MenuSel + 1) % $Menu.Count); return }
            'Home' { Select-Menu 0; return }
            'End' { Select-Menu ($Menu.Count - 1); return }
            { $_ -in @('Enter', 'Right', 'Space', 'Tab') } {
                if ($Menu[$Script:MenuSel].Key -eq 'quit') { $Script:Quit = $true; return }
                if ($Script:PanelItems.Count) { $Script:Focus = 'panel'; $Script:PanelSel = 0 }
                return
            }
            'Escape' { return }
            'PgDn' { $Script:Scroll += 5; return }
            'PgUp' { $Script:Scroll -= 5; return }
        }
        $c = [string]$Ev.Char
        if ($c -match '^[1-9]$' -and [int]$c -le $Menu.Count) { Select-Menu ([int]$c - 1); return }
        if ($c -match '^[qQ]$') { $Script:Quit = $true; return }
        return
    }
    switch ($k) {
        'Up' { Move-Panel -1; return }
        'Down' { Move-Panel 1; return }
        'Tab' { if ($Script:PanelItems.Count) { $Script:PanelSel = ($Script:PanelSel + 1) % $Script:PanelItems.Count }; return }
        'Right' {
            $i = $Script:PanelSel
            if ($i + 1 -lt $Script:PanelItems.Count -and $Script:PanelItems[$i + 1].Line -eq $Script:PanelItems[$i].Line) { $Script:PanelSel++ }
            return
        }
        'Left' {
            $i = $Script:PanelSel
            if ($i -gt 0 -and $i -lt $Script:PanelItems.Count -and $Script:PanelItems[$i - 1].Line -eq $Script:PanelItems[$i].Line) { $Script:PanelSel--; return }
            $Script:Focus = 'menu'; return
        }
        { $_ -in @('Escape', 'Backspace') } { $Script:Focus = 'menu'; if ($Script:View -eq 'log' -and -not $Script:Busy) { $Script:View = $Menu[$Script:MenuSel].Key }; return }
        { $_ -in @('Enter', 'Space') } { Activate-Item $Script:PanelSel; return }
        'PgDn' { $Script:Scroll += 10; Fix-SelToView; return }
        'PgUp' { $Script:Scroll -= 10; Fix-SelToView; return }
        'Home' { $Script:PanelSel = 0; $Script:Scroll = 0; return }
        'End' { if ($Script:PanelItems.Count) { $Script:PanelSel = $Script:PanelItems.Count - 1 }; return }
    }
    $c = [string]$Ev.Char
    if ($c -match '^[qQ]$') { $Script:Focus = 'menu' }
}

function Fix-SelToView {
    $items = $Script:PanelItems
    if (-not $items.Count) { return }
    $ih = [Math]::Max(1, $Script:H - 14)
    $s = [Math]::Max(0, $Script:Scroll)
    for ($i = 0; $i -lt $items.Count; $i++) { if ($items[$i].Line -ge $s) { $Script:PanelSel = $i; return } }
}

function Start-UI {
    $Script:UI = $true
    if (-not $Script:KeyQueue) {
        try {
            if (-not ('RonCon' -as [type])) { Add-Type -TypeDefinition $Code -Language CSharp }
            $Script:Console = [RonCon]::Start()
        } catch { $Script:Console = $false }
        if (-not $Script:Console) { throw 'This needs a console window. Double-click the .bat file to run it.' }
        try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
        try {
            $raw = $Host.UI.RawUI
            $max = $raw.MaxPhysicalWindowSize
            $ww = [Math]::Min($max.Width, [Math]::Max($raw.WindowSize.Width, 120))
            $wh = [Math]::Min($max.Height, [Math]::Max($raw.WindowSize.Height, 44))
            if ($raw.BufferSize.Width -lt $ww -or $raw.BufferSize.Height -lt $wh) { $raw.BufferSize = New-Object Management.Automation.Host.Size ([Math]::Max($raw.BufferSize.Width, $ww)), ([Math]::Max($raw.BufferSize.Height, $wh)) }
            $raw.WindowSize = New-Object Management.Automation.Host.Size $ww, $wh
        } catch {}
        try { $Host.UI.RawUI.WindowTitle = 'RoN Mod Cleaner' } catch {}
        [Console]::Out.Write("$Esc[?1049h$Esc[?25l$Esc[2J")
    } elseif ($env:RON_SIZE) {
        $s = $env:RON_SIZE -split 'x'
        $Script:W = [int]$s[0]; $Script:H = [int]$s[1]
    }
    try {
        if ($Script:Game) { [void](Get-CachedMods) }
        while (-not $Script:Quit) {
            Render
            $ev = Read-Event
            if ($ev.Kind -eq 'quit') { break }
            Handle $ev
        }
    } finally {
        if ($Script:Console) {
            [Console]::Out.Write("$RST$Esc[2J$Esc[?25h$Esc[?1049l")
            [RonCon]::Stop()
        }
        $Script:UI = $false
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
            'mods' { foreach ($m in (Get-Mods)) { Write-Host ('{0,-4} {1,-4} {2,-5} {3,10} {4}  {5}' -f $m.Kind, $(if ($m.On) { 'on' } else { 'off' }), $(if ($m.Old) { 'OLD' } else { '' }), $(if ($m.Date) { $m.Date.ToString('yyyy-MM-dd') } else { '' }), $m.Where, $m.Name) } }
            'conflicts' { foreach ($c in (Find-Conflicts)) { Write-Host ($c.Count.ToString() + '  ' + ($c.Mods -join ' vs ') + '  wins: ' + $c.Winner) } }
            'diagnose' { foreach ($x in (Get-Diagnosis)) { Write-Host ('[' + $x.Sev + '] ' + $x.Title + ' :: ' + $x.Detail) } }
            'ai' { Write-Host (Build-AIPrompt) }
            'clean' { Invoke-Clean }
            'list' { Write-ModList (Get-Items) (Join-Path $OutRoot 'Mod list.txt') }
            'report' { New-Report (Get-Items) (Join-Path $OutRoot 'Crash report.zip') }
            'restore' { Invoke-Restore (Get-Cleanups)[0].FullName }
            'ue4ss' { Install-UE4SS | Out-Null }
        }
        exit 0
    }
    Start-UI
    exit 0
} catch {
    Write-Host ''
    Write-Host ('  Something went wrong: ' + $_.Exception.Message) -ForegroundColor Red
    Write-Host ('  ' + $_.InvocationInfo.PositionMessage) -ForegroundColor DarkGray
    Write-Host ''
    if (-not $Script:KeyQueue -and -not $env:RON_MODE) { Write-Host '  Press any key to close' -ForegroundColor DarkGray; try { [Console]::ReadKey($true) | Out-Null } catch { Start-Sleep 5 } }
    exit 1
}
