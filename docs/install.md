# 安装到京东云后羿 RE-CS-03

本手册适用于铭牌型号为 **RE-CS-03** 的京东云后羿 AX3000，使用原厂 eMMC 分区布局。实机起点为原厂 `JDCOS-4.5.3.r4532`。其他原厂版本、其他 AX3000 型号和改过的分区布局均需分别验证。

## 1. 判断当前入口

| 设备状态 | 从哪里开始 |
| --- | --- |
| 按住 JOY 上电后，已能打开兼容的 U-Boot 恢复页 | 跳到[网页安装](#3-通过-u-boot-网页安装)。实测页脚为 `uboot2.0 version:25.02.06`。 |
| 系统仍是原厂，有厂商或设备维护方提供的已授权 root 维护终端 | 核对分区并按[更换 U-Boot](#2-通过已有授权维护终端更换-u-boot)操作。 |
| 只有原厂管理网页，或无法确认型号、分区和维护权限 | 先取得受支持的维护入口或请设备维护方处理。 |

提前准备一根网线、稳定电源、控制电脑、镜像和相应 SHA-256，并把本机数据及恢复所需备份保存到设备以外。连接只用于刷机的电脑和路由器，断开路由器的其他网线。

## 2. 通过已有授权维护终端更换 U-Boot

此处的更换顺序依据 CodeBuddy CLI 在样机上的操作记录。开始前需已有授权 root 维护访问，能备份本机数据、传入文件并校验写入结果。实机的两个 APPSBL 槽读回一致，随后恢复页可达。分区或当前启动槽状态无法确认时，停在只读检查阶段。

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

5. 双槽通过后，按下节进入恢复页确认页脚及 `Firmware update` 表单。首先确认恢复页能稳定访问，再写系统镜像。

> 提示：更换后的 U-Boot 在样机上曾启动原厂 B 槽 `4.5.2.r4522`。该机在同一轮维护中也改过启动配置，因此这一结果只覆盖那台样机当时的启动状态。上面的写入步骤只涉及两个 APPSBL 槽。

## 3. 通过 U-Boot 网页安装

1. 选择与设备和入口相符的镜像。

   | 镜像 | 已有证据 |
   | --- | --- |
   | 后羿 OpenWrt `25.12.6` 无 NSS 基线，Linux `6.12.112`，15,108,314 字节 | 经该 U-Boot 恢复页上传并启动，已通过 LAN 管理验证。SHA-256 `5befec5b4e9398d4c5464e6180303cf821713ab6ae5cad5ecb058b55b0022b6f`。 |
   | `r0-06b821c3` NSS 软件版 `factory.bin`，Linux `6.18.66`，62,108,460 字节 | 镜像结构已核验且同版系统已在原分区启动运行。这个确切成品经 U-Boot 网页写入及随后的首次启动仍待完整验收。SHA-256 `7ed7ab244f778242c0d596c624cbd36cf11bc5d42fe2d5e5e6af5c0b79a35036`。 |

   首次安装优先选已跑通网页写入的基线。文件名、来源和校验命令见[镜像选择和校验](../firmware/README.md)。该网页的固件入口使用 **`factory.bin`**。

2. 给电脑的有线接口设 `192.168.1.2/24`，默认网关留空。网线接后羿的 **WAN 口**。断开路由器电源，按住机身 **JOY** 后重新通电。等指示灯结束开机闪烁后松手。打开 [U-Boot 恢复页](http://192.168.1.1/)，用页面标题和版本确认设备已进入 `Firmware update`。
3. 在 `Firmware update` 表单选择已核验的镜像，提交后等待设备自动重启。`UPDATE IN PROGRESS` 说明上传已被接收，须继续等设备完成刷写和重启后验收。刷写期间保持供电，不要重复提交。
4. 自动重启后，把网线从 WAN 换到 **LAN**，电脑有线恢复 DHCP。确认电脑拿到 `192.168.1.x/24` 地址，打开 [LuCI](http://192.168.1.1/) 并核对系统版本。若 DHCP 暂时无响应，可暂用 `192.168.1.2/24`，待系统稳定后逐个 LAN 口检查链路和管理页。
5. 成功进入 LuCI 后设置管理员密码，确认至少一个 LAN 口可管理，验证 eMMC 能被识别，再做一次普通软件重启。重启后再次核对版本和管理网络。应用版启动后，继续[首次配置](configure.md)和[验收](validation.md)。

## 4. 何时停止并转恢复

- 找不到恢复页时，先核对当前网线端口、电脑 IPv4 地址和网关，再确认 JOY 确实回弹。没有确认页面标题和版本前，先暂停写入。
- 网页显示上传成功而 LAN 没有管理响应时，先核对自动重启确实完成，再检查 LAN DHCP、静态地址下的 ARP 和 HTTP。旧固件留下的可写层可能继承旧地址或旧网桥配置。指示灯和链路灯都只能作为状态线索。
- LAN 仍无法管理时，切回已验证的 U-Boot WAN 恢复入口，按[恢复手册](recovery.md)回到已知可启动的镜像。保留现有 GPT、ART、旧可写层和用户数据，等确认原因后再继续。
