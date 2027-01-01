"""Drive real Android window rotations. No game state setters or activity restarts on resume."""
import json
import math
import os
import re
from pathlib import Path
import struct
import subprocess
import sys
import time

pkg = sys.argv[1]
portrait, landscape = [540,960], [960,540]
temp = Path(os.environ["RUNNER_TEMP"])
pid = ""
last = 0
preview_revision = os.environ.get("RIG_PREVIEW_REVISION")


def adb(*args):
    return subprocess.check_output(["adb", *map(str,args)], timeout=40)


def shell(*args):
    return adb("shell", *args).decode().strip()


def check(ok, message):
    if not ok:
        raise RuntimeError(message)
    print("PASS", message, flush=True)


def launch():
    print(shell("am","start","-W","-a","android.intent.action.MAIN","-c",
                "android.intent.category.LAUNCHER","-n",pkg+"/com.godot.game.GodotAppLauncher"))


def frame(size, test=lambda s: True, label="", deadline=None):
    global last
    if deadline is None:
        deadline = time.monotonic()+45
    state = None
    while time.monotonic()<deadline:
        check_pid = shell("pidof",pkg)
        if pid != check_pid:
            raise RuntimeError(f"PID changed {pid} -> {check_pid}")
        log = adb("logcat","-d","--pid="+pid,"-v","raw","-s","godot:I").decode()
        if "ERROR:" in log or "SCRIPT ERROR" in log:
            raise RuntimeError(log[-3000:])
        rows = [line[17:] for line in log.splitlines() if line.startswith("IslandLife frame ")]
        if rows:
            state = json.loads(rows[-1])
            if state["frame"]>last and state["size"]==size and test(state):
                x,y,w,h = state["safe"]
                if x<-.5 or y<-.5 or x+w>size[0]+1 or y+h>size[1]+1 or w*h<.65*size[0]*size[1]:
                    raise RuntimeError(f"Invalid HUD {state}")
                if (state["parts"] != 4 or state["bones"] != 91 or
                        state["hair_vertices"] != (32987 if state["near"] else 7884)):
                    raise RuntimeError("Missing fixed hero geometry")
                if preview_revision and state["revision"] != preview_revision:
                    raise RuntimeError("Wrong Rig Preview revision")
                if not preview_revision and not state["jaw_neutral"]:
                    raise RuntimeError("Default Jaw must remain neutral")
                last = state["frame"]
                print("PASS",label,state,flush=True)
                return state
        time.sleep(.25)
    raise RuntimeError(f"No new frame for {label} {size}, last {state}")


def capture(name,size):
    png = adb("exec-out","screencap","-p")
    png_header = png.startswith(b"\x89PNG\r\n\x1a\n") and len(png)>=24
    actual_size = list(struct.unpack(">II",png[16:24])) if png_header else None
    check(actual_size==size and len(png)>12000,
          f"{name} screenshot {actual_size}, expected {size}, {len(png)} bytes")
    (temp/(name+".png")).write_bytes(png)


def turn(size):
    # FULL_USER follows the accelerometer when auto-rotate is enabled.
    acceleration = "9.78:0.3:0.65" if size == landscape else "0.3:9.78:0.65"
    reply = adb("emu","sensor","set","acceleration",acceleration)
    check(b"OK" in reply, f"accelerometer {acceleration}")
    print(adb("emu","sensor","get","acceleration"))


def tap(s,key):
    shell("input","tap",*s[key])


def idle(s):
    return not s["moving"] and s["stick"]==-1 and s["dash"]==-1 and s["pins"]==0


def same(a,b):
    for field in ["camera","hero","world","licenses","automatic","stats","cloth_profile"]:
        check(a[field]==b[field],"retained "+field)
    check(math.dist(a["pos"],b["pos"])<.05 and idle(b),"stationary, no captured pointers")


