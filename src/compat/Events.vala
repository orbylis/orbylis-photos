/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop Project
 */

// The pointer and keyboard input the pages and tools work with. GTK 4 delivers input through event controllers; these
// carry what a handler needs from one of them, with positions in the coordinates of the widget it was attached to.

public struct Point {
    public int x;
    public int y;
}

public enum ButtonEventType {
    PRESS,
    DOUBLE_PRESS,
    RELEASE
}

public class ButtonEvent {
    public double x;
    public double y;
    public uint button;
    public Gdk.ModifierType state;
    public ButtonEventType type = ButtonEventType.PRESS;
    public uint32 time = Gdk.CURRENT_TIME;
    public unowned Gtk.Widget widget;

    public ButtonEvent (Gtk.Widget widget, double x, double y, uint button = 1, Gdk.ModifierType state = 0) {
        this.widget = widget;
        this.x = x;
        this.y = y;
        this.button = button;
        this.state = state;
    }
}

public class MotionEvent {
    public double x;
    public double y;
    public Gdk.ModifierType state;
    public unowned Gtk.Widget widget;

    public MotionEvent (Gtk.Widget widget, double x, double y, Gdk.ModifierType state = 0) {
        this.widget = widget;
        this.x = x;
        this.y = y;
        this.state = state;
    }
}

public class KeyEvent {
    public uint keyval;
    public uint hardware_keycode;
    public Gdk.ModifierType state;

    public KeyEvent (uint keyval, uint hardware_keycode = 0, Gdk.ModifierType state = 0) {
        this.keyval = keyval;
        this.hardware_keycode = hardware_keycode;
        this.state = state;
    }
}

public class ScrollEvent {
    public double dx;
    public double dy;
    public Gdk.ModifierType state;

    public ScrollEvent (double dx, double dy, Gdk.ModifierType state = 0) {
        this.dx = dx;
        this.dy = dy;
        this.state = state;
    }
}

// The pointer's shapes the app asks for, by their CSS names
public enum CursorType {
    LEFT_PTR,
    ARROW,
    BLANK_CURSOR,
    BOTTOM_LEFT_CORNER,
    BOTTOM_RIGHT_CORNER,
    BOTTOM_SIDE,
    CROSSHAIR,
    FLEUR,
    HAND,
    LEFT_SIDE,
    RIGHT_SIDE,
    TOP_LEFT_CORNER,
    TOP_RIGHT_CORNER,
    TOP_SIDE,
    WATCH;

    public unowned string to_name () {
        switch (this) {
        case BLANK_CURSOR:
            return "none";
        case BOTTOM_LEFT_CORNER:
            return "sw-resize";
        case BOTTOM_RIGHT_CORNER:
            return "se-resize";
        case BOTTOM_SIDE:
            return "s-resize";
        case CROSSHAIR:
            return "crosshair";
        case FLEUR:
            return "move";
        case HAND:
            return "pointer";
        case LEFT_SIDE:
            return "w-resize";
        case RIGHT_SIDE:
            return "e-resize";
        case TOP_LEFT_CORNER:
            return "nw-resize";
        case TOP_RIGHT_CORNER:
            return "ne-resize";
        case TOP_SIDE:
            return "n-resize";
        case WATCH:
            return "wait";
        default:
            return "default";
        }
    }
}
