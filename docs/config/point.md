# point

## 配置说明

`df_point_r`（位于 `/home/neople/<大区名>/point/`）提供点券/金币寄存交易服务，监听 `30603` 端口（TCP/UDP），仅在全量启动 `Game/run` 中启用。其框架与 `df_auction_r` 同源，区别在于监听端口与连接的数据库为 `taiwan_siroco_auction_cera`。

以下端口与库名以默认大区 `3`（`siroco`）为例，每个大区独立运行一份，其他大区的取值见[大区与频道参考](../server-groups.md)。

### 配置文件路径

- `/home/neople/<大区名>/point/cfg/point.cfg`

### 关键参数说明

| 分段 | 参数 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `[serverframe]` | `max_client` | `2100` | 最大连接数 |
| `[serverframe]` | `this_ip` / `this_tcp_port` / `this_udp_port` | `127.0.0.1` / `30603` | 监听地址与端口 |
| `[serverframe]` | `work_thread_num` | `1` | 工作线程数 |
| `[serverframe]` | `recv_buf_size` / `send_buf_size` / `recv_queue_size` | `1024000` / `873800` / `873800` | 网络收发缓冲与队列大小 |
| `[auction]` | `monitor_server_ip` / `monitor_server_port` | `127.0.0.1` / `30303` | 连接的 `df_monitor_r` 地址 |
| `[auction]` | `game_db_*` | `taiwan_siroco_2nd` | 角色数据连接 |
| `[auction]` | `auction_db_*` | `taiwan_siroco_auction_cera` | 点券/金币寄存库连接 |
| `[auction]` | `db_queue_size_limit` | `50000` | 异步写库队列上限 |

### 资源特征与注意事项

- **内存占用**：稳态仅约 `10 MB`（PSS+Swap），消融实测调小缓冲和 `max_client` 无实际内存收益，保持默认即可。
- **月表依赖（关键）**：与 `df_auction_r` 相同，启动强依赖 `taiwan_siroco_auction_cera` 中的当月分表 `auction_history_YYYYMM` 与 `auction_history_buyer_YYYYMM`，已由 `Game/run` 中的 `ensure_auction_tables` 自动补齐当月及次月分表。

## 配置样例

```ini
[serverframe]
pid_dir = pid
log_dir = log
max_client = 2100
this_ip = 127.0.0.1
this_tcp_port = 30603
this_udp_port = 30603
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
auction_db_name = taiwan_siroco_auction_cera

db_queue_size_limit = 50000
message_locale = taiwan.xml
```
