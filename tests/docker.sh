#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

bash -n docker/entrypoint.sh
bash -n docker/dof-ctl.sh

# Check .dockerignore keeps build context minimal and excludes user-only files
grep -Fxq '*' .dockerignore
grep -Fxq '!Game.tar.gz' .dockerignore
grep -Fxq '!MySQL.tar.gz' .dockerignore
grep -Fxq '!docker/' .dockerignore

# Resolve the defaults after Compose merges the build override.
if docker compose version >/dev/null 2>&1; then
    [ "$(DOF_IMAGE= docker compose -f docker-compose.yml config --images)" = weiguangchao/dof-install:latest ]
    [ "$(DOF_IMAGE= docker compose -f docker-compose.yml -f docker-compose.build.yml config --images)" = dof-install:local ]
fi

source ./docker/entrypoint.sh

# IP validation
is_valid_ip 127.0.0.1
is_valid_ip 192.0.2.86
is_valid_ip 255.255.255.0
if is_valid_ip 256.0.0.1; then exit 1; fi
if is_valid_ip 1.2.3; then exit 1; fi
if is_valid_ip "1.2.3.4;rm -rf /"; then exit 1; fi

# SQL escaping and server group mapping
[ "$(sql_escape 'a\b')" = 'a\\b' ]
[[ "$(random_string 12)" =~ ^[a-z0-9]{12}$ ]]
[ "$(sql_escape "a'b'c")" = "a''b''c" ]
[ "$(server_group_name 3)" = "siroco" ]
[ "$(server_group_name 1)" = "cain" ]
if server_group_name 7 2>/dev/null; then exit 1; fi

# Env validation
(PUBLIC_IP=10.0.0.5 SERVER_GROUP=3 CHANNEL_NO=11 MYSQL_PORT=3306 MYSQL_ROOT_PASSWORD=secret GM_USER=gm_admin validate_env)
if (PUBLIC_IP=not-an-ip validate_env 2>/dev/null); then exit 1; fi
if (SERVER_GROUP=9 validate_env 2>/dev/null); then exit 1; fi
if (MYSQL_PORT=70000 validate_env 2>/dev/null); then exit 1; fi
if (GM_USER="bad;user" validate_env 2>/dev/null); then exit 1; fi

# Test prepare_user_files and idempotent config rendering in a sandbox
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

NEOPLE_DIR="$scratch/home/neople"
TEMPLATE_DIR="$scratch/templates"
DATA_DIR="$scratch/data"
mkdir -p \
    "$NEOPLE_DIR/game/cfg" \
    "$NEOPLE_DIR/channel/cfg" \
    "$TEMPLATE_DIR/neople/game/cfg" \
    "$TEMPLATE_DIR/neople/channel/cfg" \
    "$DATA_DIR"

cp MySQL/my.cnf "$TEMPLATE_DIR/my.cnf"
cp Game/home/neople/game/cfg/server.template "$TEMPLATE_DIR/neople/game/cfg/server.template"
cp Game/home/neople/game/cfg/db_info_tw.cfg "$TEMPLATE_DIR/neople/game/cfg/db_info_tw.cfg"
cp Game/home/neople/channel/cfg/channel.cfg "$TEMPLATE_DIR/neople/channel/cfg/channel.cfg"
cp Game/run "$TEMPLATE_DIR/run"

# Missing user files fail unless DOF_SKIP_GAME=1
if (DOF_SKIP_GAME=0 prepare_user_files 2>/dev/null); then exit 1; fi
(DOF_SKIP_GAME=1 prepare_user_files)

# Linking from /data succeeds and handles non-executable df_game_r
printf 'pvf' > "$DATA_DIR/Script.pvf"
printf 'key' > "$DATA_DIR/publickey.pem"
printf '#!/bin/sh\n' > "$DATA_DIR/df_game_r"
chmod 600 "$DATA_DIR/df_game_r"
prepare_user_files
[ -s "$NEOPLE_DIR/game/Script.pvf" ]
[ -s "$NEOPLE_DIR/game/publickey.pem" ]
[ -x "$NEOPLE_DIR/game/df_game_r" ]

# Exercise the actual renderer without writing to /etc or /root.
if sed --version >/dev/null 2>&1; then
    is_mountpoint() { [[ "$1" = /etc/my.cnf || "$1" = /root/run ]]; }
    SERVER_GROUP=3
    CHANNEL_NO=11
    MYSQL_PORT=3306
    for PUBLIC_IP in 192.0.2.1 192.0.2.2; do
        render_configs
        grep -Fq "this_ip = $PUBLIC_IP" "$NEOPLE_DIR/channel/cfg/channel.cfg"
        grep -Fq "ip = $PUBLIC_IP" "$NEOPLE_DIR/game/cfg/siroco11.cfg"
        grep -Fq "game_db_type = siroco" "$NEOPLE_DIR/game/cfg/db_info_tw.cfg"
        grep -Fq "tcp_port = 30011" "$NEOPLE_DIR/game/cfg/siroco11.cfg"
    done
fi

echo "Docker 测试通过"
