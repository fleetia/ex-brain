[CmdletBinding()]
param([switch]$Check, [string]$StateDirectory)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'update_common.ps1')

if ([string]::IsNullOrWhiteSpace($StateDirectory)) { $StateDirectory = $env:AI_SESSION_KIT_STATE_DIR }
if ([string]::IsNullOrWhiteSpace($StateDirectory)) {
    $userHome = $env:AI_SESSION_KIT_USER_HOME
    if ([string]::IsNullOrWhiteSpace($userHome)) { $userHome = [Environment]::GetFolderPath('UserProfile') }
    $StateDirectory = Join-Path $userHome '.ai-session-kit'
}
if ($Check) {
    try { Update-ReleaseCache } catch { Write-Verbose "Update check skipped: $_" }
    exit 0
}

$work = ''
try {
    if (-not (Test-UpdatePath $StateDirectory -Directory) -or -not [IO.Directory]::Exists($StateDirectory)) { throw '설치 상태 폴더가 안전하지 않습니다.' }
    $installed = Get-UpdateInstalledVersion
    if (-not (Test-UpdateVersion $installed)) { throw 'dev 또는 유효하지 않은 설치 버전은 자동 업데이트할 수 없습니다.' }
    $vault = Get-UpdateVault
    $release = (Invoke-UpdateFetch -CurlArguments @((Get-UpdateApi))) | ConvertFrom-Json
    $tag = [string]$release.tag_name
    if (-not $tag.StartsWith('v', [StringComparison]::Ordinal) -or -not (Test-UpdateVersion $tag.Substring(1))) { throw '릴리스 tag 형식이 올바르지 않습니다.' }
    if (-not (Test-UpdateNewer $tag $installed)) {
        Write-Host "이미 최신 버전입니다 (v$installed)."
        exit 0
    }
    $asset = "ai-session-kit-cli-$tag.zip"
    $zipAssets = @($release.assets | Where-Object { $_.name -ceq $asset })
    $sumAssets = @($release.assets | Where-Object { $_.name -ceq 'SHA256SUMS' })
    if ($zipAssets.Count -ne 1 -or $sumAssets.Count -ne 1) { throw 'CLI zip 또는 SHA256SUMS asset이 없습니다.' }
    $zipUrl = [string]$zipAssets[0].browser_download_url
    $sumsUrl = [string]$sumAssets[0].browser_download_url
    if (-not $zipUrl.StartsWith('https://') -or -not $sumsUrl.StartsWith('https://')) { throw 'asset URL이 HTTPS가 아닙니다.' }
    $updates = Join-Path $StateDirectory 'updates'
    if (-not (Test-UpdatePath $updates -Directory)) { throw '다운로드 폴더가 안전하지 않습니다.' }
    [void][IO.Directory]::CreateDirectory($updates)
    $candidate = Join-Path $updates $tag
    try { [void](New-Item -ItemType Directory -Path $candidate -ErrorAction Stop) }
    catch {
        if ($null -ne (Get-Item -LiteralPath $candidate -Force -ErrorAction SilentlyContinue)) {
            throw "같은 버전의 다운로드 폴더가 이미 있습니다: $candidate. 진행 중인 업데이트가 없다면 이 폴더를 지운 뒤 다시 실행하세요."
        }
        throw "다운로드 폴더를 만들지 못했습니다: $candidate"
    }
    $work = $candidate
    $archivePath = Join-Path $work $asset
    $sumsPath = Join-Path $work 'SHA256SUMS'
    [void](Invoke-UpdateFetch -Download -CurlArguments @('--output', $archivePath, $zipUrl))
    [void](Invoke-UpdateFetch -Download -CurlArguments @('--output', $sumsPath, $sumsUrl))
    $pattern = '^([a-fA-F0-9]{64})  ' + [regex]::Escape($asset) + '$'
    $checksums = @([IO.File]::ReadAllLines($sumsPath) | Where-Object { $_ -cmatch $pattern })
    if ($checksums.Count -ne 1) { throw 'SHA256SUMS에 유일한 CLI 체크섬이 없습니다.' }
    $expected = $checksums[0].Substring(0, 64)
    if ((Get-FileHash -LiteralPath $archivePath -Algorithm SHA256).Hash -ine $expected) { throw '체크섬이 일치하지 않습니다. 설치하지 않았습니다.' }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($archivePath)
    try {
        foreach ($entry in $zip.Entries) {
            $path = $entry.FullName
            $parts = $path.TrimEnd('/').Split('/')
            $type = ($entry.ExternalAttributes -shr 16) -band 61440
            if (-not $path.StartsWith('cli/', [StringComparison]::Ordinal) -or
                $path -match '[\\:\x00-\x1f]' -or @($parts | Where-Object { $_ -in @('', '.', '..') -or $_ -match '[. ]$' }).Count -gt 0 -or
                $type -notin @(0, 32768, 16384)) { throw '안전하지 않은 zip 경로 또는 파일 종류입니다.' }
        }
    }
    finally { $zip.Dispose() }
    $extracted = Join-Path $work 'extracted'
    Expand-Archive -LiteralPath $archivePath -DestinationPath $extracted
    $version = [IO.File]::ReadAllText((Join-Path $extracted 'cli\VERSION')).Trim()
    if ($version -cne $tag.Substring(1)) { throw 'zip의 VERSION과 릴리스 tag가 다릅니다.' }
    $setup = Join-Path $extracted 'cli\setup.ps1'
    $powerShell = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
    $previousHome = $env:AI_SESSION_KIT_USER_HOME
    try {
        $env:AI_SESSION_KIT_USER_HOME = Split-Path -Parent $StateDirectory
        & $powerShell -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $setup -VaultPath $vault
        if ($LASTEXITCODE -ne 0) { throw 'setup 실행에 실패했습니다. 위 복원 결과를 확인하세요.' }
    }
    finally { $env:AI_SESSION_KIT_USER_HOME = $previousHome }
    Write-Host "✓ $tag 업데이트 완료. 새 세션부터 적용됩니다."
}
catch {
    [Console]::Error.WriteLine('✗ 업데이트 실패: ' + $_.Exception.Message)
    exit 1
}
finally {
    if (-not [string]::IsNullOrEmpty($work) -and (Test-UpdatePath $StateDirectory -Directory) -and
        (Test-UpdatePath (Split-Path -Parent $work) -Directory) -and (Test-UpdatePath $work -Directory)) {
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    }
}
