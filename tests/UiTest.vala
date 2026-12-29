/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop Project
 */

// The library window, driven through its pages, menus, tools and dialogs
namespace UiTest {
    private bool imported = false;

    private static void setup () {
        Harness.monitoring = true;
        var window = Harness.window ();
        if (imported) {
            return;
        }

        var folder = Harness.folder ("ui");
        string[] names = { "beach", "harbour", "forest", "dunes", "lake", "city" };
        for (int i = 0; i < names.length; i++) {
            var rgba = (uint32) (0x204060ffu + i * 0x1f1f0f00u);
            Harness.picture (folder, names[i] + ".png", "png", rgba, 640, 480);
        }

        Harness.photograph (folder, "morning.jpg", (uint32) 0x2080c0ffu, "2026:03:02 09:00:00");
        Harness.photograph (folder, "noon.jpg", (uint32) 0xc08020ffu, "2026:04:12 12:00:00");
        assert_cmpint (Harness.import ({ folder }).success.size, CompareOperator.EQ, 8);
        imported = true;
        window.switch_to_library_page ();
        Harness.spin (300);
    }

    private static void teardown () {
    }

    private static Page page () {
        return AppWindow.get_instance ().get_current_page ();
    }

    private static LibraryWindow window () {
        return LibraryWindow.get_app ();
    }

    private static void act (string name) {
        page ().activate_action (name);
        Harness.spin ();
    }

    private static void common (string name) {
        var action = page ().get_common_action (name);
        assert_nonnull (action);
        action.activate ();
        Harness.spin ();
    }

    private static void win (string name, Variant? target = null) {
        ((Gtk.Widget) window ()).activate_action_variant ("win." + name, target);
        Harness.spin ();
    }

    private static void select (string[] names) {
        var view = page ().get_view ();
        view.unselect_all ();
        var marker = view.start_marking ();
        foreach (var object in view.get_all ()) {
            var thumbnail = (DataView) object;
            var photo = thumbnail.source as LibraryPhoto;
            if (photo != null && photo.get_file ().get_basename () in names) {
                marker.mark (thumbnail);
            }
        }

        view.select_marked (marker);
        Harness.spin ();
    }

    // The context menu of whatever is shown, opened and shut again
    private static void context_menu () {
        var menu = page ().get_page_context_menu ();
        if (menu != null) {
            menu.popup_at (page (), 40, 40);
            Harness.spin ();
            menu.popdown ();
            Harness.spin ();
        }
    }

    private static void test_grid () {
        window ().switch_to_library_page ();
        Harness.spin (300);
        var source = page ().get_event_source ();

        // The pointer: choosing, adding to the choice, a band over several, and the wheel
        Drive.click (source, 80, 80);
        Drive.click (source, 300, 80);
        Drive.drag (source, 5, 5, 500, 400);
        assert_cmpint (page ().get_view ().get_selected_count (), CompareOperator.GT, 0);
        // A right-click selects the photo under it, and its menu is for that selection
        win (AppWindow.ACTION_SELECT_NONE);
        Harness.spin (200);
        Drive.click (source, 80, 80, 3);
        assert_cmpint (page ().get_view ().get_selected_count (), CompareOperator.EQ, 1);
        var duplicate = Drive.find ((Gtk.Widget) window (), (widget) => widget is Gtk.Label && widget.get_mapped ()
                                    && ((Gtk.Label) widget).label.replace ("_", "") == "Duplicate");
        assert_cmpint (duplicate.size, CompareOperator.EQ, 1);
        assert_true (duplicate[0].is_sensitive ());
        foreach (var menu in Drive.find ((Gtk.Widget) window (), (widget) => widget is Gtk.PopoverMenu)) {
            ((Gtk.Popover) menu).popdown ();
        }

        Harness.spin (200);
        Drive.scroll (source, 0, 1);
        Drive.scroll (source, 0, -1);

        foreach (unowned var keyval in new uint[] { Gdk.Key.Right, Gdk.Key.Down, Gdk.Key.Left, Gdk.Key.Up,
                                                    Gdk.Key.Home, Gdk.Key.End, Gdk.Key.Page_Down,
                                                    Gdk.Key.Page_Up, Gdk.Key.Escape }) {
            Drive.key (page (), keyval);
            Drive.key (page (), keyval, Gdk.ModifierType.SHIFT_MASK);
        }

        win (AppWindow.ACTION_SELECT_ALL);
        assert_cmpint (page ().get_view ().get_selected_count (), CompareOperator.EQ,
                       page ().get_view ().get_count ());
        context_menu ();
        win (AppWindow.ACTION_SELECT_NONE);
        assert_cmpint (page ().get_view ().get_selected_count (), CompareOperator.EQ, 0);
        context_menu ();

        act ("IncreaseSize");
        act ("DecreaseSize");
        foreach (unowned var name in new string[] { "ViewTitle", "ViewComment", "ViewTags" }) {
            var toggle = (ToggleAction) page ().get_action (name);
            toggle.active = !toggle.active;
            Harness.spin ();
            toggle.active = !toggle.active;
        }

        foreach (unowned var name in new string[] { "SortByTitle", "SortByExposureDate", "SortByTimestamp" }) {
            ((RadioAction) page ().get_action (name)).active = true;
            Harness.spin ();
        }

        ((RadioAction) page ().get_action ("SortAscending")).active = true;
        ((RadioAction) page ().get_action ("SortDescending")).active = true;
        Harness.spin ();
    }

