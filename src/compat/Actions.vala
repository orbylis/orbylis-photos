/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop Project
 */

// The app's commands: each has a label, a shortcut and what it does, and pages turn them on and off as the selection
// changes. Every one is also a GAction, so that buttons and menus can name it ("page.Export", "common.CommonUndo").

public delegate void ActionCallback (Action action);
public delegate void RadioActionCallback (RadioAction action, RadioAction current);

public struct ActionEntry {
    public unowned string name;
    public unowned string? stock_id;
    public unowned string? label;
    public unowned string? accelerator;
    public unowned string? tooltip;
    public unowned ActionCallback? callback;
}

public struct ToggleActionEntry {
    public unowned string name;
    public unowned string? stock_id;
    public unowned string? label;
    public unowned string? accelerator;
    public unowned string? tooltip;
    public unowned ActionCallback? callback;
    public bool is_active;
}

public struct RadioActionEntry {
    public unowned string name;
    public unowned string? stock_id;
    public unowned string? label;
    public unowned string? accelerator;
    public unowned string? tooltip;
    public int value;
}

public class Action : Object {
    public string name { get; construct; }
    public string? label { get; set; }
    public string? tooltip { get; set; }
    public string? accelerator { get; set; }
    public bool sensitive { get; set; default = true; }
    public bool visible { get; set; default = true; }
    public SimpleAction gaction { get; protected set; }

    // Holds no reference to its target: pages own their actions, and clear the group when they are destroyed
    private unowned ActionCallback? callback = null;

    public Action (string name, string? label = null) {
        Object (name: name, label: label);
    }

    construct {
        gaction = create_gaction ();
        gaction.activate.connect (on_gaction_activate);
        notify["sensitive"].connect (update_enabled);
        notify["visible"].connect (update_enabled);
    }

    protected virtual SimpleAction create_gaction () {
        return new SimpleAction (name, null);
    }

    protected virtual void on_gaction_activate (Variant? parameter) {
        activate ();
    }

    private void update_enabled () {
        gaction.set_enabled (sensitive && visible);
    }

    public void set_callback (ActionCallback? callback) {
        this.callback = callback;
    }

    public virtual void activate () {
        if (sensitive && callback != null) {
            callback (this);
        }
    }

    public void set_enabled (bool enabled) {
        sensitive = enabled;
    }
}

public class ToggleAction : Action {
    private bool state = false;

    public bool active {
        get {
            return state;
        }
        set {
            if (value != state) {
                activate ();
            }
        }
    }

    public ToggleAction (string name, string? label = null, bool is_active = false) {
        Object (name: name, label: label);
        state = is_active;
        gaction.set_state (new Variant.boolean (is_active));
    }

    protected override SimpleAction create_gaction () {
        return new SimpleAction.stateful (name, null, new Variant.boolean (false));
    }

    public override void activate () {
        if (!sensitive) {
            return;
        }

        state = !state;
        gaction.set_state (new Variant.boolean (state));
        notify_property ("active");
        base.activate ();
    }

    // Shows the state without running the action
    public void sync (bool is_active) {
        state = is_active;
        gaction.set_state (new Variant.boolean (state));
        notify_property ("active");
    }
}

// One choice of several. The group shares the chosen value, and every member reports a change of it.
public class RadioAction : Action {
    public int value { get; construct; }

    private unowned Gee.ArrayList<RadioAction> group;
    private int current = 0;

    public signal void changed (RadioAction current);

    public int current_value {
        get {
            return current;
        }
    }

    public bool active {
        get {
            return current == value;
        }
        set {
            if (value) {
                choose (this.value);
            }
        }
    }

    public RadioAction (string name, string? label, int value) {
        Object (name: name, label: label, value: value);
    }

    protected override SimpleAction create_gaction () {
        return new SimpleAction.stateful (name, null, new Variant.boolean (false));
    }

    internal void join (Gee.ArrayList<RadioAction> group, int initial) {
        this.group = group;
        current = initial;
        gaction.set_state (new Variant.boolean (current == value));
    }

