/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop Project
 */

namespace FormatsTest {
    private struct Sample {
        public string name;
        public PhotoFileFormat format;
    }

    private static void setup () {
        Harness.start_library ();
    }

    private static DetectedPhotoInformation? detect (File file) {
        var interrogator = new PhotoFileInterrogator (file);
        try {
            interrogator.interrogate ();
        } catch (Error e) {
            error ("%s: %s", file.get_basename (), e.message);
        }

        return interrogator.get_detected_photo_information ();
    }

    private static void test_detects_what_gdk_writes () {
        var folder = Harness.folder ("written");
        Sample[] samples = {
            { "jpeg", PhotoFileFormat.JFIF }, { "png", PhotoFileFormat.PNG }, { "tiff", PhotoFileFormat.TIFF },
            { "bmp", PhotoFileFormat.BMP }
        };

        foreach (var sample in samples) {
            var file = Harness.picture (folder, "picture." + sample.name, sample.name, 0x336699ff);
            var detected = detect (file);
            assert_nonnull (detected);
            assert_cmpint (detected.file_format, CompareOperator.EQ, sample.format);
            assert_cmpint (detected.image_dim.width, CompareOperator.EQ, 64);
            assert_cmpint (detected.image_dim.height, CompareOperator.EQ, 48);
            assert_nonnull (detected.md5);

            var reader = sample.format.create_reader (file.get_path ());
            try {
                assert_cmpint (reader.unscaled_read ().width, CompareOperator.EQ, 64);
                assert_cmpint (reader.scaled_read (detected.image_dim, Dimensions (32, 24)).width,
                               CompareOperator.EQ, 32);
            } catch (Error e) {
                error ("%s", e.message);
            }
        }
    }

    // Reading a WebP gave no image, and the import then aborted the app (orbylis/os-image#29)
    private static void test_reads_webp () {
        var file = Harness.data_file ("m.webp");
        assert_cmpint (detect (file).file_format, CompareOperator.EQ, PhotoFileFormat.WEBP);

        try {
            var pixbuf = PhotoFileFormat.WEBP.create_reader (file.get_path ()).unscaled_read ();
            assert_nonnull (pixbuf);
            assert_cmpint (pixbuf.width, CompareOperator.EQ, 640);
        } catch (Error e) {
            error ("%s", e.message);
        }
    }

    // AVIF and JPEG XL come out of their decoders upright, so their orientation tag must not turn them again
    private static void test_reads_formats_that_turn_themselves () {
        Sample[] samples = { { "m.avif", PhotoFileFormat.AVIF }, { "m.jxl", PhotoFileFormat.JXL } };

        foreach (var sample in samples) {
            var file = Harness.data_file (sample.name);
            var detected = detect (file);
            assert_cmpint (detected.file_format, CompareOperator.EQ, sample.format);
            assert_cmpint (detected.image_dim.width, CompareOperator.EQ, 480);
            assert_cmpint (detected.image_dim.height, CompareOperator.EQ, 640);

            try {
                var reader = sample.format.create_reader (file.get_path ());
                assert_cmpint (reader.unscaled_read ().width, CompareOperator.EQ, 480);
                assert_cmpint (reader.read_metadata ().get_orientation (), CompareOperator.EQ, Orientation.TOP_LEFT);
            } catch (Error e) {
                error ("%s", e.message);
            }
        }
    }

    // With the Extra Codecs a HEIF is read; without them it says so instead of looking broken
    private static void test_heif () {
        var interrogator = new PhotoFileInterrogator (Harness.data_file ("m.heic"));
        try {
            interrogator.interrogate ();
            assert_cmpint (interrogator.get_detected_photo_information ().file_format, CompareOperator.EQ,
                           PhotoFileFormat.HEIF);
        } catch (Error e) {
            assert_true (e is PhotoFormatError.CODEC_MISSING);
        }
    }

    private static void test_identifies_lead_bytes () {
        uint8[] webp = "RIFF....WEBP".data;
        uint8[] bare_jxl = { 0xff, 0x0a, 0, 0 };
        uint8[] avif = { 0, 0, 0, 20, 'f', 't', 'y', 'p', 'm', 'i', 'f', '1', 0, 0, 0, 0, 'a', 'v', 'i', 'f' };
        uint8[] heic = { 0, 0, 0, 16, 'f', 't', 'y', 'p', 'h', 'e', 'i', 'c', 0, 0, 0, 0 };
        uint8[] mp4 = { 0, 0, 0, 16, 'f', 't', 'y', 'p', 'i', 's', 'o', 'm', 0, 0, 0, 0 };

        assert_cmpint (ModernSniffer.identify (webp), CompareOperator.EQ, PhotoFileFormat.WEBP);
        assert_cmpint (ModernSniffer.identify (bare_jxl), CompareOperator.EQ, PhotoFileFormat.JXL);
        assert_cmpint (ModernSniffer.identify (avif), CompareOperator.EQ, PhotoFileFormat.AVIF);
        assert_cmpint (ModernSniffer.identify (heic), CompareOperator.EQ, PhotoFileFormat.HEIF);
        assert_cmpint (ModernSniffer.identify (mp4), CompareOperator.EQ, PhotoFileFormat.UNKNOWN);
        assert_cmpint (ModernSniffer.identify ({ 1, 2 }), CompareOperator.EQ, PhotoFileFormat.UNKNOWN);
    }

