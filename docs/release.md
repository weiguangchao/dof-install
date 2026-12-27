# 发版流程

1. 新环境先运行 `./resume.sh` 补齐打包文件，再运行测试。打包需要完整的 `Game/` 和 `MySQL/`，包括 Git 忽略的文件。待发布的改动通过 PR 合入 `main` 后，同步本地 `main` 并确认工作区干净。
2. 登录 GitHub CLI，在仓库根目录运行 `./release.sh 0.0.1`（也接受 `v0.0.1`），将示例版本号换成目标版本。脚本完成本地打包、上传 Release 草稿并推送版本标签。
3. 等待 GitHub Actions 的 [Release 工作流](../.github/workflows/release.yml) 校验附件、运行测试、生成发布说明并发布为 Latest。[查看运行结果](https://github.com/weiguangchao/dof-install/actions/workflows/release.yml)。
4. 确认 Latest 指向目标版本，核对附件的 SHA256 和下载链接，向用户返回 Release 链接。
5. 使用网盘分发时，发布完成后同步四个文件：`dof.sh`、`Game.tar.gz`、`MySQL.tar.gz` 和 `SHA256SUMS`。

## 失败处理

- 附件校验或测试失败时，草稿不会发布，Latest 保持不变。
- 发布亮点由模型根据提交和 PR 生成。首次发版从第一个提交开始汇总。模型调用失败或返回内容无效时最多尝试三次，仍失败则显示警告，并改用 GitHub 自动生成的说明，不影响发布。
