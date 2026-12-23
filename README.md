<p align="center">
  <img src="docs/images/icon.png" width="128" alt="TorrentDock app icon">
</p>

<h1 align="center">TorrentDock</h1>

A simple BitTorrent client for macOS. Choose the files you want before the download starts.

<img src="docs/images/screenshot.png" width="900" alt="TorrentDock main window with three downloads and the file list of the selected torrent">

## Features

- Opens magnet links and `.torrent` files
- File picker with folders, a filter and size totals
- Change the file selection at any time
- Stops seeding at a 1.0 ratio
- Keeps the Mac awake during downloads and notifies you when they finish
- Moves only the torrent's own files to the Trash

Planned: menu bar item, peer list, time remaining, Dock badge, speed limits, a save folder per torrent and a configurable ratio.

## Install

You need an Apple silicon Mac with macOS 27.

With [Homebrew](https://brew.sh):

```sh
brew tap thalesfp/torrentdock
brew trust --cask thalesfp/torrentdock/torrentdock
brew install --cask torrentdock
```

Or download the latest DMG from [Releases](https://github.com/thalesfp/TorrentDock/releases/latest), open it and drag TorrentDock to Applications.

The app does not update itself. Run `brew upgrade --cask torrentdock` or check the releases page for new versions, which also bring security fixes for libtorrent and OpenSSL.

## Build from source

You need Xcode 27 and [Homebrew](https://brew.sh).

```sh
git clone https://github.com/thalesfp/TorrentDock.git
cd TorrentDock
make setup    # installs libtorrent, OpenSSL, Boost, mise and Tuist
make install  # builds the app and copies it to /Applications
```

## Development

| Command | Action |
| --- | --- |
| `make run` | Build and open the Debug app |
| `make test` | Run the Core unit tests |
| `make dmg` | Build a disk image of the Release app |
| `make generate` | Generate the Xcode project |
| `make clean` | Remove build output and the generated project |

- `App`: SwiftUI and AppKit interface
- `Core`: Swift package with the app logic and tests, no libtorrent dependency
- `Engine`: Objective-C++ wrapper around libtorrent

Tuist generates the Xcode project. Edit `Project.swift`, not the project file. See [docs/architecture.md](docs/architecture.md) for the design.

## License

[MIT](LICENSE). TorrentDock uses [libtorrent](https://www.libtorrent.org) (BSD-3-Clause) and [OpenSSL](https://www.openssl.org) (Apache-2.0).
