param(
    [string]$Channel = $(if ($env:SERS_INSTALL_CHANNEL) { $env:SERS_INSTALL_CHANNEL } else { "stable" }),
    [string]$Version = $(if ($env:SERS_INSTALL_VERSION) { $env:SERS_INSTALL_VERSION } else { "" }),
    [string]$ReleaseRepository = $(if ($env:SERS_RELEASE_REPOSITORY) { $env:SERS_RELEASE_REPOSITORY } else { "herki18/sers-releases" }),
    [string]$PagesRepository = $(if ($env:SERS_PAGES_REPOSITORY) { $env:SERS_PAGES_REPOSITORY } else { "herki18/sers-releases" }),
    [string]$BinDir = $(if ($env:SERS_INSTALL_BIN_DIR) { $env:SERS_INSTALL_BIN_DIR } else { (Join-Path $HOME ".local\bin") }),
    [Alias("ToolchainName")]
    [string]$ToolchainAlias = $(if ($env:SERS_TOOLCHAIN_ALIAS) { $env:SERS_TOOLCHAIN_ALIAS } elseif ($env:SERS_TOOLCHAIN_NAME) { $env:SERS_TOOLCHAIN_NAME } else { "" }),
    [switch]$NoToolchain
)

$ErrorActionPreference = "Stop"
$exactVersion = [bool]$Version

function Get-PlatformId {
    $arch = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString().ToLowerInvariant()
    switch ($arch) {
        "x64" { $arch = "x86_64" }
        "arm64" { $arch = "arm64" }
        default { throw "unsupported architecture: $arch" }
    }

    if ($IsWindows -or $env:OS -eq "Windows_NT") {
        return "$arch-windows"
    }
    if ($IsMacOS) {
        return "$arch-macos"
    }
    if ($IsLinux) {
        return "$arch-linux"
    }
    throw "unsupported operating system"
}

function Get-ReleaseTag([string]$ReleaseVersion, [string]$ReleaseChannel) {
    $ReleaseChannel = Normalize-ReleaseChannel -ReleaseChannel $ReleaseChannel
    Assert-ReleaseVersion -ReleaseVersion $ReleaseVersion
    Assert-ReleaseChannel -ReleaseChannel $ReleaseChannel
    if ($ReleaseChannel -eq "stable") {
        return "v$ReleaseVersion"
    }
    return "$ReleaseChannel-$ReleaseVersion"
}

function Normalize-ReleaseChannel([string]$ReleaseChannel) {
    return $ReleaseChannel.ToLowerInvariant()
}

function Assert-ReleaseChannel([string]$ReleaseChannel) {
    if (@("dev", "rc", "stable") -notcontains $ReleaseChannel.ToLowerInvariant()) {
        throw "release channel must be one of: dev, rc, stable (got $ReleaseChannel)"
    }
}

function Assert-ReleaseVersion([string]$ReleaseVersion) {
    if ($ReleaseVersion -notmatch '^\d+\.\d+\.\d+$') {
        throw "release version must use SemVer core X.Y.Z, got $ReleaseVersion"
    }
}

function Get-ChannelIndexUrl([string]$Repo, [string]$ReleaseChannel) {
    $parts = $Repo.Split("/", 2)
    return "https://$($parts[0]).github.io/$($parts[1])/toolchains/$ReleaseChannel/index.toml"
}

function Resolve-VersionFromIndex([string]$Url, [string]$Platform) {
    $content = Invoke-WebRequest -UseBasicParsing -Uri $Url
    $currentVersion = ""
    $currentPlatform = ""

    foreach ($rawLine in ($content.Content -split "`n")) {
        $line = $rawLine.Trim()
        if ($line -eq "[[releases]]") {
            $currentVersion = ""
            $currentPlatform = ""
            continue
        }
        if ($line -match '^version = "(.+)"$') {
            $currentVersion = $Matches[1]
            continue
        }
        if ($line -match '^platform = "(.+)"$') {
            $currentPlatform = $Matches[1]
        }
        if ($currentVersion -and $currentPlatform -eq $Platform) {
            return $currentVersion
        }
    }

    throw "failed to resolve version for platform $Platform from $Url"
}

function Get-DefaultToolchainAlias([string]$ReleaseChannel, [string]$RequestedAlias) {
    if ($RequestedAlias) {
        return $RequestedAlias
    }
    if ($ReleaseChannel -eq "stable") {
        return "stable"
    }
    return "channel-$ReleaseChannel"
}

$platform = Get-PlatformId
$Channel = Normalize-ReleaseChannel -ReleaseChannel $Channel
Assert-ReleaseChannel -ReleaseChannel $Channel
$channelIndexUrl = Get-ChannelIndexUrl -Repo $PagesRepository -ReleaseChannel $Channel
if (-not $Version) {
    $Version = Resolve-VersionFromIndex -Url $channelIndexUrl -Platform $platform
}
Assert-ReleaseVersion -ReleaseVersion $Version

$releaseTag = Get-ReleaseTag -ReleaseVersion $Version -ReleaseChannel $Channel
$cliArchive = "sers-cli-$Version-$platform.tar.gz"
$cliUrl = "https://github.com/$ReleaseRepository/releases/download/$releaseTag/$cliArchive"

$tmpRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("sers-install-" + [System.Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Force -Path $tmpRoot | Out-Null
try {
    New-Item -ItemType Directory -Force -Path $BinDir | Out-Null
    $archivePath = Join-Path $tmpRoot $cliArchive
    Invoke-WebRequest -UseBasicParsing -Uri $cliUrl -OutFile $archivePath
    tar -xzf $archivePath -C $tmpRoot

    $cliPath = Join-Path $tmpRoot "sers-cli\bin\sers.exe"
    if (-not (Test-Path $cliPath)) {
        throw "downloaded CLI archive does not contain sers-cli/bin/sers.exe"
    }

    $installedCli = Join-Path $BinDir "sers.exe"
    Copy-Item -Force $cliPath $installedCli
    Write-Host "installed sers to $installedCli"

    if (-not $NoToolchain) {
        $toolchainAlias = Get-DefaultToolchainAlias -ReleaseChannel $Channel -RequestedAlias $ToolchainAlias
        $toolchainInstallName = $Version
        if ($exactVersion) {
            $versionedIndexUrl = "https://github.com/$ReleaseRepository/releases/download/$releaseTag/sers-toolchains-$Version-index.toml"
            & $installedCli toolchain install --name $toolchainInstallName --version $Version --index-url $versionedIndexUrl
        } else {
            $indexUrl = if ($env:SERS_TOOLCHAIN_INDEX_URL) { $env:SERS_TOOLCHAIN_INDEX_URL } else { $channelIndexUrl }
            & $installedCli toolchain install --name $toolchainInstallName --channel $Channel --index-url $indexUrl
        }
        if ($toolchainAlias -ne $toolchainInstallName) {
            & $installedCli toolchain alias set $toolchainAlias $toolchainInstallName
            & $installedCli toolchain use $toolchainAlias
        }
        else {
            & $installedCli toolchain use $toolchainInstallName
        }
    }

    $pathEntries = ($env:PATH -split [IO.Path]::PathSeparator)
    if (-not ($pathEntries -contains $BinDir)) {
        Write-Host "add $BinDir to PATH to run sers directly"
    }
}
finally {
    Remove-Item -Recurse -Force $tmpRoot -ErrorAction SilentlyContinue
}
