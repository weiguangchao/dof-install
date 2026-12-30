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
# 主库地址，存放账号、频道、公会等全服共用的数据
MYSQL_IP="$DEFAULT_MYSQL_IP"
# 大区库不在主库上的大区，格式为“大区编号:IP”，多个用空格分隔
SERVER_GROUP_MYSQL_IPS=""
# 入口(channel、bridge、coserver)地址，与大区同机时为本机
DEFAULT_BRIDGE_IP="127.0.0.1"
BRIDGE_IP="$DEFAULT_BRIDGE_IP"
MYSQL_MAX_CONNECTIONS=500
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
# 本机的部署方式 standalone 或 distributed，两者不能混装
DEPLOY_MODE_FILE="$BASE_DIR/deploy_mode"
# 服务端使用的主库、大区库和入口地址，由安装服务端时写入
MYSQL_IP_FILE="$BASE_DIR/mysql_ip"
SERVER_GROUP_MYSQL_IP_FILE="$BASE_DIR/server_group_mysql_ip"
BRIDGE_IP_FILE="$BASE_DIR/bridge_ip"

NEOPLE_DIR="/home/neople"
# 已部署的频道清单，每行为“大区名 频道进程名”，由安装脚本生成，启动脚本按此拉起大区和频道
SERVER_GROUPS_FILE="$NEOPLE_DIR/server_groups"
# 默认大区 希洛克
DEFAULT_SERVER_GROUP=3
# 默认频道
DEFAULT_CHANNEL=11

# 命令行安装参数，由 parse_install_args 解析，未指定部署方式时进入菜单
INSTALL_MODE=""
INSTALL_ROLES=""
INSTALL_SERVER_IP=""
# 频道以“大区编号:大区名:两位频道号”表示，如 3:siroco:11
INSTALL_CHANNELS=""
INSTALL_ALLOW_IPS=""
RESET_DB=0

# 大区对应名称
# 1 : 卡恩, 2 :狄瑞吉, 3 : 希洛克, 4 : 普雷prey, 5 : 凱西亞斯casillas, 6 : 赫爾德hilder , 99 : first server first , 98 : 開發server
SERVER_GROUP_NAME_1="cain"
SERVER_GROUP_NAME_2="diregie"
SERVER_GROUP_NAME_3="siroco"
SERVER_GROUP_NAME_4="prey"
SERVER_GROUP_NAME_5="casillas"
SERVER_GROUP_NAME_6="hilder"
SERVER_GROUP_LABEL_1="卡恩"
SERVER_GROUP_LABEL_2="狄瑞吉"
SERVER_GROUP_LABEL_3="希洛克"
SERVER_GROUP_LABEL_4="普雷"
SERVER_GROUP_LABEL_5="凯西亚斯"
SERVER_GROUP_LABEL_6="赫尔德"

# 每个大区独立运行一份的服务，其余服务由所有大区共用
SERVER_GROUP_SERVICES=(relay auction point dbmw_mnt dbmw_stat dbmw_guild guild monitor statics)
# 每个大区独立的数据库，init_sql 中以希洛克的库为模板，其余数据库由所有大区共用
SERVER_GROUP_DATABASES=(
    taiwan_siroco
    taiwan_siroco_2nd
    taiwan_siroco_auction_cera
    taiwan_siroco_auction_gold
    taiwan_siroco_billing
    taiwan_siroco_log
    taiwan_siroco_web
)
SHARED_DATABASES=(
    d_channel
    d_guild
    d_taiwan
    d_taiwan_secu
    d_technical_report
    taiwan_game_event
    taiwan_login
    taiwan_login_play
    taiwan_main_web
    taiwan_mng_manager
    taiwan_prod
    taiwan_pvp
    taiwan_se_event
)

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

    (umask 077 && printf '%s:%s\n' "$gm_name" "$gm_password" >"$GM_USER_FILE")
    chmod 600 "$GM_USER_FILE"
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
    # 内存 < 4GB
    local swap_size=$((6 * 1024))
    local vm_swappiness=100

    # 内存 > 4GB
    if [ $memory -ge $((4 * 1024)) ]; then
        swap_size=$((4 * 1024))
        vm_swappiness=75
    fi

    # 内存 > 6GB, 只在内存耗尽时缓冲, 避免频道被系统杀掉
    if [ $memory -ge $((6 * 1024)) ]; then
        vm_swappiness=10
    fi

    log_info "创建swap文件$SWAP_FILE, 大小$(format_size "$swap_size")..."

    if [ -t 1 ]; then
        dd if=/dev/zero of=$SWAP_FILE bs=1M count=$swap_size status=progress
    else
        dd if=/dev/zero of=$SWAP_FILE bs=1M count=$swap_size status=none
    fi
    chmod 600 $SWAP_FILE
    mkswap $SWAP_FILE
    swapon $SWAP_FILE

    sed -i "$SWAP_FILE swap swap/d" /etc/fstab
    sed -i '/vm.swappiness/d' /etc/sysctl.conf

    echo "$SWAP_FILE swap swap defaults 0 0" >>/etc/fstab
    echo "vm.swappiness=$vm_swappiness" >>/etc/sysctl.conf

    sysctl -q -p
    log_success "swap设置完成, 当前$(sysctl vm.swappiness), swap容量: $(free -h | awk '/^Swap:/{print $2}')"
}

function remove_mysql() {
    local had_mysql=0
    if [ -d "$MYSQL_DIR" ] || rpm -q mysql-community-server >/dev/null 2>&1; then
        had_mysql=1
    fi

    systemctl disable mysqld >/dev/null 2>&1 || true
    systemctl stop mysqld >/dev/null 2>&1 || true

    chkconfig mysql off >/dev/null 2>&1 || true
    service mysql stop >/dev/null 2>&1 || true

    if [ "$had_mysql" -eq 1 ]; then
        log_info "MySQL服务已停止"
    fi

    rpm -qa | grep mariadb | xargs -r rpm -e --nodeps || true
    rpm -qa | grep MariaDB | xargs -r rpm -e --nodeps || true
    rpm -qa | grep mysql | xargs -r rpm -e --nodeps || true
    rpm -qa | grep MySQL | xargs -r rpm -e --nodeps || true

    rm -rf /etc/my.cnf
    rm -rf "$MYSQL_DIR"

    userdel -f mysql >/dev/null 2>&1 || true
    groupdel -f mysql >/dev/null 2>&1 || true

    if [ "$had_mysql" -eq 1 ]; then
        log_success "MySQL卸载完成"
    fi
}

function install_mysql_client() {
    cd $BASE_DIR
    tar -zxf MySQL.tar.gz --no-overwrite-dir --no-same-owner

    rpm -ivh --nosignature mysql-community-common-5.7.44-1.el7.x86_64.rpm
    rpm -ivh --nosignature mysql-community-libs-5.7.44-1.el7.x86_64.rpm
    rpm -ivh --nosignature mysql-community-libs-compat-5.7.44-1.el7.x86_64.rpm
    rpm -ivh --nosignature mysql-community-client-5.7.44-1.el7.x86_64.rpm
}

function install_mysql() {
    log_info "开始安装MySQL..."
    install_mysql_client
    rpm -ivh --nosignature mysql-community-server-5.7.44-1.el7.x86_64.rpm

    log_success "MySQL安装完成"
}

# 数据库在另一台服务器时，导入数据和补齐拍卖行分表仍需要本机有 mysql 客户端
function ensure_mysql_client() {
    ! command -v mysql >/dev/null 2>&1 || return 0

    log_info "开始安装 MySQL 客户端..."
    download_files MySQL.tar.gz || return 1
    # 系统自带的 mariadb-libs 与 MySQL 客户端库冲突
    rpm -qa | grep -i mariadb | xargs -r rpm -e --nodeps || true
    install_mysql_client
    remove_database_install_files
    rm -f "$BASE_DIR/my.cnf"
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
    MYSQL_PWD="" mysql -uroot <<EOF
alter user 'root'@'localhost' identified by '$ROOT_PASSWORD';
flush privileges;
EOF

    log_warning "MySQL 初始化完成 - 用户名: root, 密码: $ROOT_PASSWORD"
}

