# 标准独立部署

把所有后端组件装在一台服务器上。本文可以单独使用，按顺序执行即可完成安装。要把组件分到多台服务器，见[多机部署](https://github.com/weiguangchao/dof-install/blob/main/docs/deploy/distributed.md)。

## 准备

服务器需要满足：

- CentOS 7 x86_64，使用 `root` 用户，所有命令都在 `/root` 目录执行。
- 根分区至少有 12 GB 可用空间，可以访问外网。安装依赖要用 yum，离线准备安装包时也需要联网。
- 内存按 4 GB + 每个大区 0.5 GB + 每个频道 0.6 GB 估算，例如 1 个大区 1 个频道约需 5.1 GB。低于估算值时频道可能被系统杀掉。系统没有 swap 时，脚本会自动创建：内存低于 4 GB 建 6 GB，其余建 4 GB。swap 只作缓冲，不能代替内存。

安装前先确定：

- **服务器 IP**：给玩家连接的 IP，下文以 `1.2.3.4` 为例，请换成实际的 IP。
- **大区和频道**：默认是希洛克 11 频道。

安装包不含以下三个文件，需自行准备，缺少任何一个都无法启动：

| 文件 | 说明 |
| --- | --- |
| `df_game_r` | 频道服务端程序 |
| `Script.pvf` | 游戏脚本，须与客户端版本一致 |
| `publickey.pem` | 登录公钥，须与登录网关使用的私钥配对 |

## 下载安装包

安装包发布在 [GitHub Releases](https://github.com/weiguangchao/dof-install/releases/latest)：

| 文件 | 内容 | 下载地址 |
| --- | --- | --- |
| `dof.sh` | 安装脚本 | <https://github.com/weiguangchao/dof-install/releases/latest/download/dof.sh> |
| `Game.tar.gz` | 服务端组件与数据库初始化脚本 | <https://github.com/weiguangchao/dof-install/releases/latest/download/Game.tar.gz> |
| `MySQL.tar.gz` | MySQL 5.7 安装包 | <https://github.com/weiguangchao/dof-install/releases/latest/download/MySQL.tar.gz> |
| `SHA256SUMS` | 上面三个文件的校验清单 | <https://github.com/weiguangchao/dof-install/releases/latest/download/SHA256SUMS> |

**联网安装**只需下载 `dof.sh`，其余文件由脚本自动下载并校验。在服务器上执行：

```bash
cd /root &&
base=https://github.com/weiguangchao/dof-install/releases/latest/download &&
curl -fL "$base/dof.sh" -o dof.sh.new &&
curl -fL "$base/SHA256SUMS" -o SHA256SUMS.new &&
awk '$2 == "dof.sh" {print $1 "  dof.sh.new"}' SHA256SUMS.new | sha256sum -c - &&
mv -f SHA256SUMS.new SHA256SUMS &&
mv -f dof.sh.new dof.sh &&
chmod +x dof.sh
```

**服务器访问 GitHub 较慢时**，在其他电脑上下载同一版本的全部四个文件，上传到服务器的 `/root`，校验通过后再安装：

```bash
cd /root && sha256sum -c SHA256SUMS && chmod +x dof.sh
```

用这种方式时，下文每条 `./dof.sh` 命令都要加上 `--local`，包括重启后再次执行时。

## 安装

命令安装和菜单安装结果相同，任选一种，都要执行两次：

1. **首次运行**：准备系统环境，然后**重启服务器**（命令安装 10 秒后自动重启，菜单安装按提示按键继续和重启）。通过 SSH 执行时连接会断开，退出码 `255` 属于正常。
2. **重启后再次执行同一条命令**：完成安装。命令安装最后输出“安装完成”且退出码为 `0` 即为成功。

**命令安装**，全程不提问，适合由 Agent 或脚本执行：

```bash
# 默认希洛克 11 频道
cd /root && ./dof.sh -m standalone --server-ip 1.2.3.4
```

```bash
# 或指定大区和频道：卡恩 11 频道，希洛克 11、12 频道和 52 决斗场
cd /root && ./dof.sh -m standalone --server-ip 1.2.3.4 --region 1:11 --region 3:11,12,52
```

参数有误，或本机已有数据库时会直接退出，不改动已有数据。

**菜单安装**：

```bash
cd /root && ./dof.sh
```

选择 `1) 一键搭建`，依次输入服务器 IP、大区和频道。大区和频道可直接回车使用默认值。

大区和频道编号：

| 大区编号 | 大区 | 大区名 |
| --- | --- | --- |
| 1 | 卡恩 | `cain` |
| 2 | 狄瑞吉 | `diregie` |
| 3 | 希洛克 | `siroco` |
| 4 | 普雷 | `prey` |
| 5 | 凯西亚斯 | `casillas` |
| 6 | 赫尔德 | `hilder` |

| 频道 | 类型 | 可用大区 |
| --- | --- | --- |
| 1 | 亡者峡谷，默认已通过内置补丁跳过启动清表与导表 | 全部 |
| 6、7 | 交易频道 | 全部 |
| 11~39 | 普通频道 | 全部 |
| 52~56 | 决斗场，要从普通频道进入，需同时开启至少一个 11~39 频道 | 仅希洛克 |

`--region 3:11-15,52` 表示希洛克的 11~15 频道和 52 决斗场，多个大区重复写 `--region`。更多说明见[大区与频道参考](https://github.com/weiguangchao/dof-install/blob/main/docs/server-groups.md)。

## 放入游戏文件

把 `df_game_r`、`Script.pvf` 和 `publickey.pem` 放到 `/home/neople/game/`，确认三个文件都在且 `df_game_r` 具备可执行权限：

```bash
chmod +x /home/neople/game/df_game_r && ls -l /home/neople/game/{df_game_r,Script.pvf,publickey.pem}
```

## 开放端口

端口规则：`G` 为大区编号，`CC` 为两位频道号，例如希洛克 11 频道的 `G00CC` 是 `30011`。

| 端口 | 用途 | 是否必须 |
| --- | --- | --- |
| `7001`(TCP) | 选区选频道 | 必须 |
| 每个频道的 `G00CC`(TCP) | 进入频道 | 必须 |
| 每个频道的 `G10CC`(UDP)、每个大区的 `7G00`(TCP、UDP)、`2311`~`2313`(UDP) | 组队和决斗 | 需要时开放 |

先执行 `systemctl is-active firewalld`，输出 `active` 时需要放行，否则跳过。以希洛克 11 频道为例：

```bash
for port in 7001/tcp 30011/tcp 31011/udp 7300/tcp 7300/udp 2311-2313/udp; do
    firewall-cmd --permanent --add-port=$port
done
firewall-cmd --reload
```

云服务器还要在安全组中放行同样的端口。不要对公网开放 `3306`。

## 启动与验证

```bash
cd /root && nohup ./run >run.log 2>&1 </dev/null &
```

通过 `ssh 主机 '命令'` 这类非交互方式执行时，SSH 可能要等 `./run` 跑完才返回。改用下面的写法可立即返回：

```bash
cd /root && (setsid nohup ./run >run.log 2>&1 </dev/null &)
```

`./run` 先依次启动配套服务，约 40 秒后才启动频道，在此之前没有频道日志。频道加载还需要几十秒到几分钟，内存不足时更久，启动日志在 `/root/run.log`。频道进程名为大区名加两位频道号，例如 `siroco11`。对每个频道检查：

```bash
# 每个频道至少 5 条。为 0 或提示 No such file or directory 说明仍在启动，稍后再查
grep -ac 'GeoIP Allow Country Code' /home/neople/game/log/*/Log*.init

# 每个频道都应有一个进程
pgrep -a df_game_r

# 没有输出为正常，此时退出码为 1
grep -la SIGSEGV /home/neople/game/log/*/*
```

再确认选区端口已监听：

```bash
ss -lnt | grep ':7001 '
```

以上都正常，说明服务端安装完成。停止服务端执行 `cd /root && ./stop`。

玩家登录还需要登录网关和登录器，不在本项目范围内，网关可使用 [dof-gateway](https://github.com/weiguangchao/dof-gateway)。脚本随机生成的 GM 数据库账号保存在 `/root/gm_user`，格式为 `用户名:密码`。

## 重装与维护

重装前先执行 `./stop`，并用菜单 5 备份数据库。

```bash
# 只重装服务端，保留数据库，例如增减频道
./dof.sh -m standalone -r server --server-ip 1.2.3.4 --region 3:11-15

# 清空数据库，全部重装
./dof.sh -m standalone --server-ip 1.2.3.4 --reset-db
```

- 重装服务端会删除并重建 `/home/neople`，需重新放入三个游戏文件，手动改过的配置也要重新修改。
- `--region` 要写全，没写到的大区和频道会移除，它们的数据库仍然保留。
- 菜单 1 和 3 发现已有数据库时，要输入 `yes` 才会清空。

更换 IP、备份、恢复和清理日志使用菜单 4~7。菜单只用于标准独立部署。

## 参数

| 参数 | 取值 | 含义 |
| --- | --- | --- |
| `-m, --mode` | `standalone` | 标准独立部署，必填 |
| `-r, --role` | `db` | 只装 MySQL 数据库，对应菜单 3 |
| | `server` | 只装全部服务端组件，对应菜单 2 |
| | 不写 | 等于 `db,server`，对应菜单 1 |
| `--server-ip` | 一个 IPv4 | 给玩家连接的 IP，安装 `server` 时必填 |
| `--region` | `大区:频道` | 要开启的大区和频道，可重复写，默认 `3:11` |
| `--reset-db` | 不带值 | 清空本机全部数据库后重装。不写则发现已有数据库时拒绝重装数据库 |
| `--local` | 不带值 | 使用 `/root` 下的本地安装包，不下载。不写则从 GitHub 下载缺失或校验不符的安装包 |
| `-h, --help` | 不带值 | 显示帮助 |
