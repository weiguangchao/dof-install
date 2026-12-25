# secagent

## 配置说明

`secagent`（位于 `/home/neople/secsvr/zergsvr/`）是 TP 安全代理核心服务，通过 `/dev/shm/sec/tss_sdk_bus_*` 共享内存与游戏频道进程 `df_game_r` 通信，是客户端登录进频道的必需组件（全量 `run` 与极简 `run1` 均启用）。

### 配置文件路径

- `/home/neople/secsvr/zergsvr/cfg/secagent_config.xml`：用户表容量、游戏频道共享内存通道数及校验开关
- `/home/neople/secsvr/zergsvr/cfg/framework.xml`：通用框架事务池与任务线程配置
- `/home/neople/secsvr/zergsvr/cfg/zergsvrd.xml`：进程间 MMAP 管道缓冲配置

### 关键参数与优化说明

| 文件 | 参数 | 默认值 | 优化值 | 说明 |
| --- | --- | --- | --- | --- |
| `secagent_config.xml` | `gamesvr_channel_num_` | `12` | `2`（开启 3 个及以上频道时为频道总数） | 在 `/dev/shm/sec/` 下预创建 `tss_sdk_bus_1..N`，每个通道固定占 16 MB 不可换出 tmpfs 内存。单频道场景仅挂载 `tss_sdk_bus_1`，调整为 `2` 可兼顾双频道并直接释放 160 MB `/dev/shm` |
| `secagent_config.xml` | `table_node_num_` | `1000000` | `10000` | 在线用户表节点上限，默认预分配 331 MB `PLAT_USER_INFO_.MMAP`。调整为 `10000`（支持 1 万并发在线）后文件缩减至 4.1 MB |
| `secagent_config.xml` | `if_restore_user_info_` | `1` | `1` | 启动时尝试从 `PLAT_USER_INFO_.MMAP` 恢复用户表状态 |
| `framework.xml` | `trans_num_` | `1048576` | `16384` | 框架事务槽位总数，默认占用约 50 MB 匿名堆内存 |
| `framework.xml` | `task_thread_num_` | `100` | `16` | 异步任务线程池数量上限 |
| `zergsvrd.xml` | `recv_pipe_len` / `send_pipe_len` / `error_pipe_len` | `52428800`（50 MB） | `4194304`（4 MB） | 决定 `ZERGPIPE.30.570011.MMAP` 大小，从 101 MB 降至 8.1 MB |

### 实测效果与注意事项

- **消融实测收益**：保持默认 `MySQL/my.cnf` 与全量 18 进程不变，`secagent` 内存占用（PSS+Swap）从 `258.8 MB` 降至 `45.6 MB`（`-82.4%`），虚拟内存从 `714.5 MB` 降至 `86.1 MB`，`/dev/shm` 从 `192.1 MB` 降至 `32.0 MB`，登录延迟无倒退。
- **修改配置前必须清理旧 `.MMAP`**：由于 `if_restore_user_info_=1`，修改 `table_node_num_` 或管道长度后若磁盘残留旧尺寸 `PLAT_USER_INFO_.MMAP` / `ZERGPIPE.*.MMAP`，`secagent` 会报错 `user mngr init error, ret=300020` 并退出。`dof.sh` 中的 `tune_secsvr_configs()` 会在配置发生变更时自动清理不兼容的 `*.MMAP`，而常规重启（`Game/run` / `Game/run1`）会保留兼容的映射文件；若手动修改参数，需自行删除旧 `*.MMAP` 并清理 `/dev/shm/sec`。
- **多频道扩容**：`dof.sh` 按开启的频道总数自动设置该值；若手动增加频道使 `df_game_r` 总数超过它，须将 `gamesvr_channel_num_` 上调至不小于实际频道数；永久单频道场景可进一步调为 `1`（再省 16 MB `/dev/shm`）。
- **高并发场景**：`table_node_num_=10000` 与 `trans_num_=16384` 面向单机与千人级私服；数千人以上高并发公服需按在线人数等比例调高。
- **安装脚本落地**：仓库 `.gitignore` 忽略 `zergsvr` 目录，由 `dof.sh` 中的 `tune_secsvr_configs()` 在安装阶段自动写入优化值。

## 配置样例

### `secsvr/zergsvr/cfg/secagent_config.xml`

