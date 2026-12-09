# 备份、恢复与升级

## 安装前备份

1. 记录机身型号、正在运行的版本、GPT 分区名和边界。在授权终端用 `cat /proc/partitions`、`block info`（若可用）和 `/sys/class/block/mmcblk0p*/uevent` 核对。按[安装手册](install.md)确认启动槽。若系统有 `sgdisk`，将 GPT 另存成备份并复制到电脑，以保留磁盘末端的 GPT 备份表信息。
2. 保存本机 APPSBL 双槽、ART、启动配置、原系统和用户资料。下方命令用于已核对的原厂布局。原机前 566,818 个 512 字节扇区覆盖主 GPT、启动分区、ART、原内核与根文件系统，以及 p22。p23 后的数据需另外备份。对正在写入的文件系统应在维护环境卸载后做完整镜像，或另做可验证的文件级备份。
3. 从一台 Linux 电脑执行以下命令。用已授权的 SSH 维护地址替换 `ROUTER`，设置 `CODEX_SECRETS_DIR` 指向源码仓库外的私有目录。如果维护终端采用其他传输方式，用其支持的二进制文件传输，并核对同样的字节数和校验值。

   ```sh
   (
     set -eu
     umask 077
     cd "${CODEX_SECRETS_DIR:?请先设置私有备份目录}"
     backup=$(mktemp -d ./houyi-device-backup.XXXXXXXX)
     cd "$backup"
     ssh root@ROUTER 'dd if=/dev/mmcblk0 bs=512 count=566818' > emmc-head.img
     test "$(wc -c < emmc-head.img)" -eq 290210816
     sha256sum emmc-head.img > emmc-head.img.sha256
     sha256sum -c emmc-head.img.sha256
     printf '备份位置 %s\n' "$PWD"
   )
   ```

已运行 OpenWrt 时，同时在「系统 → 备份与升级」导出配置。数据盘和所有独立应用的数据另备份，升级后按用途恢复自己的文件。

## 系统无法从 LAN 管理

1. 先确认写盘已完成。电脑有线恢复 DHCP，逐个 LAN 口检查链路和租约。需要时用 `192.168.1.2/24` 和空网关测试 `192.168.1.1`。如果先前用过别的 LAN 地址，也检查该地址。
2. 如果仍无法进入管理页，断开其他线缆，把电脑连接到 **WAN 口**。设置 `192.168.1.2/24`、网关留空。断电，按住 **JOY** 上电，指示灯结束开机闪烁后释放。确认 [恢复页](http://192.168.1.1/) 和 `uboot2.0 version:25.02.06` 页脚。
3. 选择[已知可启动的恢复镜像](../firmware/README.md)，核对 SHA-256 后上传一次。等待自动重启，确认可换回 LAN 后，恢复电脑 DHCP，再校验系统版本与实际管理可达性。如果之前升级保留了旧 overlay，先保留该分区及数据。待取得维护访问后检查 `mount` 和 `uci show network`，按实际挂载处理旧网络配置。
4. 恢复页仍不可达时，先查电源、网线、WAN 端口、电脑地址和 JOY 是否弹回。两个启动槽或 GPT 无法确认时，需要设备维护方使用本机备份做进一步恢复。ART 只使用同一设备的备份。

> 提示：恢复页的 `UPDATE IN PROGRESS` 仅说明接收了上传。完成标志是回到 LAN 后能管理，而且报告运行的是刚选择的版本。

## 升级

每次先保存自己的网络设置和数据，确认已知恢复镜像仍可用。当前应用版构建产出 factory，使用该版本已验证的 U-Boot 安装路径。仅在某个版本提供**明确匹配本机而且已在 RAM 中完成验收的** `sysupgrade` 镜像时，才从 LuCI 的「系统 → 备份与升级」走正常 OpenWrt 升级。镜像兼容性检查失败时停止。升级后按[实机验收](validation.md)复查 LAN、LuCI、软件、eMMC 和无线 NSS。[OpenWrt 的 LuCI 升级流程](https://openwrt.org/docs/guide-quick-start/sysupgrade.luci)