function remove_game_server() {
    local had_game=0
    if [ -d "$NEOPLE_DIR" ] || [ -f "$BASE_DIR/run" ]; then
        had_game=1
    fi

    rm -rf $NEOPLE_DIR
    rm -rf $BASE_DIR/run
    rm -rf $BASE_DIR/run1
    rm -rf $BASE_DIR/run-entry
    rm -rf $BASE_DIR/run-region
    rm -rf $BASE_DIR/stop
    rm -rf $BASE_DIR/restart
    rm -rf $BASE_DIR/GameRestart

    if [ "$had_game" -eq 1 ]; then
        log_info "Game Server卸载完成"
    fi
}

function tune_secsvr_configs() {
    local neople_dir="${1:-$NEOPLE_DIR}"
    # 每个 df_game_r 占用一个共享内存通道，至少保留 2 个
    local channel_num="${2:-2}"
    [ "$channel_num" -ge 2 ] || channel_num=2
    local secagent_cfg="$neople_dir/secsvr/zergsvr/cfg/secagent_config.xml"
    local dir tmp changed

    if [ -f "$secagent_cfg" ]; then
        tmp="${secagent_cfg}.tmp"
        sed \
            -e 's|<table_node_num_>[[:space:]]*[0-9][0-9]*[[:space:]]*</table_node_num_>|<table_node_num_>10000</table_node_num_>|' \
            -e 's|<gamesvr_channel_num_>[[:space:]]*[0-9][0-9]*[[:space:]]*</gamesvr_channel_num_>|<gamesvr_channel_num_>'"$channel_num"'</gamesvr_channel_num_>|' \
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

# 按部署角色保留对应的启动与重启脚本，移除本机用不到的脚本
function install_runtime_scripts() {
    local profile="${1:-standalone}"
    local dir="${2:-$BASE_DIR}"

    case "$profile" in
    standalone)
        rm -f "$dir/run-entry" "$dir/run-region"
        chmod +x "$dir/run" "$dir/run1" "$dir/stop" "$dir/restart"
        ;;
    entry_region)
        rm -f "$dir/run-entry" "$dir/run-region" "$dir/run1"
        chmod +x "$dir/run" "$dir/stop" "$dir/restart"
        ;;
    entry)
        mv -f "$dir/run-entry" "$dir/run"
        rm -f "$dir/run-region" "$dir/run1" "$dir/restart"
        chmod +x "$dir/run" "$dir/stop"
        ;;
    region)
        mv -f "$dir/run-region" "$dir/run"
        rm -f "$dir/run-entry" "$dir/run1"
        chmod +x "$dir/run" "$dir/stop" "$dir/restart"
        ;;
    *)
        log_error "未知的启动脚本角色: $profile" >&2
        return 1
        ;;
    esac
}

