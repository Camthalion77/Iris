import Foundation
import FoundationXML

public enum ONVIFServices {
    public static func mediaEndpoint(from data: Data, device: URL) -> URL? {
        guard data.count <= 1_048_576 else { return nil }
        let delegate = ServiceParser()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse() else { return nil }
        return delegate.media.compactMap { URL(string: $0) }.first {
            $0.host?.lowercased() == device.host?.lowercased() &&
            ["http", "https"].contains($0.scheme?.lowercased() ?? "") &&
            $0.user == nil && $0.password == nil
        }
    }
}
private final class ServiceParser: NSObject, XMLParserDelegate {
    var media: [String] = []
    private var service = false
    private var field: String?
    private var buffer = ""
    private var namespace = ""
    private var address = ""
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName: String?, attributes attributeDict: [String: String]) {
        guard namespaceURI == "http://www.onvif.org/ver10/device/wsdl" else { return }
        if elementName == "Service" { service = true; namespace = ""; address = "" }
        if service && ["Namespace", "XAddr"].contains(elementName) { field = elementName; buffer = "" }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if field != nil { buffer += string }
    }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName: String?) {
        guard namespaceURI == "http://www.onvif.org/ver10/device/wsdl" else { return }
        if field == elementName {
            let value = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
            if elementName == "Namespace" { namespace = value } else { address = value }
            field = nil
        }
        if elementName == "Service" {
            if namespace == ONVIFMedia.namespace { media.append(address) }
            service = false
        }
    }
}

public struct CameraInspection: Sendable {
    public let information: [String: String]
    public let profiles: [String]
    public let details: [MediaProfile]
    public let streams: [URL]
    public static func inspect(endpoint: URL, credentials: ONVIFCredentials) async throws -> CameraInspection {
        let client = try ONVIFClient(endpoint: endpoint, credentials: credentials)
        let information = try await client.deviceInformation()
        let services = try await client.request(.services)
        guard let media = ONVIFServices.mediaEndpoint(from: services, device: endpoint) else { throw ONVIFClientError.invalidResponse }
        let mediaClient = try MediaClient(endpoint: media, credentials: credentials)
        let details = try await mediaClient.profileDetails()
        let profiles = details.map { $0.token }
        var streams: [URL] = []
        for profile in profiles.prefix(16) {
            streams.append(try await mediaClient.streamURI(profileToken: profile))
        }
        return CameraInspection(information: information, profiles: Array(profiles.prefix(16)), details: Array(details.prefix(16)), streams: streams)
    }
}
