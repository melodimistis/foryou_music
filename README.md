<p align="center">
  <img src="assets/images/foryou_logo.png" alt="ForYou Music logo" width="128">
</p>

<h1 align="center">ForYou Music</h1>

<p align="center">
  A music player for the music you already own.<br>
  <em>For You, By You and All Yours!</em>
</p>

<p align="center">
  <a href="https://github.com/melodimistis/foryou_music/releases/latest"><img src="https://img.shields.io/badge/Download_for-Android-1C1C1C?style=for-the-badge&logo=android&logoColor=white" alt="Download for Android"></a>
  <a href="https://github.com/melodimistis/foryou_music/releases/latest"><img src="https://img.shields.io/badge/Download_for-Linux-1C1C1C?style=for-the-badge&logo=linux&logoColor=white" alt="Download for Linux"></a>
</p>

<p align="center">
  <img src="docs/readme/home.png" alt="Home" width="180">
  <img src="docs/readme/albums.png" alt="Albums" width="180">
  <img src="docs/readme/player.png" alt="Player" width="180">
  <img src="docs/readme/lyrics.png" alt="Lyrics" width="180">
</p>

<p align="center">
  <img src="docs/readme/desktop_player.png" alt="Player with lyrics on desktop" width="370">
  <img src="docs/readme/desktop_window.png" alt="Player in its own window" width="370">
</p>

---

ForYou Music plays the songs sitting in your folders. There is no account, no streaming and no ads. Your library, favourites, playlists and play history are kept on your device, and the app shapes itself around what you actually listen to.

It runs on **Android** and **Linux**. Windows builds are possible but not a priority yet.

