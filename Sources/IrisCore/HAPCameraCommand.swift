import Foundation

public enum HAPCameraCommand {
    case setup(HAPStreamEndpoints)
    case select(HAPStreamSelection)
    case active(Bool)
    public static func parse(_ request: HAPCharacteristicWrite.Request) throws -> HAPCameraCommand {
        guard request.aid == 1, request.ev == nil, let value = request.value else { throw HAPEndpointError.invalid }
        switch (request.iid, value) {
        case (HAPCameraService.endpointsIID, .string(let encoded)):
            guard encoded.utf8.count <= 8192, let data = Data(base64Encoded: encoded) else { throw HAPEndpointError.invalid }
            return .setup(try HAPStreamEndpoints.parse(data))
        case (HAPCameraService.selectionIID, .string(let encoded)):
            guard encoded.utf8.count <= 8192, let data = Data(base64Encoded: encoded) else { throw HAPEndpointError.invalid }
            return .select(try HAPStreamSelection.parse(data))
        case (HAPCameraService.activeIID, .integer(let value)):
            guard value == 0 || value == 1 else { throw HAPEndpointError.invalid }
            return .active(value == 1)
        default:
            throw HAPEndpointError.invalid
        }
    }
}