    private static void test_grid_actions () {
        window ().switch_to_library_page ();
        Harness.spin (200);
        select ({ "beach.png", "harbour.png" });
        var beach = Harness.photo ("beach.png");

        act ("RotateClockwise");
        assert_cmpint (beach.get_dimensions ().width, CompareOperator.EQ, 480);
        act ("RotateCounterclockwise");
        act ("FlipHorizontally");
        act ("FlipVertically");
        act ("Enhance");
        Harness.spin (300);
        select ({ "beach.png" });
        act ("CopyColorAdjustments");
        select ({ "lake.png" });
        act ("PasteColorAdjustments");
        Harness.spin (300);
        select ({ "beach.png", "lake.png" });
        act ("Flag");
        assert_true (beach.is_flagged ());
        act ("Flag");
        act ("CopyImages");

        Drive.answer (Gtk.ResponseType.YES);
        act ("Revert");
        Harness.spin (400);

        select ({ "city.png" });
        uint before = LibraryPhoto.global.get_count ();
        act ("Duplicate");
        Harness.spin (500);
        assert_cmpuint (LibraryPhoto.global.get_count (), CompareOperator.EQ, before + 1);

        select ({ "dunes.png", "forest.png" });
        uint events = Event.global.get_count ();
        act ("NewEvent");
        Harness.spin (300);
        assert_cmpuint (Event.global.get_count (), CompareOperator.GE, events);

        // Each undo and redo in turn, by name so that one which leads back to itself is seen
        var commands = AppWindow.get_command_manager ();
        for (int i = 0; i < 20 && commands.can_undo (); i++) {
            message ("undo %s", commands.get_undo_command ().get_type ().name ());
            commands.undo ();
            Harness.spin (100);
        }

        // Undoing recorded nothing new, or there would be nothing left to redo
        assert_true (commands.can_redo ());
        for (int i = 0; i < 20 && commands.can_redo (); i++) {
            message ("redo %s", commands.get_redo_command ().get_type ().name ());
            commands.redo ();
            Harness.spin (100);
        }
    }

    private static void test_dialogs () {
        window ().switch_to_library_page ();
        Harness.spin (200);
        select ({ "harbour.png", "morning.jpg" });

        Drive.answer (Gtk.ResponseType.OK);
        act ("AdjustDateTime");
        Drive.answer (Gtk.ResponseType.CANCEL);
        act ("AdjustDateTime");
        select ({ "harbour.png" });
        Drive.answer (Gtk.ResponseType.CANCEL);
        act ("AdjustDateTime");

        Drive.answer (Gtk.ResponseType.CANCEL);
        act ("Export");
        act ("RemoveFromLibrary");

        Drive.answer (Gtk.ResponseType.CANCEL);
        common ("CommonNewSearch");
        Harness.spin (400);
        common ("CommonPreferences");
        var preferences = Drive.open_dialog ();
        assert_nonnull (preferences);
        Drive.press (preferences, "Close");
        assert_null (Drive.open_dialog ());

        Drive.answer (Gtk.ResponseType.CANCEL);
        common ("CommonJumpToEvent");
        common ("CommonDisplaySearchbar");
        common ("CommonDisplayMetadataSidebar");
        common ("CommonDisplayMetadataSidebar");
        common ("CommonSortEventsAscending");
        common ("CommonSortEventsDescending");
        Harness.spin (300);
        assert_cmpint (Drive.answered, CompareOperator.GT, 2);
    }

