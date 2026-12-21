# 后羿原厂分区的 p23 Overlay 迁移实验

## 1. 目标

保留 U-Boot、GPT、两套系统槽和 p26 数据盘。让首次安装的系统在原厂网络迁移完成后，将软件安装、配置写入等操作使用的可写层从 128 MiB 的 p22 切到 1 GiB 的 p23。两者容量不叠加。此改动不会扩大只读固件槽，也不负责分发额外的应用文件。

前四节记录早期原型的范围。第五节使用 r3 候选的实际文件。固件构建和安装见 [r3 说明](../../config/p23/README.md)。测试用合成数据，线上 r2 保持原样。

## 2. 建议的启动流程

1. 先在 p22 完成 S10boot 的网络、LAN 和配置迁移。等待 S95done 将内部可写层标为就绪，确认 LAN 正常。已经从 p23 运行的机器无需操作。已有自定义 Extroot、启动异常、分区不符或内容不明时跳过。
2. 符合条件时记录一次迁移请求和 p23 的 UUID。安排一次正常重启。应在原固件的 S17houyi-apps 占用 p23 之前完成只读预检，实际迁移时重新检查。
3. 下一次启动在 ROM 的 preinit 中、挂载活动 Overlay 之前处理请求。核实两个文件系统和分区身份，确认 p22 的 `.fs_state` 指向 `2`，消费请求后同步。复制静止的 `upper`，在 p23 重建空的 `work`。勿复制整个 `/` 或活动的工作目录。
4. 检查文件哈希、删除标记、目录属性和链接。先准备 p23 的配置，保留独立安装的已知核心。最后同步、卸载 p23，并原子替换 p22 上的 fstab。标准 Extroot 使用 p23 UUID 挂载 `/overlay`。p22 留在原位，供启动失败时回退。
5. 切换失败不应反复重启。只有成功使用 p23 后产生的新数据仍在 p23，回退到 p22 只恢复迁移时的状态，不会将数据双向同步。

## 3. 已验证的细节

- 实机只读核查确认当前 r2 已用 p23 承载 `/overlay`，p22 为 262144 个扇区，p23 为 2097152 个扇区。文件系统容量会扣除 ext4 元数据及保留空间。
- r2 的 `block detect` 会生成停用的 p22 `/overlay` 占位和停用的 p23 普通挂载占位。针对这两项只接受与设备 UUID、默认路径及三个字段完全匹配的匿名占位。不能仅因出现 `/overlay` 字样就放弃扩容，也不能覆盖用户配置。
- r2 的 BusyBox `cp -a` 能复制测试中的链接和字符设备删除标记，但丢失了 `trusted.overlay.opaque`。原型单独保存、恢复并按路径归一化比对扩展属性。遇到未知属性、符号链接路径或无法校验的记录时停止。
- 样机在使用 Extroot 前的 p23 并非空盘。实验用合成文件重建目录结构，验证原有文件留在分区根目录、不进入合并后的系统目录。如果发现其他目录结构，原型会跳过。不能据一台设备推断所有出厂版本。
- 测试覆盖正常挂载、挂载后写入、再次启动、目标盘缺失、两处中断以及旧核心占位。挂载失败时 `block extroot` 返回非零，实验随后显式挂回内部可写层。完整的 `mount_root`、procd、网口和真实 eMMC 仍需整机验证。切换后服务异常不会触发 fstools 自动回滚。

## 4. 如何复现

[本轮测试输出](results.txt)记录了六组场景、九次虚拟机启动。循环测试中 p23 提供 996780 KiB 文件系统容量，移除目标盘后 p22 提供 117203 KiB。两者均为模拟盘，格式化参数与实机略有区别。

实验主机为 Debian 12 amd64。需要可读的当前内核和匹配的模块、QEMU system x86、qemu-aarch64-static、BusyBox、attr、util-linux、e2fsprogs、kmod、coreutils、squashfs-tools 与 Python 3。运行用户无需宿主机挂载权限。请只使用可信的 r2 解包目录。QEMU 禁用网络，使用两个临时稀疏文件模拟设备，不接宿主磁盘。

