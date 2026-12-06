# Netcore N30 Pro OpenWrt 构建

本仓库提供磊科 N30 Pro 的 OpenWrt 构建配置及预编译固件。OpenWrt 官方尚未合并该设备的支持（PR #24316），现有第三方固件在 USB 3.0、简体中文等方面也存在缺失，因此本项目基于 OpenWrt 官方 main 自行构建。

构建源固定为 OpenWrt main 的 `60c7bca`（Linux 6.18.66），并应用 N30 Pro 设备补丁。固件集成 USB 3.0、NTFS3、Samba、BitLocker 解锁、OpenAppFilter 应用过滤和简体中文 LuCI，可作为轻量 NAS 使用。

> 本项目不是 OpenWrt 官方固件。刷机可能导致设备无法启动或数据丢失，请先备份原厂分区和重要数据。

## 硬件规格

| 项目 | 参数 |
|---|---|
| 型号 | 磊科 Netcore N30 Pro（别名 netis NX35U） |
| SoC | MediaTek MT7981B，双核 Cortex-A53 |
| 无线 | MT7981B + MT7976CN，Wi-Fi 6，AX3000 |
| 内存 / 闪存 | 512MB DDR3 / 128MB SPI-NAND |
| 网口 | 1 个千兆 WAN + 4 个千兆 LAN |
| USB | 1 个 USB 3.0 |

**机型识别**：netis NX30 V2 外观与 N30 Pro 接近，但没有 USB 接口，只有 3 个 LAN 口，DTS 也不同。刷入错误机型会导致 USB 和第四个网口不可用。

## 固件组成

- 无线驱动使用开源 mt76，2.4GHz / 5GHz 均可用，支持 HE20 / HE40 / HE80
- USB 3.0：包含 `kmod-usb-storage`、`uas`
- 文件系统：NTFS3（读写）、exFAT、FAT32
- 自动挂载：`block-mount`
- 文件共享：Samba4，同时保留 ksmbd
- BitLocker：`cryptsetup` + `dm-zero`
- 应用过滤：OpenAppFilter（OAF），按应用进行 DPI 识别和拦截
- LuCI 简体中文
- 常用调试工具，如 `lsusb`

内核模块均编入镜像，不依赖软件源。

## 构建

1. Fork 本仓库。
2. 进入 Actions，选择 `Build OpenWrt for Netcore N30 Pro`，点击 Run workflow。向 `main` 推送 workflow 变更也会触发构建。
3. 构建耗时约 1.5 小时。
4. 在运行页面底部下载 `openwrt-netcore-n30-pro` 产物。

公开仓库的 Actions 不产生费用。产物保留 30 天，重要版本应自行存档。

