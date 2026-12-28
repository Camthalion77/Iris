// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "Iris", dependencies: [.package(url: "https://github.com/apple/swift-crypto.git", exact: "3.12.3")], targets: [.systemLibrary(name: "CLibSRTP", pkgConfig: "libsrtp2", providers: [.apt(["libsrtp2-dev"])]), .target(name: "IrisCore", dependencies: ["CLibSRTP", .product(name: "Crypto", package: "swift-crypto")]), .executableTarget(name: "Iris", dependencies: ["IrisCore"]), .testTarget(name: "IrisCoreTests", dependencies: ["IrisCore"])])
