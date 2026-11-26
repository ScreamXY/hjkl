import Foundation

/// Finds a page's preview image (Open Graph / Twitter card) in the `<head>` of its HTML.
/// Messengers build link previews the same way.
public enum MetaImage {
    private static let preferredKeys = ["og:image:secure_url", "og:image", "og:image:url", "twitter:image", "twitter:image:src"]

    public static func imageURL(inHTML html: String, baseURL: URL) -> URL? {
        let head = html.range(of: "</head", options: .caseInsensitive).map { String(html[..<$0.lowerBound]) } ?? html
        var candidates: [String: String] = [:]
        for match in head.matches(of: /<meta\b[^>]*>/.ignoresCase()) {
            let tag = String(match.output)
            let key = (attribute("property", in: tag) ?? attribute("name", in: tag))?.lowercased()
            guard let key, preferredKeys.contains(key), let content = attribute("content", in: tag), candidates[key] == nil else {
                continue
            }
            candidates[key] = content
        }
        for key in preferredKeys {
            if let value = candidates[key], let url = resolve(value, baseURL: baseURL) {
                return url
            }
        }
        for match in head.matches(of: /<link\b[^>]*>/.ignoresCase()) {
            let tag = String(match.output)
            if attribute("rel", in: tag)?.lowercased() == "image_src", let href = attribute("href", in: tag) {
                return resolve(href, baseURL: baseURL)
            }
        }
        return nil
    }

    static func resolve(_ value: String, baseURL: URL) -> URL? {
        let trimmed = HNHTML.decodeEntities(value).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed, relativeTo: baseURL)?.absoluteURL,
              ["http", "https"].contains(url.scheme?.lowercased())
        else {
            return nil
        }
        return url
    }

    static func attribute(_ name: String, in tag: String) -> String? {
        let pattern = /([A-Za-z_:-]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+))/
        for match in tag.matches(of: pattern) where match.output.1.lowercased() == name {
            return String(match.output.2 ?? match.output.3 ?? match.output.4 ?? "")
        }
        return nil
    }
}
