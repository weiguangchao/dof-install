# 发版流程

1. 新环境先运行 `./resume.sh` 补齐打包文件，再运行测试。待发布的改动通过 PR 合入 `main` 后，同步本地 `main` 并确认工作区干净。
2. 在仓库根目录运行 `./release.sh 0.0.1`，将示例版本号换成目标版本。脚本完成本地打包、上传 Release 草稿并推送版本标签。
3. 等待 GitHub Actions 的 [Release 工作流](../.github/workflows/release.yml) 校验附件、运行测试、生成发布说明并发布为 Latest。
4. 确认 Latest 指向目标版本，核对附件的 SHA256 和下载链接，向用户返回 Release 链接。
