#!/bin/bash

set -euo pipefail

MYSQL_DATA_DIR="/var/lib/mysql"
MYSQL_SOCKET="$MYSQL_DATA_DIR/mysql.sock"
MYSQL_LOG="/var/log/mysqld.log"
MYSQL_IP="127.0.0.1"
GAME_PASSWORD="uu5!^%jg"
DEC_GAME_PASSWORD="20e35501e56fcedbe8b10c1f8bc3595be8b10c1f8bc3595b"

NEOPLE_DIR="/home/neople"
TEMPLATE_DIR="/opt/dof/templates"
INIT_SQL_DIR="/opt/dof/init_sql"
DATA_DIR="/data"
GM_USER_STORE="$MYSQL_DATA_DIR/.gm_user"
GM_USER_LINK="/root/gm_user"
INIT_MARKER="$MYSQL_DATA_DIR/.dof_initialized"

SERVER_GROUP_NAME_1="cain"
SERVER_GROUP_NAME_2="diregie"
SERVER_GROUP_NAME_3="siroco"
SERVER_GROUP_NAME_4="prey"
SERVER_GROUP_NAME_5="casillas"
SERVER_GROUP_NAME_6="hilder"

MYSQLD_PID=""
SHUTTING_DOWN=0

log_info() { echo "[dof] $*"; }
log_warn() { echo "[dof] WARNING: $*" >&2; }
log_error() { echo "[dof] ERROR: $*" >&2; }

random_string() {
    local length="${1:-8}"
    od -An -N "$length" -tx1 /dev/urandom | tr -d ' \n' | cut -c "1-$length"
}

is_valid_ip() {
    local ip="$1"
    if ! [[ "$ip" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
        return 1
    fi
    local IFS='.'
    local octets
    read -ra octets <<<"$ip"
    local octet
    for octet in "${octets[@]}"; do
        if [ "$octet" -gt 255 ]; then
            return 1
        fi
    done
    return 0
}

sql_escape() {
    local value="${1//\\/\\\\}"
    printf "%s" "$value" | sed "s/'/''/g"
}

server_group_name() {
    local group="$1"
    case "$group" in
        1) echo "$SERVER_GROUP_NAME_1" ;;
        2) echo "$SERVER_GROUP_NAME_2" ;;
        3) echo "$SERVER_GROUP_NAME_3" ;;
        4) echo "$SERVER_GROUP_NAME_4" ;;
        5) echo "$SERVER_GROUP_NAME_5" ;;
        6) echo "$SERVER_GROUP_NAME_6" ;;
        *) return 1 ;;
    esac
}

validate_env() {
    PUBLIC_IP="${PUBLIC_IP:-127.0.0.1}"
    SERVER_GROUP="${SERVER_GROUP:-3}"
    CHANNEL_NO="${CHANNEL_NO:-11}"
    MYSQL_PORT="${MYSQL_PORT:-3306}"
    MYSQL_ROOT_PASSWORD="${MYSQL_ROOT_PASSWORD:-123456}"

    if [ "$PUBLIC_IP" = "127.0.0.1" ]; then
        log_warn "PUBLIC_IP is 127.0.0.1 (localhost only); set PUBLIC_IP to your LAN or public IPv4 for remote access."
    fi
    if ! is_valid_ip "$PUBLIC_IP"; then
        log_error "Invalid PUBLIC_IP: $PUBLIC_IP"
        exit 1
    fi
    if ! [[ "$SERVER_GROUP" =~ ^[1-6]$ ]]; then
        log_error "Invalid SERVER_GROUP: $SERVER_GROUP (expected 1-6)"
        exit 1
    fi
    if ! [[ "$CHANNEL_NO" =~ ^[1-9][0-9]?$ ]]; then
        log_error "Invalid CHANNEL_NO: $CHANNEL_NO (expected 1-99)"
        exit 1
    fi
    if ! [[ "$MYSQL_PORT" =~ ^[0-9]+$ ]] || [ "$MYSQL_PORT" -lt 1 ] || [ "$MYSQL_PORT" -gt 65535 ]; then
        log_error "Invalid MYSQL_PORT: $MYSQL_PORT (expected 1-65535)"
        exit 1
    fi
    if [ -z "$MYSQL_ROOT_PASSWORD" ]; then
        log_error "MYSQL_ROOT_PASSWORD cannot be empty"
        exit 1
    fi
    if [ -n "${GM_USER:-}" ] && ! [[ "$GM_USER" =~ ^[a-zA-Z0-9_]{1,32}$ ]]; then
        log_error "Invalid GM_USER: must match ^[a-zA-Z0-9_]{1,32}$"
        exit 1
    fi
}

