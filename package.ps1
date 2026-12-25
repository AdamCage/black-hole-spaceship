# Build and test a standalone Windows release using the matching export template.
param(
    [string]$Godot = "$env:USERPROFILE\.codex\tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe",
    [switch]$UseExistingBuild
)
$ErrorActionPreference = 'Stop'
Push-Location -LiteralPath $PSScriptRoot
try {
    $bin = Join-Path $PSScriptRoot "build\Horizon"
    New-Item -ItemType Directory -Force -Path $bin | Out-Null
    New-Item -ItemType File -Force -Path (Join-Path $PSScriptRoot 'build\.gdignore') | Out-Null
    if (-not $UseExistingBuild) {
        & $Godot --headless --path . --import
        if ($LASTEXITCODE) {throw 'Failed import'}
        foreach ($suite in @('flight/tests/flight_test.gd','tests/scene_test.gd')) {
            & $Godot --headless --path . --script "res://$suite"
            if ($LASTEXITCODE) {throw "Failed tests $suite"}
        }
        python tests/optics.py
        if ($LASTEXITCODE) {throw 'Failed ray tests'}
        & $Godot --headless --path . --export-release "Windows Desktop" (Join-Path $bin 'Horizon.exe')
        if ($LASTEXITCODE) {throw 'Failed export'}
    }
    $godotDir = Split-Path -Parent (Resolve-Path -LiteralPath $Godot).Path
    Copy-Item -LiteralPath (Join-Path $godotDir 'LICENSE.txt') -Destination (Join-Path $bin 'Godot-License.txt')
    Copy-Item -LiteralPath (Join-Path $godotDir 'COPYRIGHT.txt') -Destination (Join-Path $bin 'Godot-Third-Party.txt')
    Copy-Item -LiteralPath 'flight/bin/godot-cpp-LICENSE.md','TESTS.md' -Destination $bin
    $guide = (Get-Content -LiteralPath 'README.md' -Raw -Encoding utf8).Split('## Разработка')[0]
    $guide.Replace('build/Horizon/Horizon.exe','Horizon.exe') | Set-Content -Encoding utf8 -LiteralPath (Join-Path $bin 'README.txt')
    $names=@('Horizon.exe','flight.dll','Godot-License.txt','Godot-Third-Party.txt','godot-cpp-LICENSE.md','README.txt','TESTS.md')
    $paths=foreach($name in $names) { (Resolve-Path -LiteralPath (Join-Path $bin $name)).Path }
    $zip = Join-Path $PSScriptRoot 'build\Horizon-0.1-Windows-x64.zip'
    Compress-Archive -LiteralPath $paths -DestinationPath $zip -Force
    python -c "import zipfile,sys; z=zipfile.ZipFile(sys.argv[1]); assert {x.filename for x in z.infolist()}==set(sys.argv[2:]); assert z.testzip() is None; print('Checked release',len(z.infolist()),'files')" $zip @names
    if ($LASTEXITCODE) {throw 'Failed package verification'}
} finally {
    Pop-Location
}
