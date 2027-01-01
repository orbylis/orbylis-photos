/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2027 Orbylis Desktop Project
 */

namespace GooglePhotos {
    // One thing to upload
    private class Item {
        public File file;
        public string name;
        // What it is, as GoogleUploadTable knows it
        public string content;
        public bool temporary = false;
    }

    // The original of a library item
    private Item original_of (MediaSource source) {
        var file = source.get_master_file ();
        var md5 = source.get_master_md5 ();
        return new Item () {
            file = file,
            name = file.get_basename (),
            content = md5 != null && md5 != "" ? md5 : file.get_path ()
        };
    }

    // Uploads in batches, remembering each as it arrives. Returns how many are now there.
    private async int upload_all (Api api, string account, Gee.List<Item> items,
                                  Cancellable? cancellable) throws GLib.Error {
        var table = GoogleUploadTable.get_instance ();
        var done = 0;
        var batch = new Gee.ArrayList<Uploaded> ();
        var contents = new Gee.ArrayList<string> ();
        for (int i = 0; i < items.size; i++) {
            batch.add (yield api.upload (items[i].file, items[i].name, cancellable));
            contents.add (items[i].content);
            if (batch.size == BATCH || i == items.size - 1) {
                var ids = yield api.create (batch, cancellable);
                for (int j = 0; j < ids.length; j++) {
                    if (ids[j] != null) {
                        table.add (account, contents[j], ids[j]);
                        done++;
                    }
                }

                batch.clear ();
                contents.clear ();
            }
        }

        return done;
    }

    // Send to Google Photos: the chosen items as they look now, edits included
    public async void send (Gtk.Window parent, Gee.List<MediaSource> sources) {
        var items = new Gee.ArrayList<Item> ();
        var cancellable = new Cancellable ();
        Granite.MessageDialog? dialog = null;
        try {
            var account = yield choose_account (parent);
            if (account == null) {
                return;
            }

            // Asked for before anything is prepared, so that Not Now costs nothing
            yield account.get_token (SCOPE_APPEND, cancellable);

            dialog = new Granite.MessageDialog (
                ngettext ("Sending to Google Photos", "Sending to Google Photos", sources.size),
                ngettext ("%d item", "%d items", sources.size).printf (sources.size),
                new ThemedIcon ("goa-account-google"), Gtk.ButtonsType.CANCEL) {
                transient_for = parent,
                modal = true
            };
            dialog.response.connect (() => {
                cancellable.cancel ();
                dialog.hide ();
            });
            dialog.present ();

            foreach (var source in sources) {
                var item = original_of (source);
                var photo = source as LibraryPhoto;
                if (photo != null && photo.has_alterations ()) {
                    var format = photo.get_best_export_file_format ();
                    var copy = AppDirs.get_temp_dir ().get_child (
                        Uuid.string_random () + "-" + photo.get_export_basename (format));
                    photo.export (copy, Scaling.for_original (), Jpeg.Quality.MAXIMUM, format);
                    item.file = copy;
                    item.name = photo.get_export_basename (format);
                    // Not the original: the backup has to still send that
                    item.content = "edited:" + item.content;
                    item.temporary = true;
                }

                items.add (item);
            }

            var api = new Api (account);
            var done = yield upload_all (api, account.identity, items, cancellable);
            dialog.destroy ();
            dialog = null;
            if (done < items.size) {
                AppWindow.error_message (_("Google Photos did not take everything"),
                                         _("%d of %d were added.").printf (done, items.size), parent);
            }
        } catch (GLib.Error e) {
            if (!Account.was_declined (e)) {
                AppWindow.error_message (_("Could not send to Google Photos"), Account.describe (e), parent);
            }
        }

        if (dialog != null) {
            dialog.destroy ();
        }

        foreach (var item in items) {
            if (item.temporary) {
                try {
                    item.file.delete ();
                } catch (GLib.Error e) {
                    debug ("%s", e.message);
                }
            }
        }
    }

    // Back up to Google Photos: while switched on and Photos is open, every original not yet there is uploaded
    public class Backup : Object {
        private static Backup? instance;

        private GLib.Settings settings = new GLib.Settings (Config.PREFS_SCHEMA_NAME);
        private Cancellable? cancellable;
        private bool again = false;
        private uint later = 0;

        public static void start () {
            if (instance != null) {
                return;
            }

            instance = new Backup ();
            LibraryPhoto.global.contents_altered.connect (instance.on_added);
            Video.global.contents_altered.connect (instance.on_added);
            instance.settings.changed["google-backup"].connect (instance.on_switched);
            instance.schedule (30);
        }

        private void on_added (Gee.Iterable<DataObject>? added, Gee.Iterable<DataObject>? removed) {
            if (added != null) {
                schedule (30);
            }
        }

        private void on_switched () {
            if (settings.get_boolean ("google-backup")) {
                schedule (1);
            } else if (cancellable != null) {
                cancellable.cancel ();
            }
        }

        // Waits for things to settle, so that an import is not chased photo by photo
        private void schedule (uint seconds) {
            if (later != 0) {
                Source.remove (later);
            }

            later = Timeout.add_seconds (seconds, () => {
                later = 0;
                run.begin ();
                return Source.REMOVE;
            });
        }

        private async void run () {
            if (!settings.get_boolean ("google-backup")) {
                return;
            }

            if (cancellable != null) {
                again = true;
                return;
            }

            cancellable = new Cancellable ();
            uint retry = 0;
            try {
                Account? account = null;
                foreach (var candidate in yield Account.all (cancellable)) {
                    if (candidate.identity == settings.get_string ("google-account")) {
                        account = candidate;
                    }
                }

                if (account == null) {
                    // The account is gone: off, and visibly so
                    settings.set_boolean ("google-backup", false);
                } else {
                    account.interactive = false;
                    var table = GoogleUploadTable.get_instance ();
                    var items = new Gee.ArrayList<Item> ();
                    var sources = new Gee.ArrayList<MediaSource> ();
                    foreach (var source in LibraryPhoto.global.get_all ()) {
                        sources.add ((MediaSource) source);
                    }

                    foreach (var source in Video.global.get_all ()) {
                        sources.add ((MediaSource) source);
                    }

                    foreach (var source in sources) {
                        var item = original_of (source);
                        if (!table.contains (account.identity, item.content) && item.file.query_exists ()) {
                            items.add (item);
                        }
                    }

                    yield upload_all (new Api (account), account.identity, items, cancellable);
                }
            } catch (GLib.Error e) {
                if (Account.is_missing (e)) {
                    // Taken back: off, until the person turns it on and is asked again
                    settings.set_boolean ("google-backup", false);
                } else if (!(e is IOError.CANCELLED)) {
                    warning ("Backing up to Google Photos: %s", e.message);
                    retry = (e is Error.QUOTA) ? 6 * 3600 : 600;
                }
            }

            cancellable = null;
            if (again) {
                again = false;
                schedule (30);
            } else if (retry > 0) {
                schedule (retry);
            }
        }
    }
}
