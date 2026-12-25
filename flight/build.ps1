$ErrorActionPreference = 'Stop'
$work = Join-Path $PSScriptRoot '.build'
$bindings = Join-Path $work 'godot-cpp'
$build = Join-Path $work 'win64'
$revision = '27d9dd23c83871e0619fca5dc2cddfbfd69e926a'
New-Item -ItemType Directory -Force -Path $work | Out-Null
New-Item -ItemType File -Force -Path (Join-Path $work '.gdignore') | Out-Null
if (-not (Test-Path -LiteralPath (Join-Path $bindings 'CMakeLists.txt'))) {
    git init --quiet $bindings
    if ($LASTEXITCODE) { throw 'git init failed' }
    git -C $bindings fetch --depth 1 https://github.com/godotengine/godot-cpp.git $revision
    if ($LASTEXITCODE) { throw 'godot-cpp download failed' }
    git -C $bindings checkout --detach $revision
    if ($LASTEXITCODE) { throw 'godot-cpp checkout failed' }
}
if ((git -C $bindings rev-parse HEAD) -ne $revision) { throw 'Unexpected godot-cpp version' }
$finder = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$vs = & $finder -latest -products '*' -version '[17.0,18.0)' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $vs) { throw 'Visual Studio 2022 C++ tools required' }
$cmake = Join-Path $vs 'Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe'
if (-not (Test-Path -LiteralPath $cmake)) { $cmake = 'cmake.exe' }
& $cmake -S $PSScriptRoot -B $build -G 'Visual Studio 17 2022' -A x64
if ($LASTEXITCODE) { throw 'CMake configuration failed' }
& $cmake --build $build --config Release --target flight --parallel 4
if ($LASTEXITCODE) { throw 'C++ build failed' }
Copy-Item -LiteralPath (Join-Path $bindings 'LICENSE.md') -Destination (Join-Path $PSScriptRoot 'bin/godot-cpp-LICENSE.md')
