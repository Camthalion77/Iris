import Foundation

public struct HomeKitController: Codable, Sendable {
    public let identifier: String
    public let publicKey: Data
    public let administrator: Bool
    public init(identifier: String, publicKey: Data, administrator: Bool) {
        self.identifier = identifier
        self.publicKey = publicKey
        self.administrator = administrator
    }
}

public enum HomeKitPairingError: Error {
    case invalidController, unauthorized, alreadyPaired, keyMismatch, capacity
}

public actor HomeKitPairingStore {
    private let file: URL
    public init(file: URL) { self.file = file }
    public func list() throws -> [HomeKitController] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        return try JSONDecoder().decode([HomeKitController].self, from: Data(contentsOf: file))
    }
    public func establishFirst(_ controller: HomeKitController) throws {
        guard try list().isEmpty else { throw HomeKitPairingError.alreadyPaired }
        guard controller.administrator else { throw HomeKitPairingError.unauthorized }
        try validate(controller)
        try save([controller])
    }
    public func add(_ controller: HomeKitController, authorizedBy identifier: String) throws {
        var entries = try list()
        guard entries.contains(where: { $0.identifier == identifier && $0.administrator }) else { throw HomeKitPairingError.unauthorized }
        try validate(controller)
        if let index = entries.firstIndex(where: { $0.identifier == controller.identifier }) {
            guard entries[index].publicKey == controller.publicKey else { throw HomeKitPairingError.keyMismatch }
            entries[index] = controller
        } else {
            guard entries.count < 64 else { throw HomeKitPairingError.capacity }
            entries.append(controller)
        }
        try save(entries.contains(where: { $0.administrator }) ? entries : [])
    }
    public func remove(_ identifier: String, authorizedBy administrator: String) throws {
        var entries = try list()
        guard entries.contains(where: { $0.identifier == administrator && $0.administrator }) else { throw HomeKitPairingError.unauthorized }
        entries.removeAll { $0.identifier == identifier }
        try save(entries.contains(where: { $0.administrator }) ? entries : [])
    }
    private func validate(_ controller: HomeKitController) throws {
        guard !controller.identifier.isEmpty, controller.identifier.utf8.count <= 64, controller.publicKey.count == 32 else { throw HomeKitPairingError.invalidController }
    }
    private func save(_ entries: [HomeKitController]) throws {
        let directory = file.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let temporary = directory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temporary) }
        guard FileManager.default.createFile(atPath: temporary.path, contents: try JSONEncoder().encode(entries), attributes: [.posixPermissions: 0o600]) else { throw CocoaError(.fileWriteUnknown) }
        if FileManager.default.fileExists(atPath: file.path) {
            _ = try FileManager.default.replaceItemAt(file, withItemAt: temporary)
        } else {
            try FileManager.default.moveItem(at: temporary, to: file)
        }
    }
}
