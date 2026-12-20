#!/bin/bash

set -euo pipefail

MYSQL_SOCKET="/var/lib/mysql/mysql.sock"
MYSQL_ROOT_PASSWORD="${MYSQL_ROOT_PASSWORD:-123456}"
NEOPLE_DIR="/home/neople"
GM_USER_FILE="/root/gm_user"
DEFAULT_BACKUP_FILE="/data/dof_backup.sql"

usage() {
    cat <<'EOF'
Usage: dof-ctl <command> [args]

Commands:
  gm                Show GM database username and password
  status            Show MySQL and DOF server process status
  backup [file]     Dump game databases (default: /data/dof_backup.sql)
  restore [file]    Restore game databases (default: /data/dof_backup.sql)
  clean-logs        Remove log/core/init files under /home/neople
  restart-game      Stop and start DOF game services (/root/stop && /root/run)
EOF
}

cmd_gm() {
    if [ ! -f "$GM_USER_FILE" ]; then
        echo "GM credentials not found ($GM_USER_FILE)." >&2
        exit 1
    fi
    local gm_name gm_password
    gm_name="$(cut -d ':' -f 1 "$GM_USER_FILE")"
    gm_password="$(cut -d ':' -f 2- "$GM_USER_FILE")"
    echo "GM 用户名: $gm_name 密码: $gm_password"
}

cmd_status() {
    if mysqladmin --socket="$MYSQL_SOCKET" ping --silent >/dev/null 2>&1; then
        echo "mysql: running"
    else
        echo "mysql: stopped"
    fi
    local proc
    for proc in df_channel_r df_relay_r df_stun_r df_manager_r df_bridge_r \
                df_coserver_r df_dbmw_r df_monitor_r df_statics_r \
                gunnersvr zergsvr secagent df_game_r; do
        if pgrep -x "$proc" >/dev/null 2>&1; then
            echo "$proc: running"
        else
            echo "$proc: stopped"
        fi
    done
}

cmd_backup() (
    local out="${1:-$DEFAULT_BACKUP_FILE}"
    local databases
    databases="$(MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql --socket="$MYSQL_SOCKET" -uroot -N -e "
        select group_concat(schema_name separator ' ')
        from information_schema.schemata
        where schema_name not in (
            'information_schema',
            'mysql',
            'performance_schema',
            'sys',
            'test'
        );
    ")"
    if [ -z "$databases" ] || [ "$databases" = NULL ]; then
        echo "No game databases found to back up." >&2
        exit 1
    fi
    mkdir -p "$(dirname "$out")"
    local tmp
    tmp="$(mktemp "$out.tmp.XXXXXX")"
    trap 'rm -f "$tmp"' EXIT
    # shellcheck disable=SC2086
    MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysqldump --socket="$MYSQL_SOCKET" -uroot \
        --routines --databases $databases >"$tmp"
    mv -f "$tmp" "$out"
    echo "Database backup written to $out"
)

cmd_restore() {
    local src="${1:-$DEFAULT_BACKUP_FILE}"
    if [ ! -f "$src" ]; then
        echo "Backup file not found: $src" >&2
        exit 1
    fi
    MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql --socket="$MYSQL_SOCKET" -uroot <"$src"
    echo "Database restored from $src"
}

cmd_clean_logs() {
    find "$NEOPLE_DIR" -type f \( \
        -name '*.log' \
        -o -name '*.core' \
        -o -name '*.error' \
        -o -name '*.debug' \
        -o -name '*.cri' \
        -o -name '*.init' \
        -o -name '*.money' \
        -o -name '*.history' \
        -o -name '*.snap' \
        \) -print -delete
    echo "Log files cleaned."
}

cmd_restart_game() {
    /root/stop || true
    (ulimit -Sn "${DOF_GAME_NOFILE:-1024}" 2>/dev/null || true; cd /root && ./run)
}

case "${1:-}" in
    gm) cmd_gm ;;
    status) cmd_status ;;
    backup) cmd_backup "${2:-}" ;;
    restore) cmd_restore "${2:-}" ;;
    clean-logs) cmd_clean_logs ;;
    restart-game) cmd_restart_game ;;
    -h|--help|"") usage ;;
    *)
        echo "Unknown command: $1" >&2
        usage >&2
        exit 1
        ;;
esac
