set -uo pipefail
say() { echo "$*"; }
ms() { python3 -c 'import time; print(int(time.time()*1000))'; }
N=$(command -v node || cat "$HOME/.xenoci-repo-disk/node"); D="$HOME/.xenoci-disk"
V=$(df "$D/" | tail -1 | awk '{print $1}'); START=$(stat -f %m "$HOME/.xenoci-repo-disk/state.json"); START=$(( (START - 60) * 1000 ))
used() { sync; df -k "$D/" | tail -1 | awk '{print $3}'; }
say "volume $V used $(used) $(diskutil info "$V" | awk -F: '/Journal|Personality|Allocation Block/{print $2}' | tr -s ' ' | tr '\n' ';')"
$N .github/files.mjs "$D/" $START before
S=$(ms); sleep 1
T=$(ms); swift build --build-tests 2>&1 | tail -1; say "build $(( $(ms) - T ))ms used $(used)"
say "$($N .github/bench.mjs .build $S spm)"
say "volume used $(used)"
$N .github/files.mjs "$D/" $START after
sudo -n fsck_hfs -nl "$V" 2>&1 | tail -4
