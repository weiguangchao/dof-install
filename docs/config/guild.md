# guild

## 配置说明

`df_guild_r`（位于 `/home/neople/<大区名>/guild/`）负责公会创建、升级、技能、成员与解散等逻辑，监听 `30403` 端口（TCP/UDP），并通过 `dbmw_guild`（`20403`）读写数据库，仅在全量启动 `Game/run` 中启用。

以下端口与库名以默认大区 `3`（`siroco`）为例，每个大区独立运行一份，其他大区的取值见[大区与频道参考](../server-groups.md)。

### 配置文件路径

- `/home/neople/<大区名>/guild/cfg/guild.cfg`

### 关键参数说明

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `1.Define_Tick_Count_Value` | `30` | 帧率统计器采样基准（不控制工作线程休眠） |
| `2.Define_Server_UDP_Port` / `4.Define_Server_TCP_Port` | `30403` | 监听端口，须与 `game/cfg/server.template` 中的 `*_port_of_guild` 一致 |
| `3.Server_Group` | `SERVER_GROUP`（默认 `3`） | 大区编号，由 `dof.sh` 安装时替换 |
| `5.Define_DBMW_TCP_IP` / `6.Define_DBMW_TCP_PORT` | `127.0.0.1` / `20403` | 下游 `dbmw_guild` 的 TCP 连接地址 |
| `DBMW` 路由行 | `127.0.0.1 20403` | 下游 `dbmw_guild` 的 UDP 路由配置 |

### 资源特征与注意事项

- **内存占用**：稳态约 `52 MB`（内置固定 40 MB 对象缓冲池，无法通过配置文件缩小）。
- **启动顺序**：必须晚于 `dbmw_guild`、早于 `df_game_r` 启动；启动成功后 `df_game_r` 初始化日志会输出 `[!] Guild Server Connected`。

## 配置样例

```ini
1.Define_Tick_Count_Value                       30
2.Define_Server_UDP_Port                        30403
3.Server_Group                                  3
4.Define_Server_TCP_Port                        30403
5.Define_DBMW_TCP_IP                            127.0.0.1
6.Define_DBMW_TCP_PORT                          20403
#-------|-------------|-------|---------------|------------------|
#Type   | Server Group| Index |  Server IP    | Server UDP Port  |
#-------|-------------|-------|---------------|------------------|
DBMW    2      3         200       127.0.0.1          20403
```
