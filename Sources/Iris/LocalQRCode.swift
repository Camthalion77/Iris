import Foundation

enum LocalQRCode {
    static func imageURI(_ payload: String) -> String? {
        guard payload.hasPrefix("X-HM://"), payload.utf8.count == 20,
              payload.dropFirst(7).utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) }) else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/qrencode")
        process.arguments = ["-t", "PNG", "-o", "-", "-s", "6", "-m", "4", "-l", "M"]
        let input = Pipe()
        let output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            try input.fileHandleForWriting.write(contentsOf: Data(payload.utf8))
            try input.fileHandleForWriting.close()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0, data.count <= 65536,
                  data.starts(with: [137,80,78,71,13,10,26,10]) else { return nil }
            return "data:image/png;base64," + data.base64EncodedString()
        } catch { if process.isRunning { process.terminate() }; return nil }
    }
}
