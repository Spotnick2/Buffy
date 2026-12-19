# Deployment is a separate user action. Build and check a package before invoking this.
#   pwsh Tools\deploy.ps1                       Buffy, its libraries at the .pkgmeta pins
#   pwsh Tools\deploy.ps1 -Probe                also ForeverProbe and BuffyProbe
#   pwsh Tools\deploy.ps1 -SiblingLibs          the libraries from ..\LibGroupBuffs and ..\LibGlass as they are
#   pwsh Tools\deploy.ps1 -Library <LibGroupBuffs> -LibGlass <LibGlass>   explicit copies
# With -Probe: /reload in game, then /fp steps bf pin (or /fp bf).
#
# The libraries (#83, wow-dev-tools#79 and #131): by default the .pkgmeta pins, what a release
# ships. The shared Use-LibAt.ps1 -Pin -KeepSet -PassThru makes clean cached copies at the pins,
# prints each one's commit and returns their paths, setting nothing in this shell. A variable
# already set wins ($env:LIBGROUPBUFFS, $env:LIBGLASS), so Use-LibAt.ps1 -Lib LibGroupBuffs -PR <n>
# -Deploy deploys that pull request; -Library and -LibGlass win over everything. A pin that can't be
# resolved stops the deploy before anything is copied: never a silent fall back to the siblings.
# Only -SiblingLibs reads the sibling checkouts (each library's variable first), to try local
# library work. package.ps1 prints whether each copy is at its pin.
param(
    # The live Forever client. The beta (_classic_beta_) is closed.
    [string]$AddOnsPath = 'C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns',
    [string]$Library = '', [string]$LibGlass = '',
    [string]$Lua = 'C:\Program Files (x86)\Lua\5.1\lua.exe',
    [switch]$Probe,
    [switch]$SiblingLibs
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$addons = [IO.Path]::GetFullPath($AddOnsPath)

# With -Probe, ForeverProbe's own deploy (-Module, ForeverProbe#47) installs the host and BuffyProbe.
# It checks the module first (the TOC's ForeverProbe dependency, every listed file, luac -p) and
# copies nothing if one fails, then stamps the copy's TOC with the commit, lints its globals and
# removes files the module no longer lists. It runs after Buffy's package is built and before Buffy
# is copied, so a refused probe leaves the installed Buffy untouched.
$probeDir = Join-Path $PSScriptRoot 'BuffyProbe'
if ($Probe) {
    # Resolved only for -Probe, so an unreachable FOREVERPROBE never stops a Buffy-only deploy.
    $foreverProbe = if ($env:FOREVERPROBE) { $env:FOREVERPROBE } else { Join-Path (Split-Path -Parent $repo) 'ForeverProbe' }
    $fpDeploy = Join-Path $foreverProbe 'Tools\deploy.ps1'
    if (-not (Test-Path -LiteralPath $fpDeploy)) {
        throw "ForeverProbe checkout not found at $foreverProbe (or set `$env:FOREVERPROBE)"
    }
    # A checkout from before ForeverProbe#47 has no -Module: it would deploy only the host and exit 0.
    if (-not (Get-Command -Name $fpDeploy -CommandType ExternalScript).Parameters.ContainsKey('Module')) {
        throw "ForeverProbe at $foreverProbe has no deploy.ps1 -Module (ForeverProbe#47): update it to its main, then deploy again"
    }
}

# Where each library comes from: -Library / -LibGlass, else the pin (a variable already set is
# kept), else with -SiblingLibs the variable or the sibling checkout.
if ($SiblingLibs) {
    $sibling = { param($Var, $Folder)
        $v = [Environment]::GetEnvironmentVariable($Var)
        if ($v) { $v } else { Join-Path (Split-Path -Parent $repo) $Folder }
    }
    if (-not $Library) { $Library = & $sibling 'LIBGROUPBUFFS' 'LibGroupBuffs' }
    if (-not $LibGlass) { $LibGlass = & $sibling 'LIBGLASS' 'LibGlass' }
} elseif (-not ($Library -and $LibGlass)) {
    $useLibAt = 'C:\Projects\WoW\References\Tools\Use-LibAt.ps1'
    Write-Host 'Libraries at their .pkgmeta pins (-SiblingLibs for the sibling checkouts):' -ForegroundColor Cyan
    # A lone -Library or -LibGlass goes in as its variable, which -KeepSet keeps unresolved, so
    # only the other library's pin is fetched. The caller's variables are put back afterwards.
    $explicit = @{ LIBGROUPBUFFS = $Library; LIBGLASS = $LibGlass }
    $saved = @{}
    foreach ($k in $explicit.Keys) { $saved[$k] = [Environment]::GetEnvironmentVariable($k) }
    $libs = $null
    try {
        foreach ($k in $explicit.Keys) { if ($explicit[$k]) { [Environment]::SetEnvironmentVariable($k, $explicit[$k]) } }
        $global:LASTEXITCODE = 0
        $libs = & $useLibAt -Repo $repo -Pin -KeepSet -PassThru |
            Where-Object { $_ -is [Collections.IDictionary] } | Select-Object -Last 1
        if ($LASTEXITCODE -ne 0) { $libs = $null }
    } catch {
        Write-Host $_.Exception.Message -ForegroundColor Red
    } finally {
        foreach ($k in $saved.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k]) }
    }
    $missing = @('LIBGROUPBUFFS', 'LIBGLASS') | Where-Object { -not ($libs -and $libs[$_]) }
    if ($missing) {
        throw ("the libraries' pins could not be resolved by $useLibAt (no $($missing -join ', ')); " +
            'nothing was deployed (-SiblingLibs deploys the sibling checkouts)')
    }
    if (-not $Library) { $Library = $libs['LIBGROUPBUFFS'] }
    if (-not $LibGlass) { $LibGlass = $libs['LIBGLASS'] }
}

$stage = Join-Path $repo ('.work\deploy-' + [guid]::NewGuid().ToString('N'))
& (Join-Path $PSScriptRoot 'package.ps1') -Destination $stage -Library $Library -LibGlass $LibGlass -Lua $Lua
if ($LASTEXITCODE -ne 0) { throw 'Package build failed; deployment stopped.' }
$target = [IO.Path]::GetFullPath((Join-Path $addons 'Buffy'))
if ((Split-Path -Parent $target) -ne $addons.TrimEnd('\', '/')) { throw 'Invalid addon target.' }

if ($Probe) {
    # ForeverProbe refuses an AddOns folder that doesn't exist; Buffy's copy below would create it.
    New-Item -ItemType Directory -Path $addons -Force | Out-Null
    & pwsh -NoProfile -File $fpDeploy -AddOnsPath $addons -Module $probeDir -Lua $Lua
    if ($LASTEXITCODE -ne 0) { throw 'ForeverProbe deploy -Module failed (its error is above); Buffy was not copied' }
}

New-Item -ItemType Directory -Path $target -Force | Out-Null
# Only Buffy-owned files are copied. No sibling addon or SavedVariables file is touched.
Copy-Item -Path (Join-Path $stage 'Buffy\*') -Destination $target -Recurse -Force
Write-Host "Deployed Buffy to $target"
if ($Probe) {
    Write-Host "Deployed BuffyProbe to $(Join-Path $addons 'BuffyProbe'). /reload, then /fp steps bf pin." -ForegroundColor Cyan
}