def orbit(initial):
    # A rendered SurfaceView alone is not proof that Android routes touch
    # to this window. One continuous pointer, one deadline, no re-injection.
    deadline = time.monotonic()+45
    try:
        while time.monotonic()<deadline:
            win = shell("dumpsys","window","displays")
            focus = next((r for r in win.splitlines() if "mCurrentFocus=" in r), "")
            if (pkg+"/" in focus and "no ScreenRotationAnimation" in win
                    and "mRotation=0 mDeferredRotationPauseCount=0" in win):
                break
            time.sleep(.25)
        else:
            raise RuntimeError("Missing portrait input focus "+focus)
        ready = frame(portrait,idle,"orbit ready",deadline)
        same(initial,ready)
        x,y = ready["view"]
        print("Orbit start",focus,ready["safe"],x,y,flush=True)
        shell("input","motionevent","DOWN",x,y)
        frame(portrait,lambda v:v["pins"]==1,"orbit down",deadline)
        shell("input","motionevent","MOVE",x+75,y+35)
        frame(portrait,lambda v:v["pins"]==1 and abs(v["camera"][1])>.05,"orbit drag",deadline)
        shell("input","motionevent","UP",x+75,y+35)
        return frame(portrait,lambda v:idle(v) and abs(v["camera"][1])>.05,"orbit",deadline)
    finally:
        trace = adb("logcat","-d","--pid="+pid,"-v","raw").decode()
        print("Orbit input", [line for line in trace.splitlines() if line.startswith(
            ("IslandLife touch","IslandLife clear","IslandLife drag","IslandLife reset"))][-20:],flush=True)


def walk_turn(s,target):
    shell("input","motionevent","DOWN",*s["walk"])
    moving = frame(s["size"],lambda v:v["moving"] and v["stick"]>=0 and v["pose"]=="Walk","moving during rotation")
    # Android defers sensor proposals while a finger is down. Force a real
    # display change here, then restore the sensor for the notices test.
    shell("wm","fixed-to-user-rotation","enabled")
    shell("wm","user-rotation","lock",1 if target==landscape else 0)
    try:
        stopped = frame(target,idle,"rotated")
    except RuntimeError:
        trace = adb("logcat","-d","--pid="+pid,"-v","raw","-s","godot:I").decode()
        changes = ("IslandLife touch","IslandLife clear","IslandLife reset","IslandLife paused","IslandLife resumed")
        print("Rotation input trace", target, [line for line in trace.splitlines()
              if line.startswith(changes)][-40:], flush=True)
        raise
    shell("input","motionevent","UP",*stopped["walk"])
    check(moving["world"]==stopped["world"] and moving["camera"]==stopped["camera"] and
          moving["hero"]==stopped["hero"] and math.dist(stopped["pos"],[0,0,0])>.15,
          "same scene, view and hero after movement")
    next_frame = frame(target,idle,"release")
    same(stopped,next_frame)
    return next_frame


def surface_trace(log, label):
    # An in-flight swap can fail on the *old* surface after pause. Report
    # every occurrence, but test liveness on the new surface separately.
    issue = "eglSwapBuffers failed: EGL_BAD_SURFACE"
    trace = [r for r in log.splitlines() if any(t in r for t in (
        "OnStop:", "OnStart:", "OnResume:", "IslandLife paused",
        "IslandLife resumed", issue, "BufferQueue has been abandoned"))]
    print("SURFACE",label,trace,flush=True)
    paused = log.rfind("IslandLife paused")
    resumed = log.rfind("IslandLife resumed")
    if label=="after HOME" and paused >= 0 and resumed > paused:
        print("SURFACE teardown bad swaps",log[paused:resumed].count(issue),flush=True)
    if "ERROR:" in log or "EGL_BAD_SURFACE" in log[max(0,resumed):]:
        raise RuntimeError("render error in foreground")


