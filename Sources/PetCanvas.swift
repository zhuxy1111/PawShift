import Cocoa

final class PetCanvas: NSView {
    weak var controller: PetController?
    var dragAnchor: NSPoint?
    var windowAnchor: NSPoint?
    private var pressedPet: PetID?
    private var pressedEye = false
    private var dragged = false
    private var pendingBodyPat: DispatchWorkItem?
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    init(frame: NSRect, controller: PetController) {
        self.controller = controller
        super.init(frame: frame)
        setAccessibilityLabel("Desktop companion. Tap eyes to pet, drag to move, right-click to switch.")
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is unsupported") }

    struct Actor {
        var id: PetID
        var x: CGFloat
        var greeting: Double = 0
        var swat: Double = 0
        var facing: CGFloat = 1
        var rect: CGRect { CGRect(x: x, y: 60, width: 240, height: 250) }
    }
    private func lerp(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat {
        let p = min(1, max(0, t)); let smooth = p * p * (3 - 2 * p)
        return a + (b - a) * CGFloat(smooth)
    }
    func actors(at date: Date) -> [Actor] {
        guard let c = controller else { return [] }
        guard let tr = c.store.transition else { return [Actor(id: c.activePet, x: 200)] }
        let t = max(0, date.timeIntervalSince(tr.startedAt))
        var outgoing = Actor(id: tr.from, x: lerp(200, 155, t / 1.5))
        var incoming = Actor(id: tr.to, x: lerp(660, 285, t / 1.5))
        if tr.kind == .sameSpecies {
            if t >= 1.5 && t < 3.1 {
                outgoing.greeting = sin((t - 1.5) / 1.6 * .pi)
                incoming.greeting = outgoing.greeting
                outgoing.facing = 1; incoming.facing = -1
            }
            if t >= 3.1 {
                outgoing.x = lerp(155, -270, (t - 3.1) / 1.9)
                incoming.x = lerp(285, 200, (t - 3.1) / 1.9)
            }
        } else {
            let hit = t >= 1.65 && t < 2.35 ? sin((t - 1.65) / 0.7 * .pi) : 0
            if tr.from.species == .dog {
                outgoing.swat = hit; outgoing.facing = 1
                if t >= 2 && t < 2.8 { incoming.x += CGFloat(sin(t * 55) * 3) }
                if t >= 2.8 && t < 3.7 { incoming.x = lerp(285, 660, (t - 2.8) / 0.9) }
                if t >= 3.7 { incoming.x = lerp(660, 200, (t - 3.7) / 1.3) }
                if t >= 2.8 { outgoing.x = lerp(155, -270, (t - 2.8) / 1.6) }
            } else {
                incoming.swat = hit; incoming.facing = -1
                if t >= 2 && t < 3 { outgoing.x += CGFloat(sin(t * 55) * 3) }
                if t >= 3 {
                    outgoing.x = lerp(155, -270, (t - 3) / 2)
                    incoming.x = lerp(285, 200, (t - 3) / 2)
                }
            }
        }
        return [outgoing, incoming]
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let c = controller, let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        ctx.scaleBy(x: c.scale, y: c.scale)
        let date = Date()
        for actor in actors(at: date) {
            var pose = PetPose()
            pose.time = c.now
            pose.typing = c.now - c.lastKeyTime < 0.65 ? c.now - c.lastKeyTime : -1
            pose.happy = c.now < c.happyUntil
            pose.injured = c.store.remainingRecovery(for: actor.id, now: date) > 0
            pose.greeting = actor.greeting; pose.swat = actor.swat; pose.facing = actor.facing
            if let window {
                let point = convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
                pose.gaze = CGPoint(x: max(-1, min(1, (point.x / c.scale - actor.rect.midX) / 180)), y: max(-1, min(1, (point.y / c.scale - actor.rect.minY - 105) / 180)))
            }
            PetRenderer.draw(PetAppearance(rawValue: actor.id.artworkID)!, in: actor.rect, pose: pose,
                             portrait: c.customPets.image(for: actor.id), accessory: c.store.accessory(for: actor.id))
        }

        if let tr = c.store.transition {
            let t = date.timeIntervalSince(tr.startedAt)
            var text = ""
            if tr.kind == .sameSpecies {
                text = t < 1.5 ? "My shift!" : t < 3.1 ? "High five! You got this ✧" : "See you next time ♡"
                if t > 1.8 && t < 3.1 { drawSpark(at: CGPoint(x: 340, y: 215), time: t, color: NSColor.systemYellow) }
            } else {
                text = t < 1.6 ? "Oh, hello there?" : t < 2.35 ? "Bop!" : t < 3.5 ? "Ouch… bandage break!" : tr.to.species == .cat ? "Still here for you ♡" : "Kitty is taking a break"
                if t >= 1.95 && t < 2.3 { drawSpark(at: CGPoint(x: tr.from.species == .dog ? 372 : 308, y: 204), time: t, color: NSColor(calibratedRed: 0.92, green: 0.59, blue: 0.34, alpha: 1)) }
            }
            drawBubble(text, centerX: 320, y: 16)
        } else {
            if let bubble = c.currentBubble { drawBubble(bubble, centerX: 320, y: 20) }
            drawName(c.name(for: c.activePet), injured: c.store.remainingRecovery(for: c.activePet, now: date) > 0)
        }
        ctx.restoreGState()
    }

    private func drawBubble(_ text: String, centerX: CGFloat, y: CGFloat) {
        let attrs: [NSAttributedString.Key: Any] = [.font: (NSFont(name: "ChalkboardSE-Regular", size: 12) ?? NSFont.systemFont(ofSize: 12)), .foregroundColor: NSColor(calibratedRed: 0.278, green: 0.224, blue: 0.310, alpha: 1)]
        let size = (text as NSString).size(withAttributes: attrs)
        let rect = CGRect(x: centerX - (size.width + 26) / 2, y: y, width: size.width + 26, height: 31)
        NSColor(calibratedRed: 0.97, green: 0.95, blue: 1, alpha: 0.96).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 15, yRadius: 15).fill()
        (text as NSString).draw(at: NSPoint(x: rect.minX + 13, y: y + 8), withAttributes: attrs)
    }
    private func drawName(_ name: String, injured: Bool) {
        let text = injured ? "\(name) · healing  ♡" : "\(name)  ·  ♡"
        let attrs: [NSAttributedString.Key: Any] = [.font: (NSFont(name: "ChalkboardSE-Regular", size: 10) ?? NSFont.systemFont(ofSize: 10)), .foregroundColor: NSColor(calibratedRed: 0.278, green: 0.224, blue: 0.310, alpha: 1)]
        let size = (text as NSString).size(withAttributes: attrs)
        let rect = CGRect(x: 320 - (size.width + 24) / 2, y: 309, width: size.width + 24, height: 23)
        NSColor(calibratedRed: 0.949, green: 0.929, blue: 0.980, alpha: 0.94).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 11, yRadius: 11).fill()
        (text as NSString).draw(at: NSPoint(x: rect.minX + 12, y: rect.minY + 5), withAttributes: attrs)
    }
    private func drawSpark(at center: CGPoint, time: Double, color: NSColor) {
        color.setStroke()
        for n in 0..<8 {
            let angle = Double(n) * .pi / 4 + time
            let p = NSBezierPath(); p.lineWidth = 3; p.lineCapStyle = .round
            p.move(to: NSPoint(x: center.x + cos(angle) * 10, y: center.y + sin(angle) * 10))
            p.line(to: NSPoint(x: center.x + cos(angle) * 22, y: center.y + sin(angle) * 22)); p.stroke()
        }
    }

