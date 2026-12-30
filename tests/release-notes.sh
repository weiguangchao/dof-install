#!/bin/bash
# Verify the draft/tag handoff without contacting GitHub.
set -euo pipefail
cd "$(dirname "$0")/.."
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
mkdir "$scratch/repo" "$scratch/bin"
cp release.sh "$scratch/repo/"
git init -q --bare "$scratch/origin"
cat > "$scratch/bin/gh" <<'MOCK'
#!/bin/bash
set -eu
case "$1 $2" in
    'api '*/heads/main) git rev-parse HEAD ;;
    'api '*/matching-refs/*) git ls-remote --tags origin | cut -f2 ;;
    'release create')
        [[ "$*" == "release create v0.0.1 dof.sh Game.tar.gz MySQL.tar.gz SHA256SUMS "* ]]
        [[ "$*" == *" --draft --target $(git rev-parse HEAD) "* ]]
        [ -z "$(git ls-remote --tags origin)" ]
        [ -z "${FAIL_UPLOAD:-}" ]
        ;;
    *) exit 1 ;;
esac
MOCK
chmod +x "$scratch/bin/gh"
export PATH="$scratch/bin:$PATH"
cd "$scratch/repo"
git init -q -b main
git config user.name Alice
git config user.email alice@example.org
git remote add origin ../origin
printf '#!/bin/bash\nexit 0\n' > build.sh
chmod +x build.sh
echo '#!/bin/bash' > dof.sh
git add .
git commit -qm 'feat: initial installer'
if ./release.sh 2>/dev/null; then exit 1; fi
if ./release.sh 0.0.x 2>/dev/null; then exit 1; fi
if FAIL_UPLOAD=1 ./release.sh v0.0.1; then exit 1; fi
[ -z "$(git ls-remote --tags origin)" ]
./release.sh 0.0.1
[ "$(git ls-remote --tags origin refs/tags/v0.0.1 | cut -f1)" = "$(git rev-parse HEAD)" ]
[ "$(git rev-parse refs/tags/v0.0.1)" = "$(git rev-parse HEAD)" ]
if ./release.sh v0.0.1 2>/dev/null; then exit 1; fi
echo 'Draft and tag tests passed'
