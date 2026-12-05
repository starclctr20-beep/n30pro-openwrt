<#
.SYNOPSIS
  Configure BitLocker auto-unlock on an OpenWrt router (Windows client).
.DESCRIPTION
  The router password is typed at the scp/ssh prompts. BitLocker passwords are
  typed on the router side and never stored on this computer.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\bitlocker-autounlock-windows.ps1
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

foreach ($cmd in 'ssh','scp') {
    if (-not (Get-Command $cmd -ErrorAction SilentlyContinue)) {
        Write-Error "未找到 $cmd。请先在“设置 → 应用 → 可选功能”中安装 OpenSSH 客户端。"
    }
}

$url = 'https://raw.githubusercontent.com/starclctr20-beep/n30pro-openwrt/main/tools/bitlocker-remote-install.sh'
$tmp = Join-Path $env:TEMP ("bitlk-{0}.sh" -f ([guid]::NewGuid().ToString('N')))
try {
    Write-Host "下载安装脚本…"
    Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $tmp

    Write-Host "上传到路由器（先输一次路由器密码）…"
    & scp -O -q $tmp "root@${Router}:/tmp/bitlk-install.sh"

    Write-Host "开始配置（再输一次路由器密码，然后按提示输入 BitLocker 密码）…"
    & ssh -t "root@${Router}" "sh /tmp/bitlk-install.sh; rm -f /tmp/bitlk-install.sh"
}
finally {
    Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
}
