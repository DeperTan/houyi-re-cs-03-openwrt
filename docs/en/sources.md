# Upstream Sources, Patches & Licensing

## Pinned Upstream Repositories

| Component | Pinned Source |
| --- | --- |
| OpenWrt NSS platform | [kuncy7/openwrt-nss-edma @ 06b821c3](https://github.com/kuncy7/openwrt-nss-edma/tree/06b821c32e235d921ccea387c2032f7aea570591) |
| RE-CS-03 board support & board data | [pmyy-wt/jdc_re-cs-03 @ 37753b78](https://github.com/pmyy-wt/jdc_re-cs-03/tree/37753b786ba019e52815557971160b54b97e8f0b) |
| NSS drivers, ECM & firmware recipes | [kuncy7/nss-packages @ d52b55b9](https://github.com/kuncy7/nss-packages/tree/d52b55b982b8e1b61e7764aeb77faaf594ae4857) |
| OpenWrt Packages feed | [openwrt/packages @ e33b91d7](https://github.com/openwrt/packages/tree/e33b91d7d0e47d646b9eabe930bfbfd885ba88ec) |
| LuCI | [openwrt/luci @ c6f2c57f](https://github.com/openwrt/luci/tree/c6f2c57fa2fb3e92418f4b531c874040f431e49a) |

Package versions are listed in the build `.manifest`; source commits and binary dependency hashes are defined in [`build.sh`](../../build.sh).

## Board Patch

[`patches/0001-re-cs-03-board.patch`](../../patches/0001-re-cs-03-board.patch) builds on pmyy's port:

* Sets QCA8337 switch CPU port to `6`, preserving physical LAN 1/2/3 and a dedicated WAN port.
* Defines the 6 MiB FIT partition and `factory` image layout.
* Preserves wireless regulatory domain enforcement.

Two upstream board-data files are fetched at build time from the pinned commit with SHA-256 verification. Device-specific wireless calibration is read from the router's `ART` partition by the driver.

## Community Method & Credits

The no-disassembly root entry (the `set_port_forward` `src-dport` injection) was previously discovered by the community for other JDCloud devices (Arthur/BE6500 and friends), and it has public records on the RE-CS-03 as well:

* [Enshan tid=8491313](https://www.right.com.cn/forum/thread-8491313-1-1.html) (mafangtian): injection verified on r4532, used to stop PCDN and block cloud links;
* [Enshan tid=8492359](https://www.right.com.cn/forum/thread-8492359-1-1.html) ("miner"): a public tutorial that flashes U-Boot after enabling Telnet without disassembly.

On top of these, this project adds: verified injectability of `4.5.3.r4532` (both slots) and `4.5.3.r4546`, byte-verified backup and write procedures, the setup-wizard recovery method, and open-source helper scripts.

## Licensing & Redistribution

* Build recipes and OpenWrt-derived patches in this repo are licensed under [**GPL-2.0-only**](../../LICENSE). Upstream components retain their respective licenses.
* [**MITNC-1.0**](../../LICENSES/LicenseRef-MITNC-1.0.txt) is also available for two kinds of work authored by DeperTan — original prose in `README.md`, `README_en.md` and the Markdown guides under `docs/`, and independently usable original code in `build.sh` and `scripts/`.
* MITNC-1.0 is a source-available license. Where both GPL-2.0-only and MITNC-1.0 are available, you may choose either. The exclusion of Anthropic and other parties under MITNC-1.0 applies only to that license. Existing grants remain in effect.
* MITNC-1.0 does not cover OpenWrt-derived patches, firmware images, board data, release materials, quotations or third-party works.
* When redistributing binaries, provide matching sources, patches, and build configs, and respect the redistribution terms of NSS and ath11k firmware/board data.
* Qualcomm NSS firmware is provided under its upstream license. Redistribution requires preserving its copyright notice, conditions, and disclaimer. [Qualcomm NSS firmware license](https://github.com/qosmio/qca-sdk-nss-fw/blob/v2025.05.01/LICENSE.md)
* `uboot.mbn` is not mirrored in this repository; fetch it from the pinned upstream link.

See the [`r0-06b821c3` release materials](../../firmware/r0-06b821c3/redistribution/README.md) for original notices and build inputs for the prebuilt NSS image.

References: [OpenWrt COPYING](https://github.com/openwrt/openwrt/blob/main/COPYING) · [U-Boot Licensing](https://github.com/u-boot/u-boot/blob/master/Licenses/README)
