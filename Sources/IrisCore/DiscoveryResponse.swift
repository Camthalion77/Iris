import Foundation
import FoundationXML

public struct DiscoveryResponse: Sendable {
    public let addresses: [URL]
    public let scopes: [String]
    public static func parse(_ data: Data) -> DiscoveryResponse? {
        guard data.count <= 65535 else { return nil }
        let delegate = DiscoveryParser()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse(), !delegate.addresses.isEmpty else { return nil }
        return DiscoveryResponse(addresses: delegate.addresses, scopes: delegate.scopes)
    }
}
private final class DiscoveryParser: NSObject, XMLParserDelegate {
    var addresses: [URL] = []
    var scopes: [String] = []
    private var field: String?
    private var buffer = ""
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName: String?, attributes attributeDict: [String: String]) {
        if namespaceURI == "http://schemas.xmlsoap.org/ws/2005/04/discovery" && ["XAddrs", "Scopes"].contains(elementName) {
            field = elementName
            buffer = ""
        }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if field != nil { buffer += string }
    }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName: String?) {
        guard field == elementName else { return }
        let values = buffer.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        if elementName == "XAddrs" {
            addresses += values.compactMap { value in
                guard let url = URL(string: value), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme), url.host != nil, url.user == nil, url.password == nil else { return nil }
                return url
            }
        } else { scopes += values }
        field = nil
        buffer = ""
    }
}
