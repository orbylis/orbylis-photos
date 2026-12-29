/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop Project
 */

// Context menus, described as items and shown as a GTK popover menu built from them when they open

public class MenuItem : Object {
    public string label { get; set; default = ""; }
    public string? accelerator { get; set; }
    public bool sensitive { get; set; default = true; }
    public bool visible { get; set; default = true; }
    public Menu? submenu { get; set; }

    // A GAction of the window, with its target, instead of the activate signal
    public string? action_name { get; set; }
    public Variant? action_target { get; set; }

    public signal void activate ();

    public MenuItem () {
    }

    public MenuItem.with_label (string label) {
        this.label = label.replace ("_", "__");
    }

    public MenuItem.with_mnemonic (string label) {
        this.label = label;
    }

    // Follows the action's label, shortcut and whether it can be used
    public MenuItem.for_action (Action action, string? label = null) {
        this.label = label ?? action.label ?? "";
        accelerator = action.accelerator;
        action.bind_property ("sensitive", this, "sensitive", BindingFlags.SYNC_CREATE);
        action.bind_property ("visible", this, "visible", BindingFlags.SYNC_CREATE);
        activate.connect (() => action.activate ());
    }
}

public class CheckMenuItem : MenuItem {
    public bool active { get; set; }

    public signal void toggled ();

    public CheckMenuItem.with_mnemonic (string label) {
        this.label = label;
        activate.connect (() => {
            active = !active;
            toggled ();
        });
    }

    public CheckMenuItem.for_action (ToggleAction action, string? label = null) {
        this.label = label ?? action.label ?? "";
        accelerator = action.accelerator;
        action.bind_property ("active", this, "active", BindingFlags.SYNC_CREATE);
        action.bind_property ("sensitive", this, "sensitive", BindingFlags.SYNC_CREATE);
        activate.connect (() => action.activate ());
    }
}

public class RadioMenuItem : CheckMenuItem {
    // Choosing one never clears it; its action's group clears the others
    public RadioMenuItem.with_mnemonic (RadioMenuItem? group, string label) {
        this.label = label;
        activate.connect (() => {
            active = true;
            toggled ();
        });
    }

    public RadioMenuItem.with_mnemonic_from_widget (RadioMenuItem group, string label) {
        this.label = label;
        activate.connect (() => {
            active = true;
            toggled ();
        });
    }

    public RadioMenuItem.for_radio_action (RadioAction action, string? label = null) {
        this.label = label ?? action.label ?? "";
        accelerator = action.accelerator;
        action.bind_property ("active", this, "active", BindingFlags.SYNC_CREATE);
        action.bind_property ("sensitive", this, "sensitive", BindingFlags.SYNC_CREATE);
        activate.connect (() => action.activate ());
    }
}

public class SeparatorMenuItem : MenuItem {
}

public class Menu : Object {
    private Gee.ArrayList<MenuItem> items = new Gee.ArrayList<MenuItem> ();
    private Gtk.PopoverMenu? popover = null;

    public void add (MenuItem item) {
        items.add (item);
    }

    public void append (MenuItem item) {
        items.add (item);
    }

    public void remove (MenuItem item) {
        items.remove (item);
    }

    public Gee.List<MenuItem> get_items () {
        return items.read_only_view;
    }

    // Opens at a point of the widget
    public void popup_at (Gtk.Widget parent, double x, double y) {
        popdown ();

        var actions = new SimpleActionGroup ();
        int next = 0;
        // Submenus open beside their item
        popover = new Gtk.PopoverMenu.from_model_full (build (actions, ref next), Gtk.PopoverMenuFlags.NESTED);
        popover.set_parent (parent);
        popover.insert_action_group ("menu", actions);
        popover.has_arrow = false;
        popover.halign = Gtk.Align.START;
        popover.pointing_to = Gdk.Rectangle () { x = (int) x, y = (int) y, width = 1, height = 1 };

        var closed = popover;
        closed.closed.connect (() => {
            // After the chosen item's action has run
            Idle.add (() => {
                closed.unparent ();
                if (popover == closed) {
                    popover = null;
                }

                return Source.REMOVE;
            });
        });
        popover.popup ();
    }

    public void popdown () {
        if (popover != null) {
            popover.popdown ();
        }
    }

    // Separators divide the model into sections
    private GLib.Menu build (SimpleActionGroup actions, ref int next) {
        var model = new GLib.Menu ();
        var section = new GLib.Menu ();
        foreach (var item in items) {
            if (item is SeparatorMenuItem) {
                if (section.get_n_items () > 0) {
                    model.append_section (null, section);
                    section = new GLib.Menu ();
                }

                continue;
            }

            if (!item.visible) {
                continue;
            }

            if (item.submenu != null && item.sensitive) {
                section.append_submenu (item.label, item.submenu.build (actions, ref next));
                continue;
            }

            var entry = new GLib.MenuItem (item.label, null);
            if (item.action_name != null) {
                // Through an action of the menu's own, so that no shortcut is shown beside it
                var proxy = new SimpleAction ("item%d".printf (next++), null);
                proxy.set_enabled (item.sensitive);
                connect_target (proxy, item.action_name, item.action_target);
                actions.add_action (proxy);
                entry.set_detailed_action ("menu." + proxy.name);
            } else {
                var action_name = "item%d".printf (next++);
                var check = item as CheckMenuItem;
                var action = check == null
                    ? new SimpleAction (action_name, null)
                    : new SimpleAction.stateful (action_name, null, new Variant.boolean (check.active));
                action.set_enabled (item.sensitive && item.submenu == null);
                connect_item (action, item);
                actions.add_action (action);
                entry.set_detailed_action ("menu." + action_name);
            }

            section.append_item (entry);
        }

        if (section.get_n_items () > 0) {
            model.append_section (null, section);
        }

        return model;
    }

    private void connect_target (SimpleAction proxy, string name, Variant? target) {
        proxy.activate.connect (() => popover.get_parent ().activate_action_variant (name, target));
    }

    private static void connect_item (SimpleAction action, MenuItem item) {
        action.activate.connect (() => item.activate ());
    }
}
