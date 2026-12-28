import Foundation
import FoundationNetworking
import FoundationXML

public enum ONVIFClientError: Error {
    case invalidEndpoint, httpStatus(Int), invalidResponse
}
public struct ONVIFClient: Sendable {
    public let endpoint: URL
    private let credentials: ONVIFCredentials?
    public init(endpoint: URL, credentials: ONVIFCredentials? = nil) throws {
        guard let scheme = endpoint.scheme?.lowercased(), ["http", "https"].contains(scheme), endpoint.host != nil, endpoint.user == nil, endpoint.password == nil else {
            throw ONVIFClientError.invalidEndpoint
        }
        self.endpoint = endpoint
        self.credentials = credentials
    }
    public func request(_ operation: ONVIFRequest) async throws -> Data {
        return try await send(operation.envelope(), action: operation.action)
    }
    public func send(_ envelope: Data, action: String) async throws -> Data {
        var request = URLRequest(url: endpoint, timeoutInterval: 8)
        request.httpMethod = "POST"
        request.setValue("application/soap+xml; charset=utf-8; action=\"\(action)\"", forHTTPHeaderField: "Content-Type")
        request.httpBody = credentials?.authenticate(envelope) ?? envelope
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForResource = 10
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ONVIFClientError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else { throw ONVIFClientError.httpStatus(http.statusCode) }
        guard data.count <= 1_048_576 else { throw ONVIFClientError.invalidResponse }
        return data
    }
    public func deviceInformation() async throws -> [String: String] {
        let data = try await request(.deviceInformation)
        let delegate = DeviceInformationParser()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse(), !delegate.values.isEmpty else { throw ONVIFClientError.invalidResponse }
        return delegate.values
    }
}
private final class DeviceInformationParser: NSObject, XMLParserDelegate {
    var values: [String: String] = [:]
    private var field: String?
    private var buffer = ""
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName: String?, attributes attributeDict: [String: String]) {
        if namespaceURI == "http://www.onvif.org/ver10/device/wsdl", ["Manufacturer", "Model", "FirmwareVersion", "SerialNumber", "HardwareId"].contains(elementName) {
            field = elementName
            buffer = ""
        }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if field != nil { buffer += string }
    }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName: String?) {
        guard field == elementName else { return }
        values[elementName] = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        field = nil
    }
}
