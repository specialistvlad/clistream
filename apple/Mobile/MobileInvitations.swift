import SwiftUI

struct InvitationPasteButton: View {
  private struct Invitation: Transferable {
    let value: String
    static var transferRepresentation: some TransferRepresentation {
      ProxyRepresentation(importing: { (text: String) in Self(value: text) })
      ProxyRepresentation(importing: { (url: URL) in Self(value: url.absoluteString) })
    }
  }
  let review: (String) -> Void
  var body: some View {
    PasteButton(payloadType: Invitation.self) { items in
      if let invitation = items.first { review(invitation.value) }
    }
  }
}

@MainActor final class MobileInvitations: ObservableObject {
  enum Page { case review, scan }
  @Published var page: Page?
  @Published var link = ""
  @Published var submitting = false
  @Published var submissionError: String?

  func add(_ value: String = "") {
    guard !submitting else { return }
    submissionError = nil
    link = value
    page = .review
  }
  func scan() { if !submitting { page = .scan } }
  @discardableResult func scanned(_ value: String) -> Bool {
    guard !submitting else { return false }
    let info = Core.inspect(value)
    guard info.Error == nil, info.Address != nil, info.Pin != nil else { return false }
    add(value)
    return true
  }
}

struct MobileInvitationPresentation: ViewModifier {
  @ObservedObject var flow: MobileInvitations
  @ObservedObject var connection: Connection
  let enroll: (String) async -> String?

  func body(content: Content) -> some View {
    content.onOpenURL { url in
      guard url.scheme == "clistream", !flow.submitting else { return }
      if !flow.scanned(url.absoluteString) { connection.pairingError = "Invalid invitation" }
    }
    .sheet(
      isPresented: Binding(get: { flow.page != nil }, set: { if !$0 && !flow.submitting { flow.page = nil } })
    ) {
      MobileInvitationSheet(flow: flow) {
        guard !flow.submitting else { return }
        let value = flow.link.trimmingCharacters(in: .whitespacesAndNewlines)
        flow.submitting = true
        flow.submissionError = nil
        Task {
          let error = await enroll(value)
          flow.submitting = false
          flow.submissionError = error
          if error == nil { flow.page = nil; flow.link = "" }
        }
      }.interactiveDismissDisabled(flow.submitting)
    }
    .alert(
      "Couldn’t Pair This Device",
      isPresented: Binding(
        get: { connection.pairingError != nil }, set: { if !$0 { connection.pairingError = nil } }
      )
    ) {
      Button("OK") { connection.pairingError = nil }
    } message: {
      Text(
        "The invitation expired or was replaced. Ask the server operator for a new one with clistreamd invite."
      )
    }
  }
}

private struct MobileInvitationSheet: View {
  @ObservedObject var flow: MobileInvitations
  let accept: () -> Void
  var body: some View {
    NavigationStack {
      if flow.page == .scan {
        MobileScanner(flow: flow)
      } else {
        let info = Core.inspect(flow.link.trimmingCharacters(in: .whitespacesAndNewlines))
        Form {
          if flow.submitting { ActionProgress("Pairing…") }
          if let error = flow.submissionError { Text(error).foregroundStyle(.red).accessibilityIdentifier("pairing-submission-error") }
          Section {
            if info.Error == nil, info.Address != nil, info.Pin != nil {
              Text(flow.link.trimmingCharacters(in: .whitespacesAndNewlines))
                .font(.system(.body, design: .monospaced)).lineLimit(1).truncationMode(.tail)
                .accessibilityIdentifier("pairing-link")
            } else {
              TextField("Pairing link", text: $flow.link, prompt: Text("clistream://host/?token=…"))
                .font(.system(.body, design: .monospaced))
                .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                .accessibilityIdentifier("pairing-link")
            }
            Button("Scan QR Code", systemImage: "qrcode.viewfinder", action: flow.scan)
          } header: {
            Text("Invitation")
          } footer: {
            Text("Scan or paste the invitation from clistreamd. An invitation lasts three minutes unless its server made it longer.")
          }
          if let address = info.Address, let pin = info.Pin, info.Error == nil {
            Section {
              LabeledContent("Address", value: address)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Address").accessibilityValue(address)
                .accessibilityIdentifier("pairing-address")
              LabeledContent("Identity") {
                Text(pin.uppercased()).font(.system(.caption, design: .monospaced))
                  .textSelection(.enabled)
              }.accessibilityElement(children: .combine)
                .accessibilityLabel("Identity").accessibilityValue(pin.uppercased())
                .accessibilityIdentifier("pairing-identity")
            } header: {
              Text("Server")
            } footer: {
              Text("Check the server before pairing. This device can then control every CLI on it.")
            }
          }
        }.navigationTitle("Add Server").navigationBarTitleDisplayMode(.inline)
          .toolbar {
            ToolbarItem(placement: .cancellationAction) { close }
            ToolbarItem(placement: .confirmationAction) {
              Button("Pair", systemImage: "checkmark", action: accept)
                .labelStyle(.iconOnly).disabled(
                  flow.submitting || info.Address == nil || info.Pin == nil || info.Error != nil
                )
                .accessibilityIdentifier("workspace-confirm")
            }
          }
      }
    }.disabled(flow.submitting).presentationDetents([.large]).presentationDragIndicator(.visible)
  }
  private var close: some View {
    Button("Close", systemImage: "xmark") { flow.page = nil }
      .labelStyle(.iconOnly).accessibilityIdentifier("workspace-cancel")
  }
}
