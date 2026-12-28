set -uo pipefail
say() { echo "$*"; printf '%s%%0A' "$*" >> /tmp/said; }
ms() { python3 -c 'import time; print(int(time.time()*1000))'; }
touch /tmp/mark; sleep 1
T=$(ms); swift build --build-tests 2>&1 | tail -1; say "build $(( $(ms) - T ))ms"
ROOT=$(cd .build && pwd -P); say "volume $(df -k "$ROOT" | tail -1 | awk '{print $1, $6}')"
cd "$ROOT"; find . -type f -newer /tmp/mark -size +4k -print0 > /tmp/list0
say "files $(tr -cd '\0' < /tmp/list0 | wc -c | tr -d ' ') written $(xargs -0 du -k < /tmp/list0 | awk '{n+=$1} END {printf "%.0f", n/1024}')MB all $(du -sm . | cut -f1)MB"
say "disk used before $(df -k . | tail -1 | awk '{print $3}')KB"
if [ "$(cat "$GITHUB_WORKSPACE/.github/pack")" = 1 ]; then
  T=$(ms); xargs -0 -P 8 -n 16 sh -c 'for f do ditto --hfsCompression "$f" "$f.xp" && cmp -s "$f" "$f.xp" && mv -f "$f.xp" "$f" || { rm -f "$f.xp"; echo left; }; done' x < /tmp/list0 > /tmp/left; sync; say "packed in $(( $(ms) - T ))ms left $(wc -l < /tmp/left | tr -d ' ')"
fi
say "written now $(xargs -0 du -k < /tmp/list0 | awk '{n+=$1} END {printf "%.0f", n/1024}')MB disk used after $(df -k . | tail -1 | awk '{print $3}')KB"
echo "::notice title=pack::$(cat /tmp/said)"
