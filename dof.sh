#!/bin/bash

set -e

RELEASE_DOWNLOAD_BASE="https://github.com/weiguangchao/dof-install/releases/latest/download"
LOCAL_INSTALL=0
INSTALLER_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"

# 定义颜色
RED='\033[0;31m'    # RED
GREEN='\033[0;32m'  # GREEN
YELLOW='\033[0;33m' # YELLOW
BLUE='\033[0;34m'   # BLUE
NC='\033[0m'        # NC

MYSQL_DIR="/var/lib/mysql"
DEFAULT_MYSQL_IP="127.0.0.1"
DEFAULT_MYSQL_PORT="3306"
ROOT_PASSWORD="123456"
GAME_PASSWORD="uu5!^%jg"
DEC_GAME_PASSWORD="20e35501e56fcedbe8b10c1f8bc3595be8b10c1f8bc3595b"

# CentOS 7 已停止维护，软件包只在 vault 归档中长期保留。
YUM_MIRROR_BASE="https://mirrors.cloud.tencent.com/centos-vault/7.9.2009"

REQUIRED_DISK_SPACE_GB=12
SWAP_FILE="/swapfile"
BASE_DIR="/root"
GM_USER_FILE="$BASE_DIR/gm_user"
PREPARE_DOF_FILE="$BASE_DIR/prepare_dof"

NEOPLE_DIR="/home/neople"
# 默认大区 希洛克
DEFAULT_SERVER_GROUP=3
# 11频道
DEFAULT_CHANNEL_NO=11

# 大区对应名称
# 1 : 卡恩, 2 :狄瑞吉, 3 : 希洛克, 4 : 普雷prey, 5 : 凱西亞斯casillas, 6 : 赫爾德hilder , 99 : first server first , 98 : 開發server
SERVER_GROUP_NAME_1="cain"
SERVER_GROUP_NAME_2="diregie"
SERVER_GROUP_NAME_3="siroco"
SERVER_GROUP_NAME_4="prey"
SERVER_GROUP_NAME_5="casillas"
SERVER_GROUP_NAME_6="hilder"

function log_error() {
    echo -e "${RED}$1${NC}"
}

function log_success() {
    echo -e "${GREEN}$1${NC}"
}

function log_warning() {
    echo -e "${YELLOW}$1${NC}"
}

function log_info() {
    echo -e "${BLUE}$1${NC}"
}

function random_string() {
    local length="${1:-8}"

    # 验证：必须是正整数
    if ! [[ "$length" =~ ^[1-9][0-9]*$ ]]; then
        log_error "错误：长度必须是正整数"
        exit 1
    fi

    # 使用 /dev/urandom 生成加密安全的随机字符串
    tr -dc 'a-zA-Z0-9' </dev/urandom | head -c "$length"
    echo
}

# 校验IP地址格式 (IPv4)
function is_valid_ip() {
    local ip="$1"

    # 校验基本格式 (x.x.x.x)
    if ! echo "$ip" | grep -qE '^([0-9]{1,3}\.){3}[0-9]{1,3}$'; then
        return 1
    fi

    # 校验每个数值范围 (0-255)
    local IFS='.'
    read -ra octets <<<"$ip"
    for octet in "${octets[@]}"; do
        if [ "$octet" -gt 255 ]; then
            return 1
        fi
    done

    return 0
}

# 格式化存储单位（MB -> GB/TB 等）
function format_size() {
    local size_mb="$1"
    local units=("MB" "GB" "TB" "PB")
    local index=0
    local size="$size_mb"

    while (($(echo "$size >= 1024" | bc -l 2>/dev/null || echo "0"))) && [ $index -lt 3 ]; do
        size=$(echo "scale=2; $size / 1024" | bc)
        ((index++))
    done

    # 如果bc不可用，使用简单计算
    if [ -z "$size" ] || [ "$size" = "0" ]; then
        size="$size_mb"
        index=0
        while [ "${size%.*}" -ge 1024 ] 2>/dev/null && [ $index -lt 3 ]; do
            size=$((size / 1024))
            ((index++))
        done
    fi

    # 去除末尾的.00
    if [[ "$size" =~ \.00$ ]]; then
        size="${size%.00}"
    fi

    echo "${size}${units[$index]}"
}

