# Shared update state helpers for Windows PowerShell 5.1.

function Test-UpdatePath {
    param([string]$Path, [switch]$Directory)
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($null -eq $item) { return $true }
    if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { return $false }
    return $item.PSIsContainer -eq [bool]$Directory
}

function Write-UpdateFile {
    param([string]$Path, [string]$Value)
    if (-not (Test-UpdatePath $StateDirectory -Directory) -or
        -not (Test-UpdatePath (Split-Path -Parent $Path) -Directory) -or
        -not (Test-UpdatePath $Path)) { throw '안전하지 않은 업데이트 상태 파일입니다.' }
    $temporary = Join-Path (Split-Path -Parent $Path) ('.update.' + [guid]::NewGuid().ToString('N'))
    try {
        [IO.File]::WriteAllText($temporary, ($Value + "`n"), [Text.UTF8Encoding]::new($false))
        Move-Item -LiteralPath $temporary -Destination $Path -Force
    }
    finally {
        if ([IO.File]::Exists($temporary)) { Remove-Item -LiteralPath $temporary -Force }
    }
}

function Get-UpdateEnabled {
    $path = Join-Path $StateDirectory 'update-check.conf'
    if (-not (Test-UpdatePath $StateDirectory -Directory) -or -not (Test-UpdatePath $path)) {
        throw '안전하지 않은 업데이트 확인 설정입니다.'
    }
    $enabled = $true
    if ([IO.File]::Exists($path)) {
        foreach ($line in [IO.File]::ReadAllLines($path)) {
            if ($line -ceq 'enabled=0') { $enabled = $false }
            if ($line -ceq 'enabled=1') { $enabled = $true }
        }
    }
    return $enabled
}

function Test-UpdateVersion {
    param([string]$Version)
    return $Version -cmatch '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
}

function Test-UpdateNewer {
    param([string]$Tag, [string]$Installed)
    if (-not $Tag.StartsWith('v', [StringComparison]::Ordinal) -or
        -not (Test-UpdateVersion $Tag.Substring(1)) -or -not (Test-UpdateVersion $Installed)) { return $false }
    $latestParts = $Tag.Substring(1).Split('.')
    $installedParts = $Installed.Split('.')
    for ($index = 0; $index -lt 3; $index++) {
        $left = $latestParts[$index]; $right = $installedParts[$index]
        if ($left.Length -ne $right.Length) { return $left.Length -gt $right.Length }
        $comparison = [string]::CompareOrdinal($left, $right)
        if ($comparison -ne 0) { return $comparison -gt 0 }
    }
    return $false
}

function Get-UpdateInstalledVersion {
    $runtime = Join-Path $StateDirectory 'runtime'
    $path = Join-Path $runtime 'VERSION'
    if (-not (Test-UpdatePath $runtime -Directory) -or -not (Test-UpdatePath $path)) {
        throw '안전하지 않은 설치 VERSION입니다.'
    }
    return [IO.File]::ReadAllText($path).Trim()
}

function Invoke-UpdateFetch {
    param([string[]]$CurlArguments, [switch]$Download)
    $curl = $env:AI_SESSION_KIT_UPDATE_CURL
    if ([string]::IsNullOrWhiteSpace($curl)) { $curl = 'curl.exe' }
    $maxTime = 10
    if ($Download) { $maxTime = 300 }
    $global:LASTEXITCODE = 0
    $result = & $curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --connect-timeout 10 --max-time $maxTime --user-agent ai-session-kit-update-check @CurlArguments
    if ($LASTEXITCODE -ne 0) { throw '릴리스 조회 또는 다운로드에 실패했습니다.' }
    return ($result -join "`n")
}

function Get-UpdateApi {
    if (-not [string]::IsNullOrWhiteSpace($env:AI_SESSION_KIT_UPDATE_API)) { return $env:AI_SESSION_KIT_UPDATE_API }
    return 'https://api.github.com/repos/fleetia/ex-brain/releases/latest'
}

function Update-ReleaseCache {
    if (-not (Get-UpdateEnabled)) { return }
    $work = Join-Path $StateDirectory 'update-check'
    $state = Join-Path $StateDirectory 'install-state'
    if (-not (Test-UpdatePath $work -Directory) -or -not [IO.Directory]::Exists($work) -or
        -not (Test-UpdatePath $state) -or -not [IO.File]::Exists($state)) { return }
    $release = (Invoke-UpdateFetch -CurlArguments @((Get-UpdateApi))) | ConvertFrom-Json
    $tag = [string]$release.tag_name
    if (-not $tag.StartsWith('v', [StringComparison]::Ordinal) -or -not (Test-UpdateVersion $tag.Substring(1))) { return }
    if ((Get-UpdateEnabled) -and [IO.File]::Exists($state)) { Write-UpdateFile (Join-Path $work 'latest-tag') $tag }
}

