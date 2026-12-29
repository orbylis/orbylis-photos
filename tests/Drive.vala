/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop Project
 */

// Works the shown interface: finds widgets, presses them, and feeds the real input handlers
namespace Drive {
    public delegate bool Matches (Gtk.Widget widget);

    // Every widget under this one that matches, popovers and overlays included
    public Gee.ArrayList<Gtk.Widget> find (Gtk.Widget root, Matches matches) {
        var found = new Gee.ArrayList<Gtk.Widget> ();
        var todo = new Gee.ArrayList<Gtk.Widget> ();
        todo.add (root);
        while (todo.size > 0) {
            var widget = todo.remove_at (0);
            if (matches (widget)) {
                found.add (widget);
            }

            for (var child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
                todo.add (child);
            }
        }

        return found;
    }

    private bool labelled (Gtk.Widget widget, string label) {
        var button = widget as Gtk.Button;
        if (button == null) {
            return false;
        }

        var text = button.label;
        if (text == null) {
            var labels = find (button, (w) => w is Gtk.Label);
            text = labels.size > 0 ? ((Gtk.Label) labels[0]).label : "";
        }

        return text.replace ("_", "") == label;
    }

    // Presses the button with this label, which must be there
    public void press (Gtk.Widget root, string label) {
        var buttons = find (root, (widget) => labelled (widget, label) && widget.get_mapped ());
        assert_cmpint (buttons.size, CompareOperator.GT, 0);
        ((Gtk.Button) buttons[0]).clicked ();
        Harness.spin ();
    }

    public Gtk.EventController? controller (Gtk.Widget widget, Type type) {
        var controllers = widget.observe_controllers ();
        // The last one added is the app's, after GTK's own
        for (int i = (int) controllers.get_n_items () - 1; i >= 0; i--) {
            var found = (Gtk.EventController) controllers.get_item (i);
            if (found.get_type ().is_a (type)) {
                return found;
            }
        }

        return null;
    }

    public void click (Gtk.Widget widget, double x, double y, uint button = 1, int presses = 1) {
        var gesture = (Gtk.GestureClick) controller (widget, typeof (Gtk.GestureClick));
        uint before = gesture.button;
        gesture.button = button;
        for (int i = 1; i <= presses; i++) {
            gesture.pressed (i, x, y);
            gesture.released (i, x, y);
        }

        gesture.button = before;
        Harness.spin ();
    }

    public void drag (Gtk.Widget widget, double from_x, double from_y, double to_x, double to_y) {
        var gesture = (Gtk.GestureClick) controller (widget, typeof (Gtk.GestureClick));
        var motion = (Gtk.EventControllerMotion) controller (widget, typeof (Gtk.EventControllerMotion));
        motion.motion (from_x, from_y);
        gesture.pressed (1, from_x, from_y);
        for (int i = 1; i <= 4; i++) {
            motion.motion (from_x + (to_x - from_x) * i / 4, from_y + (to_y - from_y) * i / 4);
            Harness.spin (10);
        }

        gesture.released (1, to_x, to_y);
        motion.leave ();
        Harness.spin ();
    }

    public void scroll (Gtk.Widget widget, double dx, double dy) {
        var scrolling = (Gtk.EventControllerScroll) controller (widget, typeof (Gtk.EventControllerScroll));
        bool handled;
        Signal.emit_by_name (scrolling, "scroll", dx, dy, out handled);
        Harness.spin ();
    }

    // A key, as the window hands it to the page shown
    public void key (Page page, uint keyval, Gdk.ModifierType state = 0) {
        page.notify_app_key_pressed (new KeyEvent (keyval, 0, state));
        page.notify_app_key_released (new KeyEvent (keyval, 0, state));
        Harness.spin ();
    }

    public delegate void DialogAction (Gtk.Window dialog);

    private bool is_dialog (Gtk.Widget window) {
        return window is Gtk.Dialog && window.get_mapped ();
    }

    public Gtk.Window? open_dialog () {
        var toplevels = Gtk.Window.get_toplevels ();
        for (uint i = 0; i < toplevels.get_n_items (); i++) {
            var window = (Gtk.Window) toplevels.get_item (i);
            if (is_dialog (window) && !(window is ProgressDialog)) {
                return window;
            }
        }

        return null;
    }

    public int answered = 0;

    private uint pending = 0;

    // Answers the next dialog that appears, which the call that opens it may be waiting for
    public void answer (int response, owned DialogAction? before = null) {
        int tries = 0;
        // One asked for before, for a dialog that never came, must not answer this one
        if (pending != 0) {
            Source.remove (pending);
        }

        pending = Timeout.add (100, () => {
            var dialog = open_dialog () as Gtk.Dialog;
            if (dialog == null) {
                if (++tries < 50) {
                    return Source.CONTINUE;
                }

                pending = 0;
                return Source.REMOVE;
            }

            pending = 0;

            if (before != null) {
                before (dialog);
            }

            answered++;
            dialog.response (response);
            return Source.REMOVE;
        });
    }
}
