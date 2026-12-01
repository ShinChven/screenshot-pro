import AppKit

/// 最近截图历史，保存在 ~/Library/Application Support/ScreenshotPro/History
enum History {
    static let maxItems = 40

    struct Entry {
        let url: URL
        let date: Date
        let scale: CGFloat
        let pixelSize: String

        func thumbnail() -> NSImage? {
            let maxSide: CGFloat = 36
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: Int(maxSide * 2),
            ]
            guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary),
                  cg.width > 0, cg.height > 0 else { return nil }
            let w = CGFloat(cg.width), h = CGFloat(cg.height)
            let k = min(maxSide / w, maxSide / h, 1)
            return NSImage(cgImage: cg, size: NSSize(width: max(1, w * k), height: max(1, h * k)))
        }
    }

    static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("ScreenshotPro/History", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static let queue = DispatchQueue(label: "screenshotpro.history", qos: .utility)

    static func add(_ image: CGImage, scale: CGFloat) {
        let safeScale = (scale.isFinite && scale > 0) ? scale : 1
        let scaleTag = max(1, Int(safeScale.rounded()))
        queue.async {
            autoreleasepool {
                let ms = Int(Date().timeIntervalSince1970 * 1000)
                let name = "\(ms)_\(image.width)x\(image.height)@\(scaleTag)x.png"
                if let data = ImageUtil.encode(image, scale: safeScale, format: .png) {
                    try? data.write(to: directory.appendingPathComponent(name), options: .atomic)
                }
                prune()
            }
        }
    }

    static func items(limit: Int = maxItems) -> [Entry] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.pathExtension == "png" }
            .compactMap(parse)
            .sorted { $0.date > $1.date }
            .prefix(limit)
            .map { $0 }
    }

    static func load(_ entry: Entry) -> (CGImage, CGFloat)? {
        guard let src = CGImageSourceCreateWithURL(entry.url as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        return (img, entry.scale)
    }

    static func clear() {
        queue.async {
            let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
            for f in files { try? FileManager.default.removeItem(at: f) }
        }
    }

    private static func parse(_ url: URL) -> Entry? {
        // 1732250000000_1280x720@2x.png
        let name = url.deletingPathExtension().lastPathComponent
        let parts = name.split(separator: "_")
        guard parts.count == 2, let ms = Double(parts[0]) else { return nil }
        let rest = parts[1].split(separator: "@")
        let size = rest.first.map(String.init)?.replacingOccurrences(of: "x", with: " × ") ?? ""
        var scale: CGFloat = 1
        if rest.count > 1, let s = Double(rest[1].replacingOccurrences(of: "x", with: "")), s.isFinite, s > 0 {
            scale = CGFloat(s)
        }
        return Entry(url: url, date: Date(timeIntervalSince1970: ms / 1000), scale: scale, pixelSize: size)
    }

    private static func prune() {
        let all = items(limit: Int.max)
        for entry in all.dropFirst(maxItems) { try? FileManager.default.removeItem(at: entry.url) }
    }
}