def pause_turn(s,target,rapid=False):
    # Delimit this lifecycle without dropping earlier faults or reusing
    # a previous OnStop or a queued landscape frame as a resume.
    previous = adb("logcat","-d","--pid="+pid,"-v","raw").decode()
    surface_trace(previous,"pre-HOME")
    for line in previous.splitlines():
        if "IslandLife profile" in line:
            print(line)
    adb("logcat","-c")
    started = time.monotonic()
    print("BEGIN HOME",pid,target,"rapid" if rapid else "rotate",flush=True)
    shell("input","keyevent","HOME")
    deadline = time.monotonic()+25
    while "IslandLife paused" not in adb("logcat","-d","--pid="+pid,"-v","raw").decode():
        if time.monotonic()>deadline:
            raise RuntimeError("No app pause")
        time.sleep(.3)
    if not rapid:
        rotate_launcher(target,deadline)
    hidden = time.monotonic()
    launch()
    # Rapid HOME returns to the same dimensions. A last frame queued
    # before pause is insufficient evidence, even when the PID matches.
    while True:
        log = adb("logcat","-d","--pid="+pid,"-v","raw").decode()
        if "ERROR:" in log:
            raise RuntimeError("render error across HOME")
        if "IslandLife resumed" in log:
            break
        if time.monotonic()-hidden>45:
            # GodotRenderer delivers its engine resume on the next draw.
            # Distinguish a stopped Activity, lost SurfaceView and a live
            # Android window whose GL thread cannot reach onDrawFrame.
            trace = adb("logcat","-d","--pid="+pid,"-v","threadtime").decode(errors="replace")
            events = ("OnPause:", "OnResume:", "OnStop:", "OnStart:", "IslandLife paused",
                      "IslandLife resumed", "visibilityChanged", "BufferQueue", "EGL_BAD_SURFACE",
                      "!readyToDraw()", "surfaceCreated", "surfaceDestroyed")
            print("Resume timeline", [r[:350] for r in trace.splitlines()
                                      if any(k in r for k in events)][-32:],flush=True)
            print("PID after timeout",shell("pidof",pkg),flush=True)
            print("Remaining layers", [r[:220] for r in shell("dumpsys","SurfaceFlinger","--list").splitlines()
                                        if pkg in r],flush=True)
            raise RuntimeError("renderer never resumed")
        time.sleep(.2)
    returned = frame(target,idle,"resumed frame",deadline=hidden+45)
    returned = frame(target,idle,"next live frame",deadline=hidden+45)
    same(s,returned)
    log = adb("logcat","-d","--pid="+pid,"-v","raw").decode()
    surface_trace(log,"after HOME")
    check(log.rfind("IslandLife resumed")>log.rfind("IslandLife paused")>=0,
          "same PID and resume after HOME")
    capture("return-"+str(last),target)
    print("PASS HOME cycle",pid,target,"rapid" if rapid else "rotate",
          "home_to_launch_ms",round(1000*(hidden-started)),
          "launch_to_live_ms",round(1000*(time.monotonic()-hidden)),flush=True)
    return returned


def rotate_launcher(target,deadline):
    # onPause precedes SurfaceView teardown. A null focus during the HOME
    # transition is not proof that the launcher is ready to rotate.
    while True:
        win = shell("dumpsys","window","displays")
        log = adb("logcat","-d","--pid="+pid,"-v","raw").decode()
        if re.search(r"mCurrentFocus=.*com\.android\.launcher3",win,re.I) and "OnStop:" in log:
            break
        if time.monotonic()>deadline:
            raise RuntimeError("Godot did not stop behind the launcher")
        time.sleep(.25)
    print("PASS HOME focused and activity stopped")
    turn(target)
    shell("wm","fixed-to-user-rotation","enabled")
    shell("wm","user-rotation","lock",0)
    deadline = time.monotonic()+20
    while True:
        win = shell("dumpsys","window","displays")
        if ("mRotation=0 mDeferredRotationPauseCount=0" in win
                and re.search(r"mCurrentFocus=.*com\.android\.launcher3",win,re.I)
                and "no ScreenRotationAnimation" in win):
            break
        if time.monotonic()>deadline:
            raise RuntimeError("HOME did not rotate")
        time.sleep(.25)


def lab_frame(size, after=0, test=lambda s: True):
    deadline = time.monotonic()+45
    state = None
    while time.monotonic()<deadline:
        log = adb("logcat","-d","--pid="+pid,"-v","raw","-s","godot:I").decode()
        if "ERROR:" in log or "SCRIPT ERROR" in log:
            raise RuntimeError(log[-3000:])
        rows = [line.removeprefix("Motion Lab frame ") for line in log.splitlines()
                if line.startswith("Motion Lab frame ")]
        if rows:
            state = json.loads(rows[-1])
            if state["frame"]>after and state["size"]==size and test(state):
                check(state["bones"]==91,"Motion Lab hero "+state["clip"])
                return state
        time.sleep(.25)
    raise RuntimeError(f"No matching Motion Lab frame for {size}: {state}")


