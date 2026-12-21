# MineHub SMP Launcher — core logic (no UI). Works in Windows PowerShell 5.1 and PowerShell 7.
$script:LauncherVersion = '1.2.4'
$script:UserAgent = 'MineHubSMP-Launcher/1.2.4 (private friends server)'
# After the pack is on GitHub, put the raw link to manifest.json here (friends then need no setup).
$script:DefaultManifestUrl = 'https://raw.githubusercontent.com/Whysoez98/minehub-smp/main/manifest.json'
$script:LogAction = { param($msg) Write-Host $msg }

try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}

function Write-MhLog([string]$msg) { & $script:LogAction $msg }

# ---------------- Settings / state ----------------
function Get-MhDataDir {
    $d = Join-Path $env:APPDATA 'MineHub'
    if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    return $d
}

function Read-JsonFile([string]$path) {
    if (-not (Test-Path $path)) { return $null }
    $txt = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8)
    if ([string]::IsNullOrWhiteSpace($txt)) { return $null }
    return ($txt | ConvertFrom-Json)
}

function Write-TextNoBom([string]$path, [string]$text) {
    $dir = Split-Path -Parent $path
    if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [IO.File]::WriteAllText($path, $text, (New-Object Text.UTF8Encoding($false)))
}

function Get-MhSettings {
    $p = Join-Path (Get-MhDataDir) 'settings.json'
    $s = Read-JsonFile $p
    $o = [ordered]@{
        manifestUrl   = $script:DefaultManifestUrl
        launcherPath  = ''
        mcDir         = (Join-Path $env:APPDATA '.minecraft')
        ramGb         = 0          # 0 = don't touch the official launcher's memory setting
        closeOnPlay   = $false
        autoCheck     = $true
        defaultShader = $true
        accent        = 'green'
        theme         = 'graphite'
    }
    if ($s) {
        foreach ($k in @('manifestUrl', 'launcherPath', 'mcDir', 'accent', 'theme')) {
            if ($s.PSObject.Properties[$k] -and $s.$k) { $o[$k] = [string]$s.$k }
        }
        if ($s.PSObject.Properties['ramGb']) { try { $o.ramGb = [int]$s.ramGb } catch {} }
        foreach ($k in @('closeOnPlay', 'autoCheck', 'defaultShader')) {
            if ($s.PSObject.Properties[$k] -and $null -ne $s.$k) { $o[$k] = [bool]$s.$k }
        }
    }
    return [pscustomobject]$o
}

function Save-MhSettings($settings) {
    Write-TextNoBom (Join-Path (Get-MhDataDir) 'settings.json') ($settings | ConvertTo-Json -Depth 5)
}

function Get-MhState {
    $s = Read-JsonFile (Join-Path (Get-MhDataDir) 'state.json')
    if (-not $s) { return [pscustomobject]@{ packVersion = ''; versionId = ''; files = @() } }
    if (-not $s.PSObject.Properties['files'] -or $null -eq $s.files) { $s | Add-Member -Force files @() }
    return $s
}

function Save-MhState($state) {
    Write-TextNoBom (Join-Path (Get-MhDataDir) 'state.json') ($state | ConvertTo-Json -Depth 5)
}

# ---------------- Web ----------------
function New-MhWebClient {
    $wc = New-Object Net.WebClient
    $wc.Encoding = [Text.Encoding]::UTF8
    $wc.Headers.Add('User-Agent', $script:UserAgent)
    return $wc
}

function Get-RemoteText([string]$url) {
    $wc = New-MhWebClient
    try { return $wc.DownloadString($url) } finally { $wc.Dispose() }
}

function Get-RemoteJson([string]$url) { return (Get-RemoteText $url | ConvertFrom-Json) }

function Save-RemoteFile([string]$url, [string]$dest) {
    $wc = New-MhWebClient
    try { $wc.DownloadFile($url, $dest) } finally { $wc.Dispose() }
}

# ---------------- Manifest ----------------
# If manifestUrl is empty, manifest.json next to the launcher is used.
function Get-MhManifest($settings, [string]$scriptDir) {
    if ($settings.manifestUrl) {
        $u = $settings.manifestUrl
        $sep = '?'; if ($u.Contains('?')) { $sep = '&' }
        $txt = Get-RemoteText ($u + $sep + 't=' + [DateTime]::UtcNow.Ticks)
        return ($txt | ConvertFrom-Json)
    }
    $local = Join-Path $scriptDir 'manifest.json'
    if (-not (Test-Path $local)) { throw "Немає manifest.json і не вказано адресу маніфесту в налаштуваннях." }
    return (Read-JsonFile $local)
}

