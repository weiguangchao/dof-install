# game

## 配置说明

`df_game_r`（位于 `/home/neople/game/`）是核心游戏逻辑进程，负责加载 `Script.pvf`、校验登录 Token（`publickey.pem`）并处理角色进入城镇、副本、交易、背包等全部核心逻辑。安装脚本按模板 `server.template` 生成具体频道配置（默认 `siroco11.cfg`），是全量启动 `Game/run` 与极简启动 `Game/run1` 的核心必需进程。

以下端口与库名以默认大区 `3`（`siroco`）为例，每个频道各启动一个进程，共用 `/home/neople/game/` 目录，其他大区的取值见[大区与频道参考](../server-groups.md)。

### 配置文件路径

- `/home/neople/game/cfg/server.template`（安装后复制并渲染为 `/home/neople/game/cfg/<大区名><频道号>.cfg`，默认 `siroco11.cfg`）
- `/home/neople/game/cfg/db_info_<大区名>.cfg`（由 `db_info.template` 渲染，大区数据库类型与监控/公会/统计地址）

### 关键参数说明

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `gc_no` | `SERVER_GROUP0CHANNEL_NO`（如 `3011`） | 频道全局唯一编号 |
| `channel_no` / `channel_name` | `11` / `ch.11` | 频道序号与展示名称 |
| `ip` | `PUBLIC_IP` | 客户端直连 IP，由 `dof.sh` 替换 |
| `tcp_port` / `udp_port` | `30011` / `31011` | 客户端登录与游戏通信端口（规则为 `<大区>00<频道>` / `<大区>10<频道>`） |
| `udp_ip_of_monitor` / `tcp_port_of_monitor` | `127.0.0.1` / `30303` | 连接 `df_monitor_r`（必需：登录阶段依赖 `Inter_MonitorLoginOK` 回包） |
| `udp_ip_of_doublecheck` / `udp_port_of_doublecheck` | `BRIDGE_IP` / `30703` | 向 `df_coserver_r` 上报登录，用于检查跨大区重复登录；默认 `127.0.0.1`，入口单独部署时为入口服务器 IP |
| `udp_ip_of_channel` / `tcp_port_of_channel` | `BRIDGE_IP` / `7000` | 启动时通过 TCP 获取频道类型，运行中通过 UDP 上报频道状态给 `df_bridge_r`；默认 `127.0.0.1`，入口单独部署时为入口服务器 IP |
| `auction_server_ip` / `auction_server_port` | `127.0.0.1` / `30803` | 拍卖行服务 `df_auction_r` |
| `cera_auction_server_ip` / `cera_auction_server_port` | `127.0.0.1` / `30603` | 金币寄存服务 `df_point_r` |
| `udp_ip_of_guild` / `tcp_port_of_guild` | `127.0.0.1` / `30403` | 公会服务 `df_guild_r` |
| `community_server_ip` / `community_server_port` | `127.0.0.1` / `31100` | 决斗场/社区服务 `df_community_r` |
| `relay_ip` / `relay_tcp_port` / `stun_ip` / `stun_port` | `PUBLIC_IP` / `7300` / `2311-2313` | 多人组队 P2P 穿透与中继地址 |
| `db_thread_count` | `1` | 游戏服数据库工作线程数 |
| `max_user_num` | `600` | 单频道最大同时在线人数准入上限 |
| `fatigue_time` / `avatar_time` | `06` / `60` | 疲劳值重置时间（点）与时装时限参数 |
| `process_sequence` | `311` | 传给 TP SDK 的进程编号（规则为 `<大区><频道>`），同机所有频道不能重复 |
| `scriptpacks` | `yes` | 启用 `Script.pvf` 打包脚本加载 |

### 资源特征与注意事项

- **内存占用**：`df_game_r` 稳态约占 `555~580 MB`（主要来自解析 196 MB `Script.pvf` 后的内存数据结构与 16 MB `/dev/shm/sec/tss_sdk_bus_1`）。消融实测将 `max_user_num` 从 `600` 降为 `100` 对实际内存无节省，反而限制并发上限，因此保持默认 `600`。
- **必需文件**：启动前需补齐 `/home/neople/game/` 下的 `df_game_r`、`Script.pvf`、`publickey.pem`（`publickey.pem` 须与登录器私钥配对）。
- **依赖顺序**：`df_game_r` 须在 `df_monitor_r` 和 `secagent` 启动完成后再拉起。

## 配置样例

### `game/cfg/siroco11.cfg`

```ini
gc_no = 3011
server_type = 0
channel_no = 11
channel_name = ch.11
ip = 192.168.130.10
tcp_port = 30011
udp_port = 31011

udp_ip_of_monitor = 127.0.0.1
udp_port_of_monitor = 30303
tcp_port_of_monitor = 30303

udp_ip_of_doublecheck = 127.0.0.1
udp_port_of_doublecheck = 30703

udp_ip_of_statistic = 127.0.0.1
udp_port_of_statistic = 30503

udp_ip_of_guild = 127.0.0.1
udp_port_of_guild = 30403
tcp_port_of_guild = 30403

udp_ip_of_channel = 127.0.0.1
udp_port_of_channel = 7000
tcp_port_of_channel = 7000

exchange_server_ip = 127.0.0.1
exchange_server_port = 32211

udp_ip_of_hades = 127.0.0.1
udp_port_of_hades = 31003
tcp_port_of_hades = 31003

auction_server_ip = 127.0.0.1
auction_server_port = 30803

cera_auction_server_ip = 127.0.0.1
cera_auction_server_port = 30603

ipg_ip = 127.0.0.1
nxj_ipg_ip = 127.0.0.1
nxj_ipg_port = 9006

relay_ip = 192.168.130.10
relay_tcp_port = 7300
relay_udp_port = 7300

stun_ip= 192.168.130.10
stun_ip= 192.168.130.10
stun_ip= 192.168.130.10

stun_port=2311
stun_port=2312
stun_port=2313

lls_keys = 3240332317335214766634233322344377569687

community_server_ip = 127.0.0.1
community_server_port = 31100

db_thread_count = 1
master_db_ip = 127.0.0.1
master_db_port = 3306
master_db_acc = game
master_db_pwd = 20e35501e56fcedbe8b10c1f8bc3595be8b10c1f8bc3595b
master_db_name = d_taiwan

server_group = 3
fatigue_time = 06
avatar_time = 60
max_user_num = 600

db_tbl_file = db_info_siroco

header_classification = 0 1
header_msg_no = 5 1
header_sLength = 1 4
header_checksum = 7 4
header_sequence = 11 2
header_load_interval = 10
header_mangled_length = 13

libserverlib_config_name = ServerLab

script_dir = ./Script/
scriptpacks = yes
process_sequence = 311
```

### `game/cfg/db_info_siroco.cfg`

```ini
game_db_type = siroco

udp_ip_of_monitor = 127.0.0.1
udp_port_of_monitor = 30303
tcp_port_of_monitor = 30303

udp_ip_of_guild = 127.0.0.1
udp_port_of_guild = 30403
tcp_port_of_guild = 30403

udp_ip_of_statistic = 127.0.0.1
udp_port_of_statistic = 30503
```
