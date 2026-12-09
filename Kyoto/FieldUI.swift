import SwiftUI

enum Field {
    static let background = Color(red: 0.065, green: 0.073, blue: 0.071)
    static let panel = Color(red: 0.11, green: 0.12, blue: 0.113)
    static let ink = Color(red: 0.92, green: 0.91, blue: 0.85)
    static let amber = Color(red: 0.87, green: 0.71, blue: 0.48)
    static let quiet = Color(red: 0.67, green: 0.69, blue: 0.64)
}

struct Eyebrow: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased()).font(.system(.caption2, design: .monospaced).weight(.semibold))
            .tracking(1.4).foregroundStyle(Field.amber)
    }
}

struct FieldButton: ButtonStyle {
    var primary = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.weight(.semibold)).padding(.horizontal, 16).frame(minHeight: 46)
            .frame(maxWidth: .infinity).foregroundStyle(primary ? Field.background : Field.ink)
            .background(primary ? Field.amber : Field.panel, in: RoundedRectangle(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

struct GlyphButton: View {
    var name: String
    var label: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: name).font(.body.weight(.medium)).frame(width: 44, height: 44)
                .background(Field.panel, in: Circle())
        }.accessibilityLabel(label).foregroundStyle(Field.ink)
    }
}

struct PhotoSurface<Overlay: View>: View {
    let image: CGImage
    @ViewBuilder var overlay: (CGSize) -> Overlay
    var body: some View {
        GeometryReader { proxy in
            let ratio = CGFloat(image.width) / CGFloat(image.height)
            let w = min(proxy.size.width, proxy.size.height * ratio)
            let size = CGSize(width: w, height: w/ratio)
            ZStack {
                Image(decorative: image, scale: 1).resizable()
                overlay(size)
            }
            .frame(width: size.width, height: size.height).coordinateSpace(name: "photoSurface").clipped()
            .position(x: proxy.size.width/2, y: proxy.size.height/2)
        }.background(Color.black.opacity(0.6))
    }
}

struct Marker: View {
    var label: String?
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Circle().stroke(.black.opacity(0.7), lineWidth: 3)
            Circle().strokeBorder(label == nil ? Field.ink.opacity(0.85) : Field.amber,
                                  style: StrokeStyle(lineWidth: label == nil ? 1 : 1.8, dash: label == nil ? [5, 3] : []))
            if let label {
                Text(label).font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(Field.background).padding(3).background(Field.amber, in: Capsule())
                    .offset(x: 7, y: -5)
            }
        }.frame(width: 28, height: 28)
    }
}

func location(_ point: CGPoint, in size: CGSize) -> Spot {
    Spot(x: min(1, max(0, point.x/size.width)), y: min(1, max(0, point.y/size.height)))
}

struct FieldInput: View {
    let title: String
    @Binding var text: String
    var limit = 150
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(Field.quiet)
            TextField(title, text: $text, axis: .vertical).lineLimit(1...4)
                .accessibilityIdentifier(title)
                .focused($isFocused)
                .padding(10).background(Field.panel, in: RoundedRectangle(cornerRadius: 8))
                .onChange(of: text) { _, value in
                    if value.count > limit { text = String(value.prefix(limit)) }
                }
        }
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded { isFocused = true })
    }
}
