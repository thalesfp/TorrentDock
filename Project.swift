import ProjectDescription

let homebrew = "/opt/homebrew/opt"

let project = Project(
    name: "TorrentDock",
    packages: [
        .local(path: "Core"),
    ],
    settings: .settings(base: [
        "SWIFT_VERSION": "6.0",
        "MACOSX_DEPLOYMENT_TARGET": "27.0",
        "MARKETING_VERSION": "0.0.0",
        "CURRENT_PROJECT_VERSION": "1",
        "CODE_SIGN_IDENTITY": "-",
        "CODE_SIGN_STYLE": "Manual",
        "ENABLE_HARDENED_RUNTIME": "NO",
    ]),
    targets: [
        .target(
            name: "TorrentDock",
            destinations: .macOS,
            product: .app,
            bundleId: "com.thalesfp.TorrentDock",
            deploymentTargets: .macOS("27.0"),
            infoPlist: .extendingDefault(with: [
                "CFBundleShortVersionString": "$(MARKETING_VERSION)",
                "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)",
                "LSApplicationCategoryType": "public.app-category.utilities",
                "CFBundleURLTypes": [
                    ["CFBundleURLName": "Magnet link", "CFBundleURLSchemes": ["magnet"]],
                ],
                "CFBundleDocumentTypes": [
                    [
                        "CFBundleTypeName": "BitTorrent file",
                        "CFBundleTypeRole": "Viewer",
                        "LSHandlerRank": "Alternate",
                        "LSItemContentTypes": ["org.bittorrent.torrent"],
                    ],
                ],
                "UTImportedTypeDeclarations": [
                    [
                        "UTTypeIdentifier": "org.bittorrent.torrent",
                        "UTTypeDescription": "BitTorrent file",
                        "UTTypeConformsTo": ["public.data"],
                        "UTTypeTagSpecification": [
                            "public.filename-extension": ["torrent"],
                            "public.mime-type": ["application/x-bittorrent"],
                        ],
                    ],
                ],
            ]),
            sources: ["App/Sources/**"],
            resources: ["App/Resources/AppIcon.icon"],
            dependencies: [
                .target(name: "Engine"),
                .package(product: "Core"),
            ],
            settings: .settings(base: [
                "LIBRARY_SEARCH_PATHS": [
                    "\(homebrew)/libtorrent-rasterbar/lib",
                    "\(homebrew)/openssl@4/lib",
                ],
                "OTHER_LDFLAGS": ["-ltorrent-rasterbar", "-lssl", "-lcrypto", "-lc++"],
                "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
                "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "",
            ])
        ),
        .target(
            name: "Engine",
            destinations: .macOS,
            product: .staticFramework,
            bundleId: "com.thalesfp.TorrentDock.Engine",
            deploymentTargets: .macOS("27.0"),
            sources: ["Engine/Sources/**/*.mm"],
            headers: .headers(public: ["Engine/Sources/**/*.h"]),
            settings: .settings(base: [
                "HEADER_SEARCH_PATHS": [
                    "\(homebrew)/libtorrent-rasterbar/include",
                    "\(homebrew)/boost/include",
                    "\(homebrew)/openssl@4/include",
                ],
                "CLANG_CXX_LANGUAGE_STANDARD": "c++20",
                "GCC_ENABLE_CPP_EXCEPTIONS": "YES",
                "GCC_PREPROCESSOR_DEFINITIONS": [
                    "$(inherited)",
                    "TORRENT_LINKING_SHARED",
                    "BOOST_ASIO_NO_DEPRECATED",
                    "BOOST_SYSTEM_USE_UTF8",
                    "TORRENT_ABI_VERSION=2",
                    "TORRENT_USE_OPENSSL",
                    "TORRENT_USE_LIBCRYPTO",
                    "TORRENT_SSL_PEERS",
                    "OPENSSL_NO_SSL2",
                    "OPENSSL_NO_SSL3",
                    "OPENSSL_NO_TLS1",
                    "OPENSSL_NO_TLS1_1",
                    "OPENSSL_NO_DTLS1",
                ],
            ])
        ),
    ]
)
