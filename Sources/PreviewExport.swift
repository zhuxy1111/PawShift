import AppKit

/// Export an illustration of the actual six renderer presets, without capturing the desktop.
func exportPetPreview(to path: String) throws {
    try PetExport.bitmap(width: 1200, height: 850, to: path) {
        let ink = PetExport.color(0x47394F)
        let moss = PetExport.color(0x88709C)
        PetExport.color(0xF2EDFA).setFill()
        NSBezierPath(rect: CGRect(x: 0, y: 0, width: 1200, height: 850)).fill()

        PetExport.text("PAWSHIFT  /  DESKTOP COMPANIONS", x: 48, y: 30, size: 12, weight: .semibold, color: moss, tracking: 2)
        PetExport.text("Six little friends. One cozy desk.", x: 45, y: 55, size: 38, weight: .semibold, color: ink)
        PetExport.text("A little company for every keystroke.", x: 48, y: 110, size: 15, color: ink.withAlphaComponent(0.57))
        PetExport.paw(center: CGPoint(x: 1100, y: 81), size: 35, color: moss.withAlphaComponent(0.76))

        let tints: [UInt32] = [0xF0E8F8, 0xECE2F1, 0xE8E3F2, 0xF2E7F4, 0xE7E3F3, 0xE8E1F0]
        for (i, pet) in PetID.allCases.enumerated() {
            let x = CGFloat(48 + (i % 3) * 372)
            let y = CGFloat(158 + (i / 3) * 315)
            let rect = CGRect(x: x, y: y, width: 360, height: 294)
            PetExport.rounded(rect, radius: 22, color: .white.withAlphaComponent(0.72))
            PetExport.rounded(CGRect(x: x + 8, y: y + 8, width: 344, height: 226), radius: 17, color: PetExport.color(tints[i]))
            PetExport.text("0\(i + 1)  /  \(pet.species == .cat ? "CAT" : "DOG")", x: x + 22, y: y + 20, size: 10, weight: .semibold, color: moss, tracking: 1.2)
            var pose = PetPose()
            pose.time = 1.2 + Double(i) * 0.3
            pose.gaze = CGPoint(x: i % 3 == 0 ? 0.4 : -0.3, y: -0.15)
            pose.happy = i == 4
            PetRenderer.draw(PetAppearance(rawValue: pet.rawValue)!, in: CGRect(x: x + 73, y: y + 21, width: 214, height: 223), pose: pose)
            PetExport.text(pet.name, x: x + 23, y: y + 247, size: 21, weight: .semibold, color: ink)
            PetExport.text(pet.subtitle, x: x + 126, y: y + 254, size: 12, color: ink.withAlphaComponent(0.55))
            PetExport.text("♡", x: x + 315, y: y + 248, size: 23, color: moss.withAlphaComponent(0.6))
        }

        let line = NSBezierPath()
        line.move(to: CGPoint(x: 48, y: 793)); line.line(to: CGPoint(x: 1152, y: 793))
        ink.withAlphaComponent(0.12).setStroke(); line.lineWidth = 1; line.stroke()
        PetExport.text("Paw-to-paw handoffs", x: 48, y: 811, size: 12, color: moss)
        PetExport.text("Cursor-following eyes", x: 266, y: 811, size: 12, color: moss)
        PetExport.text("Tap their eyes for a happy squint", x: 484, y: 811, size: 12, color: moss)
        PetExport.text("Type side by side", x: 744, y: 811, size: 12, color: moss)
        PetExport.text("Windows + macOS", x: 991, y: 811, size: 11, color: ink.withAlphaComponent(0.45))
    }
}

/// Show the actual injury artwork on all three cat colors.
func exportWoundedPreview(to path: String) throws {
    try PetExport.bitmap(width: 900, height: 410, to: path) {
        let ink = PetExport.color(0x47394F)
        let accent = PetExport.color(0x88709C)
        PetExport.color(0xF2EDFA).setFill()
        NSBezierPath(rect: CGRect(x: 0, y: 0, width: 900, height: 410)).fill()
        PetExport.text("A little patched up.", x: 24, y: 18, size: 27, weight: .semibold, color: ink)
        PetExport.text("Five little scratches. Three bandages. Back to normal in 3 hours.", x: 25, y: 57, size: 13, color: accent)
        for (index, pet) in [PetID.whiteCat, .brownCat, .blackCat].enumerated() {
            let x = CGFloat(20 + index * 290)
            PetExport.rounded(CGRect(x: x, y: 89, width: 280, height: 301), radius: 20, color: .white.withAlphaComponent(0.64))
            var pose = PetPose()
            pose.injured = true
            pose.gaze = CGPoint(x: 0.15, y: 0)
            PetRenderer.draw(PetAppearance(rawValue: pet.rawValue)!, in: CGRect(x: x + 25, y: 100, width: 230, height: 240), pose: pose)
            PetExport.text(pet.name, x: x + 23, y: 349, size: 20, weight: .semibold, color: ink)
            PetExport.text("Resting & recovering", x: x + 114, y: 357, size: 10, color: accent)
        }
    }
}

