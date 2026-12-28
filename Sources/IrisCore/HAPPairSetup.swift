import Foundation

public actor HAPPairSetup {
    private enum State { case idle, challenged, exchange, finished, failed }
    private var state = State.idle
    private let setupCode: String
    private let accessoryID: String
    private let signingKey: URL
    private let store: HomeKitPairingStore
    private let srp = HAPSRPSession(provider: HAPSRPServer())
    private var exchange: HAPPairSetupExchange?
    public init(setupCode: String, accessoryID: String, signingKey: URL, store: HomeKitPairingStore) {
        self.setupCode = setupCode
        self.accessoryID = accessoryID
        self.signingKey = signingKey
        self.store = store
    }
    public func handle(_ data: Data) async throws -> Data {
        do {
            let message = try HAPPairSetupMessage.parse(data)
            switch (state, message) {
            case (.idle, .start):
                state = .failed
                guard try await store.list().isEmpty else { throw HomeKitPairingError.alreadyPaired }
                let response = try srp.begin(setupCode: setupCode)
                state = .challenged
                return TLV8.encode(response)
            case (.challenged, .proof(let publicKey, let proof)):
                state = .failed
                let result = try srp.verify(publicKey: publicKey, proof: proof)
                let identity = try HomeKitSigningIdentity.loadOrCreate(at: signingKey)
                exchange = try HAPPairSetupExchange(sessionKey: result.sessionKey, identity: identity, accessoryID: accessoryID)
                state = .exchange
                return TLV8.encode(result.response)
            case (.exchange, .exchange(let encrypted)):
                state = .failed
                guard let exchange else { throw HomeKitPairingError.unauthorized }
                self.exchange = nil
                let result = try exchange.exchange(encrypted)
                try await store.establishFirst(result.controller)
                state = .finished
                return TLV8.encode(result.response)
            default:
                throw HomeKitPairingError.unauthorized
            }
        } catch {
            state = .failed
            exchange = nil
            throw error
        }
    }
}
