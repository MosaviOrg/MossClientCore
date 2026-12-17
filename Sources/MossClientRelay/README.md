# MossClientRelay

`MossClientRelay` is the shared Relay business layer for Mosavi clients. It
builds on `MossNostrKit` and `MossNostrKitRelay` to provide account-scoped
Relay startup, subscriptions, event publishing and querying, Relay information
discovery, business event handling, and fetch queues.

The target also depends on `MossClientCore`, `MossClientNet`, and `MossClientDB`.
API-backed event queries reuse the shared network environment, while handlers persist received
events through the shared database entities and operators. Configure the shared
network environment and account database before Relay event handling starts.

## Architecture

```mermaid
flowchart TB
    Host["Host application"] --> Environment["RelayEnvironment"]
    Environment --> Bridge["RelayEnvironmentBridgeDelegate"]
    Host --> Client["RelayClient"]
    Client --> Pool["CommonRelayPool"]
    Host --> Gateway["GatewayEnvironment.current"]
    Gateway --> Transport["ExternalRelayTransport"]
    Pool --> Transport
    Transport --> Subscribers["CommonSubscriber / ChannelAggregateSubscriber"]
    Subscribers --> Publisher["RelayEventPublisher"]
    Publisher --> Handlers["RelayEventHandlerManager"]
    Handlers --> Database["MossClientDB"]
    Fetchers --> Network["MossApiService / NetworkEnvironment"]
    Senders["EventSend"] --> Pool
    Fetchers["EventGet / EventFetchQueue"] --> Pool
```

The two public runtime entry points have separate responsibilities:

- `RelayEnvironment` stores host-provided configuration, bridge access, and
  account-scoped fetch queues.
- `RelayClient` owns the current account's Relay pool, subscribers, handlers,
  and lifecycle.

## Structure

```text
MossClientRelay/
├── EventFetchQueue/        # Batched event and metadata recovery queues
├── EventGet/               # One-shot API or Relay event queries
├── EventProcessing/
│   ├── Handler/            # Business event validation and persistence
│   ├── RelayEventCreatedAtVerifier.swift
│   └── RelayEventPublisher.swift
├── EventSend/              # Event construction and publishing
├── EventSubscribe/         # Common and channel aggregate subscriptions
├── Message/                # Message encryption and version resolution
├── Network/
│   ├── GatewayQuery/       # API-backed Relay event queries
│   └── RelayInfo/          # NIP-11 Relay information discovery
├── Runtime/                # RelayClient lifecycle and CommonRelayPool
├── RelayEnvironment.swift
├── RelayEnvironment+Configuration.swift
├── RelayEnvironment+Convenience.swift
├── RelayEnvironment+FetchQueue.swift
├── RelayEventConstants.swift
└── RelayEnvironmentBridgeDelegate.swift
```

## Dependencies

| Product | Purpose |
| --- | --- |
| `MossClientNet` | Shared API service and network environment |
| `MossClientDB` | Shared entities, operators, and event persistence |
| `MossClientCore` | Shared MSLogger output |
| `MossKit` | Common client utilities |
| `MossNostrKit` | Nostr event, key, filter, and encryption types |
| `MossNostrKitRelay` | Relay pools, subscriptions, transports, and publishing |
| `Moya` | NIP-11 and Gateway Relay request targets |

## Host Integration

Import the Relay product directly:

```swift
import MossClientRelay
```

### Configure the environment

Configure the bridge and runtime constants before starting an account Relay
session:

```swift
RelayEnvironment.configure(bridgeDelegate: relayBridge)
RelayEnvironment.configure(
    configuration: .init(
        voiceCallMsgServerPubkey: voiceCallServerPubkey,
        batchChatFetchLimit: batchChatFetchLimit,
        batchChatFetchConcurrentCount: batchChatFetchConcurrentCount,
        maxBARMessageExpiredTime: maxBARMessageExpiredTime
    )
)
```

`RelayEnvironment` stores its bridge delegate weakly. The host must retain the
bridge for as long as Relay features are active.

Relay logs call Core's MSLogger directly with the relay category.
The bridge keeps application-specific services out of the package:

| Member | Host responsibility |
| --- | --- |
| `relayEnvironmentCurrentTimestamp` | Return the timestamp used to create events |
| `relayEnvironmentEventFetchMode` | Select `.api` or `.relay` for event queries |

Relay reads the shared Gateway transport from Net's public
`GatewayEnvironment.current` and signs requests with `GatewayAuth` and its session
KeyPair. The host retains connection creation, ownership, and lifecycle management.
Relay does not access Net's network delegate directly. An absent bridge retains
the unsigned-request fallback for request preparation.

Server public keys and Relay behavior limits are supplied through
`RelayEnvironment.Configuration`.

`GatewayEnvironment.current` must be available when `RelayClient.start()` runs.
The host continues to own the physical Gateway connection and should trigger the first
connection only after the Relay client and its listeners are configured.

### Start an account session

Initialize the account database first, then start the Relay client and create
the account-scoped fetch queues:

```swift
let database = UserDatabaseHelper.shared
database.initialize(
    pubkey: keyPair.publicKeyHex,
    privateKey: keyPair.privateKeyHex
)
database.createTables()

RelayClient.startWithConfig(
    .config().with(keyPair: keyPair)
)
RelayEnvironment.configureFetchQueues(keyPair: keyPair)
```

