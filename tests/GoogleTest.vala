/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2027 Orbylis Desktop Project
 */

// The Google Photos client against a stand-in for Google, and the record of what was uploaded
namespace GoogleTest {
    private class FixedTokens : Object, GooglePhotos.Tokens {
        public async string get_token (string scope, Cancellable? cancellable) throws GLib.Error {
            return "token-for-" + scope.substring (scope.last_index_of_char ('/') + 1);
        }
    }

    private class Mock {
        public Soup.Server server;
        public string base_uri;
        public string[] seen = {};
        public string uploaded = "";
        public uint status = 200;

        public Mock () {
            server = (Soup.Server) Object.new (typeof (Soup.Server));
            server.add_handler (null, handle);
            try {
                server.listen_local (0, Soup.ServerListenOptions.IPV4_ONLY);
            } catch (GLib.Error e) {
                error ("%s", e.message);
            }

            base_uri = "http://127.0.0.1:%d".printf (server.get_uris ().data.get_port ());
        }

        private void handle (Soup.Server server, Soup.ServerMessage message, string path,
                             HashTable<string, string>? query) {
            seen += "%s %s %s".printf (message.get_method (), path,
                                       message.get_request_headers ().get_one ("Authorization") ?? "");
            var answer = "{}";
            if (path == "/sessions") {
                answer = "{\"id\": \"s1\", \"pickerUri\": \"https://example.invalid/pick\", "
                         + "\"pollingConfig\": {\"pollInterval\": \"2s\"}}";
            } else if (path == "/sessions/s1") {
                answer = "{\"id\": \"s1\", \"mediaItemsSet\": true}";
            } else if (path == "/mediaItems" && query["pageToken"] == null) {
                answer = "{\"mediaItems\": [{\"type\": \"PHOTO\", \"mediaFile\": {\"baseUrl\": \"%s/bytes/1\", "
                         .printf (base_uri) + "\"filename\": \"a.jpg\"}}], \"nextPageToken\": \"2\"}";
            } else if (path == "/mediaItems") {
                answer = "{\"mediaItems\": [{\"type\": \"VIDEO\", \"mediaFile\": {\"baseUrl\": \"%s/bytes/2\"}}]}"
                         .printf (base_uri);
            } else if (path.has_prefix ("/bytes/")) {
                answer = "picture " + path;
            } else if (path == "/uploads") {
                uploaded = (string) message.get_request_body ().flatten ().get_data ();
                answer = "upload-token";
            } else if (path == "/mediaItems:batchCreate") {
                answer = "{\"newMediaItemResults\": [{\"uploadToken\": \"upload-token\", "
                         + "\"mediaItem\": {\"id\": \"m1\"}}]}";
            }

            message.set_status (status, null);
            message.set_response ("application/json", Soup.MemoryUse.COPY, answer.data);
        }

        public GooglePhotos.Api api () {
            return new GooglePhotos.Api (new FixedTokens ()) {
                picker_base = base_uri,
                library_base = base_uri
            };
        }
    }

    // Runs an async test to its end on the main loop, where the stand-in server answers too

    private static void run (AsyncTest test) {
        var loop = new MainLoop ();
        test.run.begin ((source, result) => {
            try {
                test.run.end (result);
            } catch (GLib.Error e) {
                assert_no_error (e);
            }

            loop.quit ();
        });
        loop.run ();
    }

    private abstract class AsyncTest {
        public abstract async void run () throws GLib.Error;
    }