function get_gm_name() {
    if [ ! -f "$GM_USER_FILE" ]; then
        echo ""
        return
    fi

    # 读取gm_user.txt文件
    local gm_user=$(cat $GM_USER_FILE)
    # 通过:分割
    local gm_name=$(echo $gm_user | cut -d ':' -f 1)
    echo $gm_name
}

function get_gm_password() {
    if [ ! -f "$GM_USER_FILE" ]; then
        echo ""
        return
    fi

    # 读取gm_user.txt文件
    local gm_user=$(cat $GM_USER_FILE)
    # 通过:分割
    local gm_password=$(echo $gm_user | cut -d ':' -f 2)
    echo $gm_password
}

function save_gm_user() {
    local gm_name=$1
    local gm_password=$2

    # 如果文件存在, 则删除
    if [ -f $GM_USER_FILE ]; then
        rm -f $GM_USER_FILE
    fi
    echo "$gm_name:$gm_password" >$GM_USER_FILE
}

function check_system() {
    if [ ! -f /etc/redhat-release ]; then
        log_error "请使用CentOS系统!!!"
        exit 1
    fi

    local system_version=$(cat /etc/redhat-release)

    if grep -q "CentOS Linux release 7" <<<"$system_version"; then
        log_success "系统版本: $system_version"
    else
        log_error "请使用CentOS7系统, 当前系统版本: $system_version"
        exit 1
    fi
}

function check_root_user() {
    if [ "$EUID" -ne 0 ]; then
        log_error "请使用root用户执行此脚本"
        exit 1
    fi
    log_success "当前用户: root"
}

function check_current_dir() {
    if [ "$(pwd)" != "${BASE_DIR}" ]; then
        log_error "请在 ${BASE_DIR} 目录下执行此脚本, 当前目录: $(pwd)"
        exit 1
    fi
    log_success "当前目录: $(pwd)"
}

function check_disk_space() {
    local required_mb=$((REQUIRED_DISK_SPACE_GB * 1024))
    local available_mb=$(df -m / | awk 'NR==2 {print $4}')
    local available_formatted=$(format_size "$available_mb")

    if [ "$available_mb" -lt "$required_mb" ]; then
        log_error "磁盘空间不足, 需要至少 ${REQUIRED_DISK_SPACE_GB}GB, 实际可用 ${available_formatted}"
        exit 1
    fi

    log_success "磁盘空间检查通过: ${available_formatted}可用"
}

function render_yum_repo() {
    # 仓库 ID 与 CentOS 默认配置一致，base 仓库在镜像上的目录为 os。
    local repo dir
    for repo in base updates extras; do
        dir=$repo
        [ "$repo" = base ] && dir=os
        cat <<EOF
[$repo]
name=CentOS-7 - $repo - Tencent Cloud
baseurl=$YUM_MIRROR_BASE/$dir/\$basearch/
gpgcheck=1
gpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-CentOS-7
enabled=1

EOF
    done
}

function install_yum_dependency() {
    log_info "开始安装yum依赖..."

    # 直接写入源配置：腾讯云 CDN 会对 curl 下载的部分文件返回人机验证页。
    local repo_file="/etc/yum.repos.d/CentOS-Base.repo"
    local repo_tmp
    repo_tmp=$(mktemp "${repo_file}.XXXXXX")
    if ! render_yum_repo >"$repo_tmp"; then
        rm -f "$repo_tmp"
        log_error "写入腾讯云 Yum 源配置失败"
        return 1
    fi
    if [ -f "$repo_file" ] && [ ! -f "${repo_file}.bak" ]; then
        mv "$repo_file" "${repo_file}.bak"
    fi
    chmod 644 "$repo_tmp"
    mv -f "$repo_tmp" "$repo_file"

    yum clean all
    yum makecache

    yum update -y
    yum install -y \
        perl \
        autoconf \
        psmisc \
        glibc.i686 \
        zlib.i686 \
        libstdc++.i686 \
        libaio \
        wget \
        net-tools \
        GeoIP.i686

    log_success "yum依赖安装完成"
}

