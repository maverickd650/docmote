import SwiftUI

/// A labelled text box. Tapping the label works too, and autocorrect and smart punctuation stay out of the way.
struct FieldRow<Field: Hashable>: View {
    let title: String
    let prompt: String
    @Binding var text: String
    let field: Field
    @FocusState.Binding var focus: Field?
    /// Hides the text whenever it isn't being edited.
    var isSecret = false

    private var isHidden: Bool { isSecret && !text.isEmpty && focus != field }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { focus = field }
                .accessibilityHidden(true)
            // Not a SecureField, even for keys. iOS takes two of those for a new password and its
            // confirmation, and its strong password prompt can clear one when you move to the other.
            TextField(prompt, text: $text)
                .focused($focus, equals: field)
                .foregroundStyle(isHidden ? Color.clear : Color.primary)
                .overlay(alignment: .leading) {
                    if isHidden {
                        Text(verbatim: "••••••••••••")
                            .foregroundStyle(.secondary)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                // Unlike the default keyboard, this one doesn't turn "--" into a dash.
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .privacySensitive(isSecret)
                .accessibilityLabel(title)
        }
        .padding(.vertical, 2)
    }
}
