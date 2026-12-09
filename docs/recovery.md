# 备份、救砖与升级

## 刷机前备份

1. **记录分区信息**：SSH 登录路由器，用 `cat /proc/partitions`、`block info` 和 `/sys/class/block/mmcblk0p*/uevent` 核对分区表（对照[安装指南](install.md#第二步核对路由器分区表)）。如果系统里有 `sgdisk`，建议顺手导出 GPT 分区表备份。
2. **备份前置关键分区**：在原厂分区布局下，eMMC 前 `566,818` 个 512 字节扇区完整覆盖了主 GPT、启动分区、`APPSBL` 双槽、`ART` 无线校准数据、原厂内核、根文件系统以及 `p22`。`p23` 及之后的数据分区请按需单独备份（建议卸载后镜像或做文件级备份）。
3. **在 Linux 电脑上拉取备份**。用路由器的维护地址替换 `ROUTER`，将 `HOUYI_BACKUP_DIR` 设为源码库外一个已存在的私有目录。

```sh
(
  set -eu
  umask 077
  cd "${HOUYI_BACKUP_DIR:?请先设置备份目录}"
  backup=$(mktemp -d ./houyi-device-backup.XXXXXXXX)
  cd "$backup"
  ssh root@ROUTER 'dd if=/dev/mmcblk0 bs=512 count=566818' > emmc-head.img
  test "$(wc -c < emmc-head.img)" -eq 290210816
  sha256sum emmc-head.img > emmc-head.img.sha256
  sha256sum -c emmc-head.img.sha256
  printf '备份已保存到: %s\n' "$PWD"
)
```

如果已经在使用 OpenWrt，升级前也请在「系统 → 备份与升级」导出配置，并自行备份数据盘中的重要文件。

## 变砖 / 进不去后台怎么救

1. **先排除网络设置问题**：确认刷机已完成，电脑恢复 DHCP，逐个 LAN 口测试。必要时手动设 `192.168.1.2/24`（网关留空）尝试访问 `192.168.1.1`，或访问你之前改过的 LAN 地址。
2. **进 U-Boot 重刷**：拔掉其他网线，电脑接 **WAN 口**，静态 IP 设为 `192.168.1.2/24`（网关留空）。断电按住 **JOY** 键上电，等指示灯闪烁结束松手，访问 `http://192.168.1.1/` 确认看到 `uboot2.0 version:25.02.06`。
3. **刷入回退镜像**。选择校验通过的[已知可启动镜像](../firmware/README.md)，例如 `25.12.6` 基线版，只上传一次。等自动重启后换回 LAN 并恢复 DHCP。核对 LuCI 和运行版本，再用 `mount` 检查实际挂载。实机验证保留了数据分区，开始恢复前仍应保留自己的离机备份。
4. **U-Boot 也打不开**：检查电源、网线、是否插在 WAN 口、电脑 IP 设置以及 JOY 键是否卡住。如果双槽引导或 GPT 已损坏，需要通过底层工具使用**本机备份**恢复（注意：**ART 无线校准分区每台机器唯一，绝对不能混用别人的备份**）。

> **提示**：U-Boot 页面显示 `UPDATE IN PROGRESS` 只代表镜像已上传，真正刷机成功的标志是重启后接 LAN 口能正常进后台，且版本号与刚刷的镜像一致。

## 系统升级

升级前请先备份配置和数据，并确保手里有可用的回退镜像。

* 本项目当前只构建 `factory.bin`（通过 U-Boot 刷入）。
* 如果使用 LuCI「系统 → 备份与升级」，请仅刷入明确兼容当前系统且经过 RE-CS-03 验证的 `sysupgrade.bin`。若校验提示不兼容，请勿强刷。参考 [OpenWrt LuCI 升级文档](https://openwrt.org/docs/guide-quick-start/sysupgrade.luci)。
