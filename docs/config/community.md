# community

## 配置说明

`df_community_r`（位于 `/home/neople/community/`）提供决斗场与社区交互支持，监听本机 `127.0.0.1:31100` 端口，仅在全量启动 `Game/run` 中启用。

### 配置文件路径

- `/home/neople/community/cfg/community.cfg`

### 关键参数说明

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `ip` | `127.0.0.1` | 绑定监听地址，须与 `game/cfg/server.template` 中的 `community_server_ip` 一致 |
| `port` | `31100` | 监听端口，须与 `community_server_port` 一致 |

### 资源特征与注意事项

- **资源占用极低**：稳态内存仅约 `0.3 MB`、单线程运行，空载 CPU 接近 `0%`，无需额外调优。

## 配置样例

```ini
ip=127.0.0.1
port = 31100
```
