# statics

## 配置说明

`df_statics_r`（位于 `/home/neople/<大区名>/statics/`）负责采集在线统计与运维上报数据，监听 `30503` UDP 端口，仅在全量启动 `Game/run` 中启用。

以下端口与库名以默认大区 `3`（`siroco`）为例，每个大区独立运行一份，其他大区的取值见[大区与频道参考](../server-groups.md)。

### 配置文件路径

- `/home/neople/<大区名>/statics/cfg/statics.cfg`

### 关键参数说明

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `1.Define_Tick_Count_Value` | `30` | 帧率统计器采样基准（保持默认） |
| `2.Define_Server_UDP_Port` | `30503` | 监听的 UDP 端口，须与 `game/cfg/server.template` 中的 `udp_port_of_statistic` 一致 |
| `3.Server_Group` | `SERVER_GROUP`（默认 `3`） | 大区编号，由 `dof.sh` 安装时替换 |

### 资源特征与注意事项

- **资源占用极低**：稳态内存仅约 `0.5 MB`、单线程运行，无需额外调优。

## 配置样例

```ini
1.Define_Tick_Count_Value                       30
2.Define_Server_UDP_Port                        30503
3.Server_Group                                  3
```