def exercise_lab(s,size):
    check(s["model"]=="traveler-woven-sleeve" and s["profile"]=="traveler-woven-sleeve"
          and s["free_sleeve"],"default woven Free sleeve on launch")
    tap(s,"model_button")
    s = lab_frame(size,s["frame"],lambda v:v["model"]=="traveler-woven-shaped"
                  and v["profile"]=="traveler-woven-shaped" and v["clip"]=="Female1Walk" and v["free_sleeve"])
    check(s["near"],"rounded hem retains the clip and near LOD")
    tap(s,"model_button")
    s = lab_frame(size,s["frame"],lambda v:v["model"]=="traveler" and v["profile"]=="traveler-default")
    tap(s,"model_button")
    s = lab_frame(size,s["frame"],lambda v:v["model"]=="traveler-cloth-study"
                  and v["profile"]=="traveler-soft-study" and v["clip"]=="Female1Walk")
    check(s["near"],"registered study retains the near LOD")
    tap(s,"model_button")
    s = lab_frame(size,s["frame"],lambda v:v["model"]=="traveler-sleeve-study"
                  and v["profile"]=="traveler-sleeve-study" and v["clip"]=="Female1Walk")
    tap(s,"model_button")
    s = lab_frame(size,s["frame"],lambda v:v["model"]=="traveler-inertial-study"
                  and v["profile"]=="traveler-inertial-study" and v["clip"]=="Female1Walk")
    check(s["near"],"inertial sleeve retains the near LOD")
    tap(s,"model_button")
    s = lab_frame(size,s["frame"],lambda v:v["model"]=="traveler-drape-study"
                  and v["profile"]=="traveler-inertial-study" and v["clip"]=="Female1Walk")
    check(s["near"] and s["underarm_drape"],"drape sleeve retains the clip and near LOD")
    tap(s,"model_button")
    s = lab_frame(size,s["frame"],lambda v:v["model"]=="traveler-hanging-study"
                  and v["profile"]=="traveler-inertial-study" and v["clip"]=="Female1Walk")
    check(s["near"] and s["hanging_sleeve"],"hanging sleeve retains the clip and near LOD")
    tap(s,"model_button")
    s = lab_frame(size,s["frame"],lambda v:v["model"]=="traveler-free-sleeve-study"
                  and v["profile"]=="traveler-inertial-study" and v["clip"]=="Female1Walk")
    check(s["near"] and s["free_sleeve"],"free sleeve retains the clip and near LOD")
    tap(s,"model_button")
    s = lab_frame(size,s["frame"],lambda v:v["model"]=="traveler-woven-sleeve" and v["free_sleeve"])
    tap(s,"browse")
    s = lab_frame(size,s["frame"],lambda v:v["browser_open"] and v["browse_count"]>=54)
    check(s["browser_open"],"expanded Motion Lab catalog opened by touch")
    tap(s,"browse_play")
    s = lab_frame(size,s["frame"],lambda v:not v["browser_open"] and v["clip"]=="Female1Walk")
    tap(s,"next")
    s = lab_frame(size,s["frame"],lambda v:v["clip"]=="KayJump" and v["time"]>.05)
    tap(s,"next")
    s = lab_frame(size,s["frame"],lambda v:v["clip"]=="UALWalk" and v["time"]>.05)
    tap(s,"play")
    s = lab_frame(size,s["frame"],lambda v:not v["playing"])
    paused = lab_frame(size,s["frame"])
    check(abs(paused["time"]-s["time"])<.00001,"Motion Lab pauses actual animation")
    tap(paused,"compare")
    s = lab_frame(size,paused["frame"],lambda v:v["clip"]=="Walk")
    tap(s,"compare")
    s = lab_frame(size,s["frame"],lambda v:v["clip"]=="UALWalk")
    tap(s,"loop_button")
    s = lab_frame(size,s["frame"],lambda v:not v["loop"])
    tap(s,"camera")
    s = lab_frame(size,s["frame"],lambda v:v["angle"]==1)
    tap(s,"lod")
    s = lab_frame(size,s["frame"],lambda v:not v["near"])
    capture("motion-lab-portrait",size)
    turn(landscape)
    s = settled_lab_rotation(landscape,s["frame"],
                             lambda v:v["clip"]=="UALWalk" and v["angle"]==1 and not v["near"])
    capture("motion-lab-landscape",landscape)
    turn(size)
    s = settled_lab_rotation(size,s["frame"],lambda v:v["clip"]=="UALWalk")
    capture("motion-lab-return-portrait",size)
    return s


def settled_lab_rotation(size, previous_frame, test):
    wait_display_input(size)
    return lab_frame(size,previous_frame,test)


