import Darwin
import Foundation

public enum ServerAddressError: LocalizedError {
    case invalidURL
    case unsupportedScheme
    case embeddedCredentials
    case queryOrFragment

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            "Enter a valid server address, such as smb://server.local/Share or vnc://server.local."
        case .unsupportedScheme:
            "Use an address that starts with smb:// or vnc://."
        case .embeddedCredentials:
            "Remove the username and password from the address. macOS will ask for credentials when needed."
        case .queryOrFragment:
            "Remove the ? or # from the address, along with everything after it."
        }
    }
}

public struct ServerAddress: Hashable, Sendable {
    public let original: String
    public let url: URL
    public let host: String
    public let isLiteralIP: Bool

    private struct Identity: Hashable, Sendable {
        let scheme: String
        let host: String
        let port: UInt16?
        let path: String
    }

    private let identity: Identity

    public init(_ input: String) throws {
        let original = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let schemeEnd = original.firstIndex(of: ":") else {
            throw ServerAddressError.invalidURL
        }
        let scheme = original[..<schemeEnd].lowercased()
        guard scheme == "smb" || scheme == "vnc" else {
            throw ServerAddressError.unsupportedScheme
        }
        let afterScheme = original[original.index(after: schemeEnd)...]
        guard afterScheme.hasPrefix("//") else {
            throw ServerAddressError.invalidURL
        }

        let destination = afterScheme.dropFirst(2)
        guard !destination.contains("?"), !destination.contains("#") else {
            throw ServerAddressError.queryOrFragment
        }
        let pathStart = destination.firstIndex(of: "/") ?? destination.endIndex
        let authority = destination[..<pathStart]
        let path = destination[pathStart...]
        guard !authority.contains("@") else {
            throw ServerAddressError.embeddedCredentials
        }
        guard !authority.isEmpty,
              let url = URL(string: original, encodingInvalidCharacters: false),
              url.absoluteString == original
        else {
            throw ServerAddressError.invalidURL
        }

        let host: String
        let portSuffix: Substring
        let isLiteralIP: Bool
        if authority.first == "[" {
            guard let bracket = authority.firstIndex(of: "]") else {
                throw ServerAddressError.invalidURL
            }
            host = String(authority.dropFirst()[..<bracket])
            guard Self.ipFamily(for: host) == AF_INET6 else {
                throw ServerAddressError.invalidURL
            }
            portSuffix = authority[authority.index(after: bracket)...]
            isLiteralIP = true
        } else {
            let portStart = authority.firstIndex(of: ":") ?? authority.endIndex
            host = String(authority[..<portStart])
            portSuffix = authority[portStart...]
            isLiteralIP = Self.ipFamily(for: host) == AF_INET
            guard isLiteralIP || Self.isHostname(host) else {
                throw ServerAddressError.invalidURL
            }
        }

        let port: UInt16?
        if portSuffix.isEmpty {
            port = nil
        } else {
            let digits = portSuffix.dropFirst()
            guard portSuffix.first == ":",
                  digits.utf8.allSatisfy(Self.isASCIIDigit),
                  let explicitPort = UInt16(digits), explicitPort > 0
            else {
                throw ServerAddressError.invalidURL
            }
            port = explicitPort
        }

        self.original = original
        self.url = url
        self.host = host
        self.isLiteralIP = isLiteralIP
        self.identity = Identity(
            scheme: scheme,
            host: host.lowercased(),
            port: port,
            path: path == "/" ? "" : String(path)
        )
    }

    public static func == (lhs: ServerAddress, rhs: ServerAddress) -> Bool {
        lhs.identity == rhs.identity
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(identity)
    }

    var suggestedName: String {
        let protocolName = identity.scheme.uppercased()
        guard let share = identity.path.split(separator: "/").first else {
            return "\(host) · \(protocolName)"
        }
        let shareName = String(share).removingPercentEncoding ?? String(share)
        return "\(host) · \(protocolName) · \(shareName)"
    }

    static func ipFamily(for host: String) -> Int32? {
        // Darwin accepts leading zeros in IPv4 octets, including IPv4 embedded in IPv6.
        guard !host.utf8.contains(0) else { return nil }
        if host.contains("."),
           let dottedTail = host.split(separator: ":").last,
           dottedTail.split(separator: ".").contains(where: { $0.count > 1 && $0.first == "0" }) {
            return nil
        }

        var ipv4 = in_addr()
        if inet_pton(AF_INET, host, &ipv4) == 1 {
            return AF_INET
        }
        var ipv6 = in6_addr()
        return inet_pton(AF_INET6, host, &ipv6) == 1 ? AF_INET6 : nil
    }

    private static func isHostname(_ host: String) -> Bool {
        let name = host.hasSuffix(".") ? host.dropLast() : host[...]
        guard !name.isEmpty, name.utf8.count <= 253 else { return false }
        // IPv4 literals have already gone through the stricter parser. Reject legacy aliases here.
        var legacyIPv4 = in_addr()
        guard inet_aton(host, &legacyIPv4) == 0 else { return false }
        if name.contains("."), name.utf8.allSatisfy({ isASCIIDigit($0) || $0 == UInt8(ascii: ".") }) {
            return false
        }
        return name.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { label in
            guard !label.isEmpty, label.utf8.count <= 63, label.first != "-", label.last != "-" else {
                return false
            }
            return label.utf8.allSatisfy { byte in
                isASCIIDigit(byte) || byte == UInt8(ascii: "-") ||
                    (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(byte) ||
                    (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(byte)
            }
        }
    }

    private static func isASCIIDigit(_ byte: UInt8) -> Bool {
        (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte)
    }
}
