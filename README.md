# MossClientCore

Shared, non-UI client foundations for the Mosavi iOS app.

## Scope

`MossClientCore` provides the shared, non-UI foundations used by the Mosavi
clients. Shared implementation is extracted from application targets
incrementally while preserving existing behavior, data formats, error
semantics, and call ordering.

Application UI, branding, credentials, and product-specific orchestration
remain in the App targets.

## Products

| Product | Scope |
| --- | --- |
| `MossClientCore` | File encryption/decryption, encrypted-file layout, key derivation, chunked file I/O, shared app/network listeners, and MSLogger |
| `MossClientNet` | HTTP/Gateway, signing, uploads/downloads, media access/caches, and encrypted-media playback |
| `MossClientDB` | WCDB-backed entities, operators, persisted message and text models, FTS, notifications, and account database lifecycle |
| `MossClientRelay` | Client-specific Nostr event processing and Relay orchestration |

See the [MossClientCore target README](Sources/MossClientCore/README.md) for
the file foundations, the [MossClientNet README](Sources/MossClientNet/README.md)
for networking/resource access and host integration, the
[MossClientDB README](Sources/MossClientDB/README.md) for database integration
and maintenance guidance, and the
[MossClientRelay README](Sources/MossClientRelay/README.md) for Relay
environment, lifecycle, and host-bridge integration.

`MossClientNet` depends on `MossClientCore`; `MossClientRelay` consumes Core, Net, and DB,
while DB uses Core for logging and ClientUI consumes Core and Net. Core never depends on Net.

## Dependencies

| Package | Product | Use |
| --- | --- | --- |
| [MossKit](https://github.com/MosaviOrg/MossKit) | `MossKitExtension`, `MossKit` | Extension-safe Core utilities and shared helpers for other targets |
| [MossNostrKit](https://github.com/MosaviOrg/MossNostrKit) | `MossNostrKit`, `MossNostrKitRelay` | Nostr event types, protocol parsing, Relay transport, and client message processing |
| [logger-ios](https://github.com/planetary-social/logger-ios) | `Logger` | Core file logging through CocoaLumberjack |
| [Reachability.swift](https://github.com/ashleymills/Reachability.swift) | `Reachability` | Core app-wide network status monitoring |
| [WCDB](https://github.com/Tencent/wcdb) | `WCDBSwiftDynamic` | Database storage, FTS, and cipher integration |
| [SDWebImage](https://github.com/SDWebImage/SDWebImage) | `SDWebImage` | Net image loading and caching, upload image processing, and video cover caching |
| [KTVHTTPCache](https://github.com/MosaviOrg/KTVHTTPCache) | `KTVHTTPCache` | HTTP media caching used directly by shared encrypted-file workflows |
| [Alamofire](https://github.com/Alamofire/Alamofire) | `Alamofire` | HTTP transport and underlying network error mapping for `MossClientNet` |
| [Moya](https://github.com/Moya/Moya) | `Moya` | Target-based Gateway request and plugin infrastructure for `MossClientNet` |

Transitive dependency licenses are listed in
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Requirements

- iOS 15 or later
- Xcode 15 or later
- Swift 5.9 or later
- Swift Package Manager

## Installation

Both `MossKit` products use the remote `MosaviOrg/MossKit` package at exactly
`2.0.0`, consistently with the App and ClientUI. `Package.resolved` pins its
commit.

During local development, add this directory as a local Swift package:

```text
MossClientCore/
```

Import only the products required by the target:

```swift
import MossClientCore
import MossClientNet
import MossClientDB
import MossClientRelay
```

## Security

- Keep credentials, production configuration, and private infrastructure out
  of code intended for public migration.
- Preserve published data formats and security behavior across client
  implementations.
- Validate trust-critical changes with deterministic and round-trip tests.

## Development

Follow [CONTRIBUTING.md](CONTRIBUTING.md) for contribution and validation
requirements.

Build and test the package with:

```bash
xcodebuild build \
  -scheme MossClientCore \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO

xcodebuild test \
  -scheme MossClientCore \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  CODE_SIGNING_ALLOWED=NO
```

## Example

The [Example](Example) directory contains an interactive file-encryption and
decryption demo that integrates `MossClientCore` as a local Swift package. Open
`Example/MossClientCoreExample.xcodeproj`, select the
`MossClientCoreExample` scheme to run the app, or press Command-U to run the
shared package test suite.

## License

Copyright (C) 2026 Mosavi

MossClientCore is licensed under the GNU Affero General Public License v3.0.
See [LICENSE](LICENSE). Third-party dependencies remain subject to their
applicable upstream terms; see
[Third-Party Notices](THIRD_PARTY_NOTICES.md).

## Code of Conduct and Trademarks

Everyone taking part in this project is expected to follow the
[Code of Conduct](CODE_OF_CONDUCT.md). "Mosavi", the Mosavi logo, and the
Mosavi app icons are trademarks and are not licensed under the AGPL; see
[TRADEMARKS.md](TRADEMARKS.md) before publishing a fork.