function install_game_server() {
    local channel_num=$1
    local profile="${2:-standalone}"

    log_info "开始安装 Game Server..."

    cd $BASE_DIR
    tar -zxf Game.tar.gz --no-overwrite-dir --no-same-owner

    # 解包在 /root，移动文件后按实际安装路径恢复 SELinux 标签。
    local lib
    local installed_libs=()
    for lib in ./usr/lib/*; do
        mv "$lib" /usr/lib/
        installed_libs+=("/usr/lib/${lib##*/}")
    done
    mv ./home/* /home
    tune_secsvr_configs "$NEOPLE_DIR" "$channel_num"
    if selinuxenabled; then
        restorecon "${installed_libs[@]}"
    fi

    install_runtime_scripts "$profile" "$BASE_DIR"

    log_info "Game Server 文件解压完成"
}

function remove_game_server_install_files() {
    rm -rf $BASE_DIR/home
    rm -rf $BASE_DIR/usr
    rm -rf $BASE_DIR/init_sql
    rm -f $BASE_DIR/run-entry $BASE_DIR/run-region

    log_info "Game Server安装文件删除完成"
}

function get_server_group_name() {
    local name_var="SERVER_GROUP_NAME_$1"
    echo "${!name_var:-}"
}

function get_server_group_label() {
    local label_var="SERVER_GROUP_LABEL_$1"
    echo "${!label_var:-}"
}

# 将用户输入的大区编号（空格或逗号分隔）去重并升序输出，留空时使用默认大区
function parse_server_groups() {
    local group selected=" "
    for group in ${1//[,，]/ }; do
        if ! [[ "$group" =~ ^[1-6]$ ]]; then
            log_error "无效的大区编号: $group" >&2
            return 1
        fi
        selected+="$group "
    done
    [ "$selected" != " " ] || selected=" $DEFAULT_SERVER_GROUP "

    local result=()
    for group in 1 2 3 4 5 6; do
        [[ "$selected" != *" $group "* ]] || result+=("$group")
    done
    echo "${result[*]}"
}

# 大区可开启的频道，取自 d_channel.ch_server_data，决斗场频道 52~56 只有希洛克有定义
function is_valid_channel() {
    local group=$1 channel=$2
    [ "$channel" -eq 1 ] || [ "$channel" -eq 6 ] || [ "$channel" -eq 7 ] ||
        { [ "$channel" -ge 11 ] && [ "$channel" -le 39 ]; } ||
        { [ "$group" -eq 3 ] && [ "$channel" -ge 52 ] && [ "$channel" -le 56 ]; }
}

# 将频道输入（空格或逗号分隔，支持 11-15 形式的范围）去重并升序输出，留空时使用默认频道
# 范围内未定义的频道会跳过，单独指定未定义的频道则报错
function parse_channels() {
    local group=$1 item channel first last selected=" "
    for item in ${2//[,，]/ }; do
        if [[ "$item" =~ ^0*([0-9]{1,2})$ ]]; then
            first=${BASH_REMATCH[1]}
            last=$first
        elif [[ "$item" =~ ^0*([0-9]{1,2})-0*([0-9]{1,2})$ ]]; then
            first=${BASH_REMATCH[1]}
            last=${BASH_REMATCH[2]}
        else
            log_error "无效的频道: $item" >&2
            return 1
        fi

        local matched=0
        for ((channel = 10#$first; channel <= 10#$last; channel++)); do
            if is_valid_channel "$group" "$channel"; then
                selected+="$channel "
                matched=1
            fi
        done
        if [ "$matched" -eq 0 ]; then
            log_error "大区 $group 没有频道: $item" >&2
            return 1
        fi
    done
    [ "$selected" != " " ] || selected=" $DEFAULT_CHANNEL "
    if [[ "$selected" =~ \ 5[2-6]\  ]] && ! [[ "$selected" =~ \ (1[1-9]|[23][0-9])\  ]]; then
        log_error "决斗场要从普通频道进入, 请至少再开启一个 11~39 频道" >&2
        return 1
    fi

    local result=()
    for ((channel = 1; channel <= 56; channel++)); do
        [[ "$selected" != *" $channel "* ]] || result+=("$channel")
    done
    echo "${result[*]}"
}

# 渲染配置，频道以“大区编号:大区名:两位频道号”表示，如 3:siroco:11
# 含 CHANNEL_NO 的行按频道各展开一行，其余含 SERVER_GROUP 的行按大区各展开一行
function render_server_config() {
    local file=$1 server_ip=$2 mysql_ip=$3 mysql_port=$4 channels=$5 group_mysql_ip=${6:-$3}

    # 部分 .tbl 含非 UTF-8 注释，按字节处理
    LC_ALL=C awk -v channels="$channels" -v server_ip="$server_ip" -v mysql_ip="$mysql_ip" \
        -v group_mysql_ip="$group_mysql_ip" -v bridge_ip="$BRIDGE_IP" -v mysql_port="$mysql_port" '
        BEGIN {
            count = split(channels, list, " ")
            for (i = 1; i <= count; i++) {
                split(list[i], part, ":")
                group[i] = part[1]
                name[i] = part[2]
                channel[i] = part[3]
            }
        }
        {
            gsub(/PUBLIC_IP/, server_ip)
            # GROUP_MYSQL_IP 须先于 MYSQL_IP 替换
            gsub(/GROUP_MYSQL_IP/, group_mysql_ip)
            gsub(/MYSQL_IP/, mysql_ip)
            gsub(/BRIDGE_IP/, bridge_ip)
            gsub(/MYSQL_PORT/, mysql_port)
        }
        /CHANNEL_NO|SERVER_GROUP/ {
            by_channel = /CHANNEL_NO/
            split("", seen)
            for (i = 1; i <= count; i++) {
                if (!by_channel && seen[group[i]]++) {
                    continue
                }
                line = $0
                # SERVER_GROUP_NAME 须先于 SERVER_GROUP 替换
                gsub(/SERVER_GROUP_NAME/, name[i], line)
                gsub(/SERVER_GROUP/, group[i], line)
                gsub(/CHANNEL_NO/, channel[i], line)
                print line
            }
            next
        }
        { print }' "$file" >"$file.tmp"
    cat "$file.tmp" >"$file"
    rm -f "$file.tmp"
}

# 从频道列表中取出不重复的大区编号
function get_channel_groups() {
    tr ' ' '\n' <<<"$1" | awk -F: 'NF && !seen[$1]++ {print $1}'
}

function init_server_groups() {
    local server_ip=$1
    local channels=$2
    local mysql_ip=$3
    local mysql_port=$4
    local group name channel process group_channels service file

    log_info "开始初始化大区频道..."

    if [ -z "$server_ip" ]; then
        log_error "服务器IP不能为空"
        exit 1
    fi

    if [ -z "$channels" ]; then
        log_error "频道不能为空"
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

    : >"$SERVER_GROUPS_FILE"
    for group in $(get_channel_groups "$channels"); do
        name=$(get_server_group_name "$group")
        group_channels=""

        rm -rf "${NEOPLE_DIR:?}/$name"
        mkdir -p "$NEOPLE_DIR/$name"
        for service in "${SERVER_GROUP_SERVICES[@]}"; do
            cp -a "$NEOPLE_DIR/$service" "$NEOPLE_DIR/$name/$service"
        done

        for channel in $channels; do
            [ "${channel%%:*}" = "$group" ] || continue
            group_channels+="$channel "
            # 频道进程名=大区+两位频道号
            process="${name}${channel##*:}"
            file="$NEOPLE_DIR/game/cfg/$process.cfg"
            cp "$NEOPLE_DIR/game/cfg/server.template" "$file"
            render_server_config "$file" "$server_ip" "$mysql_ip" "$mysql_port" "$channel"
            echo "$name $process" >>"$SERVER_GROUPS_FILE"
        done

        file="$NEOPLE_DIR/game/cfg/db_info_$name.cfg"
        cp "$NEOPLE_DIR/game/cfg/db_info.template" "$file"
        while IFS= read -r file; do
            render_server_config "$file" "$server_ip" "$mysql_ip" "$mysql_port" "$group_channels" \
                "$(get_server_group_mysql_ip "$group")"
        done < <(echo "$file"
            find "$NEOPLE_DIR/$name" -type f \( -name "*.cfg" -o -name "*.tbl" \))

        log_success "大区初始化完成: $group ($name), 频道:$(awk -v name="$name" '$1 == name {printf " %s", $2}' "$SERVER_GROUPS_FILE")"
    done

    # 各大区已持有自己的副本，清掉模板避免误改误启动
    for service in "${SERVER_GROUP_SERVICES[@]}"; do
        rm -rf "${NEOPLE_DIR:?}/$service"
    done

    for service in bridge channel community coserver manager stun; do
        # 入口在另一台服务器时本机不保留，启动脚本据此跳过
        if [ "$BRIDGE_IP" != "$DEFAULT_BRIDGE_IP" ] && [[ "$service" =~ ^(bridge|channel|coserver)$ ]]; then
            rm -rf "${NEOPLE_DIR:?}/$service"
            continue
        fi
        while IFS= read -r file; do
            render_server_config "$file" "$server_ip" "$mysql_ip" "$mysql_port" "$channels"
        done < <(find "$NEOPLE_DIR/$service" -type f \( -name "*.cfg" -o -name "*.tbl" \))
    done
}

# 只保留入口服务，大区部署在其他服务器
function init_entry_server() {
    local server_ip=$1 path file

    for path in "$NEOPLE_DIR"/*; do
        case "${path##*/}" in
        bridge | channel | coserver) ;;
        *) rm -rf "$path" ;;
        esac
    done
    while IFS= read -r file; do
        render_server_config "$file" "$server_ip" "$MYSQL_IP" "$DEFAULT_MYSQL_PORT" ""
    done < <(find "$NEOPLE_DIR/bridge" "$NEOPLE_DIR/channel" "$NEOPLE_DIR/coserver" -type f \( -name "*.cfg" -o -name "*.tbl" \))
    echo "# 本机只运行入口(channel、bridge、coserver)，大区在其他服务器" >"$SERVER_GROUPS_FILE"
    log_success "入口初始化完成"
}

# 在指定的数据库上执行后续命令，run_mysql 等函数均按 MYSQL_IP 连接
function on_mysql() {
    local MYSQL_IP=$1
    shift
    "$@"
}

# 大区库地址，未单独指定时与主库相同
function get_server_group_mysql_ip() {
    local item
    for item in $SERVER_GROUP_MYSQL_IPS; do
        if [ "${item%%:*}" = "$1" ]; then
            echo "${item#*:}"
            return 0
        fi
    done
    echo "$MYSQL_IP"
}

function run_mysql() {
    # 只装客户端的机器没有 /etc/my.cnf，须显式指定字符集，否则导入的中文会乱码
    MYSQL_PWD="$ROOT_PASSWORD" mysql -uroot -h"$MYSQL_IP" -P"$DEFAULT_MYSQL_PORT" \
        --default-character-set=utf8 --connect-timeout=10 "$@"
}

function run_mysqldump() {
    MYSQL_PWD="$ROOT_PASSWORD" mysqldump -uroot -h"$MYSQL_IP" -P"$DEFAULT_MYSQL_PORT" "$@"
}

function is_remote_mysql() {
    [ "$MYSQL_IP" != "$DEFAULT_MYSQL_IP" ]
}

function save_server_addresses() {
    local item
    echo "$MYSQL_IP" >"$MYSQL_IP_FILE"
    echo "$BRIDGE_IP" >"$BRIDGE_IP_FILE"
    for item in $SERVER_GROUP_MYSQL_IPS; do
        echo "$(get_server_group_name "${item%%:*}") ${item#*:}"
    done >"$SERVER_GROUP_MYSQL_IP_FILE"
}

# 确认 MYSQL_IP 可以连接，须在卸载旧服务端之前执行
function check_mysql_server() {
    if is_remote_mysql; then
        ensure_mysql_client || return 1
    fi
    if run_mysql -e "select 1" >/dev/null; then
        return 0
    fi

    if is_remote_mysql; then
        log_error "无法连接数据库 $MYSQL_IP:$DEFAULT_MYSQL_PORT, 请先在该服务器上执行 ./dof.sh -m distributed -r db --allow 本机内网IP, 并确认防火墙或安全组已放行"
    else
        log_error "无法连接本机数据库, 请先安装数据库或确认 mysqld 已启动"
    fi
    return 1
}

