# 服务端验证

执行 `/root/run` 启动服务端后，同时满足以下两项即说明 `df_game_r` 启动成功：

1. `/home/neople/game/log/<频道目录>/Log*.init`（例如 `siroco11`）或启动输出中出现五国 GeoIP 日志：

```text
GeoIP Allow Country Code : CN
GeoIP Allow Country Code : HK
GeoIP Allow Country Code : KR
GeoIP Allow Country Code : MO
GeoIP Allow Country Code : TW
```

2. 出现上述日志后，没有 `SIGSEGV` 日志（如 `Recv SIGSEGV signal`），且 `df_game_r` 进程保持存活。
