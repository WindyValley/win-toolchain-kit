#requires -Version 7.0
<#
.SYNOPSIS
    Generate a machine-local CMakeUserPresets.json for MSVC and clang-cl
    with Ninja Multi-Config and the vcpkg toolchain, without requiring a
    Developer PowerShell session.

.DESCRIPTION
    The script temporarily loads Visual Studio's developer environment,
    captures it, restores the caller's original environment, and writes:
        CMakeUserPresets.json

    The generated configure and build presets carry PATH, INCLUDE, LIB and
    LIBPATH themselves, plus the shared vcpkg toolchain wrapper kept beside
    this script. The presets are named msvc-local and clang-msvc-local so they
    can coexist with the portable msvc/clang-msvc baseline presets defined in
    the project's CMakePresets.json. LLVM_ROOT is written into the cache
    variables from -LlvmRoot; VCPKG_ROOT is written only when -VcpkgRoot is
    supplied. No MSVC compiler toolchain file is used.

.PARAMETER VcpkgRoot
    Optional vcpkg root written into the generated presets as VCPKG_ROOT.
    When omitted, VCPKG_ROOT must come from the CMake cache or the environment.

.EXAMPLE
    pwsh -File .\Generate-CMakeUserPresets.ps1 `
        -ProjectRoot D:\path\to\your-project `
        -LlvmRoot 'C:\Program Files\LLVM'
#>

