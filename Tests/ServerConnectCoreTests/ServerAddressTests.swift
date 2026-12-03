import Testing

@testable import ServerConnectCore

struct ServerAddressTests {
    @Test
    func keepsOriginalURLAndValidatesHost() throws {
        let address = try ServerAddress("  SMB://Example.local:445/Share%20Name/folder%2fchild\n")
        #expect(address.original == "SMB://Example.local:445/Share%20Name/folder%2fchild")
        #expect(address.url.absoluteString == address.original)
        #expect(address.host == "Example.local")
        #expect(!address.isLiteralIP)

        let ipv4 = try ServerAddress("smb://192.0.2.12/Share")
        #expect(ipv4.isLiteralIP)
        #expect(ipv4.host == "192.0.2.12")

        let ipv6 = try ServerAddress("vnc://[2001:DB8::12]:5900")
        #expect(ipv6.isLiteralIP)
        #expect(ipv6.host == "2001:DB8::12")
        #expect(ipv6.url.absoluteString == "vnc://[2001:DB8::12]:5900")
    }

    @Test
    func identityNormalizesSchemeHostAndRoot() throws {
        let root = try ServerAddress("SMB://SERVER.local")
        #expect(root == (try ServerAddress("smb://server.LOCAL/")))
        #expect(root != (try ServerAddress("smb://server.local:445/")))
        #expect(root != (try ServerAddress("vnc://server.local/")))

        let explicitPort = try ServerAddress("smb://server.local:445/Share%2fName")
        #expect(explicitPort == (try ServerAddress("SMB://SERVER.LOCAL:0445/Share%2fName")))
        #expect(explicitPort != (try ServerAddress("smb://server.local:445/share%2fName")))
        #expect(explicitPort != (try ServerAddress("smb://server.local:445/Share%2FName")))
        #expect(explicitPort != (try ServerAddress("smb://server.local:445/Share/Name")))
        #expect(explicitPort != (try ServerAddress("smb://server.local:444/Share%2fName")))
    }

    @Test(arguments: [
        "", "server.local", "smb:server.local", "smb:///Share", "vnc://",
        "smb://server.local:", "smb://server.local:0", "smb://server.local:65536",
        "smb://server.local:abc", "smb://server.local:+445", "smb://server.local:445:2",
        "smb://server..local", "smb://-server.local", "smb://server-.local",
        "smb://123.456.1.2", "smb://192.0.2.01", "smb://2001:db8::12",
        "smb://2130706433", "smb://0x7f000001", "smb://0x7f.0.0.1", "smb://127.1",
        "smb://[192.0.2.12]", "smb://[2001:db8::xyz]", "smb://[2001:db8::12",
        "smb://[::ffff:192.0.2.010]",
        "smb://server.local/Share%2", "smb://server.local/Share%GG", "smb://server.local/Share Name"
    ])
    func rejectsInvalidURL(_ input: String) {
        #expect(throws: ServerAddressError.invalidURL) { try ServerAddress(input) }
    }

    @Test(arguments: ["server01.local", "0x7f000001.local", "2130706433.example.local", "router-2."])
    func acceptsHostnamesWithNumericLabels(_ host: String) throws {
        let address = try ServerAddress("smb://\(host)")
        #expect(address.host == host)
        #expect(!address.isLiteralIP)
    }

    @Test(arguments: ["ftp://server.local", "https://server.local"])
    func rejectsUnsupportedScheme(_ input: String) {
        #expect(throws: ServerAddressError.unsupportedScheme) { try ServerAddress(input) }
    }

    @Test(arguments: ["smb://user:password@server.local", "vnc://user@server.local", "smb://@server.local"])
    func rejectsEmbeddedCredentials(_ input: String) {
        #expect(throws: ServerAddressError.embeddedCredentials) { try ServerAddress(input) }
    }

    @Test(arguments: ["smb://server.local?", "vnc://server.local#", "smb://server.local/?a=b", "vnc://server.local/#fragment"])
    func rejectsQueryOrFragment(_ input: String) {
        #expect(throws: ServerAddressError.queryOrFragment) { try ServerAddress(input) }
    }
}
