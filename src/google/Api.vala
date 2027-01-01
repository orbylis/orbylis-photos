/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2027 Orbylis Desktop Project
 */

// Google Photos' picker and upload endpoints. Since 2025 an app cannot read a library: it uploads, and it is
// given what the person picks in Google's own picker.
namespace GooglePhotos {
    public const string SCOPE_PICKER = "https://www.googleapis.com/auth/photospicker.mediaitems.readonly";
    public const string SCOPE_APPEND = "https://www.googleapis.com/auth/photoslibrary.appendonly";
    // Google takes no more in one batchCreate
    public const int BATCH = 50;

    public errordomain Error {
        FAILED,
        // Too many requests: try again much later
        QUOTA
    }

    // An access token that has the scope, asked for before each request since they last an hour
    public interface Tokens : Object {
        public abstract async string get_token (string scope, Cancellable? cancellable) throws GLib.Error;
    }

    public class Session {
        public string id;
        public string picker_uri;
        public bool picked;
        public uint interval_seconds = 5;
    }

    public class Picked {
        public string base_url;
        public string filename;
        public bool video;
    }

    public class Uploaded {
        public string token;
        public string filename;
    }

    public class Api : Object {
        public string picker_base = "https://photospicker.googleapis.com/v1";
        public string library_base = "https://photoslibrary.googleapis.com/v1";

        private Tokens tokens;
        private Soup.Session session = new Soup.Session ();

        public Api (Tokens tokens) {
            this.tokens = tokens;
            session.timeout = 60;
        }

        public async Session create_session (Cancellable? cancellable) throws GLib.Error {
            var message = new Soup.Message ("POST", picker_base + "/sessions");
            set_json (message, "{}");
            return read_session (yield send_json (message, SCOPE_PICKER, cancellable));
        }

        public async Session get_session (string id, Cancellable? cancellable) throws GLib.Error {
            var message = new Soup.Message ("GET", picker_base + "/sessions/" + Uri.escape_string (id));
            return read_session (yield send_json (message, SCOPE_PICKER, cancellable));
        }

        public async void delete_session (string id) {
            var message = new Soup.Message ("DELETE", picker_base + "/sessions/" + Uri.escape_string (id));
            try {
                yield send_json (message, SCOPE_PICKER, null);
            } catch (GLib.Error e) {
                debug ("Could not delete the picker session: %s", e.message);
            }
        }

        public async Gee.List<Picked> list_picked (string session_id, Cancellable? cancellable) throws GLib.Error {
            var picked = new Gee.ArrayList<Picked> ();
            var page = "";
            do {
                var uri = "%s/mediaItems?sessionId=%s&pageSize=100".printf (picker_base,
                                                                           Uri.escape_string (session_id));
                if (page != "") {
                    uri += "&pageToken=" + Uri.escape_string (page);
                }

                var answer = yield send_json (new Soup.Message ("GET", uri), SCOPE_PICKER, cancellable);
                if (answer.has_member ("mediaItems")) {
                    foreach (var node in answer.get_array_member ("mediaItems").get_elements ()) {
                        var item = node.get_object ();
                        var file = item.get_object_member ("mediaFile");
                        picked.add (new Picked () {
                            base_url = file.get_string_member ("baseUrl"),
                            filename = file.get_string_member_with_default ("filename", ""),
                            video = item.get_string_member_with_default ("type", "") == "VIDEO"
                        });
                    }
                }

                page = answer.get_string_member_with_default ("nextPageToken", "");
            } while (page != "");

            return picked;
        }

        // Saves a picked item at its original size. Google leaves the location out of what it hands over.
        public async void download (Picked item, File destination, Cancellable? cancellable) throws GLib.Error {
            var message = new Soup.Message ("GET", item.base_url + (item.video ? "=dv" : "=d"));
            yield authorize (message, SCOPE_PICKER, cancellable);
            var input = yield session.send_async (message, Priority.DEFAULT, cancellable);
            check (message.status_code, null);
            var output = yield destination.create_async (FileCreateFlags.PRIVATE, Priority.DEFAULT, cancellable);
            yield output.splice_async (input, OutputStreamSpliceFlags.CLOSE_SOURCE | OutputStreamSpliceFlags.CLOSE_TARGET,
                                       Priority.DEFAULT, cancellable);
        }

        // Sends a file's bytes; it is not in the library until create() is given the result
        public async Uploaded upload (File file, string filename, Cancellable? cancellable) throws GLib.Error {
            var info = yield file.query_info_async (FileAttribute.STANDARD_SIZE + "," + FileAttribute.STANDARD_CONTENT_TYPE,
                                                    FileQueryInfoFlags.NONE, Priority.DEFAULT, cancellable);
            var message = new Soup.Message ("POST", library_base + "/uploads");
            var input = yield file.read_async (Priority.DEFAULT, cancellable);
            message.set_request_body ("application/octet-stream", input, (ssize_t) info.get_size ());
            var type = ContentType.get_mime_type (info.get_content_type ()) ?? "application/octet-stream";
            message.request_headers.append ("X-Goog-Upload-Content-Type", type);
            message.request_headers.append ("X-Goog-Upload-Protocol", "raw");
            yield authorize (message, SCOPE_APPEND, cancellable);
            var bytes = yield session.send_and_read_async (message, Priority.DEFAULT, cancellable);
            check (message.status_code, bytes);
            if (bytes.length == 0) {
                throw new Error.FAILED (_("Google Photos did not take the file"));
            }

            var token = new StringBuilder ();
            token.append_len ((string) bytes.get_data (), (ssize_t) bytes.length);
            return new Uploaded () { token = token.str, filename = filename };
        }

