set -uo pipefail
say() { echo "$*"; printf '%s%%0A' "$*" >> /tmp/said; }
ms() { python3 -c 'import time; print(int(time.time()*1000))'; }
N=$(command -v node || cat "$HOME/.xenoci-repo-disk/node")
D="$HOME/.xenoci-disk"; V=$(df "$D/" | tail -1 | awk '{print $1}'); R=$(echo "$V" | sed -E 's#/dev/(disk[0-9]+).*#/dev/r\1#')
say "volume $V raw $R size $(diskutil info "$V" | awk -F: '/Disk Size|Volume Used|Personality/{print $2}' | tr -s ' ' | tr '\n' ';')"
look() { sync; sleep 2; say "$(sudo -n "$N" .github/raw.mjs "$R" "$@" 2>&1 | tail -4)"; }
look before
S=$(ms); sleep 1
T=$(ms); swift build --build-tests 2>&1 | tail -1; say "build $(( $(ms) - T ))ms"
look built before
say "$($N .github/bench.mjs .build $S spm)"
look packed before built
say "new files outside build $(find "$D/" -newermt "@$((S/1000))" -type f -not -path '*/.build/*' -not -path '*swiftpm-scratch*' -print0 2>/dev/null | xargs -0 stat -f '%b' 2>/dev/null | awk '{n++; s+=$1*512} END {print n, s}')"
echo "::notice title=raw::$(cat /tmp/said)"