    private static void test_pages () {
        window ().switch_to_event_directory ();
        Harness.spin (300);
        var source = page ().get_event_source ();
        Drive.click (source, 80, 80);
        Drive.click (source, 250, 80, 1, 1);
        win (AppWindow.ACTION_SELECT_ALL);
        context_menu ();
        act ("Merge");
        Harness.spin (300);
        AppWindow.get_command_manager ().undo ();
        Harness.spin (300);
        win (AppWindow.ACTION_SELECT_NONE);
        Drive.click (source, 80, 80, 1, 2);
        Harness.spin (300);

        var event = Harness.photo ("morning.jpg").get_event ();
        window ().switch_to_event (event);
        Harness.spin (300);
        win (AppWindow.ACTION_SELECT_ALL);
        context_menu ();
        act ("MakePrimary");
        Drive.answer (Gtk.ResponseType.CANCEL);
        act ("Rename");

        var tag = Tag.for_path ("Holiday");
        var sources = new Gee.ArrayList<MediaSource> ();
        sources.add (Harness.photo ("lake.png"));
        tag.attach_many (sources);
        Harness.spin (300);
        window ().switch_to_tag (tag);
        Harness.spin (300);
        win (AppWindow.ACTION_SELECT_ALL);
        context_menu ();
        act ("RemoveTagFromPhotos");
        AppWindow.get_command_manager ().undo ();
        Harness.spin (300);
        window ().rename_tag_in_sidebar (tag);
        window ().rename_event_in_sidebar (event);
        Harness.spin (200);

        var conditions = new Gee.ArrayList<SearchCondition> ();
        conditions.add (new SearchConditionText (SearchCondition.SearchType.ANY_TEXT, "beach",
                                                 SearchConditionText.Context.CONTAINS));
        var search = SavedSearchTable.get_instance ().create ("Beaches", SearchOperator.ALL, conditions);
        Harness.spin (300);
        window ().switch_to_saved_search (search);
        Harness.spin (300);
        context_menu ();
        window ().rename_search_in_sidebar (search);
        Harness.spin (200);
        // Typing ends when the focus goes elsewhere, as it does before a menu can be used
        page ().get_event_source ().grab_focus ();
        Harness.spin (200);
        SavedSearchTable.get_instance ().remove (search);
    }

    private static void test_trash () {
        window ().switch_to_library_page ();
        Harness.spin (200);
        select ({ "city.png", "noon.jpg" });
        act ("MoveToTrash");
        Harness.spin (300);

        var trash = window ();
        var toplevel = (Gtk.Widget) trash;
        var tree = Drive.find (toplevel, (widget) => widget is Sidebar.Tree);
        assert_cmpint (tree.size, CompareOperator.EQ, 1);

        // Back again: trashed photos come back with undo
        assert_true (AppWindow.get_command_manager ().undo ());
        Harness.spin (300);
        assert_false (Harness.photo ("noon.jpg").is_trashed ());
    }

    private static void test_photo_page () {
        window ().switch_to_library_page ();
        Harness.spin (200);
        select ({ "beach.png" });
        Drive.key (page (), Gdk.Key.Return);
        if (!(page () is LibraryPhotoPage)) {
            window ().switch_to_photo_page (window ().get_current_page () as CollectionPage,
                                            Harness.photo ("beach.png"));
        }

        Harness.spin (500);
        assert_true (page () is LibraryPhotoPage);
        var source = page ().get_event_source ();

        act ("NextPhoto");
        act ("PrevPhoto");
        Drive.key (page (), Gdk.Key.Right);
        Drive.key (page (), Gdk.Key.Left);
        act ("IncreaseSize");
        act ("IncreaseSize");
        Drive.drag (source, 300, 200, 200, 150);
        Drive.scroll (source, 0, 1);
        Drive.scroll (source, 0, -1);
        act ("DecreaseSize");
        act ("ZoomFit");
        Drive.click (source, 200, 200, 3);
        Drive.click (source, 200, 200, 1, 1);
        context_menu ();

        act ("RotateClockwise");
        act ("RotateCounterclockwise");
        act ("FlipHorizontally");
        act ("FlipVertically");
        act ("Enhance");
        Harness.spin (300);
        act ("CopyColorAdjustments");
        act ("PasteColorAdjustments");
        act ("Flag");
        act ("Flag");
        act ("CopyImage");
        act ("CopyMetadata");
        Drive.answer (Gtk.ResponseType.YES);
        act ("Revert");
        Harness.spin (400);
        Drive.answer (Gtk.ResponseType.CANCEL);
        act ("AdjustDateTime");
        Drive.answer (Gtk.ResponseType.CANCEL);
        act ("Export");
        foreach (unowned var name in new string[] { "RawDeveloperShotwell", "RawDeveloperCamera" }) {
            var action = page ().get_action (name);
            if (action != null && action.sensitive) {
                action.activate ();
                Harness.spin ();
            }
        }
    }

    // Opens a tool, works it with the pointer and keys, and ends with this button
    private static void tool (string action, string button) {
        act (action);
        Harness.spin (500);
        var source = page ().get_event_source ();
        double width = source.get_width ();
        double height = source.get_height ();

        // The corners, the sides and the middle of what is shown
        double[] xs = { width * 0.2, width * 0.5, width * 0.8 };
        double[] ys = { height * 0.2, height * 0.5, height * 0.8 };
        foreach (var x in xs) {
            foreach (var y in ys) {
                Drive.drag (source, x, y, x + 20, y + 15);
            }
        }

        Drive.scroll (source, 0, 1);
        Drive.key (page (), Gdk.Key.Control_L);
        Drive.press ((Gtk.Widget) window (), button);
        Harness.spin (500);
    }