    // The numbers are kept in libraries, so they never change
    private static void test_stored_numbers () {
        PhotoFileFormat[] formats = PhotoFileFormat.get_supported ();
        for (int i = 0; i < formats.length; i++) {
            assert_cmpint (formats[i].serialize (), CompareOperator.EQ, i);
            assert_cmpint (PhotoFileFormat.unserialize (i), CompareOperator.EQ, formats[i]);
        }

        assert_cmpint (PhotoFileFormat.unserialize (99), CompareOperator.EQ, PhotoFileFormat.UNKNOWN);
    }

    private static void test_extensions () {
        foreach (var format in PhotoFileFormat.get_supported ()) {
            var properties = format.get_properties ();
            var name = format.get_default_basename ("x");
            assert_cmpint (PhotoFileFormat.get_by_basename_extension (name), CompareOperator.EQ, format);
            assert_cmpstr (properties.get_user_visible_name (), CompareOperator.NE, "");
            assert_cmpint (format.get_mime_types ().length, CompareOperator.GT, 0);
            assert_cmpstr (format.get_default_mime_type (), CompareOperator.EQ, format.get_mime_types ()[0]);
            assert_true (properties.convert_file_extension (File.new_for_path ("/a/b.other")).get_path ().has_suffix (
                             "." + properties.get_default_extension ()));
        }

        assert_false (PhotoFileFormat.is_basename_supported ("notes.txt"));
        assert_false (PhotoFileFormat.WEBP.can_write ());
        assert_true (PhotoFileFormat.JFIF.can_write ());
    }

    // Files opens a picture by what it holds, whatever its name ("Unnamed Download")
    private static void test_opens_by_content () {
        var folder = Harness.folder ("nameless");
        foreach (var type in new string[] { "jpeg", "png" }) {
            var file = Harness.picture (folder, "Unnamed " + type, type, 0x336699ff);
            assert_false (PhotoFileFormat.is_file_supported (file));
            assert_true (PhotoFileFormat.is_file_openable (file));
        }

        var text = folder.get_child ("notes");
        try {
            FileUtils.set_contents (text.get_path (), "not a picture");
        } catch (Error e) {
            error ("%s", e.message);
        }

        assert_false (PhotoFileFormat.is_file_openable (text));
    }

    // An error that is only a title once showed no dialog at all
    private static void test_shows_an_error_without_details () {
        int before = Drive.answered;
        Drive.answer (Gtk.ResponseType.CLOSE);
        AppWindow.error_message ("x");
        assert_cmpint (Drive.answered, CompareOperator.EQ, before + 1);
    }

    // Saving a turned picture over a file with no extension once wrote a second file beside it
    private static void test_saves_over_a_nameless_file () {
        var folder = Harness.folder ("saved");
        var file = Harness.picture (folder, "Unnamed", "jpeg", 0x336699ff);
        DirectPhoto.init (file);
        DirectPhoto photo;
        assert_null (DirectPhoto.global.fetch (file, out photo, false));
        photo.demand_load ();
        photo.rotate (Rotation.CLOCKWISE);

        try {
            photo.export (file, Scaling.for_original (), Jpeg.Quality.HIGH, PhotoFileFormat.JFIF);
        } catch (Error e) {
            error ("%s", e.message);
        }

        assert_false (folder.get_child ("Unnamed.jpg").query_exists ());
        var turned = detect (file);
        assert_cmpint (turned.metadata.get_orientation (), CompareOperator.EQ, Orientation.RIGHT_TOP);
    }

    private static void teardown () {
    }

    public void add_tests () {
        var suite = new TestSuite ("formats");
        suite.add (new TestCase ("detects-what-gdk-writes", setup, test_detects_what_gdk_writes, teardown));
        suite.add (new TestCase ("reads-webp", setup, test_reads_webp, teardown));
        suite.add (new TestCase ("reads-formats-that-turn-themselves", setup, test_reads_formats_that_turn_themselves, teardown));
        suite.add (new TestCase ("heif", setup, test_heif, teardown));
        suite.add (new TestCase ("identifies-lead-bytes", setup, test_identifies_lead_bytes, teardown));
        suite.add (new TestCase ("stored-numbers", setup, test_stored_numbers, teardown));
        suite.add (new TestCase ("extensions", setup, test_extensions, teardown));
        suite.add (new TestCase ("opens-by-content", setup, test_opens_by_content, teardown));
        suite.add (new TestCase ("shows-an-error-without-details", setup, test_shows_an_error_without_details, teardown));
        suite.add (new TestCase ("saves-over-a-nameless-file", setup, test_saves_over_a_nameless_file, teardown));
        TestSuite.get_root ().add_suite ((owned) suite);
    }
}
