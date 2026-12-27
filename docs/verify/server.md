# 服务端验证

执行 `/root/run` 启动服务端后，同时满足以下两项即说明 `df_game_r` 启动成功。部署多个大区时，每个频道都要检查：

1. `/home/neople/game/log/<频道目录>/Log*.init`（例如 `siroco11`）或启动输出中出现五国 GeoIP 日志：

```text
GeoIP Allow Country Code : CN
GeoIP Allow Country Code : HK
GeoIP Allow Country Code : KR
GeoIP Allow Country Code : MO
GeoIP Allow Country Code : TW
```

   除希洛克外的大区还会多一条国家码为空的日志，用于放行内网 IP。

2. 出现上述日志后，没有 `SIGSEGV` 日志（如 `Recv SIGSEGV signal`），且 `df_game_r` 进程保持存活。

服务端运行日志（`/root/run.log` 及 `/home/neople/game/log/*/*`）包含韩文 EUC-KR 等非 UTF-8 字节：

- 使用 `grep` 检索日志时必须带 `-a`（强制文本模式，避免被误判为二进制文件），例如：

```bash
grep -ac 'GeoIP Allow Country Code' /home/neople/game/log/*/Log*.init
grep -la SIGSEGV /home/neople/game/log/*/*
```

- 自动化脚本读取日志时需使用容错解码（如 Python 的 `encoding="utf-8", errors="replace"`）。

## SELinux Enforcing 安装验证

在已启用 Enforcing 的 CentOS 7 测试机上，先备份原有数据库和游戏文件。使用同一版本的四个安装文件执行 `./dof.sh --local`，完成环境准备和重启后再次执行，选择一键搭建。也可以执行 `./dof.sh --local -m standalone --server-ip <IP>`，重启后再执行一次。安装前后均应确认 `getenforce` 输出 `Enforcing`。

安装完成后检查 MySQL 状态和文件标签。服务应为 `active`，所有路径都应通过 `matchpathcon -V` 校验。

```bash
systemctl is-active mysqld
matchpathcon -V /etc/my.cnf /var/lib/mysql /var/lib/mysql/ibdata1 \
    /var/lib/mysql/mysql.sock /var/log/mysqld.log
```

补齐 `/home/neople/game/` 下的 `df_game_r`、`Script.pvf` 和 `publickey.pem` 后，按上文验证启动。检查安装和启动期间的审计日志，确认无 MySQL 或游戏进程相关的 SELinux 拒绝记录。