function Get-ManifestGameVersions($manifest) {
    $list = New-Object System.Collections.ArrayList
    [void]$list.Add([string]$manifest.minecraft)
    if ($manifest.PSObject.Properties['accept_game_versions']) {
        foreach ($g in $manifest.accept_game_versions) { if (-not $list.Contains([string]$g)) { [void]$list.Add([string]$g) } }
    }
    return ,$list
}

function ConvertTo-JsonArrayString($items) {
    return '[' + ((@($items) | ForEach-Object { '"' + $_ + '"' }) -join ',') + ']'
}

# ---------------- Modrinth ----------------
function Resolve-ModrinthVersion([string]$project, $gameVersions, [string]$loader, [string]$pinnedVersionId) {
    if ($pinnedVersionId) {
        return (Get-RemoteJson "https://api.modrinth.com/v2/version/$pinnedVersionId")
    }
    $q = 'loaders=' + [uri]::EscapeDataString((ConvertTo-JsonArrayString @($loader))) +
         '&game_versions=' + [uri]::EscapeDataString((ConvertTo-JsonArrayString $gameVersions))
    $versions = @(Get-RemoteJson "https://api.modrinth.com/v2/project/$project/version?$q")
    if ($versions.Count -eq 0) { return $null }
    # Prefer a version made for the exact (first) game version, then releases, newest first.
    $exact = $gameVersions[0]
    $ranked = $versions | Sort-Object -Property `
        @{ Expression = { if (@($_.game_versions) -contains $exact) { 0 } else { 1 } } }, `
        @{ Expression = { switch ($_.version_type) { 'release' { 0 } 'beta' { 1 } default { 2 } } } }, `
        @{ Expression = { [DateTime]$_.date_published }; Descending = $true }
    return @($ranked)[0]
}

# Shader packs work across game versions, so only the Iris loader is filtered; newest release wins.
function Resolve-ShaderVersion([string]$project, [string]$pinnedVersionId) {
    if ($pinnedVersionId) { return (Get-RemoteJson "https://api.modrinth.com/v2/version/$pinnedVersionId") }
    $q = 'loaders=' + [uri]::EscapeDataString((ConvertTo-JsonArrayString @('iris')))
    $versions = @(Get-RemoteJson "https://api.modrinth.com/v2/project/$project/version?$q")
    if ($versions.Count -eq 0) { return $null }
    $ranked = $versions | Sort-Object -Property `
        @{ Expression = { switch ($_.version_type) { 'release' { 0 } 'beta' { 1 } default { 2 } } } }, `
        @{ Expression = { [DateTime]$_.date_published }; Descending = $true }
    return @($ranked)[0]
}

function Get-PrimaryFile($version) {
    $files = @($version.files)
    $p = $files | Where-Object { $_.primary } | Select-Object -First 1
    if (-not $p) { $p = $files | Select-Object -First 1 }
    return $p
}

# Returns a list of mods to install: title/project/filename/url/sha512. Pulls required dependencies automatically.
function Resolve-ModList($manifest) {
    $gv = Get-ManifestGameVersions $manifest
    $loader = 'fabric'; if ($manifest.PSObject.Properties['loader'] -and $manifest.loader) { $loader = [string]$manifest.loader }
    $result = New-Object System.Collections.ArrayList
    $seen = @{}
    $brokenParents = @{}
    $queue = New-Object System.Collections.Queue
    foreach ($m in @($manifest.mods)) {
        $pin = ''; if ($m.PSObject.Properties['version_id']) { $pin = [string]$m.version_id }
        $req = $false; if ($m.PSObject.Properties['required']) { $req = [bool]$m.required }
        $type = 'mod'; if ($m.PSObject.Properties['type'] -and $m.type) { $type = [string]$m.type }
        $queue.Enqueue([pscustomobject]@{ project = [string]$m.slug; pin = $pin; required = $req; from = ''; type = $type })
    }
    while ($queue.Count -gt 0) {
        $item = $queue.Dequeue()
        if ($seen.ContainsKey($item.project)) { continue }
        Write-MhLog "Шукаю мод: $($item.project)"
        $v = $null
        try {
            if ($item.type -eq 'shader') { $v = Resolve-ShaderVersion $item.project $item.pin }
            else { $v = Resolve-ModrinthVersion $item.project $gv $loader $item.pin }
        } catch { $v = $null; Write-MhLog "  помилка запиту: $($_.Exception.Message)" }
        if (-not $v) {
            $msg = "Мод '$($item.project)' не знайдено для Minecraft $($gv -join ', ')"
            if ($item.required -and -not $item.from) { throw $msg }
            Write-MhLog "  ! $msg — пропускаю"
            if ($item.from) { $brokenParents[$item.from] = $true }
            continue
        }
        $seen[$item.project] = $true
        $seen[[string]$v.project_id] = $true
        $f = Get-PrimaryFile $v
        [void]$result.Add([pscustomobject]@{
            project  = [string]$v.project_id
            name     = $item.project
            version  = [string]$v.version_number
            filename = [string]$f.filename
            url      = [string]$f.url
            sha512   = [string]$f.hashes.sha512
            dependency = [bool]$item.from
            folder   = $(if ($item.type -eq 'shader') { 'shaderpacks' } else { 'mods' })
        })
        if ($item.type -eq 'shader') { continue }
        foreach ($d in @($v.dependencies)) {
            if ($d.dependency_type -eq 'required' -and $d.project_id -and -not $seen.ContainsKey([string]$d.project_id)) {
                $queue.Enqueue([pscustomobject]@{ project = [string]$d.project_id; pin = ''; required = $true; from = $item.project; type = 'mod' })
            }
        }
    }
    # A mod whose required dependency is missing would crash the game — leave it out.
    foreach ($bad in @($brokenParents.Keys)) {
        $x = $result | Where-Object { $_.name -eq $bad } | Select-Object -First 1
        if ($x) { $result.Remove($x); Write-MhLog "  ! '$bad' не ставлю: немає його залежності для цієї версії" }
    }
    return ,$result
}

function Get-Sha512([string]$path) {
    return (Get-FileHash -Path $path -Algorithm SHA512).Hash.ToLowerInvariant()
}

# ---------------- Fabric ----------------
function Install-FabricProfile([string]$mcDir, [string]$mcVersion, [string]$loaderVersion) {
    if (-not $loaderVersion -or $loaderVersion -eq 'latest') {
        $loaders = @(Get-RemoteJson "https://meta.fabricmc.net/v2/versions/loader/$mcVersion")
        if ($loaders.Count -eq 0) { throw "Fabric не підтримує Minecraft $mcVersion" }
        $stable = $loaders | Where-Object { $_.loader.stable } | Select-Object -First 1
        if (-not $stable) { $stable = $loaders[0] }
        $loaderVersion = [string]$stable.loader.version
    }
    $json = Get-RemoteText "https://meta.fabricmc.net/v2/versions/loader/$mcVersion/$loaderVersion/profile/json"
    $id = [string]($json | ConvertFrom-Json).id
    $path = Join-Path $mcDir "versions\$id\$id.json"
    if (-not (Test-Path $path)) {
        Write-TextNoBom $path $json
        Write-MhLog "Встановлено Fabric: $id"
    } else {
        Write-MhLog "Fabric уже є: $id"
    }
    return $id
}

# Adds/updates the "MineHub SMP" profile in the official launcher (if its file exists).
function Set-LauncherProfile([string]$mcDir, [string]$versionId, [string]$name, [int]$ramGb = 0) {
    $p = Join-Path $mcDir 'launcher_profiles.json'
    if (-not (Test-Path $p)) { return $false }
    try {
        $data = Read-JsonFile $p
        if (-not $data) { return $false }
        if (-not $data.PSObject.Properties['profiles']) { $data | Add-Member -Force profiles ([pscustomobject]@{}) }
        $now = [DateTime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'")
        $created = $now
        $old = $data.profiles.PSObject.Properties['minehub-smp']
        if ($old -and $old.Value.PSObject.Properties['created']) { $created = $old.Value.created }
        $prof = [pscustomobject]@{ name = $name; type = 'custom'; lastVersionId = $versionId; icon = 'Grass'; created = $created; lastUsed = $now }
        if ($ramGb -gt 0) {
            $prof | Add-Member -Force javaArgs "-Xmx${ramGb}G -Xms1G -XX:+UseG1GC -XX:+ParallelRefProcEnabled -XX:MaxGCPauseMillis=200"
        } elseif ($old -and $old.Value.PSObject.Properties['javaArgs']) {
            $prof | Add-Member -Force javaArgs $old.Value.javaArgs
        }
        $data.profiles | Add-Member -Force -NotePropertyName 'minehub-smp' -NotePropertyValue $prof
        Copy-Item $p "$p.minehub-backup" -Force
        Write-TextNoBom $p ($data | ConvertTo-Json -Depth 32)
        Write-MhLog "Профіль '$name' додано в офіційний лаунчер"
        return $true
    } catch {
        Write-MhLog "Не вдалося оновити launcher_profiles.json: $($_.Exception.Message)"
        return $false
    }
}

# ---------------- NBT (servers.dat) ----------------
function Read-BEBytes($br, [int]$n) { $b = $br.ReadBytes($n); if ($b.Length -ne $n) { throw 'NBT: файл обрізаний' }; [Array]::Reverse($b); return ,$b }

function Read-NbtString($br) {
    $len = [BitConverter]::ToUInt16((Read-BEBytes $br 2), 0)
    if ($len -eq 0) { return '' }
    return [Text.Encoding]::UTF8.GetString($br.ReadBytes($len))
}

function Read-NbtPayload($br, [int]$type) {
    switch ($type) {
        1 { return $br.ReadByte() }
        2 { return [BitConverter]::ToInt16((Read-BEBytes $br 2), 0) }
        3 { return [BitConverter]::ToInt32((Read-BEBytes $br 4), 0) }
        4 { return [BitConverter]::ToInt64((Read-BEBytes $br 8), 0) }
        5 { return [BitConverter]::ToSingle((Read-BEBytes $br 4), 0) }
        6 { return [BitConverter]::ToDouble((Read-BEBytes $br 8), 0) }
        7 { $n = [BitConverter]::ToInt32((Read-BEBytes $br 4), 0); return ,($br.ReadBytes($n)) }
        8 { return (Read-NbtString $br) }
        9 {
            $et = [int]$br.ReadByte(); $n = [BitConverter]::ToInt32((Read-BEBytes $br 4), 0)
            $items = New-Object System.Collections.ArrayList
            for ($i = 0; $i -lt $n; $i++) { [void]$items.Add((Read-NbtPayload $br $et)) }
            return [pscustomobject]@{ ElemType = $et; Items = $items }
        }
        10 {
            $entries = New-Object System.Collections.ArrayList
            while ($true) {
                $t = [int]$br.ReadByte()
                if ($t -eq 0) { break }
                $nm = Read-NbtString $br
                $val = Read-NbtPayload $br $t
                [void]$entries.Add([pscustomobject]@{ Type = $t; Name = $nm; Value = $val })
            }
            return ,$entries
        }
        11 { $n = [BitConverter]::ToInt32((Read-BEBytes $br 4), 0); $a = New-Object 'int[]' $n; for ($i = 0; $i -lt $n; $i++) { $a[$i] = [BitConverter]::ToInt32((Read-BEBytes $br 4), 0) }; return ,$a }
        12 { $n = [BitConverter]::ToInt32((Read-BEBytes $br 4), 0); $a = New-Object 'long[]' $n; for ($i = 0; $i -lt $n; $i++) { $a[$i] = [BitConverter]::ToInt64((Read-BEBytes $br 8), 0) }; return ,$a }
        default { throw "NBT: невідомий тип $type" }
    }
}

function Write-BE($bw, [byte[]]$b) { [Array]::Reverse($b); $bw.Write($b) }

function Write-NbtString($bw, [string]$s) {
    $b = [Text.Encoding]::UTF8.GetBytes($s)
    Write-BE $bw ([BitConverter]::GetBytes([uint16]$b.Length))
    if ($b.Length) { $bw.Write($b) }
}

function Write-NbtPayload($bw, [int]$type, $val) {
    switch ($type) {
        1 { $bw.Write([byte]$val) }
        2 { Write-BE $bw ([BitConverter]::GetBytes([int16]$val)) }
        3 { Write-BE $bw ([BitConverter]::GetBytes([int32]$val)) }
        4 { Write-BE $bw ([BitConverter]::GetBytes([int64]$val)) }
        5 { Write-BE $bw ([BitConverter]::GetBytes([single]$val)) }
        6 { Write-BE $bw ([BitConverter]::GetBytes([double]$val)) }
        7 { $a = [byte[]]$val; Write-BE $bw ([BitConverter]::GetBytes([int32]$a.Length)); if ($a.Length) { $bw.Write($a) } }
        8 { Write-NbtString $bw ([string]$val) }
        9 {
            $bw.Write([byte]$val.ElemType)
            Write-BE $bw ([BitConverter]::GetBytes([int32]$val.Items.Count))
            foreach ($it in $val.Items) { Write-NbtPayload $bw $val.ElemType $it }
        }
        10 {
            foreach ($e in $val) { $bw.Write([byte]$e.Type); Write-NbtString $bw $e.Name; Write-NbtPayload $bw $e.Type $e.Value }
            $bw.Write([byte]0)
        }
        11 { $a = [int[]]$val; Write-BE $bw ([BitConverter]::GetBytes([int32]$a.Length)); foreach ($x in $a) { Write-BE $bw ([BitConverter]::GetBytes([int32]$x)) } }
        12 { $a = [long[]]$val; Write-BE $bw ([BitConverter]::GetBytes([int32]$a.Length)); foreach ($x in $a) { Write-BE $bw ([BitConverter]::GetBytes([int64]$x)) } }
    }
}

function Read-NbtFile([string]$path) {
    $fs = [IO.File]::OpenRead($path)
    try {
        $br = New-Object IO.BinaryReader($fs)
        $t = [int]$br.ReadByte()
        if ($t -ne 10) { throw 'NBT: корінь не compound' }
        $nm = Read-NbtString $br
        $val = Read-NbtPayload $br 10
        return [pscustomobject]@{ Name = $nm; Value = $val }
    } finally { $fs.Dispose() }
}

function Write-NbtFile([string]$path, $root) {
    $ms = New-Object IO.MemoryStream
    $bw = New-Object IO.BinaryWriter($ms)
    $bw.Write([byte]10); Write-NbtString $bw $root.Name; Write-NbtPayload $bw 10 $root.Value
    $bw.Flush()
    [IO.File]::WriteAllBytes($path, $ms.ToArray())
    $ms.Dispose()
}

function Get-NbtEntry($compound, [string]$name) { return ($compound | Where-Object { $_.Name -eq $name } | Select-Object -First 1) }

function New-ServerCompound([string]$name, [string]$address) {
    $c = New-Object System.Collections.ArrayList
    [void]$c.Add([pscustomobject]@{ Type = 8; Name = 'name'; Value = $name })
    [void]$c.Add([pscustomobject]@{ Type = 8; Name = 'ip'; Value = $address })
    return ,$c
}

# Puts our server at the top of the in-game server list; keeps the player's other servers.
function Add-ServerEntry([string]$mcDir, [string]$name, [string]$address) {
    $path = Join-Path $mcDir 'servers.dat'
    $host0 = ($address -split ':')[0].ToLowerInvariant()
    if (-not (Test-Path $path)) {
        $list = [pscustomobject]@{ ElemType = 10; Items = (New-Object System.Collections.ArrayList) }
        [void]$list.Items.Add((New-ServerCompound $name $address))
        $rootVal = New-Object System.Collections.ArrayList
        [void]$rootVal.Add([pscustomobject]@{ Type = 9; Name = 'servers'; Value = $list })
        if (-not (Test-Path $mcDir)) { New-Item -ItemType Directory -Path $mcDir -Force | Out-Null }
        Write-NbtFile $path ([pscustomobject]@{ Name = ''; Value = $rootVal })
        Write-MhLog "Сервер додано в список серверів"
        return
    }
    $root = Read-NbtFile $path
    $servers = Get-NbtEntry $root.Value 'servers'
    if (-not $servers -or $servers.Type -ne 9) {
        $servers = [pscustomobject]@{ Type = 9; Name = 'servers'; Value = [pscustomobject]@{ ElemType = 10; Items = (New-Object System.Collections.ArrayList) } }
        [void]$root.Value.Add($servers)
    }
    if ($servers.Value.Items.Count -eq 0) { $servers.Value.ElemType = 10 }
    foreach ($srv in $servers.Value.Items) {
        $ip = Get-NbtEntry $srv 'ip'
        if ($ip -and (([string]$ip.Value -split ':')[0].ToLowerInvariant() -eq $host0)) {
            if ([string]$ip.Value -eq $address) { Write-MhLog "Сервер уже є в списку"; return }
            $ip.Value = $address
            Copy-Item $path "$path.minehub-backup" -Force
            Write-NbtFile $path $root
            Write-MhLog "Адресу сервера оновлено: $address"
            return
        }
    }
    $servers.Value.Items.Insert(0, (New-ServerCompound $name $address))
    Copy-Item $path "$path.minehub-backup" -Force
    Write-NbtFile $path $root
    Write-MhLog "Сервер додано в список серверів"
}

# ---------------- Mods sync ----------------
# $confirmUnmanaged: scriptblock that gets the list of foreign .jar names and returns $true to move them aside.
function Sync-Mods([string]$mcDir, $targets, $state, [scriptblock]$confirmUnmanaged, [scriptblock]$progress) {
    $modsDir = Join-Path $mcDir 'mods'
    if (-not (Test-Path $modsDir)) { New-Item -ItemType Directory -Path $modsDir -Force | Out-Null }
    $wanted = @{}
    foreach ($t in $targets) { $wanted[$t.filename.ToLowerInvariant()] = $t }
    $managed = @{}
    foreach ($f in @($state.files)) { if ($f) { $managed[([string]$f).ToLowerInvariant()] = $true } }

    # 1) remove mods that were ours but are no longer in the pack
    foreach ($f in @($state.files)) {
        if (-not $f) { continue }
        if (-not $wanted.ContainsKey(([string]$f).ToLowerInvariant())) {
            $p = Join-Path $modsDir $f
            if (Test-Path $p) { Remove-Item $p -Force; Write-MhLog "Видалено старий мод: $f" }
        }
    }
    # 2) foreign jars (other packs/versions) would crash Fabric — offer to move them aside
    $foreign = @(Get-ChildItem -Path $modsDir -Filter *.jar -File -ErrorAction SilentlyContinue | Where-Object {
        -not $wanted.ContainsKey($_.Name.ToLowerInvariant()) -and -not $managed.ContainsKey($_.Name.ToLowerInvariant())
    })
    if ($foreign.Count -gt 0) {
        $move = $true
        if ($confirmUnmanaged) { $move = & $confirmUnmanaged ($foreign | ForEach-Object { $_.Name }) }
        if ($move) {
            $off = Join-Path $mcDir 'mods_disabled'
            if (-not (Test-Path $off)) { New-Item -ItemType Directory -Path $off -Force | Out-Null }
            foreach ($j in $foreign) { Move-Item $j.FullName (Join-Path $off $j.Name) -Force; Write-MhLog "Відкладено чужий мод: $($j.Name) → mods_disabled" }
        }
    }
    # 3) download missing / changed
    $i = 0; $downloaded = 0
    foreach ($t in $targets) {
        $i++
        if ($progress) { & $progress $i $targets.Count $t.filename }
        $dest = Join-Path $modsDir $t.filename
        if ((Test-Path $dest) -and (Get-Sha512 $dest) -eq $t.sha512.ToLowerInvariant()) { continue }
        Write-MhLog "Завантажую $($t.filename)"
        $tmp = "$dest.part"
        Save-RemoteFile $t.url $tmp
        if ((Get-Sha512 $tmp) -ne $t.sha512.ToLowerInvariant()) { Remove-Item $tmp -Force; throw "Файл $($t.filename) пошкоджений (не збігається контрольна сума)" }
        Move-Item $tmp $dest -Force
        $downloaded++
    }
    $state.files = @($targets | ForEach-Object { $_.filename })
    return $downloaded
}

# Shader packs: keep ours in sync, never touch packs the player added himself.
function Sync-Shaders([string]$mcDir, $targets, $state, [scriptblock]$progress) {
    $dir = Join-Path $mcDir 'shaderpacks'
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $wanted = @{}; foreach ($t in $targets) { $wanted[$t.filename.ToLowerInvariant()] = $true }
    $old = @(); if ($state.PSObject.Properties['shaders']) { $old = @($state.shaders) }
    foreach ($f in $old) {
        if ($f -and -not $wanted.ContainsKey(([string]$f).ToLowerInvariant())) {
            $p = Join-Path $dir $f; if (Test-Path $p) { Remove-Item $p -Force; Write-MhLog "Видалено старий шейдер: $f" }
        }
    }
    $n = 0
    foreach ($t in $targets) {
        $dest = Join-Path $dir $t.filename
        if ((Test-Path $dest) -and (Get-Sha512 $dest) -eq $t.sha512.ToLowerInvariant()) { continue }
        Write-MhLog "Завантажую шейдер $($t.filename)"
        $tmp = "$dest.part"
        Save-RemoteFile $t.url $tmp
        if ((Get-Sha512 $tmp) -ne $t.sha512.ToLowerInvariant()) { Remove-Item $tmp -Force; throw "Файл $($t.filename) пошкоджений" }
        Move-Item $tmp $dest -Force
        $n++
    }
    $state | Add-Member -Force shaders @($targets | ForEach-Object { $_.filename })
    return $n
}

# Turns on the default shader only if the player has never configured Iris himself.
function Set-DefaultShader([string]$mcDir, [string]$filename) {
    $cfg = Join-Path $mcDir 'config\iris.properties'
    if (Test-Path $cfg) { return }
    Write-TextNoBom $cfg "shaderPack=$filename`nenableShaders=true`n"
    Write-MhLog "Увімкнено шейдер за замовчуванням: $filename"
}

# Quick check without network: are all files from the last update still in place?
function Test-LocalInstall($settings, $state) {
    if (-not $state.versionId) { return $false }
    if (-not (Test-Path (Join-Path $settings.mcDir "versions\$($state.versionId)\$($state.versionId).json"))) { return $false }
    foreach ($f in @($state.files)) { if ($f -and -not (Test-Path (Join-Path $settings.mcDir "mods\$f"))) { return $false } }
    if ($state.PSObject.Properties['shaders']) {
        foreach ($f in @($state.shaders)) { if ($f -and -not (Test-Path (Join-Path $settings.mcDir "shaderpacks\$f"))) { return $false } }
    }
    return $true
}

# Full update. Returns a summary object.
function Invoke-MhUpdate($settings, [string]$scriptDir, [scriptblock]$confirmUnmanaged, [scriptblock]$progress) {
    $manifest = Get-MhManifest $settings $scriptDir
    $state = Get-MhState
    Write-MhLog "Пак: $($manifest.name) v$($manifest.pack_version), Minecraft $($manifest.minecraft)"
    $loaderVer = 'latest'; if ($manifest.PSObject.Properties['loader_version'] -and $manifest.loader_version) { $loaderVer = [string]$manifest.loader_version }
    $versionId = Install-FabricProfile $settings.mcDir ([string]$manifest.minecraft) $loaderVer
    $ram = 0; if ($settings.PSObject.Properties['ramGb']) { $ram = [int]$settings.ramGb }
    [void](Set-LauncherProfile $settings.mcDir $versionId ([string]$manifest.name) $ram)
    $all = Resolve-ModList $manifest
    $mods = New-Object System.Collections.ArrayList
    $shaders = New-Object System.Collections.ArrayList
    foreach ($x in $all) { if ($x.folder -eq 'shaderpacks') { [void]$shaders.Add($x) } else { [void]$mods.Add($x) } }
    $n = Sync-Mods $settings.mcDir $mods $state $confirmUnmanaged $progress
    $n += Sync-Shaders $settings.mcDir $shaders $state $progress
    $wantShader = $true; if ($settings.PSObject.Properties['defaultShader']) { $wantShader = [bool]$settings.defaultShader }
    if ($wantShader -and $manifest.PSObject.Properties['default_shader'] -and $manifest.default_shader) {
        $def = $shaders | Where-Object { $_.name -eq [string]$manifest.default_shader } | Select-Object -First 1
        if ($def) { try { Set-DefaultShader $settings.mcDir $def.filename } catch { Write-MhLog "Не вдалося увімкнути шейдер: $($_.Exception.Message)" } }
    }
    if ($manifest.PSObject.Properties['server'] -and $manifest.server.address) {
        try { Add-ServerEntry $settings.mcDir ([string]$manifest.server.name) ([string]$manifest.server.address) }
        catch { Write-MhLog "Не вдалося додати сервер у список: $($_.Exception.Message)" }
    }
    $state.packVersion = [string]$manifest.pack_version
    $state | Add-Member -Force versionId $versionId
    Save-MhState $state
    Write-MhLog "Готово. Нових файлів: $n, модів у паку: $($mods.Count)"
    return [pscustomobject]@{ Manifest = $manifest; VersionId = $versionId; Mods = $mods; Downloaded = $n }
}

# ---------------- Launcher self-update ----------------
function Compare-SemVer([string]$a, [string]$b) {
    try { return ([version]$a).CompareTo([version]$b) } catch { return [string]::Compare($a, $b) }
}

# The launcher is two script files; the installed version is the lower of the two markers.
function Get-LocalLauncherVersion {
    $v = $script:LauncherVersion
    if ($script:UiVersion -and (Compare-SemVer $script:UiVersion $v) -lt 0) { $v = $script:UiVersion }
    return $v
}

function Update-LauncherFiles($manifest, [string]$scriptDir) {
    if (-not $manifest.PSObject.Properties['launcher']) { return $false }
    $l = $manifest.launcher
    if (-not $l.version -or (Compare-SemVer ([string]$l.version) (Get-LocalLauncherVersion)) -le 0) { return $false }
    $got = @()
    foreach ($f in @($l.files)) {
        $name = [IO.Path]::GetFileName([string]$f.name)
        $tmp = Join-Path $scriptDir "$name.new"
        Save-RemoteFile ([string]$f.url) $tmp
        $got += [pscustomobject]@{ Tmp = $tmp; Dest = (Join-Path $scriptDir $name) }
    }
    # Guard against a restart loop / mixed versions: GitHub may still serve old cached copies
    # for a few minutes, so every downloaded script must already carry the announced version.
    $ok = $true
    foreach ($g in $got) {
        if ($g.Dest -notlike '*.ps1') { continue }
        $m = [regex]::Match([IO.File]::ReadAllText($g.Tmp), "(?:LauncherVersion|UiVersion) = '([^']+)'")
        if (-not $m.Success -or (Compare-SemVer $m.Groups[1].Value ([string]$l.version)) -lt 0) { $ok = $false }
    }
    if (-not $ok) {
        foreach ($g in $got) { Remove-Item $g.Tmp -Force -ErrorAction SilentlyContinue }
        Write-MhLog "Нова версія лаунчера ще не доступна для завантаження — спробую пізніше"
        return $false
    }
    foreach ($g in $got) { Move-Item $g.Tmp $g.Dest -Force }
    return $true
}

# ---------------- Launch ----------------
function Find-GameLauncher($settings) {
    if ($settings.launcherPath -and (Test-Path $settings.launcherPath)) { return $settings.launcherPath }
    $cands = @(
        (Join-Path ${env:ProgramFiles(x86)} 'Minecraft Launcher\MinecraftLauncher.exe'),
        (Join-Path $env:ProgramFiles 'Minecraft Launcher\MinecraftLauncher.exe'),
        (Join-Path $settings.mcDir 'TLauncher.exe'),
        (Join-Path $env:APPDATA '.minecraft\TLauncher.exe')
    )
    foreach ($c in $cands) { if ($c -and (Test-Path $c)) { return $c } }
    try {
        if (Get-AppxPackage -Name 'Microsoft.4297127D64EC6' -ErrorAction SilentlyContinue) {
            return 'shell:AppsFolder\Microsoft.4297127D64EC6_8wekyb3d8bbwe!Minecraft'
        }
    } catch {}
    return $null
}

# ---------- Shortcut icon ----------
# Windows caches shortcut icons by file path, so a changed minehub.ico keeps showing the old picture.
# We copy the icon to a versioned name and point the shortcuts at it, then ask Explorer to refresh.
function Update-ShortcutIcons([string]$scriptDir) {
    try {
        $src = Join-Path $scriptDir 'minehub.ico'
        if (-not (Test-Path $src)) { return }
        $hash = (Get-FileHash $src -Algorithm MD5).Hash.Substring(0, 8).ToLowerInvariant()
        $iconName = "minehub-$hash.ico"
        $iconPath = Join-Path $scriptDir $iconName
        if (-not (Test-Path $iconPath)) { Copy-Item $src $iconPath -Force }
        Get-ChildItem -Path $scriptDir -Filter 'minehub-*.ico' -File | Where-Object { $_.Name -ne $iconName } | Remove-Item -Force -ErrorAction SilentlyContinue
        $links = @(
            (Join-Path ([Environment]::GetFolderPath('Desktop')) 'MineHub SMP.lnk'),
            (Join-Path ([Environment]::GetFolderPath('Programs')) 'MineHub SMP\MineHub SMP.lnk')
        )
        $shell = New-Object -ComObject WScript.Shell
        $changed = $false
        foreach ($l in $links) {
            if (-not (Test-Path $l)) { continue }
            $sc = $shell.CreateShortcut($l)
            if ($sc.Arguments -notlike '*MineHub.ps1*') { continue }
            if ($sc.IconLocation -ne "$iconPath,0") { $sc.IconLocation = "$iconPath,0"; $sc.Save(); $changed = $true }
        }
        if ($changed) {
            $ie = Join-Path $env:WINDIR 'System32\ie4uinit.exe'
            if (Test-Path $ie) { Start-Process $ie -ArgumentList '-show' -WindowStyle Hidden }
            Write-MhLog 'Іконку ярлика оновлено'
        }
    } catch { }
}
