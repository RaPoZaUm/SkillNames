# Builds the Nexus package for Skill Names.
# Usage (from the repo root):  pwsh tools\build.ps1 -Version 1.0.3
# Output: release\SkillNames-<Version>.zip, laid out to extract into the game folder.
param([Parameter(Mandatory)][string]$Version)
$ErrorActionPreference = "Stop"
$root   = Split-Path $PSScriptRoot -Parent
$out    = Join-Path $root "release"
$stage  = Join-Path $out "stage"
$modDir = Join-Path $stage "Dawnwalker\Binaries\Win64\ue4ss\Mods\SkillNames"

if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Force (Join-Path $modDir "Scripts") | Out-Null

# files that ship (config.ini is created by the mod on first start, never shipped)
New-Item -ItemType File (Join-Path $modDir "enabled.txt") | Out-Null
Copy-Item (Join-Path $root "mod_settings.ini")     $modDir
Copy-Item (Join-Path $root "README.md")            $modDir
Copy-Item (Join-Path $root "Scripts\dmm_api.lua")  (Join-Path $modDir "Scripts")
$main = Get-Content (Join-Path $root "Scripts\main.lua") -Raw
$main = [regex]::Replace($main, 'local VERSION = "[^"]*"', "local VERSION = `"$Version`"", 1)
[IO.File]::WriteAllText((Join-Path $modDir "Scripts\main.lua"), $main)

# checks: Lua structure, and no local paths or account names in shipped files
& python -I (Join-Path $PSScriptRoot "lua_blockcheck.py") (Get-ChildItem (Join-Path $modDir "Scripts") -Filter *.lua).FullName
if ($LASTEXITCODE -ne 0) { throw "Lua check failed" }
$patterns = @([regex]::Escape($env:USERPROFILE), [regex]::Escape($env:USERNAME + "\"), 'OneDrive', 'C:\\Users')
$leaks = Get-ChildItem $modDir -Recurse -File | Select-String -Pattern $patterns
if ($leaks) { $leaks | ForEach-Object { "$($_.Path):$($_.LineNumber): $($_.Line.Trim())" }; throw "local data found in package" }

$zip = Join-Path $out "SkillNames-$Version.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path (Join-Path $stage "Dawnwalker") -DestinationPath $zip
"Built $zip"
Get-ChildItem $modDir -Recurse -File | ForEach-Object { "  " + $_.FullName.Substring($stage.Length + 1) + "  " + $_.Length }
