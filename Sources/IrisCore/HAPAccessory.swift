import Foundation

public struct HAPAccessory: Sendable {
    public let name: String
    public let manufacturer: String
    public let model: String
    public let serial: String
    public init(name: String, manufacturer: String = "Iris", model: String, serial: String) {
        self.name = name
        self.manufacturer = manufacturer
        self.model = model
        self.serial = serial
    }
    public func json(camera: HAPCameraService? = nil) throws -> Data {
        func characteristic(_ iid: Int, _ type: String, _ format: String, _ permissions: [String], _ value: Any? = nil) -> [String: Any] {
            var result: [String: Any] = ["iid": iid, "type": type, "format": format, "perms": permissions]
            if let value { result["value"] = value }
            return result
        }
        let information: [String: Any] = [
            "iid": 1, "type": "3E", "characteristics": [
                characteristic(2, "14", "bool", ["pw"]),
                characteristic(3, "20", "string", ["pr"], manufacturer),
                characteristic(4, "21", "string", ["pr"], model),
                characteristic(5, "23", "string", ["pr"], name),
                characteristic(6, "30", "string", ["pr"], serial),
                characteristic(7, "52", "string", ["pr"], "0.1.0")
            ]
        ]
        let protocolInformation: [String: Any] = [
            "iid": 8, "type": "A2", "characteristics": [
                characteristic(9, "37", "string", ["pr"], "1.1")
            ]
        ]
        var services = [information, protocolInformation]
        if let camera { services.append(camera.json()) }
        return try JSONSerialization.data(withJSONObject: ["accessories": [["aid": 1, "services": services]]], options: [.sortedKeys])
    }
}