function create_swap() {
    # /proc/swaps 首行为表头，其余行列出已启用的交换分区和交换文件。
    local active_swap
    active_swap=$(awk 'NR > 1 && NF {print $1; exit}' /proc/swaps) || return 1
    if [ -n "$active_swap" ]; then
        log_info "系统已启用 swap ($active_swap)，跳过配置"
        return 0
    fi
    if [ -e "$SWAP_FILE" ] || [ -L "$SWAP_FILE" ]; then
        log_warning "$SWAP_FILE 已存在，保留原文件并跳过 swap 配置"
        return 0
    fi

    # 当前内存大小
    local memory=$(free -m | awk '/^Mem:/{print $2}')
    # 内存 > 6GB
    if [ $memory -ge $((6 * 1024)) ]; then
        log_warning "内存 > 6GB, 无需设置swap分区"
        return
    fi

    # 内存 < 2GB
    local swap_size=$((6 * 1024))
    local vm_swappiness=100

    # 内存 > 4GB
    if [ $memory -ge $((4 * 1024)) ]; then
        swap_size=$((4 * 1024))
        vm_swappiness=75
    fi

    log_info "创建swap文件$SWAP_FILE, 大小${swap_size_formatted}..."

    dd if=/dev/zero of=$SWAP_FILE bs=1M count=$swap_size status=progress
    chmod 600 $SWAP_FILE
    mkswap $SWAP_FILE
    swapon $SWAP_FILE

    sed -i "$SWAP_FILE swap swap/d" /etc/fstab
    sed -i '/vm.swappiness/d' /etc/sysctl.conf

    echo "$SWAP_FILE swap swap defaults 0 0" >>/etc/fstab
    echo "vm.swappiness=$vm_swappiness" >>/etc/sysctl.conf

    sysctl -p
    log_success "swap设置完成, 当前$(sysctl vm.swappiness), swap容量: $(free -h | awk '/^Swap:/{print $2}')"
}

function remove_mysql() {
    systemctl disable mysqld || true
    systemctl stop mysqld || true

    chkconfig mysql off || true
    service mysql stop || true

    log_info "MySQL服务已停止"

    rpm -qa | grep mariadb | xargs -r rpm -e --nodeps || true
    rpm -qa | grep MariaDB | xargs -r rpm -e --nodeps || true
    rpm -qa | grep mysql | xargs -r rpm -e --nodeps || true
    rpm -qa | grep MySQL | xargs -r rpm -e --nodeps || true

    rm -rf /etc/my.cnf
    rm -rf "$MYSQL_DIR"

    userdel -f mysql || true
    groupdel -f mysql || true

    log_success "MySQL卸载完成"
}

function install_mysql() {
    log_info "开始安装MySQL..."
    cd $BASE_DIR
    tar -zxvf MySQL.tar.gz --no-overwrite-dir --no-same-owner

    rpm -ivh mysql-community-common-5.7.44-1.el7.x86_64.rpm
    rpm -ivh mysql-community-libs-5.7.44-1.el7.x86_64.rpm
    rpm -ivh mysql-community-libs-compat-5.7.44-1.el7.x86_64.rpm
    rpm -ivh mysql-community-client-5.7.44-1.el7.x86_64.rpm
    rpm -ivh mysql-community-server-5.7.44-1.el7.x86_64.rpm

    log_success "MySQL安装完成"
}

function remove_database_install_files() {
    rm -rf $BASE_DIR/mysql-community-common-5.7.44-1.el7.x86_64.rpm
    rm -rf $BASE_DIR/mysql-community-libs-5.7.44-1.el7.x86_64.rpm
    rm -rf $BASE_DIR/mysql-community-libs-compat-5.7.44-1.el7.x86_64.rpm
    rm -rf $BASE_DIR/mysql-community-client-5.7.44-1.el7.x86_64.rpm
    rm -rf $BASE_DIR/mysql-community-server-5.7.44-1.el7.x86_64.rpm

    log_info "数据库安装文件清理完成"
}

# 联网安装可能取得旧版模板，实际路径必须与初始化目录一致。
function render_mysql_config() {
    sed -e "s/MYSQL_PORT/$DEFAULT_MYSQL_PORT/g" \
        -e "s|^datadir[[:space:]]*=.*|datadir = $MYSQL_DIR|" \
        -e "s|^socket[[:space:]]*=.*|socket = $MYSQL_DIR/mysql.sock|" \
        -e 's|^log-error[[:space:]]*=.*|log-error = /var/log/mysqld.log|'
}

