import Foundation

/// Δημιουργία μηνύματος WS-Discovery. Η μεταφορά UDP υλοποιείται χωριστά.
public enum ONVIFDiscovery {
    public static let multicastAddress = "239.255.255.250"
    public static let port: UInt16 = 3702
    public static func probe(id: UUID = UUID()) -> Data {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope" xmlns:a="http://schemas.xmlsoap.org/ws/2004/08/addressing" xmlns:d="http://schemas.xmlsoap.org/ws/2005/04/discovery" xmlns:dn="http://www.onvif.org/ver10/network/wsdl">
          <s:Header>
            <a:MessageID>urn:uuid:\(id.uuidString)</a:MessageID>
            <a:To>urn:schemas-xmlsoap-org:ws:2005:04:discovery</a:To>
            <a:Action>http://schemas.xmlsoap.org/ws/2005/04/discovery/Probe</a:Action>
          </s:Header>
          <s:Body><d:Probe><d:Types>dn:NetworkVideoTransmitter</d:Types></d:Probe></s:Body>
        </s:Envelope>
        """
        return Data(xml.utf8)
    }
}
