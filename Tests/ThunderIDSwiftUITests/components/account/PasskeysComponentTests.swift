// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
@testable import ThunderID
import XCTest
@testable import ThunderIDSwiftUI

/// Covers the passkeys card, built in and under a custom render, and the pieces that read a passkey or a name.
@MainActor
final class PasskeysComponentTests: XCTestCase {
    private let i18n = ThunderIDI18n(language: "en-US", storageKey: "passkeys_component_tests_locale")

    private final class Captured<Value> {
        var value: Value?
    }

    private let passkeys = [Passkey(id: "cred-1", name: "Work laptop"), Passkey(id: "cred-2")]

    private func render(_ view: some View) {
        let state = ThunderIDState(client: ThunderIDClient(), i18n: i18n)
        let renderer = ImageRenderer(
            content: view
                .environmentObject(i18n)
                .environmentObject(state)
                .frame(width: 400)
        )
        XCTAssertNotNil(renderer.cgImage)
    }

    private func capture(
        _ passkeys: [Passkey],
        isSupported: Bool = true,
        onAdd: (() -> Void)? = {},
        onRemove: ((String) -> Void)? = { _ in },
        onSave: ((String) -> Void)? = { _ in }
    ) -> PasskeysState? {
        let captured = Captured<PasskeysState>()
        render(
            BasePasskeys(
                passkeys: passkeys,
                isSupported: isSupported,
                onAdd: onAdd,
                onRemove: onRemove,
                onSave: onSave
            ) { state in
                let _ = (captured.value = state)
                Text(state.passkeys.first?.id ?? "")
            }
        )
        return captured.value
    }

    // MARK: - Strings

    func testEveryStringIsInTheBundleInEveryLocale() {
        for key in PasskeyDefaultStrings.all.keys {
            XCTAssertNotNil(DefaultStrings.all[key], "Missing default string for key: \(key)")
        }
        XCTAssertEqual(PasskeyDefaultStrings.all.count, 35)
        for locale in DefaultStrings.locales where locale != "en-US" {
            let strings = DefaultStrings.strings(for: locale) ?? [:]
            for key in PasskeyDefaultStrings.all.keys {
                XCTAssertNotNil(strings[key], "Missing \(locale) string for key: \(key)")
            }
        }
        XCTAssertEqual(DefaultStrings.strings(for: "fr-FR")?["user.passkeys.unnamed"], "Clé d'accès")
        for (key, text) in PasskeyDefaultStrings.all {
            XCTAssertFalse(text.contains("\u{2014}") || text.contains("--"), key)
        }
    }

    // MARK: - Built-in UI

    func testRendersThePasskeysEveryStateAndTheConnectedComponent() {
        render(BasePasskeys(passkeys: passkeys))
        render(BasePasskeys(passkeys: passkeys, cardLayout: false, onAdd: {}, onRemove: { _ in }))
        render(BasePasskeys(passkeys: passkeys, removingPasskeyId: "cred-1", onRemove: { _ in }))
        render(BasePasskeys(passkeys: passkeys, title: "", description: "", onAdd: {}))
        render(BasePasskeys(passkeys: [], isLoading: true))
        render(BasePasskeys(passkeys: []))
        render(BasePasskeys(passkeys: [], error: "Couldn't load your passkeys. Please try again.", onAdd: {}))
        render(BasePasskeys(passkeys: passkeys, success: "Passkey added.", onAdd: {}))
        render(BasePasskeys(passkeys: passkeys, isSupported: false, onAdd: {}))
        render(BasePasskeys(passkeys: passkeys, isAdding: true, onAdd: {}))
        render(BasePasskeys(passkeys: passkeys, isNaming: true, error: "Use a name of 64 characters or fewer.", onAdd: {}))
        render(BasePasskeys(passkeys: passkeys, isSaving: true, onAdd: {}))
        render(Passkeys())
        render(Passkeys(relyingPartyId: "example.com", cardLayout: false))
    }

    func testRendersEachAddStep() {
        for step in [PasskeyParts.AddStep.intro, .waiting, .naming] {
            render(
                PasskeyAddPanel(
                    i18n: i18n,
                    step: step,
                    name: .constant("Work laptop"),
                    error: "Couldn't add the passkey. Please try again.",
                    isSaving: false,
                    onCancel: {},
                    onContinue: {},
                    onSkip: {},
                    onSave: {}
                )
            )
        }
    }