`RelayClient.start()` performs the following work in order:

1. Binds `CommonRelayPool` to the shared transport from `GatewayEnvironment.current`.
2. Configures `CommonSubscriber` and `ChannelAggregateSubscriber`.
3. Starts `RelayEventHandlerManager`.
4. Starts the common and channel aggregate subscriptions.

The host may observe `RelayClient.relayStateChanged` before initiating the
physical Gateway connection.

### Stop or switch accounts

Account-scoped state must be released before the account database is cleared:

```swift
RelayEnvironment.clearFetchQueues()
RelayClient.end()
UserDatabaseHelper.shared.clear()
gateway.stop()
```

`RelayClient.end()` resets its configuration, replaces the shared Relay pool,
and releases its subscribers and handler manager. `clearFetchQueues()` cancels
pending callbacks that could otherwise access a database belonging to a
different account.

## RelayClient Configuration

`RelayClientConfig` contains the active account key pair and startup switches:

| Property | Default | Behavior |
| --- | --- | --- |
| `keyPair` | `nil` | Identifies and signs for the active account |
| `startConfigSub` | `true` | Creates and binds the common subscribers |
| `startSub` | `true` | Starts the real-time subscriptions |
| `startHandler` | `true` | Starts business event handlers |

The switches allow a host-managed workflow to reuse selected Relay components
without starting the complete real-time session. Such workflows remain owned
by the host; `MossClientRelay` does not manage login, navigation, application
lifecycle, or recovery-task orchestration.

## Relay Pool

`RelayClient` owns one stable `CommonRelayPool` for the active account. In the
shared Gateway mode, the pool creates an external Relay around the transport from
`GatewayEnvironment.current`. Relay consumes Nostr messages from that transport but
does not own its physical connection lifecycle.

The request preparer calls `GatewayAuth` directly. Configure the Net network
environment to provide User-Agent and device ID values before Relay requests.
Without a session KeyPair or Relay bridge, the pool retains its unsigned
`URLRequest` fallback for the supplied URL.

Public pool access and compatibility operations are available through:

- `RelayClient.relayPool`
- `RelayClient.relayStateChanged`
- `RelayClient.connectRelayPool(urls:)`
- `RelayClient.addRelay(with:)`
- `RelayClient.removeRelay(with:)`
- `RelayClient.removeAllRelays()`

Dynamic Relay changes may be ignored by an external Relay pool because the
host Gateway owns its physical endpoint selection.

## Event Subscriptions and Processing

`CommonSubscriber` aggregates sent, received, direct-message, and group-event
filters. `ChannelAggregateSubscriber` uses an independent subscription for
the server-provided channel scope. Both publish received events through
`RelayEventPublisher`.

`RelayEventHandlerManager` starts the handlers for:

- chat extension attributes
- direct, group, channel, and Gift Wrap messages
- contact relationships
- deletions
- user metadata
- burn-after-read TTL events

Handlers validate and persist events through `MossClientDB`.
`RelayEventCreatedAtVerifier` prevents an older event from overwriting newer
state for the same business identifier.

Call `RelayClient.reSubscribeEvent()` to restart the common and channel
aggregate subscriptions without rebuilding the Relay pool or handlers.

## Event Queries and Fetch Queues

`EventsFetcher` and the concrete `EventGet` types support two query paths:

- `.relay` creates a one-shot subscription through the active Relay pool.
- `.api` queries the Gateway through `MossApiService` and the configured
  `NetworkEnvironment`.

An explicit fetch mode takes precedence over the host-selected mode. When no
account key pair is available, fetchers default to `.relay`.

`RelayEnvironment.eventsTagFetchQueue` and
`RelayEnvironment.metadataFetchQueue` batch repeated event recovery requests.
The compatibility accessors `eventsTagFetchQueue` and `metadataFetchQueue`
resolve the same environment-managed instances. Always call
`configureFetchQueues(keyPair:)` after the active Relay pool is ready, and call
`clearFetchQueues()` before switching accounts or releasing the database.

## Event Publishing

`EventSend` contains the shared builders and senders for metadata, contact
relationships, chat extension attributes, deletions, burn-after-read TTL,
account deletion, direct messages, group messages, channel messages, and
batched events.

Message senders use `MessageVersionResolver` for version tags and
`RelayEnvironment.currentTimestamp` for event timestamps. The host is
responsible for loading the applicable message-version rules before sending
messages.

Publishing goes through the active `CommonRelayPool`. Completion handling is
one-shot: a successful acknowledgement completes immediately, while failure
is returned only after all applicable relays fail or the operation times out.

## Extending Relay Behavior

When adding a new business event:

1. Add or update the event builder under `EventSend`.
2. Add the required real-time filter to the appropriate subscriber.
3. Route the event through `RelayEventPublisher`.
4. Add a `RelayEventHandlerProtocol` implementation when validation or
   persistence is required.
5. Register the handler in `RelayEventHandlerType`.
6. Confirm whether one-shot queries, fetch queues, or host-owned recovery
   workflows must also support the event.

Preserve event formats, subscription order, database semantics, and callback
ordering when moving or refactoring existing behavior.
