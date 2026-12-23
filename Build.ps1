#requires -Version 7.0
<#
.SYNOPSIS
    Interactive or command-line driven configure/build helper for win-toolchain-kit.

.DESCRIPTION
    Guides the user through the machine-local paths needed by the selected
    toolchain, then configures and builds the project through its CMake
    presets. Every value can also be supplied as a parameter so the script can
    be used non-interactively (for example from CI or a terminal one-liner).
    Missing values fall back to the matching environment variable before an
    interactive prompt is shown.

.PARAMETER Preset
    Toolchain preset: msvc, clang-msvc, gcc-ucrt, clang-mingw-ucrt or
    gcc-msvcrt-rust.

.PARAMETER Configuration
    Build configuration (Debug, Release, RelWithDebInfo). Default: Debug.

.PARAMETER ProjectRoot
    Project containing CMakePresets.json and the hidden ninja-multi-base
    preset. Default: the directory containing this script.

.PARAMETER LlvmRoot
    Official LLVM installation root (required for MSVC/Llvm generator and
    clang toolchains). Falls back to LLVM_ROOT.

.PARAMETER WinlibsUcrtRoot
    WinLibs UCRT MinGW root. Falls back to WINLIBS_UCRT_ROOT.

.PARAMETER WinlibsRustRoot
    WinLibs MSVCRT/POSIX MinGW root. Falls back to WINLIBS_RUST_ROOT.

.PARAMETER VcpkgRoot
    vcpkg checkout root containing scripts/buildsystems/vcpkg.cmake.
    Falls back to VCPKG_ROOT.

.PARAMETER NinjaExe
    Optional absolute ninja.exe path. Falls back to NINJA_EXE, then to ninja
    found on PATH.

.PARAMETER Fresh
    Pass --fresh to CMake configure.

.PARAMETER ConfigureOnly
    Stop after configure; do not build.

.PARAMETER NonInteractive
    Never prompt; fail with an explanatory error instead of asking for input.

.PARAMETER Jobs
    Parallel build level forwarded to cmake --build --parallel. 0 lets CMake
    choose.

.EXAMPLE
    pwsh -File .\Build.ps1

.EXAMPLE
    pwsh -File .\Build.ps1 -Preset gcc-ucrt `
        -WinlibsUcrtRoot D:\Dev\Toolchains\winlibs-ucrt\mingw64 `
        -VcpkgRoot D:\Dev\vcpkg -Configuration Release -NonInteractive
