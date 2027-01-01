/*
* Copyright (c) 2009-2013 Yorba Foundation
*               2017 elementary  LLC. (https://github.com/elementary/photos)
*
* This program is free software; you can redistribute it and/or
* modify it under the terms of the GNU Lesser General Public
* License as published by the Free Software Foundation; either
* version 2.1 of the License, or (at your option) any later version.
*
* This program is distributed in the hope that it will be useful,
* but WITHOUT ANY WARRANTY; without even the implied warranty of
* MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
* General Public License for more details.
*
* You should have received a copy of the GNU General Public
* License along with this program; if not, write to the
* Free Software Foundation, Inc., 51 Franklin Street, Fifth Floor,
* Boston, MA 02110-1301 USA
*/

public class PreferencesDialog {
    private class PathFormat {
        public PathFormat (string name, string? pattern) {
            this.name = name;
            this.pattern = pattern;
        }
        public string name;
        public string? pattern;
    }

    private static PreferencesDialog preferences_dialog;

    private Granite.Dialog dialog;
    private Gtk.Button library_dir_button;
    private Gtk.Label library_dir_name;
    private string? lib_dir = null;
    private Gtk.ComboBoxText default_raw_developer_combo;
    private GLib.Settings file_settings;

    private PreferencesDialog () {
        file_settings = new GLib.Settings (Config.FILES_PREFS_SCHEMA_NAME);

        dialog = new Granite.Dialog ();
        dialog.width_request = 362;
        dialog.resizable = false;
        dialog.deletable = false;
        dialog.hide_on_close = true; // prevent widgets from getting destroyed
        dialog.close_request.connect (on_delete);
        dialog.transient_for = AppWindow.get_instance ();

        var library_header = new Granite.HeaderLabel (_("Library"));

        // The folder and its name, as a button that opens the folder chooser
        var button_content = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
        library_dir_name = new Gtk.Label ("") {
            hexpand = true,
            xalign = 0,
            ellipsize = Pango.EllipsizeMode.END
        };
        button_content.append (new Gtk.Image.from_icon_name ("folder"));
        button_content.append (library_dir_name);
        button_content.append (new Gtk.Image.from_icon_name ("pan-down-symbolic"));
        library_dir_button = new Gtk.Button () {
            child = button_content,
            halign = Gtk.Align.START,
            width_request = 117
        };
        library_dir_button.add_css_class ("folder-button");
        library_dir_button.clicked.connect (choose_library_dir);

        var library_dir_label = new Gtk.Label.with_mnemonic (_("_Import photos to:"));
        library_dir_label.halign = Gtk.Align.END;
        library_dir_label.mnemonic_widget = library_dir_button;

        var auto_import_label = new Gtk.Label (_("Watch library for new files:"));
        auto_import_label.halign = Gtk.Align.END;

        var auto_import_switch = new Gtk.Switch ();
        auto_import_switch.halign = Gtk.Align.START;

        var lowercase_switch = new Gtk.Switch ();
        lowercase_switch.halign = Gtk.Align.START;

        var lowercase_label = new Gtk.Label.with_mnemonic (_("R_ename imported files to lowercase:"));
        lowercase_label.halign = Gtk.Align.END;
        lowercase_label.mnemonic_widget = lowercase_switch;

        var commit_metadata_switch = new Gtk.Switch ();
        commit_metadata_switch.halign = Gtk.Align.START;

        var commit_metadata_label = new Gtk.Label.with_mnemonic (_("Write _metadata to files:"));
        commit_metadata_label.halign = Gtk.Align.END;
        commit_metadata_label.mnemonic_widget = commit_metadata_switch;

        var raw_header = new Granite.HeaderLabel (_("RAW Developer"));

        default_raw_developer_combo = new Gtk.ComboBoxText ();
        default_raw_developer_combo.append_text (RawDeveloper.CAMERA.get_label ());
        default_raw_developer_combo.append_text (RawDeveloper.SHOTWELL.get_label ());
        set_raw_developer_combo (RawDeveloper.from_string (file_settings.get_string ("raw-developer-default")));
        default_raw_developer_combo.changed.connect (on_default_raw_developer_changed);

        var default_raw_developer_label = new Gtk.Label.with_mnemonic (_("De_fault:"));
        default_raw_developer_label.halign = Gtk.Align.END;
        default_raw_developer_label.mnemonic_widget = default_raw_developer_combo;

        var library_grid = new Gtk.Grid ();
        library_grid.column_spacing = 12;
        library_grid.row_spacing = 6;
        library_grid.attach (library_header, 0, 0, 2, 1);
        library_grid.attach (library_dir_label, 0, 1, 1, 1);
        library_grid.attach (library_dir_button, 1, 1, 1, 1);
        library_grid.attach (auto_import_label, 0, 2, 1, 1);
        library_grid.attach (auto_import_switch, 1, 2, 1, 1);
        library_grid.attach (lowercase_label, 0, 3, 1, 1);
        library_grid.attach (lowercase_switch, 1, 3, 1, 1);
        library_grid.attach (commit_metadata_label, 0, 4, 1, 1);
        library_grid.attach (commit_metadata_switch, 1, 4, 1, 1);
        library_grid.attach (raw_header, 0, 5, 2, 1);
        library_grid.attach (default_raw_developer_label, 0, 6, 1, 1);
        library_grid.attach (default_raw_developer_combo, 1, 6, 1, 1);

        var google_header = new Granite.HeaderLabel (_("Google Photos"));
        var backup_switch = new Gtk.Switch ();
        backup_switch.halign = Gtk.Align.START;
        var backup_label = new Gtk.Label.with_mnemonic (_("_Back up my library:"));
        backup_label.halign = Gtk.Align.END;
        backup_label.mnemonic_widget = backup_switch;
        var backup_note = new Gtk.Label (_("Originals are uploaded while Photos is open. Deleting here does not delete them there.")) {
            wrap = true,
            max_width_chars = 40,
            xalign = 0
        };
        backup_note.add_css_class (Granite.CssClass.DIM);
        library_grid.attach (google_header, 0, 7, 2, 1);
        library_grid.attach (backup_label, 0, 8, 1, 1);
        library_grid.attach (backup_switch, 1, 8, 1, 1);
        library_grid.attach (backup_note, 0, 9, 2, 1);
        setup_backup_switch (backup_switch);

        library_grid.hexpand = library_grid.vexpand = true;
        library_grid.margin_top = library_grid.margin_bottom = library_grid.margin_start = library_grid.margin_end = 6;

        var content = dialog.get_content_area () as Gtk.Box;
        content.margin_top = content.margin_bottom = content.margin_start = content.margin_end = 6;
        content.margin_top = 0;
        content.append (library_grid);

        var close_button = dialog.add_button (_("_Close"), Gtk.ResponseType.CLOSE);
        ((Gtk.Button) close_button).clicked.connect (on_close);

        var file_settings = new GLib.Settings ("org.orbylis.photos.preferences.files");
        file_settings.bind ("auto-import", auto_import_switch, "active", SettingsBindFlags.DEFAULT);
        file_settings.bind ("commit-metadata", commit_metadata_switch, "active", SettingsBindFlags.DEFAULT);
        file_settings.bind ("use-lowercase-filenames", lowercase_switch, "active", SettingsBindFlags.DEFAULT);
    }