# 在数据库服务器上执行，只对指定的服务端 IP 开放连接
function allow_game_server() {
    local game_ip=$1
    local MYSQL_IP=$DEFAULT_MYSQL_IP

    run_mysql <<EOF
grant all privileges on *.* to 'root'@'$game_ip' identified by "$ROOT_PASSWORD" with grant option;
grant all privileges on *.* to 'game'@'$game_ip' identified by "$GAME_PASSWORD";
flush privileges;
EOF

    if systemctl is-active --quiet firewalld; then
        local rule="rule family=ipv4 source address=$game_ip port port=$DEFAULT_MYSQL_PORT protocol=tcp accept"
        firewall-cmd --add-rich-rule="$rule"
        firewall-cmd --permanent --add-rich-rule="$rule"
    fi

    log_success "已允许服务端 $game_ip 连接本机数据库"
    log_warning "云服务器还需在安全组中仅对 $game_ip 放行 TCP $DEFAULT_MYSQL_PORT, 不要对公网开放"
}

function database_exists() {
    [ -n "$(run_mysql -N -e "select 1 from information_schema.schemata where schema_name = '$1'")" ]
}

# 大区库名由模板库名替换得到，如 taiwan_siroco_2nd -> taiwan_cain_2nd
function get_server_group_database() {
    echo "${1/taiwan_siroco/taiwan_$2}"
}

# 输出初始化 SQL 及该库对应的清理语句，第二个参数为大区名，共用库留空
function render_database_sql() {
    local template=$1 name=${2:-siroco}

    # 清理语句必须跟随建库执行，否则会清空已有玩家数据
    {
        cat "$BASE_DIR/init_sql/$template.sql"
        echo
        awk -v prefix="$template." 'index($3, prefix) == 1' "$BASE_DIR/init_sql/clean.sql"
    } | sed -e "s/taiwan_siroco/taiwan_$name/g"
}

# 仅在数据库不存在时导入，重复执行不影响已有数据
function import_database() {
    local template=$1 name=$2
    local database=$template sql_file
    [ -z "$name" ] || database=$(get_server_group_database "$template" "$name")

    if database_exists "$database"; then
        log_info "数据库 $database 已存在, 保留原有数据"
        return 0
    fi

    sql_file=$(mktemp)
    render_database_sql "$template" "$name" >"$sql_file"
    if ! run_mysql <"$sql_file"; then
        rm -f "$sql_file"
        run_mysql -e "drop database if exists \`$database\`"
        log_error "数据库 $database 导入失败"
        return 1
    fi
    rm -f "$sql_file"
    log_success "数据库 $database 导入完成"
}

# 生成大区的数据库路由，并为初始数据中缺少的大区补齐频道、GeoIP、功能开关与登录状态表
function render_server_group_sql() {
    local mysql_ip=$1 mysql_port=$2 server_groups=$3
    local group name group_ip

    for group in $server_groups; do
        name=$(get_server_group_name "$group")
        if [ "$group" -ne 1 ]; then
            cat <<EOF
delete from d_taiwan.db_connect where db_server_group = $group;
insert into d_taiwan.db_connect
select ($group - 1) * 15 + no, host_name, $group, db_type, db_name,
       db_ip, db_port, db_userid, db_passwd, comments
from d_taiwan.db_connect where db_server_group = 1;
EOF
        fi
        if [ "$group" -gt 3 ]; then
            cat <<EOF
insert into d_channel.ch_server_data
    (server_id, is_use, channel_number, channel_name, channel_kind, kind_name, exp_rate,
     exp_1, exp_2, exp_3, exp_4, exp_5, exp_6, exp_7, exp_8, exp_9, exp_10)
select $group, is_use, channel_number, channel_name, channel_kind, kind_name, exp_rate,
       exp_1, exp_2, exp_3, exp_4, exp_5, exp_6, exp_7, exp_8, exp_9, exp_10
from d_channel.ch_server_data
where server_id = 3 and channel_number < 52
  and not exists (select 1 from d_channel.ch_server_data t where t.server_id = $group);
insert into d_taiwan.geo_allow_country (server_group, country_code, reg_date)
select $group, country_code, reg_date from d_taiwan.geo_allow_country
where server_group = 3
  and not exists (select 1 from d_taiwan.geo_allow_country t where t.server_group = $group);
insert into d_taiwan.dnf_restrict_state
    (server_group, category, restrict_code, restrict_value, mod_date, reg_date)
select $group, category, restrict_code, restrict_value, mod_date, reg_date from d_taiwan.dnf_restrict_state
where server_group = 3
  and not exists (select 1 from d_taiwan.dnf_restrict_state t where t.server_group = $group);
-- 登录状态按大区分表
create table if not exists taiwan_login.login_account_$group like taiwan_login.login_account_3;
-- 安装包自带的频道表版本为 59 且只含大区 1~3，版本不同 df_channel_r 才会重新拉取
update d_channel.ch_script_version set script_version = '60' where script_version = '59';
EOF
        fi
        if [ "$group" -ne 3 ]; then
            # df_game_r 只对大区 3 免除 GeoIP 检查，内网 IP 查不到国家，需放行空国家码，否则进频道即断线
            cat <<EOF
insert ignore into d_taiwan.geo_allow_country (server_group, country_code, reg_date) values ($group, '', now());
EOF
        fi
        # 只改本次部署的大区，其他大区的路由由各自所在的服务器写入
        group_ip=$(get_server_group_mysql_ip "$group")
        cat <<EOF
update d_taiwan.db_connect
set db_ip = '$mysql_ip', db_port = '$mysql_port', db_passwd = '$DEC_GAME_PASSWORD'
where db_server_group = $group;
update d_taiwan.db_connect
set db_ip = '$group_ip',
    db_name = elt(field(db_type, 2, 3, 4, 5, 12, 14), 'taiwan_$name', 'taiwan_${name}_2nd', 'taiwan_${name}_log',
                  'taiwan_${name}_web', 'taiwan_${name}_auction_gold', 'taiwan_${name}_billing')
where db_server_group = $group and db_type in (2, 3, 4, 5, 12, 14);
EOF
    done
}

