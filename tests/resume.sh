#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
repo="$tmp/repo"
assets="$tmp/release files"
mkdir -p "$repo/Game" "$repo/MySQL" "$assets/Game/bin" "$assets/Game/log" "$assets/MySQL"
cp resume.sh "$repo/"
cd "$repo"
git init -q -b main
printf '*.so\n*.rpm\n' > .gitignore
echo main > Game/run
echo config > MySQL/my.cnf
echo tracked > Game/tracked.so
git add -f Game MySQL .gitignore resume.sh
git -c user.name=Tester -c user.email=test@example.org commit -qm 'test: initial files'
rm Game/tracked.so
echo edited > Game/run
cat > build.sh <<'CHECK'
#!/bin/bash
[ "$1" = --check ] && [ -x Game/bin/test.so ] && [ -s MySQL/test.rpm ]
CHECK
chmod +x build.sh

(
    cd "$assets"
    export COPYFILE_DISABLE=1
    echo release > Game/bin/test.so
    chmod 755 Game/bin/test.so
    echo old > Game/run
    echo old > Game/tracked.so
    echo old > Game/removed.cfg
    echo rpm > MySQL/test.rpm
    tar -czf Game.tar.gz -C Game .
    tar -czf MySQL.tar.gz -C MySQL .
    sha256sum Game.tar.gz MySQL.tar.gz > SHA256SUMS
)

# 两个包均须通过校验后才能开始恢复。
cp "$assets/MySQL.tar.gz" "$tmp/mysql"
echo corrupt > "$assets/MySQL.tar.gz"
if ./resume.sh --local "$assets"; then exit 1; fi
[ ! -e Game/bin ]
mv "$tmp/mysql" "$assets/MySQL.tar.gz"

ln -s "$tmp" Game/bin
if ./resume.sh --local "$assets"; then exit 1; fi
[ ! -e "$tmp/test.so" ]
unlink Game/bin

./resume.sh --local "$assets"
cmp Game/bin/test.so "$assets/Game/bin/test.so"
cmp MySQL/test.rpm "$assets/MySQL/test.rpm"
[ -d Game/log ]
[ ! -e Game/tracked.so ] && [ ! -e Game/removed.cfg ] || exit 1
[ "$(cat Game/run)" = edited ]
echo custom > Game/bin/test.so
./resume.sh --local "$assets"
[ "$(cat Game/bin/test.so)" = custom ]
[ -z "$(find . -name '.resume.*')" ]
echo "恢复测试通过"
