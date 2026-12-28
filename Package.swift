// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "Iris", targets: [.target(name: "IrisCore"), .executableTarget(name: "Iris", dependencies: ["IrisCore"])])
