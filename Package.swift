// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "Iris", targets: [.systemLibrary(name: "CLibSRTP", pkgConfig: "libsrtp2", providers: [.apt(["libsrtp2-dev"])]), .target(name: "IrisCore", dependencies: ["CLibSRTP"]), .executableTarget(name: "Iris", dependencies: ["IrisCore"]), .testTarget(name: "IrisCoreTests", dependencies: ["IrisCore"])])
