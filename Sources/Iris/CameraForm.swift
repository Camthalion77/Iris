import Foundation
import IrisCore

enum CameraForm {
    static func render(endpoint: URL) -> String {
        """
        <form method="post" action="/inspect">
        <input type="hidden" name="endpoint" value="\(Web.escape(endpoint.absoluteString))">
        <p><label>Όνομα χρήστη κάμερας <input name="username" required autocomplete="off"></label></p>
        <p><label>Κωδικός κάμερας <input name="password" type="password" required autocomplete="off"></label></p>
        <button>Έλεγχος σύνδεσης</button>
        </form>
        """
    }
    static func decode(_ body: String) -> [String: String]? {
        guard body.utf8.count <= 8192 else { return nil }
        var fields: [String: String] = [:]
        for pair in body.split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2,
                  let key = String(parts[0]).replacingOccurrences(of: "+", with: " ").removingPercentEncoding,
                  let value = String(parts[1]).replacingOccurrences(of: "+", with: " ").removingPercentEncoding,
                  fields[key] == nil else { return nil }
            fields[key] = value
        }
        return fields
    }
}
