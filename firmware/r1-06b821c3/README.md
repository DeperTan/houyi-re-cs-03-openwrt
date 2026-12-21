# 后羿 RE-CS-03 NSS · r1-06b821c3

**仅适用于原厂 eMMC 分区布局。** r1 处理一种蓝灯常亮、网口不通的情况。原厂存下来的 `eth1`、`eth0` 和 `@wan` 在这版 OpenWrt 上不能直接沿用。r1 会在符合条件的启动中，将 LAN 网桥改为 `lan1 lan2 lan3`，将 WAN 和 WAN6 分别指向 `wan`。内核、设备树、无线固件、NSS 和软件包版本均沿用 r0。

## 1. 如何判断是否适用

| 已有环境 | 预期行为 |
| --- | --- |
| 内部 p22 挂在 /overlay，保留原厂网络特征且交换机已正常识别 | 备份原网络文件并迁移三处接口绑定。保留原厂 LAN 地址 192.168.68.1 和其它网络选项。 |
| 全新配置或已经使用 DSA 的配置 | 沿用正常初始化。全新配置的管理地址通常为 192.168.1.1。 |
| p23 扩容、其它 extroot、VLAN、额外接口、自定义网段、不同的 WAN 配置 | 跳过迁移，使用原有配置。即使外部挂载失败，只要仍能识别到根挂载候选项，脚本也会跳过。 |
| QCA8337 未绑定、未识别 DSA，或已保存 lan-trunk | 不强改拓扑。此类断链需单独排查。 |
| 大分区、非 RE-CS-03、分区布局不明 | 请勿刷入。固件内的检查无法保护在 U-Boot 上传阶段就选错的分区布局。 |

识别条件还包括原厂的两段交换机设置、三条端口记录、网桥成员、WAN 协议、WAN6 别名及接口启用状态。确切判断见[迁移脚本](../../config/firstboot-network.sh)。没有修改登录凭据、清空可写层、调整 GPT 或更换引导的操作。

## 2. 检查及回退

在兼容 U-Boot 的恢复页上传 factory 镜像，等自动重启后接 LAN，电脑恢复 DHCP。按有线网卡的网关地址打开 LuCI。若已有可用的自定义网络，不必为这项修复专门重刷。刷前请另行备份。不要盲按 Reset 或删除 p22、p23。

已登录 OpenWrt 时可以检查以下内容。备份含设备的网络信息，不要公开上传。

```sh
cat /etc/openwrt_version
awk '$2=="/overlay" {print $1,$2,$3}' /proc/mounts
ls /sys/class/net/br-lan/brif
uci -q get network.wan.device
uci -q get network.wan6.device
test -s /etc/houyi-r1/network.before && echo 'Migration backup present'
```

符合条件时，脚本在常规网桥转换后、改写端口前保存 `/etc/houyi-r1/network.before`，权限为 0600。已有同名但不同内容的文件会阻止替换。要退回 r0，可用兼容 U-Boot 刷入[原版 r0](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/tag/r0-06b821c3)。重刷保留可写层，不会自动撤销配置变更。恢复原网络文件可能再次断链，只有确认有独立恢复途径且目标系统支持旧绑定时才考虑操作。

## 3. 复现与核验

| 项目 | 记录 |
| --- | --- |
| 文件 | `re-cs-03-nss-factory.bin`，62,387,180 字节 |
| SHA-256 | `1eccd3716ab95af4b416a6345a53df126510256b7d6cc365eba9a9fcef3a1930` |
| r0 输入 SHA-256 | `7ed7ab244f778242c0d596c624cbd36cf11bc5d42fe2d5e5e6af5c0b79a35036` |
| 迁移脚本 SHA-256 | `7d373e931f0286ac96726b4ac7fd86d99f76f0b5c5f487c6ae7c9c5c6f86ff9f` |
| 运行环境 | Debian 12、squashfs-tools 4.5.1、fakeroot、Python 3 |
| 可复现性 | 两个独立临时目录重打包结果逐字节相同。保留 r0 的文件系统时间戳。 |

[重打包命令](../../docs/build.md)以固定 r0 文件为输入。新文件只有 `/etc/uci-defaults/99-zz-houyi-r1-network`。其余变化仅限四个版本文件、压缩文件系统布局及镜像尾部版本和校验。前 6 MiB 保持原样。本目录复用 r0 的 config、feeds、manifest，version 和镜像摘要对应 r1。完整源码构建入口也安装同一脚本，编译选项和包默认值与已发布底包可能存在差异。

[实机验收](../../docs/validation.md)区分测试版模拟首启和正式镜像的扩容环境测试。要在安装 r1 的后羿上复查用例，把 [tests](../../tests/) 下三个文件复制到设备的同一个临时目录，在目录内运行 `sh run-on-r1.sh`。仅使用该入口，勿在实际系统根目录单独运行子脚本。测试会在临时隔离目录内模拟设备和挂载状态。异常 fstab 和备份冲突用例故意触发错误提示，最终应输出 `PASS 24 cases`。

## 4. 发行材料

[原始发布材料](../r0-06b821c3/redistribution/README.md)中的署名、原始许可、构建输入与待确认事项继续适用。保留 pmyy-wt 的板型适配、kuncy7 的 NSS 分支和 OpenWrt 社区的贡献。两份 board-2.bin 的再分发依据及整镜像完整对应源码覆盖仍待核实。仓库对原创文档或脚本的附加授权不涵盖这些第三方组件。
