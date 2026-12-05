<#
.SYNOPSIS
  Configure BitLocker auto-unlock on an OpenWrt router (Windows client).

.DESCRIPTION
  The router password is typed at the ssh prompt. BitLocker passwords are
  typed on the router side and never stored on this computer.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\bitlocker-autounlock-windows.ps1
  powershell -ExecutionPolicy Bypass -File .\bitlocker-autounlock-windows.ps1 192.168.2.1
#>
param([string]$Router)

$ErrorActionPreference = 'Stop'

if (-not $Router) {
    $gw = (Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
           Sort-Object RouteMetric | Select-Object -First 1).NextHop
    $def = if ($gw) { $gw } else { '192.168.2.1' }
    $inputHost = Read-Host "OpenWrt 地址 [$def]"
    $Router = if ($inputHost) { $inputHost } else { $def }
}

if (-not (Get-Command ssh -ErrorAction SilentlyContinue)) {
    Write-Error "未找到 ssh。请先在“设置 → 应用 → 可选功能”中安装 OpenSSH 客户端。"
}

$url = 'https://raw.githubusercontent.com/starclctr20-beep/n30pro-openwrt/main/tools/bitlocker-remote-install.sh'
$tmp = Join-Path $env:TEMP ("bitlk-{0}.sh" -f ([guid]::NewGuid().ToString('N')))
try {
    Write-Host "下载安装脚本…"
    Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $tmp
    Write-Host "连接 root@${Router}（接下来输入路由器密码）"
    cmd.exe /c "type `"$tmp`" | ssh -t root@${Router} sh -s"
}
finally {
    Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
}
