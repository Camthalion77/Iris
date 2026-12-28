import Foundation

public enum HAPCharacteristics {
    public static func read(path: String, accessory: HAPAccessory, camera: HAPCameraService? = nil, endpointResponse: Data? = nil) throws -> (status: String, body: Data) {
        guard let components = URLComponents(string: path),
              components.path == "/characteristics",
              let query = components.queryItems,
              query.filter({ $0.name == "id" }).count == 1,
              let ids = query.first(where: { $0.name == "id" })?.value else { throw HAPHTTPError.malformed }
        let requested = ids.split(separator: ",", omittingEmptySubsequences: false)
        guard (1...64).contains(requested.count) else { throw HAPHTTPError.malformed }
        let root = try JSONSerialization.jsonObject(with: accessory.json(camera: camera)) as? [String: Any]
        let accessories = root?["accessories"] as? [[String: Any]] ?? []
        var result: [[String: Any]] = []
        var failed = false
        for id in requested {
            let pair = id.split(separator: ".", omittingEmptySubsequences: false)
            guard pair.count == 2, let aid = Int(pair[0]), let iid = Int(pair[1]), aid > 0, iid > 0 else { throw HAPHTTPError.malformed }
            var item: [String: Any] = ["aid": aid, "iid": iid]
            let services = accessories.first(where: { $0["aid"] as? Int == aid })?["services"] as? [[String: Any]] ?? []
            let characteristic = services.flatMap { $0["characteristics"] as? [[String: Any]] ?? [] }.first { $0["iid"] as? Int == iid }
            if let characteristic {
                let perms = characteristic["perms"] as? [String] ?? []
                if perms.contains("pr"), let value = characteristic["value"] {
                    item["value"] = iid == HAPCameraService.endpointsIID && aid == 1 ? (endpointResponse ?? Data()).base64EncodedString() : value
                    if query.contains(where: { $0.name == "type" && $0.value == "1" }) { item["type"] = characteristic["type"] }
                    if query.contains(where: { $0.name == "perms" && $0.value == "1" }) { item["perms"] = perms }
                    if query.contains(where: { $0.name == "meta" && $0.value == "1" }) { item["format"] = characteristic["format"] }
                    if query.contains(where: { $0.name == "ev" && $0.value == "1" }) { item["ev"] = false }
                } else { item["status"] = -70405; failed = true }
            } else { item["status"] = -70409; failed = true }
            result.append(item)
        }
        if failed {
            result = result.map { item in
                var item = item
                if item["status"] == nil { item["status"] = 0 }
                return item
            }
        }
        return (failed ? "207 Multi-Status" : "200 OK", try JSONSerialization.data(withJSONObject: ["characteristics": result]))
    }
}
