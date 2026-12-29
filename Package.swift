// swift-tools-version: 5.9
// Pacchetto di servizio: compila il motore (App/Core) anche su macOS, così le
// rese delle pellicole si possono provare da riga di comando senza simulatore.
// L'app iOS si compila invece da Rullino.xcodeproj, che include gli stessi file.
import PackageDescription

let package = Package(
    name: "RullinoCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "RullinoCore", targets: ["RullinoCore"]),
    ],
    targets: [
        .target(
            name: "RullinoCore",
            path: "App/Core",
            resources: [.process("Resources")]
        ),
        .executableTarget(
            name: "rullino-render",
            dependencies: ["RullinoCore"],
            path: "Tools/render"
        ),
        .testTarget(
            name: "RullinoCoreTests",
            dependencies: ["RullinoCore"],
            path: "Tests/RullinoCoreTests"
        ),
    ]
)
