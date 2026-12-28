set -uo pipefail
say() { echo "$*"; printf '%s%%0A' "$*" >> /tmp/said; }
ms() { python3 -c 'import time; print(int(time.time()*1000))'; }
A=$(git rev-parse HEAD); B=$(cat .github/other); git fetch -q --depth 1 origin "$B"
swift build > /dev/null 2>&1; swift build --build-tests > /dev/null 2>&1
T=$(ms); swift build --build-tests 2>&1 | tail -1; say "no change build before $(( $(ms) - T ))ms"
sleep 1; touch /tmp/mark; sleep 1
git checkout -q "$B" -- Sources Tests
T=$(ms); swift build --build-tests 2>&1 | tail -1; say "changed build $(( $(ms) - T ))ms"
ROOT=$(cd .build && pwd -P); cd "$ROOT"
find . -type f -newer /tmp/mark -size +4k -print0 > /tmp/list0
say "files $(tr -cd '\0' < /tmp/list0 | wc -c | tr -d ' ') all of .build $(du -sm . | cut -f1)MB"
say "written $(xargs -0 du -k < /tmp/list0 | awk '{n+=$1} END {printf "%.0f", n/1024}')MB cores $(sysctl -n hw.ncpu)"
mkdir -p /tmp/packed; O=$(df -k /tmp/packed | tail -1 | awk '{print $1}'); say "volumes build $(df -k . | tail -1 | awk '{print $1}') packed $O"
T=$(ms); xargs -0 -P 8 -n 16 sh -c 'for f do d="/tmp/packed/$(dirname "$f")"; mkdir -p "$d"; ditto --hfsCompression "$f" "/tmp/packed/$f"; done' x < /tmp/list0; say "ditto pack $(( $(ms) - T ))ms"
say "packed $(du -sm /tmp/packed | cut -f1)MB compressed files $(find /tmp/packed -type f -flags +compressed | wc -l | tr -d ' ')"
T=$(ms); find /tmp/packed -type f -print0 | xargs -0 cat | shasum > /tmp/sum; say "read packed $(( $(ms) - T ))ms"
T=$(ms); xargs -0 cat < /tmp/list0 | shasum > /tmp/sum2; say "read plain $(( $(ms) - T ))ms"
BAD=0; while IFS= read -r -d '' f; do cmp -s "$f" "/tmp/packed/$f" || BAD=$((BAD+1)); done < /tmp/list0; say "different files $BAD"
cd - > /dev/null
T=$(ms); swift build --build-tests 2>&1 | tail -1; say "no change build after a change $(( $(ms) - T ))ms"
(cd /tmp/packed && find . -type f -print0) | while IFS= read -r -d '' f; do ditto --hfsCompression "$ROOT/$f" "$ROOT/$f.xp" && mv -f "$ROOT/$f.xp" "$ROOT/$f"; done
say "in place compressed $(find "$ROOT" -type f -flags +compressed | wc -l | tr -d ' ') all of .build $(du -sm "$ROOT" | cut -f1)MB"
T=$(ms); swift build --build-tests > /tmp/again 2>&1; say "no change build over packed files $(( $(ms) - T ))ms lines $(wc -l < /tmp/again | tr -d ' ') compiled $(grep -c -i 'compiling\|linking' /tmp/again)"
T=$(ms); swift build --build-tests > /tmp/again 2>&1; say "and once more $(( $(ms) - T ))ms"
git checkout -q "$A" -- Sources Tests
T=$(ms); swift build --build-tests > /tmp/again 2>&1; say "changed build over packed files $(( $(ms) - T ))ms rc $?"
echo "::notice title=apfs::$(cat /tmp/said)"
