import AppKit
import ImageIO
import UniformTypeIdentifiers

/// The type of content stored in a clipboard slot.
enum ClipboardContentType: Equatable {
    case text
    case image
    case fileURL
    case rtf
}

/// Represents a single clipboard slot that can hold text, images, files, or RTF data.
final class ClipboardSlot {
    /// Raw pasteboard data for faithful clipboard restoration — one dictionary
    /// of type→data per pasteboard item.
    ///
    /// Stored as plain `Data` rather than `NSPasteboardItem` so that
    /// `secureWipe()` can zero the bytes through `Data.resetBytes(in:)`, a
    /// documented mutating API. The previous implementation wrote through a
    /// pointer obtained from an *immutable* `Data`'s `withUnsafeBytes`, which
    /// is undefined behaviour and liable to break under Swift 6.
    private(set) var storedItems: [[NSPasteboard.PasteboardType: Data]]?

    /// The dominant content type for display purposes.
    private(set) var contentType: ClipboardContentType?

    /// Cached text representation (for text and RTF).
    private(set) var textContent: String?

    /// Cached image representation (for image content).
    private(set) var imageContent: NSImage?

    /// Cached file URLs (for file content).
    private(set) var fileURLs: [URL]?

    var timestamp: Date?

    var isEmpty: Bool {
        storedItems == nil
    }

    // Keep only the newest queued work per slot. A running decode may complete
    // after replacement, but it can never publish into a different generation.
    private static let worker = DispatchQueue(label: "com.dualclip.preview", qos: .utility)
    private var job: PreviewJob?
    var previewChanged: (() -> Void)?
    private final class PreviewJob {
        let data: Data
        init(_ data: Data) { self.data = data }
    }

    private func decode<T>(_ data: Data, transform: @escaping (Data) -> T,
                           apply: @escaping (ClipboardSlot, T) -> Void) {
        guard previewChanged != nil else { apply(self, transform(data)); return }
        let current = PreviewJob(data)
        job = current
        Self.worker.async { [weak self, weak current] in
            guard let current else { return }
            let result = autoreleasepool { transform(current.data) }
            DispatchQueue.main.async { [weak self, weak current] in
                guard let self, let current, self.job === current else { return }
                self.job = nil
                apply(self, result)
                self.previewChanged?()
            }
        }
    }

    // MARK: - Preview

    /// Preview text truncated to a given length.
    func preview(maxLength: Int = 40) -> String {
        guard !isEmpty else { return NSLocalizedString("(empty)", comment: "") }

        switch contentType {
        case .image:
            return NSLocalizedString("Image", comment: "")
        case .fileURL:
            if let urls = fileURLs {
                if urls.count == 1 {
                    return urls[0].lastPathComponent
                }
                return String(format: NSLocalizedString("%d files", comment: ""), urls.count)
            }
            return NSLocalizedString("File", comment: "")
        case .rtf:
            if textContent == nil { return NSLocalizedString("RTF", comment: "") }
            return textPreview(maxLength: maxLength, prefix: "[RTF] ")
        case .text, .none:
            return textPreview(maxLength: maxLength)
        }
    }

    private func textPreview(maxLength: Int, prefix: String = "") -> String {
        guard let text = textContent, !text.isEmpty else { return NSLocalizedString("(empty)", comment: "") }
        let available = max(0, maxLength - prefix.count)
        let singleLine = String(text.prefix(available == Int.max ? available : available + 1)).replacingOccurrences(of: "\n", with: " ")
        if singleLine.count <= available {
            return prefix + singleLine
        }
        return prefix + String(singleLine.prefix(available)) + "…"
    }

    // MARK: - Store from Pasteboard

