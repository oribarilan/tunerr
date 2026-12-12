import AppKit
import Common
import PlayerLayout
import SwiftUI
import Testing

@testable import Tunerr

/// The Mac menu's panel opens at the height of its content on every open. A panel that opened 1 pt tall looked like a
/// left click that did nothing.
@MainActor
@Suite(.serialized)
struct MenuPanelTests {
    let defaults = UserDefaults(suiteName: "MenuPanelTests-\(UUID())")!
    let playback = ScenePlayback()

    @Test func theFirstOpenShowsTheWholeMenu() async throws {
        let menu = try makeMenu()
        open(menu)
        await waitUntil { menu.frame.height > 1 }
        // Nothing plays, so the menu opens on the scene list, which is taller than the control row alone.
        #expect(menu.frame.height > 200)
        menu.close()
    }

    @Test func anOpenAfterACloseShowsTheWholeMenuAtOnce() async throws {
        let menu = try makeMenu()
        open(menu)
        await waitUntil { menu.frame.height > 200 }
        try #require(menu.frame.height > 200)
        let full = menu.frame.height
        menu.close()
        open(menu)
        // The content reports no new height, because it did not change, so the panel must open at it with no report.
        #expect(menu.frame.height == full)
        #expect(menu.isVisible)
        menu.close()
    }

    @Test func aMenuThatGotShorterWhileClosedOpensAtItsNewHeight() async throws {
        let menu = try makeMenu()
        open(menu)
        await waitUntil { menu.frame.height > 200 }
        try #require(menu.frame.height > 200)
        let full = menu.frame.height
        menu.close()
        for kind in SceneKind.allCases {
            menu.model.folds.setCollapsed(true, kind, in: playback.purpose)
        }
        open(menu)
        // The new height is there in the open's first frame, with no wait.
        #expect(menu.isVisible)
        #expect(menu.frame.height < full - 100)
        #expect(menu.frame.height > 1)
        menu.close()
    }

    /// A section that opens grows the panel downward, and the content above it stays where it is. Content that took
    /// its new height while the panel was still short was clipped at the top, so the whole menu jumped up and slid back.
    @Test(.enabled(if: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, "Reduce Motion skips the growing"))
    func aSectionThatOpensKeepsTheContentAtTheTop() async throws {
        let menu = try makeMenu()
        open(menu)
        await waitUntil { menu.frame.height > 200 }
        let animation = Animation.easeInOut(duration: MenuLayout.sectionSeconds)
        withAnimation(animation) { menu.model.state.scenesClicked() }
        let short = menu.frame.height
        await waitUntil { menu.frame.height < short - 100 }
        try await Task.sleep(for: .milliseconds(500))
        try #require(menu.frame.height < short - 100)

        withAnimation(animation) { menu.model.state.scenesClicked() }
        // While the panel grows, the content is already at its full height, with its top at the panel's top.
        await waitUntil { menu.host.frame.height > menu.frame.height + 50 }
        let content = try #require(menu.host.superview)
        #expect(menu.host.frame.height > menu.frame.height + 50)
        #expect(menu.host.frame.maxY == content.bounds.maxY)
        menu.close()
    }

    /// The menu bar icon grows and shrinks as the sleep timer shows its minutes, and the panel stays under it.
    @Test func theMenuFollowsItsIconAsTheIconMoves() async throws {
        let menu = try makeMenu()
        let screen = try #require(NSScreen.main)
        // On the screen also when the menu bar hides, and at whole points, so the x values compare exactly.
        let x = screen.frame.midX.rounded()
        let y = screen.frame.maxY - 24
        let icon = NSWindow(
            contentRect: CGRect(x: x, y: y, width: 24, height: 24), styleMask: .borderless, backing: .buffered,
            defer: false)
        icon.isReleasedWhenClosed = false
        icon.orderFront(nil)
        defer {
            menu.close()
            icon.orderOut(nil)
        }
        menu.open(below: icon)
        try #require(menu.frame.minX == x)
        icon.setFrameOrigin(CGPoint(x: x - 40, y: y))
        await waitUntil { menu.frame.minX == x - 40 }
        #expect(menu.frame.minX == x - 40)
    }

    private func makeMenu() throws -> MenuPanelController {
        MenuPanelController(playback: playback, catalog: try SceneCatalog.bundled(), defaults: defaults) {}
    }

    private func open(_ menu: MenuPanelController) {
        let screen = try! #require(NSScreen.main)
        let top = screen.visibleFrame
        menu.open(under: CGRect(x: top.midX, y: top.maxY, width: 24, height: 24), on: screen)
    }

    /// Lets layout run until `condition` holds or a second passes.
    private func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<50 where !condition() {
            try? await Task.sleep(for: .milliseconds(20))
        }
    }
}