# 1 频道启动时会清空并重新导出大区 Web 库中的资料表，缺少任意一张都可能启动失败。
# 初始数据库不含以下各表，字段取自 df_game_r 的导出语句。导出逐行写入，用 MyISAM 避免每行刷盘
function render_channel_export_sql() {
    local column columns=""
    for column in hp_max mp_max phy_att phy_def mag_att mag_def \
        equip_phy_att equip_phy_def equip_mag_att equip_mag_def \
        ref_fire ref_water ref_dark ref_light ref_all_elements ref_slow ref_freeze ref_poison ref_stun \
        ref_curse ref_blind ref_lightning ref_stone ref_sleep ref_burn ref_weapon_break ref_bleeding \
        ref_pierce ref_stuck ref_confuse ref_hold ref_armor_break ref_all_state; do
        columns+="    $column smallint not null default 0,"$'\n'
    done

    cat <<EOF
-- 1 频道会重写任务名，原字段为 latin1，存不下中文
alter table taiwan_$1.quest_category modify quest_name varchar(30) character set utf8 not null default '';
use taiwan_$1_web;
create table if not exists dnf_old_equip_info (
    it_id int not null primary key,
${columns%,*}
) engine=MyISAM default charset=utf8;
create table if not exists dnf_item_info_master (
    master_no tinyint unsigned not null,
    sub_no smallint unsigned not null,
    name varchar(25) not null default '',
    master_explain varchar(100) not null default '',
    primary key (master_no, sub_no)
) engine=MyISAM default charset=utf8;
create table if not exists dnf_item_price (
    ipg_no int not null,
    it_no int not null,
    it_cnt int not null default 0,
    cera_price int not null default 0,
    key idx_ipg_no (ipg_no)
) engine=MyISAM default charset=utf8;
create table if not exists dnf_monster_info (
    idx int unsigned not null,
    mon_name_kr varchar(120) not null default ''
) engine=MyISAM default charset=utf8;
create table if not exists dnf_town_info (
    idx int unsigned not null,
    town_name_kr varchar(120) not null default ''
) engine=MyISAM default charset=utf8;
create table if not exists equip_mapping_info (
    equip_idx int not null,
    mapping_idx int not null
) engine=MyISAM default charset=utf8;
create table if not exists item_part_set (
    part_set_index int not null,
    part_name varchar(255) not null default '',
    part_type int not null default 0,
    part_grade int not null default 0,
    part_rarity int not null default 0,
    key idx_part_set_index (part_set_index)
) engine=MyISAM default charset=utf8;
create table if not exists random_option_ref (
    random_option_index int not null,
    random_option_value int not null default 0,
    random_option_name varchar(255) not null default ''
) engine=MyISAM default charset=utf8;
create table if not exists skill_info (
    job_index int not null,
    skill_index int not null,
    module_type tinyint not null default 0,
    name varchar(255) not null default '',
    name2 varchar(255) not null default '',
    basic_explain text not null,
    skill_explain text not null,
    purchase_cost varchar(255) not null default '',
    type tinyint not null default 0,
    skill_class int not null default 0,
    growtype_maximum_level varchar(255) not null default '',
    second_growtype_maximum_level varchar(255) not null default '',
    skill_fitness_growtype varchar(255) not null default '',
    skill_fitness_second_growtype varchar(255) not null default '',
    consume_item varchar(255) not null default '',
    required_level tinyint not null default 0,
    required_level_range tinyint not null default 0,
    pre_required_skill varchar(255) not null default '',
    consume_mp varchar(255) not null default '',
    cool_time varchar(255) not null default '',
    casting_time varchar(255) not null default '',
    icon varchar(255) not null default '',
    command_key_explain varchar(255) not null default '',
    skill_command_advantage varchar(255) not null default '',
    static_data text not null,
    level_info text not null,
    start_cool_time varchar(255) not null default '',
    primary key (job_index, skill_index, module_type)
) engine=MyISAM default charset=utf8;
EOF
}

# 本机服务端用到的全部数据库地址，主库在前
function get_mysql_ips() {
    local group
    {
        echo "$MYSQL_IP"
        for group in $1; do
            get_server_group_mysql_ip "$group"
        done
    } | awk '!seen[$0]++'
}

# 更新主库中的路由，并补齐大区库缺少的表
function apply_server_groups() {
    local mysql_ip=$1 mysql_port=$2 server_groups=$3 group name
    render_server_group_sql "$mysql_ip" "$mysql_port" "$server_groups" | run_mysql
    for group in $server_groups; do
        name=$(get_server_group_name "$group")
        on_mysql "$(get_server_group_mysql_ip "$group")" run_mysql <<EOF
-- 修复晶体契约重新登陆后消失
create table if not exists taiwan_$name.cube_premium (
    charac_no int,
    selected int,
    cube_type int
);
$(render_channel_export_sql "$name")
EOF
    done
}

# 将本机频道登记到主库。df_coserver_r 只有一份，跨大区的重复登录要靠它通知各频道踢人，
# 未登记的频道会被忽略，因此入口启动前会按这张表刷新频道地址
function register_game_channels() {
    local ip=$DEFAULT_BRIDGE_IP group name process values="" groups=0

    if [ "$BRIDGE_IP" != "$DEFAULT_BRIDGE_IP" ]; then
        # 入口从内网连回本机，取本机访问入口时使用的地址
        ip=$(ip -4 route get "$BRIDGE_IP" | sed -n 's/.* src \([0-9.]*\).*/\1/p')
        if ! is_valid_ip "$ip"; then
            log_error "无法确定本机访问入口 $BRIDGE_IP 时使用的 IP"
            return 1
        fi
    fi

    for group in $(get_installed_server_groups); do
        groups+=",$group"
        name=$(get_server_group_name "$group")
        while read -r process; do
            values+="${values:+,}($group, $((10#${process#"$name"})), '$ip')"
        done < <(awk -v name="$name" 'NF == 2 && $1 == name {print $2}' "$SERVER_GROUPS_FILE")
    done

    run_mysql <<EOF
create table if not exists d_channel.dof_game_channel (
    server_group int not null,
    channel_no int not null,
    ip varchar(15) not null,
    primary key (server_group, channel_no)
);
delete from d_channel.dof_game_channel where ip = '$ip' or server_group in ($groups);
${values:+insert into d_channel.dof_game_channel (server_group, channel_no, ip) values $values;}
EOF
}

function init_game_database() {
    log_info "开始初始化游戏数据库..."

    local mysql_ip=$1
    local mysql_port=$2
    local server_groups=$3
    local group name template ip

    # 创建 GM 用户
    local gm_name=$(get_gm_name)
    local gm_password=$(get_gm_password)
    if [ -z "$gm_name" ] || [ -z "$gm_password" ]; then
        gm_name=$(random_string 8)
        gm_password=$(random_string 12)
        save_gm_user $gm_name $gm_password
    fi

    for ip in $(get_mysql_ips "$server_groups"); do
        on_mysql "$ip" run_mysql <<EOF
grant all privileges on *.* to 'game'@'localhost' identified by "$GAME_PASSWORD";
grant all privileges on *.* to '$gm_name'@'%' identified by "$gm_password";
flush privileges;
EOF
    done

    if [ -z "$INSTALL_MODE" ]; then
        log_warning "MySQL GM 用户创建完成 - 用户名: $gm_name, 密码: $gm_password"
    else
        log_info "MySQL GM 用户创建完成"
    fi

    for template in "${SHARED_DATABASES[@]}"; do
        import_database "$template" ""
    done

    for group in $server_groups; do
        name=$(get_server_group_name "$group")
        ip=$(get_server_group_mysql_ip "$group")
        for template in "${SERVER_GROUP_DATABASES[@]}"; do
            on_mysql "$ip" import_database "$template" "$name"
        done
    done

    apply_server_groups "$mysql_ip" "$mysql_port" "$server_groups"
    register_game_channels

    run_mysql <<EOF
-- 自动尊10
-- alter table taiwan_siroco.pvp_result modify column pvp_grade int(11) not null default 29;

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
EOF

    log_success "大区数据库初始化完成"
}

# 全量启动时每个大区约占 38 个连接，每个频道再占 14 个
function ensure_mysql_connections() {
    local required=$((100 + $1 * 38 + $2 * 14)) current connected
    if is_remote_mysql; then
        # 主库还要承担其他服务器上的大区，按当前已有连接预留
        connected=$(run_mysql -N -e "show global status like 'Threads_connected'" | awk '{print $2}')
        required=$((required + connected))
    fi
    [ "$required" -ge "$MYSQL_MAX_CONNECTIONS" ] || required=$MYSQL_MAX_CONNECTIONS
    current=$(run_mysql -N -e "select @@global.max_connections")
    [ "$current" -lt "$required" ] || return 0

    run_mysql -e "set global max_connections = $required"
    if is_remote_mysql; then
        log_warning "MySQL 最大连接数已临时调整: $current -> $required, 数据库重启后失效"
        log_warning "请在数据库服务器 $MYSQL_IP 的 /etc/my.cnf 中将 max_connections 改为 $required"
        return 0
    fi
    sed -i -e '/^[[:space:]]*max[_-]connections[[:space:]]*=/d' \
        -e "/^\[mysqld\]/a max_connections = $required" /etc/my.cnf
    log_info "MySQL 最大连接数已调整: $current -> $required"
}