function init_database() {
    log_info "开始初始化MySQL..."

    systemctl daemon-reload
    systemctl stop mysqld

    install -d -m 751 -o mysql -g mysql "$MYSQL_DIR"
    # 手动初始化早于 systemd 的启动前脚本，先准备可写的错误日志。
    touch /var/log/mysqld.log
    chown mysql:mysql /var/log/mysqld.log
    chmod 640 /var/log/mysqld.log

    render_mysql_config <"$BASE_DIR/my.cnf" >/etc/my.cnf
    chmod 644 /etc/my.cnf
    rm -f "$BASE_DIR/my.cnf"

    if selinuxenabled; then
        restorecon /etc/my.cnf "$MYSQL_DIR" /var/log/mysqld.log
    fi

    mysqld --defaults-file=/etc/my.cnf \
        --initialize-insecure \
        --user=mysql \
        --explicit_defaults_for_timestamp

    systemctl enable mysqld
    systemctl start mysqld
    mysql -uroot --skip-password <<EOF
alter user 'root'@'localhost' identified by '$ROOT_PASSWORD';
flush privileges;
EOF

    log_warning "MySQL 初始化完成 - 用户名: root, 密码: $ROOT_PASSWORD"
}

function remove_game_server() {
    rm -rf $NEOPLE_DIR
    rm -rf $BASE_DIR/run
    rm -rf $BASE_DIR/run1
    rm -rf $BASE_DIR/stop
    rm -rf $BASE_DIR/GameRestart

    log_info "Game Server卸载完成"
}

function tune_secsvr_configs() {
    local neople_dir="${1:-$NEOPLE_DIR}"
    local secagent_cfg="$neople_dir/secsvr/zergsvr/cfg/secagent_config.xml"
    local dir tmp changed

    if [ -f "$secagent_cfg" ]; then
        tmp="${secagent_cfg}.tmp"
        sed \
            -e 's|<table_node_num_>[[:space:]]*[0-9][0-9]*[[:space:]]*</table_node_num_>|<table_node_num_>10000</table_node_num_>|' \
            -e 's|<gamesvr_channel_num_>[[:space:]]*[0-9][0-9]*[[:space:]]*</gamesvr_channel_num_>|<gamesvr_channel_num_>2</gamesvr_channel_num_>|' \
            "$secagent_cfg" >"$tmp"
        if ! cmp -s "$tmp" "$secagent_cfg"; then
            mv "$tmp" "$secagent_cfg"
            rm -f "$neople_dir/secsvr/zergsvr/"*.MMAP
        else
            rm -f "$tmp"
        fi
    fi

    for dir in "$neople_dir/secsvr/zergsvr" "$neople_dir/secsvr/gunnersvr"; do
        changed=0
        if [ -f "$dir/cfg/framework.xml" ]; then
            tmp="$dir/cfg/framework.xml.tmp"
            sed \
                -e 's|<trans_num_>[[:space:]]*[0-9][0-9]*[[:space:]]*</trans_num_>|<trans_num_>16384 </trans_num_>|' \
                -e 's|<task_thread_num_>[[:space:]]*[0-9][0-9]*[[:space:]]*</task_thread_num_>|<task_thread_num_>16 </task_thread_num_>|' \
                "$dir/cfg/framework.xml" >"$tmp"
            if ! cmp -s "$tmp" "$dir/cfg/framework.xml"; then
                mv "$tmp" "$dir/cfg/framework.xml"
                changed=1
            else
                rm -f "$tmp"
            fi
        fi
        if [ -f "$dir/cfg/zergsvrd.xml" ]; then
            tmp="$dir/cfg/zergsvrd.xml.tmp"
            sed \
                -e 's|<recv_pipe_len>[[:space:]]*[0-9][0-9]*[[:space:]]*</recv_pipe_len>|<recv_pipe_len>4194304</recv_pipe_len>|' \
                -e 's|<send_pipe_len>[[:space:]]*[0-9][0-9]*[[:space:]]*</send_pipe_len>|<send_pipe_len>4194304</send_pipe_len>|' \
                -e 's|<error_pipe_len>[[:space:]]*[0-9][0-9]*[[:space:]]*</error_pipe_len>|<error_pipe_len>4194304</error_pipe_len>|' \
                "$dir/cfg/zergsvrd.xml" >"$tmp"
            if ! cmp -s "$tmp" "$dir/cfg/zergsvrd.xml"; then
                mv "$tmp" "$dir/cfg/zergsvrd.xml"
                changed=1
            else
                rm -f "$tmp"
            fi
        fi
        if [ "$changed" -eq 1 ]; then
            rm -f "$dir/"*.MMAP
        fi
    done
}