def wait_display_input(size):
    # Godot can report the new viewport before Android presents it.
    # One focus sample can arrive before Android applies the new input bounds.
    # Require stable rotation and focus, then use a fresh frame for the tap.
    rotation = 0 if size == portrait else 1
    deadline = time.monotonic()+20
    settled_since = None
    while time.monotonic()<deadline:
        win = shell("dumpsys","window","displays")
        if (re.search(r"mCurrentFocus=.*"+re.escape(pkg)+"/",win)
                and f"mRotation={rotation} mDeferredRotationPauseCount=0" in win
                and "no ScreenRotationAnimation" in win):
            if settled_since is None:
                settled_since = time.monotonic()
            elif time.monotonic()-settled_since>=.5:
                return
        else:
            settled_since = None
        time.sleep(.25)
    raise RuntimeError(f"Android display and input did not settle at {size}")


def cold(size,check_lab=False):
    global pid,last
    turn(size)
    launch()
    pid = shell("pidof",pkg)
    last = 0
    check(pid.isdigit(),"cold PID "+pid)
    if not preview_revision:
        lab = lab_frame(size,test=lambda v:v["clip"]=="Female1Walk" and v["time"]>.03)
        if check_lab:
            lab = exercise_lab(lab,size)
        tap(lab,"game")
    s = frame(size,lambda v:idle(v) and v["frame"]>=5,"cold start through Game test")
    if not preview_revision:
        check(s["cloth_profile"]=="traveler-woven-sleeve","default island uses woven Free sleeve")
    if preview_revision:
        log = adb("logcat","-d","--pid="+pid,"-v","raw","-s","godot:I").decode()
        check(f"IslandLife preview {preview_revision} bones=91 human_skeletons=1" in log,
              "cold start exact preview and one human skeleton")
        interactive = re.search(r"IslandLife preview interactive_ms=(\d+) frame=(\d+)",log)
        check(interactive is not None,"first rendered frame after physics")
        print("PREVIEW first frame",interactive.groups(),flush=True)
    print([line for line in shell("dumpsys","meminfo",pkg).splitlines() if "TOTAL PSS" in line])
    return s


def preview_lod(s):
    # A real pinch through the public touch path. The test build holds a
    # gentle Jaw pose so both skinned meshes are tested away from bind pose.
    x,y,w,h = s["safe"]
    left = [int(x+w*.56),int(y+h*.43)]
    short = [left[0]+65,left[1]]
    long = [short[0]+184,left[1]]
    for near,second,step in [(True,short,23),(False,long,-23)]:
        result = shell("am","instrument","-w",
                       "-e","x0",left[0],"-e","y0",left[1],
                       "-e","x1",second[0],"-e","y1",second[1],
                       "-e","step",step,"org.islandlife.touchtest/.TwoFingers")
        check("INSTRUMENTATION_CODE: -1" in result,"Rig Preview camera pinch")
        s = frame(landscape,lambda v:v["near"]==near and v["pins"]==0
                  and ((2.99<=v["jaw"]<=7.01) if preview_revision else v["jaw_neutral"]),f"Rig Preview LOD near={near}")
        capture("rig-preview-"+("near" if near else "far"),landscape)
    if preview_revision:
        check(s["lod_crossings"]>=2,"both Rig Preview LOD crossings")
    return s


def rapid_returns(s):
    # Exercise consecutive short transitions as well as full stops.
    # Both must resume from a fresh pause. A failure aborts immediately.
    for cycle in range(2):
        s = pause_turn(s,landscape,rapid=True)
        check(shell("pidof",pkg)==pid, "rapid same process "+str(cycle+1))
        # A resized Godot surface can precede the Android input window. Require
        # settled display and focus before one jump tap per return.
        deadline = time.monotonic()+20
        while time.monotonic()<deadline:
            win = shell("dumpsys","window","displays")
            if ("mRotation=1 mDeferredRotationPauseCount=0" in win
                    and re.search(r"mCurrentFocus=.*"+re.escape(pkg)+"/",win)
                    and "no ScreenRotationAnimation" in win):
                break
            time.sleep(.25)
        else:
            raise RuntimeError("Landscape input window did not settle")
        ready = frame(landscape,idle,"focused after HOME")
        same(s,ready)
        tap(ready,"jump")
        frame(landscape,lambda v:v["pos"][1]>s["pos"][1]+.1 and v["pose"]=="Jump","jump after HOME")
        print("Verified post-HOME jump",cycle+1,flush=True)
        landed = frame(landscape,lambda v:idle(v) and v["pose"]=="Idle"
                           and math.dist(v["pos"],s["pos"])<.05,"land before second HOME")
        same(s,landed)
        s = landed
    return s