# 主库承担全部大区和频道，单独的大区库只承担自己的
function ensure_all_mysql_connections() {
    local channels=$1 ip group groups group_count channel_count
    groups=$(get_channel_groups "$channels")
    for ip in $(get_mysql_ips "$groups"); do
        group_count=0
        channel_count=0
        for group in $groups; do
            [ "$ip" = "$MYSQL_IP" ] || [ "$ip" = "$(get_server_group_mysql_ip "$group")" ] || continue
            group_count=$((group_count + 1))
            channel_count=$((channel_count + $(tr ' ' '\n' <<<"$channels" | grep -c "^$group:")))
        done
        on_mysql "$ip" ensure_mysql_connections "$group_count" "$channel_count"
    done
}

# 服务端口落在系统临时端口范围内时需要保留，避免被随机分配给其他连接
function render_reserved_ports() {
    local group ports=40403
    for group in $1; do
        [ "$group" -gt 3 ] || continue
        ports+=",${group}0001-${group}0099,${group}1001-${group}1099,${group}2201-${group}2299"
    done
    echo "net.ipv4.ip_local_reserved_ports = $ports"
}

function check_server_memory() {
    # 关闭透明大页后实测全量启动: 系统、共用服务与 MySQL 连同 1GB 余量约 4GB，每个大区约 0.5GB，每个频道约 0.6GB
    local required=$((4 * 1024 + $1 * 512 + $2 * 615))
    local memory swap
    # 入口的 channel 和 bridge 各占约 1.3GB，在另一台服务器时扣除
    [ "$BRIDGE_IP" = "$DEFAULT_BRIDGE_IP" ] || required=$((required - 2560))
    read -r memory swap < <(free -m | awk '/^Mem:/{mem = $2} /^Swap:/{swap = $2} END {print mem, swap}')
    if [ "$((memory + swap))" -lt "$required" ]; then
        log_warning "全量启动 $1 个大区共 $2 个频道约需 $(format_size "$required") 内存, 当前内存与 swap 共 $(format_size "$((memory + swap))"), 可能内存不足"
    elif [ "$memory" -lt "$required" ]; then
        log_warning "全量启动 $1 个大区共 $2 个频道约需 $(format_size "$required") 内存, 物理内存仅 $(format_size "$memory"), 其余依赖 swap, 玩家切换频道可能偶发连接失败"
    fi
}