    /// Capture the current system pasteboard contents into this slot.
    @discardableResult
    func store(from pasteboard: NSPasteboard, preview: Bool = true) -> Bool {
        let baseline = pasteboard.changeCount
        var copiedItems: [[NSPasteboard.PasteboardType: Data]] = []
        guard let items = pasteboard.pasteboardItems else { return false }
        for item in items {
            var copy: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                guard let data = item.data(forType: type) else { return false }
                copy[type] = data
            }
            guard !copy.isEmpty else { return false }
            copiedItems.append(copy)
        }
        guard baseline == pasteboard.changeCount else { return false }
        clear()
        storedItems = copiedItems.isEmpty ? nil : copiedItems
        if preview && !isEmpty {
            timestamp = Date()
            detectContentType(from: pasteboard)
        }
        guard baseline == pasteboard.changeCount else {
            clear()
            return false
        }
        return true
    }

    /// Store plain text directly (backward-compatible convenience).
    func store(_ text: String) {
        clear()
        storedItems = [[.string: Data(text.utf8)]]
        contentType = .text
        textContent = text
        imageContent = nil
        fileURLs = nil
        timestamp = Date()
    }

    // MARK: - Write to Pasteboard

    /// Write this slot's contents to the given pasteboard.
    ///
    /// Builds fresh `NSPasteboardItem`s on every call — an item instance can
    /// only ever belong to one pasteboard, so this is what makes repeated
    /// pastes from the same slot work.
    @discardableResult
    func write(to pasteboard: NSPasteboard) -> Bool {
        guard let storedItems else { return false }
        let baseline = pasteboard.changeCount

        var freshItems: [NSPasteboardItem] = []
        for typedData in storedItems {
            let item = NSPasteboardItem()
            for (type, data) in typedData {
                guard item.setData(data, forType: type) else { return false }
            }
            freshItems.append(item)
        }
        guard baseline == pasteboard.changeCount else { return false }
        pasteboard.clearContents()
        return pasteboard.writeObjects(freshItems)
    }

    // MARK: - Clear

    /// Clear the slot content.
    func clear() {
        job = nil
        storedItems = nil
        contentType = nil
        textContent = nil
        imageContent = nil
        fileURLs = nil
        timestamp = nil
    }

    /// Overwrite the slot's stored bytes with zeros before releasing them.
    /// Called on normal app termination to reduce residual sensitive data in RAM.
    ///
    /// `resetBytes(in:)` mutates in place when this slot holds the only
    /// reference to the buffer (copy-on-write), which is the case here: the
    /// data was deep-copied out of the pasteboard at store time and never
    /// escapes except as fresh copies handed to `write(to:)`.
    ///
    /// Honest limitations: the cached `textContent` string and `imageContent`
    /// bitmap cannot be zeroed (immutable, and `NSImage` owns its storage), and
    /// copies AppKit made internally are out of reach. This narrows the window;
    /// it is not a guarantee.
    func secureWipe() {
        // Take sole ownership before mutating. `resetBytes` only works in place
        // when the buffer is uniquely referenced; if `storedItems` still held a
        // second reference, copy-on-write would zero a fresh copy and release
        // the original bytes untouched.
        if var items = storedItems {
            storedItems = nil
            for itemIndex in items.indices {
                // Snapshot the keys so no borrowed copy of the dictionary is
                // alive while its values are mutated.
                let keys = Array(items[itemIndex].keys)
                for key in keys {
                    if let count = items[itemIndex][key]?.count, count > 0 {
                        items[itemIndex][key]?.resetBytes(in: 0..<count)
                    }
                }
            }
        }
        clear()
    }

    // MARK: - Private

    private func detectContentType(from pasteboard: NSPasteboard) {
        // Priority: fileURL > image > RTF > text
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self],
                                              options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            contentType = .fileURL
            fileURLs = urls
            textContent = urls.map(\.lastPathComponent).joined(separator: ", ")
            imageContent = nil
            return
        }

        // Keep original bytes for pasting. Decode only a small preview.
        if let item = storedItems?.first,
           let type = ([.png, .tiff] + Array(item.keys)).first(where: {
               item[$0] != nil && UTType($0.rawValue)?.conforms(to: .image) == true
           }), let bytes = item[type] {
            contentType = .image
            decode(bytes, transform: { data -> CGImage? in
                guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
                let options: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceShouldCacheImmediately: true,
                    kCGImageSourceThumbnailMaxPixelSize: 96
                ]
                return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            }, apply: { slot, image in
                slot.imageContent = image.map { NSImage(cgImage: $0, size: .zero) }
            })
            return
        }

        if let item = storedItems?.first, let rtf = item[.rtf] {
            contentType = .rtf
            if let plain = item[.string], let text = String(data: plain, encoding: .utf8) {
                textContent = text
            } else {
                decode(rtf, transform: { data -> String? in
                    guard let parsed = NSAttributedString(rtf: data, documentAttributes: nil) else { return nil }
                    return String(parsed.string.prefix(128))
                }, apply: { slot, text in slot.textContent = text })
            }
            return
        }

        if let text = pasteboard.string(forType: .string) {
            contentType = .text
            textContent = text
            imageContent = nil
            fileURLs = nil
            return
        }

        contentType = nil
    }
}
