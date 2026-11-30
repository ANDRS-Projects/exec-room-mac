import AppKit
import Sparkle
import WebKit

/// The menus (menu-bar icon, Dock icon, app menu), the room's window, and the two questions at first start (the work folder, then plan or API key).
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let room = Room()
    private let roomWindow = RoomWindow()
    /// Sparkle: checks the latest release once a day and asks before installing (see Info.plist).
    private var updates: SPUStandardUpdaterController?
    private var statusItem: NSStatusItem!
    private var openedThisLaunch = false
    private var quitting = false

    // MARK: Start-up

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "person.3.fill", accessibilityDescription: "Exec Room")
            button.setAccessibilityLabel("Exec Room")
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        // The app menu (top left, with Quit ⌘Q) has the same items: on a MacBook with a full menu bar, macOS hides
        // icons behind the camera notch, so the menu-bar icon alone can't be relied on. The Dock icon has them too.
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu(title: "Exec Room")
        appMenu.delegate = self
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)
        addStandardMenus(to: mainMenu)
        NSApp.mainMenu = mainMenu

        room.onChange = { [weak self] in self?.roomChanged() }
        // Once the room answers: the window opens (the first time) or loads the restarted room.
        room.onReady = { [weak self] in
            guard let self else { return }
            if !self.openedThisLaunch {
                self.openedThisLaunch = true
                self.roomWindow.show(reload: true)
            } else {
                self.roomWindow.load()
            }
        }

        // First start: both questions, in order. Cancelling either quits, since the room can't start without them.
        // A launcher (folder mode) asks neither: its clone has its own settings.
        if Settings.folderMode {
            startRoom()
            return
        }
        // Started from the disk image or Downloads: offer to move to Applications first. When moved, the copy in
        // Applications opens and this one quits, before any room starts.
        if offerMoveToApplications() { return }
        if Settings.workFolder == nil {
            if !askWorkFolder(firstStart: true) { return NSApp.terminate(nil) }
        } else if let missing = missingWorkFolder(), !askMissingWorkFolder(missing) {
            return NSApp.terminate(nil)
        }
        if Settings.billing == nil, !askBilling(firstStart: true) { return NSApp.terminate(nil) }
        startRoom()
        // Started after the first-start questions, so its own questions never come in between. To install an update
        // it quits the app, which stops the room and every agent run first (applicationShouldTerminate).
        updates = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
    }

    private func startRoom() {
        room.start(billing: Settings.billing ?? .plan, apiKey: Settings.billing == .key ? Settings.apiKey() : nil)
    }

    /// Stops the room (and every agent run), does the change, and starts it again. Asks first while it runs.
    private func restart(_ what: String, change: @escaping () -> Bool) {
        if room.state == .running || room.state == .starting {
            let alert = NSAlert()
            alert.messageText = "Restart Exec Room to \(what)?"
            alert.informativeText = "Agents that are working right now stop. Your chats and drafts stay."
            alert.addButton(withTitle: "Restart")
            alert.addButton(withTitle: "Cancel")
            guard modal(alert) == .alertFirstButtonReturn else { return }
        }
        room.stop { [weak self] in
            guard let self else { return }
            if change() { self.openedThisLaunch = false }
            self.startRoom()
        }
    }

    // MARK: Quit

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard room.state == .running || room.state == .starting else { return .terminateNow }
        quitting = true
        roomChanged()
        room.stop { NSApp.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }

    // MARK: Menu

    /// Right-click on the Dock icon: the same items (macOS adds its own Quit there).
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        fill(menu, withQuit: false)
        return menu
    }

    /// A click on the Dock icon (or opening the app again while it runs) opens the room.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if room.state == .running { openRoom() }
        return true
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        fill(menu, withQuit: true)
    }

    private func fill(_ menu: NSMenu, withQuit: Bool) {
        menu.removeAllItems()
        menu.autoenablesItems = false  // the items below say themselves when they can be used
        menu.addItem(disabled(statusText))
        menu.addItem(.separator())

        let open = item("Show Room Window", #selector(openRoom), key: "o")
        open.isEnabled = room.state == .running
        menu.addItem(open)
        let browser = item("Open in Browser", #selector(openInBrowser))
        browser.isEnabled = room.state == .running
        menu.addItem(browser)
        switch room.state {
        case .stopped, .failed: menu.addItem(item("Start Exec Room", #selector(startAgain)))
        default: break
        }
        menu.addItem(item("Show Log", #selector(showLog)))
        if let updates {
            let check = item("Check for Updates…", #selector(SPUStandardUpdaterController.checkForUpdates(_:)), target: updates)
            check.isEnabled = updates.updater.canCheckForUpdates
            menu.addItem(check)
        }
        menu.addItem(.separator())

        if Settings.folderMode {
            // A launcher: the clone it runs, and nothing to set here (the clone's own settings apply).
            menu.addItem(disabled("Runs: \(tilde(Settings.codeFolder?.path ?? "?"))"))
            if withQuit {
                menu.addItem(.separator())
                menu.addItem(item("Quit \(Settings.appName)", #selector(NSApplication.terminate(_:)), key: "q", target: NSApp))
            }
            return
        }
        menu.addItem(disabled("Work folder: \(tilde(Settings.workFolder ?? "not chosen"))"))
        menu.addItem(item("Change Work Folder…", #selector(changeWorkFolder)))
        let pay = NSMenuItem(title: "Pay With", action: nil, keyEquivalent: "")
        let payMenu = NSMenu()
        let plan = item("Your Claude Plan", #selector(usePlan))
        plan.state = Settings.billing == .key ? .off : .on
        let key = item(Settings.apiKey() == nil ? "An API Key…" : "An API Key (Enter a New One…)", #selector(useKey))
        key.state = Settings.billing == .key ? .on : .off
        payMenu.addItem(plan)
        payMenu.addItem(key)
        if Settings.apiKey() != nil, Settings.billing != .key {
            payMenu.addItem(.separator())
            payMenu.addItem(item("Remove the Saved API Key", #selector(removeKey)))
        }
        pay.submenu = payMenu
        menu.addItem(pay)
        menu.addItem(.separator())
        menu.addItem(item("Start Over…", #selector(startOver)))
        if withQuit {
            menu.addItem(.separator())
            menu.addItem(item("Quit Exec Room", #selector(NSApplication.terminate(_:)), key: "q", target: NSApp))
        }
    }

    private var statusText: String {
        if quitting { return "Stopping agents and the Exec Room…" }
        switch room.state {
        case .stopped: return "Exec Room is stopped"
        case .starting: return "Exec Room is starting…"
        case .running:
            if Settings.folderMode { return "Exec Room is running" }  // how it pays is the clone's own setting
            return Settings.billing == .key ? "Running, paid with your API key" : "Running on your Claude plan"
        case .failed: return "Exec Room stopped: see Show Log"
        }
    }

    private func roomChanged() {
        statusItem.button?.appearsDisabled = room.state != .running
        if case .failed(let why) = room.state, !quitting {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "Exec Room couldn't start or stopped"
            alert.informativeText = why
            alert.addButton(withTitle: "OK")
            alert.addButton(withTitle: "Show Log")
            if modal(alert) == .alertSecondButtonReturn { showLog() }
        }
    }

    @objc private func openRoom() { roomWindow.show() }
    @objc private func openInBrowser() { NSWorkspace.shared.open(Settings.roomURL) }
    @objc private func reloadRoom() { roomWindow.reload() }
    @objc private func zoomIn() { roomWindow.zoom(by: 0.1) }
    @objc private func zoomOut() { roomWindow.zoom(by: -0.1) }
    @objc private func actualSize() { roomWindow.zoom(by: nil) }

    /// Edit (so ⌘C, ⌘V and ⌘A work in the page), View and Window, as any Mac app with a window has.
    private func addStandardMenus(to main: NSMenu) {
        func submenu(_ title: String, _ items: [NSMenuItem]) {
            let holder = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let menu = NSMenu(title: title)
            items.forEach(menu.addItem)
            holder.submenu = menu
            main.addItem(holder)
            if title == "Window" { NSApp.windowsMenu = menu }
        }
        func std(_ title: String, _ action: String, _ key: String, _ mods: NSEvent.ModifierFlags = .command) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: Selector(action), keyEquivalent: key)
            item.keyEquivalentModifierMask = mods
            return item
        }
        submenu("Edit", [std("Undo", "undo:", "z"), std("Redo", "redo:", "z", [.command, .shift]), .separator(),
                         std("Cut", "cut:", "x"), std("Copy", "copy:", "c"), std("Paste", "paste:", "v"),
                         std("Select All", "selectAll:", "a")])
        submenu("View", [item("Reload", #selector(reloadRoom), key: "r"), .separator(),
                         item("Actual Size", #selector(actualSize), key: "0"), item("Zoom In", #selector(zoomIn), key: "="),
                         item("Zoom Out", #selector(zoomOut), key: "-")])
        submenu("Window", [std("Minimize", "performMiniaturize:", "m"), std("Close", "performClose:", "w")])
    }
    @objc private func startAgain() { openedThisLaunch = false; startRoom() }
    @objc private func showLog() {
        if FileManager.default.fileExists(atPath: Settings.logFile.path) {
            NSWorkspace.shared.open(Settings.logFile)
        } else {
            NSWorkspace.shared.open(Settings.logDir)
        }
    }

    @objc private func changeWorkFolder() {
        guard askWorkFolder(firstStart: false) else { return }
        restart("use the new work folder") { true }
    }

    @objc private func usePlan() {
        guard Settings.billing == .key else { return }
        restart("pay with your Claude plan") { Settings.billing = .plan; return true }
    }

    @objc private func useKey() {
        guard askKey() else { return }
        restart("pay with your API key") { Settings.billing = .key; return true }
    }

    @objc private func removeKey() {
        let alert = NSAlert()
        alert.messageText = "Remove the saved API key?"
        alert.informativeText = "It is removed from your Mac's Keychain. Exec Room keeps running on your Claude plan."
        alert.addButton(withTitle: "Remove")
        alert.addButton(withTitle: "Cancel")
        if modal(alert) == .alertFirstButtonReturn { Settings.deleteAPIKey() }
    }

    // MARK: Start over

    /// Removes everything Exec Room keeps outside the app, after saying what, and starts it again as on day one.
    /// Files go to the Trash (so they can be put back until it is emptied); the saved API key and the app's
    /// preferences are deleted. The work folder and its drafts stay unless the box is ticked.
    @objc private func startOver() {
        let work = Settings.workFolder
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Start over with a fresh Exec Room?"
        alert.informativeText = """
        This removes your rooms, chats and agents, the services you connected, the room's settings and log, a saved \
        API key, and the app's own preferences. Files go to the Trash, so you can put them back from there until you \
        empty it; the saved API key and the preferences are deleted.

        \(work.map { "The work folder (\(tilde($0))) and its drafts stay, unless you tick the box below. " } ?? "")\
        Agents that are working now stop. Exec Room then starts again with its first-start questions.
        """
        let alsoWork = NSButton(checkboxWithTitle: "Also move the work folder to the Trash", target: nil, action: nil)
        if work != nil { alert.accessoryView = alsoWork }
        alert.addButton(withTitle: "Start Over").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        guard modal(alert) == .alertFirstButtonReturn else { return }
        let trashWork = work != nil && alsoWork.state == .on

        room.stop { [weak self] in
            guard let self else { return }
            var places = [Settings.appDir, Settings.logDir]
            if trashWork, let work { places.append(URL(fileURLWithPath: work, isDirectory: true)) }
            var problems: [String] = []
            for place in places where FileManager.default.fileExists(atPath: place.path) {
                do { try FileManager.default.trashItem(at: place, resultingItemURL: nil) }
                catch { problems.append("\(self.tilde(place.path)): \(error.localizedDescription)") }
            }
            Settings.deleteAPIKey()
            WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) {
                if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
                if !problems.isEmpty {
                    let failed = NSAlert()
                    failed.messageText = "Some of it couldn't be moved to the Trash"
                    failed.informativeText = problems.joined(separator: "\n") + "\n\nRemove it by hand to start fully fresh."
                    self.modal(failed)
                }
                self.relaunch()
            }
        }
    }

    /// Opens a new copy of the app from `url` (this one by default) and quits this one.
    private func relaunch(from url: URL = Bundle.main.bundleURL) {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }

    // MARK: Where the app runs from

    /// Started from the disk image (or Downloads): ejecting it would stop the room, and updates can't be installed
    /// there. Offers to copy the app to /Applications and open that copy. Returns true when it did, so nothing else
    /// starts here. "Don't ask again" stops the question for good (Start Over brings it back).
    private func offerMoveToApplications() -> Bool {
        let here = Bundle.main.bundleURL.standardizedFileURL
        let inApplications = ["/Applications/", Settings.home.appendingPathComponent("Applications").path + "/"]
            .contains { here.path.hasPrefix($0) }
        guard !inApplications, !UserDefaults.standard.bool(forKey: "dontAskToMove") else { return false }
        let fromDiskImage = here.path.hasPrefix("/Volumes/")
        let alert = NSAlert()
        alert.messageText = "Move Exec Room to Applications?"
        alert.informativeText = fromDiskImage
            ? "Exec Room is running from the disk image you downloaded. Ejecting it would stop the room, and updates can't be installed there. In Applications both work; you can eject the disk image afterwards."
            : "Exec Room isn't in your Applications folder. There it's easy to find, and updates can be installed."
        alert.addButton(withTitle: "Move to Applications")
        alert.addButton(withTitle: "Not Now")
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = "Don't ask again"
        let answer = modal(alert)
        if answer != .alertFirstButtonReturn {
            if alert.suppressionButton?.state == .on { UserDefaults.standard.set(true, forKey: "dontAskToMove") }
            return false
        }
        let target = URL(fileURLWithPath: "/Applications/\(here.lastPathComponent)")
        do {
            if FileManager.default.fileExists(atPath: target.path) {
                let other = Bundle(url: target)?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
                let mine = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
                let replace = NSAlert()
                replace.messageText = "Replace the Exec Room in Applications?"
                replace.informativeText = "Applications already has Exec Room \(other); this is \(mine). The one there goes to the Trash. Your rooms, chats and settings stay."
                replace.addButton(withTitle: "Replace")
                replace.addButton(withTitle: "Cancel")
                guard modal(replace) == .alertFirstButtonReturn else { return false }
                try FileManager.default.trashItem(at: target, resultingItemURL: nil)
            }
            try FileManager.default.copyItem(at: here, to: target)
        } catch {
            let failed = NSAlert()
            failed.messageText = "Exec Room couldn't be moved"
            failed.informativeText = "\(error.localizedDescription)\n\nDrag Exec Room onto Applications yourself, then open it from there."
            modal(failed)
            return false
        }
        relaunch(from: target)
        return true
    }

    // MARK: The questions

    /// The saved work folder, when it isn't there any more (moved, renamed, deleted, or on a drive not connected).
    private func missingWorkFolder() -> String? {
        guard let saved = Settings.workFolder else { return nil }
        let path = (saved as NSString).expandingTildeInPath
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && isFolder.boolValue ? nil : path
    }

    /// Asks what to do about a missing work folder, instead of quietly making it again. Returns false to quit.
    private func askMissingWorkFolder(_ path: String) -> Bool {
        while true {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "Exec Room's work folder isn't there any more"
            alert.informativeText = "\(tilde(path)) was moved, renamed or deleted, or it's on a drive that isn't connected. Agents work and save their drafts there."
            alert.addButton(withTitle: "Make It Again")
            alert.addButton(withTitle: "Choose Another Folder…")
            alert.addButton(withTitle: "Quit")
            switch modal(alert) {
            case .alertFirstButtonReturn:
                do {
                    try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
                    return true
                } catch {
                    modal(NSAlert(error: error))
                }
            case .alertSecondButtonReturn:
                if askWorkFolder(firstStart: false) { return true }
            default:
                return false
            }
        }
    }


    /// Asks where agents work. Returns false when cancelled. The room itself refuses folders it must not use
    /// (the home folder, ~/Library, its data folder) and says why; the obvious ones are caught here first.
    private func askWorkFolder(firstStart: Bool) -> Bool {
        while true {
            let alert = NSAlert()
            alert.messageText = firstStart ? "Where should agents work?" : "Choose a new work folder"
            alert.informativeText = """
            Agents start in this folder and save their drafts in its “drafts” folder. Every agent can read what is \
            in it, so pick a folder for Exec Room only.

            Suggested: \(tilde(Settings.suggestedWorkFolder.path))
            """
            alert.addButton(withTitle: "Use Documents/Exec Room")
            alert.addButton(withTitle: "Choose Another Folder…")
            alert.addButton(withTitle: firstStart ? "Quit" : "Cancel")
            let answer = modal(alert)
            var folder: URL
            if answer == .alertFirstButtonReturn {
                folder = Settings.suggestedWorkFolder
            } else if answer == .alertSecondButtonReturn {
                let panel = NSOpenPanel()
                panel.canChooseDirectories = true
                panel.canChooseFiles = false
                panel.canCreateDirectories = true
                panel.allowsMultipleSelection = false
                panel.prompt = "Use This Folder"
                panel.message = "Choose the folder agents work in. You can make a new one here."
                panel.directoryURL = Settings.home.appendingPathComponent("Documents")
                NSApp.activate(ignoringOtherApps: true)
                guard panel.runModal() == .OK, let chosen = panel.url else { continue }
                folder = chosen
            } else {
                return false
            }
            folder = folder.standardizedFileURL
            let path = folder.path
            let library = Settings.home.appendingPathComponent("Library").path
            if path == Settings.home.path || path == "/" || path == library || path.hasPrefix(library + "/") {
                let no = NSAlert()
                no.messageText = "Pick another folder"
                no.informativeText = "Agents can't work in your home folder or in Library: those hold your keys and settings."
                modal(no)
                continue
            }
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try Settings.setWorkFolder(folder)
                return true
            } catch {
                let failed = NSAlert(error: error)
                modal(failed)
                if firstStart { continue } else { return false }
            }
        }
    }

    /// Asks how agents are paid for. Returns false when cancelled.
    private func askBilling(firstStart: Bool) -> Bool {
        let alert = NSAlert()
        alert.messageText = "How should agents be paid for?"
        alert.informativeText = """
        Your Claude plan: agents run on the plan Claude Code is signed in to. If it isn't signed in yet, the room's \
        page has a “Sign in to Claude” button. Exec Room never sees your sign-in.

        An API key: pay per use with an Anthropic API key, with a spending limit per run and per day. The key is kept \
        in your Mac's Keychain.

        You can change this later in the menu bar, under Pay With.
        """
        alert.addButton(withTitle: "Use My Claude Plan")
        alert.addButton(withTitle: "Use an API Key…")
        alert.addButton(withTitle: firstStart ? "Quit" : "Cancel")
        switch modal(alert) {
        case .alertFirstButtonReturn:
            Settings.billing = .plan
            return true
        case .alertSecondButtonReturn:
            guard askKey() else { return askBilling(firstStart: firstStart) }
            Settings.billing = .key
            return true
        default:
            return false
        }
    }

    /// Asks for an API key and saves it in the Keychain. Returns false when cancelled.
    private func askKey() -> Bool {
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        field.placeholderString = "sk-ant-…"
        field.setAccessibilityLabel("Anthropic API key")
        while true {
            let alert = NSAlert()
            alert.messageText = "Enter your Anthropic API key"
            alert.informativeText = "Make one in the Claude Console under API Keys. It is saved in your Mac's Keychain and handed only to the agent runs."
            alert.accessoryView = field
            alert.addButton(withTitle: "Save")
            alert.addButton(withTitle: "Cancel")
            alert.window.initialFirstResponder = field
            guard modal(alert) == .alertFirstButtonReturn else { return false }
            let key = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard key.hasPrefix("sk-ant-"), key.count > 20, !key.contains(where: \.isWhitespace) else {
                let no = NSAlert()
                no.messageText = "That doesn't look like an Anthropic API key"
                no.informativeText = "Keys start with “sk-ant-”. Copy it again from the Claude Console."
                modal(no)
                continue
            }
            do {
                try Settings.saveAPIKey(key)
                return true
            } catch {
                modal(NSAlert(error: error))
                return false
            }
        }
    }

    // MARK: Helpers

    @discardableResult
    private func modal(_ alert: NSAlert) -> NSApplication.ModalResponse {
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal()
    }

    private func item(_ title: String, _ action: Selector, key: String = "", target: AnyObject? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = target ?? self
        return item
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func tilde(_ path: String) -> String {
        path.hasPrefix(Settings.home.path + "/") ? "~" + path.dropFirst(Settings.home.path.count) : path
    }
}
