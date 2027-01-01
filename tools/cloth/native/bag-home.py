"""Paired diagnostic on the isolated API 35 device, from the actual launcher."""
import os
import time
import traceback

import rotate as r


def verify(state, bag):
    p = state["panel"]
    if bag:
        r.check(p and p[0] == p[2] == "panel-sweep-v1" and min(p[1], p[3]) > 0
                and p[4] == 60, "D executed on both sides at 60 Hz " + str(p))
    else:
        r.check(not p and state.get("profile", state.get("cloth_profile")) == "traveler-woven-sleeve",
                "Woven without native steps")


def exercise(bag, rapid):
    print("START paired HOME D", bag, "rapid", rapid)
    r.shell("am", "force-stop", r.pkg)
    r.shell("wm", "fixed-to-user-rotation", "enabled")
    r.shell("wm", "user-rotation", "lock", 0)
    r.adb("logcat", "-c")
    r.last = 0
    r.launch()
    r.pid = r.shell("pidof", r.pkg)
    r.check(r.pid.isdigit(), "startup " + r.pid)
    s = r.lab_frame(r.portrait, test=lambda v: v["time"] > .03)
    r.check(s["model"] == "traveler-pocket-d", "D default in staged UI")
    verify(s, True)
    variant = os.environ.get("EXPECT_ATTACHED")
    if variant is not None:
        startup = r.adb("logcat", "-d", "--pid=" + r.pid, "-v", "raw").decode()
        r.check(("HOME_SURFACE_STUDY follows attachment" in startup) == (variant == "attached"),
                "surface variant " + variant)
    r.capture("lab-d", r.portrait)
    for near in (False, True):
        r.tap(s, "lod")
        s = r.lab_frame(r.portrait, s["frame"], lambda v: v["near"] == near)
        verify(s, True)
    if not bag:
        for _ in range(9):
            old = s["model"]
            r.tap(s, "model_button")
            s = r.lab_frame(r.portrait, s["frame"], lambda v: v["model"] != old)
            if s["model"] == "traveler-woven-sleeve":
                break
        verify(s, False)
    r.tap(s, "game")
    # The Lab transition can render the island before its first physics tick.
    # Gate on the island's own tick, never on whether a native panel was found.
    s = r.frame(r.portrait, lambda v: v["physics_started"] and r.idle(v),
                "game boot after physics")
    verify(s, bag)
    start = time.monotonic()
    before = s
    time.sleep(3)
    s = r.frame(r.portrait, r.idle, "new game draw")
    print("DRAW sample", s["frame"]-before["frame"], "interval", time.monotonic()-start)
    dt = (s["wall_ms"] - before["wall_ms"]) / 1000
    r.check(dt > 0 and s["physics_frame"] > before["physics_frame"], "live physics")
    print("BAG_CLOCK D", bag, "draws/s", (s["frame"]-before["frame"])/dt,
          "ticks/s", (s["physics_frame"]-before["physics_frame"])/dt, "seconds", dt)
    if bag:
        r.check(s["panel"][1] > before["panel"][1] and s["panel"][3] > before["panel"][3],
                "live native progression")
    s = r.walk_turn(s, r.landscape)
    if rapid:
        s = r.rapid_returns(s)
    else:
        for _ in range(3):
            s = r.pause_turn(s, r.portrait)
            s = r.walk_turn(s, r.landscape)
    verify(s, bag)


failures = []
for short in (False, True):
    for enabled in ((True,) if r.pkg == "org.islandlife.motiontrial.ci" else (True, False)):
        try:
            exercise(enabled, short)
        except Exception as error:
            failures.append((enabled, short, str(error)))
            traceback.print_exc()
        finally:
            r.shell("am", "force-stop", r.pkg)
if failures:
    raise RuntimeError(str(failures))