function install_game_server() {
    log_info "开始安装 Game Server..."

    cd $BASE_DIR
    tar -zxvf Game.tar.gz --no-overwrite-dir --no-same-owner

    # 解包在 /root，移动文件后按实际安装路径恢复 SELinux 标签。
    local lib
    local installed_libs=()
    for lib in ./usr/lib/*; do
        mv "$lib" /usr/lib/
        installed_libs+=("/usr/lib/${lib##*/}")
    done
    mv ./home/* /home
    tune_secsvr_configs "$NEOPLE_DIR"
    if selinuxenabled; then
        restorecon -R "$NEOPLE_DIR" "${installed_libs[@]}"
    fi

    chmod +x ./run
    chmod +x ./run1
    chmod +x ./stop
    chmod +x ./GameRestart

    log_success "Game Server 安装完成"
}

function remove_game_server_install_files() {
    rm -rf $BASE_DIR/home
    rm -rf $BASE_DIR/usr
    rm -rf $BASE_DIR/init_sql

    log_info "Game Server安装文件删除完成"
}

function init_server_group() {
    local server_ip=$1
    local server_group=$2
    local mysql_ip=$3
    local mysql_port=$4

    log_info "开始初始化大区频道..."

    if [ -z "$server_ip" ]; then
        log_error "服务器IP不能为空"
        exit 1
    fi

    if [ -z "$server_group" ]; then
        log_error "大区编号不能为空"
        exit 1
    fi

    if [ -z "$mysql_ip" ]; then
        log_error "MySQL IP不能为空"
        exit 1
    fi

    if [ -z "$mysql_port" ]; then
        log_error "MySQL端口不能为空"
        exit 1
    fi

    if [ "$server_group" -ge 1 ] && [ "$server_group" -le 6 ]; then
        local SERVER_GROUP_NAME_VAR="SERVER_GROUP_NAME_$server_group"
        SERVER_GROUP_NAME=${!SERVER_GROUP_NAME_VAR}
        SERVER_GROUP_DB=$SERVER_GROUP_NAME
        log_success "当前大区编号: $server_group, 大区名称: $SERVER_GROUP_NAME"
    else
        log_error "无效的大区编号: $server_group"
        exit 1
    fi

    # channel_name=大区+频道
    local channel_name="${SERVER_GROUP_NAME}$DEFAULT_CHANNEL_NO"
    cd $NEOPLE_DIR/game
    rm -rf ./cfg/$channel_name.cfg
    cp ./cfg/server.template ./cfg/$channel_name.cfg

    cd $NEOPLE_DIR
    find . -type f \( -name "*.cfg" -o -name "*.tbl" \) -exec sed -i "s/PUBLIC_IP/$server_ip/g" {} +
    find . -type f \( -name "*.cfg" -o -name "*.tbl" \) -exec sed -i "s/SERVER_GROUP_NAME/$SERVER_GROUP_NAME/g" {} +
    find . -type f \( -name "*.cfg" -o -name "*.tbl" \) -exec sed -i "s/SERVER_GROUP/$server_group/g" {} +
    find . -type f \( -name "*.cfg" -o -name "*.tbl" \) -exec sed -i "s/CHANNEL_NO/$DEFAULT_CHANNEL_NO/g" {} +

    find . -type f \( -name "*.cfg" -o -name "*.tbl" \) -exec sed -i "s/MYSQL_IP/$mysql_ip/g" {} +
    find . -type f \( -name "*.cfg" -o -name "*.tbl" \) -exec sed -i "s/MYSQL_PORT/$mysql_port/g" {} +

    log_success "${SERVER_GROUP_NAME} 频道初始化完成"
}

function init_game_database() {
    log_info "开始初始化游戏数据库..."

    local mysql_ip=$1
    local mysql_port=$2
    local mysql_user=$3
    local mysql_password=$4

    # 创建 GM 用户
    local gm_name=$(get_gm_name)
    local gm_password=$(get_gm_password)
    if [ -z "$gm_name" ] || [ -z "$gm_password" ]; then
        gm_name=$(random_string 8)
        gm_password=$(random_string 12)
        save_gm_user $gm_name $gm_password
    fi

    mysql -u"$mysql_user" -p"$mysql_password" -h"$mysql_ip" -P"$mysql_port" <<EOF
grant all privileges on *.* to 'game'@'localhost' identified by "$GAME_PASSWORD";
grant all privileges on *.* to '$gm_name'@'%' identified by "$gm_password";
flush privileges;
EOF

    log_warning "MySQL GM 用户创建完成 - 用户名: $gm_name, 密码: $gm_password"

    mysql -u"$mysql_user" -p"$mysql_password" -h"$mysql_ip" -P"$mysql_port" <<EOF
source $BASE_DIR/init_sql/d_channel.sql
source $BASE_DIR/init_sql/d_guild.sql
source $BASE_DIR/init_sql/d_taiwan.sql
source $BASE_DIR/init_sql/d_taiwan_secu.sql
source $BASE_DIR/init_sql/d_technical_report.sql
source $BASE_DIR/init_sql/taiwan_billing.sql
source $BASE_DIR/init_sql/taiwan_cain.sql
source $BASE_DIR/init_sql/taiwan_cain_2nd.sql
source $BASE_DIR/init_sql/taiwan_cain_auction_cera.sql
source $BASE_DIR/init_sql/taiwan_cain_auction_gold.sql
source $BASE_DIR/init_sql/taiwan_cain_log.sql
source $BASE_DIR/init_sql/taiwan_cain_web.sql
source $BASE_DIR/init_sql/taiwan_game_event.sql
source $BASE_DIR/init_sql/taiwan_login.sql
source $BASE_DIR/init_sql/taiwan_login_play.sql
source $BASE_DIR/init_sql/taiwan_main_web.sql
source $BASE_DIR/init_sql/taiwan_mng_manager.sql
source $BASE_DIR/init_sql/taiwan_prod.sql
source $BASE_DIR/init_sql/taiwan_pvp.sql
source $BASE_DIR/init_sql/taiwan_se_event.sql
source $BASE_DIR/init_sql/clean.sql

-- 设置数据库连接配置
update d_taiwan.db_connect set db_ip="$mysql_ip", db_port="$mysql_port", db_passwd="$DEC_GAME_PASSWORD";

-- 自动尊10
-- alter table taiwan_cain.pvp_result modify column pvp_grade int(11) not null default 29;

-- 解除创建角色数量限制
use d_taiwan;
drop trigger if exists update_limit_create_character;

delimiter $

create trigger update_limit_create_character
before update on limit_create_character
for each row
begin
    if new.count = 2 then
        set new.count = 0;
    end if;
end
$

delimiter ;

-- 修复晶体契约重新登陆后消失
use taiwan_cain;
create table cube_premium (
    charac_no int,
    selected int,
    cube_type int
);
EOF

    log_success "大区数据库初始化完成"
}

function clean_log_files() {
    cd $NEOPLE_DIR
    find . -type f \( \
        -name '*.log' \
        -o -name '*.core' \
        -o -name '*.error' \
        -o -name '*.debug' \
        -o -name '*.cri' \
        -o -name '*.init' \
        -o -name '*.money' \
        -o -name '*.history' \
        -o -name '*.snap' \
        \) -print -exec rm -f {} \;

    log_success "日志文件清理完成"
}

function backup_database() {
    # 跳过系统数据库
    local databases=$(mysql -u root -p$ROOT_PASSWORD -N -e "
        select group_concat(schema_name separator ' ')
        FROM information_schema.schemata
        WHERE schema_name NOT IN (
            'information_schema',
            'mysql',
            'performance_schema',
            'sys',
            'test'
        );
    ")

    log_warning "需要备份的数据库: $databases"

    mysqldump -uroot -p$ROOT_PASSWORD \
        --databases $databases \
        >/root/dof_bakup.sql

    log_success "数据库备份完成"
}

function restore_database() {
    if [ ! -f "${BASE_DIR}/dof_bakup.sql" ]; then
        log_error "dof_bakup.sql未找到在 ${BASE_DIR} 目录下"
        exit 1
    fi

    mysql -uroot -p$ROOT_PASSWORD <"${BASE_DIR}/dof_bakup.sql"
    log_success "数据库恢复完成"
}

function change_server_ip() {
    local server_ip=""
    read -p "输入新的服务器IP: " server_ip

    if [ -z "$server_ip" ]; then
        log_error "服务器IP不能为空"
        exit 1
    fi

    if ! is_valid_ip "$server_ip"; then
        log_error "服务器IP格式不正确，请输入有效的IPv4地址"
        exit 1
    fi

    if [ ! -f "$NEOPLE_DIR/channel/cfg/channel.cfg" ]; then
        log_error "$NEOPLE_DIR/channel/cfg/channel.cfg 不存在，请先安装服务端"
        exit 1
    fi

    if ! ls "$NEOPLE_DIR/game/cfg"/*.cfg >/dev/null 2>&1; then
        log_error "$NEOPLE_DIR/game/cfg/*.cfg 不存在，请先安装服务端"
        exit 1
    fi

    sed -i "s/^this_ip[[:space:]]*=.*/this_ip = $server_ip/" "$NEOPLE_DIR/channel/cfg/channel.cfg"

    for cfg_file in "$NEOPLE_DIR/game/cfg"/*.cfg; do
        sed -i "s/^ip[[:space:]]*=.*/ip = $server_ip/" "$cfg_file"
        sed -i "s/^relay_ip[[:space:]]*=.*/relay_ip = $server_ip/" "$cfg_file"
        sed -i "s/^stun_ip[[:space:]]*=.*/stun_ip= $server_ip/" "$cfg_file"
    done

    log_success "服务器 IP 已更换为: $server_ip"
}

