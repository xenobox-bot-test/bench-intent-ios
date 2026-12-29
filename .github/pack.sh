set -uo pipefail
ms() { python3 -c 'import time; print(int(time.time()*1000))'; }
W=$(pwd -P); K="$HOME/.xenoci-disk/home/ex56-why"; mkdir -p "$K" /tmp/now; X=$(cd "$(xcode-select -p)" && pwd -P); D="$X/Platforms/MacOSX.platform/Developer/SDKs"
{
  echo "xcodes $(ls -d /Applications/Xcode*.app | wc -l | tr -d ' ') build $(xcodebuild -version | tail -1) os $(sw_vers -buildVersion) cores $(sysctl -n hw.activecpu)"
  for f in / "$W" "$W/.build" "$X" "$D" "$D"/*.sdk "$D/MacOSX.sdk/usr/include" "$X/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift-frontend" "$X/usr/bin/xcodebuild"; do stat -f 'stat dev %d inode %i mtime %Fm ctime %Fc birth %FB size %z %N' "$f"; stat -L -f 'real dev %d inode %i mtime %Fm %N' "$f"; done
  find "$W/.build/" -name '*sdkstatcache*' -print0 | xargs -0 stat -f 'cache size %z mtime %Fm %N'
  find "$W/.build/" -name '*.sdkstatcache' -print0 | xargs -0 shasum | sed 's/^/cachesum /'
  python3 -c 'import os,hashlib
for k,v in sorted(os.environ.items()): print("env",k,hashlib.sha256(v.encode()).hexdigest()[:8])'
} > /tmp/now/facts.txt 2>&1
grep -v '^env' /tmp/now/facts.txt | sed 's/^/again fact /'
[ -f "$K/facts.txt" ] && diff "$K/facts.txt" /tmp/now/facts.txt | sed 's/^/again factdiff /'
echo "again folders $(cd "$W" && find .build/ -maxdepth 4 -type d | head -30 | tr '\n' ' ')"
python3 - "$X" <<'E' 2>&1 | sed 's/^/again metal /'
import subprocess,plistlib,glob,hashlib,os,sys
r=subprocess.run(['/usr/bin/xcrun','--find','metal'],capture_output=True,text=True); print('find',r.stdout.strip() or r.stderr.strip()[:200])
ids=[]
p=r.stdout.strip()
while p and p!='/' and os.path.basename(p)!='Metal.xctoolchain': p=os.path.dirname(p)
for f in ([p+'/ToolchainInfo.plist'] if p and p!='/' else [])+[sys.argv[1]+'/Toolchains/XcodeDefault.xctoolchain/ToolchainInfo.plist']:
    d=plistlib.load(open(f,'rb')); print(f[-70:],{k:v for k,v in d.items() if isinstance(v,str)}); ids.append(d['Identifier'])
s=plistlib.load(open(sys.argv[1]+'/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk/SDKSettings.plist','rb')).get('Toolchains'); print('sdk toolchains',s)
for t in (ids,ids+(s or []),ids[:1],ids[1:]): print(hashlib.md5(' '.join(t).encode()).hexdigest(),t)
for f in glob.glob('/System/Library/AssetsV2/com_apple_MobileAsset_MetalToolchain/*.asset/Info.plist')+glob.glob('/private/var/run/com.apple.security.cryptexd/mnt/*MetalToolchain*/*/ToolchainInfo.plist'):
    d=plistlib.load(open(f,'rb')); print('asset',f[-90:],{k:v for k,v in (d.get('MobileAssetProperties') or d).items() if isinstance(v,(str,int))})
E
T=$(ms); swift build --build-tests -v --experimental-task-backtraces > /tmp/b.txt 2>&1; echo "again why $(( $(ms) - T ))ms lines $(wc -l < /tmp/b.txt | tr -d ' ') $(grep 'Build complete' /tmp/b.txt | cut -c1-80)"
python3 - "$K/commands.txt" <<'E'
import re,sys,os,collections,difflib
t=open('/tmp/b.txt',errors='replace').read().split('\n')
seen=collections.Counter(); i=0
while i<len(t):
    if 'Task backtrace' in t[i]:
        j=i+1; block=[]
        while j<len(t) and re.match(r'\s*#\d+',t[j]): block.append(t[j].strip()); j+=1
        seen['\n'.join(block)]+=1; i=j
    else: i+=1
print('again traces',sum(seen.values()),'different',len(seen))
roots=collections.Counter(b.split('\n')[-1][:300] for b in seen.elements())
for r,n in roots.most_common(20): print('again root',n,r)
for b,n in seen.most_common(14):
    print('again trace',n)
    for l in b.split('\n')[:9]: print('again trace  ',l[:300])
cmds=[l.strip() for l in t if re.search(r'swift-driver|bin/swiftc ',l) and len(l)>300]
new=sorted(set(cmds)); print('again commands',len(new))
old=open(sys.argv[1]).read().split('\n') if os.path.exists(sys.argv[1]) else []
a=[w for l in old for w in l.split(' ')]; b=[w for l in new for w in l.split(' ')]
d=[x for x in difflib.unified_diff(a,b,lineterm='',n=0) if x[:2]!='@@' and x[:3] not in('---','+++')] if old else ['no earlier commands']
print('again commanddiff',len(d))
for x in d[:30]: print('again commanddiff',x[:260])
if new: open(sys.argv[1],'w').write('\n'.join(new))
E
grep -n 'status changed\|Building from scratch\|on-disk\|Create build description' /tmp/b.txt | cut -c1-200 | sed 's/^/again note /'
cp /tmp/now/facts.txt "$K/facts.txt"
find "$W/.build/" -name '*.sdkstatcache' -print0 | xargs -0 stat -f 'again cacheafter size %z mtime %Fm %N'
T=$(ms); swift build --build-tests > /tmp/b2.txt 2>&1; echo "again second $(( $(ms) - T ))ms $(tail -1 /tmp/b2.txt)"
