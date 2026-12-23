// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "RosaryKit",
  platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
  products: [.library(name: "RosaryKit", targets: ["RosaryKit"])],
  targets: [
    .target(name: "RosaryKit"),
    .testTarget(name: "RosaryKitTests", dependencies: ["RosaryKit"]),
  ],
  swiftLanguageModes: [.v6]
)
