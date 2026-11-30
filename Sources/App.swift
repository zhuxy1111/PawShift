import Cocoa
import SwiftUI
import ApplicationServices
import UniformTypeIdentifiers

final class PetController: ObservableObject {
    let portraits = PetPortraitLibrary(directory: PetPortraitLibrary.defaultDirectory())
    let store: PetStore = {
        let folder = Bundle.main.bundleURL.deletingLastPathComponent()
        let portable = FileManager.default.fileExists(atPath: folder.appendingPathComponent(".pawshift-portable").path)
        return PetStore(stateURL: portable ? folder.appendingPathComponent("Data/state.json") : nil)
    }()
    @Published var revision = 0
    @Published var notice = "Pick a little friend to share your workday."
    @Published var appearanceError: String?
    @Published var keyboardTrusted = AXIsProcessTrusted()
    @Published var keyboardEnabled = UserDefaults.standard.object(forKey: "keyboardEnabled") as? Bool ?? true
    @Published var isHidden = false
    @Published var scale = UserDefaults.standard.object(forKey: "petScale") as? Double ?? 1.0
    var panel: PetPanel!
    var canvas: PetCanvas!
    var openControls: (() -> Void)?
    private var ticker: Timer?
    private var globalKeys: Any?
    private var localKeys: Any?
    private var ticks = 0
    var lastKeyTime: TimeInterval = -100
    var happyUntil: TimeInterval = 0
    var isDragging = false
    private var bubble = ""
    private var bubbleUntil: TimeInterval = 0
    private var lastTrusted = false

    var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    var activePet: PetID { store.currentID }
    var autoReturn: Bool {
        get { store.autoReturn }
        set { store.autoReturn = newValue; revision += 1 }
    }

