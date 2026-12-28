# Finding tracker music you haven't heard

Status: exploring; nothing is decided or built. Builds on DESIGN.md, "Bringing People Into the Scene". Facts about outside services were checked on 2026-12-28.

The goal: start from songs someone likes and get to songs they haven't heard and might like. First for Nate, later perhaps for everyone who uses Sequence93.

## Summary

- The files are easy to get. The Mod Archive publishes nearly its whole collection as torrents, and Modland is open for download.
- Credits are in good shape. One free database identifies most modules by checksum and gives author, production and year.
- Descriptions of how the music sounds are scarce. About 30,000 Mod Archive modules have a genre, out of 250,000 or more.
- Modules hold far more than audio files do: the notes, the separate samples and the text. Shared samples in particular could connect songs in a way ordinary music services can't.
- Lists of songs are easy to share. The songs themselves mostly aren't, because the usual Mod Archive license doesn't pass on redistribution rights.
- Two of the best sources are for non-commercial use, which conflicts with the paid iOS app in DESIGN.md.

## Where the files are

| Collection | Size | How to get it | What it's good for |
| --- | --- | --- | --- |
| [The Mod Archive](https://modarchive.org/) | 250,000+ files (DESIGN.md's figure) | [Torrents](http://tracker.modarchive.org/): a 29 GiB snapshot of 120,000 modules from 2007, a small addendum, then one torrent a year of 0.9 to 2.6 GiB. 2008 to 2022 are on the tracker page; 2023 to 2025 are linked from the site's news and forum | The main source: ratings, favourites, some genres, and pages to link to |
| [Modland](https://ftp.modland.com/readme_welcome.txt) | 517,926 modules in 410 formats | Open FTP and web directory, plus mirrors. `allmods.zip` (6 MB) lists every file | Sorted by format and author. Many formats are outside our scope |
| KIArchive | 557 MiB | Torrent on the Mod Archive tracker | A small batch to experiment on |
| [Amiga Music Preservation](https://amp.dascene.net/) | Not checked: the site stops automated visitors | Website | Who Amiga composers were, and their aliases |
| [UnExoticA](https://www.exotica.org.uk/wiki/UnExoticA) | Not checked | Website | Amiga game music |

### What the terms allow

**The Mod Archive**

- [The terms](https://modarchive.org/index.php?terms) limit the site to personal, non-commercial use, and rule out robots that retrieve or index pages. So no scraping: use the torrents for files and the API for data.
- Most modules have the "Mod Archive Distribution license". The site's founder [explains](https://modarchive.org/forums/index.php?topic=3613.0) that the archive alone may redistribute the upload, and nobody else gains that right. Some authors choose public domain or Creative Commons instead, and those are the ones we could bundle.
- [The API](https://modarchive.org/index.php?xml-api) needs a key, which an administrator grants case by case after a request on the forum. The usual limit is 200,000 requests a month.
- Basic access covers search by title, genre, artist or checksum, and browsing by rating. The higher level adds charts, members' favourites, and search inside sample text and comments.

**Modland**: the welcome file invites downloads and gives no license. That tells us nothing about the authors' rights, so treat the files as "all rights reserved, fine to listen to".

## What's already known about the songs

**songdb** is the best find. It's the [database behind audacious-uade](https://github.com/mvtiaine/audacious-uade-tools), merged from about 400 sources including The Mod Archive, Modland, AMP and Demozoo.

- It's plain text, looked up by the first 48 bits of a file's MD5. The metadata file is 15 MB.
- Counting only tracker-style formats, it has about 417,000 files: 81% have an author, 46% a year and 33% an album or production.
- As a check, Captain's "Space Debris" has the same MD5 prefix on its Mod Archive page and in songdb, which adds "Anarchy Easter Conference, 1991". That's the "what demo was it from" context DESIGN.md asks for.
- Its license is CC BY-NC-SA 4.0: credit it, no commercial use, and share adaptations under the same terms.
- It says nothing about genre or quality.

**Genres**: The Mod Archive's [genre list](https://modarchive.org/index.php?request=view_genres) adds up to about 30,000 modules, and the site says most have none. Chiptune (4,631), Techno (1,941) and Dance (1,636) are the biggest. That's too sparse to browse by, but enough to test our own categories against.

**Ratings and favourites**: module pages show a member rating, a reviewer rating, a download count and who favourited the song. Ratings probably run high, since people mostly rate what they like. Favourites are more useful, because they show which songs the same people like.

**Demozoo** links music to the demos, parties and groups around it. Its FAQ reportedly offers a daily database dump. Its site blocks automated visitors, so this comes from search results, and I found no license for the data. Read the FAQ before relying on it.

## What we could work out from the files

OpenMPTKit already exposes everything in this table except the last row's analysis.

| Source | What it could tell us | The catch |
| --- | --- | --- |
| Header and timeline | Format, tracker, channels, length, whether it loops | Says more about era than sound |
| Pattern data | Note density, how busy the drums are, arpeggio and slide use, repetition, how much changes between sections | Tempo needs working out from the notes, because trackers count speed in ticks and rows |
| Notes | Key, chords, melodic range | A sample can be tuned to anything or be a whole chord, so a written C may not sound as C. Needs pitch detection on each sample |
| Sample waveforms | Chiptune or sampled, bright or dark, and which songs share a sample | Copies get trimmed, amplified and converted, so exact matching will miss some |
| Sample and message text | Author, group, greetings, dates, "sample from…" | Free text, often jokes or ASCII art |
| Rendered audio | Overall sound, energy, mood | The slowest step, and needs analysis code or a model |

Two of these are special to modules:

- **Shared samples.** Songs that use the same unusual sample often share a scene, a friend or a taste. Common sample disks like ST-01 are everywhere, so a match should count for more when the sample is rare.
- **Greetings.** Authors name the people they admire in the sample text, which is a hand-written recommendation list. Matching handles to authors will be messy.

For whole-sound similarity, a pretrained audio model could turn each song into a list of numbers to compare. Licenses vary: Essentia's models are non-commercial, while LAION-CLAP's weights are labeled CC0 on Hugging Face. Check the original release before using either. Such models learned from recorded music, so how well they handle a four-channel MOD is an open question.

## Ways to suggest songs

| Approach | "Because you liked this…" | Strength | Weakness |
| --- | --- | --- | --- |
| Credits | Same author, co-author, group, party or year | Easy to explain, and works now with songdb | Stays near what you know, and favours well-documented authors |
| Shared samples and greetings | It uses the same rare strings, or its author greets this one | Unique to modules, with a story to tell | Needs all the files, and matches may be noisy |
| Similar sound | It has a similar tempo, density and timbre | Reaches songs nobody has rated | Similar isn't the same as good |
| Other people's favourites | People who liked this also liked that | The best evidence of taste | Needs higher API access, and favours famous songs |

They work best together: use sound and samples to find candidates, credits to explain them, and ratings or favourites to drop the weak ones.

Some principles for any version:

- **Always say why.** "Shares three samples with Space Debris" is more interesting than a match score.
- **Leave room for surprise.** Include a song or two from further out, and limit how many come from one author.
- **Hide near-duplicates.** Archives hold many copies and slight edits of the same song.
- **Prefer sliders and neighbours to genre labels.** "Calmer", "busier" or "more chip-like" can be measured, while genre is an argument. DESIGN.md's playlists ("melodic", "uptempo", "ambient") already lean this way.

## What the app is missing

- **A way to say "I like this."** There's no favourite, rating or play count today. A favourite is worth having anyway, and any suggestions depend on it.
- **An MD5 for each file.** We store only SHA-256, while songdb and The Mod Archive both use MD5. It would be one more field, computed at import.
- **A record of what's been heard,** so that "haven't heard" means something.

## What could be shared with other people

| What | Can we? |
| --- | --- |
| Playlists and notes as titles, checksums and Mod Archive links | Yes. This is the simplest useful thing, and fits DESIGN.md's "linked webpage or JSON" |
| Measurements we compute ourselves (tempo, density, sample fingerprints) | Probably. They're facts about the music, not copies of it |
| Anything built from songdb | Yes, with credit, under the same non-commercial license |
| Mod Archive ratings, genres or favourites in bulk | Only if the API key's terms say so. Never publish who liked what |
| The modules | Only with a public domain or Creative Commons license, or the author's permission |

**The paid iOS app** is the main conflict. songdb's license and The Mod Archive's terms both exclude commercial use. A free Mac app is probably fine, but ask both before a paid app uses either. Measurements we make ourselves don't depend on songdb or the API.

It would also be good to give something back. The Mod Archive invites members to set genres when they comment, so improved labels could go there instead of staying in our own list.

## Small experiments to choose from

Both run as scripts outside the app.

### 1. What do the credits already tell us? (suggested first)

Look up Nate's own modules in songdb, then list unheard songs from the same authors, their co-authors and the same productions.

- **Needs:** a folder of Nate's modules and songdb's 15 MB metadata file. No archive download and no API key.
- **Tells us:** how much of a real library songdb recognizes, and whether credits alone lead anywhere interesting.
- **Worth continuing if:** it recognizes at least 70% of the files, and Nate wants to keep at least 3 of 20 suggestions.

### 2. Does "sounds similar" find songs worth hearing?

Measure a few thousand modules with OpenMPTKit: tempo, note density, effect use, sample character and shared samples. Nate picks five favourites and gets a shuffled list of 20 songs: 10 close matches and 10 random ones of the same format. He rates them without knowing which is which.

- **Needs:** one modest batch, such as KIArchive (557 MiB) or one year of Mod Archive additions, downloaded with Nate's go-ahead.
- **Tells us:** whether measurements beat chance, and how long a full archive would take to process.
- **Worth continuing if:** Nate keeps clearly more of the matches than of the random songs. With 20 songs this is a hint, not proof.

The first is cheaper, and its suggestions give the second something better than chance to beat. The second is closer to the real goal.

## Open questions

- Would The Mod Archive grant an API key for this, and at which level?
- Which matters more to Nate: finding forgotten gems, or finding a way into the well-known classics?
- Should a shared version be a web page anyone can use, or a shelf in the app?
