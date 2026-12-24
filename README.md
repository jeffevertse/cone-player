<img src="docs/images/icon.png" width="128" alt="Cone Player icon">

# Cone Player

A redesigned media player for macOS: VLC's playback engine with a SwiftUI interface built to the [VLC Redesign (Community)](https://www.figma.com/design/RS3geALGlV2J0HCIo5hK5N/VLC-Redesign--Community-) Figma file.

Cone Player is an independent project. It is not affiliated with or endorsed by VideoLAN. "VLC" is a trademark of VideoLAN.

## Screenshots

![Library with miniplayer](docs/images/library.png)

| Music | Video |
| --- | --- |
| ![Music player](docs/images/player-music.png) | ![Video player](docs/images/player-video.png) |

![Audio settings with equalizer](docs/images/settings-audio.png)

## What works today

- Plays any video or audio file VLC can play (File › Open, drag and drop, or Open With in Finder)
- Local network: the Network section finds UPnP/DLNA servers, Windows (SMB) shares and Bonjour services, and lets you browse and play their files (asks for a user name and password when a share needs one, and can remember it in the Keychain)
- Network streams: File › Open Network Stream… (⌘N) for http(s), HLS, rtsp, rtmp, udp, srt and more; the Network section lists recent streams
- Home: Continue Watching, Recently Added and your playlists at a glance
- Library of videos and music from `~/Movies`, `~/Music` and any folders you add in Settings › Library, browsable by folder with a breadcrumb and back/forward, as a grid or list, with Quick Look thumbnails and search; sort by watched, date added, title, artist, album, track, disc or location
- Right-click menus: files (Add to Queue, Mark as Watched, Add to Playlist, Go to Folder, Properties), folders (Play, Shuffle, Add to Queue), playlists (Play, Shuffle, Add to Queue) and the player (playback, video fit, audio and subtitle tracks)
- Resume playback: remembers where you stopped, offers "You've watched till …" (or resumes automatically, per Settings), and shows progress bars and dimmed names for watched files
- Recent: everything you've played, newest first, including files outside Movies/Music (kept reachable with security-scoped bookmarks)
- Playlists: create, rename and delete; add files from the right-click menu; Play All plays the playlist in order
- Recording: the record button or ⌘R saves what's playing (files or streams) to Movies › Cone Player Recordings, without re-encoding
- Floating miniplayer over the library with a live video preview
- Player screens from the Figma: video, and "Player – Music" with blurred artwork and waveform progress bar
- Controls hide while a video plays and the pointer rests (Settings › Interface: always, in full screen only or never, after 2–10 s); moving the pointer brings them back. Never while paused or with VoiceOver on
- Control bar: previous/next through the library list, ±10s, play/pause, seek, VLC's 0–200% wedge volume, audio track and subtitle menus, queue
- Favorites (right-click a file, the player or the control bar's Favorite item) show on Home; Export Playlist… saves a playlist as an .m3u8 file; Add Audio Track… plays an extra audio file (a dub, a commentary) with a video, every time it plays
- Profiles (File › Profile, or Settings › Profiles): named sets of all settings, such as Movies or Music, to switch between. A new profile starts as a copy of the current one; Recent, resume points and playlists are shared
- Repeat (Off, All, One; ⌘L) and Shuffle (⌥⌘S) in the Playback menu, Control Center and as control bar items. Shuffle keeps the current item playing and shuffles the rest; the queue list shows the play order
- Customize Control Bar (View menu, the bar's right-click menu, or Settings › Interface): one row, or two rows with the seek bar on top, and drag items such as Stop, Replay, Playback Speed, Full Screen, the title or folder name into its left, centre and right groups. Right-click an item for the same commands without dragging
- English and Dutch: Cone Player follows the Mac's language, or Settings › Interface › Language picks English or Nederlands. The window and Settings switch at once; the menu bar follows the next time the app opens. All text is in String Catalogs (`ConePlayer/Resources/Localizable.xcstrings`, and `InfoPlist.xcstrings` for the Info.plist texts)
- Light theme and accent colours: Settings › Interface › Theme switches between Dark (the original design), Light (a clean white) and System, and Accent color picks one of the Figma's nine colours (orange is the original)
- Welcome window on a new install: a folder to start with, theme and colour, and the basic shortcuts; Help › Welcome to Cone Player shows it again
- Add Subtitles: for one video (its menu, or the player's Subtitles menu) tick subtitle files from anywhere; for a folder or playlist, choose a folder of subtitles and each video gets the one with its name or episode number (S01E02). They load every time the video plays
- Negate colors: Settings › Video › Effects. VLC reads video filters only when it starts, so changing it restarts VLC and the video carries on where it was. The Figma's other effects can't be done with VLCKit 4.0.0-b1 (see Effects.swift)
- Settings (⌘,): Library (add folders, rescan), Privacy (history on/off, clear), Performance (hardware decoding), Recording, Keyboard Shortcuts, Interface (theme, start screen, grid/list, miniplayer), Video (fit, aspect ratio, deinterlace, color adjustments), Network (stream caching, keep streams in Recent), plus continue where you left off (Ask/Always/Never), playback speed, jump interval, auto-play next, audio and subtitle delay, subtitle size, preferred audio/subtitle language, and VLC's 10-band equalizer with presets
- Volume and media keys: the volume control is your Mac's volume, so the keyboard's volume and mute keys, Control Center and the menu bar move it; play/pause and next/previous media keys, AirPods and Control Center's Now Playing control Cone Player
- Keyboard: Space play/pause, ⌘← / ⌘→ jump 10s, ⌥⌘← / ⌥⌘→ previous/next, ⌘1 Library, ⌘2 Player, ⌘[ / ⌘] back/forward, ⌘F search, ⌘N open stream, ⌘↑ / ⌘↓ / ⌥⌘↓ Mac volume and mute, ⌘. stop
- Keyboard shortcuts can be changed in Settings › Controls › Edit Keyboard Shortcuts…, including single keys (F for full screen by default), which work whenever you're not typing; a key taken from another action leaves that one without

Planned next: Developer ID signing and notarization.

## Design notes

Colors, sizes and typography come from the Figma file via its API; the tokens live in [`Theme.swift`](ConePlayer/Sources/Theme.swift). Where the Figma follows Windows conventions, the app follows macOS instead:

- Window controls are the standard traffic lights on the left.
- The Figma's "…" app menu is the macOS menu bar.
- Icons are SF Symbols that match the Figma's line icons.
- The app mark is an orange play glyph, not VLC's cone.

## Building

Requirements: a Mac with Apple silicon and macOS 26+, Xcode 26+, [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`). Cone Player is Apple silicon only from 0.4.0: VLCKit's Intel code made up more than half the app. Intel Macs can keep using 0.3.4, the last universal version, and the update feed doesn't offer them later versions. Macs on macOS 15 can keep using 0.4.2.

```bash
xcodegen generate
open ConePlayer.xcodeproj
```

Then run the **ConePlayer** scheme. The Xcode project is generated from `project.yml`, so edit that rather than the project file.

The app signs with an Apple Development certificate from team `2C39YHVFA2` (set in `project.yml`). A stable signature lets macOS remember the Movies/Music permission between builds. To build under another team, change `DEVELOPMENT_TEAM`.

### App icon

The icon is vector artwork in `design/icon/`: `ConePlayerIcon.svg` (the app icon) and `ConeMark.svg` (the cone alone, used in the window). After editing either, regenerate the asset catalog with `scripts/make-icon.sh` (needs `brew install librsvg`). The cone lies on its side so it doubles as a play button and doesn't resemble VLC's traffic cone.

### Updates

Cone Player updates itself with [Sparkle](https://sparkle-project.org): it checks once a day (Settings › Updates) and asks before installing, and *Cone Player › Check for Updates…* checks right away. The update feed is published on the public [cone-player-releases](https://github.com/jeffevertse/cone-player-releases) GitHub Pages site and points to the DMGs on this repository's GitHub Releases. The feed and every DMG are signed with an EdDSA key kept in the maintainer's Keychain (account `cone-player`).

### Releasing

`scripts/release.sh` archives a Release build, exports it signed with the Developer ID certificate, checks the signature and builds a signed `build/release/ConePlayer-<version>.dmg`. Add `--notarize` to submit the DMG to Apple's notary service and staple the result:

```bash
scripts/release.sh --notarize    # build, sign, notarize, staple
scripts/release.sh --publish     # all of that, then publish to the update feed and GitHub Releases
```

Before `--publish`, bump `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `project.yml` (Sparkle compares build numbers), write the update notes in `release-notes/<version>.html`, and commit and push. `--publish` checks first that the working tree is clean, that `HEAD` is `origin/main` and that the version has no GitHub Release yet. After notarizing it tags `HEAD` as `v<version>`, creates the GitHub Release with the DMG, its SHA-256 and the update notes, and checks the uploaded file. Then it publishes the feed for that version and the two before it, with download links to their GitHub Releases; the feed repository holds only `appcast.xml`. If publishing the feed fails, fix the cause and run `scripts/release.sh --feed` to redo only that step.

After publishing, check that an older copy updates itself from the live feed:

```bash
scripts/test-update.sh            # from 0.3.4; --from <version> for another
```

It puts that version's app from its GitHub Release in `build/e2e`, runs it, chooses Check for Updates…, installs through Sparkle's windows and checks the relaunched copy is the feed's latest version. It drives the test copy by its process ID through Accessibility, so a copy in /Applications isn't touched; the terminal needs Accessibility access.

Notarizing uses a Keychain profile named `ConePlayer`, created once with `xcrun notarytool store-credentials "ConePlayer" --apple-id <apple-id> --team-id 2C39YHVFA2`. The app bundles its own license and those of VLCKit and Inter in `Contents/Resources/Licenses`.

### Tests

Unit tests (Swift Testing) cover the media item model, playback history and resume rules, playlists, settings persistence and equalizer presets, folder navigation, stream address validation, routing opened files to the window, taking the duration from VLC's length event, and that both languages are in the app and switch at once. Unit tests run in English whatever the Mac's language. Run them with ⌘U in Xcode, or:

```bash
xcodebuild test -project ConePlayer.xcodeproj -scheme ConePlayer -destination 'platform=macOS'
```

UI tests (XCUITest) launch the app and click through Home, the sidebar sections, creating a playlist, the network stream dialog and the Settings panes. They also open silent audio files in the running app, as Finder does, to check that they play in the one window and are queued, and they check the library header's position in a window and in full screen. One switches the language from Dutch to English and back in Settings. They start the app with `-UITesting YES`, which makes it use separate, empty preferences and skip scanning Movies/Music, and with `-AppleLanguages (en)`, so they run in English on a Mac set to another language.

Both kinds of tests use their own preferences, so running them doesn't touch your history, playlists or settings.

### Notes

- Playback uses [VLCKit](https://code.videolan.org/videolan/VLCKit) 4.0.0-b1 via Swift Package Manager. VLCKit 4 is in beta.
- Video uses VLC's `samplebufferdisplay` output (AVSampleBufferDisplayLayer). The default OpenGL output crashes on current macOS with this VLCKit build.
- The music waveform is decorative; it doesn't come from the audio.

## License

Cone Player is licensed under the GNU GPL v3 or later (see [LICENSE](LICENSE)). VLCKit is licensed under the LGPL v2.1 or later. The bundled [Inter](https://rsms.me/inter/) font is licensed under the SIL Open Font License 1.1 (see `ConePlayer/Resources/Fonts/Inter-LICENSE.txt`).