# 从频道清单读取已部署的大区编号
function get_installed_server_groups() {
    local group
    [ -f "$SERVER_GROUPS_FILE" ] || return 0
    for group in 1 2 3 4 5 6; do
        if awk -v name="$(get_server_group_name "$group")" '$1 == name {found = 1} END {exit !found}' "$SERVER_GROUPS_FILE"; then
            echo "$group"
        fi
    done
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
    local databases

    # 跳过系统数据库
    # 不使用 group_concat，其默认长度上限会在大区较多时截断库名
    databases=$(run_mysql -N -e "
        select schema_name
        FROM information_schema.schemata
        WHERE schema_name NOT IN (
            'information_schema',
            'mysql',
            'performance_schema',
            'sys',
            'test'
        );
    " | tr '\n' ' ')

    log_warning "需要备份的数据库: $databases"

    run_mysqldump --databases $databases >"$BASE_DIR/dof_bakup.sql"

    log_success "数据库备份完成"
}

function restore_database() {
    local server_groups
    if [ ! -f "${BASE_DIR}/dof_bakup.sql" ]; then
        log_error "dof_bakup.sql未找到在 ${BASE_DIR} 目录下"
        exit 1
    fi

    run_mysql <"${BASE_DIR}/dof_bakup.sql"

    # 备份时的大区和频道可能与现在不同，恢复后需重新对齐路由
    server_groups=$(get_installed_server_groups)
    if [ -n "$server_groups" ]; then
        apply_server_groups "$MYSQL_IP" "$DEFAULT_MYSQL_PORT" "$server_groups"
        register_game_channels
    fi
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

    # 命令行安装不等待输入
    if [ -z "$INSTALL_MODE" ]; then
        clear_screen
        log_error "=============准备安装环境,按任意键继续=============="
        read -n 1 -s -r
    fi

    check_system
    check_disk_space
    check_root_user
    check_current_dir

    create_swap
    install_yum_dependency
    download_files MySQL.tar.gz Game.tar.gz || return 1

    touch $PREPARE_DOF_FILE
    if [ -z "$INSTALL_MODE" ]; then
        log_error "==========DOF安装环境初始化成功,按任意键重启=========="
        read -n 1 -s -r
    else
        log_error "DOF安装环境初始化成功, 10 秒后重启, 重启后请再次执行同一条命令"
        sleep 10
    fi
    reboot
    exit 0
}

# 将一个大区的频道追加到 INSTALL_CHANNELS，重复的忽略
function add_install_channels() {
    local group=$1 name channels channel item
    name=$(get_server_group_name "$group")
    channels=$(parse_channels "$group" "$2") || return 1
    for channel in $channels; do
        item="$group:$name:$(printf '%02d' "$channel")"
        [[ " $INSTALL_CHANNELS" == *" $item "* ]] || INSTALL_CHANNELS+="$item "
    done
}

# 菜单安装前一次问清，避免清空数据库后才发现输入有误
function read_install_options() {
    local input="" groups group
    INSTALL_CHANNELS=""
    read -r -p "输入服务器IP: " INSTALL_SERVER_IP || true
    if ! is_valid_ip "$INSTALL_SERVER_IP"; then
        log_error "服务器IP格式不正确，请输入有效的IPv4地址"
        return 1
    fi

    log_info "大区编号: 1 卡恩, 2 狄瑞吉, 3 希洛克, 4 普雷, 5 凯西亚斯, 6 赫尔德"
    read -r -p "输入要部署的大区编号, 多个用空格分隔 [默认 $DEFAULT_SERVER_GROUP]: " input || true
    groups=$(parse_server_groups "$input") || return 1

    log_info "频道: 1 亡者峡谷, 6-7 交易, 11-39 普通频道, 52-56 决斗场(仅希洛克)"
    for group in $groups; do
        input=""
        read -r -p "输入 $(get_server_group_label "$group")($(get_server_group_name "$group")) 要开启的频道, 多个用空格分隔, 可用 11-15 表示范围 [默认 $DEFAULT_CHANNEL]: " input || true
        add_install_channels "$group" "$input" || return 1
    done
}

function has_database_data() {
    [ -n "$(ls -A "$MYSQL_DIR" 2>/dev/null)" ]
}

function confirm_reset_database() {
    local input=""
    has_database_data || return 0
    log_warning "本机已有数据库, 继续安装会清空全部数据, 无法找回"
    read -r -p "确认清空请输入 yes: " input || true
    if [ "$input" != yes ]; then
        log_error "已取消, 数据库未改动"
        return 1
    fi
}

function install_all() {
    read_install_options || exit 1
    confirm_reset_database || exit 1
    echo standalone >"$DEPLOY_MODE_FILE"
    reinstall_database
    reinstall_game_server
}

function reinstall_database() {
    remove_mysql
    install_mysql
    init_database

    remove_database_install_files
}

# 按 INSTALL_* 与 MYSQL_IP、SERVER_GROUP_MYSQL_IPS、BRIDGE_IP 安装大区，入口在本机时一并安装
function reinstall_game_server() {
    local server_groups group_count channel_count profile=standalone
    server_groups=$(get_channel_groups "$INSTALL_CHANNELS" | sort | tr '\n' ' ')
    group_count=$(wc -w <<<"$server_groups")
    channel_count=$(wc -w <<<"$INSTALL_CHANNELS")
    check_server_memory "$group_count" "$channel_count"

    if [ "$INSTALL_MODE" = distributed ]; then
        if has_role entry; then
            profile=entry_region
        else
            profile=region
        fi
    fi

    remove_game_server
    install_game_server "$channel_count" "$profile"
    save_server_addresses
    init_server_groups "$INSTALL_SERVER_IP" "$INSTALL_CHANNELS" "$MYSQL_IP" "$DEFAULT_MYSQL_PORT"
    if selinuxenabled; then
        restorecon -R "$NEOPLE_DIR"
    fi
    render_reserved_ports "$server_groups" >/etc/sysctl.d/99-dof-ports.conf
    sysctl -q -p /etc/sysctl.d/99-dof-ports.conf
    ensure_all_mysql_connections "$INSTALL_CHANNELS"
    init_game_database "$MYSQL_IP" "$DEFAULT_MYSQL_PORT" "$server_groups"

    remove_game_server_install_files

    log_success "Game Server 安装完成"
    log_info "请将 df_game_r、Script.pvf、publickey.pem 放入 $NEOPLE_DIR/game/"
    if [ -f "$GM_USER_FILE" ]; then
        log_info "GM 数据库账号已保存至 $GM_USER_FILE"
    fi
}

# 入口单独部署：本机只运行 channel、bridge 和 coserver，大区在其他服务器上
function reinstall_entry_server() {
    remove_game_server
    install_game_server 0 entry
    save_server_addresses
    init_entry_server "$INSTALL_SERVER_IP"
    if selinuxenabled; then
        restorecon -R "$NEOPLE_DIR"
    fi
    init_game_database "$MYSQL_IP" "$DEFAULT_MYSQL_PORT" ""
    remove_game_server_install_files

    log_success "入口安装完成"
}

function has_role() {
    [[ " $INSTALL_ROLES " == *" $1 "* ]]
}

function show_usage() {
    cat <<'EOF'
用法:
  ./dof.sh [--local]                        打开菜单, 仅用于标准独立部署
  ./dof.sh -m standalone [-r 角色] [参数]   标准独立部署
  ./dof.sh -m distributed -r 角色 [参数]    多机部署

-m, --mode 部署方式
  standalone   标准独立部署, 所有组件都装在当前服务器
  distributed  多机部署, 当前服务器只装 --role 指定的组件

-r, --role 本机安装的角色, 多个用逗号分隔。standalone 默认 db,server, distributed 必填
  db      MySQL 数据库, 多机时可作主库、大区库或两者兼任
  server  全部服务端组件, 仅 standalone
  entry   入口: 选区选频道和跨大区重复登录检查, 全服只能有一份, 仅 distributed
  region  大区: --region 指定的频道及拍卖、公会、中继等配套服务, 仅 distributed

--region 大区:频道 要开启的大区和频道, 可重复写, 例如 --region 1:11 --region 3:11-15,52
  大区  1 卡恩, 2 狄瑞吉, 3 希洛克, 4 普雷, 5 凯西亚斯, 6 赫尔德
  频道  1      亡者峡谷
        6、7   交易频道
        11~39  普通频道
        52~56  决斗场, 仅希洛克: 52 不限, 53 为 10 级~9 级, 54 为 9 级~1 级,
               55 为 1 段~10 段, 56 为至尊 1~斗神。需同时开启 11~39 中的频道
  standalone 默认 3:11, distributed 安装 region 时必填

--server-ip IP          给玩家连接的 IP, 安装 server、entry、region 时必填

以下仅用于 distributed, 地址在本机时填 127.0.0.1:
--main-db IP            主库地址, 安装 entry、region 时必填
--region-db [大区:]IP   大区库地址, 可重复写, 不写大区时对本机所有大区生效, 安装 region 时必填
--entry IP              入口的内网地址, 安装 region 时必填, 同时安装 entry 时不用写
--allow IP[,IP]         允许连接本机数据库的服务器, 安装 db 时可选。已有数据库时只加授权

--reset-db              清空本机全部数据库后重装, 不写则发现已有数据库时拒绝重装
--local                 使用本地安装包, 不下载
-h, --help              显示帮助

重装服务端以本次命令为准, 没写到的入口、大区和频道会从本机移除, 数据库保留。
EOF
}

# 只解析和校验参数，不改动机器
function parse_install_args() {
    local option value item role group groups ip region_dbs="" default_region_db="" main_db="" entry_ip="" regions=""
    while [ "$#" -gt 0 ]; do
        option=$1
        shift
        case "$option" in
        --local)
            LOCAL_INSTALL=1
            continue
            ;;
        --reset-db)
            RESET_DB=1
            continue
            ;;
        -m | --mode | -r | --role | --server-ip | --region | --main-db | --region-db | --entry | --allow) ;;
        *)
            log_error "未知参数: $option, 执行 ./dof.sh -h 查看用法"
            return 1
            ;;
        esac

        if [ "$#" -eq 0 ] || [ -z "$1" ] || [[ "$1" == -* ]]; then
            log_error "$option 缺少取值"
            return 1
        fi
        value=$1
        shift
        case "$option" in
        -m | --mode)
            if [ "$value" != standalone ] && [ "$value" != distributed ]; then
                log_error "无效的部署方式: $value, 可选 standalone、distributed"
                return 1
            fi
            INSTALL_MODE=$value
            ;;
        -r | --role)
            INSTALL_ROLES+="${INSTALL_ROLES:+ }${value//,/ }"
            ;;
        --region)
            if ! [[ "$value" =~ ^[1-6]:[0-9]+(-[0-9]+)?(,[0-9]+(-[0-9]+)?)*$ ]]; then
                log_error "无效的 --region: $value, 格式为 大区:频道, 例如 3:11-15,52"
                return 1
            fi
            regions+="$value "
            ;;
        --region-db)
            ip=${value#[1-6]:}
            if ! is_valid_ip "$ip"; then
                log_error "无效的 --region-db: $value, 格式为 IP 或 大区:IP"
                return 1
            fi
            if [ "$ip" = "$value" ]; then
                default_region_db=$ip
            else
                region_dbs+="$value "
            fi
            ;;
        --allow)
            for ip in ${value//,/ }; do
                if ! is_valid_ip "$ip"; then
                    log_error "无效的 --allow: $ip"
                    return 1
                fi
                INSTALL_ALLOW_IPS+="${INSTALL_ALLOW_IPS:+ }$ip"
            done
            ;;
        *)
            if ! is_valid_ip "$value"; then
                log_error "$option 不是有效的 IPv4 地址: $value"
                return 1
            fi
            case "$option" in
            --server-ip) INSTALL_SERVER_IP=$value ;;
            --main-db) main_db=$value ;;
            --entry) entry_ip=$value ;;
            esac
            ;;
        esac
    done

    if [ -z "$INSTALL_MODE" ]; then
        if [ -n "$INSTALL_ROLES$INSTALL_SERVER_IP$regions$main_db$region_dbs$default_region_db$entry_ip$INSTALL_ALLOW_IPS" ] ||
            [ "$RESET_DB" -eq 1 ]; then
            log_error "缺少 -m, 可选 standalone、distributed"
            return 1
        fi
        return 0
    fi

    local valid_roles="db server"
    [ "$INSTALL_MODE" = standalone ] || valid_roles="db entry region"
    if [ -z "${INSTALL_ROLES// /}" ]; then
        if [ "$INSTALL_MODE" = distributed ]; then
            log_error "多机部署必须用 -r 指定本机角色, 可选 db、entry、region"
            return 1
        fi
        INSTALL_ROLES=$valid_roles
    fi
    for role in $INSTALL_ROLES; do
        if [[ " $valid_roles " != *" $role "* ]]; then
            log_error "$INSTALL_MODE 不支持角色: $role, 可选 ${valid_roles// /、}"
            return 1
        fi
    done

    # 用不上的参数多半是写错了角色，不能悄悄忽略
    if has_role server || has_role entry || has_role region; then
        check_install_arg "$INSTALL_SERVER_IP" --server-ip required || return 1
    else
        check_install_arg "$INSTALL_SERVER_IP" --server-ip forbidden || return 1
    fi
    if has_role region; then
        check_install_arg "$regions" --region required || return 1
        check_install_arg "$region_dbs$default_region_db" --region-db required || return 1
    else
        has_role server || check_install_arg "$regions" --region forbidden || return 1
        check_install_arg "$region_dbs$default_region_db" --region-db forbidden || return 1
    fi
    if has_role region || has_role entry; then
        check_install_arg "$main_db" --main-db required || return 1
    else
        check_install_arg "$main_db" --main-db forbidden || return 1
    fi
    if has_role entry; then
        if [ -n "$entry_ip" ] && [ "$entry_ip" != "$DEFAULT_BRIDGE_IP" ]; then
            log_error "本机已安装入口, 不需要写 --entry"
            return 1
        fi
        entry_ip=$DEFAULT_BRIDGE_IP
    elif has_role region; then
        check_install_arg "$entry_ip" --entry required || return 1
        if [ "$entry_ip" = "$DEFAULT_BRIDGE_IP" ]; then
            log_error "入口在本机时, -r 需要同时写上 entry, 否则重装会移除它"
            return 1
        fi
    else
        check_install_arg "$entry_ip" --entry forbidden || return 1
    fi
    if [ "$INSTALL_MODE" = standalone ] || ! has_role db; then
        check_install_arg "$INSTALL_ALLOW_IPS" --allow forbidden || return 1
    fi
    if [ "$RESET_DB" -eq 1 ] && ! has_role db; then
        log_error "--reset-db 只能在安装 db 时使用"
        return 1
    fi

    if has_role server && [ -z "$regions" ]; then
        regions="$DEFAULT_SERVER_GROUP:$DEFAULT_CHANNEL"
    fi
    for group in 1 2 3 4 5 6; do
        value=""
        for item in $regions; do
            [ "${item%%:*}" != "$group" ] || value+="${value:+,}${item#*:}"
        done
        [ -z "$value" ] || add_install_channels "$group" "$value" || return 1
    done

    MYSQL_IP=${main_db:-$DEFAULT_MYSQL_IP}
    BRIDGE_IP=${entry_ip:-$DEFAULT_BRIDGE_IP}
    SERVER_GROUP_MYSQL_IPS=""
    groups=$(get_channel_groups "$INSTALL_CHANNELS" | tr '\n' ' ')
    for item in $region_dbs; do
        if [[ " $groups" != *" ${item%%:*} "* ]]; then
            log_error "--region-db $item 中的大区没有用 --region 指定"
            return 1
        fi
    done
    has_role region || return 0
    for group in $groups; do
        ip=$default_region_db
        for item in $region_dbs; do
            [ "${item%%:*}" != "$group" ] || ip=${item#*:}
        done
        if [ -z "$ip" ]; then
            log_error "大区 $group 缺少 --region-db"
            return 1
        fi
        [ "$ip" = "$MYSQL_IP" ] || SERVER_GROUP_MYSQL_IPS+="$group:$ip "
    done
}

