**Languages:** English | [简体中文](README.zh-CN.md)

# DOF One-Click Install

## Overview

Based on [1995chen/dnf](https://github.com/1995chen/dnf), Docker-free deployment.

The Sirocco region is enabled by default. This script does **not** include _Script.pvf_, _launcher_, _publickey.pem_, _df_game_r_, _dp_, or _frida_ — please obtain those separately as needed.

## System Support

- CentOS 7.x ✅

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

#### Option 1: Local install

Download `dof.sh`, `Game.tar.gz`, `MySQL.tar.gz`, and `SHA256SUMS` from the same [GitHub release](https://github.com/weiguangchao/dof-install/releases/latest). Upload all four files to `/root` on the server.

```bash
cd /root && sha256sum -c SHA256SUMS && chmod +x ./dof.sh && ./dof.sh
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

The installer checks cached packages before reinstalling and downloads missing or invalid files for its own version. To change versions, use the script and manifest from the target release. Back up your database before reinstalling.

### Start Server

```bash
cd /root && ./run
```

### Stop Server

```bash
cd /root && ./stop
```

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

### Publishing a release

Versions start at `v0.0.0`. Update `RELEASE_TAG` in `dof.sh` and push the merged changes to `master`. Prepare the complete `Game/` and `MySQL/` directories, including ignored files. Sign in to GitHub CLI and run `./release.sh` from a clean, synchronized `master`. It builds the archives and manifest and publishes a new Latest release, keeping earlier versions available. Copy all four files together when updating the mirror.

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
