# For the disposable Windows runner only. Never run against an existing install.
$ErrorActionPreference = 'Stop'
if ($env:TEST_RUNNER -ne 'github-hosted') { throw 'Requires a hosted GitHub runner' }
$work = Join-Path $env:RUNNER_TEMP 'Meguri тест'
New-Item $work -ItemType Directory | Out-Null
# The SDK installed by the build step must not mask a missing plugin or DLL.
Get-ChildItem Env: | Where-Object Name -Match '^(QT_|QML|XDG_|MEGURI_|KIOKU_|PYTHON)' |
    ForEach-Object { Remove-Item -LiteralPath "Env:$($_.Name)" }
$env:PATH = "$env:SystemRoot\System32;$env:SystemRoot"
$env:QT_QPA_PLATFORM = 'offscreen'
$env:QT_QUICK_BACKEND = 'software'
$env:MEGURI_NO_DAEMON = '1'

function Invoke-Checked($exe, $arguments) {
    $process = Start-Process -FilePath $exe -ArgumentList $arguments -PassThru -Wait
    if ($process.ExitCode -ne 0) { throw "$exe exited with $($process.ExitCode)" }
}

function Test-Meguri($exe) {
    Invoke-Checked $exe 'stats'
    $env:MEGURI_SCREENSHOT = Join-Path (Split-Path $exe) 'test.png'
    Invoke-Checked $exe '--demo'
    if ((Get-Item $env:MEGURI_SCREENSHOT).Length -lt 1024) { throw 'No demo screenshot' }
    Remove-Item -LiteralPath $env:MEGURI_SCREENSHOT
    Remove-Item Env:MEGURI_SCREENSHOT
}

$zip = Get-Item target/windows/Meguri-*-windows-x64.zip
Expand-Archive -LiteralPath $zip.FullName -DestinationPath $work
$portable = Join-Path $work 'meguri-srs'
Test-Meguri "$portable/meguri-srs.exe"
Get-Item "$portable/profile/data/meguri-srs/collection.db"
$installer = Get-Item target/windows/Meguri-*-setup.exe
$installed = Join-Path $work 'Installed'
$quiet = '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART'
Invoke-Checked $installer.FullName "$quiet /DIR=`"$installed`""
Test-Meguri "$installed/meguri-srs.exe"
$database = Join-Path $env:LOCALAPPDATA 'meguri-srs/collection.db'
$before = (Get-FileHash $database).Hash
Invoke-Checked "$installed/unins000.exe" $quiet
if (Test-Path "$installed/meguri-srs.exe") { throw 'Uninstall left the executable' }
if ((Get-FileHash $database).Hash -ne $before) { throw 'Uninstall changed the collection' }
