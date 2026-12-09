# 镜像选择与校验

[English](README_en.md)

| 文件名 | 刷入方式 | 说明与验证状态 |
| --- | --- | --- |
| `openwrt-qualcommax-ipq50xx-jdcloud_re-cs-03-nss-apps-squashfs-factory.bin` | U-Boot `Firmware update` 页面 | **主力 NSS 固件**。已完成网页刷机、eMMC 读写、断电冷启动及 [5 GHz 无线 NSS 加速测试](../docs/validation.md)。 |
| `houyi-25.12.6-baseline-factory.bin` | U-Boot `Firmware update` 页面 | **稳定回退镜像**（Linux `6.12.112`）。已验证网页刷机、启动及 LAN 后台管理正常。 |

预编译固件与 `SHA256SUMS` 可从[项目 Releases](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases)获取。[自行编译](../docs/build.md)时从 `out/` 取用镜像和当次生成的校验文件。已验证成品的配置、feeds、包清单和校验值归档在 [`r0-06b821c3/`](r0-06b821c3/)。

## 固定成品校验值

| 镜像 | 文件大小（字节） | SHA-256 |
| --- | ---: | --- |
| NSS factory `r0-06b821c3` | 62,108,460 | `7ed7ab244f778242c0d596c624cbd36cf11bc5d42fe2d5e5e6af5c0b79a35036` |
| `houyi-25.12.6-baseline-factory.bin` | 15,108,314 | `5befec5b4e9398d4c5464e6180303cf821713ab6ae5cad5ecb058b55b0022b6f` |

## 校验命令

**Windows (PowerShell)：**

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath .\固件文件名.bin
```

**Linux：**

```sh
sha256sum ./固件文件名.bin
# 额外检查 NSS factory 镜像的分区与布局是否完整
bash scripts/verify-factory.sh ./固件文件名.bin
```

> **注意**：上传刷机前请务必核对 SHA-256 和设备型号。目前构建流程只输出 `factory.bin`（适用于 U-Boot 刷机）。
