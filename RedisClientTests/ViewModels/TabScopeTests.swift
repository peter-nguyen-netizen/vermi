import XCTest
@testable import RedisClient

/// Each connection tab renders its own view tree and resolves its state by id
/// (`AppState.tab(_:)`), so acting in one tab must never touch another.
@MainActor
final class TabScopeTests: XCTestCase {

    private func makeState() -> (AppState, AppState.ConnectionTab, AppState.ConnectionTab) {
        let s = AppState()
        let a = AppState.ConnectionTab(id: UUID(), connection: RedisConnection(name: "A", host: "127.0.0.1"),
                                       keyBrowserViewModel: KeyBrowserViewModel())
        let b = AppState.ConnectionTab(id: UUID(), connection: RedisConnection(name: "B", host: "127.0.0.1"),
                                       keyBrowserViewModel: KeyBrowserViewModel())
        s.openConnections = [a, b]
        s.activeTabId = b.id
        return (s, a, b)
    }

    func testTabLookupByIdIgnoresActiveTab() {
        let (s, a, b) = makeState()
        XCTAssertEqual(s.tab(a.id)?.connection.name, "A")
        XCTAssertEqual(s.tab(b.id)?.connection.name, "B")
        XCTAssertNil(s.tab(nil))
        XCTAssertNil(s.tab(UUID()))
    }

    func testSetMainTabForSpecificTabLeavesOthersAlone() {
        let (s, a, b) = makeState()
        s.setMainTab(.analysis, for: a.id)
        XCTAssertEqual(s.tab(a.id)?.selectedTab, .analysis)
        XCTAssertEqual(s.tab(b.id)?.selectedTab, .keyBrowser)
        XCTAssertEqual(s.activeTabId, b.id)
    }

    func testSetMainTabWithoutIdTargetsActiveTab() {
        let (s, a, b) = makeState()
        s.setMainTab(.commandExecutor)
        XCTAssertEqual(s.tab(b.id)?.selectedTab, .commandExecutor)
        XCTAssertEqual(s.tab(a.id)?.selectedTab, .keyBrowser)
    }

    /// Search text lives in each tab's own view model; switching the active
    /// tab must not move or clear it.
    func testSearchTextSurvivesActiveTabSwitch() {
        let (s, a, b) = makeState()
        s.tab(a.id)?.keyBrowserViewModel?.searchText = "user:*"
        s.setActiveTab(b.id)
        s.setActiveTab(a.id)
        XCTAssertEqual(s.tab(a.id)?.keyBrowserViewModel?.searchText, "user:*")
        XCTAssertEqual(s.tab(b.id)?.keyBrowserViewModel?.searchText, "")
    }
}
