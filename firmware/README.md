# 镜像选择和校验

| 文件 | 使用入口 | 本项目验证范围 |
| --- | --- | --- |
| `openwrt-qualcommax-ipq50xx-jdcloud_re-cs-03-nss-apps-squashfs-factory.bin` | 兼容 U-Boot 的 `Firmware update` 页面。试装前准备恢复镜像并保留现场接线条件。 | 已从 eMMC 启动并完成 [应用与 NSS 验收](../docs/validation.md)。同一份 factory 文件的 Web 写入尚未现场验收。 |
| `houyi-25.12.6-baseline-factory.bin` | 同一 U-Boot 页面，作为后羿已验证的 OpenWrt 安装和回退镜像。 | Linux `6.12.112`，经 Web 安装启动并确认 LAN 管理可用。 |
| `nwrt-qsdk.bin` | 同一 U-Boot 页面，用于已验证组合的恢复。 | 来源发布针对哪吒 RE-OS-03U。本项目只验证这一份镜像能在 `25.02.06` 与这台 RE-CS-03 的组合上启动。 |

候选应用版和 `25.12.6` 基线随本地评审放在 `firmware/local/`。Git 忽略该目录。克隆源码后，应用版由 [构建脚本](../docs/build.md) 输出到 `out/`。若自行构建，使用该次构建生成的 SHA-256。现有应用版的配置、feeds、清单和校验值在 [`r0-06b821c3/`](r0-06b821c3/) 下。

## 固定成品校验值

| 文件 | 字节数 | SHA-256 |
| --- | ---: | --- |
| 应用版 factory `r0-06b821c3` | 62,108,460 | `7ed7ab244f778242c0d596c624cbd36cf11bc5d42fe2d5e5e6af5c0b79a35036` |
| `houyi-25.12.6-baseline-factory.bin` | 15,108,314 | `5befec5b4e9398d4c5464e6180303cf821713ab6ae5cad5ecb058b55b0022b6f` |
| `nwrt-qsdk.bin` | 52,444,982 | `43b6a8065cc1a12e88a52e0693e8ad6b08ff4abc8283bcc8629e146fefa6c99a` |

恢复镜像取对应文件并用上表校验。[恢复镜像原发布](https://github.com/cbywyz/jdcloud-nezha-ax3000-rescue/releases/tag/v1.0-firmware)

在 Windows PowerShell 中校验文件。

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath .\固件文件名.bin
```

在 Linux 中校验文件。第二条命令用于本项目应用版 factory 文件。

```sh
sha256sum ./固件文件名.bin
bash scripts/verify-factory.sh ./固件文件名.bin
```

布局脚本适用于本项目应用版 factory 文件。核对 SHA-256、板型与使用入口后再上传。当前构建只输出 factory 镜像。
