/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2027 Orbylis Desktop Project
 */

namespace GooglePhotos {
    // The account to use, asking when there is more than one. Null when there is none or the person backed out.
    public async Account? choose_account (Gtk.Window parent) throws GLib.Error {
        var accounts = yield Account.all (null);
        if (accounts.size == 0) {
            AppWindow.error_message (_("No Google account"),
                                     _("Add one in Settings, under Online Accounts, then try again."), parent);
            return null;
        }

        var preferred = new GLib.Settings (Config.PREFS_SCHEMA_NAME).get_string ("google-account");
        foreach (var account in accounts) {
            if (account.identity == preferred) {
                return account;
            }
        }

        if (accounts.size == 1) {
            return accounts[0];
        }

        string[] names = {};
        foreach (var account in accounts) {
            names += account.identity;
        }

        var dropdown = new Gtk.DropDown.from_strings (names);
        var dialog = new Granite.MessageDialog (_("Which Google account?"), _("Photos will remember your choice."),
                                                new ThemedIcon ("goa-account-google"), Gtk.ButtonsType.CANCEL) {
            transient_for = parent,
            modal = true
        };
        dialog.custom_bin.append (dropdown);
        dialog.add_button (_("Continue"), Gtk.ResponseType.ACCEPT);
        var response = Gtk.ResponseType.CANCEL;
        dialog.response.connect ((id) => {
            response = (Gtk.ResponseType) id;
            choose_account.callback ();
        });
        dialog.present ();
        yield;
        var chosen = accounts[(int) dropdown.selected];
        dialog.destroy ();
        if (response != Gtk.ResponseType.ACCEPT) {
            return null;
        }

        new GLib.Settings (Config.PREFS_SCHEMA_NAME).set_string ("google-account", chosen.identity);
        return chosen;
    }

    // Import: the person picks in Google's picker, in the browser, and what they picked comes into the library
    public class Import : Object {
        private static bool running = false;

        private Cancellable cancellable = new Cancellable ();
        private Granite.MessageDialog? dialog;
        private Gtk.Button? open_again;

        public async void run (Gtk.Window parent) {
            if (running) {
                return;
            }

            running = true;
            File? folder = null;
            Api? api = null;
            Session? session = null;
            try {
                var account = yield choose_account (parent);
                if (account != null) {
                    api = new Api (account);
                    session = yield api.create_session (cancellable);
                    var picker = session.picker_uri;
                    show (parent, picker);
                    session = yield wait_for_pick (api, session);
                    var picked = yield api.list_picked (session.id, cancellable);

                    var cache = File.new_for_path (Environment.get_user_cache_dir ()).get_child ("google-import");
                    folder = cache.get_child (Uuid.string_random ());
                    folder.make_directory_with_parents ();
                    var files = yield download (api, picked, folder);
                    if (files.size > 0) {
                        bring_in (files, folder);
                        folder = null;
                    }
                }
            } catch (GLib.Error e) {
                if (!Account.was_declined (e)) {
                    AppWindow.error_message (_("Could not import from Google Photos"), Account.describe (e), parent);
                }
            }

            if (session != null) {
                yield api.delete_session (session.id);
            }

            if (folder != null) {
                remove_folder (folder);
            }

            if (dialog != null) {
                dialog.destroy ();
                dialog = null;
            }

            running = false;
        }

        private void show (Gtk.Window parent, string picker_uri) {
            dialog = new Granite.MessageDialog (_("Pick photos in your browser"),
                                                _("Choose what to import in Google Photos, then select Done there."),
                                                new ThemedIcon ("goa-account-google"), Gtk.ButtonsType.CANCEL) {
                transient_for = parent,
                modal = true
            };
            open_again = (Gtk.Button) dialog.add_button (_("Open Again"), Gtk.ResponseType.APPLY);
            dialog.response.connect ((id) => {
                if (id == Gtk.ResponseType.APPLY) {
                    new Gtk.UriLauncher (picker_uri).launch.begin (parent, null);
                } else {
                    cancellable.cancel ();
                    dialog.hide ();
                }
            });
            dialog.present ();
            new Gtk.UriLauncher (picker_uri).launch.begin (parent, null);
        }

        private async Session wait_for_pick (Api api, Session first) throws GLib.Error {
            var session = first;
            // Google ends a session after half an hour
            var deadline = get_monotonic_time () + 30 * TimeSpan.MINUTE;
            while (!session.picked) {
                var source = Timeout.add_seconds (session.interval_seconds, () => {
                    wait_for_pick.callback ();
                    return Source.CONTINUE;
                });
                yield;
                Source.remove (source);
                cancellable.set_error_if_cancelled ();
                if (get_monotonic_time () > deadline) {
                    throw new Error.FAILED (_("Nothing was picked in time"));
                }

                session = yield api.get_session (first.id, cancellable);
            }

            return session;
        }

        private async Gee.List<File> download (Api api, Gee.List<Picked> picked, File folder) throws GLib.Error {
            var files = new Gee.ArrayList<File> ();
            var taken = new Gee.HashSet<string> ();
            open_again.visible = false;
            dialog.primary_text = _("Downloading from Google Photos");
            dialog.present ();
            foreach (var item in picked) {
                dialog.secondary_text = _("%d of %d").printf (files.size + 1, picked.size);
                var file = folder.get_child (safe_file_name (item.filename, item.video, taken));
                yield api.download (item, file, cancellable);
                files.add (file);
            }

            return files;
        }

        private void bring_in (Gee.List<File> files, File folder) {
            var jobs = new Gee.ArrayList<FileImportJob> ();
            foreach (var file in files) {
                jobs.add (new FileImportJob (file, true));
            }

            var batch = new BatchImport (jobs, "google-photos", (manifest) => {
                ImportUI.report_manifest (manifest, true);
                // The library has its own copies by now
                remove_folder (folder);
            });
            LibraryWindow.get_app ().enqueue_batch_import (batch, true);
        }

        private static void remove_folder (File folder) {
            try {
                var children = folder.enumerate_children (FileAttribute.STANDARD_NAME, FileQueryInfoFlags.NOFOLLOW_SYMLINKS);
                FileInfo? info;
                while ((info = children.next_file ()) != null) {
                    folder.get_child (info.get_name ()).delete ();
                }

                folder.delete ();
            } catch (GLib.Error e) {
                warning ("Could not remove %s: %s", folder.get_path (), e.message);
            }
        }
    }
}
