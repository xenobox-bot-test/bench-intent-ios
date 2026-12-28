set -uo pipefail
ms() { python3 -c 'import time; print(int(time.time()*1000))'; }
W=$(pwd -P); K="$HOME/.xenoci-disk/home/ex56-probe"; mkdir -p "$K" /tmp/now; X=$(cd "$(xcode-select -p)" && pwd -P)
facts() {
  echo "machine $(ioreg -rd1 -c IOPlatformExpertDevice | awk -F'"' '/IOPlatformUUID/ {print substr($4,1,8)}') host $(hostname | shasum | cut -c1-8) model $(sysctl -n hw.model) cpu $(sysctl -n machdep.cpu.brand_string) cores $(sysctl -n hw.activecpu) mem $(sysctl -n hw.memsize)"
  echo "os $(sw_vers -buildVersion) xcode $(xcodebuild -version | tail -1) swift $(swift --version 2>/dev/null | shasum | cut -c1-8) sdk $(xcrun --show-sdk-path)"
  echo "tmp $(getconf DARWIN_USER_TEMP_DIR) cache $(getconf DARWIN_USER_CACHE_DIR)"
  echo "xcodes $(ls -d /Applications/Xcode*.app | tr '\n' ' ')"
  for f in "$W" "$W/Package.swift" "$W/Package.resolved" "$W/.build" "$X/Toolchains/XcodeDefault.xctoolchain/usr/bin/clang" / "$HOME"; do stat -f 'dev %d inode %i mtime %Fm size %z %N' "$f"; done
  find "$X/Toolchains/XcodeDefault.xctoolchain/usr" -maxdepth 3 -print0 | xargs -0 stat -f '%N %m %z %p' | shasum | sed 's/^/toolchain /'
  find "$X/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk/usr" "$X/Platforms/MacOSX.platform/Developer/usr" "$X/Platforms/MacOSX.platform/Developer/Library" -maxdepth 4 -print0 | xargs -0 stat -f '%N %m %z %p' | shasum | sed 's/^/sdk /'
  python3 -c 'import os,hashlib
for k,v in sorted(os.environ.items()): print("env",k,hashlib.sha256(v.encode()).hexdigest()[:8])'
}
plan() { mkdir -p "$1"; for f in .build/debug.yaml .build/*/debug/description.json .build/*/debug/swift-version*.txt .build/workspace-state.json; do [ -f "$f" ] && cp "$f" "$1/$(basename "$f")"; done; ls -la .build .build/*/debug 2>/dev/null | awk '{print $1,$5,$9,$10,$11}' > "$1/list.txt"; find . -path ./.build -prune -o -path ./.git -prune -o -type d -print0 | xargs -0 stat -f '%N %Fm %p' > "$1/dirs.txt"; }
facts > /tmp/now/facts.txt 2>&1; plan /tmp/before
sed 's/^/again fact /' /tmp/now/facts.txt | grep -v ' env '
[ -f "$K/facts.txt" ] && diff "$K/facts.txt" /tmp/now/facts.txt | sed 's/^/again factdiff /'
[ -d "$K/plan" ] && diff -rq "$K/plan" /tmp/before | sed 's/^/again since last save /'
T=$(ms); swift build --build-tests -v > /tmp/b.txt 2>&1; echo "again probe $(( $(ms) - T ))ms lines $(wc -l < /tmp/b.txt | tr -d ' ') swiftc $(grep -c 'swiftc\|swift-frontend' /tmp/b.txt) ondisk $(grep -c 'on-disk' /tmp/b.txt) $(tail -1 /tmp/b.txt | cut -c1-120)"
head -40 /tmp/b.txt | cut -c1-260 | sed 's/^/again v /'
plan /tmp/after
diff -rq /tmp/before /tmp/after | sed 's/^/again plan /'
for f in debug.yaml description.json; do python3 - "$f" <<'E'
import sys,difflib,re
f=sys.argv[1]
try: a,b=[re.sub(r'([,{\[])',r'\1\n',open('/tmp/%s/%s'%(d,f)).read()).split('\n') for d in ('before','after')]
except OSError as e: print('again plandiff',f,type(e).__name__); sys.exit()
n=0
for l in difflib.unified_diff(a,b,lineterm='',n=0):
    if l[:3] in ('---','+++') or l[:2]=='@@': continue
    n+=1
    if n<=24: print('again plandiff',f,l[:260])
print('again plandiff',f,'lines',n)
E
done
grep 'on-disk\|description' /tmp/b.txt | head -3 | cut -c1-200 | sed 's/^/again d /'
rm -rf "$K/plan"; cp -R /tmp/after "$K/plan"; cp /tmp/now/facts.txt "$K/facts.txt"
T=$(ms); swift build --build-tests > /tmp/b2.txt 2>&1; echo "again second $(( $(ms) - T ))ms $(tail -1 /tmp/b2.txt)"
