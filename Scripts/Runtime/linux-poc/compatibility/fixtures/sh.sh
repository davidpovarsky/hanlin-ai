set -eu
cd /work/hanlin-compat
value=$((6 * 7))
[ "$value" = 42 ]
printf '%s\n' "$value" > out/sh.txt
cat fixtures/hello.txt | tr 'a-z' 'A-Z' >> out/sh.txt
printf 'HANLIN_RESULT_sh='
sha256sum out/sh.txt | cut -d ' ' -f 1
