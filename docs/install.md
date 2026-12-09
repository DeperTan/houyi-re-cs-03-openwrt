# 安装指南（京东云后羿 RE-CS-03）

[English](en/install.md)

## 1. 刷机前准备

1. **确认硬件**。检查机身铭牌为 **`RE-CS-03`**，且保持原厂 eMMC 分区表。最初记录的原厂版本为 `JDCOS-4.5.3.r4532`，NSS 网页安装复测从已有兼容 U-Boot 的设备开始。其他型号或改过分区的机器需另行核对。
2. **准备固件**。按[镜像说明](../firmware/README.md)下载 `re-cs-03-nss-factory.bin` 并核对 SHA-256。需要备用时可提前下载[旧版恢复镜像](../firmware/README.md#2-旧版恢复镜像)。
3. **备份数据**：按[备份指南](recovery.md#刷机前备份)把原厂分区和个人数据备份到电脑。准备一根网线和稳定电源，拔掉路由器上其他多余的网线。

## 2. 进入 U-Boot Web 恢复页

1. 网线一端接电脑，另一端接后羿的 **WAN 口**。
2. 将电脑有线网卡 IPv4 手动设为 `192.168.1.2`，子网掩码 `255.255.255.0`，默认网关留空。
3. 拔掉路由器电源，按住机身上的 **JOY** 按键不放，插上电源；等开机指示灯闪烁结束后松手。
4. 浏览器访问 `http://192.168.1.1/`，确认页面显示 `Firmware update`，且页脚为 `uboot2.0 version:25.02.06`。

> 仍在原厂系统且已有受支持的 root 维护终端时，先按[第 6 节写入 U-Boot](#6-通过维护终端写入-u-boot)。只有原厂管理后台时，先由设备维护方提供授权维护入口。

## 3. 通过 U-Boot 网页刷机

1. 在 `Firmware update` 页面选择已校验好的 **`factory.bin`**，点击提交（只点一次）。
2. 页面显示 `UPDATE IN PROGRESS` 后**保持供电，不要断电也不要刷新页面**，等待刷写完成并自动重启。

## 4. 首次启动与检查

1. 路由器重启后，把网线从 WAN 口拔出，改插到任意 **LAN 口**，电脑网卡恢复为自动获取 IP（DHCP）。
2. 确认电脑拿到了 `192.168.1.x` 网段的地址，浏览器打开 `http://192.168.1.1/` 进入 LuCI，核对系统版本并设置管理员密码。
3. 确认 LAN 管理正常、eMMC 分区识别正常后，先在后台正常重启一次。之后按[首次配置](configure.md)设置网络与存储，并对照[验收清单](validation.md)跑一遍测试。

## 5. 常见问题排查

* **打不开 U-Boot 页面**：检查网线是否插在 **WAN 口**、电脑 IP 是否设为 `192.168.1.2/24` 且网关留空、JOY 键有没有卡住。如果页面或版本号对不上，立即停止操作。
* **刷完重启后拿不到 DHCP**：把电脑静态 IP 设为 `192.168.1.2/24`（网关留空），逐个 LAN 口测试连通性。如果之前留有旧的 `/overlay` 配置，后台地址可能还是你以前改过的网段。
* **彻底连不上后台**。按[恢复指南](recovery.md)从 U-Boot 重装或恢复。

## 6. 通过维护终端写入 U-Boot

原始操作通过原厂管理 API 登录。设备上的 Telnet root 终端从电脑取回镜像，随后在设备内依次写入 `0:APPSBL`（p11）和 `0:APPSBL_1`（p12），两个槽的读回 MD5 都与上传文件一致。完成写入和校验后，通过原厂管理 API 请求重启。启动进入 U-Boot 后，再使用恢复页安装 OpenWrt。

以下步骤从**已经具备受支持的 root 维护入口**开始，以 SSH 和文件传输为例。准备好[离机备份](recovery.md#刷机前备份)，确认终端能运行 `dd` 和 `sha256sum`。分区信息有任何不符，先停在只读核对阶段。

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

如果维护入口支持 SCP，替换 `ROUTER` 后在电脑运行 `scp ./uboot-640k.bin root@ROUTER:/tmp/uboot-640k.bin`。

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

两个槽位都通过后，按[第 2 节](#2-进入-u-boot-web-恢复页)验证 JOY 上电和恢复页的版本，再刷入 OpenWrt。此步骤只写两个 APPSBL 槽。
