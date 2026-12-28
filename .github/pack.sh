set -uo pipefail
say() { echo "$*"; printf '%s%%0A' "$*" >> /tmp/said; }
ms() { python3 -c 'import time; print(int(time.time()*1000))'; }
N=$(command -v node || cat "$HOME/.xenoci-repo-disk/node"); say "node $($N --version) cores $(sysctl -n hw.ncpu)"
S=$(ms); sleep 1
T=$(ms); swift build --build-tests 2>&1 | tail -1; say "build $(( $(ms) - T ))ms"
say "volume $(df -k "$(cd .build && pwd -P)" | tail -1 | awk '{print $1, $6, $3}')"
say "$($N .github/bench.mjs .build $S spm)"
T=$(ms); swift build --build-tests > /tmp/again 2>&1; say "again $(( $(ms) - T ))ms compiled $(grep -cE 'Compiling|Emitting|Linking' /tmp/again) $(tail -1 /tmp/again)"
X=$(xcodebuild -list 2>/dev/null | awk '/Schemes:/{f=1;next} f&&NF{print $1; exit}'); say "scheme $X"
DD="$HOME/Library/Developer/Xcode/DerivedData"; say "derived $(cd "$DD" && pwd -P)"
S=$(ms); sleep 1; T=$(ms); xcodebuild -scheme "$X" -destination 'platform=macOS' build > /tmp/x1 2>&1; say "xcode rc $? $(( $(ms) - T ))ms compiled $(grep -cE '^(SwiftCompile|CompileC|Ld|Libtool)' /tmp/x1) $(tail -2 /tmp/x1 | tr '\n' ' ')"
say "$($N .github/bench.mjs "$DD" $S xcode)"
T=$(ms); xcodebuild -scheme "$X" -destination 'platform=macOS' build > /tmp/x2 2>&1; say "xcode again rc $? $(( $(ms) - T ))ms compiled $(grep -cE '^(SwiftCompile|CompileC|Ld|Libtool)' /tmp/x2)"
say "left over $(ls -a "$HOME/.xenoci-disk" | grep -c xenoci-pack)"
say "volume $(df -k "$(cd .build && pwd -P)" | tail -1 | awk '{print $3}')"
echo "::notice title=pack::$(cat /tmp/said)"
