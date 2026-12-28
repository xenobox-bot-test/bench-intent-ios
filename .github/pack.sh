set -uo pipefail
say() { echo "$*"; }
ms() { python3 -c 'import time; print(int(time.time()*1000))'; }
N=$(command -v node || cat "$HOME/.xenoci-repo-disk/node"); D="$HOME/.xenoci-disk"
V=$(df "$D/" | tail -1 | awk '{print $1}'); START=$(( $(stat -f %m "$HOME/.xenoci-repo-disk/state.json") - 60 ))
P=$(command -v python3)
sudo -n "$P" .github/split.py before "$D/" "$V" $START /tmp/split.pickle
S=$(ms); sleep 1
T=$(ms); swift build --build-tests 2>&1 | tail -1; say "build $(( $(ms) - T ))ms"
say "$($N .github/bench.mjs .build $S spm)"
sudo -n "$P" .github/split.py after "$D/" "$V" $START /tmp/split.pickle
say "used $(df -k "$D/" | tail -1 | awk '{print $3}')"
