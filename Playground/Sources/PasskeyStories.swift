// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import ThunderIDSwiftUI

/// The passkeys stories: the card on sample passkeys in each state, the connected component on the signed-in
/// user's own passkeys, and a custom render drawn with plain SwiftUI.
extension ExplorerCatalog {
    static let passkeys: [ComponentSpec] = [
        ComponentSpec(
            id: "passkeys",
            name: "Passkeys",
            group: "User",
            defaults: [
                "source": "sample",
                "state": "data",
                "step": "list",
                "render": "built-in",
                "cardLayout": "true",
                "relyingPartyId": ""
            ],
            controls: [
                StoryControl(name: "source", kind: .options(["sample", "live"])),
                StoryControl(name: "state", kind: .options(["data", "loading", "empty", "error"])),
                StoryControl(name: "step", kind: .options(["list", "waiting", "naming", "unsupported"])),
                StoryControl(name: "render", kind: .options(["built-in", "custom"])),
                StoryControl(name: "cardLayout", kind: .bool),
                StoryControl(name: "relyingPartyId", kind: .text)
            ],
            stories: [
                Story(id: "sample", name: "Sample", preset: ["source": "sample", "state": "data", "step": "list"]),
                Story(id: "empty", name: "Empty", preset: ["source": "sample", "state": "empty", "step": "list"]),
                Story(id: "error", name: "Error", preset: ["source": "sample", "state": "error", "step": "list"]),
                Story(
                    id: "waiting",
                    name: "Waiting for the device",
                    preset: ["source": "sample", "state": "data", "step": "waiting"]
                ),
                Story(id: "naming", name: "Naming", preset: ["source": "sample", "state": "data", "step": "naming"]),
                Story(
                    id: "unsupported",
                    name: "Unsupported",
                    preset: ["source": "sample", "state": "data", "step": "unsupported"]
                ),
                Story(id: "live", name: "Signed-in user", preset: ["source": "live", "render": "built-in"]),
                Story(id: "custom", name: "Custom rendering", preset: ["source": "sample", "render": "custom"])
            ],
            isTall: true
        ) { values in
            var args: [String] = []
            let relyingPartyId = values.text("relyingPartyId")
            if !relyingPartyId.isEmpty { args.append("relyingPartyId: \"\(relyingPartyId)\"") }
            if !values.flag("cardLayout") { args.append("cardLayout: false") }
            let call = "Passkeys(\(args.joined(separator: ", ")))"
            guard values.text("render") == "custom" else { return call }
            return """
            \(call) { state in
                ForEach(state.passkeys) { passkey in
                    Text(state.displayName(passkey))
                }
            }
            """
        }
    ]
}

/// Sample passkeys for the sample stories: a named one and one the user skipped naming.
enum PasskeySamples {
    static let passkeys = [
        Passkey(id: "Y3JlZC1waG9uZQ", name: "iPhone"),
        Passkey(id: "Y3JlZC1sYXB0b3A")
    ]
}

struct PasskeysPreview: View {
    @EnvironmentObject private var state: ThunderIDState
    let values: PropValues
    let onEvent: (String) -> Void

    var body: some View {
        if values.isLive && !state.isSignedIn {
            PreviewHint(text: "Sign in to show the signed-in user's own passkeys.")
        } else if values.isLive && isCustom {
            Passkeys(relyingPartyId: relyingPartyId, cardLayout: cardLayout) { CustomPasskeys(list: $0) }
        } else if values.isLive {
            Passkeys(
                relyingPartyId: relyingPartyId,
                cardLayout: cardLayout,
                onAdd: { onEvent("onAdd: \($0.id)") },
                onRemove: { onEvent("onRemove: \($0)") }
            )
        } else {
            sample
        }
    }

