import Foundation

public actor HAPPairingRouter {
    private let setup: HAPPairSetup
    private let store: HomeKitPairingStore
    private let signingKey: URL
    private let accessoryID: String
    private var verify: HAPPairVerify?
    private var channel: HAPControlChannel?
    private var controllerID: String?
    public init(setupCode: String, accessoryID: String, signingKey: URL, store: HomeKitPairingStore) {
        self.setup = HAPPairSetup(setupCode: setupCode, accessoryID: accessoryID, signingKey: signingKey, store: store)
        self.store = store
        self.signingKey = signingKey
        self.accessoryID = accessoryID
    }
    public func pairing(path: String, body: Data) async throws -> Data {
        guard channel == nil else { throw HomeKitPairingError.unauthorized }
        let fields = try TLV8.decode(body)
        func field(_ type: UInt8) throws -> Data {
            let matches = fields.filter { $0.type == type }
            guard matches.count == 1 else { throw HomeKitPairingError.unauthorized }
            return matches[0].value
        }
        let state = try field(6)
        switch path {
        case "/pair-setup":
            return HAPHTTPResponse.pairing(try await setup.handle(body))
        case "/pair-verify":
            switch state {
            case Data([1]):
                guard verify == nil else { throw HomeKitPairingError.unauthorized }
                let identity = try HomeKitSigningIdentity.loadOrCreate(at: signingKey)
                let session = HAPPairVerify(identity: identity, accessoryID: accessoryID)
                let response = try session.begin(peerPublicKey: field(3))
                verify = session
                return HAPHTTPResponse.pairing(TLV8.encode(response))
            case Data([3]):
                guard verify != nil else { throw HomeKitPairingError.unauthorized }
                let encrypted = try field(5)
                let controllers = try await store.list()
                guard let session = verify, channel == nil else { throw HomeKitPairingError.unauthorized }
                verify = nil
                let (identifier, secureChannel) = try session.finish(encrypted: encrypted, controllers: controllers)
                channel = secureChannel
                controllerID = identifier
                return HAPHTTPResponse.pairing(TLV8.encode([.init(type: 6, value: Data([4]))]))
            default: throw HomeKitPairingError.unauthorized
            }
        default: throw HAPHTTPError.malformed
        }
    }
    public func authenticatedController() -> String? { controllerID }
    public func decrypt(_ data: Data) throws -> Data {
        guard let channel else { throw HomeKitPairingError.unauthorized }
        return try channel.receive(data)
    }
    public func encrypt(_ data: Data) throws -> Data {
        guard let channel else { throw HomeKitPairingError.unauthorized }
        return try channel.encode(data)
    }
}
