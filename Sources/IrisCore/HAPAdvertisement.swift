import Foundation

public struct HAPAdvertisement: Sendable {
    public let name: String
    public let accessoryID: String
    public let port: UInt16
    public let paired: Bool
    public let configurationNumber: UInt16
    public let setupHash: String?
    public init(name: String, accessoryID: String, port: UInt16, paired: Bool, configurationNumber: UInt16 = 1, setupHash: String? = nil) {
        self.name = name
        self.accessoryID = accessoryID
        self.port = port
        self.paired = paired
        self.configurationNumber = max(1, configurationNumber)
        self.setupHash = setupHash
    }
    public static let serviceType = "_hap._tcp.local."
    public var records: [String] {
        var result = ["c#=\(configurationNumber)", "ff=0", "id=\(accessoryID)", "md=Iris", "pv=1.1", "s#=1", "sf=\(paired ? 0 : 1)", "ci=17"]
        if let setupHash { result.append("sh=\(setupHash)") }
        return result
    }
    public func txtData() throws -> Data {
        var data = Data()
        for record in records {
            let bytes = Data(record.utf8)
            guard bytes.count <= 255 else { throw HAPAdvertisementError.invalidRecord }
            data.append(UInt8(bytes.count))
            data.append(bytes)
        }
        return data
    }
}
public enum HAPAdvertisementError: Error { case invalidRecord }