prepare_user_files() {
    local game_dir="$NEOPLE_DIR/game"
    local file

    for file in Script.pvf publickey.pem; do
        if [ ! -s "$game_dir/$file" ] && [ -s "$DATA_DIR/$file" ]; then
            ln -sfn "$DATA_DIR/$file" "$game_dir/$file"
        fi
    done

    if [ ! -s "$game_dir/df_game_r" ] && [ -s "$DATA_DIR/df_game_r" ]; then
        if [ -x "$DATA_DIR/df_game_r" ]; then
            ln -sfn "$DATA_DIR/df_game_r" "$game_dir/df_game_r"
        elif chmod +x "$DATA_DIR/df_game_r" 2>/dev/null; then
            ln -sfn "$DATA_DIR/df_game_r" "$game_dir/df_game_r"
        else
            install -m 755 "$DATA_DIR/df_game_r" "$game_dir/df_game_r"
        fi
    elif [ -s "$game_dir/df_game_r" ] && [ ! -x "$game_dir/df_game_r" ]; then
        if ! chmod +x "$game_dir/df_game_r" 2>/dev/null; then
            log_error "$game_dir/df_game_r is not executable and cannot be chmod'd (mounted read-only?)"
            exit 1
        fi
    fi

    if [ -d "$DATA_DIR/dp2" ] && [ ! -e /dp2 ]; then
        ln -sfn "$DATA_DIR/dp2" /dp2
    fi

    if [ "${DOF_SKIP_GAME:-0}" = "1" ]; then
        return 0
    fi

    local missing=()
    for file in Script.pvf df_game_r publickey.pem; do
        if [ ! -s "$game_dir/$file" ]; then
            missing+=("$file")
        fi
    done

    if [ "${#missing[@]}" -gt 0 ]; then
        log_error "Missing required game files: ${missing[*]}"
        log_error "Place them in the mounted $DATA_DIR directory (e.g. ./data/{Script.pvf,df_game_r,publickey.pem})"
        log_error "or mount them directly into $game_dir/."
        exit 1
    fi
}

is_mountpoint() {
    command -v mountpoint >/dev/null 2>&1 && mountpoint -q "$1"
}

render_configs() {
    local group_name channel_name
    group_name="$(server_group_name "$SERVER_GROUP")"
    channel_name="${group_name}${CHANNEL_NO}"

    log_info "Configuring server (PUBLIC_IP=$PUBLIC_IP, group=$group_name($SERVER_GROUP), channel=$channel_name, mysql_port=$MYSQL_PORT)..."

    # Render MySQL config (normalize paths so both current and legacy MySQL.tar.gz templates work)
    if ! is_mountpoint /etc/my.cnf; then
        sed -e "s/MYSQL_PORT/$MYSQL_PORT/g" \
            -e "s|^datadir[[:space:]]*=.*|datadir = $MYSQL_DATA_DIR|" \
            -e "s|^socket[[:space:]]*=.*|socket = $MYSQL_SOCKET|" \
            -e "s|^log-error[[:space:]]*=.*|log-error = $MYSQL_LOG|" \
            "$TEMPLATE_DIR/my.cnf" >/etc/my.cnf
        chmod 644 /etc/my.cnf
        chown mysql:mysql /etc/my.cnf
    fi

    # Restore clean config templates before substituting values
    local rel src dst
    while IFS= read -r -d '' src; do
        rel="${src#"$TEMPLATE_DIR/neople/"}"
        dst="$NEOPLE_DIR/$rel"
        if ! is_mountpoint "$dst"; then
            mkdir -p "$(dirname "$dst")"
            cp "$src" "$dst"
        fi
    done < <(find "$TEMPLATE_DIR/neople" -type f -print0)

    local channel_cfg="$NEOPLE_DIR/game/cfg/${channel_name}.cfg"
    if ! is_mountpoint "$channel_cfg"; then
        cp "$NEOPLE_DIR/game/cfg/server.template" "$channel_cfg"
    fi

    while IFS= read -r -d '' dst; do
        if is_mountpoint "$dst"; then
            continue
        fi
        sed -i \
            -e "s/PUBLIC_IP/$PUBLIC_IP/g" \
            -e "s/SERVER_GROUP_NAME/$group_name/g" \
            -e "s/SERVER_GROUP/$SERVER_GROUP/g" \
            -e "s/CHANNEL_NO/$CHANNEL_NO/g" \
            -e "s/MYSQL_IP/$MYSQL_IP/g" \
            -e "s/MYSQL_PORT/$MYSQL_PORT/g" \
            "$dst"
    done < <(find "$NEOPLE_DIR" -type f \( -name "*.cfg" -o -name "*.tbl" \) -print0)

    # Render /root/run unless overridden by user mount or /data/run
    if [ -s "$DATA_DIR/run" ]; then
        install -m 755 "$DATA_DIR/run" /root/run
    elif ! is_mountpoint /root/run; then
        sed "s/siroco11/$channel_name/g" "$TEMPLATE_DIR/run" >/root/run
        chmod +x /root/run
    fi
}

