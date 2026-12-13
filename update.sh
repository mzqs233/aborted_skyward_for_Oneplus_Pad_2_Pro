#!/bin/bash
# 把 fork 更新到上游最新,并重建镜像。
#
#   bash /d/RecForPad/skyward/update.sh            只更新源码
#   bash /d/RecForPad/skyward/update.sh --build    更新后构建 + 打包 + 刷入
#
set -u
REPO=/d/RecForPad/skyward
OUT=/d/RecForPad/skyward/_artifacts/out
TOOLS=/d/RecForPad/tools/platform-tools
NDK=D:/RecForPad/toolchain/android-ndk-r29
export PATH="$HOME/.cargo/bin:$TOOLS:/d/RecForPad/toolchain/lz4-1.10.0:$PATH"
export ANDROID_NDK_HOME="$NDK"
export MSYS_NO_PATHCONV=1

cd "$REPO" || exit 1

echo "=== 拉取上游 ==="
git fetch upstream --tags --prune || exit 1

BEHIND=$(git log --oneline HEAD..upstream/main | wc -l)
echo "上游领先 $BEHIND 个提交:"
git log --oneline HEAD..upstream/main | head -20

if [ "$BEHIND" -eq 0 ]; then
    echo "已是最新,无需更新。"
    exit 0
fi

echo
echo "=== 备份当前状态到 backup-before-update 分支 ==="
git branch -f backup-before-update HEAD

echo
echo "=== 上游改了这些我也动过的文件(可能冲突) ==="
BASE=$(git merge-base HEAD upstream/main)
MINE=$(git diff --name-only "$BASE"..HEAD)
THEIRS=$(git diff --name-only "$BASE"..upstream/main)
echo "$MINE" | grep -Fxf <(echo "$THEIRS") || echo "(无重叠,应该能干净 rebase)"

echo
echo "=== rebase 到上游 ==="
if ! git rebase upstream/main; then
    cat <<'EOF'

--------------------------------------------------------------
!! 有冲突,需要手动处理:

   git status                    # 看哪些文件冲突
   # 编辑冲突文件,搜 <<<<<<< 找冲突块
   git add <文件>
   git rebase --continue

   想放弃、回到更新前:
   git rebase --abort
   git reset --hard backup-before-update

冲突处理要点:
 - devices/erhai.toml 是你的设备配置,新文件,不会冲突;若上游改了
   配置 schema,按新 schema 调字段即可。
 - crates/skyward-ui/src/font.rs 是"自己光栅化"的绕行修复。如果上游
   换了 ab_glyph 版本、或自己改了 draw 路径,优先用上游的,丢掉这边:
       git checkout --theirs crates/skyward-ui/src/font.rs
   (rebase 时 --theirs 指的是 upstream 那一侧)
 - 其余几处都是"按一加设备实际情况放宽上游假设",冲突时保留你的,
   把上游新增的部分手工并进来。
--------------------------------------------------------------
EOF
    exit 1
fi

echo
echo "=== 更新完成 ==="
git log --oneline -8

if [ "${1:-}" != "--build" ]; then
    cat <<'EOF'

源码已更新。要构建并刷入,再跑:
   bash /d/RecForPad/skyward/update.sh --build

注意:上游若改了版本号,镜像里的版本行会跟着变,这是对的。
EOF
    exit 0
fi

echo
echo "=== 构建(clippy + release) ==="
cargo ndk -t arm64-v8a --platform 30 clippy --locked --workspace --all-targets -- -D warnings 2>&1 | tail -8 || {
    echo "!! clippy 失败,先修代码再构建"; exit 1; }
cargo ndk -t arm64-v8a --platform 30 build --locked --release -p skyward 2>&1 | tail -3 || exit 1
cargo ndk -t arm64-v8a --platform 30 build --locked --release -p skyward-pack 2>&1 | tail -3 || exit 1

echo
echo "=== 设备状态 ==="
MODE=$(adb shell getprop ro.boot.mode 2>/dev/null | tr -d '\r')
echo "ro.boot.mode = ${MODE:-<未连接>}"
if [ "$MODE" = "recovery" ]; then
    echo "设备在 recovery,先重启回系统再打包(打包要 root):"
    echo "   adb reboot   然后等 45 秒,再重跑本脚本 --build"
    exit 0
fi

echo
echo "=== 推产物到设备 ==="
adb push "$REPO/target/aarch64-linux-android/release/skyward"      /data/local/tmp/pack/skyward      | tail -1
adb push "$REPO/target/aarch64-linux-android/release/skyward-pack" /data/local/tmp/pack/skyward-pack | tail -1
adb push "$REPO/devices/erhai.toml"                                 /data/local/tmp/pack/erhai.toml     | tail -1

echo
echo "=== 在设备上打包 ==="
adb shell 'su -c "chmod 755 /data/local/tmp/pack/skyward /data/local/tmp/pack/skyward-pack; export PATH=/data/local/tmp/bin:\$PATH; cd /data/local/tmp/pack && ./skyward-pack recovery --stock /data/local/tmp/recovery_a.img --binary ./skyward --system-init ./system-init --config ./erhai.toml --font ./MiSansVF.ttf --mono ./KirkMono-Regular.ttf --mono-license ./KirkMono-OFL.txt --out /data/local/tmp/skyward-erhai.img"' 2>&1 | tr -d '\r' | tail -3

echo
echo "=== 写入 recovery_a ==="
adb shell 'su -c "dd if=/data/local/tmp/skyward-erhai.img of=/dev/block/by-name/recovery_a bs=4M; sync; sha256sum /dev/block/by-name/recovery_a /data/local/tmp/skyward-erhai.img"' 2>&1 | tr -d '\r' | tail -3
adb pull /data/local/tmp/skyward-erhai.img "$OUT/skyward-erhai.img" | tail -1

echo
echo "=== 重启进 recovery 验证 ==="
adb reboot recovery
echo "等 45 秒后检查:"
echo "   adb devices"
echo "   adb shell 'ps -A | grep phoenix'      # 应无输出"
echo "   adb shell 'cat /proc/uptime'          # 待 5 分钟以上不重启"
