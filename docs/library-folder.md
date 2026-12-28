# The songs folder

The user can pick a folder for Sequence93 to keep songs in. If it's in iCloud Drive, or anything else that syncs, it's how a library gets to other devices. Everything in it is an ordinary file that other software can read, and nothing in it depends on Apple's platforms.

```
Sequence93/                    any name, anywhere
  Songs/space_debris.mod       copies the app makes
  Playlists/Favorites.m3u8     one per named playlist
  Settings/<sha256>.json       one per song that has its own settings
```

**Status:** the app reads and writes songs. Playlists and settings are designed here but not built yet.

The app's database stays outside the folder, on each device, because file syncing can corrupt a live database. The queue, unsaved playlist edits, the place in each song and app-wide defaults aren't in the folder either.

## Songs

- A song is identified by the SHA-256 of its file, in lower-case hex. Its name and place don't matter, so files can be renamed, rearranged or added by hand anywhere in the folder.
- The app writes to `Songs/`. If a different file has the name already, it adds a number: `song 2.mod`. It never overwrites or changes a song.
- Files are written under a temporary name starting with a dot and moved into place, so half a file never syncs. Names starting with a dot are ignored when reading.
- A song that can't be found isn't treated as deleted. It may not have arrived yet, or the disk may be ejected. It stays in its playlists.
- While files are waiting to download, the app doesn't copy anything in, because one of them could be the same song.

The app looks at the folder when it's opened, when it becomes active and when the Library settings are shown. It remembers each file's size, date and hash in `folder-index.json` in Application Support, so that only new and changed files are read. That file is a cache and can be deleted.

## Playlists

Extended M3U in UTF-8. Paths are relative to the playlist and use `/`. Players that don't know the `#SEQ93-` lines ignore them as comments.

```
#EXTM3U
#PLAYLIST:Favorites
#SEQ93-VERSION:1
#SEQ93-ID:7D0E3C52-6B1F-4C1E-9D0B-2E8E0A4B7F11
#EXTINF:-1,Space Debris
#SEQ93-SHA256:9f2c…
../Songs/space_debris.mod
```

- The ID never changes, so a renamed file is still the same playlist. A playlist without one, from another player, gets one the first time the app saves it.
- The hash is on the line before the path. The app uses the hash if it's there, and the path if not.
- Files are written when a playlist is saved, not on every edit.

Conflicts are merged against the version each device last saw. Songs added or removed on either side are added or removed. If both sides reordered it, one order wins and the app says so.

## Settings

```json
{
  "version": 1,
  "title": "Space Debris",
  "loop": { "value": { "forever": false, "repeats": 2, "fadeSeconds": 8 }, "changed": "2026-12-28T19:43:00Z" },
  "stereoSeparation": { "value": 60, "changed": "2026-12-20T08:15:00Z" },
  "volumeOffset": { "value": null, "changed": "2026-12-21T10:00:00Z" }
}
```

- Each setting has the time it was changed, and the latest change to each wins. A null value means the setting went back to the default, which has to be recorded so that an older value doesn't come back.
- `title` is only there for people reading the file.

## Versions

An app that finds a version newer than it knows reads what it can and doesn't write to that file.
