# 服务端验证

执行 `/root/run`（或启动 Docker 容器）后，同时满足以下两项即说明 `df_game_r` 启动成功：

1. `/home/neople/game/log/<频道目录>/Log*.init`（例如 `siroco11`）或启动输出（Docker 场景可通过 `docker logs <容器名>` 查看）中出现五国 GeoIP 日志：

```text
GeoIP Allow Country Code : CN
GeoIP Allow Country Code : HK
GeoIP Allow Country Code : KR
GeoIP Allow Country Code : MO
GeoIP Allow Country Code : TW
```

2. 出现上述日志后，没有 `SIGSEGV` 日志（如 `Recv SIGSEGV signal`），且 `df_game_r` 进程保持存活。

## SELinux Enforcing 安装验证

在已启用 Enforcing 的 CentOS 7 测试机上，先备份原有数据库和游戏文件。使用同一版本的四个安装文件执行 `./dof.sh --local`，完成环境准备和重启后再次执行，选择一键搭建。安装前后均应确认 `getenforce` 输出 `Enforcing`。

安装完成后检查 MySQL 状态和文件标签。服务应为 `active`，所有路径都应通过 `matchpathcon -V` 校验。

```bash
systemctl is-active mysqld
matchpathcon -V /etc/my.cnf /var/lib/mysql /var/lib/mysql/ibdata1 \
    /var/lib/mysql/mysql.sock /var/log/mysqld.log
```

补齐 `/home/neople/game/` 下的 `df_game_r`、`Script.pvf` 和 `publickey.pem` 后，按上文验证启动。检查安装和启动期间的审计日志，确认无 MySQL 或游戏进程相关的 SELinux 拒绝记录。
