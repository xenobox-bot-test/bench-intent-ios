set -uo pipefail
ms() { python3 -c 'import time; print(int(time.time()*1000))'; }
B=$(cd .build 2>/dev/null && pwd -P); K="$HOME/.xenoci-disk/home/ex56-src.txt"
echo "again host $(sw_vers -productVersion) $(xcodebuild -version | tr '\n' ' ') $(xcode-select -p) build $B work $(pwd -P)"
X=$(cd "$(xcode-select -p)" && pwd -P); K2="$HOME/.xenoci-disk/home/ex56-tool.txt"
for f in "$X/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift-frontend" "$X/Toolchains/XcodeDefault.xctoolchain/usr/bin/clang" "$X/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk/SDKSettings.json" "$X/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk/usr/include/stdio.h" "$X/../version.plist" /usr/bin/swift; do stat -L -f '%N %Fm %z %i' "$f"; done > /tmp/tool.txt 2>&1
sed 's/^/again tool /' /tmp/tool.txt
[ -f "$K2" ] && { diff -q "$K2" /tmp/tool.txt > /dev/null && echo 'again tool same' || echo 'again tool differs'; }
cp /tmp/tool.txt "$K2"
git ls-files -z -- . ':!.github' | xargs -0 stat -f '%N %Fm %z' > /tmp/src.txt
if [ -f "$K" ]; then echo "again files $(wc -l < /tmp/src.txt | tr -d ' ') times differ $(diff "$K" /tmp/src.txt | grep -c '^>')"; diff "$K" /tmp/src.txt | head -8 | sed 's/^/again diff /'; else echo 'again first'; fi
python3 - <<'E'
import json, os
h = os.path.expanduser('~'); st = json.load(open(h + '/.xenoci-repo-disk/state.json')); block = (st.get('lease') or {}).get('block') or {}
def load(p):
    try: return json.load(open(p))
    except Exception as e: return {'missing': type(e).__name__}
saved = load(h + '/.xenoci-disk/source-times.json'); here = load(h + '/.xenoci-repo-disk/source-times.json')
print('again lease generation', (st.get('lease') or {}).get('generation'), 'follows last save', saved.get('object') == block.get('base'), 'saved keys', {k: len(v) for k, v in (saved.get('tops') or {}).items()} or saved.get('missing'), 'ready', st.get('ready'), 'build records', len(st.get('buildRecords') or []))
try: print('again marks', open(h + '/.xenoci-repo-disk/mtime-done').read().split('\n'))
except OSError as e: print('again marks none')
for top, files in here.items():
    if top == 'missing': continue
    old = next(iter((saved.get('tops') or {'': {}}).values()))
    same = sum(1 for rel, v in files.items() if rel in old and old[rel][0] == v[0]); kept = sum(1 for rel, v in files.items() if rel in old and old[rel][0] == v[0] and old[rel][1] == v[1])
    print('again source notes', len(files), 'same content', same, 'time kept', kept)
E
T=$(ms); swift build --build-tests > /tmp/b.txt 2>&1; echo "again build $(( $(ms) - T ))ms lines $(wc -l < /tmp/b.txt | tr -d ' ') compiling $(grep -c Compiling /tmp/b.txt) $(tail -1 /tmp/b.txt)"
grep -v -E 'warning|note' /tmp/b.txt | head -12 | cut -c1-200 | sed 's/^/again line /'
cp /tmp/src.txt "$K"
T=$(ms); swift build --build-tests > /tmp/b2.txt 2>&1; echo "again second $(( $(ms) - T ))ms $(tail -1 /tmp/b2.txt)"
