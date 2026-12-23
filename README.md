**Languages:** English | [简体中文](README.zh-CN.md)

# DOF One-Click Install

## Overview

Based on [1995chen/dnf](https://github.com/1995chen/dnf), supporting both bare-metal CentOS 7 installation and Docker deployment.

The Sirocco region is enabled by default. This project does **not** include _Script.pvf_, _launcher_, _publickey.pem_, _df_game_r_, _dp_, or _frida_ — please obtain those separately as needed.

## System Support

- CentOS 7.x (native script) ✅
- Any x86_64 Linux host with Docker (`linux/amd64`) ✅

## Features

- Install server
- Install database
- Back up database
- Restore database
- Clean up log files

## Getting Started

### Prerequisites

#### Disable firewall

The simplest approach — if you need finer control, open only the ports listed in the [Ports](#ports) section below.

```
sudo systemctl stop firewalld
sudo systemctl disable firewalld
```

#### View GM username and password

After installation, remote database login for the `game` user with the default password `uu5!^%jg` is disabled. To use GM features, you can look up the randomly generated GM credentials:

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


### Install Server

The installer preserves the system's SELinux mode. MySQL uses the default data directory `/var/lib/mysql`. Back up your databases before a full install or database reinstall, as both clear this directory. The installer leaves data in the old `/opt/mysql/data` directory in place and does not migrate it.

#### Option 1: Local install

Download `dof.sh`, `Game.tar.gz`, `MySQL.tar.gz`, and `SHA256SUMS` from the same [GitHub release](https://github.com/weiguangchao/dof-install/releases/latest). Upload all four files to `/root` on the server.

```bash
cd /root && sha256sum -c SHA256SUMS && chmod +x ./dof.sh && ./dof.sh --local
```

The Baidu Netdisk mirror (Base64 link below) is updated manually. Verify its files with the matching GitHub release manifest.

```
6YCa6L+H572R55uY5YiG5Lqr55qE5paH5Lu277yaZG9mLWluc3RhbGwK6ZO+5o6lOiBodHRwczovL3Bhbi5iYWlkdS5jb20vcy8xcnVFdHVVTG9xWVlNWi0zZnAydWRDQT9wd2Q9MnJ5YSDmj5Dlj5bnoIE6IDJyeWEgCi0t5p2l6Ieq55m+5bqm572R55uY6LaF57qn5Lya5ZGYdjHnmoTliIbkuqs=
```

#### Option 2: Online install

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

Before installing or reinstalling, the script fetches `SHA256SUMS` directly from the latest GitHub release and downloads only missing or mismatched archives. To use a specific release, provide all four files and run `./dof.sh --local` each time, including after reboot. Back up your database before reinstalling.

### Start Server

Two startup scripts are installed under `/root`:

- **Full startup (`./run`)**: Launches all 19 service commands (`zergsvr` exits after initializing its pipe when no config center is configured, leaving 18 steady-state game services including auction house, point/cera exchange, guild, community/PvP arena, relay, and STUN) and automatically creates the current and next month's auction history tables. Recommended for machines with 6 GB+ RAM or when all features are needed.

```bash
cd /root && ./run
```

- **Minimal single-player startup (`./run1`)**: Starts only the 5 core processes required to log in and enter channels (`df_channel_r`, `df_bridge_r`, `df_monitor_r`, `secagent`, `df_game_r`). Boots faster and uses less memory/Swap; omits auction, guild, PvP arena, and P2P relay/STUN.

```bash
cd /root && ./run1
```

### Stop Server

Stops all game server processes (applicable to both `./run` and `./run1`) and cleans up `.pid` files. Run `./stop` before switching between `./run` and `./run1`.

```bash
cd /root && ./stop
```

### Docker Deployment

Prepare a `./data` directory containing your own `Script.pvf`, `df_game_r`, and `publickey.pem` (optional: `./data/dp2/` or custom `./data/run`).

#### Option 1: Pull from Docker Hub

Download [docker-compose.yml](docker-compose.yml), set `PUBLIC_IP`, and start the container:

```bash
mkdir -p data
# Place Script.pvf, df_game_r, and publickey.pem into ./data
PUBLIC_IP=<your-server-ip> docker compose up -d
```

Or run directly with `docker run`:

```bash
docker run -d --name dof --stop-timeout 45 --platform linux/amd64 \
  --shm-size=512m \
  --ulimit nofile=65535:65535 \
  -e PUBLIC_IP=<your-server-ip> \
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

#### Option 2: Build locally

Clone the repository and prepare `Game.tar.gz` and `MySQL.tar.gz` (either via `./resume.sh && ./build.sh`, or by placing both archives from a GitHub Release in the repository root):

```bash
git clone --branch main https://github.com/weiguangchao/dof-install.git
cd dof-install
./resume.sh
./build.sh
```

Build and start with Docker Compose:

```bash
PUBLIC_IP=<your-server-ip> docker compose -f docker-compose.yml -f docker-compose.build.yml up -d --build
```

Or build the image directly (pass `--build-arg CENTOS_MIRROR=https://mirrors.aliyun.com/centos-vault` if needed):

```bash
DOCKER_BUILDKIT=1 docker build --platform linux/amd64 -t dof-install:local .
DOF_IMAGE=dof-install:local PUBLIC_IP=<your-server-ip> docker compose up -d
```

#### Docker Management

```bash
docker logs -f dof                     # View startup logs
docker exec dof dof-ctl gm             # Show GM username and password
docker exec dof dof-ctl status         # Check MySQL and game service processes
docker exec dof dof-ctl backup         # Back up databases to /data/dof_backup.sql
docker exec dof dof-ctl restore        # Restore databases from /data/dof_backup.sql
docker exec dof dof-ctl clean-logs     # Clean log files under /home/neople
docker exec dof dof-ctl restart-game   # Restart game services
```

Compose binds MySQL to `127.0.0.1` on the host. Set `MYSQL_HOST_PORT` to change the host port (default `3306`). Set `MYSQL_ROOT_PASSWORD` before first startup (default `123456`). Compose also accepts `PUBLIC_IP` (default `127.0.0.1`), `TZ` (default `Asia/Shanghai`) and `DOF_IMAGE` to override the image.

The first startup generates GM credentials unless you set `GM_USER` and `GM_PASSWORD`. These credentials and the MySQL root password persist in the database volume. Changing environment variables does not reset existing passwords.

### Ports

Minimum ports required:
| Port | Type | Description |
| ----------- | ----------- | ----------- |
| 7001 | TCP | df_channel_r — server selection |
| 30011 | TCP | df_game_r[ch.11] — channel |

For party play, you only need to open one `df_stun_r` port, e.g. port 2311.

All ports:
| Port | Type | Description |
| ----- | ---- | ---------------- |
| 3306 | TCP | MySQL |
| 7001 | TCP | df_channel_r — server selection |
| 30011 | TCP | df_game_r[ch.11] — channel |
| 2311 | UDP | df_stun_r — party |
| 2312 | UDP | df_stun_r — party |
| 2313 | UDP | df_stun_r — party |

### Restore a development checkout

On a new machine, clone `main` and restore the ignored server files, MySQL RPMs and empty directories.

```bash
git clone --branch main https://github.com/weiguangchao/dof-install.git
cd dof-install
./resume.sh
```

The script fetches `SHA256SUMS` from the latest GitHub release, reuses matching local archives and downloads any others. It fills in missing files, preserves checked-out code, configuration and existing binaries, then runs `./build.sh --check`. Run `./build.sh` to build the archives.

For offline recovery, run `./resume.sh --local /path/to/release` with `Game.tar.gz`, `MySQL.tar.gz` and `SHA256SUMS` from the same release in that directory.

### Publishing a release

Configure repository secrets under **Settings → Secrets and variables → Actions**:

- `DOCKERHUB_USERNAME` is the Docker Hub username used to publish `<username>/dof-install`. For other namespaces, set `DOF_IMAGE=<username>/dof-install:latest` when deploying with Compose.
- `DOCKERHUB_TOKEN` is a Docker Hub access token with Read & Write permissions.
- `OPENAI_BASE_URL` (optional) is the OpenAI-compatible API base, such as `https://api.openai.com/v1`. The script appends `/chat/completions`.
- `OPENAI_API_KEY` (optional) is the API key for that service.
- `OPENAI_MODEL` (optional) selects a model that supports Chat Completions and JSON mode.

1. Merge the changes into `main` through a pull request. Keep the full `Game/` and `MySQL/` directories locally, including ignored files.
2. Sign in to GitHub CLI and run `./release.sh 0.0.1` from a clean, synchronized `main`. Replace the example version with the desired release number, with or without the `v` prefix. The script builds locally, uploads all four assets to a draft, then pushes the version tag.
3. Follow the [Release workflow](https://github.com/weiguangchao/dof-install/actions/workflows/release.yml). It verifies the tag, installer and archives, runs the tests, builds and smoke-tests the Docker image, generates release notes, pushes `<version>` and `v<version>` to Docker Hub, publishes the GitHub Release draft as Latest, then updates Docker Hub’s `latest`. Update the mirror with all four files once publishing finishes.

The model receives filtered commit subjects, PR titles, excerpts and change statistics. The first release summarizes changes from the first commit. A failed or invalid model response is retried up to three attempts in total; if all fail, the workflow shows a warning and uses GitHub-generated notes. If asset verification, tests, or the Docker build or versioned push fails, the draft stays unpublished and Latest stays unchanged.

## FAQ

### What if I entered the wrong server IP?

Update the value to the correct IP in the following config files:

- `this_ip` in `/home/neople/channel/cfg/channel.cfg`
- `ip` and `stun_ip` in `/home/neople/game/cfg/<channel-name>.cfg`

## Disclaimer

```
This software is completely free and intended for learning and exchange purposes only.
Any legal liability arising from other uses shall be borne solely by the user and has
nothing to do with the author (downloading and using constitutes agreement to the above).
The source files were safe and virus-free at the time of release; please verify the
integrity of any file before downloading from any channel.

External network access is supported, but DO NOT use this to run a public server. For learning only!!!
External network access is supported, but DO NOT use this to run a public server. For learning only!!!
External network access is supported, but DO NOT use this to run a public server. For learning only!!!
```

## License

[MIT](LICENSE) © 2025 wggc
