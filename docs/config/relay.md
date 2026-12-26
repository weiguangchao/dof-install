# relay

## 配置说明

`df_relay_r`（位于 `/home/neople/<大区名>/relay/`）负责多人组队或决斗场 P2P 无法直连时的网络中继转发，监听 `7300` 端口（TCP/UDP），仅在全量启动 `Game/run` 中启用。

以下端口与库名以默认大区 `3`（`siroco`）为例，每个大区独立运行一份，其他大区的取值见[大区与频道参考](../server-groups.md)。

### 配置文件路径

- `/home/neople/<大区名>/relay/cfg/relay.cfg`

### 关键参数说明

| 分段 | 参数 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `[server]` | `max_client` | `1000` | 最大中继连接数上限 |
| `[server]` | `this_ip` | `127.0.0.1` | 绑定地址（跨公网多人联机中继时按需绑定对外监听地址） |
| `[server]` | `this_tcp_port` / `this_udp_port` | `7300` | 监听端口，须与 `game/cfg/server.template` 中的 `relay_*_port` 一致 |
| `[server]` | `this_pvp_channel` | `1` | 决斗场中继标识 |
| `[aradauth]` | `udp_port_to_monitor` | `7300` | 与 `monitor` 通信的本地 UDP 端口 |
| `[aradauth]` | `monitor_ip` / `monitor_port` | `127.0.0.1` / `30303` | 上游 `df_monitor_r` 地址 |
| `[aradauth]` | `relay_index` | `200` | 中继实例编号，须与 `monitor.cfg` 中的 `Relay` 路由项一致 |

### 资源特征与注意事项

- **内存占用**：稳态约 `31 MB`（PSS+Swap）。反汇编与消融实测证实 `RelayServiceApp::MaxUserPoolSize` 为编译期静态池，调小 `max_client` 无法减少实际内存，保持默认即可。

## 配置样例

```ini
[server]
max_client=1000
this_ip = 127.0.0.1
this_tcp_port=7300
this_udp_port=7300
this_pvp_channel=1

[aradauth]
udp_port_to_monitor=7300
monitor_ip=127.0.0.1
monitor_port=30303
relay_index=200
```
