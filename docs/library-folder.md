# The library folder

The user can pick a folder for Sequence93 to keep songs in. If it's in iCloud Drive, or anything else that syncs, it's how a library gets to other devices. Everything in it is an ordinary file that other software can read, and nothing in it depends on Apple's platforms.

```
Sequence93/                    any name, anywhere
  Songs/space_debris.mod       copies the app makes
  Playlists/Favorites.m3u8     one per named playlist
  Settings/Mac C1B7F0E2.json   one per device: songs' own settings
```

The app's database stays outside the folder, on each device, because file syncing can corrupt a live database. The queue, unsaved playlist edits, the place in each song and app-wide defaults aren't in the folder either.

## Songs

- A song is identified by the MD5 of its file (unpacked, if it came in a zip), in lower-case hex. The Mod Archive and other module databases use the same. It tells songs apart and is not a security check. Its name and place don't matter, so files can be renamed, rearranged or added by hand anywhere in the folder.
- The app writes to `Songs/`. If a different file has the name already, it adds a number: `song 2.mod`. It never overwrites or changes a song.
- Files are written under a temporary name starting with a dot and moved into place, so half a file never syncs. Names starting with a dot are ignored when reading.
- A song that can't be found isn't treated as deleted. It may not have arrived yet, or the disk may be ejected. It stays in its playlists.
- Files that aren't on the device are never downloaded just to see what they are. The app knows their hashes if it has read them before. Otherwise it goes by the playlists: if one has a song with that path, the file is taken to be that song, downloaded when it's about to play, and checked against the hash. Any others are left unidentified. If a song is about to be copied in and an unidentified file has the same size, that file is downloaded first, because it could be the same song.

The app looks at the folder when it's opened, when it becomes active and when the Library settings are shown. It remembers each file's size, date and hash in `folder-index.json` in Application Support, so that only new and changed files are read. That file is a cache and can be deleted.

## Playlists

Extended M3U in UTF-8. Paths are relative to the playlist and use `/`. Players that don't know the `#SEQ93-` lines ignore them as comments.

```
#EXTM3U
#PLAYLIST:Favorites
#SEQ93-VERSION:1
#SEQ93-ID:7D0E3C52-6B1F-4C1E-9D0B-2E8E0A4B7F11
#EXTINF:-1,Space Debris
#SEQ93-MD5:9f2c…
../Songs/space_debris.mod
```

- The ID never changes, so a renamed file is still the same playlist. A playlist without one, from another player, gets one the first time the app saves it. Until then the app makes one from the file's name, the same on every device.
- The hash is on the line before the path. The app uses the hash if it's there, and the path if not. The path is also how it finds a song that hasn't been downloaded.
- Files are written when a playlist is saved, not on every edit.

- The file's name is the playlist's name, so it can be renamed in Finder. `#PLAYLIST:` has the full name when it has characters that can't be in a file name. If two playlists have the same name, the second becomes "Favorites 2".
- A song that isn't found stays in the playlist.

Changes are merged against the version each device last saw, which it remembers in `folder-playlists.json` in Application Support:

- Songs added or removed on either side are added or removed. If both sides reordered it, the file's order wins and the app says so. Unsaved edits are kept on top.
- Conflicting versions kept by iCloud, and files named "conflicted copy" (Dropbox) or ".sync-conflict-" (Syncthing), are merged in and then removed. Any other file with the same ID is a duplicate the user made, and becomes a playlist of its own.
- Deleting a playlist in the app moves its file to the Trash. On other devices the playlist goes when its file has been gone for a minute, and only if it has no changes there. If it was changed elsewhere since, it stays.
- If every playlist disappears at once, the app takes that for a problem with the folder and writes them again.

## Settings

One file per device, rather than one per song, so that a large library doesn't mean thousands of small files to sync. It holds the settings of songs that have been changed on that device.

```json
{
  "version": 1,
  "write": "5E0A3D19-0C5B-4B7E-9A57-3F1B7C2D8E44",
  "device": { "id": "C1B7F0E2-5C39-4D0B-8A53-0B8E5D1C6A10", "name": "Mac" },
  "songs": {
    "9f2c…": {
      "title": "Space Debris",
      "loop": { "value": { "forever": false, "repeats": 2, "fadeSeconds": 8 }, "changed": "2026-12-28T19:43:00Z" },
      "stereoSeparation": { "value": 60, "changed": "2026-12-20T08:15:00Z" },
      "volumeOffset": { "value": null, "changed": "2026-12-21T10:00:00Z" }
    }
  }
}
```

- A device writes only its own file and reads all of them, so these files never conflict. For each setting of each song, the latest change wins.
- A null value means the setting went back to the default. That has to be recorded, so that an older value from another device doesn't come back.
- The device ID is a random one that the app makes. The file is named for the device and the start of its ID, so two devices called "Mac" don't clash. Only the ID inside counts; the names and `title` are for people.
- A backup or a new Mac set up from an old one can carry the ID to a second device. To catch that, `write` is a new random value each time the file is written, and the device remembers its last one outside the folder. If the file has a value the device didn't write, something else is using its ID, so it makes a new one and starts its own file. The old file stays and is still read. Restoring a backup on the same device does the same, which is harmless.
- Every `.json` file in `Settings/` is read, including conflict copies made by a syncing service.

## Versions

An app that finds a version newer than it knows reads what it can and doesn't write to that file. For its own settings file, it starts a new one.
