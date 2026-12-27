# 3. The export is a zip that needs no app

Status: accepted, 27 December 2026

## Context

Family photos outlive apps. What people typed into Viso has to stay readable without it, and
the dates must not become more exact on the way out.

## Decision

One zip with four things:

- `index.html`, the album as a single page without scripts, for people.
- `album.json` with every memory and its author, for programs. Dates are EDTF text. The file has a
  version number.
- `photos/`, cut out and straightened, with the title and all memories in the IPTC fields. The date
  field is filled only for an exact day that is agreed, settled or the only one given, because it
  can't say "summer 1908".
- `pages/`, the stored page files, byte for byte. The GPS position is removed when a page is added.
  They can be left out. The other files still say which page a photo comes from and who owns it.

The system builds the archive (`NSFileCoordinator` with `.forUploading`), so there is no zip library.

## Alternatives

- **Only photos with EXIF dates.** Every photo app reads them, and each vague date would turn into
  a wrong exact one.
- **A PDF.** Good for printing, but nothing can be read back from it.
- **Our own document type.** Convenient for us, useless without the app.

## Consequences

- There is no import of the zip yet. `formatVersion` is there for it.
- File names inside the zip are ASCII. Other systems read "й" differently, and links would break.
- The page files keep the camera's owner name and serial number if the original had them.
- The web page shows photos from the `photos` folder, so it has to stay next to it.
