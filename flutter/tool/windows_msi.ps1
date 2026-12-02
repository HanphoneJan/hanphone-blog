# 用 WiX Toolset 3.x 生成 MSI（Windows CI 手动任务）。
#
# 前置：choco install wixtoolset -y
# 用法：
#   powershell -File tool/windows_msi.ps1 -Version 1.0.0
param(
  [string]$Version = "1.0.0",
  [string]$ReleaseDir = "build\windows\x64\runner\Release"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$wixCandidates = @(
  "C:\Program Files (x86)\WiX Toolset v3.14\bin",
  "C:\Program Files (x86)\WiX Toolset v3.11\bin"
)
$wixBin = $wixCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $wixBin) {
  $heat = Get-Command heat.exe -ErrorAction SilentlyContinue
  if ($heat) { $wixBin = Split-Path -Parent $heat.Source }
}
if (-not $wixBin) { throw "找不到 WiX Toolset（heat.exe/candle.exe/light.exe）" }

$release = Join-Path $root $ReleaseDir
if (-not (Test-Path (Join-Path $release "hanphone_blog.exe"))) {
  throw "找不到 $release\hanphone_blog.exe，先 flutter build windows --release"
}

$outDir = Join-Path $root "build\package"
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
$filesWxs = Join-Path $outDir "Files.wxs"
$productWxs = Join-Path $root "tool\windows\Product.wxs"
$msi = Join-Path $outDir "hanphone-blog_${Version}_windows-x64.msi"

& (Join-Path $wixBin "heat.exe") dir $release `
  -cg AppFiles -gg -g1 -sfrag -srd -dr INSTALLDIR `
  -var var.SourceDir -arch x64 -out $filesWxs
if ($LASTEXITCODE -ne 0) { throw "heat 失败" }

$wixobjDir = Join-Path $outDir "wixobj"
New-Item -ItemType Directory -Force -Path $wixobjDir | Out-Null
& (Join-Path $wixBin "candle.exe") -arch x64 `
  "-dSourceDir=$release" "-dProductVersion=$Version" `
  -out (Join-Path $wixobjDir "product.wixobj") $productWxs
if ($LASTEXITCODE -ne 0) { throw "candle Product 失败" }

& (Join-Path $wixBin "candle.exe") -arch x64 `
  "-dSourceDir=$release" "-dProductVersion=$Version" `
  -out (Join-Path $wixobjDir "files.wixobj") $filesWxs
if ($LASTEXITCODE -ne 0) { throw "candle Files 失败" }

& (Join-Path $wixBin "light.exe") -sice:ICE61 -sice:ICE64 `
  -out $msi `
  (Join-Path $wixobjDir "product.wixobj") `
  (Join-Path $wixobjDir "files.wixobj")
if ($LASTEXITCODE -ne 0) { throw "light 失败" }

Write-Host "msi: $msi"
