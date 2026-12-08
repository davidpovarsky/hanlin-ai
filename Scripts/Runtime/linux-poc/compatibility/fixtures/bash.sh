set -euo pipefail
cd /work/hanlin-compat
bash --version
values=(1 2 3 4 5)
sum=0
for value in "${values[@]}"; do sum=$((sum + value)); done
[[ "$sum" == 15 ]]
printf '%s\n' "$sum" > out/bash.txt
cat fixtures/hello.txt >> out/bash.txt
printf 'HANLIN_RESULT_bash='
sha256sum out/bash.txt | cut -d ' ' -f 1
