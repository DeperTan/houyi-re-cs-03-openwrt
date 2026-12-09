# 安装到京东云后羿 RE-CS-03

## 1. 安装前准备

1. 确认机身铭牌为 **RE-CS-03**，且保留原厂 eMMC 分区布局。原厂起点已验证为 `JDCOS-4.5.3.r4532`。其他型号、原厂版本和改过的分区布局需单独核对。
2. [下载并核对镜像的 SHA-256](../firmware/README.md)。安装使用 `r0-06b821c3` 的 NSS factory 镜像。准备 `25.12.6` 基线作为已验证的回退镜像。
3. [备份本机系统、配置与用户数据](recovery.md#安装前备份)，将备份复制到电脑或其他设备。准备直连网线和稳定电源，断开路由器的其他网线。

## 2. 确认 U-Boot 恢复入口

1. 将电脑网线接后羿的 **WAN 口**，把电脑有线 IPv4 设置为 `192.168.1.2/24`，默认网关留空。
2. 断开路由器电源，按住机身 **JOY** 后重新通电，等开机闪烁结束再松手。打开 [恢复页](http://192.168.1.1/)，核对页面是 `Firmware update`。已验证的 U-Boot 页脚为 `uboot2.0 version:25.02.06`。
3. 如果只能进入原厂管理页，先确认是否已有厂商或设备维护方提供的授权 root 终端。有这个入口时可按[更换 U-Boot](#6-通过已有授权维护终端更换-u-boot)操作。设备型号、分区或维护入口无法确认时，暂停写入并联系设备维护方。

## 3. 通过 U-Boot 网页安装

1. 在 `Firmware update` 表单选择已核验的 **`factory.bin`**，提交一次。
2. 看见 `UPDATE IN PROGRESS` 后继续保持供电，等待设备完成写入并自动重启。

## 4. 首次启动

1. 自动重启后把网线从 WAN 换到 **LAN**，将电脑有线恢复 DHCP。
2. 确认电脑获得 `192.168.1.x/24` 地址，打开 [LuCI](http://192.168.1.1/) 并核对运行版本，设置管理员密码。
3. 确认 LAN 可管理、eMMC 能识别，再做一次普通软件重启。按[首次配置](configure.md)设置上联与存储，并按[验收清单](validation.md)复测。

## 5. 停止写入与恢复

- 找不到 U-Boot 恢复页时，检查网线是否在 WAN、电脑有线地址和网关，以及 JOY 是否回弹。页面和版本无法确认时停止。
- 网页接收镜像后，若正常启动仍没有 LAN DHCP，可用 `192.168.1.2/24`、空网关逐个 LAN 口检查链路、ARP 和 HTTP。旧可写层可能保留旧地址或网桥配置。以实际管理连通性和版本判断是否启动成功。
- LAN 仍无法管理时，按[恢复指南](recovery.md)使用已知能启动的镜像并保留原分区及数据。日后更新请查[升级条件](recovery.md#升级)。

## 6. 通过已有授权维护终端更换 U-Boot

此步骤仅适用于已有授权 root 维护访问，且能备份本机数据、传入文件并校验读回结果的设备。下列操作范围为两个 APPSBL 分区。分区或当前启动槽状态无法确认时，停在只读检查阶段。

1. 在电脑上取固定提交的 `uboot.mbn`。它应为 **543,506 字节**，校验值如下。补零至 **655,360 字节（640 KiB）**，再次核对大小和 SHA-256。将 `uboot-640k.bin` 经已授权的文件传输通道送到设备的 `/tmp/uboot-640k.bin`。[固定版本 U-Boot 文件](https://raw.githubusercontent.com/pmyy-wt/jdc_re-cs-03/37753b786ba019e52815557971160b54b97e8f0b/uboot.mbn)

   ```sh
   (
     set -eu
     printf '%s\n' '8097946c587389c4b1c80d9f1779f3c454136188ca598b2cf8052c799d3ac996  uboot.mbn' | sha256sum -c -
     dd if=/dev/zero of=uboot-640k.bin bs=512 count=1280
     dd if=uboot.mbn of=uboot-640k.bin bs=512 conv=notrunc
     printf '%s\n' '61d6aba6522356cf8a51b0ddbf5236eb482902626e3bfa157bec4cf1bcefa53b  uboot-640k.bin' | sha256sum -c -
   )
   ```

2. 在授权维护终端中确认下表。起始扇区、扇区数和 `PARTNAME` 可分别在 `/sys/class/block/mmcblk0pN/start`、`size` 和 `uevent` 核对。还应确认 `mmcblk0` 的逻辑扇区为 512 字节。表中任一项不一致时停止。

   | 设备 | GPT 分区名 | 起始扇区 | 扇区数 |
   | --- | --- | ---: | ---: |
   | `/dev/mmcblk0p11` | `0:APPSBL` | 5154 | 1280 |
   | `/dev/mmcblk0p12` | `0:APPSBL_1` | 6434 | 1280 |
   | `/dev/mmcblk0p18` | `0:HLOS` | 34338 | 12288 |
   | `/dev/mmcblk0p19` | `0:HLOS_1` | 46626 | 12288 |
   | `/dev/mmcblk0p20` | `rootfs` | 58914 | 122880 |
   | `/dev/mmcblk0p21` | `rootfs_1` | 181794 | 122880 |

3. 写入前先备份本机 GPT、启动相关分区、ART、原系统和用户数据，按[恢复手册](recovery.md)准备现场恢复手段。单独备份两个原 U-Boot 槽，复制到电脑并核对 SHA-256。`/tmp` 会在设备重启后清空。

   ```sh
   (
     set -eu
     dd if=/dev/mmcblk0p11 of=/tmp/houyi-appsbl-original.bin bs=512 count=1280
     dd if=/dev/mmcblk0p12 of=/tmp/houyi-appsbl-1-original.bin bs=512 count=1280
     sha256sum /tmp/houyi-appsbl-original.bin /tmp/houyi-appsbl-1-original.bin
   )
   ```

4. 按槽依次写入并读回校验。先核对设备收到的 640 KiB 镜像，再写 p11、同步、校验 p11，然后处理 p12。下面的子 shell 遇到错误即停止。任何写入或校验失败时，保持供电和当前维护会话，使用已保存的本机备份处理后再决定是否重启。这个过程只写两个 APPSBL 分区。

   ```sh
   (
     set -eu
     image=/tmp/uboot-640k.bin
     expected=61d6aba6522356cf8a51b0ddbf5236eb482902626e3bfa157bec4cf1bcefa53b
     printf '%s  %s\n' "$expected" "$image" | sha256sum -c -
     for partition in /dev/mmcblk0p11 /dev/mmcblk0p12; do
       dd if="$image" of="$partition" bs=512 count=1280
       sync
       printf '%s  %s\n' "$expected" "$partition" | sha256sum -c -
     done
   )
   ```

5. 双槽通过后，按第 2 节进入恢复页确认页脚及 `Firmware update` 表单。首先确认恢复页能稳定访问，再写系统镜像。
