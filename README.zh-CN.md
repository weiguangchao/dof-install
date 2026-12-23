**语言：** [English](README.md) | 简体中文

# DOF 一键端

## 概述

基于 [1995chen/dnf](https://github.com/1995chen/dnf)，支持 CentOS 7 原生脚本安装与 Docker 部署

默认开启希洛克大区，此项目不提供 _Script.pvf_, _登录器_, _publickey.pem_, _df_game_r_, _dp_, _frida_ 配套，有需要自行处理

## 系统适配

- CentOS 7.x（原生脚本） ✅
- 支持 Docker 的 x86_64 Linux 主机（`linux/amd64`） ✅

## 功能特性

- 安装服务端
- 安装数据库
- 备份数据库
- 恢复数据库
- 清理日志文件

## 食用指南

### 准备工作

#### 禁用防火墙

简单粗暴，如果有需求可以根据下方列表自行开放端口

```
sudo systemctl stop firewalld
sudo systemctl disable firewalld
```

#### 查看 gm 用户名、密码

安装完成之后，默认会禁用 `game` 用户以 `uu5!^%jg` 默认密码远程登录数据库，如果有 gm 需求，可以手动查看随机生成的 gm 用户名、密码

```bash
cd /root && ./dof.sh
```

```
██████╗  ██████╗ ███████╗
██╔══██╗██╔═══██╗██╔════╝
██║  ██║██║   ██║█████╗
██║  ██║██║   ██║██╔══╝
██████╔╝╚██████╔╝██║
╚═════╝  ╚═════╝ ╚═╝     by https://github.com/weiguangchao

————————————服务端搭建————————————
1) 一键搭建(2,3)
2) 安装服务端
3) 安装数据库
以上命令均可重复执行，多次可重装
———————————————其他———————————————
4) 清理日志文件
5) 备份数据库
6) 恢复数据库
——————————————————————————————————
0) 退出脚本
——————————————————————————————————
GM 用户名: ******** 密码: ********
请输入数字 [0-6]:
```


### 安装服务端

安装脚本保留系统的 SELinux 模式。MySQL 使用默认数据目录 `/var/lib/mysql`。一键搭建和重装数据库会清空该目录，请先备份。旧版 `/opt/mysql/data` 的数据不会自动迁移。

#### 方案一(本地安装)

从 [GitHub Releases](https://github.com/weiguangchao/dof-install/releases/latest) 下载同一版本的 `dof.sh`、`Game.tar.gz`、`MySQL.tar.gz` 和 `SHA256SUMS`，上传到服务器的 `/root` 目录。

```bash
cd /root && sha256sum -c SHA256SUMS && chmod +x ./dof.sh && ./dof.sh --local
```

百度网盘备用链接（Base64，手动同步）。请以 GitHub 上同版本的校验清单为准。

```
6YCa6L+H572R55uY5YiG5Lqr55qE5paH5Lu277yaZG9mLWluc3RhbGwK6ZO+5o6lOiBodHRwczovL3Bhbi5iYWlkdS5jb20vcy8xcnVFdHVVTG9xWVlNWi0zZnAydWRDQT9wd2Q9MnJ5YSDmj5Dlj5bnoIE6IDJyeWEgCi0t5p2l6Ieq55m+5bqm572R55uY6LaF57qn5Lya5ZGYdjHnmoTliIbkuqs=
```

#### 方案二(联网安装)

```bash
cd /root &&
base=https://github.com/weiguangchao/dof-install/releases/latest/download &&
curl -fL "$base/dof.sh" -o dof.sh.new &&
curl -fL "$base/SHA256SUMS" -o SHA256SUMS.new &&
awk '$2 == "dof.sh" {print $1 "  dof.sh.new"}' SHA256SUMS.new | sha256sum -c - &&
mv -f SHA256SUMS.new SHA256SUMS &&
mv -f dof.sh.new dof.sh &&
chmod +x ./dof.sh && ./dof.sh
```

默认在安装或重装前直接从 GitHub Latest 获取最新的 `SHA256SUMS`，只下载缺失或校验不符的安装包。要使用指定版本，请准备该版本的四个文件，每次运行 `./dof.sh --local`（包括重启后）。重装前请先备份数据库。

### 启动服务端

安装完成后 `/root` 目录下提供两个启动脚本，按需二选一：

- **全量启动（`./run`）**：拉起全部 19 个服务启动命令（无上游配置中心时 `zergsvr` 初始化管道后会退出，稳态常驻 18 个游戏服务进程，包含拍卖行、金币寄存、公会、决斗场、组队中继/STUN 等），并在启动前自动检查补齐当月及次月拍卖行分表。适合 6 GB 及以上内存或需要完整玩法的场景。

```bash
cd /root && ./run
```

- **极简单机启动（`./run1`）**：仅启动可正常登录进频道的 5 个核心游戏进程（`df_channel_r`、`df_bridge_r`、`df_monitor_r`、`secagent`、`df_game_r`），启动更快、内存与 Swap 占用更低；不包含拍卖行、金币寄存、公会、决斗场与多人组队中继/STUN。

```bash
cd /root && ./run1
```

### 停止服务端

停止所有游戏服务进程并清理 `.pid` 文件（适用于 `./run` 和 `./run1`）；在全量与极简模式之间切换前，请先执行停止脚本。

```bash
cd /root && ./stop
```

### Docker 部署

准备 `./data` 目录，放入自行准备的 `Script.pvf`、`df_game_r` 和 `publickey.pem`（可选：放入 `./data/dp2/` 或自定义 `./data/run`）。

#### 方式一：从 Docker Hub 拉取镜像

下载 [docker-compose.yml](docker-compose.yml)，设置 `PUBLIC_IP` 后直接启动：

```bash
mkdir -p data
# 将 Script.pvf、df_game_r、publickey.pem 放入 ./data
PUBLIC_IP=<你的服务器IP> docker compose up -d
```

也可使用 `docker run` 直接启动：

```bash
docker run -d --name dof --stop-timeout 45 --platform linux/amd64 \
  --shm-size=512m \
  --ulimit nofile=65535:65535 \
  -e PUBLIC_IP=<你的服务器IP> \
  -p 127.0.0.1:3306:3306 \
  -p 7001:7001 \
  -p 30011:30011 \
  -p 2311:2311/udp \
  -p 2312:2312/udp \
  -p 2313:2313/udp \
  -v "$(pwd)/data:/data" \
  -v dof-mysql-data:/var/lib/mysql \
  weiguangchao/dof-install:latest
```

#### 方式二：本地打包镜像

克隆仓库并准备好 `Game.tar.gz` 和 `MySQL.tar.gz`（运行 `./resume.sh && ./build.sh`，或直接将同一版本 GitHub Release 中的两个压缩包放到仓库根目录）：

```bash
git clone --branch main https://github.com/weiguangchao/dof-install.git
cd dof-install
./resume.sh
./build.sh
```

使用 Docker Compose 本地构建并启动：

```bash
PUBLIC_IP=<你的服务器IP> docker compose -f docker-compose.yml -f docker-compose.build.yml up -d --build
```

或单独使用 `docker build` 构建镜像（国内网络可按需通过 `--build-arg CENTOS_MIRROR=https://mirrors.aliyun.com/centos-vault` 指定镜像源）：

```bash
DOCKER_BUILDKIT=1 docker build --platform linux/amd64 -t dof-install:local .
DOF_IMAGE=dof-install:local PUBLIC_IP=<你的服务器IP> docker compose up -d
```

#### Docker 常用管理命令

```bash
docker logs -f dof                     # 查看启动日志
docker exec dof dof-ctl gm             # 查看 GM 用户名和密码
docker exec dof dof-ctl status         # 查看 MySQL 与服务端进程状态
docker exec dof dof-ctl backup         # 备份数据库到 /data/dof_backup.sql
docker exec dof dof-ctl restore        # 从 /data/dof_backup.sql 恢复数据库
docker exec dof dof-ctl clean-logs     # 清理 /home/neople 日志文件
docker exec dof dof-ctl restart-game   # 重启游戏服务端
```

Compose 默认只在宿主机的 `127.0.0.1` 上映射 MySQL，宿主机端口由 `MYSQL_HOST_PORT` 指定（默认 `3306`）。首次启动前请设置 `MYSQL_ROOT_PASSWORD`（默认 `123456`）。还可以设置 `PUBLIC_IP`（默认 `127.0.0.1`）、`TZ`（默认 `Asia/Shanghai`）和镜像名 `DOF_IMAGE`。

首次启动时，未指定的 `GM_USER` 和 `GM_PASSWORD` 会随机生成。GM 凭据和 MySQL root 密码随数据库卷保留，修改环境变量不会重置已有密码。

### 端口汇总

实测需要开放的端口：
| 端口 | 类型 | 描述 |
| ----------- | ----------- |----------- |
| 7001 | TCP | df_channel_r 服务器选择端口 |
| 30011 | TCP | df_game_r[ch.11] 频道端口 |

如果需要组队的话，df_stun_r 端口只需要放开一个就行。比如说 2311 端口

所有端口汇总：
| 端口 | 类型 | 描述 |
| ----- | ---- | ---------------- |
| 3306 | TCP | MySQL |
| 7001 | TCP | df_channel_r 服务器选择端口 |
| 30011 | TCP | df_game_r[ch.11] 频道端口 |
| 2311 | UDP | df_stun_r 组队端口 |
| 2312 | UDP | df_stun_r 组队端口 |
| 2313 | UDP | df_stun_r 组队端口 |

### 恢复开发和打包环境

在新电脑上克隆 `main` 后，运行以下命令补齐 Git 忽略的服务端文件、MySQL RPM 和空目录。

```bash
git clone --branch main https://github.com/weiguangchao/dof-install.git
cd dof-install
./resume.sh
```

脚本从 GitHub Latest 获取 `SHA256SUMS`，复用校验通过的本地安装包或下载缺失的包。它只补齐缺失文件，保留当前分支的代码、配置和已有二进制，最后运行 `./build.sh --check`。需要重新打包时运行 `./build.sh`。

离线恢复时，使用 `./resume.sh --local /path/to/release`。该目录需包含同一版本的 `Game.tar.gz`、`MySQL.tar.gz` 和 `SHA256SUMS`。

### 发布新版本

在仓库的 **Settings → Secrets and variables → Actions** 中配置以下仓库 Secrets：

- `DOCKERHUB_USERNAME` 为 Docker Hub 用户名，用于发布 `<username>/dof-install` 镜像。如使用其他账号，部署时请设置 `DOF_IMAGE=<username>/dof-install:latest`。
- `DOCKERHUB_TOKEN` 为具备 Read & Write 权限的 Docker Hub Access Token。
- `OPENAI_BASE_URL`（可选）为兼容 OpenAI 的 API 根地址，例如 `https://api.openai.com/v1`。脚本会追加 `/chat/completions`。
- `OPENAI_API_KEY`（可选）为该服务的 API 密钥。
- `OPENAI_MODEL`（可选）为支持 Chat Completions 和 JSON 模式的模型名称。

1. 通过 PR 将待发布的改动合入 `main`。在本地保留完整的 `Game/` 和 `MySQL/`，包括 Git 忽略的文件。
2. 登录 GitHub CLI，在与远端同步的干净 `main` 上运行 `./release.sh 0.0.1`（也接受 `v0.0.1`）。将示例版本号换成要发布的版本。脚本会本地打包，将四个文件上传到草稿，上传成功后推送版本标签。
3. 在 [Release 工作流](https://github.com/weiguangchao/dof-install/actions/workflows/release.yml) 查看结果。工作流校验标签、脚本和安装包，运行测试，构建并冒烟测试 Docker 镜像，生成发布说明，推送 `<version>` 和 `v<version>` 到 Docker Hub，再将 GitHub Release 草稿发布为 Latest，最后更新 Docker Hub 的 `latest`。若使用网盘，请在发布完成后同步四个文件。

模型只接收筛选后的提交标题及 PR 标题、描述摘要和改动统计。首版从第一个提交开始汇总。模型调用失败或返回内容无效时最多尝试三次，仍失败则显示警告，并使用 GitHub 自动生成的说明。附件校验、测试或 Docker 构建或版本标签推送失败会保留草稿，不会切换 Latest。

## FAQ

### 服务器 IP 填错了怎么办

将下面配置文件中的值改为真实 IP

- `/home/neople/channel/cfg/channel.cfg` 中 this_ip
- `/home/neople/game/cfg/频道名称.cfg` 中 ip， stun_ip

## 免责声明

```
本软件完全免费且仅供学习交流，如作他用所承受的法律责任应由使用者本人独自承担，与作者无关（下载使用即代表你同意上述观点）。源文件发布之初安全无病毒，使用者在经任何渠道下载与使用本软件进行学习前请仔细甄别文件是否安全。

虽然支持外网，但是千万别拿来开服。只能拿来学习使用!!!
虽然支持外网，但是千万别拿来开服。只能拿来学习使用!!!
虽然支持外网，但是千万别拿来开服。只能拿来学习使用!!!
```

## 许可证

[MIT](LICENSE) © 2025 wggc
