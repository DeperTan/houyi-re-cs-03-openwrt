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

只有 Telnet 维护终端（原厂系统没有 SSH）时，用 `nc` 把备份传回电脑。电脑（Linux/WSL，IP 以 `192.168.68.198` 为例）先监听（Windows 可用仓库自带的 [`scripts/houyi-backup-receiver.ps1`](../scripts/houyi-backup-receiver.ps1) 代替 `nc -l`）：

```sh
nc -l -p 9000 > emmc-head.img.gz
```

路由器 Telnet 里执行（替换为实际电脑地址）：

```sh
dd if=/dev/mmcblk0 bs=512 count=566818 | gzip -c | nc 192.168.68.198 9000
```

传完后核对：`gunzip -t emmc-head.img.gz` 通过，且 `gunzip -c emmc-head.img.gz | wc -c` 输出 `290210816`，再记录解压镜像的 SHA-256。

如果已经在使用 OpenWrt，升级前也请在「系统 → 备份与升级」导出配置，并自行备份数据盘中的重要文件。

## 变砖 / 进不去后台怎么救

1. **先确认 LAN 是否通畅**。刷写完成后接 LAN，恢复 DHCP 并查看有线网关。r1 匹配旧网络时保留 `192.168.68.1`，空白配置通常为 `192.168.1.1`。曾自定义 LAN 的机器也要检查此前的地址。测试静态地址时选择对应网段的空闲地址，网关留空。
2. **进 U-Boot 重刷**：拔掉其他网线，电脑接 **WAN 口**，静态 IP 设为 `192.168.1.2/24`（网关留空）。断电按住 **JOY** 键上电，等指示灯闪烁结束松手，访问 `http://192.168.1.1/` 确认看到 `uboot2.0 version:25.02.06`。
3. **重装或恢复**。可以重装已校验的 `re-cs-03-nss-factory.bin`。需要旧版时，使用[已验证的 Nwrt 恢复镜像](../firmware/README.md#2-旧版恢复镜像)。上传一次，等自动重启后换回 LAN 并恢复 DHCP。确认能进入管理页，再核对运行版本和实际挂载。
4. **U-Boot 也打不开**：检查电源、网线、是否插在 WAN 口、电脑 IP 设置以及 JOY 键是否卡住。如果双槽引导或 GPT 已损坏，需要通过底层工具使用**本机备份**恢复（注意：**ART 无线校准分区每台机器唯一，绝对不能混用别人的备份**）。

> **提示**：U-Boot 页面显示 `UPDATE IN PROGRESS` 只代表镜像已上传，真正刷机成功的标志是重启后接 LAN 口能正常进后台，且版本号与刚刷的镜像一致。

## 原厂系统：清空 rootfs_data 后进不去后台

清空原厂 `rootfs_data`（p22）后（例如按其他教程清理过 overlay 再重启），原厂系统会回到首次初始化状态：管理页要求重新初始化，旧密码登录返回 `result:[6]`，Telnet 密码同样被拒。此时用**初始安装密码 `admin`** 走 setup 登录，重新设置密码即可：

```sh
# 1) setup 会话登录（密码固定为 admin，timeout 必须为 0）
curl -s http://192.168.68.1/jdcapi \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":1,"method":"call","params":["00000000000000000000000000000000","session","login",{"username":"root","password":"admin","timeout":0}]}'

# 2) 用返回的 <setup-session> 重设管理密码
curl -s http://192.168.68.1/jdcapi \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":2,"method":"call","params":["<setup-session>","jdcapi.static","set_initialization_complete",{"sys_passwd":"<新密码>"}]}'
```

第 2 步返回 `[0,{"status":0}]` 后，新密码同时用于管理后台和 Telnet 登录。

## 系统升级

升级前请先备份配置和数据，并确保手里有可用的回退镜像。

* 本项目当前只构建 `factory.bin`（通过 U-Boot 刷入）。
* 如果使用 LuCI「系统 → 备份与升级」，请仅刷入明确兼容当前系统且经过 RE-CS-03 验证的 `sysupgrade.bin`。若校验提示不兼容，请勿强刷。参考 [OpenWrt LuCI 升级文档](https://openwrt.org/docs/guide-quick-start/sysupgrade.luci)。
