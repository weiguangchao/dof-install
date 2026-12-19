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

function write_manifest() {
    (cd "$origin" && sha256sum dof.sh Game.tar.gz MySQL.tar.gz > SHA256SUMS)
}

function wget() {
    local dest="$4" url="$5" name="${5##*/}"
    echo "$name" >> "$scratch/requests"
    [ "$url" = "https://github.com/weiguangchao/dof-install/releases/latest/download/$name" ] || return 1
    if [ -f "$scratch/offline" ]; then
        echo partial > "$dest"
        return 1
    fi
    cp "$origin/$name" "$dest"
}

write_manifest
download_files MySQL.tar.gz Game.tar.gz
printf '%s\n' SHA256SUMS MySQL.tar.gz Game.tar.gz | cmp - "$scratch/requests"
for file in SHA256SUMS MySQL.tar.gz Game.tar.gz; do
    cmp "$origin/$file" "$BASE_DIR/$file"
done

# 安装脚本不变、游戏包更新时，应刷新清单且只重下游戏包。
: > "$scratch/requests"
echo new-game > "$origin/Game.tar.gz"
write_manifest
download_files MySQL.tar.gz Game.tar.gz
printf '%s\n' SHA256SUMS Game.tar.gz | cmp - "$scratch/requests"
cmp "$origin/Game.tar.gz" "$BASE_DIR/Game.tar.gz"

# 本地模式不访问 GitHub，仍校验脚本、清单及安装包。
: > "$scratch/requests"
touch "$scratch/offline"
function prepare_dof() { download_files MySQL.tar.gz Game.tar.gz; }
function echo_banner() { :; }
function echo_menu() { :; }
function install_all() { touch "$scratch/installed"; }
(main --local <<< 1)
[ -f "$scratch/installed" ]
rm "$scratch/installed"
echo old > "$BASE_DIR/Game.tar.gz"
if (LOCAL_INSTALL=1; read_menu_command <<< 1); then exit 1; fi
[ ! -s "$scratch/requests" ]

# 联网失败、清单无效或下载期间 Latest 发生切换，均须在卸载前退出。
if read_menu_command <<< 1; then exit 1; fi
cmp "$origin/SHA256SUMS" "$BASE_DIR/SHA256SUMS"
rm "$scratch/offline"
echo invalid > "$origin/SHA256SUMS"
if read_menu_command <<< 1; then exit 1; fi
verify_asset SHA256SUMS "$BASE_DIR/SHA256SUMS"
write_manifest
echo changed-during-download > "$origin/Game.tar.gz"
if read_menu_command <<< 1; then exit 1; fi
[ ! -e "$scratch/installed" ]
[ "$(cat "$BASE_DIR/Game.tar.gz")" = old ]
[ -z "$(find "$BASE_DIR" -name 'Game.tar.gz.*' -o -name 'SHA256SUMS.*')" ]

# 最新版脚本变更后，联网安装仍可取得新包，不覆盖当前脚本。
echo changed-installer > "$origin/dof.sh"
write_manifest
download_files Game.tar.gz
cmp "$origin/Game.tar.gz" "$BASE_DIR/Game.tar.gz"
if (LOCAL_INSTALL=1; download_files Game.tar.gz); then exit 1; fi
echo "下载测试通过"
