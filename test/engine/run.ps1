# Runs every plugin on a real dedicated server with Shine. Needs no Steam login and sends no web requests.
# Exit code 0 when every check passed, 2 when it could not run.
#
#   test\engine\run.ps1 -Server <server.exe> [-Game <checkout of the game Lua>] [-Shine <checkout of Shine>]
#
# The server has to be built from an engine that fits the Lua in -Game, and -Game needs a directories.txt
# that points to the installed game.
param(
    [Parameter(Mandatory)] [string] $Server,
    [string] $Game = "$PSScriptRoot\..\..\..\ns2",
    [string] $Shine = "$PSScriptRoot\..\..\..\Shine",
    [string] $Map = 'ns2_veil',
    [int] $Port = 27215,
    [int] $TimeoutSeconds = 60
)
$ErrorActionPreference = 'Stop'

$epsilon = (Resolve-Path "$PSScriptRoot\..\..").Path
$Server = (Resolve-Path $Server).Path
$Game = (Resolve-Path $Game).Path
$Shine = (Resolve-Path $Shine).Path
$out = Join-Path ([IO.Path]::GetTempPath()) "epsilon-engine-test-$PID"

$running = @(Get-Process server -ErrorAction Ignore)
if ($running.Count -gt 0) {
    Write-Host "Another server is running (pid $($running.Id -join ', ')). Two servers on one machine disturb each other, try again later."
    exit 2
}

# The server keeps only the last -addpath, so everything goes into one folder.
# A second run in the same shell has the same $PID and would read the log of the first.
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
New-Item -ItemType Directory -Force "$out\logs", "$out\config", "$out\mod" | Out-Null
foreach ($source in $Shine, $epsilon, "$PSScriptRoot\mod") {
    Get-ChildItem $source -Directory | Where-Object Name -In 'lua', 'locale', 'ui' |
        Copy-Item -Destination "$out\mod" -Recurse -Force
}
$plugins = Get-ChildItem "$epsilon\lua\shine\extensions" | ForEach-Object { "`"$($_.BaseName.ToLower())`"" }
Set-Content "$out\mod\lua\EpsilonEngineTest_Plugins.lua" "return { $($plugins -join ', ') }"

# -hidden keeps the server off Steam. -config_path keeps the configs of the checkout untouched.
$arguments = @('-name', 'enginetest', '-hidden', '-insecure', '-map', $Map, '-limit', 8, '-port', $Port,
    '-logdir', "`"$out\logs`"", '-config_path', "`"$out\config`"", '-addpath', "`"$out\mod`"")

$path = $env:PATH
$env:PATH = "$(Split-Path $Server);$Game;$Game\x64;$path"
try {
    $process = Start-Process $Server -ArgumentList $arguments -WorkingDirectory $Game -PassThru -WindowStyle Hidden `
        -RedirectStandardOutput "$out\stdout.txt" -RedirectStandardError "$out\stderr.txt"
} finally {
    $env:PATH = $path
}

$log = "$out\logs\log-Server*.txt"
$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
$done = $false
try {
    while (-not $done -and -not $process.HasExited -and (Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 500
        if (-not (Test-Path $log)) { continue }
        $done = Select-String -Path $log -Pattern 'ENGINETEST|DONE' -SimpleMatch -Quiet
        if (Select-String -Path $log -Pattern 'Script Error #50:' -SimpleMatch -Quiet) {
            Write-Host 'Stopped after 50 script errors. Does the server fit the Lua in -Game?'
            break
        }
    }
} finally {
    if ($process.HasExited) {
        Write-Host "The server stopped with exit code $($process.ExitCode)."
    } else {
        Stop-Process -Id $process.Id -Force -Confirm:$false
        $process.WaitForExit()
    }
    Remove-Item "$out\mod" -Recurse -Force -ErrorAction Continue
}

$lines = if (Test-Path $log) { Get-Content $log } else { @() }
$checks = @($lines -match 'ENGINETEST\|')
$checks | ForEach-Object { ($_ -replace '^.*ENGINETEST\|', '') -replace '\|', ' ' }
$errors = @($lines -match 'Script Error #' -replace '^.*Script Error #\d+: ' | Select-Object -Unique -First 5)
$errors | ForEach-Object { "Script error: $_" }
if (-not $done) { "The checks did not finish." }
"Log: $out\logs"

if (-not $done) { exit 2 }
exit [int]($checks.Count -lt 2 -or $errors.Count -gt 0 -or @($checks -match '\|FAIL\|').Count -gt 0)
