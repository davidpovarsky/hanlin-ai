set -eu
cd /work/hanlin-compat
npm --version
mkdir npm-work
cd npm-work
npm --offline --ignore-scripts --no-audit --no-fund --cache /work/hanlin-compat/npm-cache pack ../fixtures/npm-package --pack-destination .
npm --offline --ignore-scripts --no-audit --no-fund --cache /work/hanlin-compat/npm-cache install --package-lock=false --save=false ./hanlin-compat-fixture-1.0.0.tgz
node -e 'const f=require("hanlin-compat-fixture");const fs=require("node:fs");const crypto=require("node:crypto");if(f.answer()!==42)throw new Error("local module value");const b=Buffer.from("42\n");fs.writeFileSync("../out/npm.txt",b);console.log("HANLIN_RESULT_npm="+crypto.createHash("sha256").update(fs.readFileSync("../out/npm.txt")).digest("hex"));'