# 联网安装每次刷新清单，同一次安装中的所有包都按这份清单校验。
function verify_asset() {
    local name="$1" path="$2" expected actual
    [ -f "$path" ] || return 1
    if [ "$name" = SHA256SUMS ]; then
        awk 'NF != 2 || length($1) != 64 || $1 !~ /^[0-9a-f]+$/ {exit 1}
             {count[$2]++}
             END {if (NR != 3 || count["dof.sh"] != 1 || count["Game.tar.gz"] != 1 ||
                      count["MySQL.tar.gz"] != 1) exit 1}' "$path"
        return
    fi
    expected=$(awk -v name="$name" '$2 == name {print $1}' "$BASE_DIR/SHA256SUMS") || return 1
    actual=$(sha256sum < "$path") || return 1
    [ "${actual%% *}" = "$expected" ]
}

function download_asset() {
    local name="$1" path="$BASE_DIR/$1" tmp
    tmp=$(mktemp "$path.XXXXXX") || return 1
    log_info "从 GitHub 最新 Release 下载并校验 $name ..."
    if wget --timeout=30 --tries=2 -O "$tmp" "$RELEASE_DOWNLOAD_BASE/$name" &&
        verify_asset "$name" "$tmp" && mv -f "$tmp" "$path"; then
        return 0
    fi
    rm -f "$tmp"
    log_error "$name 下载或校验失败，请检查网络后重试"
    return 1
}

