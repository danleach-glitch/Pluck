import Foundation

/// What kind of thing a copy is, for its icon.
public enum ClipKind: Sendable, Equatable {
    case text, link, image, files
}

/// A web link split for display: the host stands out, the rest is dimmed.
public struct LinkParts: Equatable, Sendable {
    public var host: String
    public var rest: String
}

extension ClipEntry {
    public var kind: ClipKind {
        if isImage { return .image }
        if isFiles { return .files }
        return linkParts != nil ? .link : .text
    }

    /// The host and the rest of the address, when the copy is a single web link.
    public var linkParts: LinkParts? {
        guard image == nil, files == nil else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count < 2048, !trimmed.contains(where: \.isWhitespace),
              let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https", let host = url.host, !host.isEmpty else { return nil }
        let shortHost = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        var rest = url.path
        if let q = url.query { rest += "?" + q }
        if let f = url.fragment { rest += "#" + f }
        if rest == "/" { rest = "" }
        return LinkParts(host: shortHost, rest: rest)
    }
}
