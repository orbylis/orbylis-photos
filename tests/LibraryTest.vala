/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop Project
 */

// Events, tags, edits, searches and export, on a small library behind the real window
namespace LibraryTest {
    private bool imported = false;

    private static void setup () {
        Harness.window ();
        if (imported) {
            return;
        }

        var folder = Harness.folder ("library");
        Harness.photograph (folder, "beach.jpg", (uint32) 0x2080c0ffu, "2026:03:02 09:00:00");
        Harness.photograph (folder, "harbour.jpg", (uint32) 0xc08020ffu, "2026:03:02 10:00:00");
        Harness.photograph (folder, "forest.jpg", (uint32) 0x208040ffu, "2026:04:12 12:00:00");
        assert_cmpint (Harness.import ({ folder }).success.size, CompareOperator.EQ, 3);
        imported = true;
    }

    private static void teardown () {
    }

    private static CommandManager commands () {
        return AppWindow.get_command_manager ();
    }

    private static void run (Command command) {
        commands ().execute (command);
        Harness.spin ();
    }

    private static void undo () {
        assert_true (commands ().undo ());
        Harness.spin ();
    }

    private static void redo () {
        assert_true (commands ().redo ());
        Harness.spin ();
    }

    private static void test_events () {
        var march = Harness.photo ("beach.jpg").get_event ();
        var april = Harness.photo ("forest.jpg").get_event ();
        assert_nonnull (march);
        assert_true (march == Harness.photo ("harbour.jpg").get_event ());
        assert_true (march != april);

        run (new RenameEventCommand (march, "Seaside"));
        assert_cmpstr (march.get_name (), CompareOperator.EQ, "Seaside");
        undo ();
        assert_cmpstr (march.get_name (), CompareOperator.NE, "Seaside");
        redo ();

        var views = new Gee.ArrayList<DataView> ();
        views.add (new ThumbnailView (march));
        views.add (new ThumbnailView (april));
        run (new MergeEventsCommand (views));
        assert_true (Harness.photo ("forest.jpg").get_event () == Harness.photo ("beach.jpg").get_event ());
        undo ();
        assert_true (Harness.photo ("forest.jpg").get_event () != Harness.photo ("beach.jpg").get_event ());
    }

    private static void test_tags () {
        var sources = new Gee.ArrayList<MediaSource> ();
        sources.add (Harness.photo ("beach.jpg"));
        sources.add (Harness.photo ("harbour.jpg"));

        run (new AddTagsCommand ({ "holiday" }, sources));
        var tag = Tag.for_path ("holiday");
        assert_cmpint (tag.get_sources_count (), CompareOperator.EQ, 2);
        undo ();
        assert_null (Tag.global.fetch_for_source (Harness.photo ("beach.jpg")));
        redo ();

        tag = Tag.for_path ("holiday");
        run (new RenameTagCommand (tag, "vacation"));
        assert_cmpstr (tag.get_name (), CompareOperator.EQ, "vacation");
        run (new DeleteTagCommand (tag));
        assert_null (Tag.global.fetch_for_source (Harness.photo ("beach.jpg")));
        undo ();
        assert_cmpint (Tag.global.fetch_for_source (Harness.photo ("beach.jpg")).size, CompareOperator.EQ, 1);
    }

    private static void test_edits () {
        var photo = Harness.photo ("beach.jpg");
        var size = photo.get_dimensions ();
        assert_cmpint (size.width, CompareOperator.EQ, 64);

        run (new RotateSingleCommand (photo, Rotation.CLOCKWISE, "Rotate", ""));
        assert_cmpint (photo.get_dimensions ().width, CompareOperator.EQ, 48);
        undo ();
        assert_cmpint (photo.get_dimensions ().width, CompareOperator.EQ, 64);

        run (new CropCommand (photo, Box (8, 8, 40, 32), "Crop", ""));
        assert_cmpint (photo.get_dimensions ().width, CompareOperator.EQ, Box (8, 8, 40, 32).get_width ());
        assert_cmpint (photo.get_dimensions ().height, CompareOperator.EQ, Box (8, 8, 40, 32).get_height ());

        run (new StraightenCommand (photo, 3.0, Box (4, 4, 28, 20), "Straighten", ""));
        double theta;
        assert_true (photo.get_straighten (out theta));
        assert_cmpfloat (theta, CompareOperator.EQ, 3.0);

        run (new EnhanceSingleCommand (photo));
        assert_true (photo.is_enhanced ());

        var bundle = new PixelTransformationBundle ();
        bundle.set (new ExpansionTransformation.from_extrema (10, 240));
        bundle.set (new ShadowDetailTransformation (4.0f));
        bundle.set (new HighlightDetailTransformation (-4.0f));
        bundle.set (new TemperatureTransformation (6.0f));
        bundle.set (new TintTransformation (-6.0f));
        bundle.set (new SaturationTransformation (-16.0f));
        bundle.set (new ExposureTransformation (8.0f));
        run (new AdjustColorsSingleCommand (photo, bundle, "Adjust", ""));
        assert_true (photo.has_color_adjustments ());
        try {
            assert_nonnull (photo.get_pixbuf (Scaling.for_original ()));
        } catch (Error e) {
            error ("%s", e.message);
        }

        run (new RevertSingleCommand (photo));
        assert_false (photo.has_transformations ());
        undo ();
        assert_true (photo.has_color_adjustments ());
        run (new RevertSingleCommand (photo));
    }

