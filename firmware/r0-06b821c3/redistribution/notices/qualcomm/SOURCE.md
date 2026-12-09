# Qualcomm firmware notices

These byte-for-byte copies accompany `re-cs-03-nss-factory.bin`, version `r0-06b821c3`, SHA-256 `7ed7ab244f778242c0d596c624cbd36cf11bc5d42fe2d5e5e6af5c0b79a35036`.

| File | Bytes | SHA-256 |
| --- | ---: | --- |
| `LICENSE.nss-firmware.md` | 2,556 | `8d29bfe4129184958db8f226d240f451dd611a9fdd3faf6aac0b8ce926f38280` |
| `LICENSE.ath11k-firmware.md` | 2,548 | `395b1a661bdd2610029e5f92e7385adcf2f730542ac73c90186b91682982a1bf` |
| `Notice.IPQ5018.txt` | 161,358 | `0768d1c28b6886f159703ef929fd3c92ab6bec1cbc9dcae449b17722a824ebcf` |
| `Notice.QCN6122.txt` | 161,358 | `0768d1c28b6886f159703ef929fd3c92ab6bec1cbc9dcae449b17722a824ebcf` |

## NSS firmware

`LICENSE.nss-firmware.md` is `nss-firmware-2025.05.01/LICENSE.md` in `nss-firmware-2025.05.01.tar.zst`. The archive SHA-256 is `10a4b1e69470db150915cb063525436494b8ae4eebb8b50ea6ad894082d7abb0`. [Fixed source archive](https://github.com/qosmio/qca-sdk-nss-fw/releases/download/v2025.05.01/nss-firmware-2025.05.01.tar.zst)

The image includes `12.2-156-MP.R` as its default and `12.5-210-MP.R`. The two IPQ5018 archive members are listed below, relative to `nss-firmware-2025.05.01/`. Their respective directories and nested archives contain no `Notice.txt`. Each nested archive has one regular file, `retail_router0.bin`.

- `QCA_Networking_2022.SPF_12.2/ED1/IPQ5018.ATH.12.2/BIN-NSS.FW.12.2-156-MP.R.tar.bz2`
- `QCA_Networking_2024.SPF_12.5/ED1/IPQ5018.ATH.12.5/BIN-NSS.FW.12.5-210-MP.R.tar.bz2`

## ath11k firmware

`LICENSE.ath11k-firmware.md` is `ath11k-firmware/LICENSE.md` from QuIC `upstream-wifi-fw` at commit `795809c7041582bd51bdfaa1f548b916ae8d4382`. [Fixed license source](https://github.com/quic/upstream-wifi-fw/blob/795809c7041582bd51bdfaa1f548b916ae8d4382/ath11k-firmware/LICENSE.md)

Both `Notice` files match the copies in the firmware filesystem. In the fixed source tree, the IPQ5018 notice is `Notice.txt` in the `WLAN.HK.2.7.0.1-01744-QCAHKSWPL_SILICONZ-1` directory, and the QCN6122 notice is `qcn6122/Notice.txt` in that same directory. In the image they are in `lib/firmware/ath11k/IPQ5018/hw1.0/` and `lib/firmware/ath11k/QCN6122/hw1.0/` respectively. [Fixed ath11k release directory](https://github.com/quic/upstream-wifi-fw/tree/795809c7041582bd51bdfaa1f548b916ae8d4382/ath11k-firmware/IPQ5018_QCN6122_QCN6122/hw1.0/2.7.0.1/WLAN.HK.2.7.0.1-01744-QCAHKSWPL_SILICONZ-1)
