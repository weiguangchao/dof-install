#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source ./dof.sh

scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
BASE_DIR="$scratch/cache"
origin="$scratch/origin"
mkdir "$BASE_DIR" "$origin"
cp dof.sh "$origin/"
echo game > "$origin/Game.tar.gz"
echo mysql > "$origin/MySQL.tar.gz"
(cd "$origin" && sha256sum dof.sh Game.tar.gz MySQL.tar.gz > SHA256SUMS)

GITHUB_PROXY=https://proxy.invalid/
function wget() {
    local dest="$4" url="$5"
    echo "$url" >> "$scratch/requests"
    [[ "$url" == */releases/download/"$RELEASE_TAG"/* ]] || return 1
    if [[ "$url" == "$GITHUB_PROXY"* ]]; then
        echo corrupt > "$dest"
    elif [ -f "$scratch/offline" ]; then
        echo partial > "$dest"
        return 1
    else
        cp "$origin/${url##*/}" "$dest"
    fi
}

download_files MySQL.tar.gz Game.tar.gz
[ "$(wc -l < "$scratch/requests")" -eq 6 ]
for file in SHA256SUMS MySQL.tar.gz Game.tar.gz; do
    cmp "$origin/$file" "$BASE_DIR/$file"
done

# 有效的本地安装包无需联网。
touch "$scratch/offline"
download_files MySQL.tar.gz Game.tar.gz
[ "$(wc -l < "$scratch/requests")" -eq 6 ]

# 重装时若坏包无法修复，必须在卸载之前退出。
echo old > "$BASE_DIR/Game.tar.gz"
function install_all() { touch "$scratch/installed"; }
if read_menu_command <<< 1; then
    echo "校验失败后仍继续安装" >&2
    exit 1
fi
[ ! -e "$scratch/installed" ]
[ "$(cat "$BASE_DIR/Game.tar.gz")" = old ]
[ -z "$(find "$BASE_DIR" -name 'Game.tar.gz.*')" ]

rm "$scratch/offline"
awk '$2 == "dof.sh" {$1 = sprintf("%064d", 0)} {print}' "$origin/SHA256SUMS" > "$BASE_DIR/SHA256SUMS"
download_files Game.tar.gz
cmp "$origin/SHA256SUMS" "$BASE_DIR/SHA256SUMS"
cmp "$origin/Game.tar.gz" "$BASE_DIR/Game.tar.gz"
echo "下载测试通过"
