# MossClientDB

`MossClientDB` is the shared persistence layer for Mosavi clients. It provides
WCDB-backed entities, operators, full-text search tables, account-scoped
database lifecycle management, and database change notifications.

The target preserves the existing database paths, table names, column
definitions, and cipher configuration used by the client applications.

## Structure

```text
MossClientDB/
├── Base/                    # Table names, errors, shared values, and notifications
├── Entities/
│   ├── Channel/             # Channel metadata and members
│   ├── FTS/                 # Full-text search entities
│   ├── Message/             # Messages, extras, and notification payloads
│   └── Moments/             # Posts, replies, likes, privacy, and interactions
├── Message/                 # Database-related message event helpers
├── Messaging/               # Persisted message tag payloads
├── Operator/
│   ├── Channel/             # Channel reads and writes
│   ├── FTS/                 # Full-text search queries and maintenance
│   ├── Group/               # Groups, applications, keys, and Gift Wrap records
│   ├── Message/             # Message queries and mutations
│   └── Moments/             # Moments persistence operations
├── TextParsing/             # Persisted parsed-text format and compatible parsing
├── AccountDatabaseCipher.swift
├── DatabaseEnvironment.swift
└── UserDatabaseHelper.swift # Initialization, table creation, transactions, and deletion
```

## Dependencies

| Product | Purpose |
| --- | --- |
| `MossClientCore` | Shared MSLogger output |
| `MossKit` | Shared helpers used by the migrated database implementation |
| `WCDBSwiftDynamic` | SQLite access, table mapping, FTS, and database cipher support |
| `MossNostrKit` | Nostr message event types used by database helpers |

## Integration

Import the database product directly when using persistence APIs or their
persisted models:

```swift
import MossClientDB
```

Configure host-provided behavior before initializing an account database:

```swift
DatabaseEnvironment.configure(
    shouldEnableCipher: true,
    errorReporter: { error in
        // Forward to the host application's error reporter.
    }
)
```

`MossClientDB` records logs directly with Core's MSLogger. It does not depend on
an application target or analytics service. The host configures database cipher
behavior and error monitoring through `DatabaseEnvironment`.

## Account Database Lifecycle

Initialize the database after the current account key pair is available, then
create all registered tables:

```swift
let database = UserDatabaseHelper.shared
database.initialize(
    pubkey: keyPair.publicKeyHex,
    privateKey: keyPair.privateKeyHex
)
database.createTables()
```

Each account database is stored at:

```text
Documents/wcdb/<pubkey>/database.db
```

- `pubkey` isolates the database directory for each account.
- When `DatabaseEnvironment.shouldEnableCipher` is enabled, the WCDB cipher key
  is derived from `privateKey` (hex) with HKDF-SHA256 (salt `moss-db-v1`, info
  bound to `pubkey`). The private key itself is never used as the cipher key.
- Opening is fail-closed: if SQLCipher is unavailable, the derived key cannot
  open the database, or the file is still plaintext, no database is opened and
  nothing falls back to plaintext. Existing files are never deleted.
  `open(pubkey:privateKey:)` throws `AccountDatabaseCipher.CipherError`;
  `initialize(pubkey:privateKey:)` leaves `database` as `nil` and reports the
  error through `DatabaseEnvironment.capture(_:)`.
- Databases created by earlier versions (plaintext, or keyed with the raw
  private key) are not migrated and cannot be opened by this version.
- Call `clear()` when releasing or switching the active account. This clears
  the shared in-memory database state without deleting files.
- Call `deleteUserDatabase(pubkey:)` to remove one account database, or
  `deleteAllUserDatabases()` to remove all account database directories.

The package exposes both `UserDatabaseHelper.shared` and the compatibility
accessor `userDatabaseHelper`. Do not cache a `Database` instance or account
pubkey across account switches; resolve them from the helper when needed.

## Registered Tables

Regular tables are registered in `UserDatabaseHelper.models`. They cover user
metadata, contacts, relationships, chats, messages, groups, channels, server
metadata, tasks, and Moments data.

Full-text search tables are registered in
`UserDatabaseHelper.virtualModels`:

- `messageFTS`
- `userNameFTS`
- `groupMemberFTS`
- `groupNameFTS`
- `channelNameFTS`
- `serverNameFTS`

Not every `TableCodable` type under `Entities` represents an independently
created table. The `models` and `virtualModels` registries are the source of
truth for table creation.

## Operators and Transactions

Database operators inherit from `BaseOperator` and resolve the active database
and account pubkey through `UserDatabaseHelper`.

Use `UserDatabaseHelper.run(transaction:)` for atomic writes across multiple
tables:

```swift
try UserDatabaseHelper.run { transaction in
    // Perform related writes with the transaction handle.
}
```

The database must be initialized before an operator or transaction is used.
For high-volume updates, operators can use `BaseOperator.debouncer` to
coalesce UI refresh notifications.

## Change Notifications

Database notifications are defined as `Notification.Name` extensions. Common
notifications include:

- `.UserMetadataEntityDidUpserted`
- `.ContactRelationShipDidUpserted`
- `.ContactDidUpserted`
- `.NewMessageDidReceived`, `.MessageDidUpdated`, `.MessageDidDeleted`
- `.ChatDidUpserted`, `.ChatMetadataDidUpserted`
- `.GroupMetadataEntityDidUpserted`, `.GroupMemberDidUpserted`
- `.ChannelMetadataEntityDidUpserted`, `.ChannelMemberDidUpserted`

Check each notification definition before observing it. The associated
`object` is notification-specific and may be an identifier, an entity, or
`nil`.

## Adding a Regular Table

1. Add a `TableCodable` entity under `Entities`.
2. Add its stable table name to `DatabaseTableName` or the relevant constants
   extension.
3. Register the table name and entity type in `UserDatabaseHelper.models`.
4. Add or extend an operator for database access.
5. Define and post a database notification only when clients need to react to
   the change.

For an FTS table, use `DatabaseVirtualTableName` and `virtualModels`, then keep
the FTS rows synchronized when the source table is inserted, updated, or
deleted.

Schema, table name, column, cipher, and migration changes can affect existing
on-device data. Preserve backward compatibility and add focused tests for any
such change.
