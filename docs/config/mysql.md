# mysql

## 配置说明

MySQL 5.7.44 默认由全服共用，也可以为每个大区单独部署（见[多机部署](../deploy/distributed.md)），存储账号、角色、背包、邮件、公会、拍卖行与频道等全部持久化数据。本仓库保持默认精简配置模板 `MySQL/my.cnf`，不做激进内存裁剪，优先保证兼容性与 SELinux Enforcing 策略一致。

### 配置文件路径

- 仓库模板：`MySQL/my.cnf`
- 服务端安装路径：`/etc/my.cnf`（由 `dof.sh` 的 `render_mysql_config()` 渲染写入）

### 关键参数说明

| 分段 | 参数 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `[client]` | `default-character-set` | `utf8` | 客户端默认字符集 |
| `[client]` / `[mysqld]` | `socket` | `/var/lib/mysql/mysql.sock` | 本地 Unix Socket 路径，须与 CentOS 7 默认 SELinux 策略匹配 |
| `[mysqld]` | `port` | `MYSQL_PORT`（默认 `3306`） | 监听端口，由 `dof.sh` 安装时替换 |
| `[mysqld]` | `symbolic-links` | `0` | 禁用符号链接以防路径穿越风险 |
| `[mysqld]` | `character-set-server` | `utf8` | 服务端默认字符集 |
| `[mysqld]` | `sql-mode` | `ONLY_FULL_GROUP_BY,ERROR_FOR_DIVISION_BY_ZERO,NO_AUTO_CREATE_USER,NO_ENGINE_SUBSTITUTION` | 兼容老版游戏 SQL 语句（不启用严格模式 `STRICT_TRANS_TABLES`） |
| `[mysqld]` | `datadir` | `/var/lib/mysql` | 数据目录（遵循 CentOS 7 默认 SELinux 标签） |
| `[mysqld]` | `log-error` | `/var/log/mysqld.log` | 错误日志路径（遵循 CentOS 7 默认 SELinux 标签） |

### 资源特征与注意事项

- **稳态占用**：默认配置下（`performance_schema=ON`、`innodb_buffer_pool_size=128M`），单大区全量 18 进程连接时 `mysqld` 约占 `230~265 MB`（PSS+Swap），活跃连接线程约 80 个。
- **连接数**：全量启动时每个大区约占 38 个连接，每个频道再占 14 个，MySQL 默认上限 `151` 在第 3 个大区启动时会报 `1040 Too many connections`，因此 `max_connections` 默认设为 `500`，大区和频道较多时由 `dof.sh` 继续上调。
- **SELinux 路径约束**：`datadir`、`socket`、`log-error` 必须保持 CentOS 7 RPM 默认路径，否则在 SELinux `Enforcing` 模式下会被拒绝访问；`tests/installer.sh` 已对此进行回归校验。
- **请勿添加 `skip-name-resolve`**：安装脚本默认仅授予 `'game'@'localhost'` 权限，而游戏配置通过 `127.0.0.1` 连接，依赖 `/etc/hosts` 将 `127.0.0.1` 反向解析为 `localhost`。
- **单独部署**：数据库可以放在另一台服务器，步骤与授权方式见[多机部署](../deploy/distributed.md)。数据库服务器的 DNS 不可用时，MySQL 重启后的首次连接约慢 6 秒，之后恢复正常。

## 配置样例

```ini
[client]
default-character-set = utf8
socket = /var/lib/mysql/mysql.sock

[mysqld]
port = 3306
symbolic-links = 0
character-set-server = utf8
sql-mode = ONLY_FULL_GROUP_BY,ERROR_FOR_DIVISION_BY_ZERO,NO_AUTO_CREATE_USER,NO_ENGINE_SUBSTITUTION

datadir = /var/lib/mysql
socket = /var/lib/mysql/mysql.sock
log-error = /var/log/mysqld.log
```
