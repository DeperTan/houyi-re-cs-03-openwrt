# Firmware Selection & Verification

[中文](README.md)

| File | Flash Method | Notes & Validation |
| --- | --- | --- |
| `openwrt-qualcommax-ipq50xx-jdcloud_re-cs-03-nss-apps-squashfs-factory.bin` | U-Boot `Firmware update` page | **Main NSS build**. Verified for web flash, eMMC read/write, cold boot, and [5 GHz wireless NSS offload](../docs/en/validation.md). |
| `houyi-25.12.6-baseline-factory.bin` | U-Boot `Firmware update` page | **Fallback image** (Linux `6.12.112`). Verified for web flash, boot, and LAN access. |

Find the prebuilt images and `SHA256SUMS` under [the project’s Releases](https://github.com/DeperTan/houyi-re-cs-03-openwrt/releases). If you [build from source](../docs/en/build.md), use the images and checksums from `out/`. Configs, feeds, manifests, and checksums for the verified image are archived in [`r0-06b821c3/`](r0-06b821c3/).

## Verified Checksums

| Image | Size (bytes) | SHA-256 |
| --- | ---: | --- |
| NSS factory `r0-06b821c3` | 62,108,460 | `7ed7ab244f778242c0d596c624cbd36cf11bc5d42fe2d5e5e6af5c0b79a35036` |
| `houyi-25.12.6-baseline-factory.bin` | 15,108,314 | `5befec5b4e9398d4c5464e6180303cf821713ab6ae5cad5ecb058b55b0022b6f` |

## Verifying Downloads

**Windows (PowerShell):**

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath .\firmware-file.bin
```

**Linux:**

```sh
sha256sum ./firmware-file.bin
# Optional: verify the NSS factory image layout
bash scripts/verify-factory.sh ./firmware-file.bin
```

> **Note:** Always verify the SHA-256 hash and model before flashing. The build currently produces `factory.bin` images only (for U-Boot).