    func testRendersTheRemoveConfirmationWithAndWithoutTheLastPasskeyWarning() {
        for isLast in [true, false] {
            render(
                PasskeyRow(
                    i18n: i18n,
                    name: "Work laptop",
                    passkeyId: "cred-1",
                    isLast: isLast,
                    isConfirming: true,
                    isRemoving: false,
                    isRemoveDisabled: false,
                    onRequestRemove: {},
                    onCancelRemove: {},
                    onConfirmRemove: {}
                )
            )
        }
    }

    // MARK: - Custom render

    func testCustomRenderGetsThePasskeysTheirNamesAndTheActions() throws {
        let state = try XCTUnwrap(capture(passkeys))

        XCTAssertEqual(state.passkeys.map(\.id), ["cred-1", "cred-2"])
        XCTAssertEqual(state.passkeys.map(state.displayName), ["Work laptop", "Passkey"])
        XCTAssertEqual(state.nameMaxLength, 64)
        XCTAssertTrue(state.isSupported)
        XCTAssertNotNil(state.onAdd)
        XCTAssertNotNil(state.onRemove)
        XCTAssertNotNil(state.onSave)
    }

    func testAddingIsNotOfferedWhenTheDeviceCannotCreatePasskeys() throws {
        let state = try XCTUnwrap(capture(passkeys, isSupported: false))

        XCTAssertFalse(state.isSupported)
        XCTAssertNil(state.onAdd)
    }

    func testActionsAreOffOnlyWhenNotGiven() throws {
        let state = try XCTUnwrap(capture(passkeys, onAdd: nil, onRemove: nil, onSave: nil))

        XCTAssertNil(state.onAdd)
        XCTAssertNil(state.onRemove)
        XCTAssertNil(state.onSave)
    }

    func testCustomRenderActionsCallBack() throws {
        var added = 0
        var removed: [String] = []
        var saved: [String] = []
        let state = try XCTUnwrap(
            capture(
                passkeys,
                onAdd: { added += 1 },
                onRemove: { removed.append($0) },
                onSave: { saved.append($0) }
            )
        )

        state.onAdd?()
        state.onRemove?("cred-2")
        state.onSave?("Phone")

        XCTAssertEqual(added, 1)
        XCTAssertEqual(removed, ["cred-2"])
        XCTAssertEqual(saved, ["Phone"])
    }

    func testTheConnectedComponentTakesACustomRender() {
        let view = Passkeys { state in
            Text("\(state.passkeys.count)")
        }
        XCTAssertFalse(type(of: view) == Passkeys<EmptyView>.self)
        render(view)
    }

    // MARK: - Parts

    func testNamesAPasskeyWithoutANameAsUnnamed() {
        XCTAssertEqual(PasskeyParts.displayName(Passkey(id: "a", name: "Phone"), unnamed: "Passkey"), "Phone")
        XCTAssertEqual(PasskeyParts.displayName(Passkey(id: "a"), unnamed: "Passkey"), "Passkey")
        XCTAssertEqual(PasskeyParts.displayName(Passkey(id: "a", name: ""), unnamed: "Passkey"), "Passkey")
    }

    func testTrimsAndCapsATypedName() {
        XCTAssertEqual(PasskeyParts.trimmed("  Work laptop \n"), "Work laptop")
        XCTAssertEqual(PasskeyParts.trimmed("   "), "")
        XCTAssertEqual(PasskeyParts.capped(String(repeating: "a", count: 80)).count, 64)
        XCTAssertEqual(PasskeyParts.capped("Phone"), "Phone")
    }

    func testPicksTheAddStep() {
        XCTAssertEqual(PasskeyParts.addStep(isAdding: false, isNaming: false, isSaving: false), .intro)
        XCTAssertEqual(PasskeyParts.addStep(isAdding: true, isNaming: false, isSaving: false), .waiting)
        XCTAssertEqual(PasskeyParts.addStep(isAdding: false, isNaming: true, isSaving: false), .naming)
        XCTAssertEqual(PasskeyParts.addStep(isAdding: false, isNaming: false, isSaving: true), .naming)
    }
}
