# Third-Party Notices

MossClientCore uses the following open-source packages through Swift Package
Manager. Each package remains subject to its own license terms.

Core uses MossKitExtension, Reachability, and logger-ios directly. The logger-ios
1.1.0 dependency is promoted from the existing App/package graph for shared
MSLogger output; no third-party source is copied or modified. HTTP, Gateway,
image, and media-cache dependencies belong to MossClientNet.

| Package | Resolved version | License | Source |
|---|---:|---|---|
| MossKit | 2.0.0 | AGPL-3.0 | [MosaviOrg/MossKit](https://github.com/MosaviOrg/MossKit) |
| MossNostrKit | 0.3.0 | AGPL-3.0 | [MosaviOrg/MossNostrKit](https://github.com/MosaviOrg/MossNostrKit) |
| Reachability.swift | 5.2.4 | MIT | [ashleymills/Reachability.swift](https://github.com/ashleymills/Reachability.swift) |
| WCDB | 2.1.16 | BSD-3-Clause with bundled third-party notices | [Tencent/wcdb](https://github.com/Tencent/wcdb) |
| SQLCipher | 1.4.7 | BSD-3-Clause | [Tencent/sqlcipher](https://github.com/Tencent/sqlcipher) |
| MMKV | 2.4.2 | BSD-3-Clause with bundled third-party notices | [Tencent/MMKV](https://github.com/Tencent/MMKV) |
| CryptoSwift | 1.9.0 | CryptoSwift license | [krzyzanowskim/CryptoSwift](https://github.com/krzyzanowskim/CryptoSwift) |
| swift-secp256k1 | 0.19.0 | MIT | [GigaBitcoin/secp256k1.swift](https://github.com/GigaBitcoin/secp256k1.swift) |
| logger-ios | 1.1.0 | MPL-2.0 | [planetary-social/logger-ios](https://github.com/planetary-social/logger-ios) |
| CocoaLumberjack | 3.9.1 | BSD-3-Clause | [CocoaLumberjack/CocoaLumberjack](https://github.com/CocoaLumberjack/CocoaLumberjack) |
| swift-log | 1.15.0 | Apache-2.0 | [apple/swift-log](https://github.com/apple/swift-log) |
| SDWebImage | 5.21.7 | MIT | [SDWebImage/SDWebImage](https://github.com/SDWebImage/SDWebImage) |
| KTVHTTPCache | 3.2.0 | MIT | [MosaviOrg/KTVHTTPCache](https://github.com/MosaviOrg/KTVHTTPCache) |
| Alamofire | 5.12.0 | MIT | [Alamofire/Alamofire](https://github.com/Alamofire/Alamofire) |
| Moya | 15.0.3 | MIT | [Moya/Moya](https://github.com/Moya/Moya) |
| RxSwift | 6.10.2 | MIT | [ReactiveX/RxSwift](https://github.com/ReactiveX/RxSwift) |
| ReactiveSwift | 6.7.0 | MIT | [ReactiveCocoa/ReactiveSwift](https://github.com/ReactiveCocoa/ReactiveSwift) |

## Automation Dependencies

Repository automation uses the following GitHub Action. It remains subject to
its own license terms and is not linked into MossClientCore products.

| Action | Version | License | Source |
|---|---:|---|---|
| actions/checkout | 7.0.1 | MIT | [actions/checkout](https://github.com/actions/checkout) |

SQLCipher is resolved through WCDB. MMKV is resolved through MossKit.
CryptoSwift is resolved through MossNostrKit. swift-secp256k1 is resolved through MossNostrKit.
logger-ios is a direct Core dependency and uses CocoaLumberjack for file output.
CocoaLumberjack and swift-log also occur in the MossNostrKit package graph.

RxSwift and ReactiveSwift are resolved through Moya's package graph. The
`MossClientNet` target uses the base Moya product and does not directly use
either reactive integration.

SDWebImage is Copyright (c) 2009-2020 Olivier Poitrey and distributed under
the MIT License:

> Permission is hereby granted, free of charge, to any person obtaining a copy
> of this software and associated documentation files (the "Software"), to deal
> in the Software without restriction, including without limitation the rights
> to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
> copies of the Software, and to permit persons to whom the Software is furnished
> to do so, subject to the following conditions:
>
> The above copyright notice and this permission notice shall be included in all
> copies or substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
> IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
> FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
> AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
> LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
> OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
> SOFTWARE.

KTVHTTPCache is Copyright (c) 2017 Single and Reachability.swift is Copyright
(c) 2016 Ashley Mills. Both are distributed under the MIT License above.

Alamofire, Moya, RxSwift, and ReactiveSwift are distributed under the MIT
License with the following copyright notices:

- Alamofire: Copyright (c) 2014-2022 Alamofire Software Foundation.
- Moya: Copyright (c) 2014-present Artsy, Ash Furrow.
- RxSwift: Copyright (c) 2015 Shai Mishali, Krunoslav Zaher.
- ReactiveSwift: Copyright (c) 2012-2016 GitHub, Inc.

> Permission is hereby granted, free of charge, to any person obtaining a copy
> of this software and associated documentation files (the "Software"), to deal
> in the Software without restriction, including without limitation the rights
> to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
> copies of the Software, and to permit persons to whom the Software is furnished
> to do so, subject to the following conditions:
>
> The above copyright notice and this permission notice shall be included in all
> copies or substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
> IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
> FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
> AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
> LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
> OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
> SOFTWARE.

## Required Acknowledgments

CryptoSwift requires the following acknowledgment:

> This product includes software developed by the "Marcin Krzyzanowski"
> (http://krzyzanowskim.com/).

WCDB and MMKV include or reference additional third-party components with
their own notice requirements. Applications distributing these dependencies
are responsible for retaining the applicable license texts and
acknowledgments from the resolved dependency packages.
