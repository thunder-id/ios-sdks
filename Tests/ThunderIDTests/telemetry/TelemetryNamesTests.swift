// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

@testable import ThunderID
import XCTest

final class TelemetryNamesTests: XCTestCase {
    func testNamesAPageFromItsRoutePattern() {
        XCTAssertEqual(TelemetryNames.pageName("/organizations/:org/applications"), "application.list-view")
        XCTAssertEqual(TelemetryNames.pageName("/applications/:id"), "application.detail-view")
        XCTAssertEqual(TelemetryNames.pageName("applications/:id"), "application.detail-view")
        XCTAssertEqual(TelemetryNames.pageName("/applications/{id}"), "application.detail-view")
        XCTAssertEqual(TelemetryNames.pageName("/applications/create"), "application.create-view")
        XCTAssertEqual(TelemetryNames.pageName("/applications/:id/settings"), "setting.list-view")
        XCTAssertEqual(TelemetryNames.pageName("/applications/:id/status"), "application.status-view")
        XCTAssertEqual(TelemetryNames.pageName("/organizations/:org/home"), "organization.home-view")
        XCTAssertEqual(TelemetryNames.pageName("/organization-units/:id"), "organization-unit.detail-view")
        XCTAssertEqual(TelemetryNames.pageName("/policies"), "policy.list-view")
        XCTAssertEqual(TelemetryNames.pageName("/"), "app.home-view")
        XCTAssertEqual(TelemetryNames.pageName("/home"), "app.home-view")
    }

    func testNamesACollectionRightBelowAnotherAsAViewOfTheFirst() {
        XCTAssertEqual(TelemetryNames.pageName("/applications/types"), "application.types-view")
        XCTAssertEqual(TelemetryNames.pageName("/organizations/:org/applications/types"), "application.types-view")
        // An id between them still makes the lower one a collection of its own.
        XCTAssertEqual(TelemetryNames.pageName("/projects/:project/applications"), "application.list-view")
        XCTAssertEqual(TelemetryNames.pageName("/applications/:id/settings"), "setting.list-view")
    }

    func testReadsPluralsByEnglishSpellingWithNoListOfWords() {
        XCTAssertEqual(TelemetryNames.singular("applications"), "application")
        XCTAssertEqual(TelemetryNames.singular("policies"), "policy")
        XCTAssertEqual(TelemetryNames.singular("addresses"), "address")
        XCTAssertEqual(TelemetryNames.singular("boxes"), "box")
        XCTAssertFalse(TelemetryNames.isCollection("access"))
        XCTAssertFalse(TelemetryNames.isCollection("status"))
        XCTAssertTrue(TelemetryNames.isCollection("settings"))
    }

    func testMatchesTheWholeStringOnly() {
        XCTAssertTrue(TelemetryNames.isEventName("item.open"))
        XCTAssertFalse(TelemetryNames.isEventName("item.open\n"))
        XCTAssertFalse(TelemetryNames.matches("role.delete\n", "role.delete"))
        XCTAssertEqual(TelemetryNames.templatedPath("/guides\n/start"), "/{id}/{id}")
    }

    func testKeepsConfiguredSingularWordsAsTheyAre() {
        let words: Set<String> = ["cors", "sms"]
        XCTAssertEqual(TelemetryNames.singular("cors"), "cor")
        XCTAssertEqual(TelemetryNames.singular("cors", singularWords: words), "cors")
        // A route spelled in another case still matches, and keeps its own spelling.
        XCTAssertEqual(TelemetryNames.singular("Cors", singularWords: words), "Cors")
        XCTAssertEqual(TelemetryNames.pageName("/server-config/Cors", singularWords: words), "server-config.Cors-view")
        XCTAssertFalse(TelemetryNames.isCollection("sms", singularWords: words))
        XCTAssertEqual(TelemetryNames.pageName("/settings/sms", singularWords: words), "setting.sms-view")
        XCTAssertEqual(TelemetryNames.pageName("/applications", singularWords: words), "application.list-view")
    }

    func testAddsThePrefixToAFullNameOnlyWhenOneIsSet() {
        XCTAssertEqual(TelemetryNames(prefix: "acme").full("application.create"), "acme.application.create")
        XCTAssertEqual(TelemetryNames().full("application.create"), "application.create")
        XCTAssertEqual(TelemetryNames(prefix: "").full("application.create"), "application.create")
    }

    func testMatchesOneSegmentWithAStarAndTheRestWithTwo() {
        XCTAssertTrue(TelemetryNames.matches("/settings/general", "/settings/*"))
        XCTAssertFalse(TelemetryNames.matches("/settings/general/advanced", "/settings/*"))
        XCTAssertTrue(TelemetryNames.matches("/settings/general/advanced", "/settings/**"))
        XCTAssertTrue(TelemetryNames.matches("https://abc.com/x.y", "https://abc.com/*"))
        XCTAssertFalse(TelemetryNames.matches("https://abcXcom/x", "https://abc.com/*"))
        XCTAssertTrue(TelemetryNames.matches("role.delete", "role.*"))
        XCTAssertFalse(TelemetryNames.matches("group.delete", "role.*"))
    }
}
