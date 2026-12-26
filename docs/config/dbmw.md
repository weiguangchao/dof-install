# dbmw

## 配置说明

`df_dbmw_r` 是数据库中间件服务（DB Middleware），全量启动 `Game/run` 中按职能分为三个独立实例运行，分别服务监控、统计与公会模块（极简启动 `Game/run1` 不启动）：

- `dbmw_mnt`（`/home/neople/<大区名>/dbmw_mnt/`，`dbmw_type = 1`，端口 `20203`）：为 `df_monitor_r` 提供数据库代理
- `dbmw_guild`（`/home/neople/<大区名>/dbmw_guild/`，`dbmw_type = 2`，端口 `20403`）：为 `df_guild_r` 提供公会数据库代理
- `dbmw_stat`（`/home/neople/<大区名>/dbmw_stat/`，`dbmw_type = 3`，端口 `20303`）：为 `df_statics_r` 提供统计数据库代理

以下端口与库名以默认大区 `3`（`siroco`）为例，每个大区独立运行一份，其他大区的取值见[大区与频道参考](../server-groups.md)。

### 配置文件路径

- `/home/neople/<大区名>/dbmw_mnt/cfg/dbmw_mnt.cfg`
- `/home/neople/<大区名>/dbmw_guild/cfg/dbmw_guild.cfg`
- `/home/neople/<大区名>/dbmw_stat/cfg/dbmw_stat.cfg`

### 关键参数说明

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `tick_value` | `30` | 帧率统计器采样基准（实测修改不影响空载 CPU） |
| `tcp_port` / `udp_port` | `20203` / `20403` / `20303` | 对应 `mnt` / `guild` / `stat` 的服务监听端口 |
| `dbmw_type` | `1` / `2` / `3` | 实例角色类型标识（1=监控，2=公会，3=统计） |
| `master_db_ip` / `master_db_port` | `MYSQL_IP` / `MYSQL_PORT` | 主库地址与端口，由 `dof.sh` 安装时替换 |
| `master_db_acc` / `master_db_pwd` | `game` / 加密密文 | 数据库账号与加密密码（对应明文 `uu5!^%jg`） |
| `master_db_name` | `d_taiwan` | 主索引库名称，用于读取 `db_connect` 路由表 |
| `server_group` | `SERVER_GROUP`（默认 `3`） | 大区编号，由 `dof.sh` 安装时替换 |

### 资源特征与注意事项

- **内存占用**：三个实例稳态分别约占 `53 MB`（`mnt`）、`49 MB`（`guild`）、`41 MB`（`stat`），核心为二进制内置固定大小内存池（约 40 MB），配置文件无缩容参数。
- **启动依赖**：全量开启公会功能时，`dbmw_guild` 必须在 `df_guild_r` 之前启动。

## 配置样例

### `dbmw_mnt/cfg/dbmw_mnt.cfg`

```ini
tick_value = 30
tcp_port = 20203
udp_port = 20203
dbmw_type = 1
master_db_ip = 127.0.0.1
master_db_port = 3306
master_db_acc = game
master_db_pwd = 20e35501e56fcedbe8b10c1f8bc3595be8b10c1f8bc3595b
master_db_name = d_taiwan
server_group = 3
```

### `dbmw_guild/cfg/dbmw_guild.cfg`

```ini
tick_value = 30
tcp_port = 20403
udp_port = 20403
dbmw_type = 2
master_db_ip = 127.0.0.1
master_db_port = 3306
master_db_acc = game
master_db_pwd = 20e35501e56fcedbe8b10c1f8bc3595be8b10c1f8bc3595b
master_db_name = d_taiwan
server_group = 3
```

### `dbmw_stat/cfg/dbmw_stat.cfg`

```ini
tick_value = 30
tcp_port = 20303
udp_port = 20303
dbmw_type = 3
master_db_ip = 127.0.0.1
master_db_port = 3306
master_db_acc = game
master_db_pwd = 20e35501e56fcedbe8b10c1f8bc3595be8b10c1f8bc3595b
master_db_name = d_taiwan
server_group = 3
```