    private static void test_titles_and_comments () {
        var photo = Harness.photo ("harbour.jpg");

        run (new EditTitleCommand (photo, "The harbour"));
        assert_cmpstr (photo.get_title (), CompareOperator.EQ, "The harbour");
        run (new EditCommentCommand (photo, "Low tide"));
        assert_cmpstr (photo.get_comment (), CompareOperator.EQ, "Low tide");
        undo ();
        undo ();
        assert_null (photo.get_title ());
    }

    private static void test_saved_search () {
        var conditions = new Gee.ArrayList<SearchCondition> ();
        conditions.add (new SearchConditionText (SearchCondition.SearchType.FILE_NAME, "harbour",
                                                 SearchConditionText.Context.CONTAINS));

        var search = SavedSearchTable.get_instance ().create ("Harbours", SearchOperator.ALL, conditions);
        Harness.spin (200);

        assert_true (search.predicate (Harness.photo ("harbour.jpg")));
        assert_false (search.predicate (Harness.photo ("forest.jpg")));
        assert_true (search.rename ("Ports"));
        assert_cmpstr (search.get_name (), CompareOperator.EQ, "Ports");
        SavedSearchTable.get_instance ().remove (search);
    }

    private static void test_export () {
        var photo = Harness.photo ("forest.jpg");
        var out_folder = Harness.folder ("exported");
        run (new CropCommand (photo, Box (0, 0, 32, 24), "Crop", ""));

        var file = out_folder.get_child ("cropped.png");
        try {
            photo.export (file, Scaling.for_original (), Jpeg.Quality.HIGH, PhotoFileFormat.PNG);
            var written = new Gdk.Pixbuf.from_file (file.get_path ());
            assert_cmpint (written.width, CompareOperator.EQ, Box (0, 0, 32, 24).get_width ());
            assert_cmpint (written.height, CompareOperator.EQ, Box (0, 0, 32, 24).get_height ());
        } catch (Error e) {
            error ("%s", e.message);
        }

        var sources = new Gee.ArrayList<MediaSource> ();
        sources.add (photo);
        sources.add (Harness.photo ("beach.jpg"));
        var exporter = new Exporter (sources, Harness.folder ("batch"), Scaling.for_original (),
                                     ExportFormatParameters.current ());
        var loop = new MainLoop ();
        exporter.export ((e, cancelled) => loop.quit (), (e, f, remaining, err) => {
            error ("%s", err.message);
        }, (e, f) => Exporter.Overwrite.REPLACE_ALL, null, null);
        loop.run ();

        assert_true (Harness.folder_has ("batch", "forest.jpg"));
        assert_true (Harness.folder_has ("batch", "beach.jpg"));
        undo ();
    }

    // What the system's actions are given: an edited photo as it looks now, anything else as it is
    private static void test_contract_files () {
        var photo = Harness.photo ("forest.jpg");
        try {
            var original = photo.get_file ();
            assert_true (Page.contract_file (photo).equal (original));
            run (new RotateSingleCommand (photo, Rotation.CLOCKWISE, "Rotate", "Rotating"));
            var sent = Page.contract_file (photo);
            assert_false (sent.equal (original));
            // The copy says how it is turned in its orientation tag
            var pixbuf = new Gdk.Pixbuf.from_file (sent.get_path ()).apply_embedded_orientation ();
            assert_cmpint (pixbuf.width, CompareOperator.EQ, photo.get_dimensions ().width);
            assert_cmpint (pixbuf.height, CompareOperator.EQ, photo.get_dimensions ().height);
            undo ();
        } catch (Error e) {
            error ("%s", e.message);
        }
    }

    public void add_tests () {
        var suite = new TestSuite ("library");
        suite.add (new TestCase ("events", setup, test_events, teardown));
        suite.add (new TestCase ("tags", setup, test_tags, teardown));
        suite.add (new TestCase ("edits", setup, test_edits, teardown));
        suite.add (new TestCase ("titles-and-comments", setup, test_titles_and_comments, teardown));
        suite.add (new TestCase ("saved-search", setup, test_saved_search, teardown));
        suite.add (new TestCase ("export", setup, test_export, teardown));
        suite.add (new TestCase ("contract-files", setup, test_contract_files, teardown));
        TestSuite.get_root ().add_suite ((owned) suite);
    }
}
