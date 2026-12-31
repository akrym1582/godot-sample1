"""Continue from rotate.py's landscape session using Android system input."""
import json
import os
import subprocess
import sys
import time


def adb(*args):
    return subprocess.check_output(["adb", *map(str, args)], timeout=30, text=True).strip()


pid = adb("shell", "pidof", sys.argv[1])
if not pid.isdigit():
    raise RuntimeError("IslandLife is not running")


def frames():
    log = adb("logcat", "-d", "--pid="+pid, "-v", "raw", "-s", "godot:I")
    if "ERROR:" in log:
        raise RuntimeError(log[-3000:])
    return [json.loads(line[17:]) for line in log.splitlines() if line.startswith("IslandLife frame ")]


def wait(after, predicate, label):
    deadline = time.monotonic() + 20
    while time.monotonic() < deadline:
        for state in frames():
            if state["frame"] > after and predicate(state):
                print("PASS", label, state, flush=True)
                return state
        time.sleep(.15)
    raise RuntimeError(label + " missing " + str(frames()[-1:]))


preview = bool(os.environ.get("RIG_PREVIEW_REVISION"))
last = frames()[-1]
if last["automatic"]:
    raise RuntimeError("expected legacy controls at startup")
adb("shell", "input", "tap", *last["mode"])
enabled = wait(last["frame"], lambda s: s["automatic"], "Auto run on")
adb("shell", "input", "tap", *enabled["plaza"])
home = wait(enabled["frame"], lambda s: s["automatic"] and abs(s["pos"][2]) < .03 and not s["moving"], "plaza")
x, y = home["jump"]
# SwiftShader can present fewer than two frames per second. A wall-clock
# delay may deliver both taps in one input batch before a physics step.
adb("shell", "input", "tap", x, y)
first = wait(home["frame"], lambda s: not s["air_used"] and s["pos"][1] > .65, "first impulse")
adb("shell", "input", "tap", x, y)
air = wait(first["frame"], lambda s: s["air_used"] and s["pos"][1] > 1.45, "second impulse")
# Send a third press while the second launch is still airborne.
adb("shell", "input", "tap", x, y)
landed = wait(air["frame"], lambda s: not s["air_used"] and s["pos"][1] < .04, "landed after third tap")
observed = [s for s in frames() if air["frame"] < s["frame"] <= landed["frame"]]
log = adb("logcat", "-d", "--pid="+pid, "-v", "raw", "-s", "godot:I")
# Use the frame number to delimit the actual formatted Godot payload.
rows = log.splitlines()
start = next(i for i,row in enumerate(rows)
             if row.startswith("IslandLife frame ") and json.loads(row[17:])["frame"] == home["frame"])
if rows[start:].count("IslandLife jump") != 2 or not observed:
    raise RuntimeError("expected exactly two jump impulses before landing")
print("PASS third tap produced no impulse", flush=True)
if not preview:
    flight_frames = [s for s in frames() if home["frame"] < s["frame"] <= landed["frame"]
                     and s["action"] == "Female1Flight"]
    if {s["air_used"] for s in flight_frames} != {False, True}:
        raise RuntimeError("expected ACCAD flight on both impulses")
    print("PASS ACCAD flight on both impulses", len(flight_frames), flush=True)
x, y = home["walk"]
adb("shell", "input", "motionevent", "DOWN", x, y-16)
try:
    run = wait(air["frame"], lambda s: s["sprint"] and s["speed"] > 10, "automatic sprint")
finally:
    adb("shell", "input", "motionevent", "UP", x, y-16)
stopped = wait(run["frame"], lambda s: not s["moving"] and s["stick"] == -1, "braked")
adb("shell", "input", "tap", *stopped["mode"])
legacy = wait(stopped["frame"], lambda s: not s["automatic"] and not s["sprint"], "Auto run off")
adb("shell", "input", "motionevent", "DOWN", x, y-16)
try:
    if preview:
        walk = wait(legacy["frame"]+6, lambda s: s["stick"]>=0 and 2<s["speed"]<2.2
                    and not s["sprint"], "sustained preview walk")
    else:
        walk = wait(legacy["frame"]+6, lambda s: s["stick"]>=0 and 1.30<s["speed"]<1.40
                    and s["action"]=="Female1Walk" and s["external"]>.8
                    and not s["sprint"], "sustained default Female1Walk")
finally:
    adb("shell", "input", "motionevent", "UP", x, y-16)
wait(walk["frame"], lambda s: not s["moving"] and s["stick"] == -1, "legacy stopped")
