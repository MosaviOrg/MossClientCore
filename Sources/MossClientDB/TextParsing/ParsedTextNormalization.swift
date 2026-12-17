//
//  ParsedTextNormalization.swift
//  MossClientDB
//

/// Removes one leading newline from text immediately following an image.
/// Empty text fragments are dropped after normalization.
public func processImageTextPairs(_ list: [ParsedText]) -> [ParsedText] {
    var result: [ParsedText] = []
    var index = 0

    while index < list.count {
        let currentElement = list[index]
        result.append(currentElement)

        if case .image = currentElement,
           index + 1 < list.count,
           case let .text(textContent) = list[index + 1] {
            var newContent = textContent
            if newContent.hasPrefix("\n") {
                newContent = String(newContent.dropFirst())
            }

            if !newContent.isEmpty {
                result.append(.text(content: newContent))
            }

            index += 1
        }

        index += 1
    }

    return result
}

/// Removes one trailing newline from text immediately preceding an image.
/// For compatibility, text consisting only of newlines is kept.
public func processTextImagePairs(list: [ParsedText]) -> [ParsedText] {
    var result: [ParsedText] = []
    var index = 0

    while index < list.count {
        let currentElement = list[index]

        if case let .text(textContent) = currentElement,
           index + 1 < list.count,
           case .image = list[index + 1] {
            let onlyContainsNewlines = textContent.allSatisfy { $0 == "\n" }

            if onlyContainsNewlines {
                result.append(currentElement)
            } else {
                var newContent = textContent
                if newContent.hasSuffix("\n") {
                    newContent = String(newContent.dropLast())
                }
                result.append(.text(content: newContent))
            }
        } else {
            result.append(currentElement)
        }

        index += 1
    }

    return result
}
