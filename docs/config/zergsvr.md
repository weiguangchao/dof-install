# zergsvr

## 配置说明

`zergsvr`（位于 `/home/neople/secsvr/zergsvr/`）是 TP 反外挂通信层的管道进程，与 [`secagent`](secagent.md) 同目录并共用 `framework.xml` 与 `zergsvrd.xml`。全量启动 `Game/run` 会先拉起 `./zergsvr -t30 -i1` 初始化 `ZERGPIPE.30.570011.MMAP` 管道文件，随后再拉起 `./secagent`（极简启动 `Game/run1` 不启动 `zergsvr`）。

### 配置文件路径

- `/home/neople/secsvr/zergsvr/cfg/zergsvrd.xml`：服务标识、管道缓冲与配置中心连接参数（与 [`secagent`](secagent.md) 共用）
- `/home/neople/secsvr/zergsvr/cfg/framework.xml`：事务池与任务线程池参数（与 [`secagent`](secagent.md) 共用）
- `/home/neople/secsvr/zergsvr/cfg/svcid.xml`：TP 内部服务 ID 与本地端口映射表

### 关键参数与优化说明

| 文件 | 参数 | 默认值 | 优化值 | 说明 |
| --- | --- | --- | --- | --- |
| `zergsvrd.xml` | `recv_pipe_len` / `send_pipe_len` / `error_pipe_len` | `52428800`（50 MB） | `4194304`（4 MB） | 决定 `ZERGPIPE.30.570011.MMAP` 大小，优化后从 101 MB 降至 8.1 MB |
| `zergsvrd.xml` | `get_svr_info_type` / `cfgsvr_cfg` | `cfgsvr` / 空 IP | 保持默认 | 独立私服无上游配置中心，`zergsvr` 在完成 `MMAP Pipe init success` 后会报 `Not pull config but get ip from cfgsvr (ret=290010039)` 并退出；因此全量 `Game/run` 启动 19 条命令后稳态常驻为 18 个游戏进程 |
| `framework.xml` | `trans_num_` / `task_thread_num_` | `1048576` / `100` | `16384` / `16` | 框架事务槽位与任务线程上限 |

### 注意事项

- **与原版一致的退出行为**：`zergsvr` 启动后初始化 MMAP 管道即退出属于无 `cfgsvr` 时的既有行为，不影响 `secagent` 与 `df_game_r` 正常协作。
- **配置迁移与 `.MMAP` 清理**：`dof.sh` 中的 `tune_secsvr_configs()` 在修改 XML 配置时会自动清理旧尺寸 `*.MMAP`，常规重启保留兼容映射文件；如手动调整管道大小，需自行删除旧的 `ZERGPIPE.30.570011.MMAP`。

## 配置样例

`zergsvrd.xml` 与 `framework.xml` 见 [`secagent.md`](secagent.md#配置样例)；本目录专用的 `svcid.xml` 如下：

### `secsvr/zergsvr/cfg/svcid.xml`

```xml
<?xml version="1.0" encoding="GBK" standalone="yes" ?>
<svcid_config>
	<service_num_> 6 </service_num_>
	<service_info_>
		<svr_type_> 31 </svr_type_>
		<svr_id_> 570001 </svr_id_>
		<svr_ip_> 127.0.0.1 </svr_ip_>
		<svr_port_> 9000 </svr_port_>
		<svr_idc_> 1 </svr_idc_>
		<svr_info_>  </svr_info_>
	</service_info_>
	<service_info_>
		<svr_type_> 2 </svr_type_>
		<svr_id_> 1 </svr_id_>
		<svr_ip_> 127.0.0.1 </svr_ip_>
		<svr_port_> 9001 </svr_port_>
		<svr_idc_> 1 </svr_idc_>
		<svr_info_>  </svr_info_>
	</service_info_>
	<service_info_>
		<svr_type_> 30 </svr_type_>
		<svr_id_> 570011 </svr_id_>
		<svr_ip_> 127.0.0.1 </svr_ip_>
		<svr_port_> 9000 </svr_port_>
		<svr_idc_> 1 </svr_idc_>
		<svr_info_>  </svr_info_>
	</service_info_>
	<service_info_>
		<svr_type_> 31 </svr_type_>
		<svr_id_> 570001 </svr_id_>
		<svr_ip_> 127.0.0.1 </svr_ip_>
		<svr_port_> 9000 </svr_port_>
		<svr_idc_> 1 </svr_idc_>
		<svr_info_>  </svr_info_>
	</service_info_>
	<service_info_>
		<svr_type_> 2 </svr_type_>
		<svr_id_> 1 </svr_id_>
		<svr_ip_> 127.0.0.1 </svr_ip_>
		<svr_port_> 9001 </svr_port_>
		<svr_idc_> 1 </svr_idc_>
		<svr_info_>  </svr_info_>
	</service_info_>
	<service_info_>
		<svr_type_> 30 </svr_type_>
		<svr_id_> 570011 </svr_id_>
		<svr_ip_> 127.0.0.1 </svr_ip_>
		<svr_port_> 9000 </svr_port_>
		<svr_idc_> 1 </svr_idc_>
		<svr_info_>  </svr_info_>
	</service_info_>
</svcid_config>
```
