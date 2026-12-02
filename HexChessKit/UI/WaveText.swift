import SwiftUI
#if canImport(UIKit)
import UIKit
private typealias PlatformFont = UIFont
#elseif os(macOS)
import AppKit
private typealias PlatformFont = NSFont
#endif

/// A title whose letters bob up and down in a slow wave: "Game Over!", "Pawn Promotion!".
/// Shrinks to fit the width it is given rather than wrapping.
public struct WaveText: View {
    let text: String
    let fontSize: CGFloat

    @State private var time: Double = 0.0

    public init(text: String, fontSize: CGFloat) {
        self.text = text
        self.fontSize = fontSize
    }

    private var amplitude: CGFloat { fontSize * 0.1 }

    private var naturalTextWidth: CGFloat {
        let baseDescriptor = PlatformFont.systemFont(ofSize: fontSize, weight: .semibold).fontDescriptor
        let descriptor = baseDescriptor.withDesign(.serif) ?? baseDescriptor
        #if canImport(UIKit)
        let font = PlatformFont(descriptor: descriptor, size: fontSize)
        #else
        let font = PlatformFont(descriptor: descriptor, size: fontSize) ?? PlatformFont.systemFont(ofSize: fontSize, weight: .semibold)
        #endif
        return (text as NSString).size(withAttributes: [.font: font]).width
    }

    public var body: some View {
        GeometryReader { geo in
            let scale = min(1.0, geo.size.width / max(naturalTextWidth, 1))
            let characters = Array(text)

            HStack(spacing: 0) {
                ForEach(0..<characters.count, id: \.self) { index in
                    Text(String(characters[index]))
                        .font(.system(size: fontSize, weight: .semibold, design: .serif))
                        .modifier(WaveEffect(time: time, index: index, amplitude: amplitude))
                }
            }
            .fixedSize()
            .scaleEffect(scale)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .frame(height: fontSize + amplitude * 2)
        .onAppear {
            withAnimation(.linear(duration: 30).repeatForever(autoreverses: false)) {
                time = 360
            }
        }
    }
}

/// Moves one letter of a `WaveText` up or down along a sine wave.
private struct WaveEffect: GeometryEffect {
    var time: Double
    let index: Int
    let amplitude: CGFloat
    let frequency: Double = 0.5

    var animatableData: Double {
        get { time }
        set { time = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let yOffset = sin((time + Double(index)) * frequency) * amplitude
        return ProjectionTransform(CGAffineTransform(translationX: 0, y: yOffset))
    }
}
