# dof-install

dof 游戏服务端一键安装脚本

## 运行环境

- 操作系统: CentOS 7
- 数据库: MySQL 5.7

## 结构说明

- `Game/` — 服务端程序
- `MySQL/` — 数据库安装文件
- `dof.sh` — 安装脚本
- `docs/server-groups.md` — 大区与频道参考：编号、数据库、端口与资源占用，单机和多机都适用
- `docs/deploy/standalone.md` — 标准独立部署的菜单、命令参数与重装步骤
- `docs/deploy/distributed.md` — 多机部署的角色、命令参数、端口与限制
- `resume.sh` — 从 Release 补齐 Git 忽略的文件和空目录，恢复本地开发和打包环境

## 发版

发版时遵循[发版流程](docs/release.md)。
