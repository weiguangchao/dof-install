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

# 允许保留带 Hook 的注释示例，实际启动命令不能预加载动态库。
bash -n Game/run
if sed '/^[[:space:]]*#/d' Game/run | grep 'LD_PRELOAD'; then
    echo "服务端应直接启动" >&2
    exit 1
fi
