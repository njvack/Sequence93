# Finding tracker music you haven't heard

Status: exploring; nothing is decided or built. Builds on DESIGN.md, "Bringing People Into the Scene". Facts about outside services were checked on 2026-12-28.

The goal: start from songs someone likes and get to songs they haven't heard and might like. First for Nate, later perhaps for everyone who uses Sequence93.

## Summary

- The files are easy to get. The Mod Archive publishes nearly its whole collection as torrents, and Modland is open for download.
- Credits are in good shape. One free database identifies most modules by checksum and gives author, production and year.
- Descriptions of how the music sounds are scarce. About 30,000 Mod Archive modules have a genre, out of 250,000 or more.
- Modules hold far more than audio files do: the notes, the separate samples and the text. Shared samples in particular could connect songs in a way ordinary music services can't.
- We don't need to bundle any modules. We can recommend songs and link to them on The Mod Archive.
- Two of the best sources are for non-commercial use, which conflicts with the paid iOS app in DESIGN.md.

## Where the files are

| Collection | Size | How to get it | What it's good for |
| --- | --- | --- | --- |
| [The Mod Archive](https://modarchive.org/) | 250,000+ files (DESIGN.md's figure) | [Torrents](http://tracker.modarchive.org/): a 29 GiB snapshot of 120,000 modules from 2007, a small addendum, then one torrent a year of 0.9 to 2.6 GiB. 2008 to 2022 are on the tracker page; 2023 to 2025 are linked from the site's news and forum | The main source: ratings, favourites, some genres, and pages to link to |
| [Modland](https://ftp.modland.com/readme_welcome.txt) | 517,926 modules in 410 formats | Open FTP and web directory, plus mirrors. `allmods.zip` (6 MB) lists every file | Sorted by format and author. Many formats are outside our scope |
| [Amiga Music Preservation](https://amp.dascene.net/) | Not checked: the site stops automated visitors | Website | Who Amiga composers were, and their aliases |
| [UnExoticA](https://www.exotica.org.uk/wiki/UnExoticA) | Not checked | Website | Amiga game music |

### What the terms allow

**The Mod Archive**

- [The terms](https://modarchive.org/index.php?terms) limit the site to personal, non-commercial use, and rule out robots that retrieve or index pages. So no scraping: use the torrents for files and the API for data.
- **Redistributing:** the [upload agreement](https://modarchive.org/index.php?terms-upload) (section 1.2) lets anyone pass on a module downloaded from the site, as long as it's unmodified and unbundled. The [licensing FAQ](https://modarchive.org/index.php?faq-licensing) agrees. An admin's [2014 forum post](https://modarchive.org/forums/index.php?topic=3613.0) says the opposite, that only the archive may redistribute, so ask before relying on it.
- **Bundling:** the FAQ says this permission doesn't cover packing modules into an app. That needs the author's permission, or a public domain or Creative Commons license.
- [The API](https://modarchive.org/index.php?xml-api) needs a key, which an administrator grants case by case after a request on the forum. The usual limit is 200,000 requests a month.
- Requests should say what the app is, its platforms, the expected number of requests a month, and [whether it's for sale](https://modarchive.org/forums/index.php?topic=1950.0). Several players asked in late 2026. An admin answers in private messages, so any conditions they set aren't public.
- Basic access covers search by title, genre, artist or checksum, and browsing by rating. The higher level adds charts, members' favourites, and search inside sample text and comments.

**Modland**: the welcome file invites downloads and gives no license. That tells us nothing about the authors' rights, so treat the files as "all rights reserved, fine to listen to".

### Linking instead of bundling

Nate is happy to link to songs on The Mod Archive rather than bundle them. I found no page or forum post that sets rules for linking, but the site is built for it:

- Every module page offers a permalink, and artist and favourites pages offer lists of direct download links.
- The API page suggests apps that play modules and fetch their details.
- Downloads are limited to 20,000 a day for each IP address.

The safest design is to link to the module's page, credit the author, and download a file from The Mod Archive only when someone asks to play it. When we request an API key, we should describe that design and ask whether they want anything different.

### Torrents for analysis, the API for links

For studying the whole collection, the torrents are the right source. The site [made them for mass downloads](https://modarchive.org/index.php?faq-torrents), to spare its servers. The module torrents listed on the tracker, up to 2022, come to about 52 GiB; 2023 to 2025 are extra. The 2007 snapshot is zipped by the first two letters of the file name, and later ones by format and letter. (The KIArchive and WaveWorld torrents on the same page hold samples, not modules.)

The API is still needed, for two things the module files don't contain:

- **The link.** Module pages are addressed by an ID number. The API can look one up from a file's MD5.
- **Opinions.** Ratings, genres and favourites live only on the site.

Looking up 250,000 files one at a time would go over the usual 200,000 requests a month. We'd look up only the songs we're about to recommend. That also catches modules that have since been removed, which are still in the old torrents and shouldn't be recommended.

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
| Rendered audio | Overall sound, energy, mood | Needs analysis code or a model |

Two of these are special to modules:

- **Shared samples.** Songs that use the same unusual sample often share a scene, a friend or a taste. Common sample disks like ST-01 are everywhere, so a match should count for more when the sample is rare.
- **Greetings.** Authors name the people they admire in the sample text, which is a hand-written recommendation list. Matching handles to authors will be messy.

## Comparing whole songs as vectors

A vector here is a list of numbers that describes a song, made so that similar songs end up close together. "More like this" then means finding the nearest neighbours. There are three ways to make one:

| Made from | How | Strength | Weakness |
| --- | --- | --- | --- |
| Measurements | Take what's in the table above (tempo, density, brightness, effect use, how chip-like the samples are) and scale it so everything counts equally | Cheap, needs no model, and can say why two songs match | Knows only what we choose to measure |
| Rendered audio | Run it through a pretrained music model such as CLAP or MuQ-MuLan | Picks up things we wouldn't think to measure. These two also link text to music, so "dreamy, slow, melodic" could be a search | Slower, can't explain itself, and learned mostly from ordinary recordings, so chiptunes may confuse it |
| Notes | Convert the patterns for a model such as [CLaMP 3](https://arxiv.org/html/2502.10362v3), which reads written music | Compares melody and harmony, whatever the instruments | The most work, and samples that are whole chords or loops break it |

**We're going with rendered audio, plus the measurements, and leaving note matching aside.** In a module, one written note can play a chord, a drum loop or a vocal, so the notes alone often don't say what the music sounds like. Rendering settles all of that.

Rendering is quick enough to do for a whole archive. In a rough test, OpenMPTKit rendered a busy 8-channel MOD about 780 times faster than real time on one core of a cloud machine. At an average of three minutes a song (a guess), 250,000 songs would take about 16 hours on one core, and less when spread over several. Songs with many channels take longer. The audio model will probably be the slower step, and we haven't timed one.

[A 2026 study](https://arxiv.org/html/2601.19109v1) reports that CLAP and MuQ-MuLan match people's judgement of music similarity reasonably well without extra training. We'd still have to test them on modules.

- **Compare parts of a song.** We can render channels separately, so we could match just the bass lines or just the drums.
- **Learn from likes.** With a few dozen liked songs, a small model could learn which regions someone enjoys. Averaging the likes would work worse, because people like several different kinds of music.
- **Size is no problem.** Vectors for 250,000 songs, at 512 numbers each, take about half a gigabyte. A Mac can search that directly.
- **Licenses vary.** Essentia's models are non-commercial, while LAION-CLAP's weights are labeled CC0 on Hugging Face. We haven't checked MuQ-MuLan or CLaMP 3. Check the original release before using any of them.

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
- **MD5 as a song's identity.** songdb and The Mod Archive both look songs up by MD5, while we use SHA-256. The plan is to switch to MD5 rather than keep both, so that our playlists and settings use the same identifier as everyone else. MD5 can be fooled on purpose, but here it only has to tell songs apart.
- **A record of what's been heard,** so that "haven't heard" means something.

## What could be shared with other people

| What | Can we? |
| --- | --- |
| Playlists and notes as titles, checksums and Mod Archive links | Yes. This is the simplest useful thing, and fits DESIGN.md's "linked webpage or JSON" |
| Measurements we compute ourselves (tempo, density, sample fingerprints) | Probably. They're facts about the music, not copies of it |
| Anything built from songdb | Yes, with credit, under the same non-commercial license |
| Mod Archive ratings, genres or favourites in bulk | Only if the API key's terms say so. Never publish who liked what |
| Links to modules on The Mod Archive | Yes, as far as we can tell. See "Linking instead of bundling" |
| The modules, inside the app | Only with a public domain or Creative Commons license, or the author's permission |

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

Make two sets of vectors for a few thousand modules: one from measurements taken with OpenMPTKit, one from a pretrained audio model. Nate picks five favourites and gets a shuffled list of 30 songs: 10 close matches from each set, and 10 random songs of the same format. Nate rates them without knowing which is which.

- **Needs:** modules from the torrents. Nate is leaning towards the whole Mod Archive (about 52 GiB up to 2022). The scripts can be built on one year's torrent while the rest downloads.
- **Tells us:** whether either kind of vector beats chance, whether the audio model is worth its extra cost, and how long a full archive would take to process.
- **Worth continuing if:** Nate keeps clearly more of the matches than of the random songs. With 30 songs this is a hint, not proof.

The first is cheaper, and its suggestions give the second something better than chance to beat. The second is closer to the real goal.

## Open questions

- Would The Mod Archive grant an API key for this, at which level, and do they have any wishes about how we link?
- Which matters more to Nate: finding forgotten gems, or finding a way into the well-known classics?
- Should a shared version be a web page anyone can use, or a shelf in the app?
