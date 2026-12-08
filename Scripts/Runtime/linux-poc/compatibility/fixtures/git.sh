set -eu
cd /work/hanlin-compat
git --version
git init --initial-branch=main git-repository
cd git-repository
cp ../fixtures/hello.txt greeting.txt
git add greeting.txt
GIT_AUTHOR_DATE='2026-01-01T00:00:00+00:00' GIT_COMMITTER_DATE='2026-01-01T00:00:00+00:00' git -c user.name='Hanlin Compatibility Fixture' -c user.email='fixture@localhost' commit -m 'local compatibility fixture'
git show HEAD:greeting.txt > ../out/git.txt
cmp greeting.txt ../out/git.txt
[ "$(git rev-list --count HEAD)" = 1 ]
[ -z "$(git remote)" ]
printf 'HANLIN_RESULT_git='
sha256sum ../out/git.txt | cut -d ' ' -f 1