    func start() {
        if let error = store.persistenceError { notice = error }
        panel = PetPanel(contentRect: NSRect(x: 0, y: 0, width: 640, height: 340), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        canvas = PetCanvas(frame: panel.contentView!.bounds, controller: self)
        panel.contentView = canvas
        applyScale(savePosition: false)
        restorePosition()
        panel.orderFrontRegardless()
        localKeys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if self?.keyboardEnabled == true { self?.tap() }
            return event
        }
        refreshKeyboardMonitor()
        ticker = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(ticker!, forMode: .common)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(wokeUp), name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(screenChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    func stop() {
        ticker?.invalidate()
        if let globalKeys { NSEvent.removeMonitor(globalKeys) }
        if let localKeys { NSEvent.removeMonitor(localKeys) }
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
        savePosition()
    }

    private func tick() {
        let previousTransition = store.transition
        let changed = store.update(now: Date())
        if changed {
            revision += 1
            if previousTransition != nil && store.transition == nil {
                notice = "\(activePet.name) is here for you. Tap those little eyes for a smile."
            }
            if let error = store.persistenceError { notice = error }
        }
        ticks += 1
        if ticks % 30 == 0 { revision += 1 }
        if ticks % 60 == 0 { refreshKeyboardMonitor() }
        if !isHidden {
            canvas.needsDisplay = true
            if !isDragging {
                let local = canvas.convert(panel.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
                panel.ignoresMouseEvents = !canvas.isInteractive(local)
            }
        }
    }

    @objc private func wokeUp() { _ = store.update(now: Date()); refreshKeyboardMonitor(); revision += 1 }
    @objc private func screenChanged() { constrainPosition() }

    func select(_ id: PetID) {
        switch store.requestSwitch(to: id, now: Date()) {
        case .started(_):
            notice = store.transition?.kind == .sameSpecies ? "High five! Your next buddy is taking over." : "A little scuffle! The cat retreats, then your chosen buddy takes over."
            if isHidden { toggleHidden() }
        case .busy: notice = "One moment — the handover is still in progress."
        case .recovering(let seconds): notice = "\(id.name) is healing for \(Self.countdown(seconds))."
        case .alreadyActive:
            notice = "\(id.name) is already here for you."
            if isHidden { toggleHidden() }
            petEyes()
        }
        revision += 1
    }

    func tap() { lastKeyTime = now }
    func petEyes() { happyUntil = now + 2.1; showBubble("That feels nice ♡", for: 2.1) }
    func showBubble(_ text: String, for duration: TimeInterval = 2.4) { bubble = text; bubbleUntil = now + duration }
    var currentBubble: String? { now < bubbleUntil ? bubble : nil }

    func pat(_ id: PetID, canShortenRecovery: Bool = true) {
        let date = Date()
        let previous = store.affinity(for: id)
        let healed = store.pat(id, now: date, canShortenRecovery: canShortenRecovery)
        let points = store.affinity(for: id)
        if healed {
            let remaining = store.remainingRecovery(for: id, now: date)
            showBubble(remaining > 0 ? "Five minutes closer ♡" : "All better! ♡")
            notice = remaining > 0 ? "\(id.name) is healing. \(Self.countdown(remaining)) left." : "\(id.name) is all better!"
        } else {
            showBubble("That feels nice ♡")
            notice = "\(id.name)’s affinity: \(points)/\(PetStore.maximumAffinity)."
        }
        if previous < PetStore.maximumAffinity && points == PetStore.maximumAffinity {
            notice = "\(id.name) unlocked a bow and necktie! Choose one in the clubhouse."
        }
        if let error = store.persistenceError { notice = error }
        revision += 1
    }

    func choosePhoto(for pet: PetID) {
        let panel = NSOpenPanel()
        panel.title = "Choose a face photo for \(pet.name)"
        panel.message = "Pick a photo with your pet’s face near the center."
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let source = panel.url else { return }
        do {
            try portraits.importPhoto(from: source, for: pet)
            notice = "\(pet.name)’s face photo is ready."
            revision += 1
        } catch {
            appearanceError = "Couldn’t set \(pet.name)’s photo. \(error.localizedDescription)"
        }
    }

    func removePhoto(for pet: PetID) {
        do {
            try portraits.removePhoto(for: pet)
            notice = "\(pet.name) is wearing the original doodle face."
            revision += 1
        } catch {
            appearanceError = "Couldn’t remove \(pet.name)’s photo. \(error.localizedDescription)"
        }
    }

    func equip(_ accessory: PetAccessory, for pet: PetID) {
        store.setAccessory(accessory, for: pet)
        if let error = store.persistenceError { appearanceError = error }
        revision += 1
    }

    func setKeyboardEnabled(_ enabled: Bool) {
        keyboardEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "keyboardEnabled")
        refreshKeyboardMonitor()
    }

    func requestKeyboardPermission() {
        setKeyboardEnabled(true)
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        keyboardTrusted = AXIsProcessTrustedWithOptions(options)
        refreshKeyboardMonitor()
        notice = keyboardTrusted ? "Global typing follow is ready." : "Allow PawShift in System Settings → Privacy & Security → Accessibility."
    }

    private func refreshKeyboardMonitor() {
        let trusted = AXIsProcessTrusted()
        keyboardTrusted = trusted
        if (!trusted || !keyboardEnabled || trusted != lastTrusted), let monitor = globalKeys {
            NSEvent.removeMonitor(monitor); globalKeys = nil
        }
        if trusted && keyboardEnabled && globalKeys == nil {
            globalKeys = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] _ in self?.tap() }
        }
        lastTrusted = trusted
    }

