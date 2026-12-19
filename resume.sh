#!/bin/bash
# 用 Release 补齐 Git 不跟踪的打包输入，不执行安装或发布。
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd -P)"
BASE_URL="https://github.com/weiguangchao/dof-install/releases/latest/download"
LOCAL_DIR=""

fail() {
    echo "$1" >&2
    exit 1
}

case "${1:-}" in
    --local)
        [ "$#" -le 2 ] || fail "用法: ./resume.sh [--local [目录]]"
        LOCAL_DIR=$(cd "${2:-$ROOT_DIR}" && pwd -P)
        ;;
    "") ;;
    *) fail "用法: ./resume.sh [--local [目录]]" ;;
esac

cd "$ROOT_DIR"
[ "$(git rev-parse --show-toplevel)" = "$ROOT_DIR" ] || fail "请在项目的 Git 工作区运行"
work=$(mktemp -d "$ROOT_DIR/.resume.XXXXXX")
trap 'rm -rf "$work"' EXIT
stage="$work/tree"
mkdir -p "$stage/Game" "$stage/MySQL"

download() {
    echo "下载 $1 ..."
    curl -fsSL --proto "=https" --retry 2 --connect-timeout 15 -o "$work/$1" "$BASE_URL/$1"
}

sha256() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum < "$1"
    else
        shasum -a 256 < "$1"
    fi | awk '{print $1}'
}

if [ -n "$LOCAL_DIR" ]; then
    manifest="$LOCAL_DIR/SHA256SUMS"
else
    download SHA256SUMS
    manifest="$work/SHA256SUMS"
fi

for dir in Game MySQL; do
    name="$dir.tar.gz"
    expected=$(awk -v file="$name" '$2 == file {print $1}' "$manifest")
    [[ "$expected" =~ ^[0-9a-f]{64}$ ]] || fail "SHA256SUMS 中缺少或重复了 $name 的有效校验值"
    archive="${LOCAL_DIR:-$ROOT_DIR}/$name"
    if [ ! -f "$archive" ] || [ "$(sha256 "$archive")" != "$expected" ]; then
        [ -z "$LOCAL_DIR" ] || fail "$name 缺失或 SHA256 校验失败"
        download "$name"
        archive="$work/$name"
        [ "$(sha256 "$archive")" = "$expected" ] || fail "$name SHA256 校验失败"
    fi

    # 仅允许普通文件和目录。先在隔离目录解包，两个包都通过检查后才写入工作区。
    tar -tvzf "$archive" | awk '!/^[d-]/ {bad=1} END {exit bad}' || fail "$name 含链接或特殊文件"
    tar -tzf "$archive" | awk '/^\// || /(^|\/)(\.\.|\.git)(\/|$)/ {bad=1} END {exit bad}' || fail "$name 含不安全路径"
    tar --no-same-owner -xzf "$archive" -C "$stage/$dir"
done

# 借用当前 Git 索引检查解包目录，只选仓库 .gitignore 忽略且未跟踪的文件。
git --work-tree="$stage" ls-files --others --ignored --exclude-from="$ROOT_DIR/.gitignore" -z \
    -- Game MySQL > "$work/files"
(cd "$stage" && find Game MySQL -type d -print0) > "$work/dirs"

# Git 不保存空目录。拒绝通过工作区内的符号链接写到其他位置。
while IFS= read -r -d '' dir; do
    [ ! -L "$dir" ] || fail "目录是符号链接，无法恢复: $dir"
    if [ -e "$dir" ] && [ ! -d "$dir" ]; then
        fail "目录被文件占用: $dir"
    fi
done < "$work/dirs"

while IFS= read -r -d '' dir; do
    mkdir -p "$dir"
done < "$work/dirs"

restored=0
kept=0
while IFS= read -r -d '' file; do
    case "${file##*/}" in .DS_Store|._*) continue ;; esac
    if [ -e "$file" ] || [ -L "$file" ]; then
        kept=$((kept + 1))
        continue
    fi
    mv -n "$stage/$file" "$file"
    restored=$((restored + 1))
done < "$work/files"

echo "已恢复 $restored 个文件，保留 $kept 个本地文件"
./build.sh --check
