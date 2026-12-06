# 给磊科 N30 Pro 编的 OpenWrt

这个仓库是我自己折腾 N30 Pro 时留下的构建配置。

OpenWrt 官方到现在还没正式支持这台机器（PR #24316 一直挂着没合），网上能找到的固件要么版本旧，要么 USB、中文这些总缺一块。后来索性用 GitHub Actions 自己编，配置放在这里，别人想用直接 Fork 去跑就行，省得再踩一遍坑。

编译源是 OpenWrt 官方 main，钉在 `60c7bca`（内核 6.18.66），再打上 N30 Pro 的设备补丁。镜像里塞了平时真正会用到的几样东西：USB 3.0、NTFS3、Samba、BitLocker 解锁、OpenAppFilter 应用过滤，还有简体中文 LuCI。刷完当个轻量 NAS 用没什么问题。

> 不是官方固件。刷机有风险，重要数据先备份，刷坏了别来找我（认真的）。

## 这台机器

| | |
|---|---|
| 型号 | 磊科 Netcore N30 Pro（别名 netis NX35U） |
| SoC | MT7981B，双核 A53 |
| 无线 | MT7981B + MT7976CN，Wi-Fi 6，AX3000 |
| 内存/闪存 | 512MB DDR3 / 128MB SPI-NAND |
| 网口 | 1 个千兆 WAN + 4 个千兆 LAN |
| USB | 一个 USB 3.0 |

**注意别刷错机器**：netis NX30 V2 长得像，但它没有 USB、只有 3 个 LAN，DTS 也不一样。刷错的话 USB 和第四个网口都用不了。

## 固件里有什么

- 无线用开源 mt76，2.4G/5G 都正常，HE20/40/80 随便设
- USB 3.0：`kmod-usb-storage`、`uas` 都编进去了，插盘直接认
- 文件系统：NTFS3（读写）、exFAT、FAT32
- 自动挂载：`block-mount`
- 共享：Samba4（也留了 ksmbd），LuCI 里能点
- BitLocker：`cryptsetup` + `dm-zero`，能解 BitLocker 加密盘
- 应用过滤：OpenAppFilter（OAF），按 App 做 DPI 识别和拦截，LuCI 里有独立菜单
- LuCI 自带简体中文，不用再单独装语言包
- `lsusb` 之类的调试工具也顺手放进去了

内核模块都直接编进镜像了，不依赖软件源，刷完就能用。

## 自己编一个

1. Fork 这个仓库
2. 进 Actions，选 `Build OpenWrt for Netcore N30 Pro`，点 Run workflow（往 main 推 workflow 也会自动触发）
3. 等一个半小时左右
4. 在 run 页面底部下载 `openwrt-netcore-n30-pro`

公开仓库的 Actions 不花钱。产物保留 30 天，重要的话自己存一份。

