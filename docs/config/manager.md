# manager

## 配置说明

`df_manager_r`（位于 `/home/neople/manager/`）是大区管理协同服务，监听 `40403` 端口（TCP/UDP），所有大区共用一个进程，供各大区的 `df_monitor_r` 连接上报状态，仅在全量启动 `Game/run` 中启用。

### 配置文件路径

- `/home/neople/manager/cfg/manager.cfg`
- `/home/neople/manager/table/server_config.tbl`（每个大区的 `df_monitor_r` 一行，`Index` 为大区编号）

### 关键参数说明

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `1.Define_Tick_Count_Value` | `30` | 帧率统计器采样基准（保持默认） |
| `2.Define_Server_UDP_Port` / `3.Define_Server_TCP_Port` | `40403` | 监听端口，须与 `monitor/cfg/monitor.cfg` 中的 `Define_MANAGER_TCP_PORT` 一致 |

### 资源特征与注意事项

- **内存占用**：稳态约 `51~53 MB`（内置约 44 MB 固定缓冲池），配置文件无内存调优项。

## 配置样例

```ini
1.Define_Tick_Count_Value                       30
2.Define_Server_UDP_Port                        40403
3.Define_Server_TCP_Port                        40403
```