已编译固件见 [Releases](https://github.com/starclctr20-beep/n30pro-openwrt/releases)，当前最新版本为 `v2026.12.06-6.18.66-oaf`。

### 增加软件包

编辑 `.github/workflows/build.yml` 中的 `.config`，加入对应的 `CONFIG_PACKAGE_xxx=y` 后提交即可重新构建。

以下两项不可删除：

```ini
CONFIG_TARGET_MULTI_PROFILE=y
CONFIG_LUCI_LANG_zh_Hans=y
```

`CONFIG_TARGET_MULTI_PROFILE` 用于启用多设备配置，否则设备选项不会出现；`CONFIG_LUCI_LANG_zh_Hans` 是 LuCI 中文支持的总开关。单独选择 `CONFIG_PACKAGE_luci-i18n-*-zh-cn` 无效，因为这些包是 hidden 包。

OAF 为第三方软件，workflow 会将 `destan19/OpenAppFilter` 克隆到 `openwrt/package/OpenAppFilter`，再选择 `CONFIG_PACKAGE_luci-app-oaf`、`kmod-oaf` 和 `appfilter`。升级 OAF 时修改克隆步骤即可。

## 刷机

### 已运行本固件

常规升级并保留配置：

```sh
sysupgrade /tmp/openwrt-mediatek-filogic-netcore_n30-pro-squashfs-sysupgrade.itb
```

也可在 LuCI 的“系统 → 备份/升级”中上传固件，并勾选“保留配置”。不要添加 `-n`，否则 Wi-Fi、root 密码和共享配置都会被清除。

### 从 netis NX30 V2 固件迁移

设备 board 名不匹配，需要强制刷写：

```sh
sysupgrade -F /tmp/openwrt-mediatek-filogic-netcore_n30-pro-squashfs-sysupgrade.itb
```

也可按住 Reset 上电进入 U-Boot 恢复页（`192.168.1.1`），上传 `.itb` 文件。

### 原厂固件首次刷入

需先通过 SSH 或 TFTP 写入 preloader 和 U-Boot，再用 initramfs 引导并安装 sysupgrade。具体步骤见上游提交：
<https://github.com/openwrt/openwrt/pull/24316>

### 刷机后设置

刷机完成后应设置时区，否则 OAF 的时间段规则会按 UTC 执行；设置方法见“规则时间与系统时区”。

## 存储与共享

NTFS 分区无需格式化：

```sh
mkdir -p /mnt/usb
mount -t ntfs3 -o rw,uid=0,gid=0,umask=000,iocharset=utf8 /dev/sda1 /mnt/usb
```

开机自动挂载可写入 `/etc/config/fstab`：

```
config mount
    option target   '/mnt/usb'
    option device   '/dev/sda1'
    option fstype   'ntfs3'
    option options  'rw,uid=0,gid=0,umask=000,iocharset=utf8'
    option enabled  '1'
```

Samba 共享在 LuCI 的“服务 → 网络共享”中添加，路径填写 `/mnt/usb`。macOS 可通过 Finder 的“前往 → 连接服务器”访问：

```
smb://192.168.2.1
```

macOS 使用系统自带 SMB 客户端即可，无需额外安装 NTFS 驱动。

## BitLocker 磁盘

手动解锁：

```sh
cryptsetup open --type bitlk /dev/sda1 bitlk
mount -t ntfs3 /dev/mapper/bitlk /mnt/bitlk
```

挂载时需使用磁盘实际的 NTFS、exFAT 或 FAT32 类型；上例为 NTFS，FAT32 使用 `-t vfat`，exFAT 使用 `-t exfat`。

支持密码和 48 位恢复密钥。仅使用 TPM 自动解锁的磁盘无法在 Linux 下直接解锁。

需要自动解锁时，可使用 `tools/` 中的脚本将密钥保存到路由器：

- macOS：`bash tools/bitlocker-autounlock-mac.sh`
- Windows：`powershell -ExecutionPolicy Bypass -File .\tools\bitlocker-autounlock-windows.ps1`

脚本会提示输入路由器密码和各 BitLocker 磁盘密码，密钥经 AES-256-CBC 加密后保存在 `/etc/bitlk/keys/`。master key 同样存放在路由器上，因此该方案只能防止密钥文件被直接读取；获得 root 权限或拆下闪存后仍可解密。磁盘需要随身携带时，建议继续手动输入密码。

SMB 默认要求账号认证，不启用访客访问。脚本沿用 `bitlk` 共享中配置的 `users`；未配置时默认使用 `nas`。

### 多盘同时使用（未实测）

设备只有一个 USB 3.0 接口，目前仅在 macOS 下测试过单盘场景。“同时连接两块 BitLocker 磁盘”未做实际验证。代码按以下逻辑处理：

- 第一块磁盘挂载到 `/mnt/bitlk`，共享名为 `bitlk`
- 第二块及后续磁盘挂载到 `/mnt/bitlk-<UUID前8位>`，并自动创建共享 `bitlk-<前8位>`
- 拔出磁盘时只卸载对应的 mapper，并删除对应的动态共享，不影响其他磁盘

未验证的内容包括：

- 两块磁盘同时挂载和读写
- 动态创建的 Samba 共享在 macOS Finder 中的表现
- 多盘拔插顺序及异常断电后的残留

测试时可使用以下命令：

```sh
mount | grep bitlk
uci show samba4
ls -l /mnt
```

正常状态应为 `/mnt/bitlk` 加上若干 `/mnt/bitlk-xxxxxxxx`，每个目录对应一块磁盘。

异常断电可能留下指向不存在路径的共享，可手动清理：

```sh
uci delete samba4.bitlk_xxxxxxxx
uci commit samba4
/etc/init.d/samba4 restart
```

单盘场景已实际验证：自动解锁、exFAT / FAT32 挂载、SMB 账号读写及拔插均正常。

## 应用过滤（OpenAppFilter）

固件集成第三方 [OpenAppFilter](https://github.com/destan19/OpenAppFilter)（OAF）7.0.x。`kmod-oaf` 随 6.18.66 内核一同编译，用户态组件包含在镜像中。入口为 LuCI 的“服务 → 应用过滤”。

- 按应用进行 DPI 识别，覆盖聊天、游戏、视频、购物等类别，不依赖域名匹配
- 提供设备列表、应用过滤、白名单、MAC 过滤、应用记录和仪表盘
- 开机自动加载 `oaf` 模块并启动 `oafd`、`rule_manager`

设备列表在刚刷机后为空，终端正常上网几分钟后才会出现。

如果出现无法识别或统计不准确，可在“应用过滤 → 高级设置”中关闭硬件加速（HNAT / flow offload）。MT7981 的硬件加速可能绕过 DPI 钩子。

> OAF 为第三方软件，不在 OpenWrt 官方源中。本镜像在构建时克隆 `destan19/OpenAppFilter` 到 `package/OpenAppFilter` 并选择相关包。单独安装时，`kmod-oaf` 必须与当前内核版本一致（6.18.66）。

### 规则时间与系统时区

OAF 的时间段规则按**路由器系统时间**判断，不使用浏览器或手机的时区。镜像默认时区为 UTC，即：

```sh
uci get system.@system[0].timezone
# GMT0
```

如果路由器仍使用 UTC，规则中的 `08:00–22:00` 会按 UTC 执行。例如北京时间 11:24 对应 UTC 03:24，此时规则不会生效，表现为“已经开启过滤但没有任何拦截”。

刷机后应将时区统一设置为 `Asia/Shanghai`：

```sh
uci set system.@system[0].timezone='CST-8'
uci set system.@system[0].zonename='Asia/Shanghai'
uci commit system
/etc/init.d/system reload
/etc/init.d/appfilter restart
```

确认时间已生效：

```sh
date
# Sun Dec  6 11:24:20 CST 2026
```

规则生效后，可在 `/proc/net/af_active_app` 中看到对应应用的 `Drop` 标记：

```text
AppID  MAC                ...  Drop  Host
3014   7a:76:36:c8:60:60  ...  1     app.bilibili.com
```

`Drop` 为 `1` 表示该连接已命中规则并被丢弃。修改时区后建议强制停止并重新打开被限制的应用，以清除已建立的旧连接。

### 其他排查

- 确认 `oafd` 和 `rule_manager` 正在运行：
  ```sh
  ps w | grep -E 'oafd|rule_manager'
  ```
- 确认设备已出现在“应用过滤 → 设备列表”中，且规则时间范围包含当前时间
- 确认“应用过滤”和“MAC 过滤”的总开关均已启用
- 如仍无法识别，关闭 HNAT 后重试

## 已知问题

- **内核版本不匹配**：早期社区分支使用 6.18.44，官方 snapshot 已为 6.18.66，导致 kmod 无法安装。当前构建固定使用官方 main 加设备补丁，版本一致。
- **中文界面显示为英文**：LuCI 翻译包为 hidden 包，必须通过 `CONFIG_LUCI_LANG_zh_Hans=y` 启用，单独选择语言包无效。
- **BitLocker 提示 dm-zero 缺失**：OpenWrt 的 `kmod-dm` 默认未启用 dm-zero，需要在构建时打补丁开启，否则 `cryptsetup` 无法激活。
- **移动硬盘首次接入不识别**：多为 USB 供电或线材问题，可更换短线或使用带供电的 Hub。
- **OAF 规则未生效**：优先检查路由器时区是否为 UTC，参见上文“规则时间与系统时区”。

## 参考

- [OpenWrt](https://openwrt.org/)
- [bfdeh/openwrt](https://github.com/bfdeh/openwrt) 的 N30 Pro 适配（PR #24316）
- [cryptsetup](https://gitlab.com/cryptsetup/cryptsetup)
- [Samba](https://www.samba.org/)
- [ksmbd](https://github.com/cifsd-team/ksmbd)
- [LuCI](https://github.com/openwrt/luci)

## 许可

构建脚本采用 MIT 许可；固件本身与 OpenWrt 一致，采用 GPL-2.0。刷机风险由使用者自行承担。
