import SwiftUI

/// An information or warning message. The icon and title carry the meaning,
/// so it never relies on colour alone.
@MainActor
struct BannerView: View {
    enum Kind {
        case info, warning

        var tint: Color { self == .info ? .blue : .orange }
    }

    let kind: Kind
    let title: String
    var message: String?
    let systemImage: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: systemImage)
                .foregroundStyle(kind.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold))
                if let message {
                    Text(message).font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(kind == .warning ? "Warning: \(title). \(message ?? "")" : "\(title). \(message ?? "")")
    }
}