function download_files() {
    local name
    if [ "$LOCAL_INSTALL" -eq 1 ]; then
        if ! verify_asset SHA256SUMS "$BASE_DIR/SHA256SUMS" || ! verify_asset dof.sh "$INSTALLER_PATH"; then
            log_error "本地校验清单缺失、格式错误或与 dof.sh 不匹配"
            return 1
        fi
    else
        download_asset SHA256SUMS || return 1
    fi

    for name in "$@"; do
        verify_asset "$name" "$BASE_DIR/$name" && continue
        if [ "$LOCAL_INSTALL" -eq 1 ]; then
            log_error "本地 $name 缺失或 SHA256 校验失败"
            return 1
        fi
        download_asset "$name" || return 1
    done
}

function prepare_dof() {
    if [ -f $PREPARE_DOF_FILE ]; then
        return
    fi

    clear
    log_error "=============准备安装环境,按任意键继续=============="
    read -n 1 -s -r

    check_system
    check_disk_space
    check_root_user
    check_current_dir

    create_swap
    install_yum_dependency
    download_files MySQL.tar.gz Game.tar.gz || return 1

    touch $PREPARE_DOF_FILE
    log_error "==========DOF安装环境初始化成功,按任意键重启=========="
    read -n 1 -s -r
    reboot
}