    func isInteractive(_ point: NSPoint) -> Bool {
        guard let c = controller else { return false }
        let p = NSPoint(x: point.x / c.scale, y: point.y / c.scale)
        // Keep the clear outer portion of the window click-through.
        return actors(at: Date()).contains { actor in
            let silhouette = CGRect(x: actor.x + 24, y: actor.rect.minY + 18, width: 192, height: 223)
            return silhouette.contains(p)
        } || CGRect(x: 265, y: 307, width: 110, height: 27).contains(p)
    }

    override func mouseDown(with event: NSEvent) {
        guard let c = controller else { return }
        if event.modifierFlags.contains(.control) { rightMouseDown(with: event); return }
        let local = convert(event.locationInWindow, from: nil)
        let point = CGPoint(x: local.x / c.scale, y: local.y / c.scale)
        if point.y > 307 { c.openControls?(); return }
        guard let actor = actors(at: Date()).reversed().first(where: {
            CGRect(x: $0.x + 24, y: $0.rect.minY + 18, width: 192, height: 223).contains(point)
        }) else { return }
        pressedEye = PetRenderer.eyeRects(in: actor.rect).contains { $0.insetBy(dx: -5, dy: -5).contains(point) }
        if !pressedEye && event.clickCount == 2 {
            pendingBodyPat?.cancel(); pendingBodyPat = nil
            c.openControls?(); return
        }
        pressedPet = actor.id
        dragged = false
        c.isDragging = true
        dragAnchor = NSEvent.mouseLocation
        windowAnchor = window?.frame.origin
    }
    override func mouseDragged(with event: NSEvent) {
        guard let dragAnchor, let windowAnchor else { return }
        let p = NSEvent.mouseLocation
        let dx = p.x - dragAnchor.x, dy = p.y - dragAnchor.y
        if hypot(dx, dy) < 4 && !dragged { return }
        dragged = true
        if !pressedEye { window?.setFrameOrigin(NSPoint(x: windowAnchor.x + dx, y: windowAnchor.y + dy)) }
    }
    override func mouseUp(with event: NSEvent) {
        guard let c = controller, let pet = pressedPet else { return }
        defer {
            dragAnchor = nil; windowAnchor = nil; pressedPet = nil; pressedEye = false
            c.isDragging = false
        }
        if dragged { c.constrainPosition(); return }
        if pressedEye { c.petEyes(); c.pat(pet); return }
        // Keep an ordinary double-click available for opening the clubhouse.
        let originalDeadline = c.store.recoveryDates[pet]
        let pat = DispatchWorkItem { [weak c] in
            guard let c else { return }
            // A handover may start a new injury while waiting for a second click.
            let sameInjury = originalDeadline.map { before in
                c.store.recoveryDates[pet].map { $0 <= before } ?? false
            } ?? false
            c.pat(pet, canShortenRecovery: sameInjury)
        }
        pendingBodyPat = pat
        DispatchQueue.main.asyncAfter(deadline: .now() + NSEvent.doubleClickInterval, execute: pat)
    }
    override func rightMouseDown(with event: NSEvent) {
        let menu = NSMenu()
        guard let controller else { return }
        for pet in controller.roster {
            let left = controller.store.remainingRecovery(for: pet, now: Date())
            let item = NSMenuItem(title: "\(controller.name(for: pet)) · \(pet.subtitle)\(left > 0 ? " (healing)" : "")", action: #selector(pick(_:)), keyEquivalent: "")
            item.target = self; item.representedObject = pet.rawValue
            item.state = controller.activePet == pet ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: "Open clubhouse…", action: #selector(house), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Hide pet", action: #selector(hidePet), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Quit", action: #selector(quit), keyEquivalent: "q").target = self
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }
    @objc private func pick(_ sender: NSMenuItem) { if let raw = sender.representedObject as? String, let pet = PetID(rawValue: raw) { controller?.select(pet) } }
    @objc private func house() { controller?.openControls?() }
    @objc private func hidePet() { controller?.toggleHidden() }
    @objc private func quit() { NSApp.terminate(nil) }
}
