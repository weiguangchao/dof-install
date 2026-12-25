#!/bin/bash

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m'

SERVER_GROUPS_FILE=/home/neople/server_groups

function log_error() {
    echo -e "${RED}$1${NC}"
}

function log_success() {
    echo -e "${GREEN}$1${NC}"
}

function log_warning() {
    echo -e "${YELLOW}$1${NC}"
}

# 关闭透明大页，避免服务端预留的虚拟内存被大页实际分配，导致内存占用虚高
function disable_thp() {
    local path
    for path in /sys/kernel/mm/transparent_hugepage/enabled /sys/kernel/mm/transparent_hugepage/defrag; do
        [ -w "$path" ] && echo never >"$path" 2>/dev/null || true
    done
}

# 清理目录下的 pid 和日志后, 在后台启动服务
function start_service() {
    local dir=$1
    shift

    cd "$dir" || exit 1
    # 安装包可能不含空目录，缺少时服务无法写日志或直接退出
    mkdir -p log pid
    chmod -R 755 *
    rm -f "$dir"/pid/*.pid
    rm -rf "$dir"/log/*
    "$@" &
}

# 频道清单由 dof.sh 生成，每行为“大区名 频道进程名”，删掉某行即不启动该频道
function load_server_groups() {
    if [ ! -s "$SERVER_GROUPS_FILE" ]; then
        log_error "$SERVER_GROUPS_FILE 不存在或为空, 请使用 dof.sh 重新安装服务端"
        exit 1
    fi
    SERVER_GROUPS=$(awk 'NF == 2 && $1 !~ /^#/ && !seen[$1]++ {print $1}' "$SERVER_GROUPS_FILE")
    GAME_CHANNELS=$(awk 'NF == 2 && $1 !~ /^#/ {print $2}' "$SERVER_GROUPS_FILE")
    if [ -z "$GAME_CHANNELS" ]; then
        log_error "$SERVER_GROUPS_FILE 中没有频道!!!"
        exit 1
    fi
}

function check_game_files() {
    local file
    for file in Script.pvf df_game_r publickey.pem; do
        if [ ! -f "/home/neople/game/$file" ]; then
            log_error "$file 不存在!!!"
            exit 1
        fi
    done
}

# 频道加载完成的标志是 .init 日志中的 GeoIP 记录，仍存活且未出现该记录的即为加载中
function count_loading_channels() {
    local channel count=0
    for channel in $1; do
        if pgrep -f "^\\./df_game_r $channel start" >/dev/null &&
            ! grep -aqs 'GeoIP Allow Country Code' /home/neople/game/log/$channel/Log*.init; then
            count=$((count + 1))
        fi
    done
    echo "$count"
}

# 加载频道以 CPU 为主，同时加载过多会互相拖慢并推高内存，故不超过 CPU 核数
function wait_channel_slot() {
    local started=$1 limit waited=0
    limit=$(nproc)
    while [ "$waited" -lt 300 ] && [ "$(count_loading_channels "$started")" -ge "$limit" ]; do
        sleep 2
        waited=$((waited + 2))
    done
}

function start_game_channels() {
    local started_channels="" channel
    cd /home/neople/game || exit 1
    mkdir -p log pid
    chmod -R 755 *
    rm -rf /home/neople/game/log/*
    rm -rf /home/neople/game/pid/*
    for channel in $GAME_CHANNELS; do
        wait_channel_slot "$started_channels"
        ./df_game_r "$channel" start &
        # LD_PRELOAD=/lib/libhook.so ./df_game_r "$channel" start &
        log_success "================================Game 		Srv Start ($channel)"
        started_channels="$started_channels $channel"
        sleep 5
    done
}

function ensure_auction_tables() {
    local cfg="$1"
    local db_host db_port db_user db_name ym_cur ym_next ym sql

    if [ ! -f "$cfg" ] || ! command -v mysql >/dev/null 2>&1; then
        return 0
    fi

    db_host=$(awk -F= '/^[[:space:]]*auction_db_ip[[:space:]]*=/{gsub(/[[:space:]\r]/,"",$2); print $2; exit}' "$cfg")
    db_port=$(awk -F= '/^[[:space:]]*auction_db_port[[:space:]]*=/{gsub(/[[:space:]\r]/,"",$2); print $2; exit}' "$cfg")
    db_user=$(awk -F= '/^[[:space:]]*auction_db_acc[[:space:]]*=/{gsub(/[[:space:]\r]/,"",$2); print $2; exit}' "$cfg")
    db_name=$(awk -F= '/^[[:space:]]*auction_db_name[[:space:]]*=/{gsub(/[[:space:]\r]/,"",$2); print $2; exit}' "$cfg")

    db_host="${db_host:-127.0.0.1}"
    db_port="${db_port:-3306}"
    db_user="${db_user:-game}"
    if [ -z "$db_name" ]; then
        return 0
    fi

    ym_cur=$(date +%Y%m)
    ym_next=$(date -d "$(date +%Y-%m-01) +1 month" +%Y%m 2>/dev/null || true)

    sql=""
    for ym in $ym_cur $ym_next; do
        sql="${sql}CREATE TABLE IF NOT EXISTS \`auction_history_${ym}\` LIKE \`auction_history\`;"
        sql="${sql}CREATE TABLE IF NOT EXISTS \`auction_history_buyer_${ym}\` LIKE \`auction_history_buyer\`;"
    done

    if ! MYSQL_PWD='uu5!^%jg' mysql -h "$db_host" -P "$db_port" -u "$db_user" --connect-timeout=5 "$db_name" -e "$sql" >/dev/null 2>&1; then
        log_warning "自动补齐 ${db_name} 拍卖行月表(${ym_cur}/${ym_next})失败，请检查 MySQL 连接"
    fi
}

# df_coserver_r 按频道表通知踢人，大区可能部署在其他服务器，启动前按主库中的登记刷新
function start_coserver() {
    local table=/home/neople/coserver/table/server_config.tbl
    local db_host rows

    db_host=$(awk -F= '/^[[:space:]]*db_ip[[:space:]]*=/{gsub(/[[:space:]\r]/,"",$2); print $2; exit}' /home/neople/bridge/cfg/bridge.cfg)
    if rows=$(MYSQL_PWD='uu5!^%jg' mysql -h "${db_host:-127.0.0.1}" -u game --connect-timeout=5 -N -e "
        select 1, server_group, lpad(channel_no, 2, '0'), ip, concat(server_group, '10', lpad(channel_no, 2, '0'))
        from d_channel.dof_game_channel order by server_group, channel_no" 2>/dev/null); then
        {
            LC_ALL=C grep -a '^#' "$table"
            [ -z "$rows" ] || echo "$rows"
        } >"$table.tmp"
        cat "$table.tmp" >"$table"
        rm -f "$table.tmp"
    else
        log_warning "未能从主库读取频道登记，其他服务器上的大区可能无法检查重复登录"
    fi

    # 没有任何频道时 df_coserver_r 会直接退出
    if ! LC_ALL=C grep -aq '^[0-9]' "$table"; then
        log_warning "还没有登记任何频道，未启动 df_coserver_r。安装大区后请重启入口，否则不检查跨大区重复登录"
        return 1
    fi

    start_service /home/neople/coserver ./df_coserver_r coserver start
    # LD_PRELOAD=/lib/libhook.so start_service /home/neople/coserver ./df_coserver_r coserver start
}