function install_all() {
    reinstall_database
    reinstall_game_server
}

function reinstall_game_server() {
    local server_ip=""
    read -p "输入服务器IP: " server_ip
    if [ -z "$server_ip" ]; then
        log_error "服务器IP不能为空"
        exit 1
    fi

    if ! is_valid_ip "$server_ip"; then
        log_error "服务器IP格式不正确，请输入有效的IPv4地址"
        exit 1
    fi

    remove_game_server
    install_game_server
    init_server_group "$server_ip" "$DEFAULT_SERVER_GROUP" "$DEFAULT_MYSQL_IP" "$DEFAULT_MYSQL_PORT"
    init_game_database "$DEFAULT_MYSQL_IP" "$DEFAULT_MYSQL_PORT" "root" "$ROOT_PASSWORD"

    remove_game_server_install_files

    log_success "Game Server 安装完成"
    log_warning "请及时修改 run 脚本, 避免 dp2 或者 frida 挂载失败"
    log_warning "请及时修改 run 脚本, 避免 dp2 或者 frida 挂载失败"
    log_warning "请及时修改 run 脚本, 避免 dp2 或者 frida 挂载失败"
}

function reinstall_database() {
    remove_mysql
    install_mysql
    init_database

    remove_database_install_files
}

function echo_banner() {
    clear
    log_error "
██████╗  ██████╗ ███████╗
██╔══██╗██╔═══██╗██╔════╝
██║  ██║██║   ██║█████╗  
██║  ██║██║   ██║██╔══╝  
██████╔╝╚██████╔╝██║     
╚═════╝  ╚═════╝ ╚═╝     by https://github.com/weiguangchao
"
}

function echo_menu() {
    log_warning "————————————服务端搭建————————————"
    log_success "1) 一键搭建(2,3)"
    log_success "2) 安装服务端"
    log_success "3) 安装数据库"
    log_info "以上命令均可重复执行, 多次可重装"
    log_warning "———————————————其他———————————————"
    log_success "4) 更换服务器 IP"
    log_success "5) 备份数据库"
    log_success "6) 恢复数据库"
    log_success "7) 清理日志文件"
    log_warning "——————————————————————————————————"
    log_success "0) 退出脚本"
    log_warning "——————————————————————————————————"
    if [ -f $GM_USER_FILE ]; then
        log_success "GM 用户名: $(get_gm_name) 密码: $(get_gm_password)"
    fi
}

function read_menu_command() {
    read -p "请输入数字 [0-7]:" num
    case "${num}" in
    1)
        download_files MySQL.tar.gz Game.tar.gz || return 1
        install_all
        ;;
    2)
        download_files Game.tar.gz || return 1
        reinstall_game_server
        ;;
    3)
        download_files MySQL.tar.gz || return 1
        reinstall_database
        ;;
    4)
        change_server_ip
        ;;
    5)
        backup_database
        ;;
    6)
        log_error "将备份文件(dof_bakup.sql)放到 $BASE_DIR 目录下, 按任意键继续..."
        read -n 1 -s -r
        restore_database
        ;;
    7)
        clean_log_files
        ;;
    *)
        exit 1
        ;;
    esac
}

function main() {
    if [ "$#" -eq 1 ] && [ "$1" = --local ]; then
        LOCAL_INSTALL=1
    elif [ "$#" -ne 0 ]; then
        log_error "用法: ./dof.sh [--local]"
        return 1
    fi
    prepare_dof
    echo_banner
    echo_menu
    read_menu_command
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    main "$@"
fi