[CmdletBinding()]
param(
    [Parameter()]
    [string] $ProjectRoot = (Get-Location).Path,

    [Parameter()]
    [string] $LlvmRoot = 'C:\Program Files\LLVM',

    [Parameter()]
    [string] $OutputPath,

    [Parameter()]
    [string] $VcpkgRoot,

    [switch] $Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Get-EnvironmentSnapshot {
    $snapshot = @{}
    foreach ($item in Get-ChildItem Env:) {
        $snapshot[$item.Name] = $item.Value
    }
    return $snapshot
}

function Restore-EnvironmentSnapshot {
    param([Parameter(Mandatory)][hashtable] $Snapshot)

    foreach ($item in Get-ChildItem Env:) {
        if (-not $Snapshot.ContainsKey($item.Name)) {
            [Environment]::SetEnvironmentVariable($item.Name, $null, 'Process')
        }
    }

    foreach ($name in $Snapshot.Keys) {
        [Environment]::SetEnvironmentVariable(
            $name,
            [string] $Snapshot[$name],
            'Process'
        )
    }
}

function Get-RequiredFile {
    param(
        [Parameter(Mandatory)][string] $Path,
        [Parameter(Mandatory)][string] $Description
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "$Description was not found: $Path"
    }

    return (Resolve-Path -LiteralPath $Path).Path
}

function ConvertTo-JsonEnvironment {
    param([Parameter(Mandatory)][hashtable] $Environment)

    $ordered = [ordered]@{}
    foreach ($name in @(
        'PATH',
        'INCLUDE',
        'LIB',
        'LIBPATH',
        'VCToolsInstallDir',
        'VCINSTALLDIR',
        'VSINSTALLDIR',
        'WindowsSdkDir',
        'WindowsSDKVersion',
        'UniversalCRTSdkDir',
        'UCRTVersion',
        'VSCMD_ARG_HOST_ARCH',
        'VSCMD_ARG_TGT_ARCH',
        'VSCMD_VER'
    )) {
        if ($Environment.ContainsKey($name) -and
            -not [string]::IsNullOrWhiteSpace($Environment[$name])) {
            $ordered[$name] = [string] $Environment[$name]
        }
    }

    return $ordered
}

$project = (Resolve-Path -LiteralPath $ProjectRoot).Path
if (-not $OutputPath) {
    $OutputPath = Join-Path $project 'CMakeUserPresets.json'
}
elseif (-not [IO.Path]::IsPathRooted($OutputPath)) {
    $OutputPath = Join-Path $project $OutputPath
}

if ((Test-Path -LiteralPath $OutputPath) -and -not $Force) {
    throw "Output already exists: $OutputPath`nUse -Force to replace it."
}

$programFilesX86 = [Environment]::GetFolderPath(
    [Environment+SpecialFolder]::ProgramFilesX86
)
$vswhere = Get-RequiredFile `
    -Path (Join-Path $programFilesX86 'Microsoft Visual Studio\Installer\vswhere.exe') `
    -Description 'vswhere.exe'

$vsRoot = & $vswhere `
    -latest `
    -products '*' `
    -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 `
    -property installationPath |
    Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
    Select-Object -First 1

if ([string]::IsNullOrWhiteSpace($vsRoot)) {
    throw 'No Visual Studio installation with the x64/x86 C++ tools was found.'
}

$vsRoot = (Resolve-Path -LiteralPath $vsRoot.Trim()).Path
$launchVsDevShell = Get-RequiredFile `
    -Path (Join-Path $vsRoot 'Common7\Tools\Launch-VsDevShell.ps1') `
    -Description 'Launch-VsDevShell.ps1'

$llvmRootResolved = (Resolve-Path -LiteralPath $LlvmRoot).Path
$clangCl = Get-RequiredFile `
    -Path (Join-Path $llvmRootResolved 'bin\clang-cl.exe') `
    -Description 'official LLVM clang-cl.exe'

$vcpkgToolchain = (
    Get-RequiredFile `
        -Path (Join-Path $PSScriptRoot 'cmake\toolchains\vcpkg-toolchain.cmake') `
        -Description 'vcpkg toolchain wrapper'
) -replace '\\', '/'

if ([string]::IsNullOrWhiteSpace($VcpkgRoot)) {
    $vcpkgCacheVariables = [ordered]@{
        LLVM_ROOT            = $llvmRootResolved -replace '\\', '/'
        VCPKG_TARGET_TRIPLET = 'x64-windows'
    }
}
else {
    $vcpkgCacheVariables = [ordered]@{
        LLVM_ROOT            = $llvmRootResolved -replace '\\', '/'
        VCPKG_ROOT           = $VcpkgRoot -replace '\\', '/'
        VCPKG_TARGET_TRIPLET = 'x64-windows'
    }
}

$originalEnvironment = Get-EnvironmentSnapshot
$developerEnvironment = $null
$cl = $null

try {
    & $launchVsDevShell `
        -Arch amd64 `
        -HostArch amd64 `
        -SkipAutomaticLocation

    $developerEnvironment = Get-EnvironmentSnapshot

    $clCommand = Get-Command cl.exe -CommandType Application -ErrorAction Stop |
        Select-Object -First 1
    $cl = $clCommand.Source

    foreach ($requiredName in @('PATH', 'INCLUDE', 'LIB', 'LIBPATH')) {
        if ([string]::IsNullOrWhiteSpace($developerEnvironment[$requiredName])) {
            throw "Visual Studio developer environment did not set $requiredName."
        }
    }
}
finally {
    Restore-EnvironmentSnapshot -Snapshot $originalEnvironment
}

$environment = ConvertTo-JsonEnvironment -Environment $developerEnvironment

function New-MsvcCacheVariables {
    param(
        [Parameter(Mandatory)][string] $Compiler,
        [Parameter(Mandatory)][System.Collections.Specialized.OrderedDictionary] $VcpkgVariables
    )

    $variables = [ordered]@{
        CMAKE_C_COMPILER   = $Compiler
        CMAKE_CXX_COMPILER = $Compiler
    }

    foreach ($name in $VcpkgVariables.Keys) {
        $variables[$name] = $VcpkgVariables[$name]
    }

    return $variables
}

$configurePresets = @(
    [ordered]@{
        name        = 'msvc-local'
        displayName = 'MSVC x64 — Ninja Multi-Config (machine-local)'
        description = 'MSVC with Visual Studio/Windows SDK environment embedded in CMakeUserPresets.json.'
        inherits    = 'ninja-multi-base'
        toolchainFile = $vcpkgToolchain
        cacheVariables = (New-MsvcCacheVariables -Compiler $cl -VcpkgVariables $vcpkgCacheVariables)
        environment = $environment
    },
    [ordered]@{
        name        = 'clang-msvc-local'
        displayName = 'Official clang-cl x64 — Ninja Multi-Config (machine-local)'
        description = 'Official LLVM clang-cl with MSVC STL, Windows SDK and Microsoft linker environment.'
        inherits    = 'ninja-multi-base'
        toolchainFile = $vcpkgToolchain
        cacheVariables = (New-MsvcCacheVariables -Compiler $clangCl -VcpkgVariables $vcpkgCacheVariables)
        environment = $environment
    }
)

$buildPresets = [System.Collections.Generic.List[object]]::new()
$testPresets = [System.Collections.Generic.List[object]]::new()

foreach ($configurePreset in @('msvc-local', 'clang-msvc-local')) {
    foreach ($configuration in @('Debug', 'Release', 'RelWithDebInfo')) {
        $name = "$configurePreset-$($configuration.ToLowerInvariant())"

        $buildPresets.Add([ordered]@{
            name                        = $name
            configurePreset             = $configurePreset
            configuration               = $configuration
            inheritConfigureEnvironment = $true
        })

        $testPresets.Add([ordered]@{
            name            = $name
            configurePreset = $configurePreset
            configuration   = $configuration
            environment     = $environment
            output          = [ordered]@{
                outputOnFailure = $true
            }
        })
    }
}

$userPresets = [ordered]@{
    version = 6
    configurePresets = $configurePresets
    buildPresets = $buildPresets
    testPresets = $testPresets
}

$outputDirectory = Split-Path -Parent $OutputPath
New-Item -ItemType Directory -Path $outputDirectory -Force | Out-Null

$userPresets |
    ConvertTo-Json -Depth 12 |
    Set-Content -LiteralPath $OutputPath -Encoding utf8

Write-Host "Generated: $OutputPath" -ForegroundColor Green
Write-Host "Visual Studio: $vsRoot"
Write-Host "MSVC compiler: $cl"
Write-Host "Clang compiler: $clangCl"
Write-Host ''
Write-Host 'Available local presets:' -ForegroundColor Cyan
Write-Host '  cmake --preset msvc-local'
Write-Host '  cmake --preset clang-msvc-local'
Write-Host '  cmake --build --preset msvc-local-debug'
Write-Host '  cmake --build --preset clang-msvc-local-debug'
