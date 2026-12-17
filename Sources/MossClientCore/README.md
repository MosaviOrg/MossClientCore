# MossClientCore Target

`MossClientCore` provides file encryption/decryption, key and nonce derivation,
encrypted-file layout and range parsing, chunked file I/O, and shared app/network
listeners and MSLogger. It depends on MossKitExtension, Reachability, logger-ios,
and platform frameworks. It does not depend on Net, Relay, DB, or ClientUI.

```text
MossClientCore/
├── FileCrypto/    # File crypto, derivation, header, layout, and range parsing
├── FileIO/        # Chunked file reading
├── Listener/      # App lifecycle and network status listeners
└── Logging/       # Shared MSLogger output
```

Network and resource access now belong to the sibling
[MossClientNet target](../MossClientNet/README.md). Use `import MossClientCore` for
file foundations and `import MossClientNet` for networking and media access.
The Package/repository name remains MossClientCore; no new repository is required.

## Shared Listeners

`AppStatusListener` observes app lifecycle notifications. `AppNetworkListener`
provides Reachability-backed status queries and weak delegate notifications.
Both belong to Core so their consumers do not need to depend on Net.

The network listener calls MSLogger before delegate notifications, retaining
the network category and message prefix without a package-scoped log callback.

## Shared Logging

`MSLogger` preserves the existing categories, OSLog subsystem, serial file-write
queue, and Logger/CocoaLumberjack backend. The host selects `MSLogger.mode` before
its first log: `.console` for Debug, `.fileWithDebug` for TestFlight, and `.file`
for Release. Core does not rely on the host-specific `TF` compilation condition.

App Group directory lookup, file-logger switching, locking, and rolling policy
remain in the host `MSLogger+AppGroupLogging` extension. Core does not require
an App Group identifier or a logging delegate. Net, DB, Relay, and ClientUI call
MSLogger directly. Error monitoring remains a separate host capability.

## File Encryption

The file-crypto implementation provides:

- streaming whole-file encryption and decryption;
- independent authenticated encryption for individual chunks;
- AES-256-GCM encryption with a separate nonce for every chunk;
- HKDF-SHA256 derivation of the file key and base nonce;
- deterministic file ID derivation from the file hash, chunk size, and
  caller-provided salt;
- encrypted byte-range calculation and incremental parsing for selected chunk
  ranges; and
- optional plaintext hash calculation during whole-file decryption.

The caller must provide a 32-byte derivation salt and is responsible for its
storage and distribution. `FileEncryptionResult.fileKey` must also be retained
outside the encrypted file because the file header does not contain the key or
derivation salt.

### Encrypted file layout

Each encrypted file contains:

1. A fixed 32-byte `FileCryptoHeader`.
2. The ciphertext for each plaintext chunk.
3. A 16-byte AES-GCM authentication tag immediately after each ciphertext
   chunk.

The header records the format version, plaintext chunk size, total chunk
count, original file size, and 12-byte base nonce. Integer fields use
big-endian byte order. Preserve this layout and the derivation rules when
changing the implementation because existing encrypted files depend on them.

### Whole-file encryption and decryption

```swift
let encryptor = FileChunkEncryptor()
let encrypted = try encryptor.encryptFile(
    sourceURL: sourceURL,
    destinationURL: encryptedURL,
    saltBytes: derivationSalt
)

let decrypted = try FileChunkDecryptor().decryptFile(
    sourceURL: encrypted.encryptedFileURL,
    destinationURL: decryptedURL,
    fileKey: encrypted.fileKey,
    verifyHash: true
)
```

Use `FileCryptoDerivation.mediaChunkSize` when a smaller chunk size is needed
for audio or video files:

```swift
let encryptor = FileChunkEncryptor(
    chunkSize: FileCryptoDerivation.mediaChunkSize
)
```

### Partial encrypted data

`EncryptedFileChunkRangePlan` maps a plaintext chunk range to its encrypted
file byte range. `EncryptedFileChunkParser` accepts incrementally received
bytes and emits complete encrypted chunks. Call `finish()` after the stream
ends so incomplete data is reported instead of silently accepted.

## Chunked File Reading

`ChunkedFileReader` reads a local file using a fixed chunk size. It supports
sequential reads, indexed reads, and a caller-provided set of completed chunk
indexes for resumable workflows.

```swift
let reader = ChunkedFileReader(chunkSize: chunkSize)
try reader.openFile(fileURL: fileURL, readPosition: completedIndexes)
defer { reader.closeFile() }

while let chunk = try reader.nextChunk() {
    // Process chunk.data and chunk.index.
}
```

Do not reuse an open reader for another file without calling `openFile`; that
method closes the previous handle and resets the reader state automatically.

## Compatibility and Testing

Changes to the file header, byte order, chunk sizing, nonce derivation, key
derivation, or authentication-tag placement can make existing encrypted files
unreadable. Add deterministic derivation tests and encryption/decryption
round-trip tests whenever one of these areas changes.

The related tests are located under `Tests/MossClientCoreTests`.

## Tests

Pure file tests remain in `Tests/MossClientCoreTests`. Network/resource tests move
to `Tests/MossClientNetTests` without changing their assertions or behavior.
