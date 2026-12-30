from pathlib import Path
s=Path("GLSurfaceView.java").read_text()
block=s[s.index("switch (swapError)"):s.index("// -- GODOT end --",s.index("switch (swapError)"))].strip()
assert block.endswith('}')
block=block[:-1]
Path("SwapCases.java").write_text("""public class SwapCases{
 static final class EGL10{static final int EGL_SUCCESS=12288,EGL_BAD_SURFACE=12301;}
 static final class EGL11{static final int EGL_CONTEXT_LOST=12302;}
 static final boolean LOG_SURFACE=false;
 static class Log{static void i(String tag,String line){}}
 static class EglHelper{static void logEglErrorAsWarning(String a,String b,int e){}}
 final Object sGLThreadManager=new Object();
 boolean mHasSurface,mHaveEglSurface,mSurfaceIsBad,mRequestRender,lostEglContext;
 int boundSequence,surfaceSequence,closed;
 long getId(){return 1;}
 void stopEglSurfaceLocked(){
  if(!Thread.holdsLock(sGLThreadManager)||!mHaveEglSurface)throw new AssertionError();
  closed++;mHaveEglSurface=false;
 }
 void swap(int swapError){"""+block+"""
 }
 static void run(String caseName,int result,int bound,int holder,boolean live,boolean boundLive,String expected){
  SwapCases g=new SwapCases();g.boundSequence=bound;g.surfaceSequence=holder;g.mHasSurface=live;g.mHaveEglSurface=boundLive;g.swap(result);
  String state=g.lostEglContext?"context":g.mSurfaceIsBad?"bad":g.closed==1?"rebind":"ok";
  if(!state.equals(expected)||g.mRequestRender!=expected.equals("rebind")||g.closed!=(expected.equals("rebind")?1:0)||g.lostEglContext!=expected.equals("context")||g.mSurfaceIsBad!=expected.equals("bad"))throw new AssertionError(caseName);
  System.out.println("PASS "+caseName+" -> "+state);
 }
 public static void main(String[] args){
 run("stale",12301,1,2,true,true,"rebind");
 run("double-rotation",12301,7,9,true,true,"rebind");
 run("same",12301,2,2,true,true,"bad");
 run("unknown",12301,-1,2,true,true,"bad");
 run("no-holder",12301,1,2,false,true,"bad");
 run("no-egl",12301,1,2,true,false,"bad");
 run("wrong-error",12299,1,2,true,true,"bad");
 run("lost-current",12302,2,2,true,true,"context");
 run("lost-stale",12302,1,2,true,true,"context");
 run("successful",12288,1,2,true,true,"ok");
 }
}""")
