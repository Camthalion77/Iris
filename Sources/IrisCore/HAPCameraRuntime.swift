import Foundation

public final class HAPCameraRuntime: @unchecked Sendable {
    private let lock = NSLock()
    private var stopped = false
    private var launched = false
    private var ready = false
    private var failure = false
    public init() {}
    public func stop() { lock.lock(); stopped = true; lock.unlock() }
    private func shouldStop() -> Bool { lock.lock(); defer { lock.unlock() }; return stopped }
    public func status() -> (ready: Bool, failed: Bool) {
        lock.lock(); defer { lock.unlock() }; return (ready && !stopped, failure)
    }
    private func fail() { lock.lock(); failure = true; stopped = true; lock.unlock() }
    public func start(identity: HAPCameraIdentity, port: UInt16, ipv4: String, paired: Bool, camera: HAPCameraService, registry: HAPCameraSessionRegistry) -> Bool {
        lock.lock()
        guard !launched, !stopped else { lock.unlock(); return false }
        launched = true
        lock.unlock()
        let store = HomeKitPairingStore(file: identity.pairingFile)
        let advertisement = identity.advertisement(port: port, paired: paired)
        let hostname = "iris-" + identity.identity.accessoryID.replacingOccurrences(of: ":", with: "").lowercased() + ".local."
        Thread.detachNewThread { [self] in
            do {
                try HAPTCPListener.run(address: ipv4, port: port, setupCode: identity.identity.setupCode, accessoryID: identity.identity.accessoryID, signingKey: identity.signingKey, store: store, accessory: identity.accessory, camera: camera, registry: registry, onReady: {
                    Thread.detachNewThread { [self] in
                        do {
                            let multicast = try MDNSMulticast(interface: ipv4)
                            lock.lock(); ready = true; lock.unlock()
                            try multicast.serve(service: advertisement, hostname: hostname, ipv4: ipv4, shouldStop: { self.shouldStop() }, refresh: {
                                guard let data = try? Data(contentsOf: identity.pairingFile),
                                      let controllers = try? JSONDecoder().decode([HomeKitController].self, from: data) else { return nil }
                                return identity.advertisement(port: port, paired: !controllers.isEmpty)
                            })
                        } catch { fail() }
                    }
                }, shouldStop: { self.shouldStop() })
            } catch { fail() }
        }
        return true
    }
}
