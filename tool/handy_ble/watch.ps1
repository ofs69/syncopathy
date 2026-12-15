# Run from any directory with PowerShell on Windows. No Flutter session needed.
param([ValidateRange(5, 3600)][int]$Seconds = 120)

$ErrorActionPreference = 'Stop'
$framework = Join-Path $env:SystemRoot 'Microsoft.NET\Framework64\v4.0.30319'
$metadata = Join-Path $env:SystemRoot 'System32\WinMetadata'
$output = Join-Path $PSScriptRoot '..\..\build\handy_ble'
New-Item -ItemType Directory -Force -Path $output | Out-Null
$exe = Join-Path $output 'WatchHandy.exe'
$references = @(
    "$framework\System.Runtime.dll"
    "$framework\System.Runtime.InteropServices.WindowsRuntime.dll"
    "$framework\System.Runtime.WindowsRuntime.dll"
    "$framework\System.Threading.Tasks.dll"
    "$framework\System.Collections.dll"
    "$metadata\Windows.Devices.winmd"
    "$metadata\Windows.Foundation.winmd"
    "$metadata\Windows.Storage.winmd"
) | ForEach-Object { "/r:$_" }

& "$framework\csc.exe" /nologo /target:exe "/out:$exe" $references "$PSScriptRoot\WatchHandy.cs"
if ($LASTEXITCODE -ne 0) { throw 'Could not compile the Windows Bluetooth watcher.' }
& $exe $Seconds
if ($LASTEXITCODE -ne 0) { throw 'The Windows Bluetooth watcher failed.' }
