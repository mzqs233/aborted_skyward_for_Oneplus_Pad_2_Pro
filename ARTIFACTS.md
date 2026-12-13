# `_artifacts/` — Skyward 的产物与素材

`_artifacts/` 放的是**构建出来的东西和从设备上扒下来的东西**，不是源码。
整个目录在 `.gitignore` 里，不会进 git —— 所以这份说明放在 `ARTIFACTS.md`，
跟着源码一起走。

需要重新开始时，整目录删掉也不会丢源码。

## 目录

| 目录 | 大小 | 内容 | 能删吗 |
| --- | --- | --- | --- |
| `out/` | 260M | 构建过程中的镜像、`mkfontpath.sh`、`bootimg.py`/`rd.py`/`lz4legacy.py` 等辅助脚本 | 脚本要留，镜像可删 |
| `release/` | 165M | 发布用的 `.img` / `.zip` / `SHA256SUMS` / `body.md` | 已发过的可删 |
| `dump/` | 465M | 从设备分区 dd 出来的原始镜像（`recovery_a/b`、`boot_a`、`init_boot_a`、`abl` 等） | **建议留**，重打包要用 |
| `firmware/` | 7.7G | `payload.bin`（8.2G 完整 OTA 包）和 `abl.img` | **可以删**，OTA 包里只有 stock recovery 有用，而我们已经从分区 dd 出来了 |
| `glyphtest/` | 12M | 一个独立的小 Cargo 项目，用来复现 `ab_glyph` 的光栅化越界 bug | 可删 |

## 关键文件

- `out/recovery_a.img` — 从设备扒下来的 **stock recovery**，所有打包的基底。
  **别删**，没有它就得重新从设备 dump。
- `dump/recovery_a.img` — 同上（早期 dump 的副本）。
- `release/*.img` — 已发布版本的成品，可用于回滚。

## 辅助脚本（在 `out/` 下）

| 脚本 | 干什么 |
| --- | --- |
| `mkfontpath.sh` | 为设备上的测试准备字体路径（`/data/local/tmp` 是 tmpfs，重启就空） |
| `bootimg.py` | 解析/重打包 Android boot image（V4 header） |
| `rd.py` | 列出或取出 ramdisk 里的条目 |
| `lz4legacy.py` | 解 LZ4 legacy framing（python 的 `lz4.frame` 不认这个格式） |

## 警告

`payload.bin` 占 7.7G。它在 `firmware/` 里，**删了不影响任何已完成的工作** ——
当初用它只是为了拿 stock recovery 和校验分区表，那两件事的产物已经在 `dump/` 里了。
