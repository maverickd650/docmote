import SwiftUI
import UIKit

enum Theme {
    static let canvas = dynamic(dark: (0.035, 0.035, 0.043), light: (0.965, 0.965, 0.973))
    static let surface = dynamic(dark: (0.086, 0.086, 0.102), light: (1, 1, 1))
    static let raised = dynamic(dark: (0.137, 0.137, 0.161), light: (0.925, 0.925, 0.941))
    static let hairline = Color.primary.opacity(0.08)

    private static func dynamic(dark: (Double, Double, Double), light: (Double, Double, Double)) -> Color {
        Color(uiColor: UIColor { traits in
            let (red, green, blue) = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: red, green: green, blue: blue, alpha: 1)
        })
    }
}

enum Appearance: String, CaseIterable {
    case dark, light, system

    static let key = "appearance"

    var colorScheme: ColorScheme? {
        switch self {
        case .dark: .dark
        case .light: .light
        case .system: nil
        }
    }
}

/// A list on the app's own background, with quiet separators.
struct ThemedList<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        List {
            Group { content }
                .listRowBackground(Theme.surface)
                .listRowSeparatorTint(Theme.hairline)
        }
        .listSectionSpacing(20)
        .scrollContentBackground(.hidden)
        .background(Theme.canvas)
    }
}

struct SectionTitle: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.footnote.weight(.medium))
            .foregroundStyle(.secondary)
            .textCase(nil)
    }
}

/// Name on the left, detail on the right, with an optional quieter second line.
struct StatusRow<Subtitle: View, Trailing: View>: View {
    let color: Color
    let status: String
    let title: String
    @ViewBuilder let subtitle: Subtitle
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            StatusDot(color: color, label: status)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.body.weight(.medium)).lineLimit(1)
                subtitle.font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            trailing.font(.footnote).foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(.vertical, 3)
    }
}

struct StatusDot: View {
    let color: Color
    let label: String

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 8, height: 8)
            .accessibilityLabel(label)
    }
}

/// An icon over a word, for a row of two or three equal actions.
struct ActionButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.footnote.weight(.medium))
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.hairline) }
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.4)
            .contentShape(RoundedRectangle(cornerRadius: 16))
    }
}

/// A small filled button for the end of a row.
struct RowButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.tint)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Theme.raised, in: Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.4)
            .contentShape(Capsule())
    }
}

struct DetailRow<Value: View>: View {
    let title: String
    let value: Value

    init(_ title: String, @ViewBuilder value: () -> Value) {
        self.title = title
        self.value = value()
    }

    var body: some View {
        HStack(spacing: 16) {
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            value.lineLimit(1).truncationMode(.middle)
        }
        .font(.subheadline)
    }
}

extension DetailRow where Value == Text {
    init(_ title: String, _ value: String, monospaced: Bool = false) {
        self.init(title) { Text(value).monospaced(monospaced) }
    }
}
