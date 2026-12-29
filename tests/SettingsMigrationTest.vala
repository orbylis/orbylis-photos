/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop Project
 */

// Run with GSETTINGS_BACKEND=memory and GSETTINGS_SCHEMA_DIR set to the compiled schemas
namespace SettingsMigrationTest {
    private class Fixture {
        public GLib.Settings old_files = new GLib.Settings ("io.elementary.photos.preferences.files");
        public GLib.Settings files = new GLib.Settings ("org.orbylis.photos.preferences.files");
        public GLib.Settings root = new GLib.Settings ("org.orbylis.photos");

        public void reset () {
            old_files.reset ("import-dir");
            files.reset ("import-dir");
            root.reset ("settings-migrated");
        }
    }

    private static Fixture fixture;

    private static void setup () {
        fixture = new Fixture ();
        fixture.reset ();
    }

    // GLib also calls this when it frees a case that was not run
    private static void teardown () {
        if (fixture != null) {
            fixture.reset ();
            fixture = null;
        }
    }

    private static void test_copies_what_was_set () {
        fixture.old_files.set_string ("import-dir", "/somewhere");

        SettingsMigration.run ();

        assert_cmpstr (fixture.files.get_string ("import-dir"), CompareOperator.EQ, "/somewhere");
        assert_true (fixture.root.get_boolean ("settings-migrated"));
    }

    private static void test_leaves_defaults_unset () {
        SettingsMigration.run ();

        assert_null (fixture.files.get_user_value ("import-dir"));
    }

    private static void test_keeps_a_newer_value () {
        fixture.old_files.set_string ("import-dir", "/old");
        fixture.files.set_string ("import-dir", "/new");

        SettingsMigration.run ();

        assert_cmpstr (fixture.files.get_string ("import-dir"), CompareOperator.EQ, "/new");
    }

    private static void test_runs_once () {
        SettingsMigration.run ();
        fixture.old_files.set_string ("import-dir", "/later");

        SettingsMigration.run ();

        assert_null (fixture.files.get_user_value ("import-dir"));
    }

    public void add_tests () {
        var suite = new TestSuite ("settings-migration");
        suite.add (new TestCase ("copies-what-was-set", setup, test_copies_what_was_set, teardown));
        suite.add (new TestCase ("leaves-defaults-unset", setup, test_leaves_defaults_unset, teardown));
        suite.add (new TestCase ("keeps-a-newer-value", setup, test_keeps_a_newer_value, teardown));
        suite.add (new TestCase ("runs-once", setup, test_runs_once, teardown));
        TestSuite.get_root ().add_suite ((owned) suite);
    }
}
