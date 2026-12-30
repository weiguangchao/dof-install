#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source ./dof.sh

# MySQL 的初始化目录和客户端、服务端路径必须匹配 CentOS 默认策略。
test "$MYSQL_DIR" = /var/lib/mysql
grep -Fxq "datadir = $MYSQL_DIR" MySQL/my.cnf
grep -Fxq 'log-error = /var/log/mysqld.log' MySQL/my.cnf
test "$(grep -Fxc "socket = $MYSQL_DIR/mysql.sock" MySQL/my.cnf)" = 2

# 旧版安装包与当前模板应生成完全相同的配置。
sed -e 's|/var/lib/mysql/mysql.sock|/opt/mysql/mysql.sock|g' \
    -e 's|/var/lib/mysql|/opt/mysql/data|g' \
    -e 's|/var/log/mysqld.log|/opt/mysql/mysqld.log|g' MySQL/my.cnf |
    render_mysql_config | diff -u <(sed "s/MYSQL_PORT/$DEFAULT_MYSQL_PORT/g" MySQL/my.cnf) -

# Yum 源使用腾讯云 vault 归档，并保留变量由 yum 展开。
repo_config=$(render_yum_repo)
for dir in os updates extras; do
    grep -Fxq "baseurl=https://mirrors.cloud.tencent.com/centos-vault/7.9.2009/$dir/\$basearch/" <<<"$repo_config"
done
grep -Fxq '[base]' <<<"$repo_config"
test "$(grep -Fxc 'gpgcheck=1' <<<"$repo_config")" = 3

# 允许保留带旧 Hook 的注释示例；仅允许对 df_game_r 预加载内置补丁库 libdof_game_patch.so。
for script in Game/run Game/run-entry Game/run-region Game/run1 Game/restart; do
    bash -n "$script"
    uncommented=$(sed '/^[[:space:]]*#/d' "$script")
    if grep -E 'LD_PRELOAD=.*hook\.so' <<<"$uncommented"; then
        echo "不应预加载旧 Hook 动态库: $script" >&2
        exit 1
    fi
    if [ "$script" = Game/run-entry ]; then
        if grep 'LD_PRELOAD' <<<"$uncommented"; then
            echo "入口脚本不应预加载动态库: $script" >&2
            exit 1
        fi
    else
        grep -Fq 'GAME_PATCH_LIB=/home/neople/game/libdof_game_patch.so' <<<"$uncommented"
        grep -Fq 'LD_PRELOAD="$GAME_PATCH_LIB" ./df_game_r $channel start &' <<<"$uncommented"
        if grep 'LD_PRELOAD' <<<"$uncommented" | grep -Fv 'LD_PRELOAD="$GAME_PATCH_LIB" ./df_game_r $channel start &'; then
            echo "存在未预期的 LD_PRELOAD: $script" >&2
            exit 1
        fi
    fi
done

# TP 配置优化应兼容 macOS/GNU sed，并把共享内存通道、事务池与管道缓冲收敛到目标值。
tmp_neople=$(mktemp -d)
trap 'rm -rf "$tmp_neople"' EXIT
mkdir -p "$tmp_neople/secsvr/zergsvr/cfg" "$tmp_neople/secsvr/gunnersvr/cfg"
cat >"$tmp_neople/secsvr/zergsvr/cfg/secagent_config.xml" <<'EOF'
<config>
	<table_node_num_>1000000</table_node_num_>
	<gamesvr_channel_num_>12</gamesvr_channel_num_>
</config>
EOF
for dir in zergsvr gunnersvr; do
    cat >"$tmp_neople/secsvr/$dir/cfg/framework.xml" <<'EOF'
<framework_config>
    <trans_num_>1048576 </trans_num_>
    <task_thread_num_>100 </task_thread_num_>
</framework_config>
EOF
    cat >"$tmp_neople/secsvr/$dir/cfg/zergsvrd.xml" <<'EOF'
<zerg_config>
    <recv_pipe_len>52428800</recv_pipe_len>
    <send_pipe_len>52428800</send_pipe_len>
    <error_pipe_len>52428800</error_pipe_len>
</zerg_config>
EOF
    touch "$tmp_neople/secsvr/$dir/OLD.MMAP"
done
tune_secsvr_configs "$tmp_neople"
grep -Fq '<table_node_num_>10000</table_node_num_>' "$tmp_neople/secsvr/zergsvr/cfg/secagent_config.xml"
grep -Fq '<gamesvr_channel_num_>2</gamesvr_channel_num_>' "$tmp_neople/secsvr/zergsvr/cfg/secagent_config.xml"
for dir in zergsvr gunnersvr; do
    grep -Fq '<trans_num_>16384 </trans_num_>' "$tmp_neople/secsvr/$dir/cfg/framework.xml"
    grep -Fq '<task_thread_num_>16 </task_thread_num_>' "$tmp_neople/secsvr/$dir/cfg/framework.xml"
    grep -Fq '<recv_pipe_len>4194304</recv_pipe_len>' "$tmp_neople/secsvr/$dir/cfg/zergsvrd.xml"
    grep -Fq '<send_pipe_len>4194304</send_pipe_len>' "$tmp_neople/secsvr/$dir/cfg/zergsvrd.xml"
    grep -Fq '<error_pipe_len>4194304</error_pipe_len>' "$tmp_neople/secsvr/$dir/cfg/zergsvrd.xml"
    test ! -e "$tmp_neople/secsvr/$dir/OLD.MMAP"
    touch "$tmp_neople/secsvr/$dir/KEEP.MMAP"
