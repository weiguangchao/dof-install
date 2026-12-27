# monitor

## 配置说明

`df_monitor_r`（位于 `/home/neople/<大区名>/monitor/`）负责大区用户登录仲裁与状态路由，监听 `30303` 端口（TCP/UDP）。经实测，客户端登录进频道时 `df_game_r` 必须等待 `df_monitor_r` 返回 `Inter_MonitorLoginOK` 才会下发 `SC_LOGIN`，因此该进程在全量 `Game/run` 与极简 `Game/run1` 中均为必需服务。

以下端口与库名以默认大区 `3`（`siroco`）为例，每个大区独立运行一份，其他大区的取值见[大区与频道参考](../server-groups.md)。

### 配置文件路径

- `/home/neople/<大区名>/monitor/cfg/monitor.cfg`

### 关键参数说明

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `1.Define_Tick_Count_Value` | `30` | 帧率统计器采样基准（不控制工作线程休眠周期） |
| `2.Define_Server_UDP_Port` / `4.Define_Server_TCP_Port` | `30303` | 供 `df_game_r`、`df_auction_r`、`df_point_r` 等连接的端口 |
| `3.Server_Group` | `SERVER_GROUP`（默认 `3`） | 大区编号，由 `dof.sh` 安装时替换 |
| `5.Define_DBMW_TCP_IP` / `6.Define_DBMW_TCP_PORT` | `127.0.0.1` / `20203` | 下游 `dbmw_mnt` 地址（极简模式未启动 `dbmw_mnt` 时不影响本地登录仲裁） |
| `7.Define_MANAGER_TCP_IP` / `8.Define_MANAGER_TCP_PORT` | `127.0.0.1` / `40403` | 上游 `df_manager_r` 地址 |
| `DBMW` / `Manager` / `Relay` 表项 | 见样例 | 各关联服务的 UDP 注册路由表 |

### 资源特征与注意事项

- **内存占用**：稳态约 `52 MB`（内置约 44 MB 固定对象/包缓冲池，无法通过配置文件缩小）。
- **Tick 参数**：消融实测调整 `Define_Tick_Count_Value` 不减少 CPU，保持默认 `30`。
- **启动顺序**：必须早于 `df_game_r` 启动。

## 配置样例

```ini
1.Define_Tick_Count_Value                       30
2.Define_Server_UDP_Port                        30303
3.Server_Group                                  3
4.Define_Server_TCP_Port                        30303
5.Define_DBMW_TCP_IP                            127.0.0.1
6.Define_DBMW_TCP_PORT                          20203
7.Define_MANAGER_TCP_IP                         127.0.0.1
8.Define_MANAGER_TCP_PORT                       40403
#-------|-------------|-------|---------------|------------------|
#Type   | Server Group| Index |  Server IP    | Server UDP Port  |
#-------|-------------|-------|---------------|------------------|
DBMW    2       3         200     127.0.0.1          20203
Manager 4       3         202     127.0.0.1          40403
Relay   1       3         200     127.0.0.1          7300
```
