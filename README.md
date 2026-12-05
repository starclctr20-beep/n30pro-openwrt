# Netcore N30 Pro OpenWrt 固件（GitHub Actions 云编译）

![Build](https://github.com/starclctr20-beep/n30pro-openwrt/actions/workflows/build.yml/badge.svg)

用 GitHub Actions 为 **Netcore N30 Pro** 云编译 OpenWrt 固件，不需要本地 Linux 环境。
产物包含 USB 3.0 存储、NTFS3 读写、SMB 共享和简体中文 LuCI，刷完即可当轻量 NAS 使用。

> ⚠️ 本项目是**非官方构建**。OpenWrt 上游尚未合并 N30 Pro 支持（PR #24316 仍处于 open 状态），
> 固件基于社区适配分支编译，刷机风险请自行评估。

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
- **网络共享**：`ksmbd`（SMB/CIFS）+ `luci-app-ksmbd` 图形配置
- **Web 管理**：LuCI + 简体中文语言包
- **调试工具**：`usbutils`（`lsusb`）

> 内核模块（kmod）与内核版本强绑定，官方 snapshot 的 kmods 与本地内核版本不一致，
> 因此这些驱动**直接编进镜像**，刷完即可用，不需要额外安装。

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
CONFIG_PACKAGE_luci-i18n-base-zh-cn=y
CONFIG_PACKAGE_kmod-usb-storage=y
CONFIG_PACKAGE_kmod-fs-ntfs3=y
CONFIG_PACKAGE_ksmbd-server=y
CONFIG_PACKAGE_luci-app-ksmbd=y
```

> `CONFIG_TARGET_MULTI_PROFILE=y` 必须保留，否则设备选择项不会出现在 Kconfig 里。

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

---

## 已知限制

- **非官方支持**：上游 PR 未合并，固件基于社区分支，功能与稳定性以实际测试为准。
- **快照版本**：版本号为 `SNAPSHOT`，软件包跟随构建时的 feeds，不保证长期可复现。
- **开源无线驱动**：使用 `mt76`，部分场景吞吐/兼容性可能不如厂商闭源驱动。
- **跨型号刷机有风险**：刷错固件可能需要 UART + `mtk_uartboot` 救砖，请先备份。
- 仅提供 **arm64（aarch64）** 镜像。

---

## 致谢

- [OpenWrt](https://openwrt.org/) 项目
- [bfdeh/openwrt](https://github.com/bfdeh/openwrt) 的 N30 Pro 适配（PR #24316）
- [ksmbd](https://github.com/cifsd-team/ksmbd) 与 LuCI 社区

---

## 免责声明

刷机有风险，包括但不限于变砖、数据丢失、失去保修。请自行备份原厂分区与重要数据，
并在了解风险的前提下操作。本项目不承担任何直接或间接责任。

构建脚本以 MIT 协议提供；固件本身遵循 OpenWrt 的 GPL-2.0 协议。
