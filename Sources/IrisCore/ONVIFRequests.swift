import Foundation

public enum ONVIFRequest: String, Sendable {
    case deviceInformation = "GetDeviceInformation"
    case capabilities = "GetCapabilities"
    case services = "GetServices"

    public func envelope() -> Data {
        let argument: String
        switch self {
        case .deviceInformation: argument = ""
        case .capabilities: argument = "<tds:Category>All</tds:Category>"
        case .services: argument = "<tds:IncludeCapability>true</tds:IncludeCapability>"
        }
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope" xmlns:tds="http://www.onvif.org/ver10/device/wsdl">
          <s:Body><tds:\(rawValue)>\(argument)</tds:\(rawValue)></s:Body>
        </s:Envelope>
        """
        return Data(xml.utf8)
    }
    public var action: String {
        "http://www.onvif.org/ver10/device/wsdl/" + rawValue
    }
}
