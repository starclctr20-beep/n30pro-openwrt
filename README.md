# Netcore N30 Pro OpenWrt 固件（GitHub Actions 云编译）

![Build](https://github.com/starclctr20-beep/n30pro-openwrt/actions/workflows/build.yml/badge.svg)

用 GitHub Actions 为 **Netcore N30 Pro** 云编译 OpenWrt 固件，不需要本地 Linux 环境。
基于 **OpenWrt 官方 main（内核 6.18.66）+ PR #24316 设备补丁**，产物包含 USB 3.0 存储、
NTFS3 读写、SMB 共享、BitLocker 解锁和**内置简体中文 LuCI**，刷完即可当轻量 NAS 使用。

> ⚠️ 本项目是**非官方构建**。OpenWrt 上游尚未合并 N30 Pro 支持（PR #24316 仍处于 open 状态），
> 固件基于官方 main + 社区设备补丁编译，刷机风险请自行评估。

---

## 支持的设备

| 项目 | 规格 |
|---|---|
| 型号 | **Netcore N30 Pro**（别名 netis NX35U） |
| SoC | MediaTek MT7981B（Filogic 820，2×Cortex-A53） |
| 无线 | MT7981B + MT7976CN，Wi-Fi 6，AX3000（2.4G 574 + 5G 2402 Mbps） |
| 内存 / 闪存 | 512 MB DDR3 / 128 MB SPI-NAND |
| 网口 | 1× Gigabit WAN + 4× Gigabit LAN（MT7531AE） |
| USB | 1× USB 3.0 |
| 固件架构 | `mediatek/filogic`，`aarch64_cortex-a53` |

> 注意：**netis NX30 V2 不适用**。两者外观相近，但 NX30 V2 没有 USB、只有 3 个 LAN，
> 且 DTS 不同，刷错会丢失 USB/网口功能。

---

## 已集成的功能

- **无线**：开源 `mt76` 驱动，2.4G / 5G 双频 Wi-Fi 6，支持 HE20/HE40/HE80
- **USB 3.0**：`kmod-usb3`、`kmod-usb-storage`、`kmod-usb-storage-uas`
- **文件系统**：NTFS3（内核态读写）、exFAT、VFAT/FAT32
- **自动挂载**：`block-mount`
- **网络共享**：`samba4`（SMB/CIFS）+ `luci-app-samba4`，也保留 `ksmbd` 可选
- **BitLocker**：`kmod-dm`（含 dm-crypt）、`kmod-crypto-user`、`cryptsetup`
- **Web 管理**：LuCI + **内置简体中文**（`CONFIG_LUCI_LANG_zh_Hans=y`）
- **调试工具**：`usbutils`（`lsusb`）

> 构建源为 `openwrt/openwrt` main（pin 在 `60c7bca`，内核 **6.18.66**），
> 与官方 snapshot 内核一致，理论上可直接安装官方 kmod；关键驱动仍已编进镜像，开箱即用。

---

## 固件文件

| 文件 | 说明 |
|---|---|
| `openwrt-mediatek-filogic-netcore_n30-pro-squashfs-sysupgrade.itb` | 正式系统，日常升级用这个 |
| `openwrt-mediatek-filogic-netcore_n30-pro-initramfs.itb` | 内存系统，TFTP/U-Boot 恢复用 |
| `openwrt-mediatek-filogic-netcore_n30-pro-spim-nand-preloader.bin` | BL2 预引导（一般不需要动） |
| `openwrt-mediatek-filogic-netcore_n30-pro-spim-nand-bl31-uboot.fip` | U-Boot（一般不需要动） |
| `profiles.json` / `sha256sums` | 设备信息与校验值 |

---

## 自己编译（GitHub Actions）

1. **Fork** 本仓库（或直接使用本仓库）。
2. 进入 **Actions** → 选择 `Build OpenWrt for Netcore N30 Pro` → **Run workflow**。
   （推送到 `main` 也会自动触发。）
3. 等待约 **1–1.5 小时**。
4. 在 run 页面底部 **Artifacts** 下载 `openwrt-netcore-n30-pro`。

构建环境为 GitHub 托管的 `ubuntu-22.04`，公开仓库的 Actions 免费。

### 自定义软件包

编辑 `.github/workflows/build.yml` 中的 `.config` 段，例如加入 `CONFIG_PACKAGE_xxx=y`，
再提交即可重新编译：

```ini
CONFIG_TARGET_mediatek=y
CONFIG_TARGET_mediatek_filogic=y
CONFIG_TARGET_MULTI_PROFILE=y
CONFIG_TARGET_DEVICE_mediatek_filogic_DEVICE_netcore_n30-pro=y
CONFIG_PACKAGE_luci=y
CONFIG_PACKAGE_luci-ssl=y
CONFIG_LUCI_LANG_zh_Hans=y
CONFIG_PACKAGE_kmod-usb-storage=y
CONFIG_PACKAGE_kmod-fs-ntfs3=y
CONFIG_PACKAGE_kmod-dm=y
CONFIG_PACKAGE_kmod-crypto-user=y
CONFIG_PACKAGE_cryptsetup=y
CONFIG_PACKAGE_samba4-server=y
CONFIG_PACKAGE_luci-app-samba4=y
```

> `CONFIG_TARGET_MULTI_PROFILE=y` 必须保留，否则设备选择项不会出现在 Kconfig 里。
> 中文必须用 `CONFIG_LUCI_LANG_zh_Hans=y`；单独写 `CONFIG_PACKAGE_luci-i18n-*-zh-cn`
> 是无效的，这些是 hidden 包。

---

## 刷机

### 已经在跑本固件（N30 Pro）

普通升级，保留配置：

```sh
sysupgrade /tmp/openwrt-mediatek-filogic-netcore_n30-pro-squashfs-sysupgrade.itb
```

或在 LuCI：**系统 → 备份/升级 → 刷写新固件**，勾选“保留配置”。

不要加 `-n`，否则 Wi-Fi、密码等配置会丢失。

### 从 netis NX30 V2 固件迁移

board 是 `netis,nx30v2`，与目标 `netcore,n30-pro` 不一致，需要强制：

```sh
sysupgrade -F /tmp/openwrt-mediatek-filogic-netcore_n30-pro-squashfs-sysupgrade.itb
```

或断电按住 Reset 进入 U-Boot 恢复页（`http://192.168.1.1`）上传 `.itb`。

### 从原厂固件首次刷入

需要先通过 SSH/TFTP 写入 OpenWrt 的 preloader + U-Boot，再引导 initramfs 安装 sysupgrade，
流程见上游适配提交：
<https://github.com/openwrt/openwrt/pull/24316>

---

## 刷完之后的 USB / NTFS / SMB

### 1. 挂载 NTFS 盘（不用格式化）

```sh
mkdir -p /mnt/usb
mount -t ntfs3 -o rw,uid=0,gid=0,umask=000 /dev/sda1 /mnt/usb
```

开机自动挂载，写入 `/etc/config/fstab`：

```
config mount
    option target   '/mnt/usb'
    option device   '/dev/sda1'
    option fstype   'ntfs3'
    option options  'rw,uid=0,gid=0,umask=000'
    option enabled  '1'
```

### 2. 共享给局域网

LuCI：**服务 → 网络共享**，添加共享目录 `/mnt/usb`，按需允许匿名访问或创建账号。

macOS Finder：**前往 → 连接服务器**：

```
smb://192.168.2.1
```

Mac 通过 SMB 访问，本机不需要安装任何 NTFS 驱动。

### 3. BitLocker 加密盘（可选）

```sh
cryptsetup open --type bitlk /dev/sdaX bitlk
mount -t ntfs3 /dev/mapper/bitlk /mnt/bitlk
```

需要密码或 48 位恢复密钥；纯 TPM 自动解锁的 BitLocker 通常无法在 Linux 上解锁。

---

## BitLocker 自动解锁（可选）

如果不想每次插盘都手动输密码，可以用 `tools/` 里的脚本配置自动解锁。

**前提**：固件包含 `cryptsetup` 和 `dm-zero`（本仓库 2026-12-05 之后的构建已包含）。

### macOS

```bash
bash tools/bitlocker-autounlock-mac.sh
# 或直接指定地址
bash tools/bitlocker-autounlock-mac.sh 192.168.2.1
```

### Windows（PowerShell）

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\bitlocker-autounlock-windows.ps1
```

### 流程

1. 自动检测默认网关作为 OpenWrt 地址，也可以手动输入；
2. 提示输入**路由器 root 密码**（ssh 交互输入，不落盘）；
3. 脚本在路由器上检测所有 BitLocker 分区，逐个提示输入 **BitLocker 密码**（最多试 3 次）；
4. 密码验证通过后加密保存到 `/etc/bitlk/keys/<UUID>.enc`；
5. 安装 hotplug 脚本：插盘自动 `cryptsetup open` + 挂载到 `/mnt/bitlk/<UUID>`；
6. 可选添加 SMB 共享 `bitlk`（指向 `/mnt/bitlk`）。

### 安全说明

- 密钥使用 **AES-256-CBC** 加密，master key 在 `/etc/bitlk/master.key`（权限 600）；
- 但 master key 也在同一台路由器上，所以这属于**混淆**，不能防住拿到 root 或拆走闪存的人；
- 真正安全的做法仍然是每次手动输入密码；
- 如果盘会随身携带，不建议启用自动解锁。

### 手动卸载

```sh
umount /mnt/bitlk/<UUID>
cryptsetup close bitlk_<UUID>
```

---

## 已知限制

- **非官方支持**：上游 PR 未合并，固件基于社区分支，功能与稳定性以实际测试为准。
- **快照版本**：版本号为 `SNAPSHOT`，软件包跟随构建时的 feeds，不保证长期可复现。
- **开源无线驱动**：使用 `mt76`，部分场景吞吐/兼容性可能不如厂商闭源驱动。
- **跨型号刷机有风险**：刷错固件可能需要 UART + `mtk_uartboot` 救砖，请先备份。
- **BitLocker**：依赖 `cryptsetup --type bitlk`，需要密码/恢复密钥，TPM-only 场景可能失败。
- **补丁来源**：设备补丁来自 PR #24316（尚未合并），应用时使用 `patch --fuzz=3`。
- 仅提供 **arm64（aarch64）** 镜像。

---

## 致谢

- [OpenWrt](https://openwrt.org/) 项目
- [bfdeh/openwrt](https://github.com/bfdeh/openwrt) 的 N30 Pro 适配（PR #24316）
- [cryptsetup](https://gitlab.com/cryptsetup/cryptsetup)（BitLocker 支持）
- [Samba](https://www.samba.org/)、[ksmbd](https://github.com/cifsd-team/ksmbd) 与 LuCI 社区

---

## 免责声明

刷机有风险，包括但不限于变砖、数据丢失、失去保修。请自行备份原厂分区与重要数据，
并在了解风险的前提下操作。本项目不承担任何直接或间接责任。

构建脚本以 MIT 协议提供；固件本身遵循 OpenWrt 的 GPL-2.0 协议。
