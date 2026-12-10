# scripts/ci/release_install.ps1 -Assets <dir> -Version <v> -Name <name> -Sha <commit> -Work <dir>: what a person does with
# the website's installer (https://lunabox.org/install.ps1; lunabox.netlify.app until the domain is attached), against
# the release's own assets, in Windows PowerShell 5.1 and in PowerShell 7. A local server plays the release page
# (LUNA_INSTALL_BASE): download/v<version>/ has the assets and SHA256SUMS, latest/download/ has SHA256SUMS. Each shell
# installs twice, each into a prefix of its own: the documented script block form with -Version, and `irm | iex`
# (options in the environment, the latest release). luna version must be exactly the release's.
param(
    [Parameter(Mandatory)][string]$Assets,
    [Parameter(Mandatory)][string]$Version,
    [string]$Name = '',
    [Parameter(Mandatory)][string]$Sha,
    [Parameter(Mandatory)][string]$Work
)
$ErrorActionPreference = 'Stop'
$url = if ($env:LUNA_INSTALLER_URL) { $env:LUNA_INSTALLER_URL } else { 'https://lunabox.netlify.app/install.ps1' }
$port = 8765
$site = Join-Path $Work 'site'
New-Item -ItemType Directory -Force -Path (Join-Path $site "download/v$Version"), (Join-Path $site 'latest/download'), (Join-Path $Work 'run') | Out-Null
Copy-Item -Path (Join-Path $Assets 'luna-*'), (Join-Path $Assets 'SHA256SUMS') -Destination (Join-Path $site "download/v$Version")
Copy-Item -Path (Join-Path $Assets 'SHA256SUMS') -Destination (Join-Path $site 'latest/download')
$serverOut = Join-Path $Work 'server.log'
$serverErr = Join-Path $Work 'server.err'
$server = Start-Process -FilePath python -ArgumentList '-m', 'http.server', $port, '--bind', '127.0.0.1', '-d', $site -PassThru -RedirectStandardOutput $serverOut -RedirectStandardError $serverErr
try {
    $ready = $false
    for ($i = 0; $i -lt 50 -and -not $ready; $i++) {
        try { Invoke-WebRequest -UseBasicParsing -Uri "http://127.0.0.1:$port/latest/download/SHA256SUMS" | Out-Null; $ready = $true } catch { Start-Sleep -Milliseconds 200 }
    }
    if (-not $ready) { Get-Content $serverErr; throw 'the local server did not start' }

    $short = $Sha.Substring(0, 7)
    $want = if ($Name) { "luna $Version $Name ($short)" } else { "luna $Version ($short)" }
    $empty = Join-Path $Work 'empty.txt'
    Set-Content -Path $empty -Value ''
    Set-Content -Path (Join-Path $Work 'run/hello.lua') -Value 'print("hello from " .. _VERSION)'

    # Each case runs in a child shell with the base in its environment and no input (as in a pipeline of a job).
    function Invoke-Case([string]$Shell, [string]$Label, [string]$Command, [hashtable]$Env) {
        Write-Host "== install.ps1 ($Shell, $Label)"
        $out = Join-Path $Work "case-$Shell-$Label.out"
        $err = Join-Path $Work "case-$Shell-$Label.err"
        $saved = @{}
        foreach ($k in $Env.Keys) { $saved[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $Env[$k]) }
        try {
            $p = Start-Process -FilePath $Shell -ArgumentList '-NoProfile', '-Command', $Command -Wait -PassThru -NoNewWindow -RedirectStandardInput $empty -RedirectStandardOutput $out -RedirectStandardError $err
        } finally {
            foreach ($k in $saved.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k]) }
        }
        Get-Content $out
        if ((Get-Item $err).Length -gt 0) { Write-Host '-- stderr'; Get-Content $err }
        if ($p.ExitCode -ne 0) { throw "install.ps1 ($Shell, $Label) ended with code $($p.ExitCode)" }
    }
    function Assert-Luna([string]$Prefix) {
        $exe = Join-Path $Prefix 'current\luna.exe'
        $got = (& $exe version | Out-String).Trim()
        Write-Host "installed: $got"
        if ($got -ne $want) { throw "wanted '$want'" }
        Push-Location (Join-Path $Work 'run')
        try {
            $hello = (& $exe run hello.lua | Out-String).Trim()
            if ($hello -ne 'hello from Lua 5.1') { throw "luna run printed '$hello'" }
        } finally { Pop-Location }
    }

    $base = "http://127.0.0.1:$port"
    foreach ($shell in 'powershell', 'pwsh') {
        # (PowerShell 7's PSModulePath, inherited, hides the modules of Windows PowerShell 5.1: it gets its own)
        $modules = if ($shell -eq 'powershell') { "$env:USERPROFILE\Documents\WindowsPowerShell\Modules;$env:ProgramFiles\WindowsPowerShell\Modules;$env:SystemRoot\system32\WindowsPowerShell\v1.0\Modules" } else { $env:PSModulePath }
        # the documented form with options: a script block (the failure of the installer is a code, not an exception)
        $p1 = Join-Path $Work "prefix-$shell-block"
        $cmd1 = "`$global:LASTEXITCODE = 0; & ([scriptblock]::Create((irm '$url'))) -Prefix '$p1' -Version '$Version' -NoPath; exit `$global:LASTEXITCODE"
        Invoke-Case $shell 'block' $cmd1 @{ LUNA_INSTALL_BASE = $base; PSModulePath = $modules }
        Assert-Luna $p1
        # the documented one-liner, options in the environment, the latest release
        $p2 = Join-Path $Work "prefix-$shell-iex"
        $cmd2 = "`$global:LASTEXITCODE = 0; irm '$url' | iex; exit `$global:LASTEXITCODE"
        Invoke-Case $shell 'iex' $cmd2 @{ LUNA_INSTALL_BASE = $base; LUNA_HOME = $p2; LUNA_VERSION = ''; PSModulePath = $modules }
        Assert-Luna $p2
    }
    Write-Host 'release_install: install.ps1 ok'
} finally {
    Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue
}