    /// The card on sample passkeys. The sample data, state and step are the same for both renders; loading has
    /// no passkeys yet.
    @ViewBuilder private var sample: some View {
        let passkeys = values.isSampleEmpty || values.isSampleLoading ? [] : PasskeySamples.passkeys
        let error = values.isSampleEmpty ? nil : values.sampleError.map { _ in "Couldn't load your passkeys." }
        let step = values.text("step")
        if isCustom {
            BasePasskeys(
                passkeys: passkeys,
                isLoading: values.isSampleLoading,
                isAdding: step == "waiting",
                isNaming: step == "naming",
                error: error,
                isSupported: step != "unsupported",
                cardLayout: cardLayout,
                onAdd: { onEvent("onAdd") },
                onRemove: { onEvent("onRemove: \($0)") },
                onSave: { onEvent("onSave: \($0)") },
                content: { CustomPasskeys(list: $0) }
            )
        } else {
            BasePasskeys(
                passkeys: passkeys,
                isLoading: values.isSampleLoading,
                isAdding: step == "waiting",
                isNaming: step == "naming",
                error: error,
                isSupported: step != "unsupported",
                cardLayout: cardLayout,
                onAdd: { onEvent("onAdd") },
                onRemove: { onEvent("onRemove: \($0)") },
                onSave: { onEvent("onSave: \($0)") }
            )
        }
    }

    private var isCustom: Bool { values.text("render") == "custom" }
    private var cardLayout: Bool { values.flag("cardLayout") }
    private var relyingPartyId: String? {
        let value = values.text("relyingPartyId")
        return value.isEmpty ? nil : value
    }
}

/// A custom render of the passkeys: a plain list with an add button and a name prompt. A custom render owns
/// the confirmation, so each removal asks first.
private struct CustomPasskeys: View {
    let list: PasskeysState
    @State private var confirming: Passkey?
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if list.isLoading {
                ProgressView()
            } else if let error = list.error {
                Text(error).foregroundColor(.red)
            } else if list.passkeys.isEmpty {
                Text("No passkeys").foregroundColor(.secondary)
            }
            if let success = list.success {
                Text(success).foregroundColor(.green)
            }
            ForEach(list.passkeys) { passkey in
                HStack {
                    Image(systemName: "key")
                    Text(list.displayName(passkey))
                    Spacer()
                    if list.onRemove != nil {
                        Button("Remove", role: .destructive) { confirming = passkey }
                            .disabled(list.removingPasskeyId != nil)
                    }
                }
            }
            addControls
        }
        .confirmationDialog(
            "Remove this passkey?",
            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
            presenting: confirming
        ) { passkey in
            Button("Remove", role: .destructive) { list.onRemove?(passkey.id) }
        }
    }

    @ViewBuilder private var addControls: some View {
        if list.isNaming || list.isSaving {
            HStack {
                TextField("Name (optional)", text: $name)
                    .textFieldStyle(.roundedBorder)
                    .onChange(of: name) { typed in
                        // The server accepts names up to this length; a blank name saves the passkey unnamed.
                        if typed.count > list.nameMaxLength { name = String(typed.prefix(list.nameMaxLength)) }
                    }
                Button("Save") { list.onSave?(name) }
                    .disabled(list.isSaving)
            }
        } else if list.isAdding {
            ProgressView("Follow the prompt on your device")
        } else if let onAdd = list.onAdd {
            Button("New passkey", action: onAdd)
        } else if !list.isSupported {
            Text("Passkeys aren't available here").foregroundColor(.secondary)
        }
    }
}

extension CapabilityCatalog {
    /// The signed-in user's own passkeys.
    static let passkeysCapability = Capability(
        id: .passkeys,
        name: "Passkeys",
        api: "getMePasskeys() · startMePasskeyRegistration(relyingPartyId:) · deleteMePasskey(passkeyId:)",
        mode: .automatic
    )
}

extension CheckContext {
    static let passkeyRunners: [CapabilityID: Runner] = [
        .passkeys: { try await $0.passkeys() }
    ]

    /// Lists the signed-in user's passkeys without adding or removing any. Adding one needs the device, so it
    /// runs from the Passkeys story.
    func passkeys() async throws -> String {
        try await requireSignedIn()
        let list = try await client.getMePasskeys()
        log.record("me-passkeys:loaded", "count=\(list.passkeys.count)", kind: .success)
        let named = list.passkeys.filter { $0.name != nil }.count
        return "\(list.passkeys.count) passkeys, \(named) named. Add one from the Passkeys story."
    }
}