# 参数依次为取值、参数名、required 或 forbidden
function check_install_arg() {
    if [ "$3" = required ] && [ -z "$1" ]; then
        log_error "角色 ${INSTALL_ROLES// /,} 缺少参数 $2"
        return 1
    fi
    if [ "$3" = forbidden ] && [ -n "$1" ]; then
        log_error "$INSTALL_MODE 的角色 ${INSTALL_ROLES// /,} 不支持参数 $2"
        return 1
    fi
}

# 没有记录但已经装过数据库或服务端的机器，按标准独立部署处理
function get_deploy_mode() {
    if [ -f "$DEPLOY_MODE_FILE" ]; then
        cat "$DEPLOY_MODE_FILE"
    elif [ -d "$NEOPLE_DIR" ] || has_database_data; then
        echo standalone
    fi
}

# 已有数据库且只为授权新服务器，不重装数据库
function is_allow_only() {
    [ -n "$INSTALL_ALLOW_IPS" ] && [ "$RESET_DB" -eq 0 ] && has_database_data
}

# 准备环境之前先检查，避免重启后才发现不能安装
function check_install_target() {
    local mode ip
    mode=$(get_deploy_mode)
    if [ -n "$mode" ] && [ "$mode" != "$INSTALL_MODE" ]; then
        log_error "本机已按 $mode 安装, 不能改装为 $INSTALL_MODE, 请使用全新的服务器"
        return 1
    fi
    if has_role db && has_database_data && [ "$RESET_DB" -eq 0 ] && ! is_allow_only; then
        log_error "本机已有数据库, 已停止, 未做任何改动"
        if [ "$INSTALL_MODE" = standalone ]; then
            log_error "保留数据, 只重装服务端: 使用 -r server"
        else
            log_error "保留数据: 从 -r 中去掉 db"
        fi
        log_error "清空全部数据重装: 加上 --reset-db"
        return 1
    fi
    for ip in "$MYSQL_IP" "$BRIDGE_IP" $(tr ' ' '\n' <<<"$SERVER_GROUP_MYSQL_IPS" | sed 's/^.*://'); do
        if [ "$ip" != 127.0.0.1 ] && [[ " $(hostname -I) " == *" $ip "* ]]; then
            log_error "$ip 是本机地址, 请改填 127.0.0.1"
            return 1
        fi
    done
}

# 本次会新装数据库时，本机地址留到安装后再连接
function check_install_mysql() {
    local ip
    for ip in $(get_mysql_ips "$(get_channel_groups "$INSTALL_CHANNELS")"); do
        if [ "$ip" = "$DEFAULT_MYSQL_IP" ] && has_role db && ! is_allow_only; then
            continue
        fi
        on_mysql "$ip" check_mysql_server || return 1
    done
}

function install_by_args() {
    local ip install_db=0 archives=""
    if has_role db && ! is_allow_only; then
        install_db=1
        archives="MySQL.tar.gz"
    fi
    if has_role server || has_role entry || has_role region; then
        archives+=" Game.tar.gz"
    fi
    [ -z "$archives" ] || download_files $archives || exit 1
    check_install_mysql || exit 1

    echo "$INSTALL_MODE" >"$DEPLOY_MODE_FILE"
    if [ "$install_db" -eq 1 ]; then
        reinstall_database
    fi
    for ip in $INSTALL_ALLOW_IPS; do
        allow_game_server "$ip"
    done
    if has_role server || has_role region; then
        reinstall_game_server
    elif has_role entry; then
        reinstall_entry_server
    fi

    if has_role entry; then
        log_warning "请先启动入口再启动大区, 仅对大区服务器放行 7000(TCP、UDP) 和 30701-30706(UDP), 对玩家放行 7001(TCP)"
    elif has_role region; then
        log_warning "大区和频道有增减时, 请先重启入口服务器上的服务端, 再启动本机"
    fi
    log_success "安装完成"
}

function clear_screen() {
    [ -t 1 ] && [ -n "${TERM:-}" ] && clear 2>/dev/null || true
}

function echo_banner() {
    clear_screen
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
    read -p "请输入数字 [0-7]: " num
    case "${num}" in
    1)
        download_files MySQL.tar.gz Game.tar.gz || return 1
        install_all
        ;;
    2)
        download_files Game.tar.gz || return 1
        check_mysql_server || return 1
        read_install_options || return 1
        echo standalone >"$DEPLOY_MODE_FILE"
        reinstall_game_server
        ;;
    3)
        download_files MySQL.tar.gz || return 1
        confirm_reset_database || return 1
        echo standalone >"$DEPLOY_MODE_FILE"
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
    local arg
    for arg in "$@"; do
        if [ "$arg" = -h ] || [ "$arg" = --help ]; then
            show_usage
            return 0
        fi
    done
    parse_install_args "$@" || return 1

    if [ -n "$INSTALL_MODE" ]; then
        check_install_target || return 1
        prepare_dof
        install_by_args
        return 0
    fi

    if [ "$(get_deploy_mode)" = distributed ]; then
        log_error "本机按多机部署安装, 菜单仅用于标准独立部署。请使用 -m distributed, 执行 ./dof.sh -h 查看用法"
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
