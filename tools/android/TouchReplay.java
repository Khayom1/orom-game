package com.orom.qa;

import android.os.SystemClock;
import android.view.InputDevice;
import android.view.InputEvent;
import android.view.MotionEvent;
import java.io.File;
import java.lang.reflect.Method;

/** Sends real Android MotionEvents as the adb shell user, without an app plugin. */
public final class TouchReplay {
    private final Object inputManager;
    private final Method inject;
    private final float scaleX;
    private final float scaleY;
    private long downTime;

    private TouchReplay(int width, int height) throws Exception {
        Class<?> managerClass;
        try {
            managerClass = Class.forName("android.hardware.input.InputManagerGlobal");
        } catch (ClassNotFoundException olderAndroid) {
            managerClass = Class.forName("android.hardware.input.InputManager");
        }
        inputManager = managerClass.getDeclaredMethod("getInstance").invoke(null);
        inject = managerClass.getMethod("injectInputEvent", InputEvent.class, int.class);
        scaleX = width / 1280.0f;
        scaleY = height / 720.0f;
    }

    private void event(int action, float[][] points) throws Exception {
        if (action == MotionEvent.ACTION_DOWN) {
            downTime = SystemClock.uptimeMillis();
        }
        MotionEvent.PointerProperties[] properties = new MotionEvent.PointerProperties[points.length];
        MotionEvent.PointerCoords[] coords = new MotionEvent.PointerCoords[points.length];
        for (int i = 0; i < points.length; i++) {
            properties[i] = new MotionEvent.PointerProperties();
            properties[i].id = i;
            properties[i].toolType = MotionEvent.TOOL_TYPE_FINGER;
            coords[i] = new MotionEvent.PointerCoords();
            coords[i].x = points[i][0] * scaleX;
            coords[i].y = points[i][1] * scaleY;
            coords[i].pressure = 1.0f;
            coords[i].size = 0.1f;
        }
        MotionEvent motion = MotionEvent.obtain(downTime, SystemClock.uptimeMillis(), action,
                points.length, properties, coords, 0, 0, 1.0f, 1.0f, 0, 0,
                InputDevice.SOURCE_TOUCHSCREEN, 0);
        try {
            // WAIT_FOR_FINISH preserves input ordering; false is a real failure.
            if (!Boolean.TRUE.equals(inject.invoke(inputManager, motion, 2))) {
                throw new IllegalStateException("Android rejected injected event " + action);
            }
        } finally {
            motion.recycle();
        }
    }

    private void moveAndLook() throws Exception {
        float[][] one = {{140.0f, 588.0f}};
        event(MotionEvent.ACTION_DOWN, one);
        SystemClock.sleep(100);
        // Walk inland at moderate speed so even the maximum observation wait
        // keeps the later jump on dry, walkable ground rather than in the lake.
        one[0][1] = 624.0f;
        event(MotionEvent.ACTION_MOVE, one);
        SystemClock.sleep(180);
        float[][] two = {{140.0f, 624.0f}, {800.0f, 300.0f}};
        event(MotionEvent.ACTION_POINTER_DOWN | (1 << MotionEvent.ACTION_POINTER_INDEX_SHIFT), two);
        for (int frame = 1; frame <= 36; frame++) {
            two[1][0] = 800.0f + frame * 4.5f;
            event(MotionEvent.ACTION_MOVE, two);
            SystemClock.sleep(35);
        }
        // Keep the real pointers down until the host has read both owners from
        // gameplay. Slow software rendering must not turn sampling into a race.
        File observed = new File("/data/local/tmp/orom-touch-observed");
        long deadline = SystemClock.uptimeMillis() + 18000;
        while (!observed.isFile() && SystemClock.uptimeMillis() < deadline) {
            SystemClock.sleep(100);
        }
        if (!observed.isFile()) {
            event(MotionEvent.ACTION_POINTER_UP | (1 << MotionEvent.ACTION_POINTER_INDEX_SHIFT), two);
            event(MotionEvent.ACTION_UP, one);
            throw new IllegalStateException("Host did not observe independent gameplay touch owners");
        }
        float[][] three = {two[0], two[1], {1182.0f, 620.0f}};
        event(MotionEvent.ACTION_POINTER_DOWN | (2 << MotionEvent.ACTION_POINTER_INDEX_SHIFT), three);
        SystemClock.sleep(120);
        event(MotionEvent.ACTION_POINTER_UP | (2 << MotionEvent.ACTION_POINTER_INDEX_SHIFT), three);
        SystemClock.sleep(450);
        event(MotionEvent.ACTION_POINTER_UP | (1 << MotionEvent.ACTION_POINTER_INDEX_SHIFT), two);
        // Releasing the camera must not cancel the still-held movement finger.
        SystemClock.sleep(600);
        event(MotionEvent.ACTION_UP, one);
        System.out.println("OROM_ANDROID_TOUCH_REPLAY_SENT: joystick + look + jump");
    }

    private void tap(float x, float y) throws Exception {
        if (!Float.isFinite(x) || !Float.isFinite(y) || x < 0 || y < 0 || x > 1280 || y > 720) {
            throw new IllegalArgumentException("Touch coordinate outside the observed landscape viewport");
        }
        float[][] point = {{x, y}};
        event(MotionEvent.ACTION_DOWN, point);
        SystemClock.sleep(100);
        event(MotionEvent.ACTION_UP, point);
    }

    public static void main(String[] args) throws Exception {
        if (args.length != 3 && args.length != 5) {
            throw new IllegalArgumentException("TouchReplay <move-look|camera|phone|jump|tap> <width> <height> [x y]");
        }
        TouchReplay replay = new TouchReplay(Integer.parseInt(args[1]), Integer.parseInt(args[2]));
        switch (args[0]) {
            case "move-look": replay.moveAndLook(); break;
            case "camera": replay.tap(1156.0f, 56.0f); break;
            case "phone": replay.tap(1084.0f, 56.0f); break;
            case "jump": replay.tap(1182.0f, 620.0f); break;
            case "tap":
                if (args.length != 5) throw new IllegalArgumentException("tap requires x and y");
                replay.tap(Float.parseFloat(args[3]), Float.parseFloat(args[4]));
                break;
            default: throw new IllegalArgumentException("Unknown replay " + args[0]);
        }
    }
}
