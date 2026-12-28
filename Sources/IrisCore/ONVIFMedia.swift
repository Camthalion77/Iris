import Foundation
import FoundationXML

public enum ONVIFMedia {
    public static let namespace = "http://www.onvif.org/ver10/media/wsdl"
    public static func profiles() -> Data {
        envelope("<m:GetProfiles/>")
    }
    public static func streamURI(profileToken: String) -> Data {
        let token = profileToken.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
        return envelope("<m:GetStreamUri><m:StreamSetup><t:Stream>RTP-Unicast</t:Stream><t:Transport><t:Protocol>RTSP</t:Protocol></t:Transport></m:StreamSetup><m:ProfileToken>\(token)</m:ProfileToken></m:GetStreamUri>")
    }
    private static func envelope(_ body: String) -> Data {
        Data("""
        <s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope" xmlns:m="http://www.onvif.org/ver10/media/wsdl" xmlns:t="http://www.onvif.org/ver10/schema"><s:Body>\(body)</s:Body></s:Envelope>
        """.utf8)
    }
    public static func parseProfiles(_ data: Data) -> [String] {
        parse(data)?.tokens ?? []
    }
    public static func parseStreamURI(_ data: Data) -> URL? {
        guard let value = parse(data)?.uri, let url = URL(string: value), url.scheme?.lowercased() == "rtsp", url.host != nil else { return nil }
        return url
    }
    private static func parse(_ data: Data) -> MediaParser? {
        guard data.count <= 1_048_576 else { return nil }
        let delegate = MediaParser()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        return parser.parse() ? delegate : nil
    }
}
private final class MediaParser: NSObject, XMLParserDelegate {
    var tokens: [String] = []
    var uri: String?
    private var readingURI = false
    private var buffer = ""
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName: String?, attributes attributeDict: [String: String]) {
        if elementName == "Profiles", namespaceURI == ONVIFMedia.namespace, let token = attributeDict["token"] { tokens.append(token) }
        if elementName == "Uri", namespaceURI == "http://www.onvif.org/ver10/schema" { readingURI = true; buffer = "" }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if readingURI { buffer += string }
    }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName: String?) {
        if readingURI, elementName == "Uri" { uri = buffer.trimmingCharacters(in: .whitespacesAndNewlines); readingURI = false }
    }
}