    func toggleHidden() {
        isHidden.toggle()
        if isHidden { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
    }

    func applyScale(savePosition shouldSave: Bool = true) {
        scale = min(1.4, max(0.65, scale))
        UserDefaults.standard.set(scale, forKey: "petScale")
        guard let panel else { return }
        let center = NSPoint(x: panel.frame.midX, y: panel.frame.minY)
        panel.setContentSize(NSSize(width: 640 * scale, height: 340 * scale))
        canvas.frame = NSRect(origin: .zero, size: panel.frame.size)
        panel.setFrameOrigin(NSPoint(x: center.x - panel.frame.width / 2, y: center.y))
        if shouldSave { constrainPosition() }
    }

    func restorePosition() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "windowX") != nil {
            panel.setFrameOrigin(NSPoint(x: defaults.double(forKey: "windowX"), y: defaults.double(forKey: "windowY")))
            constrainPosition()
        } else { resetPosition() }
    }
    func resetPosition() {
        guard let area = NSScreen.main?.visibleFrame else { return }
        panel.setFrameOrigin(NSPoint(x: area.maxX - panel.frame.width + 80 * scale, y: area.minY + 12))
        savePosition()
    }
    func constrainPosition() {
        let rect = panel.frame
        let screens = NSScreen.screens
        let screen = screens.max { a, b in
            let aa = a.visibleFrame.intersection(rect), bb = b.visibleFrame.intersection(rect)
            return (aa.isNull ? 0 : aa.width * aa.height) < (bb.isNull ? 0 : bb.width * bb.height)
        }
        guard let area = screen?.visibleFrame else { return }
        // Only the pet itself must stay visible; transparent margins may extend off screen.
        let x = min(max(rect.minX, area.minX - 190 * scale), area.maxX - 450 * scale)
        let y = min(max(rect.minY, area.minY), area.maxY - rect.height)
        panel.setFrameOrigin(NSPoint(x: x, y: y))
        savePosition()
    }
    func savePosition() {
        guard let panel else { return }
        UserDefaults.standard.set(panel.frame.minX, forKey: "windowX")
        UserDefaults.standard.set(panel.frame.minY, forKey: "windowY")
    }
    static func countdown(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(ceil(seconds)))
        return String(format: "%02d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
    }
}

final class PetPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let controller = PetController()
    var controls: NSWindow!
    var statusItem: NSStatusItem!
    func applicationDidFinishLaunching(_ notification: Notification) {
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(stopFromLauncher(_:)), name: NSNotification.Name("studio.pawshift.desktop.stop"), object: nil)
        NSApp.setActivationPolicy(.accessory)
        controller.start()
        controller.openControls = { [weak self] in self?.showControls() }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: "PawShift")
        statusItem.button?.target = self
        statusItem.button?.action = #selector(statusClicked)
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        controls = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 660, height: 790), styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        controls.title = "PawShift · The little clubhouse"
        controls.appearance = NSAppearance(named: .aqua)
        controls.titlebarAppearsTransparent = true
        controls.backgroundColor = NSColor(calibratedRed: 0.949, green: 0.929, blue: 0.980, alpha: 1)
        controls.isReleasedWhenClosed = false
        controls.contentView = NSHostingView(rootView: CompanionControls(controller: controller))
        controls.center()
        showControls()
    }
    func applicationWillTerminate(_ notification: Notification) {
        DistributedNotificationCenter.default().removeObserver(self)
        controller.stop()
    }
    @objc func stopFromLauncher(_ notification: Notification) {
        if notification.object as? String == Bundle.main.bundleURL.resolvingSymlinksInPath().path { NSApp.terminate(nil) }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { showControls(); return true }
    func showControls() { controls.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true) }
    @objc func statusClicked() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            let menu = NSMenu()
            menu.addItem(withTitle: "Open clubhouse", action: #selector(openHouse), keyEquivalent: "").target = self
            menu.addItem(withTitle: controller.isHidden ? "Show pet" : "Hide pet", action: #selector(togglePet), keyEquivalent: "").target = self
            menu.addItem(NSMenuItem.separator())
            menu.addItem(withTitle: "Quit PawShift", action: #selector(quit), keyEquivalent: "q").target = self
            statusItem.menu = menu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
        } else { showControls() }
    }
    @objc func openHouse() { showControls() }
    @objc func togglePet() { controller.toggleHidden() }
    @objc func quit() { NSApp.terminate(nil) }
}
