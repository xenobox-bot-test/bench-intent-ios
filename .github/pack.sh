set -uo pipefail
ms() { python3 -c 'import time; print(int(time.time()*1000))'; }
W=$(pwd -P); B=$(cd .build && pwd -P 2>/dev/null || true); X=$(cd "$(xcode-select -p)" && pwd -P); BIN="$X/Toolchains/XcodeDefault.xctoolchain/usr/bin"
echo "factor place work $W build $B link $(readlink .build || echo none) xcode $X $(xcodebuild -version | tr '\n' ' ') $(sysctl -n hw.ncpu)cpu"
wrote() { python3 - "$1" "$2" <<'E'
import os, sys
n = b = 0
for d, _, fs in os.walk(sys.argv[1]):
    for f in fs:
        try: s = os.lstat(os.path.join(d, f))
        except OSError: continue
        if s.st_mtime * 1000 > float(sys.argv[2]): n += 1; b += s.st_blocks * 512
print('%d files %.1fMB' % (n, b / 1e6))
E
}
go() {
  local t; t=$(ms); (cd "$2" && swift build --build-tests) > /tmp/b.txt 2>&1; local code=$?
  echo "factor $1 code $code $(( $(ms) - t ))ms compiling $(grep -c -E 'Compiling|SwiftCompile|CompileC' /tmp/b.txt) lines $(wc -l < /tmp/b.txt | tr -d ' ') wrote $(wrote "$(cd "$2/.build" && pwd -P)" "$t")"
}
go first .
go same1 .
go same2 .
git ls-files -z | xargs -0 touch; go source_times .
go after_source .
git ls-files -z '*Package.swift' '*Package.resolved' | xargs -0 touch; go package_times .
go after_package .
git ls-files -z | while IFS= read -r -d '' f; do [ -f "$f" ] && [ ! -L "$f" ] && cp -p "$f" "$f.ex56" && mv "$f.ex56" "$f"; done; go source_inodes .
go after_inodes .
sudo -n touch "$BIN/swift-frontend" "$BIN/clang" && go compiler_times . || echo 'factor compiler_times refused'
go after_compiler .
S="$X/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
sudo -n touch "$S/SDKSettings.json" "$S/SDKSettings.plist" "$X/../version.plist" "$X/../Info.plist" && go sdk_times . || echo 'factor sdk_times refused'
go after_sdk .
A="$(dirname "$W")/ex56-other"; mkdir -p "$A"; git archive HEAD | tar -x -C "$A" -m
git ls-files -z | (cd "$W" && xargs -0 -I{} touch -r {} "$A/{}")
if [ -L .build ]; then ln -sfn "$B" "$A/.build"; else mv .build "$A/.build"; fi
go other_path "$A"
go other_again "$A"
rm -rf "$A"