/// A high-resolution source icon, suitable for conversion to an .icns asset.
func exportPetIcon(to path: String) throws {
    try PetExport.bitmap(width: 1024, height: 1024, to: path) {
        PetExport.rounded(CGRect(x: 26, y: 26, width: 972, height: 972), radius: 215, color: PetExport.color(0xDDD1EC))
        PetExport.rounded(CGRect(x: 26, y: 18, width: 972, height: 972), radius: 215, color: PetExport.color(0xF2EDFA))
        PetExport.color(0xDDD1EC).setFill()
        NSBezierPath(ovalIn: CGRect(x: 109, y: 119, width: 798, height: 798)).fill()
        PetExport.paw(center: CGPoint(x: 758, y: 230), size: 65, color: PetExport.color(0xA993BC, alpha: 0.65))
        var cat = PetPose(); cat.time = 1.0; cat.gaze = CGPoint(x: 0.4, y: 0)
        PetRenderer.draw(.whiteCat, in: CGRect(x: 31, y: 169, width: 572, height: 596), pose: cat)
        var dog = PetPose(); dog.time = 1.5; dog.happy = true
        PetRenderer.draw(.golden, in: CGRect(x: 398, y: 333, width: 568, height: 592), pose: dog)
    }
}

/// Export the same vector characters as transparent Windows-compatible sprite frames.
/// Pupils are omitted on open eyes so the Windows view can track the pointer smoothly.
func exportWindowsSprites(to directory: String) throws {
    let folder = URL(fileURLWithPath: directory, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let poses = ["idle", "happy", "injured", "injuredHappy", "tap0", "tap1", "injuredTap0", "injuredTap1", "greet", "swat", "injuredGreet", "injuredSwat"]
    for appearance in PetAppearance.allCases {
        for name in poses {
            var pose = PetPose()
            pose.time = 0 // Zero head breathing keeps overlay eye coordinates exact.
            pose.hidePupils = true
            pose.injured = name.hasPrefix("injured")
            pose.happy = name == "happy" || name == "injuredHappy"
            if name.lowercased().contains("tap") {
                pose.typing = name.hasSuffix("0") ? Double.pi / 62 : Double.pi * 3 / 62
            }
            if name == "greet" || name == "injuredGreet" { pose.greeting = 1 }
            if name == "swat" || name == "injuredSwat" { pose.swat = 1 }
            let filename = folder.appendingPathComponent("\(appearance.rawValue)-\(name).png").path
            try PetExport.bitmap(width: 480, height: 500, to: filename) {
                PetRenderer.draw(appearance, in: CGRect(x: 0, y: 0, width: 480, height: 500), pose: pose)
            }
        }
    }
    let manifest: [String: Any] = [
        "pixelSize": [480, 500], "logicalSize": [240, 250],
        "filename": "{petID}-{pose}.png", "poses": poses,
        "petIDs": PetAppearance.allCases.map(\.rawValue),
        "pupilsOmitted": true, "irisIncluded": true,
        "closedEyePoses": ["happy", "injuredHappy"],
        "leftPupil": ["centerX": 87.0, "centerY": 106.0, "width": 8.0, "height": 15.0],
        "rightPupil": ["centerX": 153.0, "centerY": 105.25, "width": 8.0, "height": 13.5],
        "gazeTravel": ["x": 4.5, "y": 3.5],
        "pupilColor": "#33313B", "blackCatPupilColor": "#171720",
        "highlight": ["xRelativeToPupilCenter": -2.0, "topY": 101.0, "width": 2.0, "height": 2.5]
    ]
    let data = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
    try data.write(to: folder.appendingPathComponent("manifest.json"), options: .atomic)
}

private enum PetExport {
    static func bitmap(width: Int, height: Int, to path: String, draw: () -> Void) throws {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
                                       bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                       colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let bitmapContext = NSGraphicsContext(bitmapImageRep: rep) else {
            throw NSError(domain: "PawShift.Export", code: 1, userInfo: [NSLocalizedDescriptionKey: "Could not create the image canvas."])
        }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let cg = bitmapContext.cgContext
        cg.translateBy(x: 0, y: CGFloat(height))
        cg.scaleBy(x: 1, y: -1)
        cg.setAllowsAntialiasing(true)
        cg.setShouldAntialias(true)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)
        draw()
        guard let png = rep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "PawShift.Export", code: 2, userInfo: [NSLocalizedDescriptionKey: "Could not encode the PNG image."])
        }
        try png.write(to: URL(fileURLWithPath: path), options: .atomic)
    }

    static func color(_ hex: UInt32, alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }

    static func rounded(_ rect: CGRect, radius: CGFloat, color: NSColor) {
        color.setFill(); NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
    }

    static func text(_ value: String, x: CGFloat, y: CGFloat, size: CGFloat, weight: NSFont.Weight = .regular, color: NSColor, tracking: CGFloat = 0) {
        let fontName = weight == .regular ? "ChalkboardSE-Regular" : "ChalkboardSE-Bold"
        let font = NSFont(name: fontName, size: size) ?? NSFont(name: "Chalkboard", size: size)!
        (value as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: [
            .font: font, .foregroundColor: color, .kern: tracking
        ])
    }

    static func paw(center: CGPoint, size: CGFloat, color: NSColor) {
        NSGraphicsContext.saveGraphicsState()
        let t = NSAffineTransform(); t.translateX(by: center.x, yBy: center.y); t.rotate(byDegrees: -18); t.concat()
        color.setFill()
        NSBezierPath(roundedRect: CGRect(x: -size * 0.58, y: 0, width: size * 1.16, height: size * 0.78), xRadius: size * 0.36, yRadius: size * 0.36).fill()
        for (x, y, w, h): (CGFloat, CGFloat, CGFloat, CGFloat) in [(-0.9, -0.45, 0.4, 0.52), (-0.43, -0.83, 0.39, 0.56), (0.08, -0.83, 0.39, 0.56), (0.54, -0.45, 0.4, 0.52)] {
            NSBezierPath(ovalIn: CGRect(x: size * x, y: size * y, width: size * w, height: size * h)).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
    }
}
