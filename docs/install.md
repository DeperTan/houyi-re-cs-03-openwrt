# 安装指南（京东云后羿 RE-CS-03）

[English](en/install.md)

各节按实机操作的时间顺序排列。已有兼容 U-Boot 的设备可跳过第 2–4 节，直接从第 5 节开始。

## 1. 刷机前准备

1. **确认硬件**。检查机身铭牌为 **`RE-CS-03`**，且保持原厂 eMMC 分区表。最初记录的原厂版本为 `JDCOS-4.5.3.r4532`，NSS 网页安装复测从已有兼容 U-Boot 的设备开始。其他型号或改过分区的机器需另行核对。特别注意：按恩山「大分区 U-Boot」教程（tid=8428102）重划过分区的设备（rootfs 变为 256 MiB 的 p15 布局）与本固件**不兼容**，刷错会无法启动；本固件仅适用原厂分区表。
2. **准备固件**。按[镜像说明](../firmware/README.md)下载 r2 离线 ZIP 或 r1 的 BIN 文件 并核对 SHA-256。需要备用时可提前下载[旧版恢复镜像](../firmware/README.md#2-旧版恢复镜像)。
3. **准备网线与稳定电源**，拔掉路由器上其他多余的网线。原厂分区与个人数据的完整备份在[第 3 节](#3-备份原厂分区)进行。

## 2. 从原厂后台开启免拆机 Telnet 终端

本节说明如何只凭原厂管理后台的账号密码，在**不拆机、不接 TTL** 的前提下拿到设备上的 root Telnet 终端，以便执行[第 3 节](#3-备份原厂分区)和[第 4 节](#4-通过维护终端写入-u-boot)。**仅限在本人拥有的设备上操作。**

原厂管理 API 的 `set_port_forward` 接口在解析 `src-dport` 端口号后，会把字段的剩余内容交给 shell 处理，因此把该字段写成 `1234;` 加反引号包裹的命令即可执行任意命令。实测可注入的版本：`4.3.1.r4318`、`4.5.3.r4532`、`4.5.3.r4546`（实机 A 槽 `4.5.3.r4532`、B 槽 `4.5.2.r4522` 均验证通过）。更新版本可能已封堵——能否注入成功本身就是版本判定。

### 第一步：登录管理 API

电脑网线接路由器 **LAN 口**，从路由器 DHCP 获取地址，管理地址为 `http://192.168.68.1`。把 `<管理密码>` 替换为后台密码。JSON 必须用**单引号**包裹，防止 shell 把反引号当命令执行：

```sh
curl -s http://192.168.68.1/jdcapi \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":1,"method":"call","params":["00000000000000000000000000000000","session","login",{"username":"root","password":"<管理密码>","timeout":600}]}'
```

响应中 `result[1].ubus_rpc_session` 即会话 ID，下文记为 `<session>`。

### 第二步：注入命令开启 Telnet

依次执行两条注入（`<session>` 换成上一步的会话 ID）。第一条 `factory_hm info telnet 1` 打开系统 Telnet 开关，该设置**持久化**（重启后仍生效）；第二条 `telnetd` 立即启动服务。两条的响应均为 `"result":[0,{"status":1}]`：

```sh
curl -s http://192.168.68.1/jdcapi \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":2,"method":"call","params":["<session>","jdcapi.static","set_port_forward",{"on-off":1,"name":"t1","proto":"TCP","src-dport":"1234;`factory_hm info telnet 1`","ipaddr":"192.168.1.100","dest-port":"80","edit":1}]}'

curl -s http://192.168.68.1/jdcapi \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":3,"method":"call","params":["<session>","jdcapi.static","set_port_forward",{"on-off":1,"name":"t2","proto":"TCP","src-dport":"1234;`telnetd`","ipaddr":"192.168.1.100","dest-port":"80","edit":1}]}'
```

### 第三步：登录 Telnet

23 端口开放后即可登录：账号 `root`，密码就是后台管理密码。Windows 没有自带 Telnet 客户端，可用 PuTTY（连接类型选 Telnet）、WSL 内的 `telnet`，或仓库自带的 [`scripts/houyi-telnet.ps1`](../scripts/houyi-telnet.ps1)（自动处理 Telnet 协商，用法见脚本头部注释）。

> **说明**：
> - 注入产生的端口转发规则会留在原厂配置里，装好 OpenWrt 后随原厂系统一起被覆盖，无需手动清理。
> - 若注入失败（响应非 `[0,...]` 或 23 端口始终不开），说明当前固件已封堵该入口，请勿反复尝试，改走 TTL/串口方案。

## 3. 备份原厂分区

进入 root 终端后，先完成备份再写盘。完整步骤（分区核对、`566,818` 扇区头备份、校验值核对）见[备份指南](recovery.md#刷机前备份)，要点：

* eMMC 前 `566,818` 个 512 字节扇区覆盖主 GPT、启动分区、`APPSBL` 双槽、`ART` 无线校准数据、原厂内核与根文件系统以及 `p22`，是救砖底线。
* 只有 Telnet 时用 `nc` 把备份传回电脑（命令见备份指南）；Windows 电脑端可用仓库自带的 [`scripts/houyi-backup-receiver.ps1`](../scripts/houyi-backup-receiver.ps1) 代替 `nc -l` 接收。

## 4. 通过维护终端写入 U-Boot

原始操作通过原厂管理 API 登录。设备上的 Telnet root 终端从电脑取回镜像，随后在设备内依次写入 `0:APPSBL`（p11）和 `0:APPSBL_1`（p12），两个槽的读回 MD5 都与上传文件一致。完成写入和校验后，通过原厂管理 API 请求重启。启动进入 U-Boot 后，再使用恢复页安装 OpenWrt。

以下步骤从**已经具备 root 维护终端**（见第 2 节）开始，以 SSH 和文件传输为例。准备好[离机备份](recovery.md#刷机前备份)，确认终端能运行 `dd` 和 `sha256sum`。分区信息有任何不符，先停在只读核对阶段。

### 第一步：在电脑上准备 640 KiB 的 U-Boot 镜像

在电脑的空工作目录准备固定版本的 [`uboot.mbn`](https://raw.githubusercontent.com/pmyy-wt/jdc_re-cs-03/37753b786ba019e52815557971160b54b97e8f0b/uboot.mbn)。原始文件为 **543,506 字节**。校验并补零到 **655,360 字节（640 KiB）**，再用已获授权的文件传输方式送到路由器的 `/tmp/uboot-640k.bin`。

```sh
(
  set -eu
  printf '%s\n' '8097946c587389c4b1c80d9f1779f3c454136188ca598b2cf8052c799d3ac996  uboot.mbn' | sha256sum -c -
  dd if=/dev/zero of=uboot-640k.bin bs=512 count=1280
  dd if=uboot.mbn of=uboot-640k.bin bs=512 conv=notrunc
  printf '%s\n' '61d6aba6522356cf8a51b0ddbf5236eb482902626e3bfa157bec4cf1bcefa53b  uboot-640k.bin' | sha256sum -c -
)
```

如果维护入口支持 SCP，替换 `ROUTER` 后在电脑运行 `scp ./uboot-640k.bin root@ROUTER:/tmp/uboot-640k.bin`。只有 Telnet 时，可在电脑上临时起一个 HTTP 服务（如 `python3 -m http.server 8000`，Windows 可用 [`scripts/houyi-file-server.ps1`](../scripts/houyi-file-server.ps1)），在路由器上执行 `wget -O /tmp/uboot-640k.bin http://<电脑IP>:8000/uboot-640k.bin`（原厂 busybox 自带 `wget`），传完在路由器上用 `sha256sum` 核对。

### 第二步：核对路由器分区表

SSH 登录路由器，确认 `mmcblk0` 逻辑扇区为 512 字节，并核对 `/sys/class/block/mmcblk0pN/` 下的 `start`、`size` 和 `uevent`（`PARTNAME`）与下表**完全一致**：

| 分区设备 | GPT 分区名 | 起始扇区 | 扇区数 |
| --- | --- | ---: | ---: |
| `/dev/mmcblk0p11` | `0:APPSBL` | 5154 | 1280 |
| `/dev/mmcblk0p12` | `0:APPSBL_1` | 6434 | 1280 |
| `/dev/mmcblk0p18` | `0:HLOS` | 34338 | 12288 |
| `/dev/mmcblk0p19` | `0:HLOS_1` | 46626 | 12288 |
| `/dev/mmcblk0p20` | `rootfs` | 58914 | 122880 |
| `/dev/mmcblk0p21` | `rootfs_1` | 181794 | 122880 |

### 第三步：备份原厂 U-Boot 双槽

按[备份指南](recovery.md)备份前置分区与 ART。在路由器终端单独备份两个 `APPSBL` 槽，随后将两个文件和校验清单拷到电脑。`/tmp` 会在重启后清空。

```sh
(
  set -eu
  cd /tmp
  dd if=/dev/mmcblk0p11 of=houyi-appsbl-original.bin bs=512 count=1280
  dd if=/dev/mmcblk0p12 of=houyi-appsbl-1-original.bin bs=512 count=1280
  sha256sum houyi-appsbl-original.bin houyi-appsbl-1-original.bin > houyi-appsbl-original.sha256
)
```

在电脑的新备份目录取回这三份文件，执行 `sha256sum -c houyi-appsbl-original.sha256`，两项均通过后再写盘。

### 第四步：写入并回读校验

在设备维护终端执行。命令先复核两个槽及传入镜像，再依次写 `p11` 和 `p12`，每写一个槽都同步并读回校验。如果写入或读回出错，**保持供电和当前维护会话**，先核对备份与故障分区，再处理恢复。

```sh
(
  set -eu
  image=/tmp/uboot-640k.bin
  expected=61d6aba6522356cf8a51b0ddbf5236eb482902626e3bfa157bec4cf1bcefa53b
  check_slot() {
    test -b "/dev/$1"
    test "$(cat "/sys/class/block/$1/start")" -eq "$2"
    test "$(cat "/sys/class/block/$1/size")" -eq 1280
    grep -Fxq "PARTNAME=$3" "/sys/class/block/$1/uevent"
  }
  test "$(id -u)" -eq 0
  test "$(cat /sys/class/block/mmcblk0/queue/logical_block_size)" -eq 512
  check_slot mmcblk0p11 5154 0:APPSBL
  check_slot mmcblk0p12 6434 0:APPSBL_1
  test "$(wc -c < "$image")" -eq 655360
  printf '%s  %s\n' "$expected" "$image" | sha256sum -c -
  for partition in /dev/mmcblk0p11 /dev/mmcblk0p12; do
    dd if="$image" of="$partition" bs=512 count=1280
    sync
    printf '%s  %s\n' "$expected" "$partition" | sha256sum -c -
  done
)
```

两个槽位都通过后，按[第 5 节](#5-进入-u-boot-web-恢复页)验证 JOY 上电和恢复页的版本，再刷入 OpenWrt。此步骤只写两个 APPSBL 槽。

## 5. 进入 U-Boot Web 恢复页

1. 网线一端接电脑，另一端接后羿的 **WAN 口**。
2. 将电脑有线网卡 IPv4 手动设为 `192.168.1.2`，子网掩码 `255.255.255.0`，默认网关留空。
3. 拔掉路由器电源，按住机身上的 **JOY** 按键不放，插上电源；等开机指示灯闪烁结束后松手。
4. 浏览器访问 `http://192.168.1.1/`，确认页面显示 `Firmware update`，且页脚为 `uboot2.0 version:25.02.06`。

## 6. 通过 U-Boot 网页刷机

1. 在 `Firmware update` 页面选择已校验好的 **`factory.bin`**，点击提交（只点一次）。
2. 页面显示 `UPDATE IN PROGRESS` 后**保持供电，不要断电也不要刷新页面**，等待刷写完成并自动重启。

r2 先完整解压 ZIP，只上传其中的 BIN。以下命令以 r2 为例，r1 请换成 `re-cs-03-nss-factory.bin`。

```sh
curl -F "firmware=@re-cs-03-nss-r2-apps-factory.bin;type=application/octet-stream" http://192.168.1.1/
```

> **注意**：PowerShell 7 的 `Invoke-WebRequest -Form` 生成的 multipart 会被 U-Boot 内置的 lwIP 上传服务立即重置连接。在 Windows 上请使用系统自带的 `curl.exe`。

## 7. 首次启动与检查

1. 路由器重启后，把网线从 WAN 口拔出，改插到任意 **LAN 口**，电脑网卡恢复为自动获取 IP（DHCP）。
2. 用有线网关打开 LuCI，核对版本并设置管理员密码。r2 新装地址为 `192.168.69.1`，保留已有 OpenWrt 地址。r2 用户请在电脑上按[离线安装说明](../firmware/r2-06b821c3/INSTALL.txt)补齐 Mihomo 核心。
3. 确认 LAN 管理正常、eMMC 分区识别正常后，先在后台正常重启一次。之后按[首次配置](configure.md)设置网络与存储，并对照[验收清单](validation.md)跑一遍测试。

> 首次进入 LuCI 可能需要等 1–2 分钟：首次启动要加载 NSS 固件并初始化服务，稍等再刷新页面。

## 8. 常见问题排查

* **打不开 U-Boot 页面**：检查网线是否插在 **WAN 口**、电脑 IP 是否设为 `192.168.1.2/24` 且网关留空、JOY 键有没有卡住。如果页面或版本号对不上，立即停止操作。
* **拿不到 DHCP 地址**。先检查电脑连接 LAN 时能否协商速率。r2 新装可临时设置 `192.168.69.2/24` 访问 `192.168.69.1`。r1 可临时设置 `192.168.68.2/24` 访问 `192.168.68.1`，再尝试 `192.168.1.2/24` 访问 `192.168.1.1`，网关留空，检查后恢复 DHCP。改过 LAN 地址的设备还需检查原网段。不要为排查而清空可写层。
* **彻底连不上后台**。按[恢复指南](recovery.md)从 U-Boot 重装或恢复。
* **上传时连接被立即重置**：这是 PowerShell 7 `Invoke-WebRequest -Form` 的 multipart 与 U-Boot 内置 lwIP 服务不兼容，改用 `curl`（见第 6 节）。
* **按 JOY 没反应**：进恢复页按的是机身 **JOY 实体按键**，不是复位小孔；复位小孔仅在 JOY 方案失效时作为兜底。另外 U-Boot 恢复页只监听 **WAN 口**，刷完进入系统必须把网线换回 LAN 口。
* **刷完蓝灯常亮但 LAN/Wi-Fi 全部静默**：说明系统已启动但网络未就绪。先确认网线插在 LAN 口、电脑恢复 DHCP；若刷的是其他社区构建，也可能是交换机 CPU 端口映射与实机不符（本项目固件已按实机调整并验收）。仍无响应时按[恢复指南](recovery.md)重刷。
* **从其他 OpenWrt 构建换到本固件**：旧系统留在 `rootfs_data` 的配置会被沿用，可能与 6.18 NSS 新栈冲突。能进系统时在 SSH 执行 `firstboot -y && reboot` 恢复默认配置；进不了系统时按[恢复指南](recovery.md)重刷。另注意 6.12 老栈（qca-nss-dp / qca-ssdk / EDMA）与 6.18 新栈（qca-nss-drv / ECM）互不兼容，旧构建的 `.ko` 和备份配置不要直接导入。
