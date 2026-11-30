# 在 Windows 当前用户下注册 hanphone:// 自定义 scheme（第三方登录回跳）。
#
# 用法（PowerShell）：
#   .\tool\register_scheme_windows.ps1
#   .\tool\register_scheme_windows.ps1 -ExePath "C:\path\to\hanphone_blog.exe"
#
# 正式安装包会把这部分写进安装器；本脚本用于开发期联调。

param(
  [string]$ExePath = (Resolve-Path (Join-Path $PSScriptRoot "..\build\windows\x64\runner\Release\hanphone_blog.exe") -ErrorAction SilentlyContinue)
)

if (-not $ExePath -or -not (Test-Path $ExePath)) {
  Write-Error "找不到可执行文件，请先 flutter build windows --release，或用 -ExePath 指定。"
  exit 1
}

$scheme = "HKCU:\Software\Classes\hanphone"
New-Item -Path $scheme -Force | Out-Null
Set-ItemProperty -Path $scheme -Name "(Default)" -Value "URL:hanphone"
New-ItemProperty -Path $scheme -Name "URL Protocol" -Value "" -PropertyType String -Force | Out-Null

$command = Join-Path $scheme "shell\open\command"
New-Item -Path $command -Force | Out-Null
Set-ItemProperty -Path $command -Name "(Default)" -Value "`"$ExePath`" `"%1`""

Write-Host "已注册 hanphone:// → $ExePath"
Write-Host "验证：Start-Process 'hanphone://oauth/callback?code=test'"