#>
[CmdletBinding()]
param(
    [string] $Preset,
    [ValidateSet('Debug', 'Release', 'RelWithDebInfo')]
    [string] $Configuration = 'Debug',
    [string] $ProjectRoot = $PSScriptRoot,
    [string] $LlvmRoot,
    [string] $WinlibsUcrtRoot,
    [string] $WinlibsRustRoot,
    [string] $VcpkgRoot,
    [string] $NinjaExe,
    [switch] $Fresh,
    [switch] $ConfigureOnly,
    [switch] $NonInteractive,
    [ValidateRange(0, 256)]
    [int] $Jobs = 0
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$PresetChoices = @(
    [pscustomobject]@{ Name = 'msvc';            Label = 'MSVC x64' }
    [pscustomobject]@{ Name = 'clang-msvc';      Label = 'clang-cl x64' }
    [pscustomobject]@{ Name = 'gcc-ucrt';        Label = 'WinLibs GCC UCRT x64' }
    [pscustomobject]@{ Name = 'clang-mingw-ucrt'; Label = 'Official Clang + WinLibs UCRT x64' }
    [pscustomobject]@{ Name = 'gcc-msvcrt-rust'; Label = 'WinLibs GCC MSVCRT/POSIX x64' }
)

function Resolve-PathInput {
    param(
        [Parameter(Mandatory)][string] $Label,
        [string] $Value,
        [Parameter(Mandatory)][string] $ParamName,
        [Parameter(Mandatory)][string] $EnvName,
        [Parameter(Mandatory)][ValidateSet('Container', 'Leaf')][string] $Kind,
        [Parameter(Mandatory)][string] $Example
    )

    if ([string]::IsNullOrWhiteSpace($Value)) {
        $fromEnv = [Environment]::GetEnvironmentVariable($EnvName)
        if (-not [string]::IsNullOrWhiteSpace($fromEnv)) {
            $Value = $fromEnv
        }
    }

    while ($true) {
        if ([string]::IsNullOrWhiteSpace($Value)) {
            if ($NonInteractive) {
                throw "$Label is required. Pass -$ParamName or set $EnvName."
            }
            $Value = Read-Host "$Label (example: $Example; enter q to cancel)"
            if ($Value.Trim() -in @('q', 'Q')) {
                throw 'Cancelled by user.'
            }
        }

        $expanded = [Environment]::ExpandEnvironmentVariables($Value)
        if (Test-Path -LiteralPath $expanded -PathType $Kind) {
            $resolved = (Resolve-Path -LiteralPath $expanded).Path
            return ($resolved -replace '\\', '/')
        }

        if ($NonInteractive) {
            throw "$Label path does not exist: $Value"
        }
        Write-Host "Path not found: $Value" -ForegroundColor Yellow
        $Value = $null
    }
}

function Select-Preset {
    if ([string]::IsNullOrWhiteSpace($Preset)) {
        if ($NonInteractive) {
            throw 'Preset is required in non-interactive mode.'
        }
        Write-Host 'Select a toolchain preset:'
        for ($i = 0; $i -lt $PresetChoices.Count; $i++) {
            Write-Host ("  [{0}] {1} ({2})" -f ($i + 1), $PresetChoices[$i].Name, $PresetChoices[$i].Label)
        }
        $answer = Read-Host 'Preset number or name [1]'
        if ([string]::IsNullOrWhiteSpace($answer)) {
            $answer = '1'
        }
        if ($answer -match '^\d+$') {
            $index = [int] $answer - 1
            if ($index -lt 0 -or $index -ge $PresetChoices.Count) {
                throw "Invalid preset number: $answer"
            }
            return $PresetChoices[$index].Name
        }
        return $answer.Trim().ToLowerInvariant()
    }
    return $Preset.Trim().ToLowerInvariant()
}

$ProjectRoot = (Resolve-Path -LiteralPath $ProjectRoot).Path
$Preset = Select-Preset
if ($Preset -in @('msvc-local', 'clang-msvc-local')) {
    $Preset = $Preset -replace '-local$', ''
}
if ($Preset -notin @($PresetChoices | ForEach-Object Name)) {
    throw "Unknown preset: $Preset. Valid values: $($PresetChoices.Name -join ', ')"
}

$needsLlvm = $Preset -in @('msvc', 'clang-msvc', 'clang-mingw-ucrt')
$needsUcrt = $Preset -in @('gcc-ucrt', 'clang-mingw-ucrt')
$needsRust = $Preset -in @('gcc-msvcrt-rust')

$VcpkgRoot = Resolve-PathInput -Label 'vcpkg root' -Value $VcpkgRoot -ParamName 'VcpkgRoot' `
    -EnvName 'VCPKG_ROOT' -Kind 'Container' -Example 'D:\Dev\vcpkg'
if ($needsLlvm) {
    $LlvmRoot = Resolve-PathInput -Label 'LLVM root' -Value $LlvmRoot -ParamName 'LlvmRoot' `
        -EnvName 'LLVM_ROOT' -Kind 'Container' -Example 'D:\Dev\Toolchains\LLVM'
}
if ($needsUcrt) {
    $WinlibsUcrtRoot = Resolve-PathInput -Label 'WinLibs UCRT root' -Value $WinlibsUcrtRoot -ParamName 'WinlibsUcrtRoot' `
        -EnvName 'WINLIBS_UCRT_ROOT' -Kind 'Container' -Example 'D:\Dev\Toolchains\winlibs-ucrt\mingw64'
}
if ($needsRust) {
    $WinlibsRustRoot = Resolve-PathInput -Label 'WinLibs MSVCRT/POSIX root' -Value $WinlibsRustRoot -ParamName 'WinlibsRustRoot' `
        -EnvName 'WINLIBS_RUST_ROOT' -Kind 'Container' -Example 'D:\Dev\Toolchains\winlibs-msvcrt\mingw64'
}

# ninja.exe is optional when ninja is already on PATH.
if ([string]::IsNullOrWhiteSpace($NinjaExe)) {
    $envNinja = [Environment]::GetEnvironmentVariable('NINJA_EXE')
    if (-not [string]::IsNullOrWhiteSpace($envNinja)) {
        $NinjaExe = $envNinja
    }
}
if ([string]::IsNullOrWhiteSpace($NinjaExe)) {
    $ninjaCommand = Get-Command ninja -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $ninjaCommand) {
        $NinjaExe = $ninjaCommand.Source
    }
}
if (-not [string]::IsNullOrWhiteSpace($NinjaExe)) {
    $NinjaExe = Resolve-PathInput -Label 'ninja.exe' -Value $NinjaExe -ParamName 'NinjaExe' `
        -EnvName 'NINJA_EXE' -Kind 'Leaf' -Example 'C:\path\to\ninja.exe'
} elseif (-not $NonInteractive) {
    Write-Host 'ninja was not found on PATH. Enter ninja.exe or leave blank to let CMake fail later.'
    $entered = Read-Host 'ninja.exe path (optional)'
    if (-not [string]::IsNullOrWhiteSpace($entered)) {
        $NinjaExe = Resolve-PathInput -Label 'ninja.exe' -Value $entered -ParamName 'NinjaExe' `
            -EnvName 'NINJA_EXE' -Kind 'Leaf' -Example 'C:\path\to\ninja.exe'
    }
}

