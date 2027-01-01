/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2027 Orbylis Desktop Project
 */

// The Google accounts of Online Accounts, over D-Bus
namespace GooglePhotos {
    private const string GOA = "org.gnome.OnlineAccounts";
    private const string SCOPES = "org.orbylis.OnlineAccounts.Scopes";

    public class Account : Object, Tokens {
        public string path;
        public string identity;
        // Whether a missing permission may be asked for, which shows windows. The backup only asks when turned on.
        public bool interactive = true;

        private DBusConnection connection;

        private Account (DBusConnection connection, string path, string identity) {
            this.connection = connection;
            this.path = path;
            this.identity = identity;
        }

        public static async Gee.List<Account> all (Cancellable? cancellable) throws GLib.Error {
            var connection = yield Bus.get (BusType.SESSION, cancellable);
            var reply = yield connection.call (GOA, "/org/gnome/OnlineAccounts", "org.freedesktop.DBus.ObjectManager",
                                               "GetManagedObjects", null, new VariantType ("(a{oa{sa{sv}}})"),
                                               DBusCallFlags.NONE, -1, cancellable);
            var accounts = new Gee.ArrayList<Account> ();
            var objects = reply.get_child_value (0);
            for (size_t i = 0; i < objects.n_children (); i++) {
                var entry = objects.get_child_value (i);
                var interfaces = entry.get_child_value (1);
                var account = interfaces.lookup_value (GOA + ".Account", new VariantType ("a{sv}"));
                if (account == null) {
                    continue;
                }

                var type = account.lookup_value ("ProviderType", VariantType.STRING);
                var identity = account.lookup_value ("PresentationIdentity", VariantType.STRING);
                if (type != null && type.get_string () == "google" && identity != null) {
                    accounts.add (new Account (connection, entry.get_child_value (0).get_string (),
                                               identity.get_string ()));
                }
            }

            return accounts;
        }

        public async string get_token (string scope, Cancellable? cancellable) throws GLib.Error {
            try {
                return yield access_token (scope, cancellable);
            } catch (GLib.Error e) {
                if (!interactive || !is_error (e, "ScopeMissing")) {
                    throw e;
                }
            }

            // Online Accounts says why in a window of its own, and waits for the person
            yield call ("RequestScopes", new Variant ("(^as)", new string[] { scope }), null, int.MAX, cancellable);
            return yield access_token (scope, cancellable);
        }

        private async string access_token (string scope, Cancellable? cancellable) throws GLib.Error {
            var reply = yield call ("GetAccessToken", new Variant ("(^as)", new string[] { scope }),
                                    new VariantType ("(si)"), 60000, cancellable);
            return reply.get_child_value (0).get_string ();
        }

        private async Variant call (string method, Variant parameters, VariantType? reply, int timeout,
                                    Cancellable? cancellable) throws GLib.Error {
            return yield connection.call (GOA, path, SCOPES, method, parameters, reply, DBusCallFlags.NONE,
                                          timeout, cancellable);
        }

        private static bool is_error (GLib.Error error, string name) {
            return DBusError.get_remote_error (error) == "org.orbylis.OnlineAccounts.Error." + name;
        }

        // The person said no
        public static bool was_declined (GLib.Error error) {
            return error is IOError.CANCELLED || is_error (error, "Declined");
        }

        public static bool is_missing (GLib.Error error) {
            return is_error (error, "ScopeMissing");
        }

        // What to tell the person
        public static string describe (GLib.Error error) {
            var copy = error.copy ();
            var remote = DBusError.get_remote_error (copy);
            if (remote == "org.freedesktop.DBus.Error.UnknownMethod"
                || remote == "org.freedesktop.DBus.Error.UnknownInterface") {
                return _("This version of Online Accounts cannot connect to Google Photos. Update your system.");
            }

            DBusError.strip_remote_error (copy);
            return copy.message;
        }
    }
}
