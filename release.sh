#!/bin/bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT_DIR"

REPO="weiguangchao/dof-install"
TAG=$(sed -n 's/^RELEASE_TAG="\(.*\)"$/\1/p' dof.sh)
ASSETS=(dof.sh Game.tar.gz MySQL.tar.gz SHA256SUMS)

function fail() {
    echo "$1" >&2
    exit 1
}

[[ "$TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "请在 dof.sh 设置版本号，例如 v0.0.0"
[ "${RELEASE_TAG:-$TAG}" = "$TAG" ] || fail "RELEASE_TAG 与 dof.sh 中的版本不一致"
command -v gh >/dev/null 2>&1 || fail "请安装 GitHub CLI"

function check_master() {
    local changes remote
    [ "$(git branch --show-current)" = master ] || fail "只能从 master 分支发版"
    changes=$(git status --porcelain)
    [ -z "$changes" ] || fail "工作区有未提交的改动"
    remote=$(gh api "repos/$REPO/git/ref/heads/master" --jq .object.sha)
    [ "$remote" = "$commit" ] && [ "$(git rev-parse HEAD)" = "$commit" ] || fail "请先同步本地和远端 master"
}

commit=$(git rev-parse HEAD)
check_master
if git show-ref --verify --quiet "refs/tags/$TAG"; then
    fail "本地 tag $TAG 已存在"
fi
tags=$(gh api "repos/$REPO/git/matching-refs/tags/$TAG" --jq '.[].ref')
if grep -Fxq "refs/tags/$TAG" <<< "$tags"; then
    fail "远端 tag $TAG 已存在"
fi

./build.sh
check_master
gh release create "$TAG" "${ASSETS[@]}" --repo "$REPO" \
    --target "$commit" --latest --title "dof-install $TAG" \
    --notes "请下载同一版本的 dof.sh、Game.tar.gz、MySQL.tar.gz 和 SHA256SUMS。在安装目录执行 sha256sum -c SHA256SUMS 验证文件。"
