# Mihomo 1.19.34 source materials

The `r0-06b821c3` factory image packages the upstream Mihomo 1.19.34 Linux ARM64 executable without patching or stripping it. The firmware SHA-256 is `7ed7ab244f778242c0d596c624cbd36cf11bc5d42fe2d5e5e6af5c0b79a35036`. The upstream executable identifies commit `0455d0d28c4526937380505153e65a843d8612e8`, Go `1.26.11`, `GOARM64=v8.0`, the `with_gvisor` build tag, and `CGO_ENABLED=0`. It reports `vcs.modified=true`. [Upstream release](https://github.com/MetaCubeX/mihomo/releases/tag/v1.19.34) · [ARM64 build job](https://github.com/MetaCubeX/mihomo/actions/runs/42974987698/job/130371915354)

| File | Bytes | SHA-256 |
| --- | ---: | --- |
| [Source at commit `0455d0d28c45`](https://codeload.github.com/MetaCubeX/mihomo/tar.gz/0455d0d28c4526937380505153e65a843d8612e8) | 1,299,392 | `db0cc4145fe4024e9c2386bd4768bf23a69c8789610d56d7243819e2f77c0cfe` |
| [Release `vendor.tar.gz`](https://github.com/MetaCubeX/mihomo/releases/download/v1.19.34/vendor.tar.gz) | 17,429,609 | `a0a27ab5917d4744a652c68a90cc3ca196a0d1c7f1b66cd3fa3b2933ff6c3dc0` |
| [Release `toolchain.tar.gz`](https://github.com/MetaCubeX/mihomo/releases/download/v1.19.34/toolchain.tar.gz) | 67,840,835 | `a8b335e288dc31e6f81e422f96a512c9e347be472d59532133801e8dc0d74470` |
| [Build workflow at the fixed commit](https://raw.githubusercontent.com/MetaCubeX/mihomo/0455d0d28c4526937380505153e65a843d8612e8/.github/workflows/build.yml) | 23,983 | `5e6b83a5de95bdc1a3dfc0ef4475611a43ce2ffefecf047ede75bf2adf386f9b` |
| [Original executable, gzip](https://github.com/MetaCubeX/mihomo/releases/download/v1.19.34/mihomo-linux-arm64-v1.19.34.gz) | 20,684,679 | `daaf78a6240a282cdfd75bcbf98fe321f6bd52765cc29e79f344191198f0b50f` |
| Original executable, ELF | 57,344,126 | `022da41e03ce70641a2f50c485b4f69ade8f1c7aeeece2cf1ec45c614a029441` |
| [Public CA bundle used by the build](ca-certificates.crt) | 180,744 | `185d96cba669be5e215d2b73c15e289930779717163f9d5c6ea3c0a55f2183cc` |
| [Upstream GPL-3.0 license](LICENSE) | 35,149 | `3972dc9744f6499f0f9b2dbf76696f2ae7ad8af9b23dde66d6af86c9dfb36986` |

The source archive was checked against Git tree `5b00e24b977cab5024e872cc2c9fab1f89dc5851`, including the content and mode of all 1,050 files. The official vendor and toolchain archives were downloaded and checked against the release hashes.

## Prepare the build inputs

The tracked `component/ca/ca-certificates.crt` at this commit is empty. The release workflow copies the build runner's CA bundle to that path before `go build`. The bundled CA file here contains 120 public certificates. It was extracted from the verified ELF at byte offset `50,467,840`, using the address and length of its embedded byte slice.

Starting from the fixed source commit, put the contents of `vendor.tar.gz` in the source directory and replace `component/ca/ca-certificates.crt` with this copy before building.

```sh
tar -xzf mihomo-0455d0d28c4526937380505153e65a843d8612e8.tar.gz
src=mihomo-0455d0d28c4526937380505153e65a843d8612e8
tar -xzf vendor-v1.19.34.tar.gz -C "$src"
install -m 0644 ca-certificates.crt "$src/component/ca/ca-certificates.crt"
```

The vendor file name in this example is the name used in the source supplement. It is the original upstream `vendor.tar.gz` under a versioned name. Follow the fixed workflow for the Go toolchain and build flags. The original executable's build timestamp is `Wed Nov 11 06:48:46 UTC 2026`. A byte-for-byte rebuild of the executable has yet to be verified. [Workflow source](https://github.com/MetaCubeX/mihomo/blob/0455d0d28c4526937380505153e65a843d8612e8/.github/workflows/build.yml)
