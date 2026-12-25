# coserver

## 配置说明

`df_coserver_r`（位于 `/home/neople/coserver/`）负责大区重复登录校验（DoubleCheck）与跨频道协同，所有大区共用一个进程，按大区各监听一个 UDP 端口（`30701`~`30706`）。大区所在服务器仅在全量启动 `Game/run` 中启用；单独部署的入口始终启用。

它负责检查跨大区的重复登录，因此全服只能运行一份。大区分到多台服务器时由入口运行，见[多机部署](../deploy/distributed.md#重复登录)。

### 配置文件路径

- `/home/neople/coserver/cfg/coserver.cfg`
- `/home/neople/coserver/table/server_config.tbl`（每个已部署的频道一行，未列出的频道会被忽略；启动脚本按主库的 `d_channel.dof_game_channel` 刷新，手工修改会被覆盖）

### 关键参数说明

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `1.Define_Tick_Count_Value` | `30` | 帧率统计器采样基准（不控制内部工作线程的休眠间隔） |
| `1`~`6`（大区号） | `30701`~`30706` | 各大区对应的 UDP 监听端口，未部署的大区也会监听，须与 `game/cfg/server.template` 中的 `udp_port_of_doublecheck` 一致 |

### 资源特征与注意事项

- **内存与 CPU 特征**：稳态内存仅约 `6.5 MB`，但进程内部包含 12 个常驻轮询线程，在全量空载下 `top` 单核采样 CPU 约 `21%`（整机系统 CPU 占用约 `1~2%`）。
- **Tick 参数消融结论**：反汇编与跳过 5 秒启动休眠（`Sleep_Ext(5,0)`）后的稳态实测表明，将 `Define_Tick_Count_Value` 改为 `10`、`30` 或 `100` 对 CPU 占用无改善，保持默认 `30` 即可。

## 配置样例

```ini
1.Define_Tick_Count_Value			30
# Server Group UDP Port
1				30701
2				30702
3				30703
4				30704
5				30705
6				30706
```