在仓库根目录运行，固件文件位于当前目录。脚本仅在虚拟机内运行 guest.sh，不要在宿主机或路由器上直接执行客体脚本。

```sh
sha256sum -c firmware/r2-06b821c3/re-cs-03-nss-r2-apps-factory.bin.sha256
unsquashfs -o 6291456 -d out/r2-unpacked re-cs-03-nss-r2-apps-factory.bin
for scenario in cycle normal empty stock copy select; do
    python3 tests/p23-extroot/vm.py out/r2-unpacked "$scenario" || exit 1
done
```

| 场景 | 检查内容 |
| --- | --- |
| cycle | 四次独立启动，记录请求、切换写入、正常关机后重新启动读取、移除 p23 后回退 |
| normal | 旧独立核心和空占位，另测配置冲突、重复 UUID、符号链接、未知目录和未就绪的 p22 |
| empty | 可直接使用的空白 ext4 文件系统 |
| stock | 已知原厂目录结构的合成样本，确保旧文件留在系统目录之外 |
| copy | 复制完成后模拟中断，保留 p22 选择和原有数据 |
| select | p23 准备完成且已卸载、p22 尚未替换配置时模拟中断 |

## 5. r3 候选镜像验证

原型验证后加入只读预检、一次性请求、ROM preinit、C 复制工具和离线包安装。将候选镜像解到独立目录，使用以下命令复核。QEMU 和离线安装测试均在 Linux 下使用普通用户运行。

```sh
unsquashfs -offset 6291456 -d out/root-r3 out/re-cs-03-nss-r3-extroot-factory.bin
python3 tests/p23-extroot/test-clone.py
sh tests/p23-extroot/test-fstab.sh out/root-r3/usr/sbin/houyi-extroot
python3 tests/p23-extroot/bootvm.py out/root-r3 out/r3-apps.tar
bash tests/p23-extroot/offline.sh out/root-r3 out/r3-apps.tar
```

- `bootvm.py` 以临时文件建立两个 GPT 虚拟盘，按后羿的原厂偏移布置 p22、p23，保留其他分区的停用挂载项。通过四次启动验证请求、复制、持久化、移除 p23 后回到 p22。使用镜像中的 ARM64 mount_root 选择和挂载可写层。测试环境替换了设备名、LAN 就绪和重启信号。省略 TAR 参数时改用小型合成包。
- `offline.sh` 另在隔离的网络和挂载命名空间测试真实缓存、ARM64 APK 与安装脚本。要求主机支持非特权用户命名空间和 OverlayFS，测试中只模拟设备识别，校验拒绝损坏包、p22 跳过、正确安装、二次跳过和无新增自启服务。
- `isolated.c`、`lab.sh`、`lab-guest.sh` 供已刷 r3 的测试机使用。用独立命名空间内的临时 loop 盘模拟复制失败和迁移。这个测试不调用实体机的 mount_root，也不会中断真实 eMMC 写入。不要在使用中的设备上清空可写层以重演首启。
- 仍需将物理断电、硬件实际挂载和已有配置的升级测试与虚拟实验分开记录。不能凭这些测试推断写入时任意拔电均可恢复。

实验使用 Linux 6.18.18 虚拟机内核、真实 ext4 和 OverlayFS。ARM64 用户态的 block、uci、cp、getfattr、setfattr 来自 r2，部分测试辅助命令来自 Debian，测试盘为 vda 和 vdb。核心内容是测试占位文件。两处中断是受控停止，并非写入中拔电。

上游参考包括 [mount_root](https://github.com/openwrt/fstools/blob/b5f65a44/mount_root.c#L39-L94)、[内部可写层选择与回退](https://github.com/openwrt/fstools/blob/b5f65a44/libfstools/overlay.c#L418-L465)、[block 的挂载逻辑](https://github.com/openwrt/fstools/blob/b5f65a44/block.c#L1971-L2073) 和 [Linux OverlayFS 文档](https://docs.kernel.org/filesystems/overlayfs.html#whiteouts-and-opaque-directories)。
