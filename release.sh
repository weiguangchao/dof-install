#!/bin/bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT_DIR"

REPO="weiguangchao/dof-install"
ASSETS=(dof.sh Game.tar.gz MySQL.tar.gz SHA256SUMS)

function fail() {
    echo "$1" >&2
    exit 1
}

[ "$#" -eq 1 ] && [[ "$1" =~ ^v?[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "用法: ./release.sh 0.0.1"
TAG="v${1#v}"
command -v gh >/dev/null 2>&1 || fail "请安装 GitHub CLI"

function check_main_branch() {
    local changes remote
    [ "$(git branch --show-current)" = main ] || fail "只能从 main 分支发版"
    changes=$(git status --porcelain)
    [ -z "$changes" ] || fail "工作区有未提交的改动"
    remote=$(gh api "repos/$REPO/git/ref/heads/main" --jq .object.sha)
    [ "$remote" = "$commit" ] && [ "$(git rev-parse HEAD)" = "$commit" ] || fail "请先同步本地和远端 main"
}

commit=$(git rev-parse HEAD)
check_main_branch
if git show-ref --verify --quiet "refs/tags/$TAG"; then
    fail "本地 tag $TAG 已存在"
fi
tags=$(gh api "repos/$REPO/git/matching-refs/tags/$TAG" --jq '.[].ref')
if grep -Fxq "refs/tags/$TAG" <<< "$tags"; then
    fail "远端 tag $TAG 已存在"
fi

# The RPMs and game binaries are local only. Stage a complete draft before
# pushing the tag that starts the GitHub Actions release workflow.
./build.sh
check_main_branch
gh release create "$TAG" "${ASSETS[@]}" --repo "$REPO" \
    --draft --target "$commit" --title "dof-install $TAG" --notes "正在等待 GitHub Actions 校验安装文件并构建 Docker 镜像。"

git push origin "$commit:refs/tags/$TAG"
echo "草稿已上传，GitHub Actions 将校验并发布 $TAG 至 GitHub Release 与 Docker Hub"
echo "https://github.com/$REPO/actions/workflows/release.yml"
