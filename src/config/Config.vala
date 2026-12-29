/*
* Copyright (c) 2011-2013 Yorba Foundation
*
* This program is free software; you can redistribute it and/or
* modify it under the terms of the GNU Lesser General Public
* License as published by the Free Software Foundation; either
* version 2.1 of the License, or (at your option) any later version.
*
* This program is distributed in the hope that it will be useful,
* but WITHOUT ANY WARRANTY; without even the implied warranty of
* MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
* General Public License for more details.
*
* You should have received a copy of the GNU General Public
* License along with this program; if not, write to the
* Free Software Foundation, Inc., 51 Franklin Street, Fifth Floor,
* Boston, MA 02110-1301 USA
*/

// The app's settings schemas
namespace Config {
    public const string ROOT_SCHEMA_NAME = "org.orbylis.photos";
    public const string PREFS_SCHEMA_NAME = ROOT_SCHEMA_NAME + ".preferences";
    public const string UI_PREFS_SCHEMA_NAME = PREFS_SCHEMA_NAME + ".ui";
    public const string SLIDESHOW_PREFS_SCHEMA_NAME = PREFS_SCHEMA_NAME + ".slideshow";
    public const string WINDOW_PREFS_SCHEMA_NAME = PREFS_SCHEMA_NAME + ".window";
    public const string FILES_PREFS_SCHEMA_NAME = PREFS_SCHEMA_NAME + ".files";
    public const string VIDEO_SCHEMA_NAME = ROOT_SCHEMA_NAME + ".video";
    public const string PRINTING_SCHEMA_NAME = ROOT_SCHEMA_NAME + ".printing";
    public const string CROP_SCHEMA_NAME = ROOT_SCHEMA_NAME + ".crop-settings";
}