wait_for_mysql() {
    local i
    for i in $(seq 1 60); do
        if ! kill -0 "$MYSQLD_PID" 2>/dev/null; then
            log_error "mysqld exited unexpectedly during startup:"
            [ -f "$MYSQL_LOG" ] && tail -n 50 "$MYSQL_LOG" >&2
            exit 1
        fi
        if mysqladmin --socket="$MYSQL_SOCKET" ping --silent >/dev/null 2>&1; then
            return 0
        fi
        sleep 1
    done
    log_error "Timed out waiting for MySQL to accept connections."
    [ -f "$MYSQL_LOG" ] && tail -n 50 "$MYSQL_LOG" >&2
    exit 1
}

init_game_databases() {
    local gm_name gm_password
    if [ -f "$GM_USER_STORE" ]; then
        gm_name="$(cut -d ':' -f 1 "$GM_USER_STORE")"
        gm_password="$(cut -d ':' -f 2- "$GM_USER_STORE")"
    else
        gm_name="${GM_USER:-$(random_string 8)}"
        gm_password="${GM_PASSWORD:-$(random_string 24)}"
        umask 077
        printf '%s:%s\n' "$gm_name" "$gm_password" >"$GM_USER_STORE"
        umask 022
    fi
    ln -sfn "$GM_USER_STORE" "$GM_USER_LINK"

    local game_pwd_esc gm_pwd_esc
    game_pwd_esc="$(sql_escape "$GAME_PASSWORD")"
    gm_pwd_esc="$(sql_escape "$gm_password")"

    log_info "Creating database users and importing game schemas..."
    MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql --socket="$MYSQL_SOCKET" -uroot <<EOF
grant all privileges on *.* to 'game'@'localhost' identified by '${game_pwd_esc}';
grant all privileges on *.* to 'game'@'127.0.0.1' identified by '${game_pwd_esc}';
grant all privileges on *.* to '${gm_name}'@'%' identified by '${gm_pwd_esc}';
flush privileges;
EOF

    MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql --socket="$MYSQL_SOCKET" -uroot <<EOF
source $INIT_SQL_DIR/d_channel.sql
source $INIT_SQL_DIR/d_guild.sql
source $INIT_SQL_DIR/d_taiwan.sql
source $INIT_SQL_DIR/d_taiwan_secu.sql
source $INIT_SQL_DIR/d_technical_report.sql
source $INIT_SQL_DIR/taiwan_billing.sql
source $INIT_SQL_DIR/taiwan_cain.sql
source $INIT_SQL_DIR/taiwan_cain_2nd.sql
source $INIT_SQL_DIR/taiwan_cain_auction_cera.sql
source $INIT_SQL_DIR/taiwan_cain_auction_gold.sql
source $INIT_SQL_DIR/taiwan_cain_log.sql
source $INIT_SQL_DIR/taiwan_cain_web.sql
source $INIT_SQL_DIR/taiwan_game_event.sql
source $INIT_SQL_DIR/taiwan_login.sql
source $INIT_SQL_DIR/taiwan_login_play.sql
source $INIT_SQL_DIR/taiwan_main_web.sql
source $INIT_SQL_DIR/taiwan_mng_manager.sql
source $INIT_SQL_DIR/taiwan_prod.sql
source $INIT_SQL_DIR/taiwan_pvp.sql
source $INIT_SQL_DIR/taiwan_se_event.sql
source $INIT_SQL_DIR/clean.sql

update d_taiwan.db_connect set db_ip="$MYSQL_IP", db_port="$MYSQL_PORT", db_passwd="$DEC_GAME_PASSWORD";

use d_taiwan;
drop trigger if exists update_limit_create_character;

delimiter \$
create trigger update_limit_create_character
before update on limit_create_character
for each row
begin
    if new.count = 2 then
        set new.count = 0;
    end if;
end
\$
delimiter ;

use taiwan_cain;
create table if not exists cube_premium (
    charac_no int,
    selected int,
    cube_type int
);
EOF

    touch "$INIT_MARKER"
    log_info "Game databases initialized."
}