    private class Picking : AsyncTest {
        public override async void run () throws GLib.Error {
            var mock = new Mock ();
            var api = mock.api ();
            var session = yield api.create_session (null);
            assert_cmpstr (session.picker_uri, CompareOperator.EQ, "https://example.invalid/pick");
            assert_cmpuint (session.interval_seconds, CompareOperator.EQ, 2);
            assert_false (session.picked);
            assert_true ((yield api.get_session (session.id, null)).picked);

            var picked = yield api.list_picked (session.id, null);
            assert_cmpint (picked.size, CompareOperator.EQ, 2);
            assert_true (picked[1].video);

            var folder = File.new_for_path (DirUtils.make_tmp ("google-XXXXXX"));
            var photo = folder.get_child ("a.jpg");
            yield api.download (picked[0], photo, null);
            uint8[] contents;
            yield photo.load_contents_async (null, out contents, null);
            assert_cmpstr ((string) contents, CompareOperator.EQ, "picture /bytes/1=d");
            yield api.download (picked[1], folder.get_child ("b.mp4"), null);
            assert_true (mock.seen[mock.seen.length - 1].has_prefix ("GET /bytes/2=dv Bearer token-for-photospicker"));

            photo.delete ();
            folder.get_child ("b.mp4").delete ();
            folder.delete ();
            yield api.delete_session (session.id);
        }
    }

    private class Uploading : AsyncTest {
        public override async void run () throws GLib.Error {
            var mock = new Mock ();
            var api = mock.api ();
            FileIOStream stream;
            var file = File.new_tmp ("upload-XXXXXX.jpg", out stream);
            stream.output_stream.write ("the bytes".data);
            stream.close ();

            var uploads = new Gee.ArrayList<GooglePhotos.Uploaded> ();
            uploads.add (yield api.upload (file, "holiday.jpg", null));
            uploads.add (new GooglePhotos.Uploaded () { token = "refused", filename = "x.jpg" });
            assert_cmpstr (mock.uploaded, CompareOperator.EQ, "the bytes");
            var ids = yield api.create (uploads, null);
            assert_cmpstr (ids[0], CompareOperator.EQ, "m1");
            assert_null (ids[1]);
            assert_true (mock.seen[0].has_suffix ("Bearer token-for-photoslibrary.appendonly"));

            mock.status = 429;
            try {
                yield api.create (uploads, null);
                assert_not_reached ();
            } catch (GLib.Error e) {
                assert_true (e is GooglePhotos.Error.QUOTA);
            }

            file.delete ();
        }
    }

    private static void test_names () {
        var taken = new Gee.HashSet<string> ();
        assert_cmpstr (GooglePhotos.safe_file_name ("a.jpg", false, taken), CompareOperator.EQ, "a.jpg");
        assert_cmpstr (GooglePhotos.safe_file_name ("A.jpg", false, taken), CompareOperator.EQ, "A-2.jpg");
        assert_cmpstr (GooglePhotos.safe_file_name ("../../.bashrc", false, taken), CompareOperator.EQ, "_.._.bashrc");
        assert_cmpstr (GooglePhotos.safe_file_name ("..", false, taken), CompareOperator.EQ, "photo.jpg");
        assert_cmpstr (GooglePhotos.safe_file_name ("", true, taken), CompareOperator.EQ, "video.mp4");
    }

    private static void test_upload_record () {
        Harness.window ();
        var table = GoogleUploadTable.get_instance ();
        assert_false (table.contains ("person@example.com", "abc"));
        table.add ("person@example.com", "abc", "m1");
        assert_true (table.contains ("person@example.com", "abc"));
        assert_false (table.contains ("other@example.com", "abc"));
    }

    // Nothing is sent anywhere until the person turns it on
    private static void test_off_by_default () {
        var settings = new GLib.Settings (Config.PREFS_SCHEMA_NAME);
        assert_false (settings.get_boolean ("google-backup"));
        assert_cmpstr (settings.get_string ("google-account"), CompareOperator.EQ, "");
    }

    public static void add_tests () {
        Test.add_func ("/google/picking", () => run (new Picking ()));
        Test.add_func ("/google/uploading", () => run (new Uploading ()));
        Test.add_func ("/google/file-names", test_names);
        Test.add_func ("/google/upload-record", test_upload_record);
        Test.add_func ("/google/off-by-default", test_off_by_default);
    }
}