    // On only once Google has agreed; turning it on asks
    private void setup_backup_switch (Gtk.Switch backup_switch) {
        var settings = new GLib.Settings (Config.PREFS_SCHEMA_NAME);
        backup_switch.active = settings.get_boolean ("google-backup");
        settings.changed["google-backup"].connect (() => {
            backup_switch.active = settings.get_boolean ("google-backup");
        });
        backup_switch.notify["active"].connect (() => {
            if (!backup_switch.active) {
                settings.set_boolean ("google-backup", false);
            } else if (!settings.get_boolean ("google-backup")) {
                turn_on_backup.begin (backup_switch, settings);
            }
        });
    }

    private async void turn_on_backup (Gtk.Switch backup_switch, GLib.Settings settings) {
        backup_switch.sensitive = false;
        try {
            var account = yield GooglePhotos.choose_account (dialog);
            if (account != null) {
                yield account.get_token (GooglePhotos.SCOPE_APPEND, null);
                settings.set_string ("google-account", account.identity);
                settings.set_boolean ("google-backup", true);
            }
        } catch (GLib.Error e) {
            if (!GooglePhotos.Account.was_declined (e)) {
                AppWindow.error_message (_("Could not turn on the backup"), GooglePhotos.Account.describe (e), dialog);
            }
        }

        backup_switch.active = settings.get_boolean ("google-backup");
        backup_switch.sensitive = true;
    }

    public static void show () {
        if (preferences_dialog == null) {
            preferences_dialog = new PreferencesDialog ();
        }

        preferences_dialog.library_dir_name.label = AppDirs.get_import_dir ().get_basename ();

        // Ticket #3001: Cause the dialog to become active if the user chooses 'Preferences'
        // from the menus a second time.
        preferences_dialog.dialog.present ();
    }

    private void commit_on_close () {
        if (lib_dir != null) {
            AppDirs.set_import_dir (lib_dir);
        }
    }

    private bool on_delete () {
        commit_on_close ();
        return false;
    }

    private void on_close () {
        dialog.hide ();
        commit_on_close ();
    }

    private RawDeveloper raw_developer_from_combo () {
        if (default_raw_developer_combo.get_active () == 0)
            return RawDeveloper.CAMERA;
        return RawDeveloper.SHOTWELL;
    }

    private void set_raw_developer_combo (RawDeveloper d) {
        if (d == RawDeveloper.CAMERA)
            default_raw_developer_combo.set_active (0);
        else
            default_raw_developer_combo.set_active (1);
    }

    private void on_default_raw_developer_changed () {
        file_settings.set_string ("raw-developer-default", raw_developer_from_combo ().to_string ());
    }

    private void choose_library_dir () {
        var chooser = new Gtk.FileDialog () {
            modal = true,
            initial_folder = File.new_for_path (lib_dir ?? AppDirs.get_import_dir ().get_path ())
        };
        chooser.select_folder.begin (dialog, null, (obj, res) => {
            try {
                var folder = chooser.select_folder.end (res);
                lib_dir = folder.get_path ();
                library_dir_name.label = folder.get_basename ();
            } catch (Error e) {
                debug ("No folder chosen: %s", e.message);
            }
        });
    }
}
