# dof-install

dof 游戏服务端一键安装脚本

## 运行环境

- 操作系统: CentOS 7
- 数据库: MySQL 5.7

## 结构说明

- `Game/` — 服务端程序
- `MySQL/` — 数据库安装文件
- `docker/` — Docker 启动入口与管理脚本
- `Dockerfile`、`docker-compose.yml`、`docker-compose.build.yml` — Docker 镜像构建与部署配置
- `dof.sh` — 安装脚本
- `resume.sh` — 从 Release 补齐 Git 忽略的文件和空目录，恢复本地开发和打包环境

## 发版

发版时遵循[发版流程](docs/release.md)。

## 验证

验证服务端启动时参考[服务端验证](docs/verify.md)。

## Pull requests

- Never make a PR unless the developer explicitly asks you to do so.
- Conventional commit titles, plain language: `fix(web): new threads no longer spike CPU`.
- Body: the problem in a sentence or two, then how you fixed it. End with the model and harness that did the work.
- UI changes need before/after images embedded in the PR body.
- Upload PR evidence to GitHub. Never commit PR-only screenshots or other PR-only assets into the repo.
- When babysitting: call `watch_pull_request` and end your turn. T3 Code wakes you on checks, comments, or conflicts. Do not poll or sleep. Verify each bot finding against the source, fix real ones, dismiss false positives with a written reason. Stay quiet when nothing is new. Stop when the bots are green on the latest commit.
