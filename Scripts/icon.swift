import AppKit
import SwiftUI

// Renders TideIcon into Sources/Assets.xcassets/AppIcon.appiconset.
// swiftc -parse-as-library Sources/TideMark.swift Sources/Design.swift Scripts/icon.swift -o build/icon && build/icon
@main
enum IconRender {
    @MainActor static func main() throws {
        let dir = URL(fileURLWithPath: "Sources/Assets.xcassets/AppIcon.appiconset")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var images: [[String: String]] = []
        for size in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let renderer = ImageRenderer(content: TideIcon())
                renderer.scale = CGFloat(size * scale) / 1024
                guard let cg = renderer.cgImage else { fatalError("render failed") }
                let name = "icon_\(size)x\(size)@\(scale)x.png"
                let data = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])!
                try data.write(to: dir.appendingPathComponent(name))
                images.append(["idiom": "mac", "size": "\(size)x\(size)", "scale": "\(scale)x", "filename": name])
            }
        }
        let contents: [String: Any] = ["images": images, "info": ["version": 1, "author": "xcode"]]
        try JSONSerialization.data(withJSONObject: contents, options: .prettyPrinted)
            .write(to: dir.appendingPathComponent("Contents.json"))
        try #"{"info":{"version":1,"author":"xcode"}}"#.data(using: .utf8)!
            .write(to: URL(fileURLWithPath: "Sources/Assets.xcassets/Contents.json"))
    }
}
