# 多机部署

把后端组件分到多台服务器，每台用 `-r` 指定装什么。本文可以单独使用，按顺序执行即可完成安装。所有组件装在一台时，见[标准独立部署](https://github.com/weiguangchao/dof-install/blob/main/docs/deploy/standalone.md)。

| 角色 | 装什么 | 数量 |
| --- | --- | --- |
| `db` | MySQL 数据库，可作主库、大区库或两者兼任 | 至少 1 份 |
| `entry` | 入口：选区选频道（`df_channel_r`、`df_bridge_r`）和跨大区重复登录检查（`df_coserver_r`） | 全服 1 份 |
| `region` | 大区：指定的频道，以及拍卖、公会、中继等配套服务 | 每个大区 1 份 |

- 主库存放账号、频道、公会等全服共用的数据，全服只有一个。大区库存放一个大区的角色、点券和拍卖行，每个大区一份，见[数据库](https://github.com/weiguangchao/dof-install/blob/main/docs/server-groups.md#数据库)。
- 一台服务器可以运行多个大区，但同一大区的频道不能分到多台，也不能同时在两台服务器上运行，否则玩家可能连到错误的那台。
- 脚本只提供多机部署的安装命令，菜单不可用。标准独立部署和多机部署不能装在同一台服务器上。

## 准备

每台服务器需要满足：

- CentOS 7 x86_64，使用 `root` 用户，所有命令都在 `/root` 目录执行。
- 根分区至少有 12 GB 可用空间，可以访问外网。安装依赖要用 yum，离线准备安装包时也需要联网。
- 运行大区的服务器，内存按 1.5 GB + 每个大区 0.5 GB + 每个频道 0.6 GB 估算，同时装入口的再加 2.5 GB。例如下文的 B 有 3 个频道，约需 3.8 GB，建议配 4 GB。只装主库和入口的服务器约需 4 GB。低于估算值时频道可能被系统杀掉。系统没有 swap 时，脚本会自动创建：内存低于 4 GB 建 6 GB，其余建 4 GB。swap 只作缓冲，不能代替内存。

安装前先确定：

- **每台服务器的角色和 IP**。各服务器应处于同一内网。下文以两台为例，请换成实际的 IP：

  | 服务器 | 角色 | 内网 IP | 玩家连接的 IP |
  | --- | --- | --- | --- |
  | A | 主库、入口 | `10.0.0.1` | `1.2.3.4` |
  | B | 希洛克、希洛克大区库 | `10.0.0.2` | `1.2.3.5` |

- **大区和频道**：下文以希洛克 11、12 频道和 52 决斗场为例。

安装包不含以下三个文件，需自行准备，缺少任何一个都无法启动：

| 文件 | 说明 |
| --- | --- |
| `df_game_r` | 频道服务端程序 |
| `Script.pvf` | 游戏脚本，须与客户端版本一致 |
| `publickey.pem` | 登录公钥，须与登录网关使用的私钥配对 |

只有运行大区的服务器（B）需要这三个文件。

## 下载安装包

安装包发布在 [GitHub Releases](https://github.com/weiguangchao/dof-install/releases/latest)：

| 文件 | 内容 | 下载地址 |
| --- | --- | --- |
| `dof.sh` | 安装脚本 | <https://github.com/weiguangchao/dof-install/releases/latest/download/dof.sh> |
| `Game.tar.gz` | 服务端组件与数据库初始化脚本 | <https://github.com/weiguangchao/dof-install/releases/latest/download/Game.tar.gz> |
| `MySQL.tar.gz` | MySQL 5.7 安装包 | <https://github.com/weiguangchao/dof-install/releases/latest/download/MySQL.tar.gz> |
| `SHA256SUMS` | 上面三个文件的校验清单 | <https://github.com/weiguangchao/dof-install/releases/latest/download/SHA256SUMS> |

**联网安装**只需下载 `dof.sh`，其余文件由脚本自动下载并校验。**每台服务器**都要执行：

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

安装命令全程不提问，每台服务器都要执行两次：

1. **首次运行**：准备系统环境，然后自动**重启服务器**。通过 SSH 执行时连接会断开，退出码 `255` 属于正常。
2. **重启后再次执行同一条命令**：完成安装，最后输出“安装完成”且退出码为 `0` 即为成功。

使用本地安装包时，记得给每条 `./dof.sh` 命令加上 `--local`。

必须先装好 A，再装 B，因为安装 B 时要连接 A 的主库。

1. 在 **A** 安装主库和入口，并允许 B 连接主库：

   ```bash
   cd /root && ./dof.sh -m distributed -r db,entry --server-ip 1.2.3.4 \
       --main-db 127.0.0.1 --allow 10.0.0.2
   ```

2. 在 **A** 放行端口。先执行 `systemctl is-active firewalld`，输出 `active` 时执行以下命令，否则跳过，`3306` 已由 `--allow` 自动放行：

   ```bash
   firewall-cmd --permanent --add-port=7001/tcp
   for item in 7000/tcp 7000/udp 30701-30706/udp; do
       firewall-cmd --permanent --add-rich-rule="rule family=ipv4 source address=10.0.0.2 port port=${item%/*} protocol=${item#*/} accept"
   done
   firewall-cmd --reload
   ```

3. 在 **B** 安装大区库和大区：

   ```bash
   cd /root && ./dof.sh -m distributed -r db,region --server-ip 1.2.3.5 \
       --main-db 10.0.0.1 --region-db 127.0.0.1 --entry 10.0.0.1 \
       --region 3:11,12,52
   ```

4. 在 **B** 放行端口，同样只在 `firewalld` 为 `active` 时执行：

   ```bash
   for port in {30011,30012,30052,7300}/tcp {31011,31012,31052,7300,2311-2313}/udp; do
       firewall-cmd --permanent --add-port=$port
   done
   firewall-cmd --reload
   ```

5. 在 **B** 把 `df_game_r`、`Script.pvf` 和 `publickey.pem` 放到 `/home/neople/game/`，确认三个文件都在：

   ```bash
   ls -l /home/neople/game/{df_game_r,Script.pvf,publickey.pem}
   ```

云服务器还要在安全组中放行同样的端口，完整规则见[端口](#端口)。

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
| 6、7 | 交易频道 | 全部 |
| 11~39 | 普通频道 | 全部 |
| 52~56 | 决斗场，要从普通频道进入，需同时开启至少一个 11~39 频道 | 仅希洛克 |

`--region 3:11-15,52` 表示希洛克的 11~15 频道和 52 决斗场，多个大区重复写 `--region`。更多说明见[大区与频道参考](https://github.com/weiguangchao/dof-install/blob/main/docs/server-groups.md)。

## 启动与验证

先启动 **A**，再启动 **B**，两台都执行：

```bash
cd /root && nohup ./run >run.log 2>&1 </dev/null &
```

通过 `ssh 主机 '命令'` 这类非交互方式执行时，SSH 可能要等 `./run` 跑完才返回。改用下面的写法可立即返回：

```bash
cd /root && (setsid nohup ./run >run.log 2>&1 </dev/null &)
```

在 **A** 确认入口的三个进程都在，`7000` 和 `7001` 已监听：

```bash
pgrep -l 'df_(channel|bridge|coserver)_r'
ss -lnt | grep -E ':(7000|7001) '
```

在 **B** 检查频道。`./run` 先依次启动配套服务，约 40 秒后才启动频道，在此之前没有频道日志。频道加载还需要几十秒到几分钟，内存不足时更久，启动日志在 `/root/run.log`。频道进程名为大区名加两位频道号，例如 `siroco11`。对每个频道检查：

```bash
# 每个频道至少 5 条。为 0 或提示 No such file or directory 说明仍在启动，稍后再查
grep -ac 'GeoIP Allow Country Code' /home/neople/game/log/*/Log*.init

# 每个频道都应有一个进程
pgrep -a df_game_r

# 没有输出为正常，此时退出码为 1
grep -la SIGSEGV /home/neople/game/log/*/*
```

以上都正常，说明服务端安装完成。频道日志停在 `Init ChannelType Fail` 时，说明 B 连不上 A 的 `7000`，检查 A 是否已启动、端口是否放行，再重新启动 B。

停止服务端执行 `cd /root && ./stop`。

玩家登录还需要登录网关和登录器，不在本项目范围内，网关可使用 [dof-gateway](https://github.com/weiguangchao/dof-gateway)。两者都连接 A，不需要为每个大区单独配置。脚本随机生成的 GM 数据库账号保存在各服务器的 `/root/gm_user`，格式为 `用户名:密码`。

## 其他布局

**再加一台大区服务器 C**（`10.0.0.3`）。先在 A 授权，已有数据库时这条命令只加授权，不改动数据：

```bash
./dof.sh -m distributed -r db --allow 10.0.0.3
```

A 还要像上文第 2 步那样对 C 放行端口。再到 C 执行与 B 相同形式的命令，换成 C 的 IP 和大区。装好后先重启 A 的入口，再启动 C。

**数据库单独一台**。D（`10.0.0.4`）只装数据库，E（`10.0.0.5`）运行入口和大区，主库和大区库都在 D：

```bash
# D
./dof.sh -m distributed -r db --allow 10.0.0.5

# E
./dof.sh -m distributed -r entry,region --server-ip 1.2.3.6 \
    --main-db 10.0.0.4 --region-db 10.0.0.4 --region 3:11
```

**每个大区用不同的数据库**。`--region-db` 可以按大区分别指定，每个数据库都要先授权这台大区服务器：

```bash
./dof.sh -m distributed -r region --server-ip 1.2.3.7 \
    --main-db 10.0.0.1 --entry 10.0.0.1 \
    --region 1:11 --region-db 1:10.0.0.6 \
    --region 3:11 --region-db 3:10.0.0.7
```

## 参数

命令不会提问，参数有误、数据库连不上时直接退出，不改动已安装的内容。

| 参数 | 取值 | 含义 |
| --- | --- | --- |
| `-m, --mode` | `distributed` | 多机部署，必填 |
| `-r, --role` | `db` | 安装 MySQL 数据库 |
| | `entry` | 安装入口 |
| | `region` | 安装大区 |
| | | 必填，多个用逗号分隔，例如 `db,entry` |
| `--server-ip` | 一个 IPv4 | 这台服务器给玩家连接的 IP，安装 `entry`、`region` 时必填 |
| `--region` | `大区:频道` | 要开启的大区和频道，可重复写，安装 `region` 时必填 |
| `--main-db` | 一个 IPv4 | 主库地址，安装 `entry`、`region` 时必填 |
| `--region-db` | `IP` 或 `大区:IP` | 大区库地址，可重复写。只写 IP 时对本机所有大区生效，安装 `region` 时必填 |
| `--entry` | 一个 IPv4 | 入口的内网地址，安装 `region` 时必填，同时安装 `entry` 时不用写 |
| `--allow` | 一个或多个 IPv4，逗号分隔 | 允许连接本机数据库的服务器，安装 `db` 时可选。已有数据库时只加授权 |
| `--reset-db` | 不带值 | 清空本机全部数据库后重装。不写则发现已有数据库时拒绝重装数据库 |
| `--local` | 不带值 | 使用 `/root` 下的本地安装包，不下载。不写则从 GitHub 下载缺失或校验不符的安装包 |
| `-h, --help` | 不带值 | 显示帮助 |

`--main-db`、`--region-db` 在本机时填 `127.0.0.1`，不能填本机的内网 IP。

`--allow` 填数据库看到的来源 IP，同内网时是对方的内网 IP。它允许 `root` 和 `game` 从该 IP 登录，两个账号使用固定的默认密码，连接也不加密，因此不要把 `3306` 开放给公网。

## 增减大区和频道

在大区服务器执行 `./stop`，用 `-r region` 重装，数据库会保留：

```bash
./dof.sh -m distributed -r region --server-ip 1.2.3.5 \
    --main-db 10.0.0.1 --region-db 127.0.0.1 --entry 10.0.0.1 \
    --region 3:11-15,52
```

- `-r` 和 `--region` 要写全，没写到的入口、大区和频道会从本机移除。本机还有入口时写 `-r entry,region`。
- 重装会删除并重建 `/home/neople`，需重新放入 `df_game_r`、`Script.pvf` 和 `publickey.pem`。
- 增减大区或频道、更换大区服务器的内网 IP 后，都要重装该大区，先重启入口，再启动大区。频道启动期间入口不可用时，频道会退出，需要重新启动该大区。入口启动时从主库的 `d_channel.dof_game_channel` 读取各频道的地址，漏掉的频道不会检查跨大区重复登录。

## 端口

端口规则：`G` 为大区编号，`CC` 为两位频道号，例如希洛克 11 频道的 `G00CC` 是 `30011`。

| 服务器 | 端口 | 来源 |
| --- | --- | --- |
| 主库 | `3306`(TCP) | 入口、所有大区服务器 |
| 入口 | `7000`(TCP、UDP)、`30701`~`30706`(UDP) | 所有大区服务器 |
| 入口 | `7001`(TCP) | 玩家 |
| 大区 | 每个频道的 `G10CC`(UDP) | 入口 |
| 大区 | 每个频道的 `G00CC`(TCP) | 玩家 |
| 大区 | 每个频道的 `G10CC`(UDP)、每个大区的 `7G00`(TCP、UDP)、`2311`~`2313`(UDP)，用于组队和决斗 | 玩家 |
| 大区库 | `3306`(TCP) | 该大区所在服务器，同机时不需要开放 |

`7000`、`30701`~`30706` 和 `3306` 不要对公网开放。`7000` 的 TCP 和 UDP 都要放行，否则频道会在启动时退出。

## 备份

脚本不提供多机部署的备份和恢复。请用 `mysqldump` 分别备份主库和每个大区库。主库由全服共用，恢复主库会影响所有大区的账号。

大区和频道较多、连接数超过 500 时，脚本只能临时调高远程数据库的上限，并提示要写入数据库服务器 `/etc/my.cnf` 的值。不写入的话，MySQL 重启后会恢复原值。

## 重复登录

同一账号重复登录时，两边都会被断开。同一大区内由该大区的 `df_monitor_r` 检查，跨大区由入口的 `df_coserver_r` 检查：频道通过 `3070G`(UDP) 上报登录，发现重复后由入口通过 `G10CC`(UDP) 通知两边的频道断开。

`df_coserver_r` 全服只能运行一份。入口使用 `./run1` 且本机有大区时不启动它，跨大区的重复登录不会被拦截。

## 故障影响

| 停止的部分 | 影响 |
| --- | --- |
| 大区或大区库 | 只影响该大区 |
| 入口 | 无法选择大区和频道 |
| 主库 | 全服无法登录 |

大区库短暂断开后，频道会在下次操作时自动重连，但该大区的 `df_auction_r` 和 `df_point_r` 会退出。数据库恢复后只需重新启动这两个服务，已有挂单会从数据库加载，频道约 1 分钟内自动重连。以希洛克为例：

```bash
cd /home/neople/siroco/auction && rm -f pid/*.pid && ./df_auction_r ./cfg/auction.cfg start ./df_auction_r &
cd /home/neople/siroco/point && rm -f pid/*.pid && ./df_point_r ./cfg/point.cfg start df_point_r &
```