$configurePreset = $Preset
if ($Preset -in @('msvc', 'clang-msvc')) {
    $generator = Join-Path $PSScriptRoot 'Generate-CMakeUserPresets.ps1'
    if (-not (Test-Path -LiteralPath $generator -PathType Leaf)) {
        throw "Generate-CMakeUserPresets.ps1 was not found next to Build.ps1: $generator"
    }
    Write-Host "Generating machine-local MSVC presets for $ProjectRoot ..."
    & $generator -ProjectRoot $ProjectRoot -LlvmRoot $LlvmRoot -VcpkgRoot $VcpkgRoot -Force
    $configurePreset = "$Preset-local"
}

$cacheArgs = [System.Collections.Generic.List[string]]::new()
$cacheArgs.Add("-DVCPKG_ROOT=$VcpkgRoot")
if ($needsLlvm) { $cacheArgs.Add("-DLLVM_ROOT=$LlvmRoot") }
if ($needsUcrt) { $cacheArgs.Add("-DWINLIBS_UCRT_ROOT=$WinlibsUcrtRoot") }
if ($needsRust) { $cacheArgs.Add("-DWINLIBS_RUST_ROOT=$WinlibsRustRoot") }
if (-not [string]::IsNullOrWhiteSpace($NinjaExe)) { $cacheArgs.Add("-DNINJA_EXE=$NinjaExe") }

$configureArgs = [System.Collections.Generic.List[string]]::new()
$configureArgs.Add('--preset'); $configureArgs.Add($configurePreset)
if ($Fresh) { $configureArgs.Add('--fresh') }
foreach ($arg in $cacheArgs) { $configureArgs.Add($arg) }

Push-Location -LiteralPath $ProjectRoot
try {
    Write-Host ''
    Write-Host "Configuring preset '$configurePreset' ($Configuration) ..." -ForegroundColor Cyan
    Write-Host ("cmake " + ($configureArgs -join ' '))
    & cmake @configureArgs
    if ($LASTEXITCODE -ne 0) {
        throw "CMake configure failed with exit code $LASTEXITCODE"
    }

    if ($ConfigureOnly) {
        Write-Host "Configure finished (configure-only requested)." -ForegroundColor Green
        return
    }

    $buildDir = Join-Path $ProjectRoot "out/build/$configurePreset"
    if ($Preset -in @('msvc', 'clang-msvc')) {
        # The generated local build preset carries the Visual Studio environment
        # (PATH/INCLUDE/LIB/LIBPATH). Calling cmake --build <dir> directly would
        # bypass that environment and cl.exe could not find Windows headers.
        $buildPreset = "$configurePreset-$($Configuration.ToLowerInvariant())"
        $buildArgs = @('--build', '--preset', $buildPreset, '--parallel')
        if ($Jobs -gt 0) {
            $buildArgs = @('--build', '--preset', $buildPreset, '--parallel', "$Jobs")
        }
        Write-Host ''
        Write-Host "Building build preset '$buildPreset' ..." -ForegroundColor Cyan
        Write-Host ("cmake " + ($buildArgs -join ' '))
        & cmake @buildArgs
    }
    else {
        $buildArgs = [System.Collections.Generic.List[string]]::new()
        $buildArgs.Add('--build'); $buildArgs.Add($buildDir)
        $buildArgs.Add('--config'); $buildArgs.Add($Configuration)
        $buildArgs.Add('--parallel')
        if ($Jobs -gt 0) { $buildArgs.Add([string] $Jobs) }

        Write-Host ''
        Write-Host "Building preset '$configurePreset' ($Configuration) ..." -ForegroundColor Cyan
        Write-Host ("cmake " + ($buildArgs -join ' '))
        & cmake @buildArgs
    }
    if ($LASTEXITCODE -ne 0) {
        throw "CMake build failed with exit code $LASTEXITCODE"
    }
    Write-Host "Build finished: $buildDir" -ForegroundColor Green
}
finally {
    Pop-Location
}
