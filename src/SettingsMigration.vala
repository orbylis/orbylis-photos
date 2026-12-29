/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop Project
 */

// Photos kept its settings under elementary's schema names until version 27.0. This copies what the person had set.
namespace SettingsMigration {
    private const string OLD_ROOT = "io.elementary.photos";
    private const string NEW_ROOT = "org.orbylis.photos";
    private const string[] CHILDREN = {
        "", ".preferences", ".preferences.ui", ".preferences.slideshow", ".preferences.window",
        ".preferences.files", ".crop-settings", ".video", ".printing"
    };

    // Copies the values set in `from` that `to` has a key for and does not have a value of its own yet
    public void copy (GLib.Settings from, GLib.Settings to) {
        foreach (var key in from.settings_schema.list_keys ()) {
            if (!to.settings_schema.has_key (key) || to.get_user_value (key) != null) {
                continue;
            }

            var value = from.get_user_value (key);
            if (value != null) {
                to.set_value (key, value);
            }
        }
    }

    // Once only, so a setting the person later puts back to its default stays there
    public void run () {
        var root = new GLib.Settings (NEW_ROOT);
        if (root.get_boolean ("settings-migrated")) {
            return;
        }

        foreach (unowned var child in CHILDREN) {
            copy (new GLib.Settings (OLD_ROOT + child), new GLib.Settings (NEW_ROOT + child));
        }

        root.set_boolean ("settings-migrated", true);
    }
}
