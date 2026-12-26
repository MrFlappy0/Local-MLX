import Foundation

/// Refuses names that resolve to this device or the local network.
nonisolated enum WebAddressPolicy {
    /// `true` when any address of the host is private. A name that cannot be resolved is left
    /// to the URL loading system, which may reach it through a proxy.
    static func resolvesToPrivateAddress(_ host: String) -> Bool {
        var hints = addrinfo()
        hints.ai_socktype = SOCK_STREAM
        var list: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, nil, &hints, &list) == 0, let first = list else { return false }
        defer { freeaddrinfo(first) }
        return sequence(first: first, next: { $0.pointee.ai_next }).contains { entry in
            guard let address = entry.pointee.ai_addr else { return false }
            switch Int32(address.pointee.sa_family) {
            case AF_INET:
                return address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
                    isPrivate(withUnsafeBytes(of: $0.pointee.sin_addr) { Array($0) })
                }
            case AF_INET6:
                return address.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) {
                    isPrivate(withUnsafeBytes(of: $0.pointee.sin6_addr) { Array($0) })
                }
            default:
                return false
            }
        }
    }

    /// An IPv4 (4 bytes) or IPv6 (16 bytes) address that is not on the public internet.
    static func isPrivate(_ bytes: [UInt8]) -> Bool {
        if bytes.count == 4 {
            switch (bytes[0], bytes[1]) {
            case (0, _), (10, _), (127, _), (169, 254), (192, 168): return true
            case (172, 16...31), (100, 64...127): return true
            default: return bytes[0] >= 224
            }
        }
        guard bytes.count == 16 else { return true }
        // An IPv4 address written as IPv6 (::ffff:a.b.c.d).
        if bytes.prefix(10).allSatisfy({ $0 == 0 }), bytes[10] == 0xff, bytes[11] == 0xff {
            return isPrivate(Array(bytes.suffix(4)))
        }
        // Unspecified and loopback, unique local, link local and multicast.
        if bytes.prefix(15).allSatisfy({ $0 == 0 }) { return true }
        return bytes[0] & 0xfe == 0xfc || (bytes[0] == 0xfe && bytes[1] & 0xc0 == 0x80) || bytes[0] == 0xff
    }
}
