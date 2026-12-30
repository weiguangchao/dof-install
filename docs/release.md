# 发版流程

1. 准备本地打包文件：
   - 新环境先运行 `./resume.sh` 从最新 Release 补齐 Git 忽略的服务端二进制、MySQL RPM 和空目录。
   - 若本次发版新增或更新了外部自研二进制（例如 `Game/home/neople/game/libdof_game_patch.so`，由 `dof-game-patch` 发布或经 `cargo zigbuild --release --target i686-unknown-linux-gnu.2.17` 构建，需确保为 32 位 ELF 且 `GLIBC_* ≤ 2.17`），在旧版 Latest 尚未包含它时需先放入对应路径，再执行 `./build.sh --check` 确认全部必需文件就绪。
   - 运行全部本地测试（`bash tests/installer.sh && bash tests/downloads.sh && bash tests/resume.sh && bash tests/release-notes.sh && node --test tests/release-notes.test.mjs`）。
2. 待发布的改动通过 PR 合入 `main` 后，同步本地 `main` 并确认工作区干净。
3. 登录 GitHub CLI，在仓库根目录运行 `./release.sh 0.0.1`（也接受 `v0.0.1`），将示例版本号换成目标版本。脚本完成本地打包、上传 Release 草稿、推送版本标签并同步创建本地标签。
4. 等待 GitHub Actions 的 [Release 工作流](../.github/workflows/release.yml) 校验附件、运行测试、生成发布说明并发布为 Latest。[查看运行结果](https://github.com/weiguangchao/dof-install/actions/workflows/release.yml)。
5. 确认 Latest 指向目标版本，核对附件的 SHA256 和下载链接，向用户返回 Release 链接。

## 失败处理

- 附件校验或测试失败时，草稿不会发布，Latest 保持不变。
- 需要修复后重用同一版本号重发时，先清理失败的草稿与标签，合并修复 PR 到 `main` 后再重新运行 `./release.sh`：

  ```bash
  gh release delete vX.Y.Z --yes --cleanup-tag --repo weiguangchao/dof-install
  git tag -d vX.Y.Z 2>/dev/null || true
  ```

- 发布亮点由模型根据提交和 PR 生成。首次发版从第一个提交开始汇总。模型调用失败或返回内容无效时最多尝试三次，仍失败则显示警告，并改用 GitHub 自动生成的说明，不影响发布。