function Get-UpdateContext {
    if ($env:AI_SESSION_KIT_SKIP_UPDATE_CHECK -eq '1' -or -not (Get-UpdateEnabled)) { return '' }
    $work = Join-Path $StateDirectory 'update-check'
    if (-not [IO.Directory]::Exists($StateDirectory) -or -not (Test-UpdatePath $work -Directory)) { return '' }
    [void][IO.Directory]::CreateDirectory($work)
    $checked = Join-Path $work 'last-check'
    $cache = Join-Path $work 'latest-tag'
    $notified = Join-Path $work 'notified-tag'
    foreach ($path in @($checked, $cache, $notified)) {
        if (-not (Test-UpdatePath $path)) { return '' }
    }
    $now = [long][Math]::Floor(([datetime]::UtcNow - [datetime]'1970-01-01').TotalSeconds)
    if (-not [string]::IsNullOrWhiteSpace($env:AI_SESSION_KIT_NOW_EPOCH)) {
        if ($env:AI_SESSION_KIT_NOW_EPOCH -notmatch '^[1-9][0-9]{0,10}$') { return '' }
        $now = [long]$env:AI_SESSION_KIT_NOW_EPOCH
    }
    $last = 0L
    if ([IO.File]::Exists($checked)) {
        $text = [IO.File]::ReadAllText($checked).Trim()
        if ($text -match '^(0|[1-9][0-9]{0,10})$') { $last = [long]$text }
    }
    if (($now - $last) -ge 86400 -or $last -eq 0) {
        Write-UpdateFile $checked ([string]$now)
        if ($env:AI_SESSION_KIT_UPDATE_SYNC -eq '1') {
            try { Update-ReleaseCache } catch { Write-Verbose "Update check skipped: $_" }
        }
        else {
            $scriptPath = (Join-Path $StateDirectory 'runtime\scripts\update.ps1').Replace("'", "''")
            $stateArgument = $StateDirectory.Replace("'", "''")
            $command = "& '$scriptPath' -Check -StateDirectory '$stateArgument'"
            $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command))
            $powerShell = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
            Start-Process -FilePath $powerShell -ArgumentList @('-NoLogo', '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $encoded) -WindowStyle Hidden | Out-Null
        }
    }
    if (-not [IO.File]::Exists($cache)) { return '' }
    $installed = Get-UpdateInstalledVersion
    $latest = [IO.File]::ReadAllText($cache).Trim()
    if (-not (Test-UpdateNewer $latest $installed)) { return '' }
    if ([IO.File]::Exists($notified) -and [IO.File]::ReadAllText($notified).Trim() -ceq $latest) { return '' }
    Write-UpdateFile $notified $latest
    $updatePath = (Join-Path $StateDirectory 'runtime\scripts\update.ps1').Replace("'", "''")
    $command = "powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File '$updatePath'"
    return ('ex-brain 기록 킷 새 버전 {0}이 있습니다(설치된 버전 v{1}). 사용자에게 한 번 알리고, 원하면 `{2}`을 실행해 업데이트하세요. 실행 전에 무엇을 받는지(GitHub 릴리스 zip, 체크섬 확인 뒤 setup 재실행)를 설명하고 동의를 받으세요.' -f $latest, $installed, $command)
}

function Get-UpdateVault {
    $path = Join-Path $StateDirectory 'install-state'
    if (-not (Test-UpdatePath $path)) { throw '안전하지 않은 install-state입니다.' }
    $lines = [IO.File]::ReadAllLines($path)
    if ($lines.Length -lt 2 -or $lines[0] -cnotmatch '^ai-session-kit-state-v[123]$' -or
        -not [IO.Path]::IsPathRooted($lines[1]) -or -not [IO.Directory]::Exists($lines[1])) { throw 'install-state가 올바르지 않습니다.' }
    if ($lines[0] -cne 'ai-session-kit-state-v1' -and
        ($lines.Length -lt 4 -or [string]::IsNullOrEmpty($lines[2]) -or [string]::IsNullOrEmpty($lines[3]))) { throw 'install-state가 올바르지 않습니다.' }
    if ($lines[0] -ceq 'ai-session-kit-state-v3') {
        if ($lines.Length -lt 6 -or $lines[4] -cne 'ai-session-kit-owned-skills-v1' -or
            $lines[5] -notmatch '^[1-9][0-9]{0,5}$' -or $lines.Length -ne (6 + [int]$lines[5])) { throw 'install-state manifest가 올바르지 않습니다.' }
        foreach ($name in $lines[6..($lines.Length - 1)]) {
            if ($name -cnotmatch '^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?$') { throw 'install-state skill이 올바르지 않습니다.' }
        }
    }
    return $lines[1]
}
