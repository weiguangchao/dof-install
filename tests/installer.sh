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

# 允许保留带 Hook 的注释示例，实际启动命令不能预加载动态库。
for script in Game/run Game/run1; do
    bash -n "$script"
    if sed '/^[[:space:]]*#/d' "$script" | grep 'LD_PRELOAD'; then
        echo "服务端应直接启动: $script" >&2
        exit 1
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
