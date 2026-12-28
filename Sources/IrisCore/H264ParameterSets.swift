import Foundation

public struct H264ParameterSets: Sendable {
    public private(set) var sps: Data?
    public private(set) var pps: Data?
    public init() {}
    public mutating func seed(spropParameterSets: String) {
        for value in spropParameterSets.split(separator: ",") {
            if let data = Data(base64Encoded: String(value)), data.count <= 65536 {
                observe(data)
            }
        }
    }
    public mutating func observe(_ nal: Data) {
        guard let first = nal.first, first & 128 == 0, nal.count <= 65536 else { return }
        switch first & 31 {
        case 7: sps = nal
        case 8: pps = nal
        default: break
        }
    }
    public mutating func annexB(_ units: [Data]) -> Data {
        for unit in units { observe(unit) }
        let types = units.compactMap { $0.first.map { $0 & 31 } }
        var output = Data()
        func append(_ unit: Data) {
            output.append(contentsOf: [0, 0, 0, 1])
            output.append(unit)
        }
        if types.contains(5) {
            if !types.contains(7), let sps { append(sps) }
            if !types.contains(8), let pps { append(pps) }
        }
        for unit in units where !unit.isEmpty { append(unit) }
        return output
    }
}
