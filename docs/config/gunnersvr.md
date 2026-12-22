# gunnersvr

## 配置说明

`gunnersvr`（位于 `/home/neople/secsvr/gunnersvr/`）是 TP 反外挂体系的监控上报服务，仅在全量启动 `Game/run` 中启用（极简启动 `Game/run1` 不启动）。

### 配置文件路径

- `/home/neople/secsvr/gunnersvr/cfg/framework.xml`：通用框架事务池与任务线程配置
- `/home/neople/secsvr/gunnersvr/cfg/zergsvrd.xml`：进程间 MMAP 管道缓冲配置
- `/home/neople/secsvr/gunnersvr/cfg/gunnersvr_config.xml`：日志级别与监控上报目标地址

### 关键参数与优化说明

| 文件 | 参数 | 默认值 | 优化值 | 说明 |
| --- | --- | --- | --- | --- |
| `framework.xml` | `trans_num_` | `1048576` | `16384` | 框架事务槽位总数，默认预分配约 43 MB 匿名堆内存 |
| `framework.xml` | `task_thread_num_` | `100` | `16` | 任务线程池数量上限 |
| `zergsvrd.xml` | `recv_pipe_len` / `send_pipe_len` / `error_pipe_len` | `52428800`（50 MB） | `4194304`（4 MB） | 决定 `ZERGPIPE.7.570016.MMAP` 大小，从 101 MB 降至 8.1 MB |
| `gunnersvr_config.xml` | `log_priority_` | `0x3` | `0x3` | 日志级别（`1=trace 2=debug 3=info 4=error 5=alert 6=fatal`） |

### 实测效果与注意事项

- **消融实测收益**：`gunnersvr` 内存占用（PSS+Swap）从 `54.7 MB` 降至 `11.4 MB`（`-79.2%`），虚拟内存从 `162.2 MB` 降至 `26.9 MB`，`ZERGPIPE.7.570016.MMAP` 从 `101 MB` 降至 `8.1 MB`。
- **清理旧 `.MMAP`**：修改管道长度后需清理旧尺寸的 `/home/neople/secsvr/gunnersvr/*.MMAP`，`dof.sh` 中的 `tune_secsvr_configs()` 会在配置变更时自动清理，常规重启保留兼容映射文件。
- **安装脚本落地**：仓库 `.gitignore` 忽略 `gunnersvr` 目录，由 `dof.sh` 中的 `tune_secsvr_configs()` 在安装时自动写入优化参数。

## 配置样例

### `secsvr/gunnersvr/cfg/framework.xml`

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

### `secsvr/gunnersvr/cfg/zergsvrd.xml`

```xml
<zerg_config __version="1">
	<self_cfg>
		<self_svr_info>
			<svr_type>7</svr_type>
			<svr_id>570016</svr_id>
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
		<auto_connect_num>0</auto_connect_num>
		<auto_connect_svrs>
			<main_svr>
				<svr_type>0</svr_type>
				<svr_id>0</svr_id>
				<use_encrypt>0x0</use_encrypt>
			</main_svr>
			<backup_svr>
				<svr_type>0</svr_type>
				<svr_id>0</svr_id>
				<use_encrypt>0x0</use_encrypt>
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

### `secsvr/gunnersvr/cfg/gunnersvr_config.xml`

```xml
<?xml version="1.0" encoding="GBK" standalone="yes" ?>

<config __version="1">
    <log_priority_>0x3</log_priority_>

    <monitor_addr_>
        <ip_>127.0.0.1</ip_>
        <port_>9000</port_>
    </monitor_addr_>

    <default_monitor_addr_>
         <app_id_>0</app_id_>
         <net_addr_>
              <ip_>127.0.0.1</ip_>
              <port_>9000</port_>
         </net_addr_>
    </default_monitor_addr_>

    <monitor_info_count_>0</monitor_info_count_>
    <monitor_info_>
         <app_id_>5</app_id_>
         <net_addr_>
              <ip_>127.0.0.1</ip_>
              <port_>9000</port_>
         </net_addr_>
    </monitor_info_>
    <monitor_info_>
         <app_id_>3</app_id_>
         <net_addr_>
              <ip_>127.0.0.1</ip_>
              <port_>9000</port_>
         </net_addr_>
    </monitor_info_>
</config>
```
