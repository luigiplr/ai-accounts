import AppKit

/// Finds a company's logos on its website: the icons its home page and web app
/// manifest list, biggest first, then /favicon.ico. Talks only to that site.
enum LogoFetcher {
    struct Failure: LocalizedError {
        var errorDescription: String? { "Couldn't find a logo on that site." }
    }

    /// Up to `limit` distinct logos from the site, biggest first.
    static func candidates(_ input: String, limit: Int = 4) async throws -> [NSImage] {
        let site = try siteURL(input)
        var found: [(url: URL, size: Int)] = []
        if let (data, response) = try? await get(site),
           let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) {
            let base = response.url ?? site
            found += linkIcons(in: html, base: base)
            if let manifest = manifestURL(in: html, base: base) {
                found += await manifestIcons(manifest)
            }
        }
        found.sort { $0.size > $1.size }
        found.append((site.appending(path: "favicon.ico"), 0))
        var seen = Set<URL>()
        let urls = found.map(\.url).filter { seen.insert($0).inserted }.prefix(10)

        // Download in parallel, keep the order.
        let images = await withTaskGroup(of: (Int, NSImage?).self) { group in
            for (i, url) in urls.enumerated() {
                group.addTask {
                    let image = (try? await get(url)).flatMap { NSImage(data: $0.0) }
                    return (i, image)
                }
            }
            var out = [(Int, NSImage)]()
            for await (i, image) in group { if let image { out.append((i, image)) } }
            return out.sorted { $0.0 < $1.0 }.map(\.1)
        }
        // Drop near-duplicates (the same picture at several sizes) and anything tiny
        // when something bigger exists.
        var picked: [NSImage] = []
        var prints: [[UInt8]] = []
        for image in images.sorted(by: { pixelSize($0) > pixelSize($1) }) {
            let fp = fingerprint(image)
            guard !prints.contains(where: { looksSame($0, fp) }) else { continue }
            prints.append(fp)
            if pixelSize(image) < 48, !picked.isEmpty { continue }
            picked.append(image)
            if picked.count == limit { break }
        }
        guard !picked.isEmpty else { throw Failure() }
        return picked
    }

    /// The site to try for a company name: "Acme Corp" → acmecorp.com.
    static func guessSite(for name: String) -> String? {
        let slug = name.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) && $0.isASCII }
        guard slug.count >= 2 else { return nil }
        let s = String(String.UnicodeScalarView(slug))
        return name.contains(".") ? name.lowercased().replacingOccurrences(of: " ", with: "") : s + ".com"
    }

    /// A 12×12 grayscale thumbnail on white, to tell one logo at two sizes from two logos.
    private static func fingerprint(_ image: NSImage) -> [UInt8] {
        let n = 12
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return [] }
        ctx.interpolationQuality = .medium
        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: n, height: n))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n))
        guard let data = ctx.data else { return [] }
        return Array(UnsafeBufferPointer(start: data.bindMemory(to: UInt8.self, capacity: n * n), count: n * n))
    }

    private static func looksSame(_ a: [UInt8], _ b: [UInt8]) -> Bool {
        guard a.count == b.count, !a.isEmpty else { return false }
        let diff = zip(a, b).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
        return diff / a.count < 18 // mean difference out of 255
    }

    private static func siteURL(_ input: String) throws -> URL {
        var s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.contains("://") { s = "https://" + s }
        guard let url = URL(string: s), let host = url.host(), host.contains(".") else { throw Failure() }
        return URL(string: "\(url.scheme ?? "https")://\(host)/")!
    }

    private static func get(_ url: URL) async throws -> (Data, URLResponse) {
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: req)
        guard (response as? HTTPURLResponse)?.statusCode ?? 0 < 400 else { throw Failure() }
        return (data, response)
    }

    private static func attr(_ name: String, in tag: String) -> String? {
        let pattern = #"\b"# + name + #"\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))"#
        guard let re = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let m = re.firstMatch(in: tag, range: NSRange(tag.startIndex..., in: tag)) else { return nil }
        for i in 1...3 {
            if let r = Range(m.range(at: i), in: tag) { return String(tag[r]) }
        }
        return nil
    }

    private static func linkTags(_ html: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: #"<link\b[^>]*>"#, options: .caseInsensitive) else { return [] }
        return re.matches(in: html, range: NSRange(html.startIndex..., in: html)).compactMap {
            Range($0.range, in: html).map { String(html[$0]) }
        }
    }

    private static func linkIcons(in html: String, base: URL) -> [(url: URL, size: Int)] {
        linkTags(html).compactMap { tag in
            guard let rel = attr("rel", in: tag)?.lowercased(), rel.contains("icon"),
                  !rel.contains("mask-icon"),
                  let href = attr("href", in: tag), let url = URL(string: href, relativeTo: base)?.absoluteURL
            else { return nil }
            let declared = largest(attr("sizes", in: tag))
            return (url, declared ?? (rel.contains("apple-touch") ? 180 : 32))
        }
    }

    private static func manifestURL(in html: String, base: URL) -> URL? {
        for tag in linkTags(html) where attr("rel", in: tag)?.lowercased() == "manifest" {
            if let href = attr("href", in: tag) { return URL(string: href, relativeTo: base)?.absoluteURL }
        }
        return nil
    }

    private static func manifestIcons(_ url: URL) async -> [(url: URL, size: Int)] {
        guard let (data, _) = try? await get(url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let icons = json["icons"] as? [[String: Any]] else { return [] }
        return icons.compactMap { icon in
            guard let src = icon["src"] as? String, let u = URL(string: src, relativeTo: url)?.absoluteURL else { return nil }
            return (u, largest(icon["sizes"] as? String) ?? 192)
        }
    }

    /// "16x16 32x32" → 32
    private static func largest(_ sizes: String?) -> Int? {
        sizes?.split(separator: " ").compactMap { Int($0.lowercased().split(separator: "x").first ?? "") }.max()
    }

    private static func pixelSize(_ image: NSImage) -> Int {
        image.representations.map { max($0.pixelsWide, $0.pixelsHigh) }.max() ?? Int(image.size.width)
    }
}
