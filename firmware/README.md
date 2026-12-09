# 镜像选择和校验

| 文件 | 使用入口 | 本项目验证范围 |
| --- | --- | --- |
| `openwrt-qualcommax-ipq50xx-jdcloud_re-cs-03-nss-apps-squashfs-factory.bin` | 兼容 U-Boot 的 `Firmware update` 页面。 | 同一 SHA-256 的文件已完成网页安装、eMMC 读回、断电冷启动及[无线 NSS 验收](../docs/validation.md)。 |
| `houyi-25.12.6-baseline-factory.bin` | 同一 U-Boot 页面，作为后羿已验证的 OpenWrt 安装和回退镜像。 | Linux `6.12.112`，经 Web 安装启动并确认 LAN 管理可用。 |

镜像和 `SHA256SUMS` 随发行件提供。若[自行构建](../docs/build.md)，从 `out/` 取用镜像和当次生成的 SHA-256。已验证成品的配置、feeds、清单和校验值见 [`r0-06b821c3/`](r0-06b821c3/)。

## 固定成品校验值

| 文件 | 字节数 | SHA-256 |
| --- | ---: | --- |
| NSS factory `r0-06b821c3` | 62,108,460 | `7ed7ab244f778242c0d596c624cbd36cf11bc5d42fe2d5e5e6af5c0b79a35036` |
| `houyi-25.12.6-baseline-factory.bin` | 15,108,314 | `5befec5b4e9398d4c5464e6180303cf821713ab6ae5cad5ecb058b55b0022b6f` |

在 Windows PowerShell 中校验文件。

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath .\固件文件名.bin
```

在 Linux 中校验文件。第二条命令检查本项目 NSS factory 文件的布局。

```sh
sha256sum ./固件文件名.bin
bash scripts/verify-factory.sh ./固件文件名.bin
```

核对 SHA-256、板型与使用入口后再上传。当前构建只输出 factory 镜像。
