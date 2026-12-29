#!/usr/bin/env bash
# 目覚まし等のネイティブ(Java/Kotlin)を、型まで検査するだけの確認(APK は作らない・実行もしない)。
# android.jar(SDK) と flutter.jar(Flutter 同梱) に対して kotlinc→javac の順に通す。
# 実機の挙動は分からない。実機確認の代わりにはならない。
set -euo pipefail
cd "$(dirname "$0")/.."
SRC=${NATIVE_SRC:-android/app/src/main}
SDK=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}
[ -n "$SDK" ] || { echo "ANDROID_HOME 未設定" >&2; exit 2; }
AJAR=$(ls -d "$SDK"/platforms/android-36/android.jar 2>/dev/null || true)  # 本体の compileSdk(flutter 既定)に近い36に固定
[ -f "$AJAR" ] || { echo "android.jar が見つからない" >&2; exit 2; }
FROOT=$(dirname "$(dirname "$(readlink -f "$(command -v flutter)")")")
FJAR=$(ls "$FROOT"/bin/cache/artifacts/engine/android-arm64*/flutter.jar 2>/dev/null | head -1)
[ -f "$FJAR" ] || FJAR=$(find "$FROOT/bin/cache/artifacts/engine" -name flutter.jar | head -1)
[ -f "$FJAR" ] || { echo "flutter.jar が見つからない(flutter precache --android)" >&2; exit 2; }
OUT=$(mktemp -d); trap 'rm -rf "$OUT"' EXIT
JAVAS=$(find "$SRC/java" -name '*.java' ! -path '*GeneratedPluginRegistrant*')
KTS=$(find "$SRC/kotlin" -name '*.kt')
# AAPT が作る R と、Gradle の依存(androidx)は無いので、res/ から R の骨だけ、androidx は注釈・LifecycleOwner の骨だけ作る。
STUB="$OUT/stub"; mkdir -p "$STUB/androidx/annotation" "$STUB/androidx/lifecycle"
printf 'package androidx.annotation;\npublic @interface Keep {}\n' > "$STUB/androidx/annotation/Keep.java"
printf 'package androidx.annotation;\npublic @interface NonNull {}\n' > "$STUB/androidx/annotation/NonNull.java"
printf 'package androidx.annotation;\npublic @interface Nullable {}\n' > "$STUB/androidx/annotation/Nullable.java"
printf 'package androidx.lifecycle;\npublic interface LifecycleOwner {}\n' > "$STUB/androidx/lifecycle/LifecycleOwner.java"
python3 - "$SRC/res" "$STUB" <<'PY'
import os,re,sys
res,stub=sys.argv[1:]
t={}
for d in sorted(os.listdir(res)):
    typ=d.split('-')[0]
    if typ=='values': continue
    for f in os.listdir(os.path.join(res,d)):
        t.setdefault(typ,set()).add(f.split('.')[0])
        if typ=='layout':
            for m in re.finditer(r'@\+id/(\w+)',open(os.path.join(res,d,f),encoding='utf-8').read()):
                t.setdefault('id',set()).add(m.group(1))
o='package com.toriscollection.toris_app;\npublic final class R {\n'
for k,v in t.items():
    o+='  public static final class %s {\n'%k+''.join('    public static final int %s = 0;\n'%n for n in sorted(v))+'  }\n'
open(os.path.join(stub,'R.java'),'w').write(o+'}\n')
PY
STUBS=$(find "$STUB" -name '*.java')
echo "対象: Java $(echo "$JAVAS" | wc -l) / Kotlin $(echo "$KTS" | wc -l) ファイル"
echo "android.jar=$AJAR"; echo "flutter.jar=$FJAR"
CP="$AJAR:$FJAR"
# 1) Kotlin(Java のシンボルも読ませる)
kotlinc -nowarn -no-stdlib -no-reflect -jvm-target 17 -classpath "$CP:$(dirname "$(readlink -f "$(command -v kotlinc)")")/../lib/kotlin-stdlib.jar" -d "$OUT/kt" $KTS $JAVAS $STUBS
# 2) Java(Kotlin の出力を見せる)
mkdir -p "$OUT/java"
javac -Xlint:none --release 17 -classpath "$CP:$OUT/kt:$(dirname "$(readlink -f "$(command -v kotlinc)")")/../lib/kotlin-stdlib.jar" -d "$OUT/java" $JAVAS $STUBS
echo "OK: ネイティブのコンパイル確認 通過"
