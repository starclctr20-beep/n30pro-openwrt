# 用 GitHub Actions 编译 Netcore N30 Pro 的 OpenWrt

全程网页操作，不需要本地 Linux，也不需要把 GitHub 密码给任何人。

## 步骤

1. 登录 / 注册 GitHub（免费）：https://github.com/signup
2. 右上角 **+ → New repository**
   - Repository name：`n30pro-openwrt`（随便起）
   - 选 **Public**（Actions 免费不限时长；Private 每月 2000 分钟也够）
   - 勾选 **Add a README file** → **Create repository**
3. 进入仓库 → **Add file → Create new file**
   - 文件名填：`.github/workflows/build.yml`
   - 把本目录 `build.yml` 的内容整段粘进去
   - 点 **Commit changes**
4. 提交后会自动触发构建（因为 workflow 里写了 `on: push`）。
   打开仓库的 **Actions** 标签页，点进 `Build OpenWrt for Netcore N30 Pro` 看进度。
5. 大约 2–4 小时后，页面底部 **Artifacts** 里下载 `openwrt-netcore-n30-pro`。

## 产物

```
openwrt-mediatek-filogic-netcore_n30-pro-squashfs-sysupgrade.itb
openwrt-mediatek-filogic-netcore_n30-pro-initramfs.itb
openwrt-mediatek-filogic-netcore_n30-pro-spim-nand-preloader.bin
openwrt-mediatek-filogic-netcore_n30-pro-spim-nand-bl31-uboot.fip
profiles.json / sha256sums
```

## 注意

- 构建源是 `bfdeh/openwrt` 的 `N30PRO-dev` 分支（PR #24316，尚未合并）。
- 该分支基于 2026-04 的主线，`feeds` 会拉当前软件包，存在版本漂移导致编译失败的可能；失败就点 **Re-run jobs**，或把日志发我。
- runner 磁盘 14GB，workflow 里已做清理。
- 刷机前务必备份；编出来的 board 是 `netcore,n30-pro`，和现在的 `netis,nx30v2` 不一致，`sysupgrade` 会拒绝，需要用 U-Boot 恢复页上传或 `sysupgrade -F`。

## 安全

不要把自己的 GitHub 密码、token 发给任何人（包括我）。上面的流程你自己点几下就能完成。
