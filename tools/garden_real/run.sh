#!/bin/sh
# 京都4種の見本を描く(GPU なしで約30秒)。要: node, playwright(chromium), python3 + pillow + numpy, IPA ゴシック
set -e
cd "$(dirname "$0")"
[ -d node_modules ] || npm i --ignore-scripts
mkdir -p bark out
for b in oak willow; do for k in color normal; do cp "node_modules/@dgreenheck/ez-tree/src/lib/assets/bark/${b}_${k}_1k.jpg" bark/; done; done
# esbuild の実体(--ignore-scripts でも optionalDependencies から入る)
npx esbuild main.js --bundle --outfile=bundle.js --format=iife --log-level=warning
echo '<script src="bundle.js"></script>' > index.html
node shot.js kyoto.json & a=$!
node shot.js close.json & b=$!
wait $a; wait $b
python3 compose.py