def run():
    # sys.boot_completed can precede SIM provisioning and display overrides.
    # Godot handles rotation but its activity does not handle MCC/MNC changes.
    # Wait for the API 35 AVD config before the single cold launch.
    # API 35 also installs resource overlays *after* the display is ready.
    # An assetsSeq transition (observed as.2 -> as.4) forces an activity
    # relaunch even with configChanges=orientation. Require a quiet window
    # on the launcher before starting Godot, never retry a crashed app.
    deadline = time.monotonic()+90
    stable_since = None
    previous = None
    while True:
        display = shell("dumpsys","window","displays")
        config = next((r for r in display.splitlines() if "overrideConfig=" in r), "")
        focus = next((r for r in display.splitlines() if "mCurrentFocus=" in r), "")
        if "Application Not Responding" in focus:
            raise RuntimeError("AVD boot blocked by "+focus)
        if previous != config:
            print("AVD config",config,flush=True)
            previous = config
            stable_since = None
        if (re.search(r"[1-9]\d*mcc[1-9]\d*mnc",config) and "180dpi" in config
                and "540, 960" in config and re.search(r"\bu0 com\.android\.launcher3/",focus)):
            if stable_since is None:
                stable_since = time.monotonic()
            if time.monotonic()-stable_since>=12:
                print("AVD ready",config,focus,flush=True)
                break
        else:
            stable_since = None
        if time.monotonic()>deadline:
            raise RuntimeError("Missing AVD boot configuration: "+config)
        time.sleep(.5)
    adb("logcat","-c")
    shell("settings","put","system","accelerometer_rotation",1)
    # An existing preference must remain untouched and must not override the hero.
    shell("run-as",pkg,"mkdir","-p","files")
    shell("run-as",pkg,"sh","-c", """'echo "{\\"version\\":1,\\"parts\\":{\\"Hair\\":\\"Bob\\"}}" > files/wardrobe.json'""")
    old = shell("run-as",pkg,"cat","files/wardrobe.json")
    check(json.loads(old)["parts"]["Hair"]=="Bob","saved preference fixture")
    s = cold(portrait,check_lab=True)
    log = adb("logcat","-d","--pid="+pid,"-v","raw","-s","godot:I").decode()
    check(("TUBE 1007 2014" in log and "TUBE 7199 14398" in log), "independent garment both LODs")
    check("WAFUKU 6132 11057" in log and "WAFUKU 44793 85773" in log, "wrap, pockets and ties both LODs")
    capture("portrait",portrait)
    s = orbit(s)
    s = walk_turn(s,landscape)
    capture("landscape",landscape)
    s = preview_lod(s)
    s = walk_turn(s,portrait)
    turn(portrait)
    shell("wm","fixed-to-user-rotation","default")
    shell("wm","user-rotation","free")
    tap(s,"license")
    s = frame(portrait,lambda v:v["licenses"],"open licenses")
    turn(landscape)
    wait_display_input(landscape)
    rotated = frame(landscape,lambda v:v["licenses"],"landscape licenses")
    same(s,rotated)
    capture("notices",landscape)
    tap(rotated,"license")
    s = frame(landscape,lambda v:not v["licenses"],"close licenses")
    for cycle in range(3):
        s = pause_turn(s,portrait)
        s = walk_turn(s,landscape)
        check(shell("pidof",pkg)==pid, "touch and rotation after HOME "+str(cycle+1))
    print([r for r in adb("logcat","-d","--pid="+pid,"-v","raw").decode().splitlines()
           if "IslandLife profile" in r])
    shell("am","force-stop",pkg)
    s = cold(landscape)
    shell("input","motionevent","DOWN",*s["tree"])
    def blocked(v):
        x,_,z = v["pos"]
        return v["stick"]>=0 and 3<x<3.55 and -3.55<z<-3 and v["wall"]
    s = frame(landscape,blocked,"stick held against plaza tree")
    shell("input","motionevent","UP",*s["tree"])
    frame(landscape,idle,"released at tree")
    tap(s,"plaza")
    s = frame(landscape,lambda v: idle(v) and math.dist(v["pos"],[0,0,0])<.04,"return to plaza")
    tap(s,"meter")
    s = frame(landscape,lambda v: v["eco"] and v["stats"] and v["ms"]>0,"Low frame time")
    tap(s,"detail")
    s = frame(landscape,lambda v: not v["eco"] and v["ms"]>0,"High frame time")
    tap(s,"meter")
    frame(landscape,lambda v: not v["stats"],"meter hidden")
    check(shell("run-as",pkg,"cat","files/wardrobe.json")==old,"saved preference untouched")
    # System MotionEvents, separate instrumentation process, no app hooks.
    params = []
    for i,point in enumerate((s["walk"],s["view"])):
        params.extend(["-e","x"+str(i),point[0],"-e","y"+str(i),point[1]])
    result = shell("am","instrument","-w",*params,"org.islandlife.touchtest/.TwoFingers")
    check("INSTRUMENTATION_CODE: -1" in result,"Android two-pointer gesture dispatched")
    log = adb("logcat","-d","--pid="+pid,"-v","raw").decode()
    active = [json.loads(r[17:]) for r in log.splitlines() if r.startswith("IslandLife frame ")]
    check(any(v["frame"]>last and v["stick"]>=0 and v["pins"]==1 and v["moving"]
              and abs(v["camera"][1]-s["camera"][1])>.05 for v in active),
          "simultaneous stick and orbit")
    frame(landscape,lambda v:idle(v) and math.dist(v["pos"],s["pos"])>.2,"both fingers released")

    s = frame(landscape,idle,"default Auto run off")
    check(not s["automatic"],"legacy by default")
    tap(s,"mode")
    s = frame(landscape,lambda v:v["automatic"],"enable for lifecycle checks")
    tap(s,"meter")
    s = frame(landscape,lambda v:v["stats"] and v["ms"]>0,"Auto run Stats landscape")
    s = pause_turn(s,portrait)
    check(s["automatic"] and s["stats"],"Auto run and Stats retained in portrait")
    capture("auto-portrait-stats",portrait)
    s = walk_turn(s,landscape)
    check(s["automatic"] and s["stats"],"Auto run and Stats retained in landscape")
    tap(s,"meter")
    s = frame(landscape,lambda v:not v["stats"],"Auto run Stats off")
    tap(s,"mode")
    frame(landscape,lambda v:not v["automatic"],"restore default before locomotion checks")
    subprocess.run([sys.executable,"scripts/stride_avd.py",pkg],check=True)
    s = frame(landscape,idle,"before rapid HOME trials")
    if not preview_revision:
        tap(s,"lab")
        lab = lab_frame(landscape,s["frame"],lambda v:v["clip"]=="Female1Walk")
        tap(lab,"game")
        resumed = frame(landscape,idle,"returned from Motion Lab")
        same(s,resumed)
        s = resumed

    # Preserve rapid failures and test the other mode in an independent app
    # session if the engine cannot resume. Never relaunch within a trial.
    failures = []
    for automatic in (False, True):
        if s is None:
            shell("am","force-stop",pkg)
            s = cold(landscape)
        if s["automatic"] != automatic:
            tap(s,"mode")
            s = frame(landscape,lambda v:v["automatic"]==automatic,"select mode for rapid HOME")
        try:
            s = rapid_returns(s)
        except RuntimeError as exc:
            print("FAIL rapid HOME Auto run",automatic,str(exc),flush=True)
            failures.append(f"Auto run {automatic}: {exc}")
            s = None
    if failures:
        raise RuntimeError(", ".join(failures))


if __name__ == "__main__":
    try:
        run()
    except Exception:
        print([line for line in shell("dumpsys","window","displays").splitlines()
               if any(k in line for k in ("Rotation","Orientation","Sensor","mCurrentFocus"))][-45:])
        if pid:
            process_log = adb("logcat","-d","--pid="+pid,"-v","brief").decode(errors="replace")
            print("\n".join(line[:350] for line in process_log.splitlines()
                            if "IslandLife frame" not in line)[-3500:])
        lines = adb("logcat","-d","-v","brief").decode(errors="replace").splitlines()
        print("\n".join(r[:700] for r in lines if any(key in r.lower() for key in ("godot","androidruntime","configuration","relaunch")))[-5000:])
        raise
