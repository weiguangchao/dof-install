# stun

## 配置说明

`df_stun_r`（位于 `/home/neople/stun/`）提供多人组队 P2P NAT 穿透辅助服务，按配置文件每行监听一个 UDP 端口，仅在全量启动 `Game/run` 中启用。

### 配置文件路径

- `/home/neople/stun/cfg/udp_server.cfg`

### 关键参数说明

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| 端口列表（每行一个端口号） | `2311`、`2312`、`2313` | 监听的三个 STUN UDP 端口，须与 `game/cfg/server.template` 中的三行 `stun_port` 一一对应 |

### 资源特征与注意事项

- **资源占用极低**：稳态内存仅约 `0.3 MB`、空载 CPU 为 `0%`，无需额外调优。

## 配置样例

```ini
2311
2312
2313
```
