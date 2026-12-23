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

## Requirements

- Apple silicon Mac with macOS 27
- Xcode 27
- [Homebrew](https://brew.sh)

## Install

There is no prebuilt download yet. Build from source:

```sh
git clone https://github.com/thalesfp/TorrentDock.git
cd TorrentDock
make setup    # installs libtorrent, OpenSSL, Boost, mise and Tuist
make install  # builds the app and copies it to /Applications
```

The app uses the Homebrew libraries at runtime, so keep them installed.

## Development

| Command | Action |
| --- | --- |
| `make run` | Build and open the Debug app |
| `make test` | Run the Core unit tests |
| `make generate` | Generate the Xcode project |
| `make clean` | Remove build output and the generated project |

- `App`: SwiftUI and AppKit interface
- `Core`: Swift package with the app logic and tests, no libtorrent dependency
- `Engine`: Objective-C++ wrapper around libtorrent

Tuist generates the Xcode project. Edit `Project.swift`, not the project file. See [docs/architecture.md](docs/architecture.md) for the design.

## License

[MIT](LICENSE). TorrentDock uses [libtorrent](https://www.libtorrent.org) (BSD-3-Clause).
