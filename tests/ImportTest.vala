/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop Project
 */

namespace ImportTest {
    private static void setup () {
        Harness.start_library ();
    }

    private static void test_imports_a_folder () {
        var folder = Harness.folder ("import");
        Harness.picture (folder, "red.jpeg", "jpeg", (uint32) 0xff0000ffu);
        Harness.picture (folder, "green.png", "png", (uint32) 0x00ff00ffu);
        Harness.copy (Harness.data_file ("m.webp"), folder.get_child ("m.webp"));
        Harness.copy (Harness.data_file ("m.avif"), folder.get_child ("m.avif"));
        try {
            FileUtils.set_contents (folder.get_child ("notes.txt").get_path (), "not a picture");
            FileUtils.set_contents (folder.get_child ("broken.jpg").get_path (), "not a picture either");
        } catch (Error e) {
            error ("%s", e.message);
        }

        var manifest = Harness.import ({ folder });

        assert_cmpint (manifest.success.size, CompareOperator.EQ, 4);
        assert_cmpint (manifest.all.size, CompareOperator.GE, 5);
        assert_cmpint (LibraryPhoto.global.get_count (), CompareOperator.EQ, 4);
        assert_cmpint (Harness.photo ("red.jpeg").get_file_format (), CompareOperator.EQ, PhotoFileFormat.JFIF);
        assert_cmpint (Harness.photo ("m.webp").get_file_format (), CompareOperator.EQ, PhotoFileFormat.WEBP);
        // The same picture in both, upright in each
        assert_cmpint (Harness.photo ("m.webp").get_dimensions ().width, CompareOperator.EQ, 480);
        assert_cmpint (Harness.photo ("m.avif").get_dimensions ().width, CompareOperator.EQ, 480);

        try {
            assert_cmpint (Harness.photo ("m.webp").get_pixbuf (Scaling.for_original ()).width, CompareOperator.EQ, 480);
        } catch (Error e) {
            error ("%s", e.message);
        }
    }

    private static void test_does_not_import_twice () {
        var folder = Harness.folder ("twice");
        Harness.picture (folder, "blue.png", "png", (uint32) 0x0000ffffu);
        assert_cmpint (Harness.import ({ folder }).success.size, CompareOperator.EQ, 1);
        var count = LibraryPhoto.global.get_count ();

        var manifest = Harness.import ({ folder });

        assert_cmpint (manifest.success.size, CompareOperator.EQ, 0);
        assert_cmpint (manifest.already_imported.size, CompareOperator.EQ, 1);
        assert_cmpint (LibraryPhoto.global.get_count (), CompareOperator.EQ, count);
    }

    private static void teardown () {
    }

    public void add_tests () {
        var suite = new TestSuite ("import");
        suite.add (new TestCase ("imports-a-folder", setup, test_imports_a_folder, teardown));
        suite.add (new TestCase ("does-not-import-twice", setup, test_does_not_import_twice, teardown));
        TestSuite.get_root ().add_suite ((owned) suite);
    }
}
