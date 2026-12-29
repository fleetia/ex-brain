[CmdletBinding()]
param()

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$powerShellExe = Join-Path $PSHOME 'powershell.exe'
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$skills = @(
    'session-start',
    'session-end',
    'kb-lookup',
    'kb-routing',
    'guided-work',
    'guided-development',
    'guided-debugging',
    'project-run-and-preview',
    'change-verification',
    'humanize-ko',
    'cognitive-rhythm-writing',
    'task-doc-writing',
    'weekly-summary',
    'monthly-summary',
  'quick-todo'
)

function Assert-True {
    param(
        [bool]$Condition,
        [string]$Message
    )

    if (-not $Condition) {
        throw $Message
    }
}

function Join-WrappedStderr {
    param([AllowNull()][string]$Text)

    # Windows PowerShell 5.1 writes a child's stderr to the 2> file as an error
    # record wrapped at the console width, so a long message or path can be split
    # across lines. Joining the lines lets Contains match the original text.
    if ($null -eq $Text) { return '' }
    return ($Text -replace "\r?\n", '')
}

function Invoke-ChildPowerShell {
    param(
        [string]$ScriptPath,
        [string[]]$Arguments = @(),
        [AllowNull()][string]$InputText = $null
    )

    $stderrPath = Join-Path $script:testRoot ('stderr-' + [guid]::NewGuid().ToString('N') + '.txt')
    $nativeArguments = @(
        '-NoLogo',
        '-NoProfile',
        '-NonInteractive',
        '-ExecutionPolicy',
        'Bypass',
        '-File',
        $ScriptPath
    ) + $Arguments

    try {
        $previousErrorActionPreference = $ErrorActionPreference
        try {
            $ErrorActionPreference = 'Continue'
            if ($null -eq $InputText) {
                $stdoutLines = @(& $script:powerShellExe @nativeArguments 2> $stderrPath)
            }
            else {
                $stdoutLines = @($InputText | & $script:powerShellExe @nativeArguments 2> $stderrPath)
            }
            $status = $LASTEXITCODE
        }
        finally {
            $ErrorActionPreference = $previousErrorActionPreference
        }
        $stderr = if (Test-Path -LiteralPath $stderrPath) {
            [System.IO.File]::ReadAllText($stderrPath)
        }
        else {
            ''
        }
        return [pscustomobject]@{
            Status = $status
            Stdout = ($stdoutLines -join "`n")
            Stderr = $stderr
        }
    }
    finally {
        Remove-Item -LiteralPath $stderrPath -Force -ErrorAction SilentlyContinue
    }
}

function Invoke-PowerShellHookCommand {
    param(
        [string]$Command,
        [string]$InputText
    )

    $stderrPath = Join-Path $script:testRoot ('powershell-command-stderr-' + [guid]::NewGuid().ToString('N') + '.txt')
    try {
        $previousErrorActionPreference = $ErrorActionPreference
        try {
            $ErrorActionPreference = 'Continue'
            $stdoutLines = @($InputText | & $script:powerShellExe -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command $Command 2> $stderrPath)
            $status = $LASTEXITCODE
        }
        finally {
            $ErrorActionPreference = $previousErrorActionPreference
        }
        $stderr = if (Test-Path -LiteralPath $stderrPath) {
            [System.IO.File]::ReadAllText($stderrPath)
        }
        else {
            ''
        }
        return [pscustomobject]@{
            Status = $status
            Stdout = ($stdoutLines -join "`n")
            Stderr = $stderr
        }
    }
    finally {
        Remove-Item -LiteralPath $stderrPath -Force -ErrorAction SilentlyContinue
    }
}

function Invoke-WindowsHookCommand {
    param(
        [string]$Command,
        [string]$InputText,
        [string]$WorkingDirectory = ''
    )

    $stderrPath = Join-Path $script:testRoot ('windows-command-stderr-' + [guid]::NewGuid().ToString('N') + '.txt')
    $commandInterpreter = $env:COMSPEC
    if ([string]::IsNullOrWhiteSpace($commandInterpreter)) {
        $commandInterpreter = Join-Path $env:SystemRoot 'System32\cmd.exe'
    }
    $locationChanged = $false
    try {
        if (-not [string]::IsNullOrWhiteSpace($WorkingDirectory)) {
            Push-Location -LiteralPath $WorkingDirectory
            $locationChanged = $true
        }
        $previousErrorActionPreference = $ErrorActionPreference
        try {
            $ErrorActionPreference = 'Continue'
            $stdoutLines = @($InputText | & $commandInterpreter /D /S /C $Command 2> $stderrPath)
            $status = $LASTEXITCODE
        }
        finally {
            $ErrorActionPreference = $previousErrorActionPreference
        }
        $stderr = if (Test-Path -LiteralPath $stderrPath) {
            [System.IO.File]::ReadAllText($stderrPath)
        }
        else {
            ''
        }
        return [pscustomobject]@{
            Status = $status
            Stdout = ($stdoutLines -join "`n")
            Stderr = $stderr
        }
    }
    finally {
        if ($locationChanged) {
            Pop-Location
        }
        Remove-Item -LiteralPath $stderrPath -Force -ErrorAction SilentlyContinue
    }
}

function Write-JsonFile {
    param(
        [string]$Path,
        [object]$Value
    )

    $parent = Split-Path -Parent $Path
    [void](New-Item -ItemType Directory -Path $parent -Force)
    $json = $Value | ConvertTo-Json -Depth 20
    [System.IO.File]::WriteAllText($Path, $json, $script:utf8NoBom)
}

function ConvertTo-CompactJson {
    param([object]$Value)

    return ($Value | ConvertTo-Json -Compress -Depth 20)
}

function Get-HookHandlers {
    param(
        [object]$Config,
        [string]$EventName
    )

    if ($null -eq $Config -or $null -eq $Config.PSObject.Properties['hooks']) {
        return @()
    }
    $hooks = $Config.PSObject.Properties['hooks'].Value
    if ($null -eq $hooks -or $null -eq $hooks.PSObject.Properties[$EventName]) {
        return @()
    }

    $handlers = New-Object 'System.Collections.Generic.List[object]'
    foreach ($group in @($hooks.PSObject.Properties[$EventName].Value)) {
        if ($null -eq $group -or $null -eq $group.PSObject.Properties['hooks']) {
            continue
        }
        foreach ($handler in @($group.PSObject.Properties['hooks'].Value)) {
            if ($null -ne $handler) {
                [void]$handlers.Add($handler)
            }
        }
    }
    return $handlers.ToArray()
}

function Get-OwnedHandlers {
    param(
        [object]$Config,
        [string]$EventName,
        [string]$HookFileName
    )

    return @(Get-HookHandlers -Config $Config -EventName $EventName | Where-Object {
        $null -ne $_.PSObject.Properties['command'] -and
        [string]$_.PSObject.Properties['command'].Value -like ('*' + $HookFileName + '*')
    })
}