    private static void test_tools () {
        window ().switch_to_library_page ();
        Harness.spin (200);
        window ().switch_to_photo_page (page () as CollectionPage, Harness.photo ("lake.png"));
        Harness.spin (500);
        var photo = Harness.photo ("lake.png");

        tool ("Crop", "Cancel");
        tool ("Crop", "Crop");
        assert_true (photo.has_crop ());
        tool ("Straighten", "Cancel");

        act ("Straighten");
        Harness.spin (300);
        foreach (var scale in Drive.find ((Gtk.Widget) window (), (w) => w is Gtk.Scale && w.get_mapped ())) {
            ((Gtk.Range) scale).set_value (((Gtk.Range) scale).adjustment.upper / 3);
        }

        Harness.spin (300);
        Drive.press ((Gtk.Widget) window (), "Straighten");
        Harness.spin (500);

        tool ("RedEye", "Apply");
        // Applying leaves the tool open for the other eye
        Drive.press ((Gtk.Widget) window (), "Close");
        Harness.spin (300);

        act ("Adjust");
        Harness.spin (600);
        foreach (var scale in Drive.find ((Gtk.Widget) window (), (w) => w is Gtk.Scale && w.get_mapped ())) {
            var range = (Gtk.Range) scale;
            range.set_value ((range.adjustment.upper + range.adjustment.value) / 2);
            Harness.spin (100);
        }

        Harness.spin (600);
        Drive.press ((Gtk.Widget) window (), "Reset");
        foreach (var scale in Drive.find ((Gtk.Widget) window (), (w) => w is Gtk.Scale && w.get_mapped ())) {
            var range = (Gtk.Range) scale;
            range.set_value ((range.adjustment.lower + range.adjustment.value) / 2);
            Harness.spin (100);
        }

        Harness.spin (600);
        Drive.press ((Gtk.Widget) window (), "Apply");
        Harness.spin (500);
        assert_true (photo.has_color_adjustments ());
        tool ("Adjust", "Cancel");

        // Escape closes a tool too
        act ("Crop");
        Harness.spin (300);
        Drive.key (page (), Gdk.Key.Escape);
        Harness.spin (300);
    }

    private static void test_fullscreen_and_slideshow () {
        window ().switch_to_library_page ();
        Harness.spin (200);
        select ({ "beach.png" });
        win (AppWindow.ACTION_FULLSCREEN);
        Harness.spin (1000);
        var full = AppWindow.get_fullscreen ();
        if (full != null) {
            full.close ();
            Harness.spin (500);
        }

        act ("Slideshow");
        Harness.spin (1500);
        full = AppWindow.get_fullscreen ();
        assert_nonnull (full);
        var shown = full.get_current_page ();
        foreach (unowned var keyval in new uint[] { Gdk.Key.Right, Gdk.Key.Left, Gdk.Key.space, Gdk.Key.space }) {
            Drive.key (shown, keyval);
            Harness.spin (300);
        }

        foreach (var button in Drive.find ((Gtk.Widget) full, (w) => w is Gtk.ToggleButton && w.get_mapped ())) {
            ((Gtk.ToggleButton) button).active = true;
            Harness.spin (200);
            ((Gtk.ToggleButton) button).active = false;
            Harness.spin (200);
        }

        // Every transition, run by moving to the next picture
        var settings = new GLib.Settings (Config.SLIDESHOW_PREFS_SCHEMA_NAME);
        foreach (var id in TransitionEffectsManager.get_instance ().get_effect_ids ()) {
            settings.set_string ("transition-effect-id", id);
            settings.set_double ("delay", 1.0);
            Drive.key (shown, Gdk.Key.Right);
            Harness.spin (900);
        }

        Harness.spin (1500);
        full.close ();
        Harness.spin (500);
        assert_null (AppWindow.get_fullscreen ());
    }

    public void add_tests () {
        var suite = new TestSuite ("ui");
        suite.add (new TestCase ("grid", setup, test_grid, teardown));
        suite.add (new TestCase ("grid-actions", setup, test_grid_actions, teardown));
        suite.add (new TestCase ("dialogs", setup, test_dialogs, teardown));
        suite.add (new TestCase ("pages", setup, test_pages, teardown));
        suite.add (new TestCase ("trash", setup, test_trash, teardown));
        suite.add (new TestCase ("photo-page", setup, test_photo_page, teardown));
        suite.add (new TestCase ("tools", setup, test_tools, teardown));
        suite.add (new TestCase ("fullscreen-and-slideshow", setup, test_fullscreen_and_slideshow, teardown));
        TestSuite.get_root ().add_suite ((owned) suite);
    }
}