```xml
<config __version="1">
	<is_for_mmog_>1</is_for_mmog_>
	<if_restore_gmsvr_channel_>1</if_restore_gmsvr_channel_>
	<if_restore_dpsdk_channel_>1</if_restore_dpsdk_channel_>
	<if_restore_user_info_>1</if_restore_user_info_>
	<log_priority_>4</log_priority_>
	<expire_time_>300</expire_time_>
	<table_node_num_>10000</table_node_num_>
	<exe_path_>game.exe</exe_path_>
	<dp_config_path_>dp_config.xml</dp_config_path_>
	<report_statistic_time_>5000</report_statistic_time_>
	<restrict_file_>./cfg/restrict.txt</restrict_file_>
	<crypt_checker_conf_>
		<is_use_>1</is_use_>
		<crypt_test_gap_>75</crypt_test_gap_>
		<up_cmdlist_info_>
			<cmd_list_count_>5</cmd_list_count_>
			<cmd_>32 26 27 43 101</cmd_>
		</up_cmdlist_info_>
		<down_cmdlist_info_>
			<cmd_list_count_>1</cmd_list_count_>
			<cmd_>33</cmd_>
		</down_cmdlist_info_>
		<dib_base_path_>./cfg/dib/</dib_base_path_>a
		<exe_path_>./cfg/game.exe</exe_path_>
	</crypt_checker_conf_>
	<if_rpcode_with_key_>1</if_rpcode_with_key_>
	<max_package_size_>0</max_package_size_>
	<rpcode_keyinfo_key_>staticencryptkey</rpcode_keyinfo_key_>
	<if_open_cs_channel_>0</if_open_cs_channel_>
	<sanlix_checker_conf_>
		<is_use_>0</is_use_>
		<is_distribute_tenparty_data_>0</is_distribute_tenparty_data_>
		<tp_data_path_>./cfg/base_cfg/Tenparty.dat</tp_data_path_>
		<is_distribute_ts_data_>1</is_distribute_ts_data_>
		<ts_data_path_>./cfg/sanlix/TS0001.dat</ts_data_path_>
		<is_distribute_te_data_>0</is_distribute_te_data_>
		<te_data_path_>./cfg/base_cfg/TE0001.dat</te_data_path_>
		<is_distribute_tk_data_>0</is_distribute_tk_data_>
		<tk_data_path_>./cfg/base_cfg/TK0001.dat</tk_data_path_>
	</sanlix_checker_conf_>
	<if_check_rpcode_hash_>1</if_check_rpcode_hash_>
	<gamesvr_channel_num_>2</gamesvr_channel_num_>
	<channel_recv_times_>1</channel_recv_times_>
</config>
```

### `secsvr/zergsvr/cfg/framework.xml`

```xml
<?xml version="1.0" encoding="GBK" standalone="yes" ?>

<framework_config __version="1">
    <trans_info_>
        <trans_num_>16384 </trans_num_>
        <trans_cmd_num_>2048 </trans_cmd_num_>
        <func_cmd_num_>2048 </func_cmd_num_>
    </trans_info_>

    <task_info_>
        <task_thread_num_>16 </task_thread_num_>
        <task_thread_stack_size_>2097152 </task_thread_stack_size_>
    </task_info_>

    <log_info_>
        <log_output_>1 </log_output_>
        <log_div_type_>205 </log_div_type_>
        <max_log_file_num_>10 </max_log_file_num_>
        <max_log_file_size_>2048000000 </max_log_file_size_>
        <bill_output_>3 </bill_output_>
        <bill_div_type_>205 </bill_div_type_>
        <max_bill_file_num_>10 </max_bill_file_num_>
        <max_bill_file_size_>2048000000 </max_bill_file_size_>
    </log_info_>
</framework_config>
```

### `secsvr/zergsvr/cfg/zergsvrd.xml`

```xml
<zerg_config __version="1">
	<self_cfg>
		<self_svr_info>
			<svr_type>30</svr_type>
			<svr_id>570011</svr_id>
			<use_encrypt>0x0</use_encrypt>
		</self_svr_info>
		<slave_svr_count>0x0</slave_svr_count>
	</self_cfg>
	<log_cfg>
		<log_level>info</log_level>
	</log_cfg>
	<comm_cfg>
		<max_frame_len>64512</max_frame_len>
		<accept_send_buf_size>32</accept_send_buf_size>
		<connect_timeout>15</connect_timeout>
		<recv_timeout>0</recv_timeout>
		<is_proxy>0x0</is_proxy>
		<max_accept_svr>1024</max_accept_svr>
		<is_lock_pipe>0x0</is_lock_pipe>
		<retry_error>0x3</retry_error>
		<recv_pipe_len>4194304</recv_pipe_len>
		<send_pipe_len>4194304</send_pipe_len>
		<error_pipe_len>4194304</error_pipe_len>
		<insurance>0x1</insurance>
		<opt_key1/>
		<opt_key2/>
		<get_svr_info_type>cfgsvr</get_svr_info_type>
	</comm_cfg>
	<cfgsvr_cfg>
		<svr_info>
			<svr_type>0</svr_type>
			<svr_id>0</svr_id>
			<use_encrypt>0x0</use_encrypt>
		</svr_info>
		<svr_ip/>
		<svr_port>0</svr_port>
	</cfgsvr_cfg>
	<console_cfg>
		<use_console>0x0</use_console>
		<console_ip>127.0.0.1</console_ip>
		<console_port>8001</console_port>
	</console_cfg>
	<check_cfg>
		<check_frame>0x0</check_frame>
		<check_rcvid>0x0</check_rcvid>
		<num_snd_type>0x3</num_snd_type>
		<allow_snd_types>0 0 0</allow_snd_types>
	</check_cfg>
	<auto_connect_cfg>
		<auto_connect_num>2</auto_connect_num>
		<auto_connect_svrs>
			<main_svr>
				<svr_type>31</svr_type>
				<svr_id>570001</svr_id>
				<use_encrypt>0</use_encrypt>
			</main_svr>
			<backup_svr>
				<use_encrypt>0</use_encrypt>
			</backup_svr>
		</auto_connect_svrs>
		<auto_connect_svrs>
			<main_svr>
				<svr_type>2</svr_type>
				<svr_id>1</svr_id>
				<use_encrypt>0</use_encrypt>
			</main_svr>
			<backup_svr>
				<svr_type>0</svr_type>
				<svr_id>0</svr_id>
				<use_encrypt>0</use_encrypt>
			</backup_svr>
		</auto_connect_svrs>
	</auto_connect_cfg>
	<restrict_cfg>
		<allow_ips/>
		<reject_ips/>
	</restrict_cfg>
	<monitor_cfg>
		<monitor_num>0</monitor_num>
	</monitor_cfg>
</zerg_config>
```
