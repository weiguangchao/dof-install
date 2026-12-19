**语言：** [English](README.md) | 简体中文

# DOF 一键端

## 概述

基于 [1995chen/dnf](https://github.com/1995chen/dnf)，去 Docker 化

默认开启希洛克大区，此脚本不提供 _Script.pvf_, _登录器_, _publickey.pem_, _df_game_r_, _dp_, _frida_ 配套，有需要自行处理

## 系统适配

- CentOS 7.x ✅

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

#### 方案一(本地安装)

从 [GitHub Releases](https://github.com/weiguangchao/dof-install/releases/latest) 下载同一版本的 `dof.sh`、`Game.tar.gz`、`MySQL.tar.gz` 和 `SHA256SUMS`，上传到服务器的 `/root` 目录。

```bash
cd /root && sha256sum -c SHA256SUMS && chmod +x ./dof.sh && ./dof.sh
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

脚本只下载与自身版本匹配的安装包。重新安装前会校验已有文件，缺失或损坏时会重新下载。升级或回退时，请换用目标版本的脚本和清单，重装前请先备份数据库。

### 启动服务端

```bash
cd /root && ./run
```

### 停止服务端

```bash
cd /root && ./stop
```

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

### 发布新版本

首版为 `v0.0.0`。在 `dof.sh` 中更新 `RELEASE_TAG`，将改动合入并推送到 `master`。在本地准备好完整的 `Game/` 和 `MySQL/`（包括 Git 忽略的文件），登录 GitHub CLI，在干净且已同步的 `master` 上运行 `./release.sh`。脚本会打包、生成清单并发布新的 Latest 版本，保留历史版本。若使用网盘，请同步同一批四个文件。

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
