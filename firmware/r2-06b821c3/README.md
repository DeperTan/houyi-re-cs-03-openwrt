# r2 应用版 · RE-CS-03

**候选版，待实机验证。** 仅用于原厂 eMMC 分区布局。文件为 `re-cs-03-nss-r2-apps-factory.bin`，大小 62,482,664 字节。[SHA-256](re-cs-03-nss-r2-apps-factory.bin.sha256) · [全部软件包](r2.manifest)

## 1. 首次使用

- 新装以及符合原厂迁移条件的设备，LuCI 地址为 [192.168.69.1](http://192.168.69.1/)，掩码为 `255.255.255.0`。原有 OpenWrt 网络配置优先，实际地址以 LAN 口 DHCP 下发的网关为准。U-Boot 恢复页仍为 `192.168.1.1`。
- KuCat 在没有浏览器偏好时显示完整菜单。新增「系统」下的软件包管理、文件管理、账号权限管理，以及「服务」下的动态 DNS、Watchcat 和 Wi-Fi 定时。三个服务均不默认开机启动，按需配置规则并启用服务。文件管理仅授权给可信管理员。
- 「系统 → eMMC」可选只读、读写或关闭。保存并应用后重启生效。默认只读挂载健康的 ext4 数据分区到 `/srv/houyi-data`，不回放日志。开启读写前请备份。手动挂载优先，关闭此选项不会主动卸载磁盘。
- 仅识别原厂 `mmcblk0p26`（`storage`，起始扇区 3974690，长度 115808701 个 512 字节扇区，约 55.2 GiB）。布局不符、文件系统状态异常、已有占用或自定义挂载配置时跳过。不会分区、格式化、修复、扩展 `/overlay` 或自动共享文件。
- Linux 6.18.66 和 NSS/ECM 沿用 r1，新装仍按[首次配置](../../docs/configure.md)开启加速。使用原生 LuCI 软件包管理器和 APK 签名校验。请勿整库升级或用其他内核的模块替换本机驱动。

## 2. 离线复现

使用仓库配套的 [r1 正式镜像](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/tag/r1-06b821c3) 和 `r2-apk-cache.tar.xz`。缓存含三个签名索引及 17 个 APK，[锁定文件](../../config/r2-apk.sha256)逐项记录校验值。OpenWrt SNAPSHOT 会滚动更新，重建时请用对应版本的缓存。Debian 12 使用 Python 3、squashfs-tools 4.5.1、fakeroot、qemu-user-static 和 xz-utils，测试另需 proot 与 Node.js。

在仓库根目录以普通用户执行，假定镜像和缓存放在当前目录。

```sh
sha256sum -c firmware/r2-06b821c3/r2-apk-cache.tar.xz.sha256
mkdir -p out/r2-cache
tar -xJf r2-apk-cache.tar.xz -C out/r2-cache
(cd out/r2-cache && sha256sum -c ../../config/r2-apk.sha256)
bash scripts/repack-r2.sh re-cs-03-nss-factory.bin out/r2-cache re-cs-03-nss-r2-apps-factory.bin
sha256sum -c firmware/r2-06b821c3/re-cs-03-nss-r2-apps-factory.bin.sha256
bash tests/offline-r2.sh re-cs-03-nss-r2-apps-factory.bin
node tests/storage-ui.cjs
```

## 3. 验证范围

同一输入重复打包得到相同 SHA-256，镜像的前 6 MiB 与 r1 相同。校验包括 FIT、SquashFS、fwtool 元数据与 CRC、解包后的文件和权限。固件内 APK 验证签名索引，原 285 个软件包的版本未变。LuCI 的已安装列表返回 302 个包，离线卸载后重新安装账号权限中文包，清单一致。

从成品提取用户空间，模拟 10 组 LAN 地址、24 组原厂配置迁移和 38 组挂载场景。另用 5 组界面数据测试挂载状态和选项。尚待在真机验证冷启动、真实分区挂载、网页操作、联网装包及双向 NSS/ECM 转发。
