#!/bin/sh
# 京都の本物寄りの4種(カキ・モミジ・ナンテン・マツ)を、①〜④と季節の姿ぶん切り抜く。GPU なしで約15分。
# 使い方: tools/garden_real/run.sh <out_dir> <satoyama_depth.png> [kind@spot,...]
# 要: node, playwright(chromium), python3 + pillow + numpy。つづきは README「アプリに入れるまで」。
set -e
OUT=$(realpath "$1"); DEPTH=$(realpath "$2")
cd "$(dirname "$0")"
[ -d node_modules ] || npm i --ignore-scripts
mkdir -p bark out "$OUT"
for b in oak willow; do for k in color normal; do cp "node_modules/@dgreenheck/ez-tree/src/lib/assets/bark/${b}_${k}_1k.jpg" bark/; done; done
# esbuild の実体(--ignore-scripts でも optionalDependencies から入る)
npx esbuild main.js --bundle --outfile=bundle.js --format=iife --log-level=warning
echo '<script src="bundle.js"></script>' > index.html
python3 cutouts_real.py "$OUT" "$DEPTH" $3
