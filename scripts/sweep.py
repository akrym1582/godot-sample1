"""CI-only driver for unmodified builds. Read post-draw timestamps from guest logcat."""
import json, statistics, subprocess, sys
rev = sys.argv[1]
pkg = 'org.islandlife.ci'
def shell(*args):
    return subprocess.check_output(['adb','shell',*map(str,args)],text=True,timeout=40).strip()
print(shell("am","start","-W","-a","android.intent.action.MAIN","-c",
            "android.intent.category.LAUNCHER","-n",pkg+"/com.godot.game.GodotAppLauncher"))
pid = shell('pidof',pkg)
assert pid.isdigit()
p = subprocess.Popen(['adb','logcat','--pid='+pid,'-v','epoch','-s','godot:I'],text=True,stdout=subprocess.PIPE)
def next_frame():
    for line in p.stdout:
        if 'ERROR:' in line:
            raise RuntimeError(line)
        if 'IslandLife frame ' in line:
            return float(line.split()[0]),json.loads(line.split('IslandLife frame ',1)[1])
    raise RuntimeError('lost stream')
try:
    while True:
        _,s = next_frame()
        if s['size']==[960,540] and s['frame']>=8:
            break
    assert s['eco'] and not s['stats']
    for eco,key in [(True,'meter'),(False,'detail')]:
        shell('input','tap',*s[key])
        raw=[]
        while len(raw)<53:
            t,s=next_frame()
            if not s['stats'] or s['eco']!=eco:
                continue
            assert s['bones']==(58 if rev=='ae7c256' else 62)
            assert s['pose']=='Idle' and not s['moving'] and s['size']==[960,540] and not s['near']
            assert s['camera']==[-.125,0.,4.55] and max(map(abs,s['pos']))<.01
            if raw:
                assert s['frame']==raw[-1][1]+1
            raw.append((t,s['frame']))
        x=[round((v[0]-u[0])*1000,2) for u,v in zip(raw[16:],raw[17:])]
        print('PAIR',rev,'Low' if eco else 'High',len(x),statistics.median(x),sorted(x)[34],statistics.mean(x),x)
    print([r for r in shell('dumpsys','meminfo',pkg).splitlines() if 'TOTAL PSS' in r])
finally:
    p.terminate()
