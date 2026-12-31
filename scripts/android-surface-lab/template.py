"""Instrument official Godot GLSurfaceView, optionally handle a replaced holder."""
import argparse
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("source", type=Path)
parser.add_argument("mode", choices=("trace", "recover"))
args = parser.parse_args()
text = args.source.read_text()

def replace(old, new):
    global text
    assert text.count(old) == 1, old
    text = text.replace(old, new)

replace("private boolean mHasSurface;", """// Written and observed under sGLThreadManager.
        private long holderGeneration;
        private long observedGeneration;
        private boolean mHasSurface;""")
replace("mHasSurface = true;", """mHasSurface = true;
                ++holderGeneration;
                Log.i("IslandSurfaceLab", "surfaceCreated holder=" + holderGeneration + " bad=" + mSurfaceIsBad);""")
replace("mHasSurface = false;", """mHasSurface = false;
                Log.i("IslandSurfaceLab", "surfaceDestroyed holder=" + holderGeneration + " bad=" + mSurfaceIsBad);""")

rebind = ""
if args.mode == "recover":
    rebind = """
                                    // The destroy/create pair may finish before the GL thread
                                    // sees mHasSurface false. Retire the old EGL surface here.
                                    stopEglSurfaceLocked();
                                    mSurfaceIsBad = false;
                                    mRequestRender = true;
                                    Log.i("IslandSurfaceLab", "observed new holder=" + holderGeneration);
"""
replace("// Ready to draw?", """if (mHasSurface && observedGeneration != holderGeneration) {
                                    observedGeneration = holderGeneration;""" + rebind + """
                                }

                                // Ready to draw?""")

# Creation itself can overlap callbacks. Record both sides under the monitor.
# Do not hold the monitor across EGL or add waits to UI callbacks.
replace("if (mEglHelper.createSurface()) {", """long creationGeneration = observedGeneration;
                        boolean created = mEglHelper.createSurface();
                        synchronized (sGLThreadManager) {
                            Log.i("IslandSurfaceLab", "createEGL start=" + creationGeneration
                                    + " holder=" + holderGeneration + " present=" + mHasSurface
                                    + " ok=" + created);""" + ("""
                            if (!mHasSurface || holderGeneration != creationGeneration) {
                                // The actual native window returned by EGL is ambiguous.
                                // Discard this attempt without latching bad on a new holder.
                                stopEglSurfaceLocked();
                                mSizeChanged = true;
                                sGLThreadManager.notifyAll();
                                continue;
                            }
""" if args.mode == "recover" else "") + """
                        }
                        if (created) {""")

replace('EglHelper.logEglErrorAsWarning("GLThread", "eglSwapBuffers", swapError);',
        '''synchronized (sGLThreadManager) {
                                    Log.i("IslandSurfaceLab", "swap error=" + swapError
                                            + " observed=" + observedGeneration + " holder="
                                            + holderGeneration + " present=" + mHasSurface);
                                }
                                EglHelper.logEglErrorAsWarning("GLThread", "eglSwapBuffers", swapError);''')
args.source.write_text(text)
