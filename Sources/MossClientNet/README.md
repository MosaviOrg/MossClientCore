# MossClientNet Target

The `MossClientNet` target owns shared networking and remote-resource access:
HTTP APIs, Gateway transport and signing, environment URLs, uploads, downloads,
image/video access, media caches, and encrypted-media playback. It depends on
`MossClientCore` for file encryption, encrypted-file layout, chunked file I/O,
and shared app/network listeners.

This target is part of the `MossClientCore` package. See the
[repository README](../../README.md) for the package scope and design rules.

## Structure

```text
MossClientNet/
├── Environment/    # Host environment, URLs, and connectivity probes
├── HTTP/           # API targets, models, plugins, and request services
├── Gateway/        # WebSocket transport, lifecycle, messages, and DNS
├── Auth/           # Gateway/resource signing and server public-key cache
├── Upload/         # Upload APIs, Service, MediaBundle, and Multipart
└── Media/          # Image/video access, resource URLs, Cache, and EncryptedFile
```

## Dependency Boundary

`Environment/NetworkTool.swift` provides environment URLs and Gateway URL construction
from the single domain supplied by the host through `NetworkEnvironmentDelegate`.
The SDK does not inspect App brands or bundle names.
Bind the delegate with
`NetworkEnvironment.setDelegate(_:)` before environment initialization or
logging SDKs read URLs. Configure the request Provider at its existing startup
step.

`MossClientNet` currently depends on `MossClientCore`, `MossKit`, `MossNostrKit`,
`MossNostrKitRelay`, `SDWebImage`, `KTVHTTPCache`, `Moya`,
and `Alamofire`. Endpoints, the API key, the file-encryption salt, and failure
reporting are supplied by the host through `NetworkEnvironmentDelegate`; the SDK
does not read production configuration.
Core owns the Reachability-backed shared network listener. KTV is a direct
package dependency so shared encrypted-file workflows can use its cache APIs
without a host bridge. The target does not depend on `MossClientDB` or
`MossClientRelay`, so Relay can consume networking without a reverse dependency into Relay or persistence.

Import the product directly:

```swift
import MossClientNet
```

## HTTP Media Cache

`KTVCacheService` owns the shared KTV proxy, complete-file cache lookup, and
preload lifecycle. App and encrypted-file workflows use the exported
`ktvCacheService` singleton directly; no host bridge is required for KTV APIs.

`Media/Cache/VideoCacheDownloadController.swift` coordinates KTV and asynchronous
cache tasks, cancellation, progress throttling, and completion callbacks. Import
`MossClientNet` at call sites. It obtains signed headers through
`RemoteResourceRequestSigner` after cancellation and task setup, and records logs
directly with Core's MSLogger. Tasks retain the
0.5-second progress throttle and main-thread callbacks; cancelled tasks do not
invoke completion callbacks.

Shared preview pages and cells, download overlays, alerts, and photo/Mac saving
belong to the separate `MossClientUI` package. Chat audio recording and playback,
audio sessions, playback preferences, and call coordination remain in the App.
Account access, User-Agent and device ID values, and business routing remain in
the host. Media permission UI and camera/photo selection
belong to `MossClientUI`; the host supplies the business condition for opening the
camera.

`Tests/MossClientNetTests/VideoCacheDownloadControllerTests.swift` covers
asynchronous completion and cancellation of pending progress and completion
callbacks.

## Network Base

`MossApiService` owns the common Moya request, response decoding, cancellation,
and error mapping behavior. The host supplies the encryption switch,
request metadata and the current account KeyPair through
`NetworkEnvironment`, and appends host plugins through its `Configuration`.
ClientNet owns the default Moya plugin pipeline, so business API targets can move
into this package incrementally without coupling the base service to App
configuration types.
`SortBodyPlugin` provides deterministic JSON body encoding, `EncryptBodyPlugin`
handles request and response body encryption and fails closed: if a body that
must be encrypted cannot be encrypted, the request is not sent and the caller
receives `EncryptBodyPluginError`. Host plugins still see the raw failure in
`didReceive`, with a `moss-encrypt-blocked://` URL. A response that carries the
`X-Content-ek` header but cannot be decrypted is also returned as an
`EncryptBodyPluginError` failure, never as the undecrypted body; responses
without the header pass through unchanged. `AuthPlugin` calls the SDK signer
with the target's KeyPair, `TracePlugin` adds request and root trace identifiers,
and `LogPlugin` records opt-in request logs with MSLogger.
`EncryptedMossApiTarget` applies the host's dynamic API-encryption setting to its
body-encryption marker and request headers.

`GatewayAuth.signRequest(urlRequest:keyPair:data:)` owns Gateway signature generation.
It reads the latest `apiKey`, `userAgent` and `deviceID`
from `NetworkEnvironmentDelegate`. API targets and Gateway WebSocket requests
provide their KeyPair directly, without a host signing callback. Missing URLs
retain the existing User-Agent-only update. The host supplies the latest account
through `NetworkEnvironmentDelegate.currentKeyPair`. Net signs resource requests
and preserves the missing-account error. Relay also calls the SDK signer directly
with its session KeyPair and reads the shared transport from
`GatewayEnvironment.current`. The host retains connection creation, ownership,
and lifecycle management.

