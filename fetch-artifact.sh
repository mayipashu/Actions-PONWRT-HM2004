#!/bin/bash
# 从 Actions artifact 并行分段下载（单连接 ~55KB/s 太慢，8 段并行）
# 用法: fetch-artifact.sh <run_id> <artifact_name> <输出目录>
#       需要环境变量 GITHUB_TOKEN（不要写死在脚本里，避免泄露）
set -euo pipefail
TOKEN="${GITHUB_TOKEN:?请设置环境变量 GITHUB_TOKEN}"
REPO="mayipashu/Actions-PONWRT-HM2004"
RUN_ID="${1:?run_id}"
ART="${2:?artifact_name}"
OUT="${3:-/tmp/art}"
mkdir -p "$OUT"

# 1. artifact 还没就绪时轮询
for i in $(seq 1 30); do
  json=$(curl -sL -H "Authorization: token $TOKEN" "https://api.github.com/repos/$REPO/actions/runs/$RUN_ID/artifacts")
  AID=$(echo "$json" | python3 -c "
import json,sys
d=json.load(sys.stdin)
for a in d.get('artifacts',[]):
    if a['name']=='$ART': print(a['id']); break")
  [ -n "$AID" ] && break
  echo "...等待 artifact 出现 ($i/30)"; sleep 20
done
[ -n "${AID:-}" ] || { echo "❌ artifact 未出现"; exit 1; }
echo "✅ artifact id=$AID"

# 2. 获取签名下载 URL
LOC=$(curl -sI -H "Authorization: token $TOKEN" \
  "https://api.github.com/repos/$REPO/actions/artifacts/$AID/zip" \
  | grep -i "^location:" | awk '{print $2}' | tr -d '\r')
[ -n "$LOC" ] || { echo "❌ 无 Location"; exit 1; }

# 3. 探测总大小
CLEN=$(curl -sI "$LOC" | grep -i "^content-length:" | awk '{print $2}' | tr -d '\r')
echo "总大小: $((CLEN/1048576)) MB"
SEGS=8
SZ=$((CLEN / SEGS))

# 4. 8 段并行下载
for i in $(seq 0 $((SEGS-1))); do
  START=$((i * SZ))
  END=$([ $i -eq $((SEGS-1)) ] && echo $((CLEN-1)) || echo $((START + SZ - 1)))
  curl -sL -r "$START-$END" "$LOC" -o "$OUT/seg$i" &
done
wait

# 5. 合并 + 解压
cat "$OUT"/seg[0-7] > "$OUT/artifact.zip"
rm -f "$OUT"/seg[0-7]
cd "$OUT" && unzip -oq artifact.zip && rm artifact.zip
echo "✅ 下载解压完成:"
find "$OUT" -maxdepth 2 -name "*.itb" -o -maxdepth 2 -name "*.bin" 2>/dev/null | head