/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Orbylis Desktop Project
 */

// WebP, HEIF, AVIF and JPEG XL: formats the Platform's image loaders (glycin) read. Photos reads them and never writes
// them; edits are kept in the library and exported to another format.

public class ModernFileFormatProperties : PhotoFileFormatProperties {
    private PhotoFileFormat format;
    private string name;
    private string[] extensions;
    private string[] mime_types;

    public ModernFileFormatProperties (PhotoFileFormat format, string name, string[] extensions, string[] mime_types) {
        this.format = format;
        this.name = name;
        this.extensions = extensions;
        this.mime_types = mime_types;
    }

    public override PhotoFileFormat get_file_format () {
        return format;
    }

    public override PhotoFileFormatFlags get_flags () {
        return PhotoFileFormatFlags.NONE;
    }

    public override string get_user_visible_name () {
        return name;
    }

    public override string get_default_extension () {
        return extensions[0];
    }

    public override string[] get_known_extensions () {
        return extensions;
    }

    public override string get_default_mime_type () {
        return mime_types[0];
    }

    public override string[] get_mime_types () {
        return mime_types;
    }
}

public class ModernReader : GdkReader {
    public ModernReader (string filepath, PhotoFileFormat format) {
        base (filepath, format);
    }

    public override PhotoMetadata read_metadata () throws Error {
        var metadata = base.read_metadata ();
        if (get_file_format ().decoder_applies_orientation ()) {
            metadata.set_orientation (Orientation.TOP_LEFT);
        }

        return metadata;
    }
}

public class ModernSniffer : GdkSniffer {
    private PhotoFileFormat format;

    public ModernSniffer (File file, PhotoFileSniffer.Options options, PhotoFileFormat format) {
        base (file, options);
        this.format = format;
    }

    public override DetectedPhotoInformation? sniff () throws Error {
        var lead = new uint8[64];
        size_t length;
        file.read (null).read_all (lead, out length, null);
        if (identify (lead[0:length]) != format) {
            return null;
        }

        var detected = base.sniff ();
        if (load_error != null && load_error.message.contains ("NoMatchingDecoderInstalled")) {
            throw new PhotoFormatError.CODEC_MISSING ("No codec for %s: %s", file.get_path (), load_error.message);
        }

        if (detected == null || detected.file_format != format) {
            return null;
        }

        if (detected.metadata != null && format.decoder_applies_orientation ()) {
            detected.metadata.set_orientation (Orientation.TOP_LEFT);
        }

        return detected;
    }

    private static bool has_bytes (uint8[] data, int offset, string bytes) {
        if (data.length < offset + bytes.length) {
            return false;
        }

        for (int i = 0; i < bytes.length; i++) {
            if (data[offset + i] != (uint8) bytes[i]) {
                return false;
            }
        }

        return true;
    }

    // What a file's first bytes say it is, or UNKNOWN for any other format
    public static PhotoFileFormat identify (uint8[] lead) {
        if (has_bytes (lead, 0, "RIFF") && has_bytes (lead, 8, "WEBP")) {
            return PhotoFileFormat.WEBP;
        }

        // JPEG XL: a bare codestream, or one in its container
        if ((lead.length >= 2 && lead[0] == 0xff && lead[1] == 0x0a) || has_bytes (lead, 4, "JXL ")) {
            return PhotoFileFormat.JXL;
        }

        // The ISO media file format: the major brand, then a minor version, then the compatible brands
        if (!has_bytes (lead, 4, "ftyp")) {
            return PhotoFileFormat.UNKNOWN;
        }

        int box_size = (int) int.min (lead.length, (lead[0] << 24) | (lead[1] << 16) | (lead[2] << 8) | lead[3]);
        bool heif = false;
        for (int offset = 8; offset + 4 <= box_size; offset += 4) {
            if (offset == 12) {
                continue;
            }

            if (has_bytes (lead, offset, "avif") || has_bytes (lead, offset, "avis")) {
                return PhotoFileFormat.AVIF;
            }

            foreach (unowned var brand in new string[] { "heic", "heix", "heim", "heis", "hevc", "hevx", "mif1", "msf1" }) {
                heif = heif || has_bytes (lead, offset, brand);
            }
        }

        return heif ? PhotoFileFormat.HEIF : PhotoFileFormat.UNKNOWN;
    }
}

public class ModernFileFormatDriver : PhotoFileFormatDriver {
    private static ModernFileFormatDriver webp;
    private static ModernFileFormatDriver heif;
    private static ModernFileFormatDriver avif;
    private static ModernFileFormatDriver jxl;

    private PhotoFileFormat format;
    private ModernFileFormatProperties properties;

    private ModernFileFormatDriver (ModernFileFormatProperties properties) {
        this.format = properties.get_file_format ();
        this.properties = properties;
    }

    public static void init (PhotoFileFormat format) {
        switch (format) {
        case PhotoFileFormat.WEBP:
            webp = new ModernFileFormatDriver (new ModernFileFormatProperties (
                format, _("WebP"), { "webp" }, { "image/webp" }));
            break;

        case PhotoFileFormat.HEIF:
            heif = new ModernFileFormatDriver (new ModernFileFormatProperties (
                format, _("HEIF"), { "heic", "heif", "hif" }, { "image/heif", "image/heic" }));
            break;

        case PhotoFileFormat.AVIF:
            avif = new ModernFileFormatDriver (new ModernFileFormatProperties (
                format, _("AVIF"), { "avif" }, { "image/avif" }));
            break;

        case PhotoFileFormat.JXL:
            jxl = new ModernFileFormatDriver (new ModernFileFormatProperties (
                format, _("JPEG XL"), { "jxl" }, { "image/jxl" }));
            break;

        default:
            assert_not_reached ();
        }
    }

    public static ModernFileFormatDriver get_instance (PhotoFileFormat format) {
        switch (format) {
        case PhotoFileFormat.WEBP:
            return webp;
        case PhotoFileFormat.HEIF:
            return heif;
        case PhotoFileFormat.AVIF:
            return avif;
        case PhotoFileFormat.JXL:
            return jxl;
        default:
            assert_not_reached ();
        }
    }

    public override PhotoFileFormatProperties get_properties () {
        return properties;
    }

    public override PhotoFileReader create_reader (string filepath) {
        return new ModernReader (filepath, format);
    }

    public override bool can_write_image () {
        return false;
    }

    public override bool can_write_metadata () {
        return false;
    }

    public override PhotoFileWriter? create_writer (string filepath) {
        return null;
    }

    public override PhotoFileMetadataWriter? create_metadata_writer (string filepath) {
        return null;
    }

    public override PhotoFileSniffer create_sniffer (File file, PhotoFileSniffer.Options options) {
        return new ModernSniffer (file, options, format);
    }

    public override PhotoMetadata create_metadata () {
        return new PhotoMetadata ();
    }
}
