# 后羿 RE-CS-03 r3 离线应用版候选

适用原厂 GPT 和兼容的 U-Boot 25.02.06。保留 p22（128 MiB）作内部可写层，使用 p23（1 GiB，plugin）作扩展可写层，p26 仍按 r2 数据盘策略处理。容量不相加。r3 的内核、只读系统里的 329 个包以及 256 KiB SquashFS 块大小沿用正式 r2。

## 1. 刷机前准备离线包

解压整个 ZIP。电脑和后羿 LAN 口直连，保持现有 OpenWrt 正常运行。先备份。预置工具需要你拥有该设备的 SSH 管理权限，并能确认它的主机指纹。应用包只通过本地网线传一次，不需要互联网。将环境变量 `CODEX_SECRETS_DIR` 指向自己的私有目录，用于存放 SSH 已知主机记录和可选密钥。

- Windows 用 PowerShell 在解压目录运行 `./stage-r3.ps1 -Router 192.168.69.1 -Ethernet Ethernet`。
- Linux 或 macOS 在解压目录运行 `sh stage-r3.sh 192.168.69.1`。
- 用实际 LAN 地址和有线网卡名替换示例。出现 `R3_CACHE_STAGED` 或 `R3_CACHE_PRESENT` 后再进 U-Boot。传输文件位于当前 p22 或 p23 的 `/overlay/.houyi-r3-apps.tar`。保留至少 32 MiB 余量，不覆盖已经存在的不同文件。

## 2. 刷机与首次启动

使用仓库的常规恢复页流程，只上传 `re-cs-03-nss-r3-extroot-factory.bin`。不要上传 ZIP 或 TAR。保留 p22 和 p23。后续断开网线也能完成安装。

- 已经挂载 p23 的设备会直接使用它，保留配置。首次使用 p22 的设备在 LAN 就绪后，若检查通过，会自动重启一次。此时保持供电。下次启动复制配置和离线包，读回确认，再切换到 p23。
- r3 先验证实际挂载的设备、离线包长度与 SHA-256、空余空间和签名索引，随后调用 APK 的 `--no-network` 模式安装 109 个包。安装前要求 p23 可用空间不少于 320 MiB。独立的 Mihomo 核心仅在缺少时安装。下载、终端及 DNS 等新增服务由用户按需开启。
- 若只能使用 U-Boot 网页，单独上传 BIN 只会得到基础系统和扩容脚本。U-Boot 的这个入口没有一并传输 TAR 的步骤。可以在 r3 启动后运行同一预置工具，再正常重启一次。全程无需外网。
- 旧配置若已更改 APK 数据库，安装程序会拒绝覆盖。存在自定义挂载、无法识别的 p23 内容、文件系统异常或已有其他扩容设置时，先检查实际状态。不要格式化，也不要删除旧文件强行重试。

## 3. 结果与故障回退

```sh
df -h /overlay
cat /tmp/houyi-offline.log
grep -c '^P:' /lib/apk/db/installed
logread | grep -E 'houyi-(offline|extroot)'
```

正常情况下 /overlay 使用 mmcblk0p23。基础包 329 个，完整安装后共 438 个，其中 LuCI 应用 37 个。首次成功标记为 `R3_OFFLINE_OK`，再次启动为 `R3_OFFLINE_ALREADY_INSTALLED`。如果显示 `R3_OFFLINE_NO_CACHE`，请确认步骤 1 已执行且写入的可写层未被清除。

迁移不会格式化分区。p23 缺失时由 OpenWrt 的 mount_root 使用 p22，离线安装程序跳过。p22 保留切换时的配置，后续在 p23 上做的改动不会反向同步。此机制不能检测所有服务或网络故障。APK 写入开始后如果发生中断，脚本保留开始标记并停止重复安装。先备份再检查数据库和日志。

## 4. 新增应用

| 用途 | 内容 |
| --- | --- |
| DNS 和访问控制 | AdGuard Home、HTTPS DNS Proxy、BanIP |
| 无线和路由 | Travelmate、WiFi History、usteer、PBR、NATMap |
| 下载和媒体 | Aria2 与 AriaNg、Transmission 与 Web 界面、MiniDLNA、udpxy、omcproxy |
| 统计和维护 | vnStat、Statistics、IRQBalance、ttyd、ACME、htop |

下载和媒体服务启用前先设置有写权限的数据目录。避免把下载内容存进可写系统层。DNS 服务和策略路由按现有网络选择，避免多个服务同时接管同一端口或规则。

## 5. 重建

在具备 r2 构建依赖及 QEMU 用户态的 Linux 上，按 `scripts/repack-r3.sh` 指向 AArch64 GCC 15.3.0 工具链。使用正式 r2 factory.bin 和独立缓存目录。缓存包含 `config/r3-apk.sha256` 中的四份索引及 109 个 APK，以及 r2 离线版中的 `mihomo-linux-arm64-v1.19.34.gz`。使用空的输出目录。

```sh
bash scripts/repack-r3.sh r2.bin cache out/re-cs-03-nss-r3-extroot-factory.bin
```

生成固件、`r3-apps.tar` 及其校验文件。固件内只保存离线包摘要和长度。两者必须配套。构建中会在临时目录试装，校验软件源签名、路径、权限、文件清单、固件上限和回读内容。