**Reading this on Codeberg?** Codeberg only holds a copy of the source code. Downloads, release notes, issues and everything else live on GitHub: [github.com/melodimistis/foryou_music](https://github.com/melodimistis/foryou_music).

## Surprises

Some songs the developer loves come with something extra. Play one of them and the player changes with the song: the cover turns into a hospital monitor with a heartbeat seek bar, the whole app goes pixel art, or the screen gets cinema bars for the ending credits. Each one is made for that song, from its lyrics, cover and music video.

<p align="center">
  <img src="docs/readme/egg_the_cure.gif" alt="the cure by Olivia Rodrigo" width="180">
  <img src="docs/readme/egg_jellyous.gif" alt="jellyous by ILLIT" width="180">
  <img src="docs/readme/egg_midnight.gif" alt="Midnight Fiction by ILLIT" width="180">
  <img src="docs/readme/egg_snow.png" alt="All I Want for Christmas Is You by Mariah Carey" width="180">
</p>
<p align="center"><sub><em>the cure</em> (Olivia Rodrigo) · <em>jellyous</em> (ILLIT) · <em>Midnight Fiction</em> (ILLIT) · <em>All I Want for Christmas Is You</em> (Mariah Carey)</sub></p>

A surprise only starts when the song really is that song (the title, artist and length must match, plus the album, year or track number), so other versions and covers stay normal. Double tap anywhere to stop one, and it ends by itself with the song. Which songs have one? Play your library and see.

## What it does

- **Plays your folders.** Add one or more music folders and ForYou scans them, including everything inside. MP3, FLAC, WAV, OGG, OPUS, M4A and AAC are supported.
- **Keeps up with your files.** Rescan picks up new, changed and removed songs. If you move a file somewhere else inside your folders, it keeps its play count, favourite and playlists.
- **Home built from your listening.** "As always", "Recently", "Long time no hear" and picks based on the genres you play most.
- **Lyrics that follow along.** Timed `.lrc` files scroll with the song, and the enhanced format lights up word by word. A second line with the same time, like romanization or a translation, shows smaller underneath.
- **At home on a big screen.** On desktop the player opens as a panel on the right. Make it wide and the cover, title and controls sit together on the left while large lyrics fill the right.
- **The player in its own window** (Linux). Keep it small for just the cover, or make it wide and low for a long bar. Right-click it to keep it on top (not available on the COSMIC desktop) or to send it back to the main window.
- **Home screen widget** (Android). Resize it to change what it shows: small is the cover, wide adds the buttons, tall adds the lyrics and progress.
- **Swipe through it** (phones). Swipe up on the small player to open it and down to close it. Swipe the cover left for the next song, right for the previous one.
- **Seven languages.** English, Indonesian, Russian, Japanese, Korean, and Simplified and Traditional Chinese. ForYou follows your device, or you can pick one in Settings > General > Language.
- **Library you can browse.** Songs, albums, artists and playlists, with search, favourites and a fast scroller for big collections.
- **Your queue, your way.** Play next or add to the queue from any song, album, artist or playlist, then reorder or remove songs in the queue.
- **Play or shuffle a whole album, or all of them.** Albums and playlists have Play and Shuffle buttons. Long press them on an album to keep going through all your albums, once or on repeat.
- **Know what you're hearing.** The player shows the file's format, bit depth, sample rate and bitrate, like `FLAC · 24-bit · 96 kHz`.
- **Songs that flow.** Gapless playback, an optional crossfade of up to 12 seconds, and a soft fade when you play or pause. Songs that follow each other on the same album never crossfade.
- **Sound your way** (Android 9 or newer). A parametric equalizer with up to 10 filters you can drag on a graph, ready-made presets, your own saved presets, and import of [AutoEq](https://github.com/jaakkopasanen/AutoEq) headphone profiles (`ParametricEQ.txt`).
- **Even volume.** Volume normalization uses the ReplayGain info inside your songs to turn loud songs down, per song or per album. Your files are never changed.
- **Take your playlists with you.** Export any playlist or your favourites as an `.m3u` file that VLC, Poweramp, foobar2000 and other players can open.
- **Notes on songs.** Write down how a song makes you feel, or who it reminds you of, and see it in the player. Notes stay on your device.
- **Suggestions that know the time.** Home learns which songs you play at which hour, and songs you keep skipping stay out of the suggestions.
- **No voice notes in your music.** Short clips without an album and folders like WhatsApp Voice Notes or Recordings are hidden. You can hide more folders yourself.
- **Messages from Yoru** (Android). One to three short notifications a day about your own music: a song you haven't heard in a while, a line from lyrics you love, a guess about who's been on repeat. Written on your phone, never sent anywhere. Change or turn them off in Settings > General.
- **Every artist gets credit.** A song by "A feat. B" shows up on both artists' pages instead of creating a new artist for the pair.
- **On Air: listen together.** Open a room and friends on the same Wi-Fi or hotspot hear the same song at the same time, each on their own device. You let them in, and then everyone can share songs, whole albums or playlists, and pause, skip or seek for the whole room. People take turns in the queue, so one long playlist doesn't hold the others up. A song plays straight from its owner's device and isn't saved on the others. Works between Android and Linux.
- **Plays in the background.** Media notification, lock screen and headset controls on Android; MPRIS on Linux, so media keys and desktop widgets work.
- **Yoru.** A small companion that greets you and listens along. You can turn it off.
- **Surprises.** Some songs change the player while they play. See [Surprises](#surprises).

Nothing is downloaded from the internet: lyrics and covers come from your own files, or from a friend's device while you're in a room together.

## Install

Downloads are on the [Releases](https://github.com/melodimistis/foryou_music/releases) page.

**Android** (7.0 or newer): download the `.apk`, open it, and allow installing from your browser or file manager when asked.

**Linux**: download the AppImage, make it executable and run it.

```sh
chmod +x ForYou-Music-*.AppImage
./ForYou-Music-*.AppImage
```

It needs `libmpv` for playback and `libfuse2` for the AppImage itself. On Debian and Ubuntu:

```sh
sudo apt install libmpv2 libfuse2
```

### Updates

ForYou checks GitHub once a day for a new version and tells you when one is out. You can turn that off in Settings > General.

- **Android:** tap **Update** on the card. ForYou downloads the new version, checks that the file is intact, and opens the installer; you confirm with one tap. The first time, Android asks you to allow ForYou to install apps.
- **Linux:** the card takes you to the Releases page; download the new AppImage and replace the old one.

Only official builds from GitHub Releases can update each other, because they are signed with the same key.

## Getting your music in

1. Open **Settings > Storage** and tap **Add music folder**.
2. Pick the folder that holds your music. Folders inside it are included, so pick the outer one.
3. Wait for the scan to finish. That's it.

Music on Google Drive or another cloud service needs to be synced or downloaded to a folder on the device first. ForYou only plays local files.

### Lyrics

Put a `.lrc` file with the same name next to the song (`Song.mp3` and `Song.lrc`), or embed the lyrics in the song's tags.

For word-by-word highlighting, give each word its own time:

```
[00:12.00]<00:12.00>Every <00:12.40>window <00:13.10>keeps <00:13.40>its <00:13.80>light
```

For romanization or a translation, add a second line with the same time right below the original. It shows smaller, under the lyric:

```
[00:16.00]사랑해
[00:16.00]saranghae
```

For translations in more than one language, put one file per language next to the song, such as `Song.id.lrc` or `Song.ja.lrc`, with the same times as the original. The translate button below the lyrics lets you pick one.

Some `.lrc` files from lyric sites already carry a translation and a romanization for every line, in hidden `[x-translation:…]` and `[x-romaji:…]` tags. ForYou shows them under the lyric, and the translate button below the lyrics shows or hides them. Translations that only repeat the original line are left out.

### Covers

ForYou uses the picture embedded in the song first. If there isn't one, it looks for `cover.jpg`, `folder.jpg` or `front.jpg` (or `.png`) in the song's folder.

You can also pick your own picture for any song, album, artist or playlist with **Change cover** in its menu. For an album, choose whether the cover goes on every song or only on songs that have none. ForYou keeps a copy of the picture; your music files are never changed. **Use original cover** brings the old one back.

## Privacy

ForYou collects nothing. The only internet connection it makes is to GitHub, to check for a new version and, when you tap Update on Android, to download it. It sends nothing about you or your music. The full statement is in the app under **Legal**.

On Air rooms stay on your own Wi-Fi and are off until you open or join one. While yours is open, other devices on that Wi-Fi can see its name, how many people are in it and the song that's playing. What people in a room send each other isn't encrypted, so use a network you trust, and share only music you're allowed to share.

## Building from source

You need Flutter 3.44 or newer (Dart 3.12).

```sh
git clone https://github.com/melodimistis/foryou_music.git
cd foryou_music
flutter pub get
flutter run
```

For Linux you also need the usual Flutter desktop packages plus mpv's development files:

```sh
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev libmpv-dev
```

Run the tests with `flutter test`.

Release builds for Android are signed with a key that is not part of this repository. Without `android/key.properties`, `flutter build apk --release` falls back to the debug key, which is fine for trying things out but can't update an installed official build.

## Soon Feature

Planned for the next updates. These are plans, not promises, and none of them will hold up other releases.

- **The equalizer on Linux.**
- **A better output picker** for headphones and speakers, in ForYou's own style.
- **More of Yoru**: its own artwork and voice, and an ambient mode.
- **Smaller Android downloads**, with a separate file for each type of phone.
- **Your own music server**, so the library you host at home (Navidrome, Jellyfin and the like) can play here too.

## Reporting problems

Many answers are already in the app under **Settings > Help**. If yours isn't, open an issue on [GitHub Issues](https://github.com/melodimistis/foryou_music/issues). **Settings > Help > Copy app info** copies your app version and system details so you can paste them into the report.

For anything else, message the developer on Telegram: [xe](https://t.me/melodimistis). Want to become part of Yoru's family? Talk about music and share ideas with other listeners on Telegram: [foryoumusic.gg](https://t.me/foryoumusicgg).

## License

ForYou Music is free software under the GNU General Public License version 3 only (GPL-3.0-only). See [LICENSE](LICENSE).

The ForYou Music name, logo and the Yoru character are not covered by the GPL. If you fork the project, please give it a different name and logo. The Inter, Galmuri, Jacquard 24, Meie Script and Young Serif fonts are under the SIL Open Font License 1.1 (`assets/fonts/OFL.txt`, `assets/fonts/Galmuri-OFL.txt`, `assets/fonts/Jacquard-OFL.txt`, `assets/fonts/MeieScript-OFL.txt`, `assets/fonts/YoungSerif-OFL.txt`). Licenses of the packages ForYou uses are listed in the app under **Legal > Third-party licenses**.

---

<p align="center">Develop & Maintenance with <a href="https://github.com/melodimistis">melodimistis</a></p>
