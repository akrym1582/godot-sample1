package org.islandlife.touchtest;

import android.app.Activity;
import android.app.Instrumentation;
import android.os.Bundle;
import android.os.SystemClock;
import android.view.InputDevice;
import android.view.MotionEvent;

// Runs in a separate, activity-free test package on the disposable AVD.
public final class TwoFingers extends Instrumentation {
    private final MotionEvent.PointerProperties[] ids = new MotionEvent.PointerProperties[2];
    private final MotionEvent.PointerCoords[] points = new MotionEvent.PointerCoords[2];
    private long down;
    private int step;

    @Override public void onCreate(Bundle args) {
        super.onCreate(args);
        for (int i = 0; i < 2; i++) {
            ids[i] = new MotionEvent.PointerProperties();
            ids[i].id = i;
            ids[i].toolType = MotionEvent.TOOL_TYPE_FINGER;
            points[i] = new MotionEvent.PointerCoords();
            points[i].x = Integer.parseInt(args.getString("x" + i));
            points[i].y = Integer.parseInt(args.getString("y" + i));
            points[i].pressure = points[i].size = 1;
        }
        step = Integer.parseInt(args.getString("step", "8"));
        start();
    }

    private void send(int action, int count) {
        MotionEvent event = MotionEvent.obtain(down, SystemClock.uptimeMillis(), action,
                count, ids, points, 0, 0, 1, 1, 0, 0, InputDevice.SOURCE_TOUCHSCREEN, 0);
        try {
            if (!getUiAutomation().injectInputEvent(event, true))
                throw new AssertionError("Gesture rejected " + action);
        } finally {
            event.recycle();
        }
    }

    @Override public void onStart() {
        getUiAutomation();
        down = SystemClock.uptimeMillis();
        send(MotionEvent.ACTION_DOWN, 1);
        int second = 1 << MotionEvent.ACTION_POINTER_INDEX_SHIFT;
        send(MotionEvent.ACTION_POINTER_DOWN | second, 2);
        for (int i = 0; i < 8; i++) {
            SystemClock.sleep(45);
            points[1].x += step;
            send(MotionEvent.ACTION_MOVE, 2);
        }
        SystemClock.sleep(1600);
        send(MotionEvent.ACTION_POINTER_UP | second, 2);
        send(MotionEvent.ACTION_UP, 1);
        finish(Activity.RESULT_OK, new Bundle());
    }
}