done
# 配置未变化时应保留兼容的映射文件。
tune_secsvr_configs "$tmp_neople"
for dir in zergsvr gunnersvr; do
    test -f "$tmp_neople/secsvr/$dir/KEEP.MMAP"
done

# 部署的大区超过 2 个时，每个频道进程都要有共享内存通道。
tune_secsvr_configs "$tmp_neople" 4
grep -Fq '<gamesvr_channel_num_>4</gamesvr_channel_num_>' "$tmp_neople/secsvr/zergsvr/cfg/secagent_config.xml"

# 大区编号支持空格和逗号分隔，去重并升序，非法输入应拒绝。
test "$(parse_server_groups '')" = 3
test "$(parse_server_groups '6,1 3 3')" = '1 3 6'
for input in 0 7 abc '1 9' '*'; do
    if parse_server_groups "$input" >/dev/null 2>&1; then
        echo "应拒绝无效大区编号: $input" >&2
        exit 1
    fi
done

# 频道支持范围，去重并升序；决斗场频道只有希洛克有。
test "$(parse_channels 1 '')" = 11
test "$(parse_channels 3 '52,11-13 6 12')" = '6 11 12 13 52'
test "$(parse_channels 1 '1-12')" = '1 6 7 11 12'
test "$(parse_channels 3 '08-11 55-99')" = '11 55 56'
for input in 0 8 40 52 100 11-x 15-11 '11 abc' '*' 40-51; do
    if parse_channels 1 "$input" >/dev/null 2>&1; then
        echo "应拒绝无效频道: $input" >&2
        exit 1
    fi
done
# 可选频道应与频道表一致。
defined=$(grep 'INTO `ch_server_data`' Game/init_sql/d_channel.sql | grep -oE '\([0-9]+,[0-9]+,1,[0-9]+,' | awk -F, '{print $2, $4}')
for group in 1 2 3; do
    test "$(parse_channels "$group" 1-99 | tr ' ' '\n')" = "$(awk -v group="$group" '$1 == group {print $2}' <<<"$defined" | sort -n)"
done

# 全部大区各开多个频道时，配置应完整渲染，监听端口与 process_sequence 不能重复。
NEOPLE_DIR="$tmp_neople/neople"
SERVER_GROUPS_FILE="$NEOPLE_DIR/server_groups"
cp -R Game/home/neople "$NEOPLE_DIR"
channels="3:siroco:01 3:siroco:06 3:siroco:11 3:siroco:52 3:siroco:56"
for group in 1 2 4 5 6; do
    channels+=" $group:$(get_server_group_name "$group"):06 $group:$(get_server_group_name "$group"):39"
done
init_server_groups 1.2.3.4 "$channels" 127.0.0.1 3306 >/dev/null
test "$(wc -l <"$SERVER_GROUPS_FILE" | tr -d ' ')" = 15
test "$(get_installed_server_groups | tr '\n' ' ')" = '1 2 3 4 5 6 '
if grep -rEl 'SERVER_GROUP|CHANNEL_NO|PUBLIC_IP|BRIDGE_IP|MYSQL_(IP|PORT)' "$NEOPLE_DIR" --include='*.cfg' --include='*.tbl'; then
    echo '存在未替换的占位符' >&2
    exit 1
fi
channel_cfgs=()
while read -r _ process; do
    channel_cfgs+=("$NEOPLE_DIR/game/cfg/$process.cfg")
done <"$SERVER_GROUPS_FILE"
test "${#channel_cfgs[@]}" = 15
for key in gc_no tcp_port udp_port exchange_server_port process_sequence; do
    test "$(grep -hE "^$key *=" "${channel_cfgs[@]}" | sort -u | wc -l | tr -d ' ')" = 15
done
grep -Fxq 'channel_no = 01' "$NEOPLE_DIR/game/cfg/siroco01.cfg"
# 个位数频道须补零，否则会拼出错误的编号和端口。
grep -Fxq 'gc_no = 3006' "$NEOPLE_DIR/game/cfg/siroco06.cfg"
grep -Fxq 'tcp_port = 30006' "$NEOPLE_DIR/game/cfg/siroco06.cfg"
grep -Fxq 'udp_port = 31006' "$NEOPLE_DIR/game/cfg/siroco06.cfg"
grep -Fxq 'exchange_server_port = 32206' "$NEOPLE_DIR/game/cfg/siroco06.cfg"
grep -Fxq 'db_tbl_file = db_info_siroco' "$NEOPLE_DIR/game/cfg/siroco06.cfg"
grep -Fxq 'game_db_type = siroco' "$NEOPLE_DIR/game/cfg/db_info_siroco.cfg"

