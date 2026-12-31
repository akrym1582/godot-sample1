# Experimental Android swap recovery (review only)

This directory is excluded from Android exports. No app, CI or template script applies this patch.
The diff targets the [4.8-stable GLSurfaceView](https://github.com/godotengine/godot/blob/4.8-stable/platform/android/java/lib/src/main/java/org/godotengine/godot/gl/GLSurfaceView.java).
Keep the original Godot and Android license headers on the source.

## Reproduce the decision

Use JDK 17, Python 3, GNU patch and sha256sum. From the project root run

```bash
bash scripts/egl-study/check.sh "$GODOT_SRC/platform/android/java/lib/src/main/java/org/godotengine/godot/gl/GLSurfaceView.java"
```

The check pins the upstream file digest, applies the patch to a temporary copy and runs
the actual patched swap switch with Java stubs. Ten cases assert the surface disposal count,
monitor ownership, render request, context loss and bad-surface flag. This does not exercise a driver.

## Why a generation check

An old eglSwapBuffers can return EGL_BAD_SURFACE after a new surfaceCreated.
Marking the new holder bad can then leave readyToDraw false until another lifecycle event.
Record the holder counter before creating the EGL surface. On a failed swap, under the existing
GL thread monitor, retire only a known old EGL surface when a newer holder exists.
The normal render loop owns recreation. Same-generation errors and context loss retain their paths.

[Instrumented test](https://github.com/akrym1582/godot-sample1/actions/runs/52765074946)
used a debug-only 4.8 template with logging and this guard on API 35 x86_64.
Two independent starts per configuration, each with three background rotations and two quick returns,
passed 20/20 HOME cycles. Of 14 logged bad-surface swaps, three stale ones took the guard and
rebound on the same PID. Eleven same-generation errors did not take it. The standard PR workflow
still exercises the official engine, so its result is separate from this experiment.

## Open issues before adoption

A callback can race the createSurface call itself. A sequence read just before creation
can label a new native window with an old generation. Also the failed creation path
and holder replacement after the bad flag is set need separate tests. Verify these cases
with controlled GL-thread barriers and actual ARM64 drivers before considering a template change.
No timeout, resume retry or forced application restart is introduced.
