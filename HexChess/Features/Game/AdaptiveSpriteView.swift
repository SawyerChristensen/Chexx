import SwiftUI
import SpriteKit

// Wraps SKView directly (instead of SwiftUI's SpriteView) because SpriteView doesn't reliably
// push updated preferredFramesPerSecond values down to its underlying SKView after creation.
// UIViewRepresentable/NSViewRepresentable share the same shape but different protocol/method
// names, so the two platforms each get their own conformance below.
#if canImport(UIKit)
struct AdaptiveSpriteView: UIViewRepresentable {
    let scene: SKScene
    let preferredFramesPerSecond: Int

    func makeUIView(context: Context) -> SKView {
        let view = SKView()
        view.preferredFramesPerSecond = preferredFramesPerSecond
#if DEBUG
        view.showsFPS = true
        view.showsNodeCount = true
#endif
        view.presentScene(scene)
        return view
    }

    func updateUIView(_ uiView: SKView, context: Context) {
        if uiView.scene !== scene {
            uiView.presentScene(scene)
        }
        if uiView.preferredFramesPerSecond != preferredFramesPerSecond {
            uiView.preferredFramesPerSecond = preferredFramesPerSecond
        }
    }
}
#elseif os(macOS)
struct AdaptiveSpriteView: NSViewRepresentable {
    let scene: SKScene
    let preferredFramesPerSecond: Int

    func makeNSView(context: Context) -> SKView {
        let view = SKView()
        view.preferredFramesPerSecond = preferredFramesPerSecond
#if DEBUG
        view.showsFPS = true
        view.showsNodeCount = true
#endif
        view.presentScene(scene)
        return view
    }

    func updateNSView(_ nsView: SKView, context: Context) {
        if nsView.scene !== scene {
            nsView.presentScene(scene)
        }
        if nsView.preferredFramesPerSecond != preferredFramesPerSecond {
            nsView.preferredFramesPerSecond = preferredFramesPerSecond
        }
    }
}
#endif