已经编好的固件放在 [Releases](https://github.com/starclctr20-beep/n30pro-openwrt/releases) 里；最新带应用过滤的是 `v2026.12.06-6.18.66-oaf`。

### 想加软件包

改 `.github/workflows/build.yml` 里 `.config` 那段，比如加个 `CONFIG_PACKAGE_xxx=y`，提交就会重新编。

有两个地方别动：

```ini
CONFIG_TARGET_MULTI_PROFILE=y
CONFIG_LUCI_LANG_zh_Hans=y
```

第一行不开，设备选项根本不会出现；第二行是中文的总开关，单独写 `CONFIG_PACKAGE_luci-i18n-*-zh-cn` 没用，那些是 hidden 包。

OAF 是第三方包，workflow 里单独把 `destan19/OpenAppFilter` clone 到 `openwrt/package/OpenAppFilter`，再用 `CONFIG_PACKAGE_luci-app-oaf` / `kmod-oaf` / `appfilter` 选进来；换版本就改 clone 那一步。

## 刷机

### 已经在跑这个固件

正常升级，保留配置：

```sh
sysupgrade /tmp/openwrt-mediatek-filogic-netcore_n30-pro-squashfs-sysupgrade.itb
```

LuCI 里“系统 → 备份/升级”上传也行，记得勾“保留配置”。**别加 `-n`**，加了 Wi-Fi 密码、root 密码、共享配置全没。

### 从 netis NX30 V2 固件换过来

board 对不上，得强制：

```sh
sysupgrade -F /tmp/openwrt-mediatek-filogic-netcore_n30-pro-squashfs-sysupgrade.itb
```

或者按 Reset 上电进 U-Boot 恢复页（`192.168.1.1`）传 `.itb`。

### 原厂固件第一次刷

得先通过 SSH/TFTP 写 preloader 和 U-Boot，再用 initramfs 引导装 sysupgrade，步骤在上游提交里：
<https://github.com/openwrt/openwrt/pull/24316>

## 插 U 盘 / 硬盘

NTFS 不用格式化：

```sh
mkdir -p /mnt/usb
mount -t ntfs3 -o rw,uid=0,gid=0,umask=000,iocharset=utf8 /dev/sda1 /mnt/usb
```

要开机自动挂，写 `/etc/config/fstab`：

```
config mount
    option target   '/mnt/usb'
    option device   '/dev/sda1'
    option fstype   'ntfs3'
    option options  'rw,uid=0,gid=0,umask=000,iocharset=utf8'
    option enabled  '1'
```

Samba 共享在 LuCI“服务 → 网络共享”里加，路径填 `/mnt/usb`。Mac 上 Finder → 前往 → 连接服务器：

```
smb://192.168.2.1
```

Mac 走 SMB，不用装 NTFS 驱动。

## BitLocker 盘

手动解锁：

```sh
cryptsetup open --type bitlk /dev/sda1 bitlk
mount -t ntfs3 /dev/mapper/bitlk /mnt/bitlk
```

密码或 48 位恢复密钥都行。纯 TPM 自动解锁的盘在 Linux 上解不开，这个没办法。

嫌每次输密码麻烦，可以用 `tools/` 里的脚本把密码存到路由器上自动解锁：

- macOS：`bash tools/bitlocker-autounlock-mac.sh`
- Windows：`powershell -ExecutionPolicy Bypass -File .\tools\bitlocker-autounlock-windows.ps1`

脚本会让你输路由器密码和各块 BitLocker 盘的密码，密钥用 AES-256-CBC 加密后放在 `/etc/bitlk/keys/`。不过 master key 也在同一台路由器上，所以这只是防止别人随手翻到，真拿到 root 或拆走闪存还是能解。**盘会随身带的话，建议还是手动输。**

SMB 访问默认需要账号，不再允许访客。脚本会沿用 `bitlk` 共享里配置的 `users`；如果没配就默认 `nas`。

### 多盘同时使用（未实测）

这台机器只有一个 USB 3.0 口，我平时也只在 Mac 上用一块盘，所以**“同时插两块 BitLocker 盘”的情况没有实际测试过**。代码是按下面的逻辑写的，供有需要的人参考：

- 第一块盘：挂载到 `/mnt/bitlk`，共享名 `bitlk`
- 第二块及以后：挂载到 `/mnt/bitlk-<UUID前8位>`，并自动创建共享 `bitlk-<前8位>`
- 拔掉某块盘：只卸载/关闭它自己的 mapper，并删除它对应的动态共享，不会影响其他盘

没有验证过的点：

- 两块盘同时挂载和读写
- 动态生成的 Samba 共享在 macOS Finder 里的实际表现
- 多块盘拔插顺序、异常断电后的残留

如果要测，插好后看：

```sh
mount | grep bitlk
uci show samba4
ls -l /mnt
```

正常应该是一个 `/mnt/bitlk` 加若干个 `/mnt/bitlk-xxxxxxxx`，每个目录对应一块盘。

异常断电有可能留下指向不存在路径的共享，手动清掉即可：

```sh
uci delete samba4.bitlk_xxxxxxxx
uci commit samba4
/etc/init.d/samba4 restart
```

单盘场景是实际验证过的：自动解锁、exFAT/FAT32 挂载、SMB 账号读写、拔插都正常。

## 应用过滤（OpenAppFilter）

固件内置了第三方 [OpenAppFilter](https://github.com/destan19/OpenAppFilter)（OAF）v7.0.2：内核模块 `kmod-oaf` 跟着 6.18.66 一起编，用户态包也进了镜像。入口在 LuCI → **服务 → 应用过滤**。

- 按 App 做 DPI 识别（聊天、游戏、视频、购物等），不是按域名
- 设备/用户列表、应用过滤、白名单、MAC 过滤、应用记录、仪表盘
- 开机自动 `modprobe oaf` 并启动 `oafd` / `rule_manager`

刚刷完设备列表是空的，等终端正常上网几分钟才会出现。

如果发现识别不到或统计不准，去「应用过滤 → 高级设置」把硬件加速（HNAT / flow offload）关掉。MT7981 的硬件加速会绕过 DPI 钩子。

> OAF 是第三方软件，不在 OpenWrt 官方源里。这个镜像是在编译时把 `destan19/OpenAppFilter` clone 到 `package/OpenAppFilter` 再选包，不是官方支持。单独装包时注意 `kmod-oaf` 必须和内核版本一致（6.18.66）。

## 踩过的坑

- **内核版本对不上**：之前用社区分支编出来是 6.18.44，官方 snapshot 已经 6.18.66，kmod 装不上。现在改成官方 main 加设备补丁，版本就对上了。
- **中文显示英文**：LuCI 的翻译包是 hidden 包，得用 `CONFIG_LUCI_LANG_zh_Hans=y` 选，单独选包没用。
- **BitLocker 报 dm-zero 缺失**：OpenWrt 的 `kmod-dm` 默认把 dm-zero 关了，得自己打补丁打开，不然 `cryptsetup` 激活不了。
- **第一次插移动硬盘不认**：USB 供电或线材问题，换根短线或者带供电的 Hub 通常就好了。

## 参考

- [OpenWrt](https://openwrt.org/)
- [bfdeh/openwrt](https://github.com/bfdeh/openwrt) 的 N30 Pro 适配（PR #24316）
- [cryptsetup](https://gitlab.com/cryptsetup/cryptsetup)
- [Samba](https://www.samba.org/)、[ksmbd](https://github.com/cifsd-team/ksmbd)、[LuCI](https://github.com/openwrt/luci)

## 免责

刷机风险自负。变砖、丢数据、没保修，这些都得自己担着。刷之前把原厂分区和重要文件备份好。

构建脚本随便用（MIT）；固件本身跟 OpenWrt 一样是 GPL-2.0。
