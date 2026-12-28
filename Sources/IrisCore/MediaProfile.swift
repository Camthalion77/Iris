import Foundation
import FoundationXML

public struct MediaProfile: Sendable {
    public let token: String
    public var name: String?
    public var codec: String?
    public var width: Int?
    public var height: Int?
    public var frameRate: Int?
    public var bitrate: Int?
    public var audioCodec: String?
    public static func parse(_ data: Data) -> [MediaProfile] {
        guard data.count <= 1_048_576 else { return [] }
        let delegate = ProfileParser()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        return parser.parse() ? delegate.profiles : []
    }
}
private final class ProfileParser: NSObject, XMLParserDelegate {
    var profiles: [MediaProfile] = []
    private var current: MediaProfile?
    private var path: [String] = []
    private var buffer = ""
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName: String?, attributes attributeDict: [String: String]) {
        path.append(elementName)
        buffer = ""
        if elementName == "Profiles", namespaceURI == ONVIFMedia.namespace, let token = attributeDict["token"] {
            current = MediaProfile(token: token)
        }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { buffer += string }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName: String?) {
        let value = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        if current != nil {
            if namespaceURI == "http://www.onvif.org/ver10/schema" {
                if path.contains("VideoEncoderConfiguration") {
                    switch elementName {
                    case "Encoding": current?.codec = value
                    case "Width": current?.width = Int(value)
                    case "Height": current?.height = Int(value)
                    case "FrameRateLimit": current?.frameRate = Int(value)
                    case "BitrateLimit": current?.bitrate = Int(value)
                    default: break
                    }
                } else if path.contains("AudioEncoderConfiguration"), elementName == "Encoding" {
                    current?.audioCodec = value
                } else if elementName == "Name", path.dropLast().last == "Profiles" {
                    current?.name = value
                }
            }
            if elementName == "Profiles", namespaceURI == ONVIFMedia.namespace, let profile = current {
                profiles.append(profile)
                current = nil
            }
        }
        if !path.isEmpty { path.removeLast() }
        buffer = ""
    }
}