Initialize the host environment and configure the network environment before loading
the host's base view controllers.

`DomainResolver.resolve(domain:completion:)` performs a synchronous system DNS
address lookup and returns numeric addresses through its completion handler.
`GatewayEnvironment` schedules diagnostics on a background queue with the existing
shared 60-second throttler. Diagnostic messages use Core's MSLogger.

## Images and Resource Authorization

`ImageTool` owns image loading, disk-cache checks and paths, and the existing
internal image-file inspection helpers. Remote media URLs are loaded as-is.
Photo/Mac saving belongs to `MossClientUI`.

`RemoteResourceURLBuilder` detects root-relative resource paths and converts them
to HTTP URLs using `NetworkTool.baseUrl` directly. Upload image services
and App resource consumers share this builder. Full URLs and nil inputs keep their
existing behavior, and path concatenation preserves slashes and query text.

`VideoTool` owns video cover generation, cache checks, and cache paths. Import
`MossClientNet` and call `fetchVideoCover(localPathURL:videoURL:completion:)`
directly. It retains the `VideoCoverCache` namespace and existing cache keys;
cached covers and local videos are handled before any remote authorization.

`VideoTool.signedPlayerItem(url:)` builds a remote playback item with resource
signature headers and the shared KTV proxy. If signature headers are unavailable,
it retains direct playback of the original URL. Shared preview controls, gestures,
observers, and view state belong to `MossClientUI`. Business playback flows remain
in the App.

`RemoteResourceRequestSigner` prepares resource requests and GET headers through
`NetworkEnvironment` using the current account KeyPair and SDK signer. All remote
resources continue to require signing. If authorization fails, the original request is
returned; `signedHeaders(url:)` returns nil unless a `Sign` header was generated.
The host retains account access and supplies User-Agent and device ID values.
Net generates Gateway signatures. No video-specific environment or per-call
header provider is required.

## Gateway WebSocket Transport

`GatewayEnvironment` owns the current logged-in Gateway runtime and exposes its
shared connection to host modules. Its internal `GatewayWebSocketManager`
observes app and network state, applies the reconnect policy, refreshes the
URL, and triggers domain diagnostics within Net.
`GatewayWebSocket` owns the physical task, connection state, ping timer,
per-task transport encryption, and top-level routing between Nostr array
messages and business object messages. It implements
`RelayWebSocketTransport`, allowing Relay consumers to reuse the same physical
connection while Call and host business adapters subscribe to the separate
business-message publisher. `GatewayBusinessMessageCenter` decodes the shared
Gateway business envelope and forwards Moments, Group Chat,
and Channel Chat payloads through `GatewayWebSocketPublisher.shared`.

The host configures `GatewayEnvironment` with ping and reconnect intervals through
`configure(configuration:)`. Gateway URLs come directly from `NetworkTool`.
The host still owns login lifecycle, Relay and Call
composition, and concrete business payload handling. Gateway request signing,
the dynamic API-encryption setting and bot public-key lookup reuse the
existing ClientNet network environment and security cache. Logging uses MSLogger.

## Encrypted File Download

`EncryptedRemoteDownloadService` owns authorized full-file and byte-range
downloads, HTTP response validation, incremental encrypted-chunk streaming,
KTV ciphertext caching, decrypted-file caching, and whole-file decryption. The
host provides its current account KeyPair through `NetworkEnvironment`; Net does
not depend on the host's account service, cache-directory implementation, or KTV API. Decrypted caches
remain isolated by account public key, while each cache key is derived from its
remote path.

## Encrypted Media Playback

`EncryptedStreamingPlayerItem` adapts encrypted remote media to AVFoundation.
Its internal resource loader maps AVPlayer plaintext ranges to encrypted chunk
ranges, streams and decrypts chunks, and keeps a bounded in-memory plaintext
cache for playback and seeking. The encrypted file Header remains authoritative
for chunk layout, while the initial prefetch size continues to use the host's
current encrypted-media chunk configuration.

## File Upload

`FileUploadService` owns queued multipart and media-bundle uploads. The host
injects upload sizes and concurrency limits through
`FileUploadEnvironment`. Resource URLs come from `NetworkTool.baseUrl`.
File preparation reads the latest salt from `NetworkEnvironmentDelegate.encryptedFileSalt`. Upload API calls reuse
`MossApiService` and `NetworkEnvironment` directly.

## Foundation Boundary and Tests

File encryption/decryption, file layout, key derivation, and chunked file reading
remain in [MossClientCore](../MossClientCore/README.md). Core does not depend on Net.
The shared app/network listeners also belong to Core. Net and the network
listener call MSLogger directly, preserving categories and message prefixes
without a host logging bridge or package-scoped callback.
Related network/resource tests are in `Tests/MossClientNetTests`; pure file tests
remain in `Tests/MossClientCoreTests`.