start_mysql() {
    install -d -m 751 -o mysql -g mysql "$MYSQL_DATA_DIR"
    chown -R mysql:mysql "$MYSQL_DATA_DIR"
    touch "$MYSQL_LOG"
    chown mysql:mysql "$MYSQL_LOG"
    chmod 640 "$MYSQL_LOG"

    if [ ! -d "$MYSQL_DATA_DIR/mysql" ]; then
        log_info "Initializing MySQL 5.7 data directory..."
        mysqld --defaults-file=/etc/my.cnf \
            --initialize-insecure \
            --user=mysql \
            --explicit_defaults_for_timestamp
    fi

    log_info "Starting MySQL 5.7..."
    (
        ulimit -n "${DOF_MYSQL_NOFILE:-65535}" 2>/dev/null || true
        exec mysqld --defaults-file=/etc/my.cnf --user=mysql
    ) &
    MYSQLD_PID=$!

    wait_for_mysql
    log_info "MySQL 5.7 is ready."

    # An interrupted first start may have created the system tables only.
    if [ ! -f "$INIT_MARKER" ] && mysql --socket="$MYSQL_SOCKET" -uroot --skip-password -e 'select 1' >/dev/null 2>&1; then
        local root_pwd_esc
        root_pwd_esc="$(sql_escape "$MYSQL_ROOT_PASSWORD")"
        mysql --socket="$MYSQL_SOCKET" -uroot --skip-password <<EOF
alter user 'root'@'localhost' identified by '${root_pwd_esc}';
flush privileges;
EOF
    fi

    if [ ! -f "$INIT_MARKER" ]; then
        init_game_databases
    else
        [ -f "$GM_USER_STORE" ] && ln -sfn "$GM_USER_STORE" "$GM_USER_LINK"
        if [ "$MYSQL_PORT" != "3306" ]; then
            MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql --socket="$MYSQL_SOCKET" -uroot \
                -e "update d_taiwan.db_connect set db_ip='${MYSQL_IP}', db_port='${MYSQL_PORT}';" \
                || log_warn "Could not update d_taiwan.db_connect port (root password may have been changed manually)."
        fi
    fi
}

shutdown() {
    if [ "$SHUTTING_DOWN" -eq 1 ]; then
        return
    fi
    SHUTTING_DOWN=1
    log_info "Shutting down DOF services..."
    if [ -x /root/stop ]; then
        /root/stop >/dev/null 2>&1 || true
    fi
    if [ -n "$MYSQLD_PID" ] && kill -0 "$MYSQLD_PID" 2>/dev/null; then
        log_info "Stopping MySQL 5.7..."
        kill -TERM "$MYSQLD_PID" 2>/dev/null || true
        wait "$MYSQLD_PID" 2>/dev/null || true
    fi
    log_info "Shutdown complete."
    exit 0
}

start_server() {
    ulimit -n "${DOF_MYSQL_NOFILE:-65535}" 2>/dev/null || true

    local shm_kb
    shm_kb="$(df -Pk /dev/shm 2>/dev/null | awk 'NR==2 {print $2}')"
    if [ -n "$shm_kb" ] && [ "$shm_kb" -lt 262144 ]; then
        log_warn "/dev/shm is ${shm_kb}KB (< 256MB); TP and df_game_r use ~200MB of shared memory. Start container with --shm-size=512m (or shm_size: 512m in Compose)."
    fi

    validate_env
    prepare_user_files
    render_configs

    trap shutdown SIGTERM SIGINT
    start_mysql

    if [ "${DOF_SKIP_GAME:-0}" = "1" ]; then
        log_info "DOF_SKIP_GAME=1 set; MySQL is running without game services."
    else
        log_info "Starting DOF game server via /root/run..."
        # DOF daemons (df_channel_r/df_bridge_r/df_relay_r) pre-allocate ~20KB per soft RLIMIT_NOFILE fd.
        (
            ulimit -Sn "${DOF_GAME_NOFILE:-1024}" 2>/dev/null || true
            cd /root
            ./run
        )
        log_info "DOF server startup command completed."
    fi

    wait "$MYSQLD_PID"
    local exit_code=$?
    if [ "$SHUTTING_DOWN" -eq 0 ]; then
        log_error "MySQL exited unexpectedly (code $exit_code)."
        [ -x /root/stop ] && /root/stop >/dev/null 2>&1 || true
        exit "$exit_code"
    fi
}

main() {
    if [ "${1:-start}" = "start" ]; then
        start_server
    else
        exec "$@"
    fi
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    main "$@"
fi
