# 京东云后羿 AX3000（RE-CS-03）· OpenWrt NSS r3 预发布版

[下载完整离线 ZIP](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/download/r3-06b821c3/re-cs-03-nss-r3-offline.zip) · [ZIP 校验值](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/download/r3-06b821c3/re-cs-03-nss-r3-offline.zip.sha256) · [安装说明](https://github.com/DeperTan/houyi-re-cs-03-openwrt/tree/r3-06b821c3/config/p23) · [软件清单](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/download/r3-06b821c3/r3.manifest)

**本版供测试。** 已通过隔离环境的四轮启动和断网安装测试，尚未完成 r3 在后羿上的刷入、首次启动、冷启动与故障回退验收。日常使用建议选 [r2 应用版](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/tag/r2-06b821c3)。

## 1. 主要变化

- 保持原厂分区表和现有 U-Boot。符合条件时自动将可写层从 p22（128 MiB）迁移至 p23（1 GiB），保留 p22 作为回退。已经使用 p23 的设备沿用原配置。
- 只读系统沿用 r2 的 329 个软件包。额外的 109 个 APK 在 p23 挂载成功后离线安装。安装完成后合计 438 个包、37 个 LuCI 应用。原有 Mihomo 核心会保留。
- 新增 AdGuard Home、Aria2、Transmission、MiniDLNA、PBR、Travelmate、vnStat、ttyd 等 18 个 LuCI 应用。新服务按需开启，下载目录请另选可写的数据盘。

## 2. 怎么刷

仅适用于 RE-CS-03 原厂 eMMC 分区布局，按 U-Boot 25.02.06 恢复页准备。已改大分区或无法确认布局的设备请勿直接刷。先备份配置和重要数据。

1. **下载并完整解压上面的 ZIP**，核对 SHA-256。电脑直连当前 OpenWrt 的 LAN 口。按[预置说明](https://github.com/DeperTan/houyi-re-cs-03-openwrt/tree/r3-06b821c3/config/p23)在电脑上运行 `stage-r3.ps1` 或 `stage-r3.sh`，通过 SSH 将离线包预存到设备。无需互联网。
2. 显示 `R3_CACHE_STAGED` 或 `R3_CACHE_PRESENT` 后再进 U-Boot。只向 Firmware update 页面上传解压出的 `re-cs-03-nss-r3-extroot-factory.bin`。保留 p22、p23，写入期间保持供电。
3. 系统启动后网线接 LAN，电脑恢复 DHCP。符合迁移条件的设备会自动重启一次。可写层切换完成后脚本从本机安装应用。全新默认管理地址为 `192.168.69.1`，升级时可能保留原地址。
4. 用 `df -h /overlay` 确认 p23，用 `cat /tmp/houyi-offline.log` 查看安装结果。首次成功显示 `R3_OFFLINE_OK`，后续启动显示 `R3_OFFLINE_ALREADY_INSTALLED`。

**单刷 BIN 不含新增离线应用。** 如果只能从 U-Boot 开始，先刷 BIN，待系统启动、可通过 SSH 管理后，再用电脑预置离线包并正常重启一次。无需重新刷机。

## 3. 回退与材料

p23 不可用时，OpenWrt 可回到 p22。p22 保留迁移时的状态，后续改动不会反向同步。已有自定义挂载、未知文件、已修改的软件包数据库或剩余空间不足时，扩容或自动安装可能跳过。请先看日志，勿清空分区强行重试。

[四轮模拟启动记录](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/download/r3-06b821c3/boot-test.txt) · [构建和测试](https://github.com/DeperTan/houyi-re-cs-03-openwrt/tree/r3-06b821c3/tests/p23-extroot) · [配方、许可标注与源码补件说明](https://github.com/DeperTan/houyi-re-cs-03-openwrt/tree/r3-06b821c3/firmware/r3-06b821c3/redistribution) · [校验清单](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases/download/r3-06b821c3/SHA256SUMS)

感谢 OpenWrt、LuCI、pmyy-wt、kuncy7 及各应用和驱动维护者。欢迎在 [Issues](https://github.com/DeperTan/houyi-re-cs-03-openwrt/issues) 反馈原系统版本、分区布局和脱敏后的日志。如果对你有帮助，欢迎给仓库点个 ⭐ Star。
