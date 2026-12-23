# Architecture

## Modules

- `Core` is a pure Swift package. It holds the file tree, the file selection, the torrent status, the ratio rule and the rules for the Trash. `TorrentStore` is the app state. It talks to the engine, the Trash and notifications through protocols, so the tests use fakes.
- `Engine` is Objective-C++. `TDSession` owns the `lt::session` and exposes only Objective-C types.
- `App` is the interface. `LibtorrentEngine` adapts `TDSession` to the `TorrentEngine` protocol from `Core`.

Commands go from `TorrentStore` to the engine. Events come back through an `AsyncStream<EngineEvent>`.

## libtorrent rules

- Torrents are never `auto_managed`. The app starts and stops them.
- The alert callback only signals. The main queue reads the alerts and copies their data into value types.
- Status comes from `post_torrent_updates()` once per second.
- Every torrent is added with `default_dont_download`, so no file downloads before the user chooses.
- A magnet link starts running to get its metadata. The engine pauses it when the metadata arrives. It does not use `stop_when_ready`, because libtorrent counts `downloading_metadata` as a downloading state.
- A `.torrent` file is added paused.
- The ratio limit is a `Core` rule, not a libtorrent setting. It pauses a torrent once per app session, so the user can resume it and continue to seed.

## Files on disk

- An incomplete file has the name `<name>.part`. The engine restores the name when the file is complete.
- The engine does not rename a file if its final name or its `.part` name already exists.
- libtorrent keeps pieces that belong to skipped files in `.<infohash>.parts`.
- "Move Files to Trash" uses the exact paths from libtorrent. If the torrent folder contains other files, only the torrent's own files move. The save folder never moves.

## Saved state

- Each torrent has one libtorrent resume file: `~/Library/Application Support/TorrentDock/<infohash>.resume`.
- There is no other torrent record. If no file has a priority above 0, the torrent still waits for a file selection.
- The engine saves after each change and every 30 seconds. On quit, the app waits until all saves finish.

## Interface

- The file picker uses `NSOutlineView`, because a SwiftUI `List` is too slow for torrents with thousands of files.
- The app continues to run when its window is closed.

## Build

- `Project.swift` and `Tuist.swift` are the source of truth. The Xcode project is generated and not committed.
- `mise.toml` pins the Tuist version. `Brewfile` lists the libraries.
- The OpenSSL version in `Project.swift` must match the version that Homebrew's `libtorrent-rasterbar` uses.
- The preprocessor definitions of `Engine` must match the `Cflags` in `libtorrent-rasterbar.pc`.
- App Sandbox and Hardened Runtime are off. The app is signed for local use only.
