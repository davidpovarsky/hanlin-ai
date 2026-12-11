set -eu
sum=0
index=1
while [ "$index" -le 10000 ]; do
    sum=$((sum + index))
    index=$((index + 1))
done
printf 'HANLIN_SHARED_SHELL_SUM=%s\n' "$sum"
