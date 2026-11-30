import SwiftUI

struct ActionProgress: View {
  let message: String

  init(_ message: String) { self.message = message }

  var body: some View {
    HStack(spacing: 6) {
      ProgressView().controlSize(.small).accessibilityHidden(true)
      Text(message)
    }
    .font(.callout)
    .foregroundStyle(.secondary)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("action-progress")
  }
}