        // Adds uploads to the library. Returns, for each, its ID or null when Google refused it.
        public async string?[] create (Gee.List<Uploaded> uploads, Cancellable? cancellable) throws GLib.Error {
            var builder = new Json.Builder ();
            builder.begin_object ().set_member_name ("newMediaItems").begin_array ();
            foreach (var upload in uploads) {
                builder.begin_object ().set_member_name ("simpleMediaItem").begin_object ();
                builder.set_member_name ("fileName").add_string_value (upload.filename);
                builder.set_member_name ("uploadToken").add_string_value (upload.token);
                builder.end_object ().end_object ();
            }

            builder.end_array ().end_object ();
            var generator = new Json.Generator () { root = builder.get_root () };

            var message = new Soup.Message ("POST", library_base + "/mediaItems:batchCreate");
            set_json (message, generator.to_data (null));
            var answer = yield send_json (message, SCOPE_APPEND, cancellable);

            var ids = new string?[uploads.size];
            if (!answer.has_member ("newMediaItemResults")) {
                return ids;
            }

            // The results name their upload; their order is not relied on
            foreach (var node in answer.get_array_member ("newMediaItemResults").get_elements ()) {
                var result = node.get_object ();
                if (!result.has_member ("mediaItem")) {
                    continue;
                }

                var token = result.get_string_member_with_default ("uploadToken", "");
                for (int i = 0; i < uploads.size; i++) {
                    if (uploads[i].token == token) {
                        ids[i] = result.get_object_member ("mediaItem").get_string_member ("id");
                    }
                }
            }

            return ids;
        }

        private static Session read_session (Json.Object answer) throws Error {
            if (!answer.has_member ("id")) {
                throw new Error.FAILED (_("Google Photos did not open its picker"));
            }

            var session = new Session () {
                id = answer.get_string_member ("id"),
                picker_uri = answer.get_string_member_with_default ("pickerUri", ""),
                picked = answer.get_boolean_member_with_default ("mediaItemsSet", false)
            };
            if (answer.has_member ("pollingConfig")) {
                // A duration such as "5s"
                var interval = answer.get_object_member ("pollingConfig")
                    .get_string_member_with_default ("pollInterval", "5s");
                session.interval_seconds = (uint) double.parse (interval.replace ("s", "")).clamp (1, 60);
            }

            return session;
        }

        private static void set_json (Soup.Message message, string json) {
            message.set_request_body_from_bytes ("application/json", new Bytes (json.data));
        }

        private async void authorize (Soup.Message message, string scope, Cancellable? cancellable) throws GLib.Error {
            var token = yield tokens.get_token (scope, cancellable);
            message.request_headers.append ("Authorization", "Bearer " + token);
        }

        private async Json.Object send_json (Soup.Message message, string scope,
                                             Cancellable? cancellable) throws GLib.Error {
            yield authorize (message, scope, cancellable);
            var bytes = yield session.send_and_read_async (message, Priority.DEFAULT, cancellable);
            check (message.status_code, bytes);
            if (bytes.length == 0) {
                return new Json.Object ();
            }

            var parser = new Json.Parser ();
            parser.load_from_data ((string) bytes.get_data (), (ssize_t) bytes.length);
            var root = parser.get_root ();
            if (root == null || root.get_node_type () != Json.NodeType.OBJECT) {
                throw new Error.FAILED (_("Google Photos sent something unreadable"));
            }

            return root.get_object ();
        }

        private static void check (uint status, Bytes? body) throws Error {
            if (status >= 200 && status < 300) {
                return;
            }

            if (status == 429) {
                throw new Error.QUOTA (_("Google Photos has had too many requests. Try again later."));
            }

            if (body != null) {
                var text = new StringBuilder ();
                text.append_len ((string) body.get_data (), (ssize_t) size_t.min (body.length, 600));
                warning ("Google Photos answered %u: %s", status, text.str);
            }

            throw new Error.FAILED (_("Google Photos answered with error %u").printf (status));
        }
    }

    // A name from Google as a file name of our own: no folders, not hidden, and not one already taken
    public string safe_file_name (string name, bool video, Gee.Set<string> taken) {
        var base_name = name.replace ("/", "_").strip ();
        while (base_name.has_prefix (".")) {
            base_name = base_name.substring (1);
        }

        if (base_name == "") {
            base_name = video ? "video.mp4" : "photo.jpg";
        }

        var dot = base_name.last_index_of_char ('.');
        var stem = dot > 0 ? base_name.substring (0, dot) : base_name;
        var extension = dot > 0 ? base_name.substring (dot) : "";
        var result = base_name;
        for (int i = 2; taken.contains (result.down ()); i++) {
            result = "%s-%d%s".printf (stem, i, extension);
        }

        taken.add (result.down ());
        return result;
    }
}
