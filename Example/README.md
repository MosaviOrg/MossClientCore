# MossClientCore Example

This iOS app verifies that `MossClientCore` can be integrated as a local Swift
package. It includes an interactive file-crypto demo that can:

- import any file from Files or iCloud Drive;
- encrypt it with the default or media chunk size;
- use a random or fixed derivation salt;
- decrypt the encrypted output and verify its plaintext hash;
- verify that a wrong File Key is rejected; and
- share the encrypted or decrypted output.

The package manifest resolves MossKit `1.0.3` from its remote repository; a
sibling MossKit checkout is not required. See the
[package installation notes](../README.md#installation).

Open `MossClientCoreExample.xcodeproj`, select the
`MossClientCoreExample` scheme and an iOS simulator, then run the app for
manual testing or press Command-U for unit tests. The test target runs the
package tests from `../Tests/MossClientCoreTests`, so the package and Example
project share one test suite.

The Xcode project is generated with
[XcodeGen](https://github.com/yonaskolb/XcodeGen). After changing
`project.yml`, regenerate it from the repository root:

```bash
xcodegen generate --spec Example/project.yml
```
