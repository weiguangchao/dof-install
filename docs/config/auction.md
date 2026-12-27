# auction

## 配置说明

`df_auction_r`（位于 `/home/neople/<大区名>/auction/`）提供游戏内金币拍卖行服务，监听 `30803` 端口（TCP/UDP），仅在全量启动 `Game/run` 中启用。

以下端口与库名以默认大区 `3`（`siroco`）为例，每个大区独立运行一份，其他大区的取值见[大区与频道参考](../server-groups.md)。

### 配置文件路径

- `/home/neople/<大区名>/auction/cfg/auction.cfg`

### 关键参数说明

| 分段 | 参数 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `[serverframe]` | `max_client` | `2100` | 最大连接数 |
| `[serverframe]` | `this_ip` / `this_tcp_port` / `this_udp_port` | `127.0.0.1` / `30803` | 监听地址与端口 |
| `[serverframe]` | `work_thread_num` | `1` | 工作线程数 |
| `[serverframe]` | `recv_buf_size` / `send_buf_size` / `recv_queue_size` | `1024000` / `873800` / `873800` | 网络收发缓冲与接收队列字节大小 |
| `[serverframe]` | `NSL_LOG_*` | `no` | 框架调试日志开关（生产环境保持关闭） |
| `[auction]` | `monitor_server_ip` / `monitor_server_port` | `127.0.0.1` / `30303` | 连接的 `df_monitor_r` 地址 |
| `[auction]` | `game_db_*` | `taiwan_siroco_2nd` | 角色背包与金币相关库连接 |
| `[auction]` | `auction_db_*` | `taiwan_siroco_auction_gold` | 金币拍卖行历史与挂单库连接 |
| `[auction]` | `db_queue_size_limit` | `50000` | 异步写库队列长度上限 |

### 资源特征与注意事项

- **内存占用**：稳态仅约 `10 MB`（PSS+Swap）。消融实测缩小 `max_client`、收发缓冲与 `db_queue_size_limit` 后实际内存无下降，保持默认即可。
- **月表依赖（关键）**：`df_auction_r` 启动时会查询当月分表 `auction_history_YYYYMM`（及交易时写入 `auction_history_buyer_YYYYMM`），表缺失会直接报错 `Fail to exec(select count(*) from auction_history). process exits.` 并退出。`Game/run` 已内置 `ensure_auction_tables` 在启动前自动补齐当月及次月分表；跨月长期不重启时需注意提前建表或重启。

## 配置样例

```ini
[serverframe]
pid_dir = pid
log_dir = log
max_client = 2100
this_ip = 127.0.0.1
this_tcp_port = 30803
this_udp_port = 30803
work_thread_num = 1
write_to_logserver = no
logserver_ip = 127.0.0.1
logserver_port = 7009
recv_buf_size = 1024000
send_buf_size = 873800
recv_queue_size = 873800
max_packet_size = 20480
NSL_LOG_EVENT = no
NSL_LOG_SOCKET = no
NSL_LOG_CONNECT = no
NSL_LOG_SENDER = no
NSL_LOG_RECEIVER = no
NSL_LOG_TRANSACTION = no
NSL_LOG_DB = no
NSL_LOG_ERROR = no
NSL_LOG_DEBUG = no

[auction]
limited_idle_time = 10
monitor_server_ip = 127.0.0.1
monitor_server_port = 30303

game_db_ip = 127.0.0.1
game_db_port = 3306
game_db_acc = game
game_db_pwd = 20e35501e56fcedbe8b10c1f8bc3595be8b10c1f8bc3595b
game_db_name = taiwan_siroco_2nd

auction_db_ip = 127.0.0.1
auction_db_port = 3306
auction_db_acc = game
auction_db_pwd = 20e35501e56fcedbe8b10c1f8bc3595be8b10c1f8bc3595b
auction_db_name = taiwan_siroco_auction_gold

db_queue_size_limit = 50000
message_locale = taiwan.xml
```
