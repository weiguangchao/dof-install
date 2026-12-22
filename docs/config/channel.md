# channel

## 配置说明

`df_channel_r`（位于 `/home/neople/channel/`）对外提供客户端频道列表查询服务，监听 `7001` 端口（TCP/UDP），向上游 `df_bridge_r`（`7000`）获取频道信息，是全量启动 `Game/run` 与极简启动 `Game/run1` 的核心必需进程。

### 配置文件路径

- `/home/neople/channel/cfg/channel.cfg`

### 关键参数说明

| 分段 | 参数 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `[server]` | `max_client` | `10000` | 最大并发客户端连接数上限 |
| `[server]` | `this_ip` | `PUBLIC_IP` | 客户端访问的服务器 IP，由 `dof.sh` 安装时替换 |
| `[server]` | `this_tcp_port` / `this_udp_port` | `7001` | 对外监听的 TCP 与 UDP 端口 |
| `[server]` | `bridge_ip` / `bridge_port` | `127.0.0.1` / `7000` | 上游 `df_bridge_r` 地址与端口 |
| `[server]` | `id` | `3` | 频道服务实例编号（对应默认大区 `siroco`） |

### 资源特征与注意事项

- **内存占用硬上限**：`df_channel_r` 启动后稳定占用约 `1281 MB`（PSS+Swap）。与 `df_bridge_r` 相同，其对象池为编译期静态模板 `TMemoryPoolStatic<TCPUser, 1000>`，消融实测调低 `max_client` 无法减少内存，保持默认 `10000` 即可。
- **网络可达性**：`this_ip` 必须是玩家客户端能够直接访问的局域网或公网 IP；在 4 GB 内存主机全量启动时，`df_channel_r` 是最常被内核换出到 Swap 的进程。

## 配置样例

```ini
[server]
max_client = 10000
this_ip = 192.168.130.10
this_tcp_port = 7001
this_udp_port = 7001

bridge_ip = 127.0.0.1
bridge_port = 7000
id = 3
```