    public override void activate () {
        if (sensitive) {
            choose (value);
        }
    }

    public void set_current_value (int current_value) {
        choose (current_value);
    }

    private void choose (int chosen) {
        if (chosen == current) {
            return;
        }

        RadioAction? chosen_action = null;
        foreach (var member in group) {
            member.current = chosen;
            member.gaction.set_state (new Variant.boolean (member.value == chosen));
            if (member.value == chosen) {
                chosen_action = member;
            }
        }

        if (chosen_action == null) {
            return;
        }

        foreach (var member in group) {
            member.notify_property ("active");
            member.changed (chosen_action);
        }
    }
}

public class ActionGroup : Object {
    public string name { get; construct; }
    public SimpleActionGroup gactions { get; private set; default = new SimpleActionGroup (); }

    private Gee.ArrayList<Action> actions = new Gee.ArrayList<Action> ();
    private Gee.ArrayList<Gee.ArrayList<RadioAction>> radio_groups = new Gee.ArrayList<Gee.ArrayList<RadioAction>> ();

    public ActionGroup (string name) {
        Object (name: name);
    }

    public void add_action (Action action) {
        actions.add (action);
        gactions.add_action (action.gaction);
    }

    private void setup (Action action, string? accelerator, string? tooltip, ActionCallback? callback) {
        action.accelerator = accelerator;
        action.tooltip = tooltip;
        action.set_callback (callback);
        add_action (action);
    }

    public void add_actions (ActionEntry[] entries) {
        foreach (unowned ActionEntry entry in entries) {
            setup (new Action (entry.name, entry.label), entry.accelerator, entry.tooltip, entry.callback);
        }
    }

    public void add_toggle_actions (ToggleActionEntry[] entries) {
        foreach (unowned ToggleActionEntry entry in entries) {
            setup (new ToggleAction (entry.name, entry.label, entry.is_active), entry.accelerator, entry.tooltip,
                   entry.callback);
        }
    }

    // The callback runs once for each change, as the group's first member reports it
    public void add_radio_actions (RadioActionEntry[] entries, int value, RadioActionCallback? on_change) {
        var group = new Gee.ArrayList<RadioAction> ();
        radio_groups.add (group);
        foreach (unowned RadioActionEntry entry in entries) {
            var action = new RadioAction (entry.name, entry.label, entry.value);
            group.add (action);
            action.join (group, value);
            setup (action, entry.accelerator, entry.tooltip, null);
        }

        if (on_change != null && group.size > 0) {
            group[0].changed.connect ((action, current) => on_change (action, current));
        }
    }

    public Action? get_action (string name) {
        foreach (var action in actions) {
            if (action.name == name) {
                return action;
            }
        }

        return null;
    }

    public Gee.List<Action> list_actions () {
        return actions.read_only_view;
    }

    public void clear () {
        foreach (var action in actions) {
            action.set_callback (null);
            gactions.remove_action (action.name);
        }

        actions.clear ();
        radio_groups.clear ();
    }

    // Keyboard shortcuts for every action of the group, on the window that shows them
    public Gtk.ShortcutController create_shortcuts () {
        var controller = new Gtk.ShortcutController ();
        controller.scope = Gtk.ShortcutScope.GLOBAL;
        foreach (var action in actions) {
            if (action.accelerator == null || action.accelerator == "") {
                continue;
            }

            var trigger = Gtk.ShortcutTrigger.parse_string (action.accelerator);
            if (trigger == null) {
                warning ("Unable to parse the shortcut %s of %s", action.accelerator, action.name);
                continue;
            }

            controller.add_shortcut (new Gtk.Shortcut (trigger, shortcut_for (action)));
        }

        return controller;
    }

    private static Gtk.ShortcutAction shortcut_for (Action action) {
        return new Gtk.CallbackAction (() => {
            if (!action.sensitive || !action.visible) {
                return false;
            }

            action.activate ();
            return true;
        });
    }
}
