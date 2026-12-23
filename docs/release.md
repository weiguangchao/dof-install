# 发版流程

1. 确认仓库已配置 `DOCKERHUB_USERNAME` 和 `DOCKERHUB_TOKEN` Secrets。新环境先运行 `./resume.sh` 补齐打包文件，再运行测试。待发布的改动通过 PR 合入 `main` 后，同步本地 `main` 并确认工作区干净。
2. 在仓库根目录运行 `./release.sh 0.0.1`，将示例版本号换成目标版本。脚本完成本地打包、上传 Release 草稿并推送版本标签。
3. 等待 GitHub Actions 的 [Release 工作流](../.github/workflows/release.yml) 校验附件、运行测试、构建并验证 Docker 镜像、生成发布说明、推送镜像到 Docker Hub（`<version>`、`v<version>`），再发布 GitHub Release 为 Latest。发布成功后，`docker-latest` 任务将同一镜像标记为 `latest`。若仅该任务失败，在 Actions 中选择 **Re-run failed jobs**。重试时若 GitHub Latest 已指向其他版本，任务会跳过更新。
4. 确认 GitHub Release 的 Latest 与 Docker Hub 镜像标签均指向目标版本，核对附件的 SHA256 和下载链接，向用户返回 Release 与 Docker Hub 链接。
