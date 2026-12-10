set -euo pipefail
node --test Scripts/Audit/Tests/expo-operation-contract.test.mjs \
  2>&1 | tee expo-operation-contract-tests.log