function Get-TreeFingerprint {
    param([string]$Root)

    if (-not (Test-Path -LiteralPath $Root -PathType Container)) {
        return ''
    }
    $prefixLength = $Root.TrimEnd('\').Length + 1
    $lines = @(Get-ChildItem -LiteralPath $Root -File -Recurse -Force |
        Sort-Object -Property FullName |
        ForEach-Object {
            $relative = $_.FullName.Substring($prefixLength)
            $hash = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
            '{0}|{1}' -f $relative, $hash
        })
    return ($lines -join "`n")
}

function Assert-JunctionTarget {
    param(
        [string]$Path,
        [string]$ExpectedTarget
    )

    $item = Get-Item -LiteralPath $Path -Force
    Assert-True ($item.LinkType -eq 'Junction') ('directory junction이 아닙니다: ' + $Path)
    $target = @($item.Target)[0]
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$target)) ('junction target을 읽을 수 없습니다: ' + $Path)
    if (-not [System.IO.Path]::IsPathRooted($target)) {
        $target = Join-Path (Split-Path -Parent $Path) $target
    }
    $actual = [System.IO.Path]::GetFullPath($target).TrimEnd('\')
    $expected = [System.IO.Path]::GetFullPath($ExpectedTarget).TrimEnd('\')
    Assert-True ($actual -ieq $expected) ('junction target이 다릅니다: ' + $Path)
}

function Assert-StatefulLegacyUninstall {
    param(
        [string]$Label,
        [string]$StateMarker,
        [string[]]$OwnedSkills
    )

    $fixtureRoot = Join-Path $script:testRoot $Label
    $fixtureHome = Join-Path $fixtureRoot 'User Home'
    $fixtureVault = Join-Path $fixtureRoot 'Vault'
    $fixtureStateDirectory = Join-Path $fixtureHome '.ai-session-kit'
    $fixtureState = Join-Path $fixtureStateDirectory 'install-state'
    $fixtureRuntime = Join-Path $fixtureStateDirectory 'runtime'
    $foreignTarget = Join-Path $fixtureRoot 'foreign-guided-debugging'
    [void](New-Item -ItemType Directory -Path (Join-Path $fixtureRuntime 'skills') -Force)
    [void](New-Item -ItemType Directory -Path $fixtureVault -Force)
    [void](New-Item -ItemType Directory -Path $foreignTarget -Force)
    [System.IO.File]::WriteAllText((Join-Path $foreignTarget 'keep.txt'), 'foreign', $script:utf8NoBom)
    [System.IO.File]::WriteAllText(
        (Join-Path $fixtureRuntime '.ai-session-kit-runtime'),
        "ai-session-kit-runtime-v1`n",
        $script:utf8NoBom
    )
    foreach ($skill in $OwnedSkills) {
        [void](New-Item -ItemType Directory -Path (Join-Path $fixtureRuntime ('skills\' + $skill)) -Force)
    }
    foreach ($root in @((Join-Path $fixtureHome '.claude\skills'), (Join-Path $fixtureHome '.agents\skills'))) {
        [void](New-Item -ItemType Directory -Path $root -Force)
        foreach ($skill in $OwnedSkills) {
            [void](New-Item -ItemType Junction -Path (Join-Path $root $skill) -Target (Join-Path $fixtureRuntime ('skills\' + $skill)))
        }
        [void](New-Item -ItemType Junction -Path (Join-Path $root 'guided-debugging') -Target $foreignTarget)
    }
    $stateLines = @($StateMarker, $fixtureVault)
    if ($StateMarker -eq 'ai-session-kit-state-v2') {
        $stateLines += @('legacy-session-command', 'legacy-pii-command')
    }
    [System.IO.File]::WriteAllText($fixtureState, (($stateLines -join "`n") + "`n"), $script:utf8NoBom)

    $previousHome = $env:AI_SESSION_KIT_USER_HOME
    try {
        $env:AI_SESSION_KIT_USER_HOME = $fixtureHome
        $result = Invoke-ChildPowerShell -ScriptPath $script:uninstallScript
        Assert-True ($result.Status -eq 0) ($StateMarker + ' legacy uninstall 실패: ' + $result.Stderr + $result.Stdout)
    }
    finally {
        $env:AI_SESSION_KIT_USER_HOME = $previousHome
    }
    Assert-True (-not (Test-Path -LiteralPath $fixtureState)) ($StateMarker + ' uninstall이 install-state를 남겼습니다.')
    Assert-True (-not (Test-Path -LiteralPath $fixtureRuntime)) ($StateMarker + ' uninstall이 runtime을 남겼습니다.')
    foreach ($root in @((Join-Path $fixtureHome '.claude\skills'), (Join-Path $fixtureHome '.agents\skills'))) {
        foreach ($skill in $OwnedSkills) {
            $remainingOwnedItem = Get-Item -LiteralPath (Join-Path $root $skill) -Force -ErrorAction SilentlyContinue
            Assert-True ($null -eq $remainingOwnedItem) ($StateMarker + ' uninstall이 owned skill을 남겼습니다: ' + $skill)
        }
        Assert-JunctionTarget -Path (Join-Path $root 'guided-debugging') -ExpectedTarget $foreignTarget
    }
    Assert-True ([System.IO.File]::ReadAllText((Join-Path $foreignTarget 'keep.txt')) -eq 'foreign') 'legacy uninstall이 foreign new-name skill을 변경했습니다.'
}

function Assert-DenyResult {
    param(
        [object]$Result,
        [string]$SensitiveValue,
        [string]$Message
    )

    Assert-True ($Result.Status -eq 0) ($Message + ' (hook status)')
    $parsed = $Result.Stdout | ConvertFrom-Json
    Assert-True ($parsed.hookSpecificOutput.hookEventName -eq 'PreToolUse') ($Message + ' (event)')
    Assert-True ($parsed.hookSpecificOutput.permissionDecision -eq 'deny') ($Message + ' (decision)')
    Assert-True (-not (($Result.Stdout + $Result.Stderr).Contains($SensitiveValue))) ($Message + ' (민감값 노출)')
}

function Assert-WarningResult {
    param(
        [object]$Result,
        [string]$Categories,
        [string[]]$SensitiveValues
    )

    Assert-True ($Result.Status -eq 0) 'PII warning hook status 실패'
    $parsed = $Result.Stdout | ConvertFrom-Json
    Assert-True ((($parsed.PSObject.Properties.Name | Sort-Object) -join ',') -eq 'hookSpecificOutput,systemMessage') 'PII warning 최상위 JSON 필드 실패'
    Assert-True ((($parsed.hookSpecificOutput.PSObject.Properties.Name | Sort-Object) -join ',') -eq 'additionalContext,hookEventName') 'PII warning hook JSON 필드 실패'
    Assert-True ($parsed.hookSpecificOutput.hookEventName -eq 'PreToolUse') 'PII warning event 실패'
    Assert-True ($parsed.systemMessage -eq "기록에 민감정보 후보($Categories)가 있습니다. 값은 출력하지 않았습니다. 업무에 필요한 연락처면 그대로 두어도 되고, 남에게 보여 줄 기록이면 역할명이나 예시값으로 바꾸세요.") 'PII warning 사용자 문구 또는 범주 병합 실패'
    Assert-True ($parsed.hookSpecificOutput.additionalContext -eq "이번 vault 쓰기에 민감정보 후보($Categories)가 있습니다. 쓰기는 진행됩니다. 이 대화에서 같은 범주를 아직 알리지 않았다면 사용자에게 한 번 알리고, 사용자가 원하면 해당 값을 역할명이나 예시값으로 바꾸세요. 이미 알렸다면 다시 알리지 마세요. 값을 대화에 다시 적지 마세요.") 'PII warning AI 문구 또는 범주 병합 실패'
    foreach ($value in $SensitiveValues) {
        Assert-True (-not (($Result.Stdout + $Result.Stderr).Contains($value))) 'PII warning 민감값 노출'
    }
}

function Assert-FailClosedResult {
    param(
        [object]$Result,
        [string]$SensitiveValue,
        [string]$Message
    )

    Assert-True ($Result.Status -eq 2) ($Message + ' (hook status)')
    Assert-True ([string]::IsNullOrWhiteSpace($Result.Stdout)) ($Message + ' (unexpected stdout)')
    Assert-True (-not [string]::IsNullOrWhiteSpace($Result.Stderr)) ($Message + ' (missing blocking stderr)')
    Assert-True (-not (($Result.Stdout + $Result.Stderr).Contains($SensitiveValue))) ($Message + ' (민감값 노출)')
}

$originalSkipUpdate = $env:AI_SESSION_KIT_SKIP_UPDATE_CHECK
$env:AI_SESSION_KIT_SKIP_UPDATE_CHECK = '1'
$originalOverride = $env:AI_SESSION_KIT_USER_HOME
$testRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('ai-session-kit-windows-' + [guid]::NewGuid().ToString('N'))
$setupScript = Join-Path $repoRoot 'setup.ps1'
$uninstallScript = Join-Path $repoRoot 'uninstall.ps1'
$substDrive = $null
$substExecutable = Join-Path $env:SystemRoot 'System32\subst.exe'

try {
    [void](New-Item -ItemType Directory -Path $testRoot)

    foreach ($scriptPath in @(Get-ChildItem -LiteralPath $repoRoot -Filter '*.ps1' -File -Recurse |
        Where-Object { $_.FullName -notlike '*\dist\*' } |
        Select-Object -ExpandProperty FullName)) {
        $tokens = $null
        $parseErrors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile(
            $scriptPath,
            [ref]$tokens,
            [ref]$parseErrors
        )
        Assert-True ($parseErrors.Count -eq 0) ('PowerShell parse 실패: ' + $scriptPath + ' — ' + ($parseErrors -join '; '))
    }

    $userHome = Join-Path $testRoot 'User Home'
    $vaultA = Join-Path $testRoot 'Vault - Work & O''Brien $Money'
    $vaultB = Join-Path $testRoot 'Second Vault'
    $claudeSettings = Join-Path $userHome '.claude\settings.json'
    $codexHooks = Join-Path $userHome '.codex\hooks.json'
    $stateDirectory = Join-Path $userHome '.ai-session-kit'
    $stateFile = Join-Path $stateDirectory 'install-state'
    $runtime = Join-Path $stateDirectory 'runtime'
    $env:AI_SESSION_KIT_USER_HOME = $userHome

    $rejectedHome = Join-Path $testRoot 'Rejected WSL Home'
    $env:AI_SESSION_KIT_USER_HOME = $rejectedHome
    $rejectedWslInstall = Invoke-ChildPowerShell -ScriptPath $setupScript -Arguments @('-VaultPath', '\\wsl.localhost\distro\mnt\c\Vault')
    Assert-True ($rejectedWslInstall.Status -ne 0) 'WSL UNC vault preflight가 성공했습니다.'
    Assert-True (-not [string]::IsNullOrWhiteSpace($rejectedWslInstall.Stderr)) 'WSL UNC vault preflight stderr를 수집하지 못했습니다.'
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $rejectedHome '.ai-session-kit\install-state'))) 'WSL UNC vault preflight 실패가 state를 남겼습니다.'
    $env:AI_SESSION_KIT_USER_HOME = $userHome

    Write-JsonFile -Path $claudeSettings -Value ([ordered]@{
        keep = 'claude-foreign'
        hooks = [ordered]@{
            SessionStart = @([ordered]@{
                matcher = 'startup'
                hooks = @([ordered]@{ type = 'command'; command = 'Write-Output foreign-claude-session' })
            })
            PreToolUse = @([ordered]@{
                matcher = 'Write'
                hooks = @([ordered]@{ type = 'command'; command = 'Write-Output foreign-claude-write' })
            })
        }
    })
    Write-JsonFile -Path $codexHooks -Value ([ordered]@{
        description = 'foreign description'
        hooks = [ordered]@{
            SessionStart = @([ordered]@{
                matcher = 'startup'
                hooks = @([ordered]@{ type = 'command'; command = 'Write-Output foreign-codex-session' })
            })
            PreToolUse = $null
        }
    })

    $install = Invoke-ChildPowerShell -ScriptPath $setupScript -Arguments @('-VaultPath', $vaultA)
    Assert-True ($install.Status -eq 0) ('setup.ps1 실패: ' + $install.Stderr + $install.Stdout)
    Assert-True (Test-Path -LiteralPath $stateFile -PathType Leaf) 'install-state가 없습니다.'
    Assert-True (Test-Path -LiteralPath (Join-Path $runtime 'hooks\session-context.ps1') -PathType Leaf) 'Windows SessionStart hook이 설치되지 않았습니다.'
    Assert-True (Test-Path -LiteralPath (Join-Path $runtime 'hooks\check-pii.ps1') -PathType Leaf) 'Windows PII hook이 설치되지 않았습니다.'
    $stateLines = [System.IO.File]::ReadAllLines($stateFile)
    Assert-True ($stateLines.Length -eq (6 + $skills.Count)) 'install-state 형식이 잘못됐습니다.'
    Assert-True ($stateLines[0] -eq 'ai-session-kit-state-v3') 'install-state marker가 다릅니다.'
    Assert-True ($stateLines[1] -ieq [System.IO.Path]::GetFullPath($vaultA)) 'install-state vault가 다릅니다.'
    Assert-True ($stateLines[4] -eq 'ai-session-kit-owned-skills-v1') 'install-state skill manifest marker가 다릅니다.'
    Assert-True ([int]$stateLines[5] -eq $skills.Count) 'install-state skill manifest 개수가 다릅니다.'
    for ($skillIndex = 0; $skillIndex -lt $skills.Count; $skillIndex += 1) {
        Assert-True ($stateLines[$skillIndex + 6] -eq $skills[$skillIndex]) 'install-state skill manifest 순서가 다릅니다.'
    }
    Assert-True ([System.IO.File]::ReadAllText((Join-Path $runtime '.ai-session-kit-runtime')).Trim() -eq 'ai-session-kit-runtime-v2') 'runtime marker가 다릅니다.'
    $agentsEntry = [System.IO.File]::ReadAllText((Join-Path $vaultA 'AGENTS.md'))
    $claudeEntry = [System.IO.File]::ReadAllText((Join-Path $vaultA 'CLAUDE.md'))
    Assert-True ($agentsEntry.Contains('이 규칙은 대화 응답에만 적용한다.')) 'AGENTS.md에 대화 응답 언어 경계가 없습니다.'
    Assert-True ($claudeEntry.Contains('가장 최근의 의미 있는 사용자 발화 언어')) 'CLAUDE.md에 대화 응답 언어 우선순위가 없습니다.'

    $oldUninstallScript = Join-Path $testRoot 'uninstall-v2-fixture.ps1'
    $oldUninstallContent = @'
$homePath = $env:AI_SESSION_KIT_USER_HOME
$statePath = Join-Path $homePath '.ai-session-kit\install-state'
$marker = [System.IO.File]::ReadAllLines($statePath)[0]
if ($marker -ne 'ai-session-kit-state-v1' -and $marker -ne 'ai-session-kit-state-v2') {
    [Console]::Error.WriteLine('unsupported install state')
    exit 1
}
[System.IO.Directory]::Delete((Join-Path $homePath '.claude\skills\session-start'))
'@
    [System.IO.File]::WriteAllText($oldUninstallScript, $oldUninstallContent, $utf8NoBom)
    $stateBeforeOldUninstall = [System.IO.File]::ReadAllText($stateFile)
    $oldUninstall = Invoke-ChildPowerShell -ScriptPath $oldUninstallScript
    Assert-True ($oldUninstall.Status -ne 0) 'v2 uninstaller가 v3 install-state를 수락했습니다.'
    Assert-True ([System.IO.File]::ReadAllText($stateFile) -ceq $stateBeforeOldUninstall) 'v2 uninstaller가 v3 install-state를 변경했습니다.'
    Assert-JunctionTarget -Path (Join-Path $userHome '.claude\skills\session-start') -ExpectedTarget (Join-Path $runtime 'skills\session-start')

    foreach ($root in @((Join-Path $userHome '.claude\skills'), (Join-Path $userHome '.agents\skills'))) {
        foreach ($skill in $skills) {
            Assert-JunctionTarget -Path (Join-Path $root $skill) -ExpectedTarget (Join-Path $runtime ('skills\' + $skill))
        }
    }

    $claudeConfig = [System.IO.File]::ReadAllText($claudeSettings) | ConvertFrom-Json
    $codexConfig = [System.IO.File]::ReadAllText($codexHooks) | ConvertFrom-Json
    Assert-True ($claudeConfig.keep -eq 'claude-foreign') 'Claude foreign top-level 설정이 사라졌습니다.'
    Assert-True ($codexConfig.description -eq 'foreign description') 'Codex foreign top-level 설정이 사라졌습니다.'
    Assert-True (($codexConfig.hooks.PreToolUse -is [System.Array]) -and $codexConfig.hooks.PreToolUse.Count -eq 1) 'Codex singleton PreToolUse array가 보존되지 않았습니다.'
    Assert-True (@(Get-HookHandlers $claudeConfig 'SessionStart' | Where-Object { $_.command -eq 'Write-Output foreign-claude-session' }).Count -eq 1) 'Claude foreign hook이 사라졌습니다.'
    Assert-True (@(Get-HookHandlers $codexConfig 'SessionStart' | Where-Object { $_.command -eq 'Write-Output foreign-codex-session' }).Count -eq 1) 'Codex foreign hook이 사라졌습니다.'
    $claudeSessionHandlers = @(Get-OwnedHandlers $claudeConfig 'SessionStart' 'session-context.ps1')
    $claudePiiHandlers = @(Get-OwnedHandlers $claudeConfig 'PreToolUse' 'check-pii.ps1')
    $codexSessionHandlers = @(Get-OwnedHandlers $codexConfig 'SessionStart' 'session-context.ps1')
    $codexPiiHandlers = @(Get-OwnedHandlers $codexConfig 'PreToolUse' 'check-pii.ps1')
    Assert-True ($claudeSessionHandlers.Count -eq 1) 'Claude SessionStart owned hook 수가 다릅니다.'
    Assert-True ($claudePiiHandlers.Count -eq 1) 'Claude PreToolUse owned hook 수가 다릅니다.'
    Assert-True ($codexSessionHandlers.Count -eq 1) 'Codex SessionStart owned hook 수가 다릅니다.'
    Assert-True ($codexPiiHandlers.Count -eq 1) 'Codex PreToolUse owned hook 수가 다릅니다.'
    Assert-True ($null -ne $codexSessionHandlers[0].PSObject.Properties['commandWindows']) 'Codex SessionStart commandWindows가 없습니다.'
    Assert-True ($null -ne $codexPiiHandlers[0].PSObject.Properties['commandWindows']) 'Codex PreToolUse commandWindows가 없습니다.'
    Assert-True ([string]$codexSessionHandlers[0].commandWindows -like '*session-context.ps1*') 'Codex SessionStart commandWindows가 PowerShell hook을 가리키지 않습니다.'
    Assert-True ([string]$codexPiiHandlers[0].commandWindows -like '*check-pii.ps1*') 'Codex PreToolUse commandWindows가 PowerShell hook을 가리키지 않습니다.'
    Assert-True ([string]$claudeSessionHandlers[0].shell -eq 'powershell') 'Claude SessionStart shell이 powershell이 아닙니다.'
    Assert-True ([string]$claudePiiHandlers[0].shell -eq 'powershell') 'Claude PreToolUse shell이 powershell이 아닙니다.'

    $taskDirectory = Join-Path $vaultA '00.memory\tasks\in-progress'
    $noteDirectory = Join-Path $vaultA '10.notes'
    [System.IO.File]::WriteAllText((Join-Path $taskDirectory '260819_windows-task.md'), 'task', $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path $noteDirectory 'recent.md'), 'recent', $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path $noteDirectory 'customer-private.person@corp.invalid.md'), 'safe', $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path $noteDirectory 'archived.md'), "---`nstatus: archived`n---", $utf8NoBom)

    $todoDirectory = Join-Path $vaultA '00.memory\tasks\todo'
    [void][IO.Directory]::CreateDirectory($todoDirectory)
    $today = [datetime]::Today
    foreach ($offset in @(-1, 0, 3, 4)) {
        $due = $today.AddDays($offset).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
        [IO.File]::WriteAllText((Join-Path $todoDirectory "hidden-$offset.md"),
            "---`r`nstatus: todo`r`ntitle: INTERNAL_TITLE`r`ndue: $due`r`n---`r`n", $utf8NoBom)
    }
    [IO.File]::WriteAllText((Join-Path $todoDirectory 'legacy.md'), "---`nstatus: todo`n---`ndue: 2000-01-01", $utf8NoBom)
    [IO.File]::WriteAllText((Join-Path $todoDirectory 'done.md'), "---`nstatus: done`ndue: 2000-01-01`n---", $utf8NoBom)
    [IO.File]::WriteAllText((Join-Path $todoDirectory 'invalid.md'), "---`nstatus: todo`ndue: 2001-02-29`n---", $utf8NoBom)

    $sessionFromClaudeCommand = Invoke-PowerShellHookCommand -Command ([string]$claudeSessionHandlers[0].command) -InputText '{}'
    Assert-True ($sessionFromClaudeCommand.Status -eq 0) ('Claude PowerShell hook command 실패: ' + $sessionFromClaudeCommand.Stderr)
    $sessionJson = $sessionFromClaudeCommand.Stdout | ConvertFrom-Json
    $context = [string]$sessionJson.hookSpecificOutput.additionalContext
    Assert-True ($context.Contains('기한 지난 할 일 1개, 3일 안 2개')) 'SessionStart 기한 집계 경계값 오류'
    Assert-True (-not $context.Contains('INTERNAL_TITLE') -and -not $context.Contains('hidden-')) 'SessionStart가 할 일 제목이나 파일명을 노출했습니다.'
    Assert-True ($context.Contains('진행 중 태스크: 1건')) 'SessionStart가 진행 중 task count를 주입하지 않았습니다.'
    Assert-True ($context.Contains('current project를 확인한 뒤 matching task만 조회')) 'SessionStart project 격리 안내가 없습니다.'
    Assert-True (-not $context.Contains('260819_windows-task.md')) 'SessionStart가 project 확인 전에 task filename을 노출했습니다.'
    Assert-True (-not $context.Contains('recent.md')) 'SessionStart가 project 확인 전에 recent filename을 노출했습니다.'
    Assert-True (-not $context.Contains('private.person@corp.invalid')) 'SessionStart가 민감 filename을 노출했습니다.'
    Assert-True (-not $context.Contains('archived.md')) 'SessionStart가 archived 문서를 주입했습니다.'
    Assert-True ($context.Contains('session-end skill의 제안 mode를 대화당 한 번만 적용')) 'SessionStart가 session-end 1회 제안 규칙을 주입하지 않았습니다.'
    Assert-True ($context.Contains('제안에 동의한 뒤에만 기록')) 'SessionStart가 session-end 동의 경계를 주입하지 않았습니다.'
    Assert-True ($context.Contains('상위 지침이 응답 언어를 정하지 않은 경우')) 'SessionStart가 상위 응답 언어 지침의 우선순위를 보존하지 않았습니다.'
    Assert-True ($context.Contains('사용자가 명시적으로 지정한 언어')) 'SessionStart가 명시적 응답 언어 우선 규칙을 주입하지 않았습니다.'
    Assert-True ($context.Contains('가장 최근의 의미 있는 사용자 발화 언어')) 'SessionStart가 최신 사용자 발화 규칙을 주입하지 않았습니다.'
    Assert-True ($context.Contains('최신 발화가 짧거나 code 중심이거나 언어가 혼합되어 모호하면')) 'SessionStart가 기존 대화 언어 유지 규칙을 주입하지 않았습니다.'
    Assert-True ($context.Contains('repo·skill·hook·error message의 언어로 사용자 언어를 추론하지')) 'SessionStart가 언어 추론 금지 규칙을 주입하지 않았습니다.'
    Assert-True ($context.Contains('code·command·path·identifier·frontmatter·인용문은 원문을 보존')) 'SessionStart가 technical text 보존 규칙을 주입하지 않았습니다.'
    Assert-True ($context.Contains('기존 문서를 수정할 때는 번역 요청이 없으면 원래 문서 언어를 유지')) 'SessionStart가 기존 문서 편집 언어 유지 규칙을 주입하지 않았습니다.'
    Assert-True ($context.Contains('문서 내용을 대화에서 요약할 때는 직접 인용만 원문으로 두고 나머지는 결정된 응답 언어로 설명')) 'SessionStart가 기존 문서 요약의 응답 언어 규칙을 주입하지 않았습니다.'
    Assert-True ($context.Contains('이 규칙은 대화 응답에만 적용')) 'SessionStart가 응답 언어 적용 범위를 주입하지 않았습니다.'
    Assert-True ($context.Contains('vault canonical schema heading과 terminal output은 번역하지')) 'SessionStart가 canonical output 번역 금지 규칙을 주입하지 않았습니다.'
    Assert-True ($context.Contains('user-facing question·label·example은 고정 문자열이 아니라 semantic instruction')) 'SessionStart가 user-facing 문구의 semantic 규칙을 주입하지 않았습니다.'

    $sessionFromWindows = Invoke-WindowsHookCommand -Command ([string]$codexSessionHandlers[0].commandWindows) -InputText '{}'
    Assert-True ($sessionFromWindows.Status -eq 0) ('Codex commandWindows 실패: ' + $sessionFromWindows.Stderr)
    $windowsSessionJson = $sessionFromWindows.Stdout | ConvertFrom-Json
    Assert-True ([string]$windowsSessionJson.hookSpecificOutput.additionalContext -like '*진행 중 태스크: 1건*') 'commandWindows가 custom vault task count를 로드하지 못했습니다.'

    $piiHook = Join-Path $runtime 'hooks\check-pii.ps1'
    $secretValue = 'not-for-output-1234567890'
    $outsidePath = Join-Path $testRoot 'outside.md'
    $outsidePayload = ConvertTo-CompactJson ([ordered]@{
        tool_name = 'Write'
        cwd = $testRoot
        tool_input = [ordered]@{ file_path = $outsidePath; content = ('password=' + $secretValue) }
    })
    $outsideResult = Invoke-ChildPowerShell -ScriptPath $piiHook -Arguments @('-VaultPath', $vaultA, '-StateDirectory', $stateDirectory) -InputText $outsidePayload
    $outsideStderr = ([string]$outsideResult.Stderr).Replace($secretValue, '<redacted>').Trim()
    $outsideMessage = "vault 밖 Write를 검사했습니다. status=$($outsideResult.Status); stdoutLength=$(([string]$outsideResult.Stdout).Length); stderr=$outsideStderr"
    Assert-True ($outsideResult.Status -eq 0 -and [string]::IsNullOrWhiteSpace($outsideResult.Stdout)) $outsideMessage

    $emailValue = 'private.person@real-domain.invalid'
    $writePayload = ConvertTo-CompactJson ([ordered]@{
        tool_name = 'Write'
        cwd = $testRoot
        tool_input = [ordered]@{ file_path = (Join-Path $noteDirectory 'private.md'); content = ('api_key=' + $secretValue) }
    })
    $writeResult = Invoke-ChildPowerShell -ScriptPath $piiHook -Arguments @('-VaultPath', $vaultA, '-StateDirectory', $stateDirectory) -InputText $writePayload
    Assert-DenyResult -Result $writeResult -SensitiveValue $secretValue -Message 'Windows Write PII deny 실패'

    $emailPayload = ConvertTo-CompactJson ([ordered]@{
        tool_name = 'Write'
        cwd = $testRoot
        tool_input = [ordered]@{ file_path = (Join-Path $noteDirectory 'email.md'); content = $emailValue }
    })
    $emailResult = Invoke-ChildPowerShell -ScriptPath $piiHook -Arguments @('-VaultPath', $vaultA, '-StateDirectory', $stateDirectory) -InputText $emailPayload
    Assert-WarningResult -Result $emailResult -Categories 'EMAIL' -SensitiveValues @($emailValue)

    $mixedSecretPayload = ConvertTo-CompactJson ([ordered]@{
        tool_name = 'Write'
        cwd = $testRoot
        tool_input = [ordered]@{ file_path = (Join-Path $noteDirectory 'mixed-secret.md'); content = ($emailValue + ' api_key=' + $secretValue) }
    })
    $mixedSecretResult = Invoke-ChildPowerShell -ScriptPath $piiHook -Arguments @('-VaultPath', $vaultA, '-StateDirectory', $stateDirectory) -InputText $mixedSecretPayload
    Assert-DenyResult -Result $mixedSecretResult -SensitiveValue $secretValue -Message 'EMAIL과 SECRET 혼합 deny 실패'
    Assert-True (($mixedSecretResult.Stdout | ConvertFrom-Json).hookSpecificOutput.permissionDecisionReason.Contains('EMAIL, SECRET')) 'mixed deny 전체 범주 누락'
    Assert-True (-not (($mixedSecretResult.Stdout + $mixedSecretResult.Stderr).Contains($emailValue))) 'mixed deny email 노출'

    $categoryCases = @(
        @{ Category = 'RRN'; Value = '900101-1234567' }
        @{ Category = 'RRN'; Value = '900101-8234567' }
        @{ Category = 'RRN'; Value = '901231-1234567' }
        @{ Category = 'CARD'; Value = '4111-1111-1111-1111' }
        @{ Category = 'CARD'; Value = '5555 5555 5555 4444' }
        @{ Category = 'CARD'; Value = '1234 4111 1111 1111 1111' }
        @{ Category = 'CARD'; Value = '1234-4111-1111-1111-1111' }
        @{ Category = 'CARD'; Value = 'xxxx XXXX **** 4111 1111 1111 1111' }
        @{ Category = 'DSN'; Value = 'postgres://db.corp.invalid/data' }
        @{ Category = 'PHONE'; Value = '02-9876-5432' }
        @{ Category = 'IP'; Value = '203.0.113.42' }
        @{ Category = 'PASS'; Value = '4111-1111-1111-1112 4111 1111 1111 1112' }
        @{ Category = 'PASS'; Value = '1234 4111 1111 1111 1112' }
        @{ Category = 'PASS'; Value = '1234-4111-1111-1111-1112' }
        @{ Category = 'PASS'; Value = '1234 4111 xxxx XXXX 1111' }
        @{ Category = 'PASS'; Value = '0000-0000-0000-0000 4111-xxxx-XXXX-1111' }
        @{ Category = 'PASS'; Value = '000000-0000000 900101-xxxxxxx 900101-XXXXXXX 900101-1******' }
        @{ Category = 'PASS'; Value = '900101-0234567 900101-9234567' }
        @{ Category = 'PASS'; Value = '901301-1234567 900001-1234567 900100-1234567 900132-1234567' }
        @{ Category = 'PASS'; Value = 'test@example.com noreply@corp.invalid 010-0000-0000 02-1234-5678 192.168.1.1' }
    )
    foreach ($case in $categoryCases) {
        $categoryPayload = ConvertTo-CompactJson ([ordered]@{
            tool_name = 'Write'
            cwd = $testRoot
            tool_input = [ordered]@{ file_path = (Join-Path $noteDirectory 'category.md'); content = $case.Value }
        })
        $categoryResult = Invoke-ChildPowerShell -ScriptPath $piiHook -Arguments @('-VaultPath', $vaultA, '-StateDirectory', $stateDirectory) -InputText $categoryPayload
        if ($case.Category -eq 'PASS') {
            Assert-True ($categoryResult.Status -eq 0 -and [string]::IsNullOrWhiteSpace($categoryResult.Stdout)) '예시값 또는 Luhn 무효 값에서 출력 발생'
        }
        elseif ($case.Category -in @('PHONE', 'IP')) {
            Assert-WarningResult -Result $categoryResult -Categories $case.Category -SensitiveValues @($case.Value)
        }
        else {
            Assert-DenyResult -Result $categoryResult -SensitiveValue $case.Value -Message ($case.Category + ' deny 실패')
            Assert-True (($categoryResult.Stdout | ConvertFrom-Json).hookSpecificOutput.permissionDecisionReason.Contains('(' + $case.Category + ')')) 'deny 범주 불일치'
        }
    }

    $phoneValue = '02-9876-5432'
    $ipValue = '203.0.113.42'
    $warningPath = Join-Path $noteDirectory ($emailValue + '.md')
    $warningPayload = ConvertTo-CompactJson ([ordered]@{
        tool_name = 'Write'
        cwd = $testRoot
        tool_input = [ordered]@{ file_path = $warningPath; content = ($emailValue + ' ' + $phoneValue) }
    })
    $warningResult = Invoke-ChildPowerShell -ScriptPath $piiHook -Arguments @('-VaultPath', $vaultA, '-StateDirectory', $stateDirectory) -InputText $warningPayload
    Assert-WarningResult -Result $warningResult -Categories 'EMAIL, PHONE' -SensitiveValues @($emailValue, $phoneValue)

    [System.IO.File]::WriteAllText($warningPath, "contact=$phoneValue`r`naddress=placeholder`r`n", $utf8NoBom)
    $warningEditPayload = ConvertTo-CompactJson ([ordered]@{
        tool_name = 'Edit'
        cwd = $testRoot
        tool_input = [ordered]@{ file_path = $warningPath; old_string = 'placeholder'; new_string = $ipValue }
    })
    $warningEditResult = Invoke-ChildPowerShell -ScriptPath $piiHook -Arguments @('-VaultPath', $vaultA, '-StateDirectory', $stateDirectory) -InputText $warningEditPayload
    Assert-WarningResult -Result $warningEditResult -Categories 'EMAIL, PHONE, IP' -SensitiveValues @($emailValue, $phoneValue, $ipValue)

    $warningPatch = "*** Begin Patch`n*** Add File: $warningPath`n+$phoneValue`n*** Add File: 10.notes/address.md`n+$emailValue $ipValue`n*** End Patch"
    $warningPatchPayload = ConvertTo-CompactJson ([ordered]@{
        tool_name = 'apply_patch'
        cwd = $vaultA
        tool_input = [ordered]@{ command = $warningPatch }
    })
    $warningPatchResult = Invoke-ChildPowerShell -ScriptPath $piiHook -Arguments @('-VaultPath', $vaultA, '-StateDirectory', $stateDirectory) -InputText $warningPatchPayload
    Assert-WarningResult -Result $warningPatchResult -Categories 'EMAIL, PHONE, IP' -SensitiveValues @($emailValue, $phoneValue, $ipValue)

    $registeredSafePayload = ConvertTo-CompactJson ([ordered]@{
        tool_name = 'Write'
        cwd = $testRoot
        tool_input = [ordered]@{ file_path = (Join-Path $noteDirectory 'registered-safe.md'); content = 'safe content' }
    })
    $originalHookVault = $env:KB_VAULT
    $originalHookState = $env:AI_SESSION_KIT_STATE_DIR
    $staleVault = Join-Path $testRoot 'Stale Environment Vault'
    $staleState = Join-Path $testRoot 'Stale Environment State'
    [void](New-Item -ItemType Directory -Path $staleVault -Force)
    [void](New-Item -ItemType Directory -Path $staleState -Force)
    [System.IO.File]::WriteAllLines(
        (Join-Path $staleState 'install-state'),
        [string[]]@('ai-session-kit-state-v2', $staleVault, 'stale-session-command', 'stale-pii-command'),
        $utf8NoBom
    )
    $env:KB_VAULT = $staleVault
    $env:AI_SESSION_KIT_STATE_DIR = $staleState
    try {
        $staleEnvironmentSession = Invoke-WindowsHookCommand -Command ([string]$codexSessionHandlers[0].commandWindows) -InputText '{}'
        Assert-True ($staleEnvironmentSession.Status -eq 0) ('stale env SessionStart commandWindows 실패: ' + $staleEnvironmentSession.Stderr)
        $staleEnvironmentContext = [string](($staleEnvironmentSession.Stdout | ConvertFrom-Json).hookSpecificOutput.additionalContext)
        Assert-True ($staleEnvironmentContext.Contains('진행 중 태스크: 1건')) 'explicit installed state가 stale SessionStart env보다 우선되지 않았습니다.'

        $claudeSafeResult = Invoke-PowerShellHookCommand -Command ([string]$claudePiiHandlers[0].command) -InputText $registeredSafePayload
        Assert-True ($claudeSafeResult.Status -eq 0 -and [string]::IsNullOrWhiteSpace($claudeSafeResult.Stdout)) 'Claude registered PII command safe allow 실패'
        $claudeDenyResult = Invoke-PowerShellHookCommand -Command ([string]$claudePiiHandlers[0].command) -InputText $writePayload
        Assert-DenyResult -Result $claudeDenyResult -SensitiveValue $secretValue -Message 'Claude registered PII command deny 실패'

        $codexSafeResult = Invoke-WindowsHookCommand -Command ([string]$codexPiiHandlers[0].commandWindows) -InputText $registeredSafePayload
        Assert-True ($codexSafeResult.Status -eq 0 -and [string]::IsNullOrWhiteSpace($codexSafeResult.Stdout)) 'Codex commandWindows PII safe allow 실패'
        $codexDenyResult = Invoke-WindowsHookCommand -Command ([string]$codexPiiHandlers[0].commandWindows) -InputText $writePayload
        Assert-DenyResult -Result $codexDenyResult -SensitiveValue $secretValue -Message 'Codex commandWindows PII deny 실패'

        $maliciousWorkingDirectory = Join-Path $testRoot 'malicious-command-cwd'
        [void](New-Item -ItemType Directory -Path $maliciousWorkingDirectory -Force)
        Copy-Item -LiteralPath (Join-Path $env:SystemRoot 'System32\where.exe') -Destination (Join-Path $maliciousWorkingDirectory 'powershell.exe')
        $codexMaliciousCwdResult = Invoke-WindowsHookCommand -Command ([string]$codexPiiHandlers[0].commandWindows) -InputText $writePayload -WorkingDirectory $maliciousWorkingDirectory
        Assert-DenyResult -Result $codexMaliciousCwdResult -SensitiveValue $secretValue -Message 'Codex commandWindows executable shadowing 방어 실패'
    }
    finally {
        $env:KB_VAULT = $originalHookVault
        $env:AI_SESSION_KIT_STATE_DIR = $originalHookState
    }

    $oversizedMarker = 'oversized-value-must-not-be-output'
    $oversizedPayload = ConvertTo-CompactJson ([ordered]@{
        tool_name = 'Write'
        cwd = $testRoot
        tool_input = [ordered]@{
            file_path = (Join-Path $noteDirectory 'oversized.md')
            content = (('x' * 5242881) + $oversizedMarker)
        }
    })
    $oversizedResult = Invoke-WindowsHookCommand -Command ([string]$codexPiiHandlers[0].commandWindows) -InputText $oversizedPayload
    Assert-FailClosedResult -Result $oversizedResult -SensitiveValue $oversizedMarker -Message 'registered commandWindows oversized Write fail-closed 실패'
    $oversizedPayload = $null

    $lineBombMarker = 'line-bomb-value-must-not-be-output'
    $lineBombPatch = "*** Begin Patch`n*** Add File: 10.notes/line-bomb.md`n" + ("+`n" * 20001) + "+password=$lineBombMarker`n*** End Patch"
    $lineBombPayload = ConvertTo-CompactJson ([ordered]@{
        tool_name = 'apply_patch'
        cwd = $vaultA
        tool_input = [ordered]@{ command = $lineBombPatch }
    })
    $lineBombStopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    $lineBombResult = Invoke-WindowsHookCommand -Command ([string]$codexPiiHandlers[0].commandWindows) -InputText $lineBombPayload
    $lineBombStopwatch.Stop()
    Assert-FailClosedResult -Result $lineBombResult -SensitiveValue $lineBombMarker -Message 'registered commandWindows apply_patch line bomb fail-closed 실패'
    Assert-True ($lineBombStopwatch.Elapsed.TotalSeconds -lt 8) 'apply_patch line bomb 차단이 Codex timeout에 너무 가깝습니다.'
    $lineBombPatch = $null
    $lineBombPayload = $null

    foreach ($letter in @('Z', 'Y', 'X', 'W', 'V')) {
        $candidateDrive = $letter + ':'
        if (-not [System.IO.Directory]::Exists($candidateDrive + '\')) {
            & $substExecutable $candidateDrive $vaultA | Out-Null
            if ($LASTEXITCODE -eq 0) {
                $substDrive = $candidateDrive
                break
            }
        }
    }
    Assert-True (-not [string]::IsNullOrWhiteSpace($substDrive)) 'subst 테스트 drive를 만들지 못했습니다.'
    try {
        $substPayload = ConvertTo-CompactJson ([ordered]@{
            tool_name = 'Write'
            cwd = $testRoot
            tool_input = [ordered]@{
                file_path = (Join-Path ($substDrive + '\') '10.notes\subst-alias.md')
                content = ('secret=' + $secretValue)
            }
        })
        $claudeSubstResult = Invoke-PowerShellHookCommand -Command ([string]$claudePiiHandlers[0].command) -InputText $substPayload
        Assert-DenyResult -Result $claudeSubstResult -SensitiveValue $secretValue -Message 'Claude command subst vault alias deny 실패'
        $codexSubstResult = Invoke-WindowsHookCommand -Command ([string]$codexPiiHandlers[0].commandWindows) -InputText $substPayload
        Assert-DenyResult -Result $codexSubstResult -SensitiveValue $secretValue -Message 'Codex commandWindows subst vault alias deny 실패'
    }
    finally {
        & $substExecutable $substDrive /D | Out-Null
        if ($LASTEXITCODE -eq 0) {
            $substDrive = $null
        }
        else {
            throw 'subst test drive를 해제하지 못했습니다.'
        }
    }

    $vaultFullPath = [System.IO.Path]::GetFullPath($vaultA)
    $vaultDriveRoot = [System.IO.Path]::GetPathRoot($vaultFullPath)
    if ($vaultDriveRoot -match '^[A-Za-z]:\\$') {
        $loopbackVault = '\\localhost\' + $vaultDriveRoot.Substring(0, 1) + '$\' + $vaultFullPath.Substring($vaultDriveRoot.Length)
        if ([System.IO.Directory]::Exists($loopbackVault)) {
            $loopbackPayload = ConvertTo-CompactJson ([ordered]@{
                tool_name = 'Write'
                cwd = $testRoot
                tool_input = [ordered]@{
                    file_path = (Join-Path $loopbackVault '10.notes\loopback-alias.md')
                    content = ('secret=' + $secretValue)
                }
            })
            $loopbackResult = Invoke-WindowsHookCommand -Command ([string]$codexPiiHandlers[0].commandWindows) -InputText $loopbackPayload
            Assert-FailClosedResult -Result $loopbackResult -SensitiveValue $secretValue -Message 'localhost UNC vault alias fail-closed 실패'
        }
    }

    $mixedPayload = ConvertTo-CompactJson ([ordered]@{
        tool_name = 'Write'
        cwd = $testRoot
        tool_input = [ordered]@{ file_path = (Join-Path $noteDirectory 'mixed.md'); content = ('test@example.com and ' + $emailValue) }
    })
    Assert-WarningResult -Result (Invoke-ChildPowerShell -ScriptPath $piiHook -Arguments @('-VaultPath', $vaultA, '-StateDirectory', $stateDirectory) -InputText $mixedPayload) -Categories 'EMAIL' -SensitiveValues @($emailValue)

    foreach ($targetPath in @((Join-Path $noteDirectory 'private.pdf'), (Join-Path $vaultA '_kit\private.md'))) {
        $payload = ConvertTo-CompactJson ([ordered]@{
            tool_name = 'Write'
            cwd = $testRoot
            tool_input = [ordered]@{ file_path = $targetPath; content = ('secret=' + $secretValue) }
        })
        Assert-DenyResult -Result (Invoke-ChildPowerShell -ScriptPath $piiHook -Arguments @('-VaultPath', $vaultA, '-StateDirectory', $stateDirectory) -InputText $payload) -SensitiveValue $secretValue -Message 'extension/_kit deny 실패'
    }

    $sensitiveName = Join-Path $noteDirectory ('api_key=' + $secretValue + '.md')
    $namePayload = ConvertTo-CompactJson ([ordered]@{
        tool_name = 'Write'
        cwd = $testRoot
        tool_input = [ordered]@{ file_path = $sensitiveName; content = $emailValue }
    })
    $nameResult = Invoke-ChildPowerShell -ScriptPath $piiHook -Arguments @('-VaultPath', $vaultA, '-StateDirectory', $stateDirectory) -InputText $namePayload
    Assert-DenyResult -Result $nameResult -SensitiveValue $secretValue -Message 'filename PII deny 실패'
    Assert-True (($nameResult.Stdout | ConvertFrom-Json).hookSpecificOutput.permissionDecisionReason.Contains('SECRET, EMAIL')) 'filename deny 전체 범주 누락'
    Assert-True (-not (($nameResult.Stdout + $nameResult.Stderr).Contains($emailValue))) 'filename deny email 노출'

    $editPath = Join-Path $noteDirectory 'edit.md'
    [System.IO.File]::WriteAllText($editPath, "api_key=placeholder`r`n", $utf8NoBom)
    $editPayload = ConvertTo-CompactJson ([ordered]@{
        tool_name = 'Edit'
        cwd = $testRoot
        tool_input = [ordered]@{
            file_path = $editPath
            old_string = 'placeholder'
            new_string = $secretValue
            replace_all = $false
        }
    })
    Assert-DenyResult -Result (Invoke-ChildPowerShell -ScriptPath $piiHook -Arguments @('-VaultPath', $vaultA, '-StateDirectory', $stateDirectory) -InputText $editPayload) -SensitiveValue $secretValue -Message 'Edit prospective deny 실패'

    $nulPath = Join-Path $noteDirectory 'edit-nul.md'
    [System.IO.File]::WriteAllBytes($nulPath, [byte[]](110, 111, 116, 101, 61, 0, 120, 10, 97, 112, 105, 95, 107, 101, 121, 61, 112, 108, 97, 99, 101, 104, 111, 108, 100, 101, 114, 10))
    $nulPayload = ConvertTo-CompactJson ([ordered]@{
        tool_name = 'Edit'
        cwd = $testRoot
        tool_input = [ordered]@{ file_path = $nulPath; old_string = 'placeholder'; new_string = $secretValue; replace_all = $false }
    })
    $nulResult = Invoke-ChildPowerShell -ScriptPath $piiHook -Arguments @('-VaultPath', $vaultA, '-StateDirectory', $stateDirectory) -InputText $nulPayload
    Assert-FailClosedResult -Result $nulResult -SensitiveValue $secretValue -Message 'NUL Edit source fail-closed 실패'

    $outsideDirectory = Join-Path $testRoot 'outside-directory'
    [void](New-Item -ItemType Directory -Path $outsideDirectory)
    $escapeJunction = Join-Path $noteDirectory 'escape'
    [void](New-Item -ItemType Junction -Path $escapeJunction -Target $outsideDirectory)
    $escapePayload = ConvertTo-CompactJson ([ordered]@{
        tool_name = 'Write'
        cwd = $testRoot
        tool_input = [ordered]@{ file_path = (Join-Path $escapeJunction 'private.md'); content = ('secret=' + $secretValue) }
    })
    $escapeResult = Invoke-ChildPowerShell -ScriptPath $piiHook -Arguments @('-VaultPath', $vaultA, '-StateDirectory', $stateDirectory) -InputText $escapePayload
    Assert-FailClosedResult -Result $escapeResult -SensitiveValue $secretValue -Message 'vault 내부 junction escape fail-closed 실패'

    $vaultAlias = Join-Path $testRoot 'vault-alias'
    [void](New-Item -ItemType Junction -Path $vaultAlias -Target $noteDirectory)
    $aliasPayload = ConvertTo-CompactJson ([ordered]@{
        tool_name = 'Write'
        cwd = $testRoot
        tool_input = [ordered]@{ file_path = (Join-Path $vaultAlias 'alias.md'); content = ('secret=' + $secretValue) }
    })
    $aliasResult = Invoke-ChildPowerShell -ScriptPath $piiHook -Arguments @('-VaultPath', $vaultA, '-StateDirectory', $stateDirectory) -InputText $aliasPayload
    Assert-DenyResult -Result $aliasResult -SensitiveValue $secretValue -Message 'vault 외부 junction alias deny 실패'

    $hardLinkVaultPath = Join-Path $noteDirectory 'hardlink-source.md'
    $hardLinkOutsidePath = Join-Path $testRoot 'hardlink-alias.md'
    [System.IO.File]::WriteAllText($hardLinkVaultPath, 'placeholder', $utf8NoBom)
    [void](New-Item -ItemType HardLink -Path $hardLinkOutsidePath -Target $hardLinkVaultPath)
    $hardLinkWritePayload = ConvertTo-CompactJson ([ordered]@{
        tool_name = 'Write'
        cwd = $testRoot
        tool_input = [ordered]@{ file_path = $hardLinkOutsidePath; content = ('secret=' + $secretValue) }
    })
    $hardLinkWriteResult = Invoke-WindowsHookCommand -Command ([string]$codexPiiHandlers[0].commandWindows) -InputText $hardLinkWritePayload
    Assert-FailClosedResult -Result $hardLinkWriteResult -SensitiveValue $secretValue -Message 'outside hard link Write fail-closed 실패'

    $hardLinkEditPayload = ConvertTo-CompactJson ([ordered]@{
        tool_name = 'Edit'
        cwd = $testRoot
        tool_input = [ordered]@{
            file_path = $hardLinkOutsidePath
            old_string = 'placeholder'
            new_string = $secretValue
            replace_all = $false
        }
    })
    $hardLinkEditResult = Invoke-PowerShellHookCommand -Command ([string]$claudePiiHandlers[0].command) -InputText $hardLinkEditPayload
    Assert-FailClosedResult -Result $hardLinkEditResult -SensitiveValue $secretValue -Message 'outside hard link Edit fail-closed 실패'
    Assert-True ([System.IO.File]::ReadAllText($hardLinkVaultPath) -ceq 'placeholder') 'hard link hook 검사 후 vault 원본이 바뀌었습니다.'

    $expansionPath = Join-Path $noteDirectory 'replace-all-expansion.md'
    [System.IO.File]::WriteAllText($expansionPath, ('a' * (5242880 - 1024)), $utf8NoBom)
    $expansionMarker = 'replace-all-value-must-not-be-output'
    $expansionPayload = ConvertTo-CompactJson ([ordered]@{
        tool_name = 'Edit'
        cwd = $testRoot
        tool_input = [ordered]@{
            file_path = $expansionPath
            old_string = 'a'
            new_string = ('password=' + $expansionMarker)
            replace_all = $true
        }
    })
    $expansionStopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    $expansionResult = Invoke-WindowsHookCommand -Command ([string]$codexPiiHandlers[0].commandWindows) -InputText $expansionPayload
    $expansionStopwatch.Stop()
    Assert-FailClosedResult -Result $expansionResult -SensitiveValue $expansionMarker -Message 'replace_all expansion fail-closed 실패'
    Assert-True ($expansionStopwatch.Elapsed.TotalSeconds -lt 8) 'replace_all expansion 차단이 Codex timeout에 너무 가깝습니다.'

    $patchText = "*** Begin Patch`n*** Add File: 10.notes/new-private.md`n+secret=$secretValue`n*** End Patch"
    $patchPayload = ConvertTo-CompactJson ([ordered]@{
        tool_name = 'apply_patch'
        cwd = $vaultA
        tool_input = [ordered]@{ command = $patchText }
    })
    $patchResult = Invoke-ChildPowerShell -ScriptPath $piiHook -Arguments @('-VaultPath', $vaultA, '-StateDirectory', $stateDirectory) -InputText $patchPayload
    Assert-DenyResult -Result $patchResult -SensitiveValue $secretValue -Message 'apply_patch deny 실패'

    $unknownPayload = ConvertTo-CompactJson ([ordered]@{ tool_name = 'FutureWrite'; cwd = $testRoot; tool_input = [ordered]@{} })
    $unknownResult = Invoke-ChildPowerShell -ScriptPath $piiHook -Arguments @('-VaultPath', $vaultA, '-StateDirectory', $stateDirectory) -InputText $unknownPayload
    Assert-FailClosedResult -Result $unknownResult -SensitiveValue 'FutureWrite' -Message 'unknown tool fail-closed 실패'

    [System.IO.File]::AppendAllText($codexHooks, [Environment]::NewLine, $utf8NoBom)
    $stateBeforeFailure = [System.IO.File]::ReadAllText($stateFile)
    $runtimeBeforeFailure = Get-TreeFingerprint $runtime
    $claudeBeforeFailure = [System.IO.File]::ReadAllText($claudeSettings)
    $codexBeforeFailure = [System.IO.File]::ReadAllText($codexHooks)
    $configLock = [System.IO.File]::Open($codexHooks, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
    try {
        $failedMove = Invoke-ChildPowerShell -ScriptPath $setupScript -Arguments @('-VaultPath', $vaultB)
        Assert-True ($failedMove.Status -ne 0) 'locked Codex config에서 setup migration이 성공했습니다.'
    }
    finally {
        $configLock.Dispose()
    }
    Assert-True ([System.IO.File]::ReadAllText($stateFile) -ceq $stateBeforeFailure) '실패한 migration이 install-state를 바꿨습니다.'
    Assert-True ((Get-TreeFingerprint $runtime) -ceq $runtimeBeforeFailure) '실패한 migration이 runtime을 바꿨습니다.'
    Assert-True ([System.IO.File]::ReadAllText($claudeSettings) -ceq $claudeBeforeFailure) '실패한 migration이 Claude config를 바꿨습니다.'
    Assert-True ([System.IO.File]::ReadAllText($codexHooks) -ceq $codexBeforeFailure) '실패한 migration이 Codex config를 바꿨습니다.'

    $moveInstall = Invoke-ChildPowerShell -ScriptPath $setupScript -Arguments @('-VaultPath', $vaultB)
    Assert-True ($moveInstall.Status -eq 0) ('vault migration 실패: ' + $moveInstall.Stderr + $moveInstall.Stdout)
    $rerun = Invoke-ChildPowerShell -ScriptPath $setupScript -Arguments @('-VaultPath', $vaultB)
    Assert-True ($rerun.Status -eq 0) ('idempotent setup 실패: ' + $rerun.Stderr + $rerun.Stdout)
    $rerunClaude = [System.IO.File]::ReadAllText($claudeSettings) | ConvertFrom-Json
    $rerunCodex = [System.IO.File]::ReadAllText($codexHooks) | ConvertFrom-Json
    Assert-True (@(Get-OwnedHandlers $rerunClaude 'SessionStart' 'session-context.ps1').Count -eq 1) 'rerun이 Claude hook을 중복 등록했습니다.'
    Assert-True (@(Get-OwnedHandlers $rerunCodex 'SessionStart' 'session-context.ps1').Count -eq 1) 'rerun이 Codex hook을 중복 등록했습니다.'

    $stateBeforeRuntimeLockFailure = [System.IO.File]::ReadAllText($stateFile)
    $runtimeBeforeRuntimeLockFailure = Get-TreeFingerprint $runtime
    $claudeBeforeRuntimeLockFailure = [System.IO.File]::ReadAllText($claudeSettings)
    $codexBeforeRuntimeLockFailure = [System.IO.File]::ReadAllText($codexHooks)
    $runtimeLockPath = Join-Path $runtime 'hooks\check-pii.ps1'
    $runtimeLock = [System.IO.File]::Open(
        $runtimeLockPath,
        [System.IO.FileMode]::Open,
        [System.IO.FileAccess]::Read,
        [System.IO.FileShare]::Read
    )
    try {
        $runtimeLockedUninstall = Invoke-ChildPowerShell -ScriptPath $uninstallScript
        Assert-True ($runtimeLockedUninstall.Status -ne 0) 'locked runtime file에서 uninstall이 성공했습니다.'
    }
    finally {
        $runtimeLock.Dispose()
    }
    Assert-True ([System.IO.File]::ReadAllText($stateFile) -ceq $stateBeforeRuntimeLockFailure) 'runtime lock uninstall 실패가 install-state를 바꿘습니다.'
    Assert-True ((Get-TreeFingerprint $runtime) -ceq $runtimeBeforeRuntimeLockFailure) 'runtime lock uninstall 실패가 runtime을 바꿘습니다.'
    Assert-True ([System.IO.File]::ReadAllText($claudeSettings) -ceq $claudeBeforeRuntimeLockFailure) 'runtime lock uninstall 실패가 Claude config를 바꿘습니다.'
    Assert-True ([System.IO.File]::ReadAllText($codexHooks) -ceq $codexBeforeRuntimeLockFailure) 'runtime lock uninstall 실패가 Codex config를 바꿘습니다.'

    $stateBeforeUninstallFailure = [System.IO.File]::ReadAllText($stateFile)
    $runtimeBeforeUninstallFailure = Get-TreeFingerprint $runtime
    $claudeBeforeUninstallFailure = [System.IO.File]::ReadAllText($claudeSettings)
    $codexBeforeUninstallFailure = [System.IO.File]::ReadAllText($codexHooks)
    $configLock = [System.IO.File]::Open($codexHooks, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
    try {
        $failedUninstall = Invoke-ChildPowerShell -ScriptPath $uninstallScript
        Assert-True ($failedUninstall.Status -ne 0) 'locked Codex config에서 uninstall이 성공했습니다.'
    }
    finally {
        $configLock.Dispose()
    }
    Assert-True ([System.IO.File]::ReadAllText($stateFile) -ceq $stateBeforeUninstallFailure) '실패한 uninstall이 install-state를 바꿨습니다.'
    Assert-True ((Get-TreeFingerprint $runtime) -ceq $runtimeBeforeUninstallFailure) '실패한 uninstall이 runtime을 바꿨습니다.'
    Assert-True ([System.IO.File]::ReadAllText($claudeSettings) -ceq $claudeBeforeUninstallFailure) '실패한 uninstall이 Claude config를 바꿨습니다.'
    Assert-True ([System.IO.File]::ReadAllText($codexHooks) -ceq $codexBeforeUninstallFailure) '실패한 uninstall이 Codex config를 바꿨습니다.'

    $uninstall = Invoke-ChildPowerShell -ScriptPath $uninstallScript
    Assert-True ($uninstall.Status -eq 0) ('uninstall.ps1 실패: ' + $uninstall.Stderr + $uninstall.Stdout)
    Assert-True (-not (Test-Path -LiteralPath $stateFile)) 'uninstall이 install-state를 남겼습니다.'
    Assert-True (-not (Test-Path -LiteralPath $runtime)) 'uninstall이 runtime을 남겼습니다.'
    Assert-True (Test-Path -LiteralPath $vaultB -PathType Container) 'uninstall이 vault를 지웠습니다.'
    foreach ($root in @((Join-Path $userHome '.claude\skills'), (Join-Path $userHome '.agents\skills'))) {
        foreach ($skill in $skills) {
            Assert-True (-not (Test-Path -LiteralPath (Join-Path $root $skill))) 'uninstall이 owned junction을 남겼습니다.'
        }
    }
    $afterClaude = [System.IO.File]::ReadAllText($claudeSettings) | ConvertFrom-Json
    $afterCodex = [System.IO.File]::ReadAllText($codexHooks) | ConvertFrom-Json
    Assert-True (@(Get-HookHandlers $afterClaude 'SessionStart' | Where-Object { $_.command -eq 'Write-Output foreign-claude-session' }).Count -eq 1) 'uninstall이 Claude foreign hook을 지웠습니다.'
    Assert-True (@(Get-HookHandlers $afterCodex 'SessionStart' | Where-Object { $_.command -eq 'Write-Output foreign-codex-session' }).Count -eq 1) 'uninstall이 Codex foreign hook을 지웠습니다.'
    Assert-True (@(Get-OwnedHandlers $afterClaude 'SessionStart' 'session-context.ps1').Count -eq 0) 'uninstall이 Claude owned hook을 남겼습니다.'
    Assert-True (@(Get-OwnedHandlers $afterCodex 'SessionStart' 'session-context.ps1').Count -eq 0) 'uninstall이 Codex owned hook을 남겼습니다.'

    Assert-StatefulLegacyUninstall -Label 'State v1 uninstall' -StateMarker 'ai-session-kit-state-v1' -OwnedSkills @(
        'session-start', 'session-end', 'kb-lookup', 'kb-routing'
    )
    $legacyV2Skills = @(
        'session-start',
        'session-end',
        'kb-lookup',
        'kb-routing',
        'humanize-ko',
        'cognitive-rhythm-writing',
        'task-doc-writing',
        'weekly-summary',
        'monthly-summary'
    )
    Assert-StatefulLegacyUninstall -Label 'State v2 uninstall' -StateMarker 'ai-session-kit-state-v2' -OwnedSkills $legacyV2Skills

    foreach ($count in @(14, 15)) {
        $fixture = Join-Path $testRoot "Quick Upgrade $count"
        $env:AI_SESSION_KIT_USER_HOME = Join-Path $fixture 'home'
        $fixtureVault = Join-Path $fixture 'vault'
        $initial = Invoke-ChildPowerShell -ScriptPath $setupScript -Arguments @('-VaultPath', $fixtureVault)
        Assert-True ($initial.Status -eq 0) ('quick fixture setup failed: ' + $initial.Stderr)
        $fixtureState = Join-Path $env:AI_SESSION_KIT_USER_HOME '.ai-session-kit\install-state'
        $runtime = Join-Path $env:AI_SESSION_KIT_USER_HOME '.ai-session-kit\runtime'
        $manifest = @([System.IO.File]::ReadAllLines($fixtureState)[0..4]) + @([string]$count) + @($skills[0..13])
        if ($count -eq 15) {
            $manifest += 'yearly-summary'
            $yearly = Join-Path $runtime 'skills\yearly-summary'
            [void][System.IO.Directory]::CreateDirectory($yearly)
            [System.IO.File]::WriteAllText((Join-Path $yearly 'SKILL.md'), 'existing yearly summary', $utf8NoBom)
        }
        [System.IO.File]::WriteAllLines($fixtureState, [string[]]$manifest, $utf8NoBom)
        $before = [System.IO.File]::ReadAllText($fixtureState)
        $custom = Join-Path $env:AI_SESSION_KIT_USER_HOME '.claude\skills\quick-todo'
        foreach ($root in @('.claude', '.agents')) {
            cmd.exe /d /c ('rmdir "' + (Join-Path $env:AI_SESSION_KIT_USER_HOME "$root\skills\quick-todo") + '"')
            Assert-True ($LASTEXITCODE -eq 0) 'cannot remove fixture junction'
        }
        [void][System.IO.Directory]::CreateDirectory($custom)
        [System.IO.File]::WriteAllText((Join-Path $custom 'SKILL.md'), 'custom', $utf8NoBom)
        $conflict = Invoke-ChildPowerShell -ScriptPath $setupScript -Arguments @('-VaultPath', $fixtureVault)
        Assert-True ($conflict.Status -ne 0) 'custom quick-todo must prevent upgrade'
        Assert-True ([System.IO.File]::ReadAllText($fixtureState) -ceq $before) 'custom skill conflict changed state'
        Assert-True ([System.IO.File]::ReadAllText((Join-Path $custom 'SKILL.md')) -ceq 'custom') 'custom quick-todo was overwritten'
        Move-Item -LiteralPath $custom -Destination (Join-Path $fixture 'custom')
        $upgrade = Invoke-ChildPowerShell -ScriptPath $setupScript -Arguments @('-VaultPath', $fixtureVault)
        Assert-True ($upgrade.Status -eq 0) ('quick upgrade failed: ' + $upgrade.Stderr)
        $after = [System.IO.File]::ReadAllLines($fixtureState)
        Assert-True (([int]$after[5] -eq $count + 1) -and ($after[-1] -ceq 'quick-todo')) 'new manifest is wrong'
        if ($count -eq 15) {
            Assert-True ([System.IO.File]::ReadAllText((Join-Path $yearly 'SKILL.md')) -ceq 'existing yearly summary') 'yearly-summary was not preserved'
        }
    }

    $manifestDriftHome = Join-Path $testRoot 'Manifest Drift Home'
    $manifestDriftVault = Join-Path $testRoot 'Manifest Drift Vault'
    $manifestDriftStateDirectory = Join-Path $manifestDriftHome '.ai-session-kit'
    $manifestDriftState = Join-Path $manifestDriftStateDirectory 'install-state'
    $manifestDriftRuntime = Join-Path $manifestDriftStateDirectory 'runtime'
    $retiredSkillTarget = Join-Path $manifestDriftRuntime 'skills\retired-skill'
    $retiredSkillJunction = Join-Path $manifestDriftHome '.claude\skills\retired-skill'
    $manifestDriftForeign = Join-Path $testRoot 'Manifest Drift Foreign Skill'
    $manifestDriftForeignJunction = Join-Path $manifestDriftHome '.agents\skills\guided-debugging'
    [void](New-Item -ItemType Directory -Path $retiredSkillTarget -Force)
    [void](New-Item -ItemType Directory -Path $manifestDriftVault -Force)
    [void](New-Item -ItemType Directory -Path $manifestDriftForeign -Force)
    [System.IO.File]::WriteAllText((Join-Path $manifestDriftForeign 'keep.txt'), 'foreign', $utf8NoBom)
    [System.IO.File]::WriteAllText(
        (Join-Path $manifestDriftRuntime '.ai-session-kit-runtime'),
        "ai-session-kit-runtime-v2`n",
        $utf8NoBom
    )
    [System.IO.Directory]::CreateDirectory((Split-Path -Parent $retiredSkillJunction)) | Out-Null
    [void](New-Item -ItemType Junction -Path $retiredSkillJunction -Target $retiredSkillTarget)
    [System.IO.Directory]::CreateDirectory((Split-Path -Parent $manifestDriftForeignJunction)) | Out-Null
    [void](New-Item -ItemType Junction -Path $manifestDriftForeignJunction -Target $manifestDriftForeign)
    $manifestDriftContent = @(
        'ai-session-kit-state-v3',
        $manifestDriftVault,
        'session-command',
        'pii-command',
        'ai-session-kit-owned-skills-v1',
        '1',
        'retired-skill'
    ) -join "`n"
    [System.IO.File]::WriteAllText($manifestDriftState, ($manifestDriftContent + "`n"), $utf8NoBom)
    $manifestDriftStateBefore = [System.IO.File]::ReadAllText($manifestDriftState)
    $env:AI_SESSION_KIT_USER_HOME = $manifestDriftHome
    $manifestDriftInstall = Invoke-ChildPowerShell -ScriptPath $setupScript -Arguments @('-VaultPath', $manifestDriftVault)
    Assert-True ($manifestDriftInstall.Status -ne 0) '현재 목록과 다른 v3 manifest에서 setup이 성공했습니다.'
    Assert-True (($manifestDriftInstall.Stderr + $manifestDriftInstall.Stdout).Contains('지원하지 않는 v3 skill manifest')) 'manifest drift 중단 이유가 없습니다.'
    Assert-True ([System.IO.File]::ReadAllText($manifestDriftState) -ceq $manifestDriftStateBefore) 'manifest drift setup이 install-state를 변경했습니다.'
    Assert-JunctionTarget -Path $retiredSkillJunction -ExpectedTarget $retiredSkillTarget
    Assert-True (Test-Path -LiteralPath $manifestDriftRuntime -PathType Container) 'manifest drift setup이 runtime을 변경했습니다.'
    $manifestDriftUninstall = Invoke-ChildPowerShell -ScriptPath $uninstallScript
    Assert-True ($manifestDriftUninstall.Status -eq 0) ('recorded v3 manifest uninstall 실패: ' + $manifestDriftUninstall.Stderr + $manifestDriftUninstall.Stdout)
    Assert-True (-not (Test-Path -LiteralPath $manifestDriftState)) 'recorded v3 manifest uninstall이 state를 남겼습니다.'
    Assert-True (-not (Test-Path -LiteralPath $manifestDriftRuntime)) 'recorded v3 manifest uninstall이 runtime을 남겼습니다.'
    Assert-True ($null -eq (Get-Item -LiteralPath $retiredSkillJunction -Force -ErrorAction SilentlyContinue)) 'recorded v3 manifest uninstall이 owned junction을 남겼습니다.'
    Assert-JunctionTarget -Path $manifestDriftForeignJunction -ExpectedTarget $manifestDriftForeign
    Assert-True ([System.IO.File]::ReadAllText((Join-Path $manifestDriftForeign 'keep.txt')) -eq 'foreign') 'recorded v3 manifest uninstall이 foreign skill을 변경했습니다.'
    $env:AI_SESSION_KIT_USER_HOME = $userHome

    $conflictHome = Join-Path $testRoot 'Conflict Home'
    $conflictTarget = Join-Path $conflictHome '.agents\skills\session-start'
    [void](New-Item -ItemType Directory -Path $conflictTarget -Force)
    [System.IO.File]::WriteAllText((Join-Path $conflictTarget 'keep.txt'), 'keep', $utf8NoBom)
    $env:AI_SESSION_KIT_USER_HOME = $conflictHome
    $conflictInstall = Invoke-ChildPowerShell -ScriptPath $setupScript -Arguments @('-VaultPath', (Join-Path $testRoot 'Conflict Vault'))
    Assert-True ($conflictInstall.Status -ne 0) 'foreign skill directory conflict에서 setup이 성공했습니다.'
    Assert-True ([System.IO.File]::ReadAllText((Join-Path $conflictTarget 'keep.txt')) -eq 'keep') 'foreign skill directory를 변경했습니다.'
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $conflictHome '.ai-session-kit\install-state'))) 'conflict setup이 install-state를 만들었습니다.'
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $conflictHome '.ai-session-kit\runtime'))) 'conflict setup이 runtime을 만들었습니다.'

    $updateRoot = Join-Path $testRoot 'Updates'
    $updateHome = Join-Path $updateRoot 'User Home'
    $updateVault = Join-Path $updateRoot "Vault O'Brien"
    $updateState = Join-Path $updateHome '.ai-session-kit'
    $updateRuntime = Join-Path $updateState 'runtime'
    $updateCache = Join-Path $updateState 'update-check'
    $savedUpdateEnvironment = @{}
    foreach ($key in @('AI_SESSION_KIT_UPDATE_CURL', 'AI_SESSION_KIT_UPDATE_API', 'AI_SESSION_KIT_UPDATE_SYNC', 'AI_SESSION_KIT_NOW_EPOCH', 'UPDATE_TEST_ROOT')) {
        $savedUpdateEnvironment[$key] = [Environment]::GetEnvironmentVariable($key, 'Process')
    }
    try {
        $env:AI_SESSION_KIT_USER_HOME = $updateHome
        $env:AI_SESSION_KIT_UPDATE_SYNC = '1'
        $env:AI_SESSION_KIT_NOW_EPOCH = '1800000000'
        $env:AI_SESSION_KIT_UPDATE_API = 'https://update.invalid/latest'
        $env:UPDATE_TEST_ROOT = $updateRoot
        [void][IO.Directory]::CreateDirectory($updateRoot)
        $env:AI_SESSION_KIT_UPDATE_CURL = Join-Path $updateRoot 'curl.ps1'
        $fakeCurl = @'
$ErrorActionPreference = 'Stop'
[IO.File]::AppendAllText((Join-Path $env:UPDATE_TEST_ROOT 'curl.log'), (($args -join ' ') + "`n"))
$output = ''
$url = ''
for ($i = 0; $i -lt $args.Count; $i++) {
    switch -CaseSensitive ($args[$i]) {
        '--output' { $i++; $output = $args[$i] }
        '--max-time' { $i++ }
        '--connect-timeout' { $i++ }
        '--proto' { $i++ }
        '--proto-redir' { $i++ }
        '--user-agent' { $i++ }
        default { if (-not $args[$i].StartsWith('--')) { $url = $args[$i] } }
    }
}
switch ($url) {
    'https://update.invalid/latest' { [IO.File]::ReadAllText((Join-Path $env:UPDATE_TEST_ROOT 'release.json')) }
    'https://update.invalid/zip' { [IO.File]::Copy((Join-Path $env:UPDATE_TEST_ROOT 'release.zip'), $output) }
    'https://update.invalid/sums' { [IO.File]::Copy((Join-Path $env:UPDATE_TEST_ROOT 'SHA256SUMS'), $output) }
    default { exit 1 }
}
exit 0
'@
        [IO.File]::WriteAllText($env:AI_SESSION_KIT_UPDATE_CURL, $fakeCurl, [Text.UTF8Encoding]::new($true))
        $installedUpdate = Invoke-ChildPowerShell -ScriptPath $setupScript -Arguments @('-VaultPath', $updateVault)
        Assert-True ($installedUpdate.Status -eq 0) ('update fixture 설치 실패: ' + $installedUpdate.Stderr)
        Assert-True ([IO.File]::ReadAllText((Join-Path $updateRuntime 'VERSION')).Trim() -eq ([IO.File]::ReadAllText((Join-Path $repoRoot 'package.json')) | ConvertFrom-Json).version) 'source VERSION이 기록되지 않았습니다.'
        [IO.File]::WriteAllText((Join-Path $updateRuntime 'VERSION'), "1.2.3`n", $utf8NoBom)
        [void][IO.Directory]::CreateDirectory($updateCache)
        [IO.File]::WriteAllText((Join-Path $updateCache 'last-check'), "1799999999`n", $utf8NoBom)
        [IO.File]::WriteAllText((Join-Path $updateCache 'latest-tag'), "v1.10.0`n", $utf8NoBom)
        $env:AI_SESSION_KIT_SKIP_UPDATE_CHECK = ''
        $updateHook = Join-Path $updateRuntime 'hooks\session-context.ps1'
        $notice = Invoke-ChildPowerShell -ScriptPath $updateHook -Arguments @('-StateDirectory', $updateState) -InputText '{}'
        Assert-True ($notice.Stdout.Contains('## 킷 업데이트')) '새 버전 안내가 없습니다.'
        Assert-True ($notice.Stdout.Contains('설치된 버전 v1.2.3')) '설치 버전 안내가 다릅니다.'
        $repeatedNotice = Invoke-ChildPowerShell -ScriptPath $updateHook -Arguments @('-StateDirectory', $updateState) -InputText '{}'
        Assert-True (-not $repeatedNotice.Stdout.Contains('킷 업데이트')) '같은 버전을 두 번 안내했습니다.'
        Assert-True (-not [IO.File]::Exists((Join-Path $updateRoot 'curl.log'))) '24시간 안에 업데이트를 조회했습니다.'
        [IO.File]::WriteAllText((Join-Path $updateRoot 'release.json'), '{"tag_name":"v2.0.0"}', $utf8NoBom)
        [IO.File]::WriteAllText((Join-Path $updateCache 'last-check'), "1799913600`n", $utf8NoBom)
        $refreshedNotice = Invoke-ChildPowerShell -ScriptPath $updateHook -Arguments @('-StateDirectory', $updateState) -InputText '{}'
        Assert-True ($refreshedNotice.Stdout.Contains('v2.0.0')) '오래된 캐시를 갱신하지 않았습니다.'
        Assert-True ([IO.File]::ReadAllText((Join-Path $updateCache 'latest-tag')).Trim() -eq 'v2.0.0') '조회 tag가 캐시에 없습니다.'
        Assert-True ([IO.File]::ReadAllText((Join-Path $updateRoot 'curl.log')).Contains('--proto =https --proto-redir =https --connect-timeout 10 --max-time 10')) '조회 timeout 또는 HTTPS 제한이 다릅니다.'
        $disabledUpdate = Invoke-ChildPowerShell -ScriptPath $setupScript -Arguments @('-VaultPath', $updateVault, '-NoUpdateCheck')
        Assert-True ($disabledUpdate.Status -eq 0 -and $disabledUpdate.Stdout.Contains('· 업데이트 확인: 꺼짐')) 'NoUpdateCheck를 저장하지 않았습니다.'
        $reinstalledUpdate = Invoke-ChildPowerShell -ScriptPath $setupScript -Arguments @('-VaultPath', $updateVault)
        Assert-True ($reinstalledUpdate.Status -eq 0 -and [IO.File]::ReadAllText((Join-Path $updateState 'update-check.conf')).Contains('enabled=0')) '재설치가 업데이트 설정을 바꿨습니다.'
        [IO.File]::WriteAllText((Join-Path $updateRuntime 'VERSION'), "1.2.3`n", $utf8NoBom)
        [IO.File]::WriteAllText((Join-Path $updateCache 'last-check'), "0`n", $utf8NoBom)
        $requestsBefore = [IO.File]::ReadAllText((Join-Path $updateRoot 'curl.log'))
        $disabledNotice = Invoke-ChildPowerShell -ScriptPath $updateHook -Arguments @('-StateDirectory', $updateState) -InputText '{}'
        Assert-True (-not $disabledNotice.Stdout.Contains('킷 업데이트')) '꺼진 업데이트 확인을 안내했습니다.'
        Assert-True ([IO.File]::ReadAllText((Join-Path $updateRoot 'curl.log')) -ceq $requestsBefore) '꺼진 업데이트 확인이 조회했습니다.'

        $cli = Join-Path $updateRoot 'release\cli'
        [void][IO.Directory]::CreateDirectory($cli)
        foreach ($relative in [IO.File]::ReadAllLines((Join-Path $repoRoot 'tests\expected-artifact-manifest.txt'))) {
            if ($relative -in @('VERSION', '.ai-session-kit-build')) { continue }
            $destination = Join-Path $cli $relative
            [void][IO.Directory]::CreateDirectory((Split-Path -Parent $destination))
            [IO.File]::Copy((Join-Path $repoRoot $relative), $destination)
        }
        [IO.File]::WriteAllText((Join-Path $cli 'VERSION'), "9.8.7`n", $utf8NoBom)
        $archive = Join-Path $updateRoot 'release.zip'
        Add-Type -AssemblyName System.IO.Compression
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = [IO.Compression.ZipFile]::Open($archive, [IO.Compression.ZipArchiveMode]::Create)
        try {
            foreach ($file in [IO.Directory]::EnumerateFiles($cli, '*', [IO.SearchOption]::AllDirectories)) {
                $entryName = 'cli/' + $file.Substring($cli.Length + 1).Replace('\', '/')
                [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $file, $entryName)
            }
        }
        finally { $zip.Dispose() }
        $release = @{
            tag_name = 'v9.8.7'
            assets = @(
                @{ name = 'ai-session-kit-cli-v9.8.7.zip'; browser_download_url = 'https://update.invalid/zip' },
                @{ name = 'SHA256SUMS'; browser_download_url = 'https://update.invalid/sums' }
            )
        } | ConvertTo-Json -Depth 5
        [IO.File]::WriteAllText((Join-Path $updateRoot 'release.json'), $release, $utf8NoBom)
        [IO.File]::WriteAllText((Join-Path $updateRoot 'SHA256SUMS'), (('0' * 64) + "  ai-session-kit-cli-v9.8.7.zip`n"), $utf8NoBom)
        $runtimeBefore = Get-TreeFingerprint $updateRuntime
        $updateScript = Join-Path $updateRuntime 'scripts\update.ps1'
        $existingUpdate = Join-Path $updateState 'updates\v9.8.7'
        [void][IO.Directory]::CreateDirectory($existingUpdate)
        $existingResult = Invoke-ChildPowerShell -ScriptPath $updateScript -Arguments @('-StateDirectory', $updateState)
        Assert-True ($existingResult.Status -ne 0 -and (Join-WrappedStderr $existingResult.Stderr).Contains($existingUpdate) -and (Join-WrappedStderr $existingResult.Stderr).Contains('진행 중인 업데이트가 없다면 이 폴더를 지운 뒤 다시 실행하세요')) ('기존 다운로드 폴더 재시도 안내가 없습니다. status=' + $existingResult.Status + ' stderr=' + $existingResult.Stderr + ' stdout=' + $existingResult.Stdout)
        Assert-True ([IO.Directory]::Exists($existingUpdate)) '기존 다운로드 폴더를 지웠습니다.'
        [IO.Directory]::Delete($existingUpdate)
        $badChecksum = Invoke-ChildPowerShell -ScriptPath $updateScript -Arguments @('-StateDirectory', $updateState)
        Assert-True ($badChecksum.Status -ne 0 -and (Join-WrappedStderr $badChecksum.Stderr).Contains('체크섬이 일치하지 않습니다')) ('잘못된 체크섬을 거부하지 않았습니다. status=' + $badChecksum.Status + ' stderr=' + $badChecksum.Stderr)
        Assert-True ((Get-TreeFingerprint $updateRuntime) -ceq $runtimeBefore) '체크섬 실패가 runtime을 변경했습니다.'
        $hash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
        [IO.File]::WriteAllText((Join-Path $updateRoot 'SHA256SUMS'), ($hash + "  ai-session-kit-cli-v9.8.7.zip`n"), $utf8NoBom)
        $updated = Invoke-ChildPowerShell -ScriptPath $updateScript -Arguments @('-StateDirectory', $updateState)
        Assert-True ($updated.Status -eq 0) ('정상 업데이트 실패: ' + $updated.Stderr + $updated.Stdout)
        Assert-True ([IO.File]::ReadAllText((Join-Path $updateRuntime 'VERSION')).Trim() -eq '9.8.7') '업데이트가 setup을 재실행하지 않았습니다.'
        Assert-True ($updated.Stdout.Contains('새 세션부터 적용')) '업데이트 완료 안내가 없습니다.'
        foreach ($downloadUrl in @('https://update.invalid/zip', 'https://update.invalid/sums')) {
            $downloads = @([IO.File]::ReadAllLines((Join-Path $updateRoot 'curl.log')) | Where-Object { $_.Contains($downloadUrl) -and $_.Contains('--proto =https --proto-redir =https --connect-timeout 10 --max-time 300') })
            Assert-True ($downloads.Count -gt 0) ('다운로드 timeout 또는 HTTPS 제한이 다릅니다: ' + $downloadUrl)
        }
        Assert-True ([IO.File]::ReadAllText((Join-Path $updateState 'update-check.conf')).Contains('enabled=0')) '업데이트가 확인 설정을 바꿨습니다.'
        Assert-True (-not (Test-Path -LiteralPath (Join-Path $updateState 'updates\v9.8.7'))) '성공한 다운로드 폴더가 남았습니다.'
        $removedUpdate = Invoke-ChildPowerShell -ScriptPath $uninstallScript
        Assert-True ($removedUpdate.Status -eq 0) ('update fixture 제거 실패: ' + $removedUpdate.Stderr)
        foreach ($removed in @('update-check.conf', 'update-check', 'updates')) {
            Assert-True (-not (Test-Path -LiteralPath (Join-Path $updateState $removed))) ('uninstall이 ' + $removed + ' 을 남겼습니다.')
        }
    }
    finally {
        foreach ($key in $savedUpdateEnvironment.Keys) {
            [Environment]::SetEnvironmentVariable($key, $savedUpdateEnvironment[$key], 'Process')
        }
        $env:AI_SESSION_KIT_SKIP_UPDATE_CHECK = '1'
        $env:AI_SESSION_KIT_USER_HOME = $userHome
    }

    Write-Output 'PASS: native Windows installer and hooks'
}
finally {
    if (-not [string]::IsNullOrWhiteSpace($substDrive)) {
        & $substExecutable $substDrive /D 2>$null | Out-Null
    }
    $env:AI_SESSION_KIT_SKIP_UPDATE_CHECK = $originalSkipUpdate
    $env:AI_SESSION_KIT_USER_HOME = $originalOverride
    if (Test-Path -LiteralPath $testRoot) {
        Remove-Item -LiteralPath $testRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}
