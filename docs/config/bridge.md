# bridge

## 配置说明

`df_bridge_r`（位于 `/home/neople/bridge/`）负责聚合各游戏频道状态并同步给 `df_channel_r`，监听 `7000` 端口（TCP/UDP），是全量启动 `Game/run` 与极简启动 `Game/run1` 的核心必需进程。

### 配置文件路径

- `/home/neople/bridge/cfg/bridge.cfg`

### 关键参数说明

| 分段 | 参数 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `[server]` | `max_client` | `1000` | 最大并发连接数上限 |
| `[server]` | `this_ip` | `127.0.0.1` | 绑定 IP（实际监听所有网卡；大区在其他服务器时，频道通过内网 IP 连接 `7000`，见[多机部署](../deploy/distributed.md)） |
| `[server]` | `this_tcp_port` / `this_udp_port` | `7000` | 监听的 TCP 与 UDP 端口 |
| `[DB]` | `db_ip` | `MYSQL_IP` | 数据库地址，由 `dof.sh` 安装时替换 |
| `[DB]` | `db_name` | `d_channel` | 频道库名称 |
| `[DB]` | `db_id` / `db_pwd` | `game` / `uu5!^%jg` | 数据库账号与明文密码 |

### 资源特征与注意事项

- **内存占用硬上限**：`df_bridge_r` 启动后稳定占用约 `1311 MB`（PSS+Swap）。反汇编与消融实测均证实其底层 `ChannelServiceApp::UserPools` 使用了编译期静态模板 `TMemoryPoolStatic<TCPUser, 1000>`，调低 `max_client`（如改为 `200`）不会减少内存占用，保持默认 `1000` 即可。

## 配置样例

```ini
[server]
max_client = 1000
this_ip = 127.0.0.1
this_udp_port = 7000
this_tcp_port = 7000

[DB]
db_ip = 127.0.0.1
db_name = d_channel
db_id = game
db_pwd = uu5!^%jg
```
