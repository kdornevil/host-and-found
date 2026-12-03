import Testing

@testable import ServerConnectCore

struct HostResolverTests {
    @Test
    func resolvesLocalhostForDisplayWithoutChangingDestination() async throws {
        let address = try ServerAddress("SMB://localhost:445/Team%20Files")
        let ip = try #require(await HostResolver.resolve(address.host))
        #expect(ServerAddress.ipFamily(for: ip) != nil)
        #expect(address.url.absoluteString == "SMB://localhost:445/Team%20Files")
    }

    @Test
    func skipsLiteralIPsAndReturnsNoLabelWhenLookupFails() async {
        #expect(await HostResolver.resolve("192.0.2.12") == nil)
        #expect(await HostResolver.resolve("2001:db8::12") == nil)
        #expect(await HostResolver.resolve("mac-server-connect.invalid.") == nil)
    }
}
