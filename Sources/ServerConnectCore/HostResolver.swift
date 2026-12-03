import Darwin
import Dispatch

public enum HostResolver {
    public static func resolve(_ host: String) async -> String? {
        guard !host.isEmpty, !host.utf8.contains(0),
              ServerAddress.ipFamily(for: host) == nil
        else {
            return nil
        }

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: numericAddress(for: host))
            }
        }
    }

    private static func numericAddress(for host: String) -> String? {
        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = SOCK_STREAM

        var results: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, nil, &hints, &results) == 0, let results else {
            return nil
        }
        defer { freeaddrinfo(results) }

        var current: UnsafeMutablePointer<addrinfo>? = results
        var numericHost = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        while let item = current {
            let address = item.pointee
            if getnameinfo(
                address.ai_addr, address.ai_addrlen,
                &numericHost, socklen_t(numericHost.count),
                nil, 0, NI_NUMERICHOST
            ) == 0 {
                return numericHost.withUnsafeBufferPointer { buffer in
                    buffer.baseAddress.flatMap { String(validatingCString: $0) }
                }
            }
            current = address.ai_next
        }
        return nil
    }
}
