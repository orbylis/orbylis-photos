/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2027 Orbylis Desktop Project
 */

// What has been uploaded to each Google account, by content, so that nothing goes twice. A new table needs no new
// schema version: see DatabaseTable.SCHEMA_VERSION.
public class GoogleUploadTable : DatabaseTable {
    private static GoogleUploadTable instance = null;

    private GoogleUploadTable () {
        var stmt = create_stmt ("CREATE TABLE IF NOT EXISTS GoogleUploadTable ("
                                + "account TEXT NOT NULL, "
                                + "content TEXT NOT NULL, "
                                + "media_id TEXT NOT NULL, "
                                + "PRIMARY KEY (account, content)"
                                + ")");
        var res = stmt.step ();
        if (res != Sqlite.DONE) {
            fatal ("GoogleUploadTable constructor", res);
        }

        set_table_name ("GoogleUploadTable");
    }

    public static GoogleUploadTable get_instance () {
        if (instance == null) {
            instance = new GoogleUploadTable ();
        }

        return instance;
    }

    public bool contains (string account, string content) {
        var stmt = create_stmt ("SELECT 1 FROM GoogleUploadTable WHERE account=? AND content=?");
        stmt.bind_text (1, account);
        stmt.bind_text (2, content);
        return stmt.step () == Sqlite.ROW;
    }

    public void add (string account, string content, string media_id) {
        var stmt = create_stmt ("INSERT OR REPLACE INTO GoogleUploadTable (account, content, media_id) VALUES (?, ?, ?)");
        stmt.bind_text (1, account);
        stmt.bind_text (2, content);
        stmt.bind_text (3, media_id);
        var res = stmt.step ();
        if (res != Sqlite.DONE) {
            warning ("GoogleUploadTable add", res);
        }
    }
}
