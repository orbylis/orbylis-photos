/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop Project
 */

// Each suite runs in its own process (tests/meson.build), so the library's global state is brought up once per suite
int main (string[] args) {
    Harness.prepare_folders ();
    Test.init (ref args);
    // The app logs warnings in ordinary use; a critical is still a failure
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR | LogLevelFlags.LEVEL_CRITICAL);
    Harness.program = args[0];

    SettingsMigrationTest.add_tests ();
    FormatsTest.add_tests ();
    ImportTest.add_tests ();
    LibraryTest.add_tests ();
    UiTest.add_tests ();
    GoogleTest.add_tests ();

    var status = Test.run ();
    Harness.stop ();
    return status;
}