ports=$(
    grep -hE '^(tcp_port|exchange_server_port) *=' "${channel_cfgs[@]}"
    grep -hE '^(tcp_port|this_tcp_port) *=' "$NEOPLE_DIR"/{cain,diregie,siroco,prey,casillas,hilder,bridge,channel}/{*/cfg,cfg}/*.cfg 2>/dev/null || true
    grep -hE '(Define_Server_TCP_Port)' "$NEOPLE_DIR"/{*/,}{guild,monitor,manager}/cfg/*.cfg 2>/dev/null || true
)
ports=$(grep -oE '[0-9]+$' <<<"$ports")
test "$(wc -l <<<"$ports" | tr -d ' ')" -gt 60
test -z "$(sort <<<"$ports" | uniq -d)"

# 中继端口按大区错开；df_stun_r 的端口写死在程序中，所有大区共用一份。
for group in 1 2 3 4 5 6; do
    name=$(get_server_group_name "$group")
    test ! -e "$NEOPLE_DIR/$name/stun"
    test "$(grep -cE "^(this_tcp_port|this_udp_port|udp_port_to_monitor)=7${group}00\$" "$NEOPLE_DIR/$name/relay/cfg/relay.cfg")" = 3
    test "$(awk '$1 == "Relay" {print $6}' "$NEOPLE_DIR/$name/monitor/cfg/monitor.cfg" | tr -d '\r')" = "7${group}00"
    file="$NEOPLE_DIR/game/cfg/${name}06.cfg"
    test "$(sed -n 's/^stun_port=//p' "$file" | tr '\n' ' ')" = "2311 2312 2313 "
    test "$(grep -cE "^relay_(tcp|udp)_port = 7${group}00\$" "$file")" = 2
done
test "$(tr '\n' ' ' <"$NEOPLE_DIR/stun/cfg/udp_server.cfg")" = "2311 2312 2313 "

# 路由表按频道展开：coserver 登记全部频道，statics 只登记本大区频道。
test "$(grep -vc '^#' "$NEOPLE_DIR/coserver/table/server_config.tbl")" = 15
test "$(awk '$1 == 1 {print $3, $5}' "$NEOPLE_DIR/siroco/statics/table/server_config.tbl" | tr '\n' ';')" = \
    '01 31001;06 31006;11 31011;52 31052;56 31056;'
test "$(awk '$1 == 2' "$NEOPLE_DIR/siroco/statics/table/server_config.tbl" | wc -l | tr -d ' ')" = 1
test "$(grep -c '3070[1-6]' "$NEOPLE_DIR/coserver/cfg/coserver.cfg")" = 6
test "$(grep -c '3030[1-6]' "$NEOPLE_DIR/manager/table/server_config.tbl")" = 6

# 启动脚本从频道清单读取的大区不能重复，否则大区级服务会重复启动。
for script in Game/run Game/run-region Game/run1; do
    reader=$(grep '^SERVER_GROUPS=' "$script")
    test "$(eval "$reader"; wc -w <<<"$SERVER_GROUPS" | tr -d ' ')" = 6
    reader=$(grep '^GAME_CHANNELS=' "$script")
    test "$(eval "$reader"; wc -w <<<"$GAME_CHANNELS" | tr -d ' ')" = 15
done

# 同时加载的频道数达到 CPU 核数时应等待，已加载完成或已退出的频道不计入。
for script in Game/run Game/run-region Game/run1; do
    (
        eval "$(sed -n -e '/^function count_loading_channels/,/^}/p' -e '/^function wait_channel_slot/,/^}/p' "$script")"
        count_file="$tmp_neople/slot"
        echo 5 >"$count_file"
        nproc() { echo 4; }
        sleep() { echo $(($(cat "$count_file") - 1)) >"$count_file"; }
        count_loading_channels() { cat "$count_file"; }
        wait_channel_slot 'a b c d e'
        test "$(cat "$count_file")" = 3
        # 未达上限时不应等待。
        wait_channel_slot 'a b c'
        test "$(cat "$count_file")" = 3
        # 频道迟迟不就绪也不能无限等待。
        sleep() { echo x >>"$count_file.waits"; }
        count_loading_channels() { echo 9; }
        rm -f "$count_file.waits"
        wait_channel_slot a
        test "$(wc -l <"$count_file.waits" | tr -d ' ')" = 150
    )
done

# 入口先于大区启动时没有频道，应提示而不是让 df_coserver_r 静默退出。
for script in Game/run Game/run-entry; do
    (
        root="$tmp_neople/co"
        rm -rf "$root"
        mkdir -p "$root/coserver/table" "$root/bridge/cfg"
        echo 'db_ip = 127.0.0.1' >"$root/bridge/cfg/bridge.cfg"
        echo '# 表头' >"$root/coserver/table/server_config.tbl"
        eval "$(sed -n '/^function start_coserver/,/^}/p' "$script" | sed "s#/home/neople#$root#g")"
        mysql() { printf '%s' "$rows_in_db"; }
        start_service() { echo started; }
        rows_in_db=""
        start_coserver | grep -q '安装大区后请重启入口'
        test "$(start_coserver | grep -c started || true)" = 0
        rows_in_db=$'1\t3\t11\t10.0.0.2\t31011\n'
        start_coserver | grep -qx started
        # 主库暂时查不到时沿用已有的表。
        rows_in_db=""
        start_coserver | grep -qx started
    )
done

# 按部署角色保留对应的启动脚本，移除本机不需要的脚本。
for profile in standalone entry_region entry region; do
    script_dir="$tmp_neople/scripts-$profile"
    mkdir -p "$script_dir"
    cp Game/run Game/run-entry Game/run-region Game/run1 Game/stop Game/restart "$script_dir/"
    install_runtime_scripts "$profile" "$script_dir"
    test -x "$script_dir/run"
    test -x "$script_dir/stop"
    test ! -e "$script_dir/run-entry"
    test ! -e "$script_dir/run-region"
    case "$profile" in
    standalone)
        cmp -s Game/run "$script_dir/run"
        test -x "$script_dir/run1"
        test -x "$script_dir/restart"
        ;;
    entry_region)
        cmp -s Game/run "$script_dir/run"
        test ! -e "$script_dir/run1"
        test -x "$script_dir/restart"
        ;;
    entry)
        cmp -s Game/run-entry "$script_dir/run"
        test ! -e "$script_dir/run1"
        test ! -e "$script_dir/restart"
        ;;
    region)
        cmp -s Game/run-region "$script_dir/run"
        test ! -e "$script_dir/run1"
        test -x "$script_dir/restart"
        ;;
    esac
done

# 物理内存不足而靠 swap 补足时也应提示。
free() { printf 'Mem: %s\nSwap: %s\n' "$fake_mem" "$fake_swap"; }
fake_mem=16000 fake_swap=0
test -z "$(check_server_memory 1 1)"
fake_mem=4000 fake_swap=16000
check_server_memory 1 1 | grep -q '依赖 swap'
fake_mem=2000 fake_swap=0
check_server_memory 1 1 | grep -q '可能内存不足'
# 入口在另一台服务器时所需内存更少。
fake_mem=4000
check_server_memory 1 3 | grep -q '可能内存不足'
test -z "$(BRIDGE_IP=10.0.0.1 check_server_memory 1 3)"
unset -f free

# 大区级服务不得引用其他大区的库。
for name in cain diregie siroco prey casillas hilder; do
    test "$(grep -rhoE 'taiwan_[a-z]+_(2nd|auction_[a-z]+)' "$NEOPLE_DIR/$name" --include='*.cfg' | grep -vc "^taiwan_${name}_" || true)" = 0
    test -d "$NEOPLE_DIR/$name/monitor"
done
test ! -e "$NEOPLE_DIR/monitor"

# 清理语句只作用于正在导入的库，且库名随大区替换。
BASE_DIR="$tmp_neople"
cp -R Game/init_sql "$BASE_DIR/init_sql"
for template in "${SERVER_GROUP_DATABASES[@]}"; do
    sql=$(render_database_sql "$template" cain)
    if grep -q 'taiwan_siroco' <<<"$sql"; then
        echo "$template 的大区 SQL 仍引用模板库" >&2
        exit 1
    fi
    grep -Fq "USE \`$(get_server_group_database "$template" cain)\`;" <<<"$sql"
done
sql=$(render_database_sql taiwan_siroco cain | tr -d '\r' | grep '^truncate')
grep -Fxq 'truncate table taiwan_cain.charac_info;' <<<"$sql"
test "$(grep -vc ' taiwan_cain\.' <<<"$sql" || true)" = 0
sql=$(render_database_sql taiwan_siroco_billing cain)
grep -q 'truncate table taiwan_cain_billing.cash_cera;' <<<"$sql"
# 模板为希洛克的库，部署希洛克时无需改名。
grep -Fq 'USE `taiwan_siroco_billing`;' < <(render_database_sql taiwan_siroco_billing siroco)
# 点券只存在大区库中，共用库不再包含它。
[[ " ${SHARED_DATABASES[*]} " != *' taiwan_billing '* ]]
# 自带路由中各大区指向自己的库，共用库不做改名。
sql=$(render_database_sql d_taiwan '')
for group in 1 2 3; do
    grep -aoE "\([0-9]+,'[^']*',$group,(2|14),'[a-z0-9_]+'" <<<"$sql" | cut -d, -f5 | tr -d "'" | tr '\n' ' ' |
        grep -Fxq "taiwan_$(get_server_group_name "$group") taiwan_$(get_server_group_name "$group")_billing "
done
# 初始 SQL 文件应全部归入共用库或大区库，避免漏导。
test "$(printf '%s\n' "${SHARED_DATABASES[@]}" "${SERVER_GROUP_DATABASES[@]}" clean | sort -u)" = \
    "$(cd Game/init_sql && printf '%s\n' *.sql | sed 's/\.sql$//' | sort)"

# df_game_r 只对大区 3 免除 GeoIP 检查，其余大区须放行查不到国家的内网 IP。
sql=$(render_server_group_sql 127.0.0.1 3306 '1 3 5')
for group in 1 5; do
    grep -Fq "geo_allow_country (server_group, country_code, reg_date) values ($group, '', now());" <<<"$sql"
done
test "$(grep -c "values (3, ''" <<<"$sql" || true)" = 0

# 数据库连接与授权。
(
    BASE_DIR=$(mktemp -d)
    trap 'rm -rf "$BASE_DIR"' EXIT
    calls="$BASE_DIR/calls"
    mysql() { echo "mysql $*" >>"$calls"; [ ! -t 0 ] && cat >>"$calls"; return 0; }
    mysqldump() { echo "mysqldump $*" >>"$calls"; }
    systemctl() { return 0; }
    firewall-cmd() { echo "firewall-cmd $*" >>"$calls"; }
    MYSQL_IP=10.0.0.3

    # 只装客户端的机器没有 my.cnf，须显式指定字符集。
    run_mysql -e 'select 1' </dev/null
    run_mysqldump d_taiwan
    grep -q '^mysql .*-h10\.0\.0\.3 .*--default-character-set=utf8' "$calls"
    grep -q '^mysqldump .*-h10\.0\.0\.3 ' "$calls"

    # 授权始终作用于本机数据库，且只对指定 IP 开放。
    : >"$calls"
    allow_game_server 10.0.0.9 >/dev/null
    grep -q '^mysql .*-h127\.0\.0\.1 ' "$calls"
    test "$(grep -c "to '[a-z]*'@'10\.0\.0\.9'" "$calls")" = 2
    test "$(grep -c 'source address=10\.0\.0\.9 port port=3306' "$calls")" = 2
    test "$MYSQL_IP" = 10.0.0.3
)

# 大区库可与主库分开：路由只改本次部署的大区，拍卖行和金币寄售连接大区库，其余服务连接主库。
(
    SERVER_GROUP_MYSQL_IPS="3:10.0.0.3 "
    MYSQL_IP=10.0.0.1
    BRIDGE_IP=10.0.0.4
    sql=$(render_server_group_sql "$MYSQL_IP" 3306 '1 3')
    test "$(grep -oE "db_server_group = [0-9]+( and db_type in.*)?;" <<<"$sql" | sort -u | tr '\n' ' ')" = \
        "db_server_group = 1 and db_type in (2, 3, 4, 5, 12, 14); db_server_group = 1; db_server_group = 3 and db_type in (2, 3, 4, 5, 12, 14); db_server_group = 3; "
    test "$(grep -oE "db_ip = '[0-9.]+'" <<<"$sql" | tr '\n' ' ')" = \
        "db_ip = '10.0.0.1' db_ip = '10.0.0.1' db_ip = '10.0.0.1' db_ip = '10.0.0.3' "
    test "$(get_mysql_ips '1 3' | tr '\n' ' ')" = '10.0.0.1 10.0.0.3 '

    NEOPLE_DIR="$tmp_neople/split"
    SERVER_GROUPS_FILE="$NEOPLE_DIR/server_groups"
    cp -R Game/home/neople "$NEOPLE_DIR"
    init_server_groups 1.2.3.4 '1:cain:11 3:siroco:11' "$MYSQL_IP" 3306 >/dev/null
    for service in auction point; do
        test "$(grep -hcE '^(game|auction)_db_ip = 10\.0\.0\.3' "$NEOPLE_DIR/siroco/$service/cfg/$service.cfg")" = 2
        test "$(grep -hcE '^(game|auction)_db_ip = 10\.0\.0\.1' "$NEOPLE_DIR/cain/$service/cfg/$service.cfg")" = 2
    done
    test "$(grep -rhE '^master_db_ip' "$NEOPLE_DIR/siroco" "$NEOPLE_DIR/game/cfg/siroco11.cfg" --include='*.cfg' | tr -d '\r' | sort -u)" = 'master_db_ip = 10.0.0.1'
    # 入口在另一台服务器时，本机不保留 channel 和 bridge，频道向入口上报。
    grep -q '^udp_ip_of_channel = 10\.0\.0\.4' "$NEOPLE_DIR/game/cfg/siroco11.cfg"
    test ! -e "$NEOPLE_DIR/bridge"
    test ! -e "$NEOPLE_DIR/channel"
    # coserver 全服只能有一份，否则跨服务器的重复登录查不出来。
    test ! -e "$NEOPLE_DIR/coserver"
    grep -q '^udp_ip_of_doublecheck = 10\.0\.0\.4' "$NEOPLE_DIR/game/cfg/siroco11.cfg"

    # 登记的是大区服务器访问入口时使用的内网 IP，个位数频道不能按八进制解析。
    ip() { echo "10.0.0.4 via 10.0.0.254 dev eth0 src 10.0.0.9 uid 0"; }
    run_mysql() { cat; }
    echo 'siroco siroco08' >>"$SERVER_GROUPS_FILE"
    sql=$(register_game_channels)
    grep -Fq "where ip = '10.0.0.9' or server_group in (0,1,3);" <<<"$sql"
    grep -Fq "values (1, 11, '10.0.0.9'),(3, 11, '10.0.0.9'),(3, 8, '10.0.0.9');" <<<"$sql"
    sql=$(BRIDGE_IP=127.0.0.1 register_game_channels)
    grep -Fq "(1, 11, '127.0.0.1')" <<<"$sql"
    ip() { :; }
    if register_game_channels >/dev/null; then exit 1; fi

    # 单独的入口只保留 channel 和 bridge。
    rm -rf "$NEOPLE_DIR"
    cp -R Game/home/neople "$NEOPLE_DIR"
    init_entry_server 1.2.3.4 >/dev/null
    test "$(ls "$NEOPLE_DIR" | tr '\n' ' ')" = 'bridge channel coserver server_groups '
    grep -q '^db_ip = 10\.0\.0\.1' "$NEOPLE_DIR/bridge/cfg/bridge.cfg"
    grep -q '^this_ip = 1\.2\.3\.4' "$NEOPLE_DIR/channel/cfg/channel.cfg"
    test -z "$(get_installed_server_groups)"
    # 单独的入口没有频道，只清理本机旧登记，不影响其他服务器。
    sql=$(BRIDGE_IP=127.0.0.1 register_game_channels)
    grep -Fq "where ip = '127.0.0.1' or server_group in (0);" <<<"$sql"
    test "$(grep -c 'insert into' <<<"$sql" || true)" = 0
    # 大区可能稍后加入，监听端口须一次覆盖全部大区。
    test "$(grep -c '3070[1-6]' "$NEOPLE_DIR/coserver/cfg/coserver.cfg")" = 6
)
grep -q '^udp_ip_of_channel = 127\.0\.0\.1' "$NEOPLE_DIR/game/cfg/siroco06.cfg"

# 1 频道会清空并导出大区 Web 库的资料表，初始库没有的必须在安装和恢复备份时补齐，且不能覆盖已有的表。
(
    run_mysql() { cat; }
    sql=$(apply_server_groups 127.0.0.1 3306 '1 3')
    for name in cain siroco; do
        grep -Fq "alter table taiwan_$name.quest_category modify quest_name varchar(30) character set utf8 " <<<"$sql"
        web_sql=$(sed -n "/^use taiwan_${name}_web;/,/^use /p" <<<"$sql")
        for table in dnf_item_info avatar_select_ability dnf_creature_info dnf_artifact_info dnf_aicharacter_info \
            dnf_old_equip_info dnf_item_info_master dnf_item_price dnf_monster_info dnf_town_info \
            equip_mapping_info item_part_set random_option_ref skill_info; do
            grep -Fq "create table if not exists $table (" <<<"$web_sql" ||
                grep -Fq "CREATE TABLE \`$table\`" Game/init_sql/taiwan_siroco_web.sql
        done
    done
)

# 命令行参数：合法组合得到正确的安装内容。
parsed() {
    (
        parse_install_args "$@" >/dev/null || exit 1
        echo "$INSTALL_ROLES|$INSTALL_SERVER_IP|$INSTALL_CHANNELS|$MYSQL_IP|$SERVER_GROUP_MYSQL_IPS|$BRIDGE_IP|$INSTALL_ALLOW_IPS|$RESET_DB"
    )
}
test "$(parsed -m standalone --server-ip 1.2.3.4)" = 'db server|1.2.3.4|3:siroco:11 |127.0.0.1||127.0.0.1||0'
test "$(parsed --mode standalone --role server --server-ip 1.2.3.4 --region 3:12,52 --region 1:6 --region 3:11-12)" = \
    'server|1.2.3.4|1:cain:06 3:siroco:11 3:siroco:12 3:siroco:52 |127.0.0.1||127.0.0.1||0'
test "$(parsed -m distributed -r db,entry --server-ip 1.2.3.4 --main-db 127.0.0.1 --allow 10.0.0.2,10.0.0.3 --reset-db)" = \
    'db entry|1.2.3.4||127.0.0.1||127.0.0.1|10.0.0.2 10.0.0.3|1'
test "$(parsed -m distributed -r db,region --server-ip 1.2.3.5 --main-db 10.0.0.1 --region-db 127.0.0.1 --entry 10.0.0.1 --region 3:11)" = \
    'db region|1.2.3.5|3:siroco:11 |10.0.0.1|3:127.0.0.1 |10.0.0.1||0'
# 指定大区的地址优先，与主库相同的大区不单独记录。
test "$(parsed -m distributed -r entry,region --server-ip 1.2.3.5 --main-db 10.0.0.1 --region-db 10.0.0.1 --region-db 3:10.0.0.3 --region 1:11 --region 3:11)" = \
    'entry region|1.2.3.5|1:cain:11 3:siroco:11 |10.0.0.1|3:10.0.0.3 |127.0.0.1||0'
test "$(parsed -m distributed -r db --allow 10.0.0.3)" = 'db|||127.0.0.1||127.0.0.1|10.0.0.3|0'
test "$(parsed --local)" = '|||127.0.0.1||127.0.0.1||0'

# 缺参数、写错或用不上的参数都应拒绝，不能悄悄忽略。
region_args='-m distributed -r region --server-ip 1.2.3.5'
while read -r args; do
    if parsed $args >/dev/null; then
        echo "应拒绝: $args" >&2
        exit 1
    fi
done <<EOF
-m
-m cluster
-x
--server-ip 1.2.3.4
--reset-db
-m standalone
-m standalone --server-ip 1.2.3
-m standalone --server-ip --local
-m standalone -r entry --server-ip 1.2.3.4
-m standalone -r db --server-ip 1.2.3.4
-m standalone -r server --server-ip 1.2.3.4 --reset-db
-m standalone --server-ip 1.2.3.4 --main-db 10.0.0.1
-m standalone --server-ip 1.2.3.4 --allow 10.0.0.1
-m standalone --server-ip 1.2.3.4 --region 7:11
-m standalone --server-ip 1.2.3.4 --region 3
-m standalone --server-ip 1.2.3.4 --region 3:
-m standalone --server-ip 1.2.3.4 --region 3:40
-m standalone --server-ip 1.2.3.4 --region 3:52
-m distributed
-m distributed -r server --server-ip 1.2.3.4
-m distributed -r db --region 3:11
-m distributed -r db --allow 10.0.0
-m distributed -r entry --server-ip 1.2.3.4
-m distributed -r entry --server-ip 1.2.3.4 --main-db 127.0.0.1 --allow 10.0.0.2
-m distributed -r entry --server-ip 1.2.3.4 --main-db 127.0.0.1 --entry 10.0.0.1
$region_args --main-db 10.0.0.1 --region-db 127.0.0.1 --entry 10.0.0.1
$region_args --main-db 10.0.0.1 --region-db 127.0.0.1 --region 3:11
$region_args --main-db 10.0.0.1 --region-db 127.0.0.1 --region 3:11 --entry 127.0.0.1
$region_args --main-db 10.0.0.1 --region 3:11 --entry 10.0.0.1
$region_args --region-db 127.0.0.1 --region 3:11 --entry 10.0.0.1
$region_args --main-db 10.0.0.1 --region-db 1:127.0.0.1 --region 3:11 --entry 10.0.0.1
$region_args --main-db 10.0.0.1 --region-db 1:127.0.0.1 --region 1:11 --region 3:11 --entry 10.0.0.1
EOF

# 帮助须列出全部参数。
usage=$(show_usage)
for option in $(sed -n '/^function parse_install_args/,/^}/p' dof.sh | grep -oE '^        -.*\)' | grep -oE -- '--?[a-z-]+' | sort -u); do
    grep -qE -- "(^|[^a-z-])$option([^a-z-]|$)" <<<"$usage"
done

# 安装过程：已有数据时拒绝清空，部署方式不能混装，任何检查失败都不得改动机器。
(
    BASE_DIR=$(mktemp -d)
    trap 'rm -rf "$BASE_DIR"' EXIT
    DEPLOY_MODE_FILE="$BASE_DIR/deploy_mode"
    PREPARE_DOF_FILE="$BASE_DIR/prepare_dof"
    MYSQL_DIR="$BASE_DIR/mysql"
    NEOPLE_DIR="$BASE_DIR/neople"
    log="$BASE_DIR/log"
    touch "$PREPARE_DOF_FILE" "$log"
    hostname() { echo "10.0.0.1 "; }
    clear() { :; }
    download_files() { echo "download $*" >>"$log"; }
    check_mysql_server() { echo "check $MYSQL_IP" >>"$log"; [ ! -e "$BASE_DIR/down" ]; }
    reinstall_database() { echo database >>"$log"; mkdir -p "$MYSQL_DIR/mysql"; }
    allow_game_server() { echo "allow $1" >>"$log"; }
    reinstall_game_server() { echo "game $INSTALL_CHANNELS" >>"$log"; }
    reinstall_entry_server() { echo entry >>"$log"; }
    run_main() { : >"$log"; (main "$@") >/dev/null; }
    steps() { tr '\n' ';' <"$log"; }
    refused() {
        if run_main "$@"; then echo "应拒绝: $*" >&2; exit 1; fi
        if grep -qE '^(database|allow|game|entry)' "$log"; then echo "拒绝后仍有改动: $*" >&2; exit 1; fi
    }
    fresh() { rm -rf "$DEPLOY_MODE_FILE" "$MYSQL_DIR" "$NEOPLE_DIR" "$BASE_DIR/down"; }
    single='-m standalone --server-ip 1.2.3.4'
    region='--server-ip 1.2.3.5 --main-db 10.0.0.9 --region-db 127.0.0.1 --entry 10.0.0.9 --region 3:11'

    run_main $single
    test "$(steps)" = 'download MySQL.tar.gz Game.tar.gz;database;game 3:siroco:11 ;'
    test "$(cat "$DEPLOY_MODE_FILE")" = standalone
    refused $single
    refused -m standalone -r db
    refused -m distributed -r db --reset-db
    refused -m distributed -r region $region
    run_main $single -r server
    test "$(steps)" = 'download Game.tar.gz;check 127.0.0.1;game 3:siroco:11 ;'
    run_main $single --reset-db
    grep -qx database "$log"
    touch "$BASE_DIR/down"
    refused $single -r server

    # 没有记录的旧环境按标准独立部署处理。
    fresh
    mkdir -p "$NEOPLE_DIR"
    refused -m distributed -r region $region
    run_main -m standalone -r db

    fresh
    run_main -m distributed -r db,entry --server-ip 1.2.3.4 --main-db 127.0.0.1 --allow 10.0.0.2
    test "$(steps)" = 'download MySQL.tar.gz Game.tar.gz;database;allow 10.0.0.2;entry;'
    test "$(cat "$DEPLOY_MODE_FILE")" = distributed
    # 已有数据库时只加授权。
    run_main -m distributed -r db --allow 10.0.0.3
    test "$(steps)" = 'check 127.0.0.1;allow 10.0.0.3;'
    refused -m distributed -r db
    refused -m standalone --server-ip 1.2.3.4 --reset-db
    # 多机部署不能进入菜单。
    if (main <<<1) >/dev/null; then exit 1; fi

    fresh
    refused -m distributed -r entry --server-ip 1.2.3.4 --main-db 10.0.0.1
    run_main -m distributed -r db,region $region
    # 主库在其他服务器，须在动手前确认能连上；本机的稍后才装。
    test "$(steps)" = 'download MySQL.tar.gz Game.tar.gz;check 10.0.0.9;database;game 3:siroco:11 ;'
    fresh
    touch "$BASE_DIR/down"
    refused -m distributed -r db,region $region
    test ! -e "$DEPLOY_MODE_FILE"

    # 菜单：输入有误或没有确认时不能清空数据库。
    fresh
    menu() { : >"$log"; (main <<<"$1") >/dev/null; }
    menu $'1\n1.2.3.4\n1 3\n11\n12 52'
    test "$(steps)" = 'download MySQL.tar.gz Game.tar.gz;database;game 1:cain:11 3:siroco:12 3:siroco:52 ;'
    for input in $'1\n1.2.3.4\n\n\n' $'1\n1.2.3.4\n\n\ny' $'1\nbad' $'1\n1.2.3.4\n9' $'3\n' $'3\nno'; do
        if menu "$input"; then exit 1; fi
        if grep -qE '^(database|game)' "$log"; then exit 1; fi
    done
    menu $'3\nyes'
    test "$(steps)" = 'download MySQL.tar.gz;database;'
    menu $'2\n1.2.3.4\n\n'
    test "$(steps)" = 'download Game.tar.gz;check 127.0.0.1;game 3:siroco:11 ;'
)

# 首次安装会重启，命令行方式不能停下来等按键，也不能继续往下装。
(
    BASE_DIR=$(mktemp -d)
    trap 'rm -rf "$BASE_DIR"' EXIT
    PREPARE_DOF_FILE="$BASE_DIR/prepare_dof"
    for name in check_system check_disk_space check_root_user check_current_dir create_swap install_yum_dependency download_files sleep; do
        eval "$name() { :; }"
    done
    clear() { return 1; }
    reboot() { touch "$BASE_DIR/rebooted"; }
    (INSTALL_MODE=standalone; prepare_dof </dev/null >/dev/null; touch "$BASE_DIR/continued")
    test -e "$PREPARE_DOF_FILE"
    test -e "$BASE_DIR/rebooted"
    test ! -e "$BASE_DIR/continued"

    # 未设置 TERM 或非标准终端下清屏不能触发 set -e 退出。
    (unset TERM; clear_screen; echo_banner >/dev/null)
    (TERM=dumb; clear_screen; echo_banner >/dev/null)

    # GM 凭据文件权限必须为 600，避免同机其他用户读取。
    GM_USER_FILE="$BASE_DIR/gm_user"
    save_gm_user testgm secretpass
    test "$(cat "$GM_USER_FILE")" = "testgm:secretpass"
    perm=$(stat -c '%a' "$GM_USER_FILE" 2>/dev/null || stat -f '%Lp' "$GM_USER_FILE")
    test "$perm" = "600"

    # 全新环境卸载游戏服务时不应打印“卸载完成”；已有安装时应打印。
    NEOPLE_DIR="$BASE_DIR/neople"
    test -z "$(remove_game_server)"
    mkdir -p "$NEOPLE_DIR"
    remove_game_server | grep -Fq "Game Server卸载完成"
)

# 启动与停服脚本语法正确，且不含裸 clear（避免后台非交互启动首行报 TERM 未设置）。
for script in Game/run Game/run-entry Game/run-region Game/run1 Game/stop Game/restart; do
    bash -n "$script"
    if grep -Eq '^[[:space:]]*clear([[:space:]]|$)' "$script"; then
        echo "启动脚本不应直接调用裸 clear: $script" >&2
        exit 1
    fi
done
echo "安装脚本测试通过"
