#if TUNERR_UPDATES
    import AppKit
    import Common
    import Sparkle

    /// Sparkle's updater, in the owner's Release build only: Config/Signing.local.xcconfig sets TUNERR_UPDATES. A Debug
    /// build and a stranger's build have no updater, no update item and no update rows, so they never replace
    /// themselves with the owner's release. A scheduled check that finds an update opens no window: `notice` shows it
    /// in the menus instead. An update installs at a quiet time, and a playing Scene fades out before the relaunch and
    /// plays again after it.
    @MainActor
    final class MacUpdater: NSObject {
        let notice = UpdateNotice()
        private let playback: ScenePlayback
        private var controller: SPUStandardUpdaterController!
        private var menuOpen = false
        /// While a downloaded update waits for a quiet time.
        private var quiet: QuietTime?
        private var quietWatch: [Task<Void, Never>] = []

        init(playback: ScenePlayback) {
            self.playback = playback
            super.init()
            controller = SPUStandardUpdaterController(
                startingUpdater: true, updaterDelegate: self, userDriverDelegate: self)
        }

        var updater: SPUUpdater { controller.updater }

        /// "Check for Updates…", for the menu bar icon's right-click menu and the main menu.
        func menuItem() -> NSMenuItem {
            let item = NSMenuItem(
                title: "Check for Updates…", action: #selector(checkForUpdates(_:)), keyEquivalent: "")
            item.target = self
            return item
        }

        /// Shows the result in Sparkle's window, also when Tunerr is up to date.
        @objc func checkForUpdates(_ sender: Any?) {
            controller.checkForUpdates(sender)
        }
    }

    extension MacUpdater: SPUUpdaterDelegate {
        /// With automatic download and install on, Sparkle installs on quit. Tunerr also installs once no Scene has
        /// played and the menu has stayed closed for 15 minutes.
        func updater(
            _ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
            immediateInstallationBlock immediateInstallHandler: @escaping () -> Void
        ) -> Bool {
            waitForQuiet(then: immediateInstallHandler)
            return true
        }

        /// A playing Scene fades out over about a second and pauses, its tuning is saved, and the mark makes the next
        /// launch play it again.
        func updater(
            _ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem,
            untilInvokingBlock installHandler: @escaping () -> Void
        ) -> Bool {
            guard playback.isPlaying else { return false }
            Task {
                await playback.fadeOutForRelaunch()
                ResumeMark().set()
                installHandler()
            }
            return true
        }

        /// An install that failed or was cancelled brings no relaunch, so the mark must not make a later launch play.
        func updater(_ updater: SPUUpdater, didAbortWithError error: any Error) {
            ResumeMark().clear()
        }

        func updater(
            _ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: (any Error)?
        ) {
            if error != nil { ResumeMark().clear() }
        }

        /// The menu bar icon's menu opened or closed.
        func menuChanged(open: Bool) {
            menuOpen = open
            quiet?.menuChanged(open: open, at: .now)
        }

        private func waitForQuiet(then install: @escaping () -> Void) {
            for task in quietWatch { task.cancel() }
            quiet = QuietTime(playing: playback.isPlaying, menuOpen: menuOpen, at: .now)
            let playback = playback
            quietWatch = [
                Task { [weak self] in
                    for await playing in Observations({ playback.isPlaying }) {
                        self?.quiet?.playingChanged(playing, at: .now)
                    }
                },
                Task { [weak self] in
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(30))
                        guard let self else { return }
                        // The live state too, so a Scene that started since the last change blocks the install.
                        guard quiet?.allowsInstall(at: .now) == true, !playback.isPlaying, !menuOpen else { continue }
                        quiet = nil
                        for task in quietWatch { task.cancel() }
                        install()
                        return
                    }
                },
            ]
        }
    }

    extension MacUpdater: NSMenuItemValidation {
        /// The item names a found update, and is disabled while a check runs.
        func validateMenuItem(_ item: NSMenuItem) -> Bool {
            item.title = notice.menuTitle
            return updater.canCheckForUpdates
        }
    }

    /// Gentle reminders. Each callback goes to `UpdateNotice` under the same name, with Sparkle's values, so the core
    /// tests of `UpdateNotice` cover the mapping.
    extension MacUpdater: @MainActor SPUStandardUserDriverDelegate {
        var supportsGentleScheduledUpdateReminders: Bool { UpdateNotice.supportsGentleReminders }

        func standardUserDriverShouldHandleShowingScheduledUpdate(
            _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
        ) -> Bool {
            UpdateNotice.sparkleShowsScheduledUpdates
        }

        func standardUserDriverWillHandleShowingUpdate(
            _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
        ) {
            notice.willShowUpdate(version: update.displayVersionString, sparkleShowsIt: handleShowingUpdate)
        }

        func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
            notice.didReceiveUserAttention()
        }

        func standardUserDriverWillFinishUpdateSession() {
            notice.willFinishUpdateSession()
        }
    }
#endif
