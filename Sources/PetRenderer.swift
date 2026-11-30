import AppKit

enum PetAppearance: String, CaseIterable {
    case whiteCat, brownCat, blackCat, golden, samoyed, collie
    var isCat: Bool { self == .whiteCat || self == .brownCat || self == .blackCat }
}

struct PetPose {
    var gaze: CGPoint = .zero
    var happy = false
    var injured = false
    /// Seconds since the last keystroke. Pass -1 for an idle keyboard.
    var typing: Double = -1
    var time: Double = 0
    var greeting: Double = 0
    var swat: Double = 0
    /// Export open-eye sprites for a platform that draws cursor-following pupils separately.
    var hidePupils = false
    /// +1 faces right; -1 mirrors the character to face left.
    var facing: CGFloat = 1
}

/// Resolution-independent artwork. The caller supplies a flipped (top-left origin) context.
struct PetRenderer {
    private struct Palette {
        let fur: NSColor
        let light: NSColor
        let shade: NSColor
        let outline: NSColor
        let muzzle: NSColor
        let eye: NSColor
        let collar: NSColor
    }

    static func eyeRects(in rect: CGRect) -> [CGRect] {
        let s = min(rect.width / 240, rect.height / 250)
        let origin = CGPoint(x: rect.midX - 120 * s, y: rect.midY - 125 * s)
        return [CGRect(x: 69, y: 89, width: 36, height: 32),
                CGRect(x: 135, y: 89, width: 36, height: 32)].map {
            CGRect(x: origin.x + $0.minX * s, y: origin.y + $0.minY * s,
                   width: $0.width * s, height: $0.height * s)
        }
    }

    static func draw(_ appearance: PetAppearance, in rect: CGRect, pose: PetPose,
                     portrait: NSImage? = nil, accessory: PetAccessory = .none) {
        guard rect.width > 0, rect.height > 0, let context = NSGraphicsContext.current?.cgContext else { return }
        let s = min(rect.width / 240, rect.height / 250)
        context.saveGState()
        context.translateBy(x: rect.midX - s * 120, y: rect.midY - s * 125)
        context.scaleBy(x: s, y: s)
        if pose.facing < 0 {
            context.translateBy(x: 240, y: 0)
            context.scaleBy(x: -1, y: 1)
        }
        let design = portrait.flatMap(GeneratedPetDesign.forImage)
        let p = palette(appearance, design: design)
        // Small pencil scuffs anchor the doodle, rather than a polished drop shadow.
        stroke([(59, 233), (96, 235), (150, 234), (184, 235)], color(0x514958, 0.18), width: 1.4)
        stroke([(74, 239), (113, 237), (167, 239)], color(0x514958, 0.12), width: 1.1)
        tail(appearance, palette: p, time: pose.time, coat: design?.tail)

        let body = rounded(73, 137, 96, 87, 39)
        gradient(body, top: p.light, bottom: p.shade, outline: p.outline)
        ellipse(88, 157, 64, 59, color: p.muzzle.withAlphaComponent(0.7))
        // Tiny back feet peek around the desk keyboard.
        pill(67, 207, 38, 19, radius: 9, fill: p.fur, outline: p.outline, line: 1.5)
        pill(137, 207, 38, 19, radius: 9, fill: p.fur, outline: p.outline, line: 1.5)
        stroke([(78, 216), (78, 220)], p.shade, width: 1)
        stroke([(164, 216), (164, 220)], p.shade, width: 1)

        // A little collar gives each shift worker a distinct accent.
        pill(86, 149, 68, 12, radius: 5, fill: p.collar, outline: nil)
        ellipse(114, 155, 12, 13, color: color(0xEACB80), outline: color(0xB7924F), line: 1)
        ellipse(118, 159, 4, 4, color: color(0xFFF0C2))

        context.saveGState()
        // Breathing moves the head by less than a pixel, preserving eye hit areas.
        context.translateBy(x: 0, y: CGFloat(sin(pose.time * 2.1)) * 0.75)
        if let design {
            generatedEars(appearance, palette: p, design: design)
        } else {
            ears(appearance, palette: p)
        }
        head(appearance, palette: p, design: design)
        doodleFur(design == nil ? appearance : appearance.isCat ? .whiteCat : .samoyed, palette: p)
        face(appearance, palette: p, pose: pose)
        context.restoreGState()

        neckwear(accessory)
        keyboard(pose)
        frontPaws(appearance, palette: p, pose: pose, design: design)
        if pose.happy { happyEffects(time: pose.time) }
        if pose.greeting > 0.01 { greetingEffects(pose.greeting) }
        context.restoreGState()
    }

    private static func palette(_ kind: PetAppearance, design: GeneratedPetDesign?) -> Palette {
        if let d = design {
            let ink = d.fur.blended(withFraction: 0.58, of: color(0x37313C)) ?? color(0x473F45)
            return Palette(fur: d.fur, light: d.fur.blended(withFraction: 0.15, of: color(0xFFFBEE)) ?? d.fur,
                           shade: d.fur.blended(withFraction: 0.16, of: ink) ?? d.fur, outline: ink,
                           muzzle: d.muzzle, eye: d.iris ?? color(kind.isCat ? 0xABAA7B : 0x9A7659), collar: color(0xB79DC6))
        }
        switch kind {
        case .whiteCat:
            return Palette(fur: color(0xF7F4EF), light: color(0xFFFEFA), shade: color(0xDDD9D4), outline: color(0x8E8587), muzzle: color(0xFFFFFF), eye: color(0x7EAD9D), collar: color(0xB59BD3))
        case .brownCat:
            return Palette(fur: color(0xB88762), light: color(0xDDB38B), shade: color(0x9D7055), outline: color(0x725145), muzzle: color(0xF3DEC1), eye: color(0xB4C28D), collar: color(0x80AC9A))
        case .blackCat:
            return Palette(fur: color(0x45454F), light: color(0x61616C), shade: color(0x34343F), outline: color(0x282632), muzzle: color(0x64616C), eye: color(0xD8C17A), collar: color(0xD19993))
        case .golden:
            return Palette(fur: color(0xE4B66B), light: color(0xF6D493), shade: color(0xD2A05B), outline: color(0x9C794C), muzzle: color(0xFFF0CC), eye: color(0xA17A50), collar: color(0x79AAB5))
        case .samoyed:
            return Palette(fur: color(0xF4F5F4), light: color(0xFFFFFF), shade: color(0xD8E0E3), outline: color(0x909FA5), muzzle: color(0xFFFFFF), eye: color(0x8598A8), collar: color(0xD39BAC))
        case .collie:
            return Palette(fur: color(0x424751), light: color(0x626B78), shade: color(0x303641), outline: color(0x2D3340), muzzle: color(0xF8F5EF), eye: color(0xBFA471), collar: color(0x91AD89))
        }
    }

    private static func tail(_ kind: PetAppearance, palette p: Palette, time: Double, coat: NSColor?) {
        let wag = CGFloat(sin(time * (kind.isCat ? 1.7 : 4.0))) * (kind.isCat ? 4 : 7)
        let path = NSBezierPath()
        if kind.isCat {
            path.move(to: CGPoint(x: 166, y: 209))
            path.curve(to: CGPoint(x: 202, y: 173), controlPoint1: CGPoint(x: 198, y: 215), controlPoint2: CGPoint(x: 214 + wag, y: 192))
            path.curve(to: CGPoint(x: 190 + wag, y: 152), controlPoint1: CGPoint(x: 194, y: 159), controlPoint2: CGPoint(x: 184 + wag, y: 162))
            path.lineWidth = 17
            path.lineCapStyle = .round
            p.outline.setStroke(); path.stroke()
            path.lineWidth = 13; (coat ?? p.fur).setStroke(); path.stroke()
        } else if kind == .samoyed {
            path.move(to: CGPoint(x: 165, y: 199))
            path.curve(to: CGPoint(x: 194 + wag, y: 164), controlPoint1: CGPoint(x: 215, y: 210), controlPoint2: CGPoint(x: 221 + wag, y: 166))
            path.curve(to: CGPoint(x: 185, y: 184), controlPoint1: CGPoint(x: 176, y: 155), controlPoint2: CGPoint(x: 173, y: 176))
            path.lineCapStyle = .round; path.lineWidth = 22; p.outline.setStroke(); path.stroke()
            path.lineWidth = 18; (coat ?? p.light).setStroke(); path.stroke()
        } else {
            path.move(to: CGPoint(x: 160, y: 203))
            path.curve(to: CGPoint(x: 207 + wag, y: 168), controlPoint1: CGPoint(x: 188, y: 208), controlPoint2: CGPoint(x: 211 + wag, y: 190))
            path.curve(to: CGPoint(x: 181, y: 183), controlPoint1: CGPoint(x: 195 + wag, y: 179), controlPoint2: CGPoint(x: 190, y: 174))
            path.close()
            fill(path, coat ?? p.fur, outline: p.outline, line: 1.8)
            if kind == .collie { ellipse(198 + wag, 168, 12, 13, color: p.muzzle) }
        }
    }

    private static func generatedEars(_ kind: PetAppearance, palette p: Palette, design: GeneratedPetDesign) {
        for (index, ear) in design.ears.enumerated() {
            let fur = index == 0 ? design.leftEar : design.rightEar
            NSGraphicsContext.saveGraphicsState()
            let t = NSAffineTransform()
            t.translateX(by: index == 0 ? 72 : 168, yBy: 75)
            if index == 1 { t.scaleX(by: -1, yBy: 1) }
            t.rotate(byDegrees: index == 0 ? ear.tilt : -ear.tilt)
            t.scaleX(by: design.foreheadWidth, yBy: ear.height)
            t.concat()
            if kind.isCat || ear.pointed {
                let outline = shape { q in
                    q.move(to: CGPoint(x: -19, y: 15))
                    q.curve(to: CGPoint(x: -11, y: -45), controlPoint1: CGPoint(x: -22, y: 3), controlPoint2: CGPoint(x: -20, y: -49))
                    q.curve(to: CGPoint(x: 28, y: -13), controlPoint1: CGPoint(x: -3, y: -42), controlPoint2: CGPoint(x: 16, y: -23))
                    q.close()
                }
                fill(outline, fur, outline: p.outline, line: 1.9)
                let inside = shape { q in
                    q.move(to: CGPoint(x: -12,y: -7)); q.line(to: CGPoint(x: -11,y: -33))
                    q.curve(to: CGPoint(x: 12,y: -14),controlPoint1: CGPoint(x: 0,y:-26),controlPoint2: CGPoint(x:8,y:-21)); q.close()
                }
                fill(inside, fur.blended(withFraction: 0.44, of: color(0xDE999F)) ?? fur)
            } else {
                let flap = shape { q in
                    q.move(to: CGPoint(x: 8, y: -13))
                    q.curve(to: CGPoint(x: -28, y: 13), controlPoint1: CGPoint(x: -16, y: -26), controlPoint2: CGPoint(x: -24, y: -10))
                    q.curve(to: CGPoint(x: -28, y: 63), controlPoint1: CGPoint(x: -34, y: 35), controlPoint2: CGPoint(x: -39, y: 58))
                    q.curve(to: CGPoint(x: 7, y: 14), controlPoint1: CGPoint(x: -11, y: 76), controlPoint2: CGPoint(x: -1, y: 40)); q.close()
                }
                fill(flap, fur, outline: p.outline, line: 1.9)
                stroke([(-19,14),(-23,32),(-21,30),(-25,46)], p.outline.withAlphaComponent(0.63), width: 1.2)
            }
            NSGraphicsContext.restoreGraphicsState()
        }
    }

    private static func ears(_ kind: PetAppearance, palette p: Palette) {
        if kind.isCat {
            let left = shape { q in
                q.move(to: CGPoint(x: 58, y: 88))
                q.curve(to: CGPoint(x: 61, y: 28), controlPoint1: CGPoint(x: 51, y: 72), controlPoint2: CGPoint(x: 53, y: 22))
                q.curve(to: CGPoint(x: 98, y: 59), controlPoint1: CGPoint(x: 68, y: 23), controlPoint2: CGPoint(x: 90, y: 47))
                q.close()
            }
            gradient(left, top: p.fur, bottom: p.shade, outline: p.outline)
            mirror(offsetY: 5) { gradient(left, top: p.fur, bottom: p.shade, outline: p.outline) }
            let inner = shape { q in
                q.move(to: CGPoint(x: 64, y: 69)); q.line(to: CGPoint(x: 64, y: 40)); q.curve(to: CGPoint(x: 85, y: 60), controlPoint1: CGPoint(x: 70, y: 43), controlPoint2: CGPoint(x: 81, y: 53)); q.close()
            }
            fill(inner, color(kind == .blackCat ? 0xB5838C : 0xE7B0AC))
            mirror(offsetY: 5) { fill(inner, color(kind == .blackCat ? 0xB5838C : 0xE7B0AC)) }
        } else if kind == .golden {
            let ear = shape { q in
                q.move(to: CGPoint(x: 72, y: 63))
                q.curve(to: CGPoint(x: 37, y: 91), controlPoint1: CGPoint(x: 46, y: 53), controlPoint2: CGPoint(x: 40, y: 67))
                q.curve(to: CGPoint(x: 42, y: 148), controlPoint1: CGPoint(x: 30, y: 115), controlPoint2: CGPoint(x: 31, y: 146))
                q.curve(to: CGPoint(x: 66, y: 126), controlPoint1: CGPoint(x: 61, y: 162), controlPoint2: CGPoint(x: 69, y: 142))
                q.close()
            }
            gradient(ear, top: p.fur, bottom: p.shade, outline: p.outline)
            mirror(offsetY: 7) { gradient(ear, top: p.fur, bottom: p.shade, outline: p.outline) }
            stroke([(46, 92), (43, 125)], color(0xBC8D51), width: 2)
            mirror(offsetY: 7) { stroke([(46, 92), (43, 125)], color(0xBC8D51), width: 2) }
        } else {
            let ear = shape { q in
                q.move(to: CGPoint(x: 55, y: 85))
                q.curve(to: CGPoint(x: 66, y: 29), controlPoint1: CGPoint(x: 50, y: 63), controlPoint2: CGPoint(x: 57, y: 25))
                q.curve(to: CGPoint(x: 99, y: 62), controlPoint1: CGPoint(x: 75, y: 32), controlPoint2: CGPoint(x: 91, y: 47))
                q.close()
            }
            gradient(ear, top: p.light, bottom: p.fur, outline: p.outline)
            mirror(offsetY: 4) { gradient(ear, top: p.light, bottom: p.fur, outline: p.outline) }
            let inside = shape { q in
                q.move(to: CGPoint(x: 65, y: 65)); q.line(to: CGPoint(x: 68, y: 41)); q.line(to: CGPoint(x: 85, y: 62)); q.close()
            }
            fill(inside, color(kind == .samoyed ? 0xDBBCBD : 0x8E7B85))
            mirror(offsetY: 4) { fill(inside, color(kind == .samoyed ? 0xDBBCBD : 0x8E7B85)) }
            if kind == .collie {
                let flop = shape { q in
                    q.move(to: CGPoint(x: 167, y: 33)); q.curve(to: CGPoint(x: 187, y: 61), controlPoint1: CGPoint(x: 188, y: 30), controlPoint2: CGPoint(x: 200, y: 47)); q.line(to: CGPoint(x: 164, y: 53)); q.close()
                }
                fill(flop, p.fur, outline: p.outline, line: 1.5)
            }
        }
    }

    private static func head(_ kind: PetAppearance, palette p: Palette, design: GeneratedPetDesign?) {
        let h = shape { q in
            q.move(to: CGPoint(x: 52, y: 94))
            q.curve(to: CGPoint(x: 118, y: 49), controlPoint1: CGPoint(x: 58, y: 63), controlPoint2: CGPoint(x: 82, y: 42))
            q.curve(to: CGPoint(x: 187, y: 98), controlPoint1: CGPoint(x: 152, y: 45), controlPoint2: CGPoint(x: 185, y: 66))
            q.line(to: CGPoint(x: 191, y: 116)); q.line(to: CGPoint(x: 187, y: 121)); q.line(to: CGPoint(x: 192, y: 124))
            q.curve(to: CGPoint(x: 168, y: 148), controlPoint1: CGPoint(x: 193, y: 135), controlPoint2: CGPoint(x: 182, y: 144))
            q.curve(to: CGPoint(x: 119, y: 160), controlPoint1: CGPoint(x: 152, y: 161), controlPoint2: CGPoint(x: 141, y: 156))
            q.curve(to: CGPoint(x: 67, y: 143), controlPoint1: CGPoint(x: 97, y: 163), controlPoint2: CGPoint(x: 80, y: 155))
            q.line(to: CGPoint(x: 48, y: 135)); q.line(to: CGPoint(x: 53, y: 129)); q.line(to: CGPoint(x: 46, y: 124))
            q.curve(to: CGPoint(x: 52, y: 94), controlPoint1: CGPoint(x: 43, y: 113), controlPoint2: CGPoint(x: 48, y: 105))
            q.close()
        }
        if let design {
            // Transform the upper head and lower jaw separately to retain the silhouette evidence.
            var points = [NSPoint](repeating: .zero, count: 3)
            let custom = shape { path in
                for i in 0..<h.elementCount {
                    let element = h.element(at: i, associatedPoints: &points)
                    func adjusted(_ pt: CGPoint) -> CGPoint {
                        let lower = min(1, max(0, (pt.y - 75) / 70))
                        let width = design.foreheadWidth + lower * (design.jawWidth - design.foreheadWidth)
                        return CGPoint(x: 120 + (pt.x - 120) * width, y: 103 + (pt.y - 103) * design.faceHeight)
                    }
                    switch element {
                    case .moveTo: path.move(to: adjusted(points[0]))
                    case .lineTo: path.line(to: adjusted(points[0]))
                    case .curveTo: path.curve(to: adjusted(points[2]), controlPoint1: adjusted(points[0]), controlPoint2: adjusted(points[1]))
                    case .closePath: path.close()
                    default: break
                    }
                }
            }
            gradient(custom, top: p.fur, bottom: p.fur, outline: p.outline)
            NSGraphicsContext.saveGraphicsState()
            custom.addClip()
            let bounds = custom.bounds
            let t = NSAffineTransform()
            t.translateX(by: bounds.minX, yBy: bounds.minY)
            t.scaleX(by: bounds.width, yBy: bounds.height)
            t.concat()
            for patch in design.patches { patch.color.setFill(); patch.shape.fill() }
            NSGraphicsContext.restoreGraphicsState()
            sketchOutline(custom, color: p.outline, width: 2.1)
            return
        }
        gradient(h, top: p.light, bottom: p.fur, outline: p.outline)
        if kind == .samoyed {
            // Side tufts and forehead fluff identify the Samoyed silhouette.
            let fluff = shape { q in
                q.move(to: CGPoint(x: 57, y: 93)); q.line(to: CGPoint(x: 44, y: 109)); q.line(to: CGPoint(x: 50, y: 112)); q.line(to: CGPoint(x: 39, y: 125)); q.line(to: CGPoint(x: 50, y: 127)); q.line(to: CGPoint(x: 44, y: 140)); q.line(to: CGPoint(x: 69, y: 145)); q.close()
            }
            fill(fluff, p.fur, outline: p.outline, line: 1.6)
            mirror { fill(fluff, p.fur, outline: p.outline, line: 1.6) }
            ellipse(53, 96, 27, 44, color: p.fur)
            ellipse(160, 96, 27, 44, color: p.fur)
            stroke([(106, 59), (114, 51), (121, 57), (128, 50), (135, 58)], color(0xE2E7E7), width: 2)
        }
        if kind == .collie {
            let blaze = shape { q in
                q.move(to: CGPoint(x: 113, y: 49))
                q.curve(to: CGPoint(x: 109, y: 98), controlPoint1: CGPoint(x: 118, y: 66), controlPoint2: CGPoint(x: 111, y: 85))
                q.curve(to: CGPoint(x: 85, y: 133), controlPoint1: CGPoint(x: 103, y: 112), controlPoint2: CGPoint(x: 86, y: 119))
                q.curve(to: CGPoint(x: 120, y: 158), controlPoint1: CGPoint(x: 87, y: 153), controlPoint2: CGPoint(x: 105, y: 159))
                q.curve(to: CGPoint(x: 155, y: 133), controlPoint1: CGPoint(x: 143, y: 160), controlPoint2: CGPoint(x: 154, y: 149))
                q.curve(to: CGPoint(x: 131, y: 97), controlPoint1: CGPoint(x: 154, y: 119), controlPoint2: CGPoint(x: 136, y: 110))
                q.curve(to: CGPoint(x: 126, y: 49), controlPoint1: CGPoint(x: 128, y: 82), controlPoint2: CGPoint(x: 123, y: 62))
                q.close()
            }
            fill(blaze, p.muzzle)
        }
        if kind == .brownCat {
            // Cinnamon tabby markings.
            stroke([(106, 54), (111, 68), (119, 60), (127, 68), (134, 54)], color(0x936448, 0.7), width: 4)
            stroke([(57, 103), (67, 107)], color(0x936448, 0.6), width: 3)
            stroke([(56, 115), (67, 118)], color(0x936448, 0.6), width: 3)
            mirror {
                stroke([(57, 103), (67, 107)], color(0x936448, 0.6), width: 3)
                stroke([(56, 115), (67, 118)], color(0x936448, 0.6), width: 3)
            }
        }
    }

    private static func doodleFur(_ kind: PetAppearance, palette p: Palette) {
        let pencil = kind == .blackCat || kind == .collie ? color(0xC1BCC5, 0.50) : p.outline.withAlphaComponent(0.56)
        // Bed hair, drawn as separate uneven pencil strokes.
        stroke([(111, 53), (108, 41), (118, 49), (122, 38), (126, 51), (134, 44)], p.outline, width: 1.7)
        // Loose hatch marks replace glossy shading.
        stroke([(61, 76), (66, 71), (65, 81), (71, 75)], pencil, width: 1.1)
        stroke([(170, 138), (174, 133), (175, 142), (179, 136)], pencil, width: 1.0)
        switch kind {
        case .whiteCat:
            stroke([(71, 63), (67, 58), (72, 58)], pencil, width: 1.2)
            stroke([(102, 71), (107, 69), (113, 73)], pencil, width: 1.3)
        case .brownCat:
            stroke([(96, 57), (99, 65), (103, 70)], pencil, width: 1)
            stroke([(145, 57), (143, 64)], pencil, width: 1)
        case .blackCat:
            // One stubborn cowlick and a little moon-shaped tuft.
            let curl = NSBezierPath()
            curl.move(to: CGPoint(x: 113, y: 72)); curl.curve(to: CGPoint(x: 128, y: 67), controlPoint1: CGPoint(x: 133, y: 80), controlPoint2: CGPoint(x: 139, y: 60)); curl.curve(to: CGPoint(x: 124, y: 73), controlPoint1: CGPoint(x: 120, y: 60), controlPoint2: CGPoint(x: 118, y: 72))
            curl.lineWidth = 1.2; pencil.setStroke(); curl.stroke()
        case .golden:
            stroke([(39, 104), (43, 98), (40, 114), (45, 108), (42, 125)], pencil, width: 1.1)
            mirror(offsetY: 6) { stroke([(39, 104), (43, 98), (40, 114), (45, 108), (42, 125)], pencil, width: 1.1) }
            stroke([(100, 68), (107, 65), (110, 68)], pencil, width: 1.2)
        case .samoyed:
            stroke([(61, 145), (68, 142), (70, 149), (77, 147)], pencil, width: 1.2)
            stroke([(161, 147), (166, 142), (173, 147)], pencil, width: 1.2)
        case .collie:
            stroke([(164, 68), (168, 63), (170, 70), (175, 64)], pencil, width: 1.2)
            stroke([(101, 145), (108, 142), (113, 147)], color(0x54515B, 0.5), width: 1.1)
        }
    }

    private static func face(_ kind: PetAppearance, palette p: Palette, pose: PetPose) {
        let dark = color(kind == .blackCat ? 0x171720 : 0x33313B)
        if !kind.isCat {
            ellipse(88, 116, 64, 35, color: p.muzzle)
        } else {
            ellipse(99, 118, 27, 24, color: p.muzzle)
            ellipse(114, 118, 27, 24, color: p.muzzle)
        }
        let blink = pose.time.truncatingRemainder(dividingBy: 5.1) > 4.96
        let closed = pose.happy || blink
        for x: CGFloat in [87, 153] {
            if closed {
                let smile = NSBezierPath()
                smile.move(to: CGPoint(x: x - 11, y: 108))
                smile.curve(to: CGPoint(x: x + 11, y: 108), controlPoint1: CGPoint(x: x - 6, y: pose.happy ? 97 : 113), controlPoint2: CGPoint(x: x + 6, y: pose.happy ? 97 : 113))
                smile.lineWidth = 3; smile.lineCapStyle = .round; dark.setStroke(); smile.stroke()
            } else {
                let oddEye: CGFloat = x == 87 ? 0 : 3
                ellipse(x - 13 + oddEye / 2, 91 + oddEye / 2, 26 - oddEye, 29 - oddEye, color: kind == .blackCat || kind == .collie ? color(0xEAE5D7) : color(0xFFFDF5), outline: dark, line: 1.1)
                let gx = max(-1, min(1, pose.gaze.x)) * (pose.facing < 0 ? -1 : 1) * 4.5
                let gy = max(-1, min(1, pose.gaze.y)) * 3.5
                ellipse(x - 7.5 + gx, 97 + gy, 15 - oddEye / 2, 20 - oddEye / 2, color: p.eye)
                if !pose.hidePupils {
                    ellipse(x - 4 + gx, 98.5 + gy, 8, 15 - oddEye / 2, color: dark)
                    ellipse(x - 2 + gx, 101 + gy, 2, 2.5, color: .white)
                }
                let brow = NSBezierPath()
                brow.move(to: CGPoint(x: x - 8, y: 85))
                brow.curve(to: CGPoint(x: x + 6, y: 83), controlPoint1: CGPoint(x: x - 3, y: 82), controlPoint2: CGPoint(x: x + 1, y: 82))
                brow.lineWidth = 1.5; brow.lineCapStyle = .round; p.outline.withAlphaComponent(0.55).setStroke(); brow.stroke()
            }
        }
        // Blushing cheeks remain visible on darker fur.
        let blush = color(0xE7A1A5, pose.happy ? 0.70 : 0.38)
        stroke([(67, 121), (69, 128), (73, 120), (75, 128), (79, 121), (81, 127)], blush, width: 2.8)
        stroke([(155, 122), (157, 128), (162, 120), (163, 128), (168, 122)], blush, width: 2.8)
        if pose.happy {
            for x: CGFloat in [72, 78, 158, 164] { stroke([(x, 120), (x - 1, 125)], color(0xCF828B, 0.8), width: 1) }
        }

        let nose = shape { q in
            q.move(to: CGPoint(x: 113, y: 121)); q.curve(to: CGPoint(x: 127, y: 121), controlPoint1: CGPoint(x: 115, y: 118), controlPoint2: CGPoint(x: 125, y: 118)); q.curve(to: CGPoint(x: 120, y: 128), controlPoint1: CGPoint(x: 129, y: 124), controlPoint2: CGPoint(x: 123, y: 127)); q.curve(to: CGPoint(x: 113, y: 121), controlPoint1: CGPoint(x: 117, y: 128), controlPoint2: CGPoint(x: 111, y: 124)); q.close()
        }
        fill(nose, kind.isCat ? color(0xB47B82) : dark)
        let mouth = NSBezierPath()
        mouth.move(to: CGPoint(x: 108, y: 132))
        mouth.curve(to: CGPoint(x: 120, y: 129), controlPoint1: CGPoint(x: 110, y: 141), controlPoint2: CGPoint(x: 118, y: 137))
        mouth.curve(to: CGPoint(x: 133, y: 132), controlPoint1: CGPoint(x: 122, y: 138), controlPoint2: CGPoint(x: 132, y: 141))
        mouth.lineCapStyle = .round; mouth.lineWidth = 2.0; dark.withAlphaComponent(0.9).setStroke(); mouth.stroke()
        if kind == .blackCat { stroke([(109, 137), (113, 142), (115, 137)], color(0xF9EEE4), width: 1.7) }
        if !kind.isCat && pose.happy { pill(116, 135, 8, 9, radius: 4, fill: color(0xE7A0A6), outline: nil) }
        if kind.isCat {
            let whiskerColor = kind == .blackCat ? color(0xBAB5BD, 0.6) : p.outline.withAlphaComponent(0.55)
            stroke([(77, 132), (47, 127)], whiskerColor, width: 1.2)
            stroke([(76, 138), (46, 140)], whiskerColor, width: 1.2)
            mirror {
                stroke([(77, 132), (47, 127)], whiskerColor, width: 1.2)
                stroke([(76, 138), (46, 140)], whiskerColor, width: 1.2)
            }
        }
        if pose.injured {
            let scratch = color(0xCF6B72)
            func bandagedScratch(x: CGFloat, y: CGFloat, angle: CGFloat) {
                NSGraphicsContext.saveGraphicsState()
                let transform = NSAffineTransform()
                transform.translateX(by: x, yBy: y)
                transform.rotate(byDegrees: angle); transform.concat()
                // Each plaster covers one scratch site, with a red edge peeking out.
                stroke([(-18, -2), (-12, 0), (0, -1), (12, 1), (18, 0)], scratch, width: 2.1)
                stroke([(-16, 2), (-12, 3)], scratch, width: 1.4)
                stroke([(13, -3), (16, -2)], scratch, width: 1.4)
                pill(-14, -5.5, 28, 11, radius: 3.5, fill: color(0xEAC79C), outline: color(0xAE8767), line: 0.9)
                pill(-5, -4.5, 10, 9, radius: 1.5, fill: color(0xF8E4C8), outline: color(0xD4B68F), line: 0.4)
                for px: CGFloat in [-10, 9] {
                    ellipse(px, -2.5, 1.3, 1.3, color: color(0xBD926F))
                    ellipse(px, 1.5, 1.3, 1.3, color: color(0xBD926F))
                }
                NSGraphicsContext.restoreGraphicsState()
            }
            // Exactly five sites: three bandaged (forehead and both cheeks), two bare.
            // All stay clear of the eye tracking and eye-click regions.
            bandagedScratch(x: 115, y: 66, angle: -12)
            bandagedScratch(x: 65, y: 132, angle: -22)
            bandagedScratch(x: 171, y: 134, angle: 18)
            stroke([(70, 72), (74, 79)], scratch, width: 2)
            stroke([(76, 70), (79, 77)], scratch, width: 2)
            stroke([(70, 77), (78, 74)], scratch, width: 1.1)
            stroke([(151, 69), (155, 76)], scratch, width: 2)
            stroke([(157, 67), (161, 74)], scratch, width: 2)
            stroke([(152, 73), (161, 70)], scratch, width: 1.1)
        }
    }

    private static func neckwear(_ accessory: PetAccessory) {
        switch accessory {
        case .none: return
        case .bow:
            let ribbon = color(0xBB82A0)
            let ink = color(0x644B61)
            let wing = shape { q in
                q.move(to: CGPoint(x: 120, y: 164))
                q.curve(to: CGPoint(x: 100, y: 156), controlPoint1: CGPoint(x: 113, y: 161), controlPoint2: CGPoint(x: 104, y: 153))
                q.curve(to: CGPoint(x: 99, y: 174), controlPoint1: CGPoint(x: 97, y: 158), controlPoint2: CGPoint(x: 96, y: 170))
                q.curve(to: CGPoint(x: 120, y: 166), controlPoint1: CGPoint(x: 103, y: 178), controlPoint2: CGPoint(x: 114, y: 169))
                q.close()
            }
            fill(wing, ribbon, outline: ink, line: 1.4)
            mirror(offsetY: 1) { fill(wing, ribbon, outline: ink, line: 1.4) }
            stroke([(104, 162), (114, 165), (105, 170)], color(0x855D78), width: 1)
            mirror(offsetY: 1) { stroke([(104, 162), (114, 165), (105, 170)], color(0x855D78), width: 1) }
            pill(115, 161, 10, 10, radius: 3, fill: color(0xE3AEC2), outline: ink, line: 1.3)
        case .tie:
            let ink = color(0x554363)
            let blade = shape { q in
                q.move(to: CGPoint(x: 118, y: 166)); q.line(to: CGPoint(x: 124, y: 166))
                q.line(to: CGPoint(x: 129, y: 185)); q.line(to: CGPoint(x: 120, y: 193))
                q.line(to: CGPoint(x: 113, y: 185)); q.close()
            }
            fill(blade, color(0x8872A4), outline: ink, line: 1.4)
            stroke([(117, 177), (124, 173)], color(0xD5C4DE), width: 1.6)
            stroke([(115, 184), (126, 179)], color(0xD5C4DE), width: 1.6)
            let knot = shape { q in
                q.move(to: CGPoint(x: 113, y: 160)); q.line(to: CGPoint(x: 127, y: 160))
                q.line(to: CGPoint(x: 123, y: 168)); q.line(to: CGPoint(x: 117, y: 168)); q.close()
            }
            fill(knot, color(0xA78BB9), outline: ink, line: 1.3)
        }
    }

    private static func keyboard(_ pose: PetPose) {
        let active = pose.typing >= 0 && pose.typing < 0.65
        pill(45, 204, 150, 30, radius: 8, fill: color(0x8B8397), outline: color(0x756E80), line: 1.2)
        pill(45, 201, 150, 28, radius: 8, fill: color(0xDAD3E4), outline: color(0x8A8199), line: 1.4)
        pill(51, 205, 137, 19, radius: 4, fill: color(0xB9AEC9), outline: nil)
        for row in 0..<2 {
            for column in 0..<11 {
                let x = CGFloat(54 + column * 12)
                let y = CGFloat(207 + row * 8)
                let pressed = active && (column + row) % 4 == Int(pose.time * 13) % 4
                pill(x, y + (pressed ? 1 : 0), 9, 5.5, radius: 1.6,
                     fill: pressed ? color(0xA5BFB2) : color(0xF5F0F9), outline: nil)
            }
        }
        pill(96, 223, 48, 3, radius: 1.5, fill: color(0xF4EEF8), outline: nil)
        ellipse(180, 224, 3, 2, color: active ? color(0x8FC9AC) : color(0xCBC0D9))
    }

    private static func frontPaws(_ kind: PetAppearance, palette p: Palette, pose: PetPose, design: GeneratedPetDesign?) {
        let active = pose.typing >= 0 && pose.typing < 0.65
        let tap = active ? sin(pose.typing * 31) * exp(-pose.typing * 2.8) : 0
        let greet = CGFloat(max(0, min(1, pose.greeting)))
        let swat = CGFloat(max(0, min(1, pose.swat)))
        for side in 0..<2 {
            let isRight = side == 1
            let lift = CGFloat(tap) * (isRight ? -5 : 5)
            let x: CGFloat = isRight ? 137 : 72
            let raised = isRight ? greet * 38 + swat * 48 : 0
            let slide = isRight ? greet * 32 + swat * 51 : 0
            let arm = shape { q in
                q.move(to: CGPoint(x: x + 6, y: 169))
                q.curve(to: CGPoint(x: x + slide + 29, y: 196 - raised + lift), controlPoint1: CGPoint(x: x + 28, y: 165 - raised * 0.6), controlPoint2: CGPoint(x: x + slide + 34, y: 180 - raised + lift))
                q.curve(to: CGPoint(x: x + slide + 2, y: 202 - raised + lift), controlPoint1: CGPoint(x: x + slide + 31, y: 208 - raised + lift), controlPoint2: CGPoint(x: x + slide - 2, y: 212 - raised + lift))
                q.curve(to: CGPoint(x: x + 6, y: 169), controlPoint1: CGPoint(x: x + slide - 5, y: 192 - raised + lift), controlPoint2: CGPoint(x: x, y: 180)); q.close()
            }
            let pawColor = design.map { isRight ? $0.rightPaw : $0.leftPaw } ?? (kind == .collie ? p.muzzle : p.fur)
            gradient(arm, top: pawColor, bottom: design == nil && kind == .collie ? color(0xE5E3DF) : p.shade, outline: p.outline)
            let pawX = x + slide
            let pawY = 196 - raised + lift
            if raised > 12 {
                ellipse(pawX + 9, pawY - 3, 10, 8, color: color(0xD6A1A5))
                ellipse(pawX + 4, pawY - 9, 4, 5, color: color(0xD6A1A5))
                ellipse(pawX + 12, pawY - 12, 4, 5, color: color(0xD6A1A5))
                ellipse(pawX + 21, pawY - 9, 4, 5, color: color(0xD6A1A5))
            } else {
                stroke([(pawX + 10, pawY + 4), (pawX + 10, pawY + 8)], p.outline.withAlphaComponent(0.45), width: 1)
                stroke([(pawX + 18, pawY + 4), (pawX + 18, pawY + 8)], p.outline.withAlphaComponent(0.45), width: 1)
            }
        }
        if active {
            stroke([(59, 192), (55, 187)], color(0xAA9BBB, 0.7), width: 2)
            stroke([(181, 191), (185, 186)], color(0xAA9BBB, 0.7), width: 2)
        }
    }

    private static func happyEffects(time: Double) {
        let bob = CGFloat(sin(time * 3)) * 3
        heart(x: 193, y: 62 + bob, size: 13, color: color(0xDA9CAA))
        heart(x: 39, y: 65 - bob, size: 8, color: color(0xE9BEC7))
        sparkle(x: 199, y: 93, size: 5, color: color(0xD7BF86))
    }

    private static func greetingEffects(_ value: Double) {
        let alpha = CGFloat(max(0, min(1, value)))
        sparkle(x: 199, y: 139, size: 7, color: color(0xD7B571, alpha))
        sparkle(x: 211, y: 157, size: 4, color: color(0xE8CA8A, alpha))
    }

    private static func heart(x: CGFloat, y: CGFloat, size: CGFloat, color: NSColor) {
        let p = shape { q in
            q.move(to: CGPoint(x: x, y: y + size))
            q.curve(to: CGPoint(x: x - size * 0.7, y: y), controlPoint1: CGPoint(x: x - size, y: y + size * 0.4), controlPoint2: CGPoint(x: x - size, y: y + size * 0.1))
            q.curve(to: CGPoint(x: x, y: y + size * 0.2), controlPoint1: CGPoint(x: x - size * 0.4, y: y - size * 0.4), controlPoint2: CGPoint(x: x, y: y - size * 0.1))
            q.curve(to: CGPoint(x: x + size * 0.7, y: y), controlPoint1: CGPoint(x: x, y: y - size * 0.1), controlPoint2: CGPoint(x: x + size * 0.4, y: y - size * 0.4))
            q.curve(to: CGPoint(x: x, y: y + size), controlPoint1: CGPoint(x: x + size, y: y + size * 0.1), controlPoint2: CGPoint(x: x + size, y: y + size * 0.4)); q.close()
        }
        fill(p, color)
    }

    private static func sparkle(x: CGFloat, y: CGFloat, size: CGFloat, color: NSColor) {
        let p = shape { q in
            q.move(to: CGPoint(x: x, y: y - size)); q.line(to: CGPoint(x: x + size * 0.3, y: y - size * 0.3)); q.line(to: CGPoint(x: x + size, y: y)); q.line(to: CGPoint(x: x + size * 0.3, y: y + size * 0.3)); q.line(to: CGPoint(x: x, y: y + size)); q.line(to: CGPoint(x: x - size * 0.3, y: y + size * 0.3)); q.line(to: CGPoint(x: x - size, y: y)); q.line(to: CGPoint(x: x - size * 0.3, y: y - size * 0.3)); q.close()
        }
        fill(p, color)
    }

    private static func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255,
                green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }

    private static func shape(_ body: (NSBezierPath) -> Void) -> NSBezierPath {
        let path = NSBezierPath(); path.lineJoinStyle = .round; path.lineCapStyle = .round; body(path); return path
    }

    private static func fill(_ path: NSBezierPath, _ color: NSColor, outline: NSColor? = nil, line: CGFloat = 2) {
        color.setFill(); path.fill()
        if let outline { sketchOutline(path, color: outline, width: line) }
    }

    private static func rounded(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> NSBezierPath {
        NSBezierPath(roundedRect: CGRect(x: x, y: y, width: width, height: height), xRadius: radius, yRadius: radius)
    }

    private static func pill(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, radius: CGFloat, fill color: NSColor, outline: NSColor?, line: CGFloat = 2) {
        fill(rounded(x, y, w, h, radius), color, outline: outline, line: line)
    }

    private static func ellipse(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, color: NSColor, outline: NSColor? = nil, line: CGFloat = 2) {
        fill(NSBezierPath(ovalIn: CGRect(x: x, y: y, width: w, height: h)), color, outline: outline, line: line)
    }

    private static func stroke(_ points: [(CGFloat, CGFloat)], _ color: NSColor, width: CGFloat) {
        guard let first = points.first else { return }
        let p = NSBezierPath(); p.move(to: CGPoint(x: first.0, y: first.1))
        for point in points.dropFirst() { p.line(to: CGPoint(x: point.0, y: point.1)) }
        p.lineWidth = width; p.lineCapStyle = .round; p.lineJoinStyle = .round; color.setStroke(); p.stroke()
    }

    private static func gradient(_ path: NSBezierPath, top: NSColor, bottom: NSColor, outline: NSColor) {
        // Deliberately flat fills: these pets look scribbled in a notebook.
        let flat = top.blended(withFraction: 0.30, of: bottom) ?? top
        flat.setFill(); path.fill()
        sketchOutline(path, color: outline, width: 2.1)
    }

    private static func sketchOutline(_ path: NSBezierPath, color: NSColor, width: CGFloat) {
        let pencil = color.blended(withFraction: 0.28, of: Self.color(0x332F37)) ?? color
        let rough = NSBezierPath()
        let originalFlatness = path.flatness
        path.flatness = 0.8
        let flat = path.flattened
        path.flatness = originalFlatness
        var points = [NSPoint](repeating: .zero, count: 3)
        for index in 0..<flat.elementCount {
            let element = points.withUnsafeMutableBufferPointer { buffer in
                flat.element(at: index, associatedPoints: buffer.baseAddress!)
            }
            let point = points[0]
            // Fixed, tiny geometric imperfections give each line a pencil wobble.
            let phase = Double(index) * 1.83 + Double(path.bounds.minX) * 0.027
            let wobble = min(0.78, width * 0.40)
            let uneven = CGPoint(x: point.x + CGFloat(sin(phase)) * wobble,
                                 y: point.y + CGFloat(cos(phase * 1.31)) * wobble)
            switch element {
            case .moveTo: rough.move(to: uneven)
            case .lineTo: rough.line(to: uneven)
            case .closePath: rough.close()
            default: break // The flattened path contains only moves, lines and closes.
            }
        }
        rough.lineWidth = width * 1.1
        rough.lineJoinStyle = .round; rough.lineCapStyle = .round
        pencil.setStroke(); rough.stroke()
        // A fixed offset pass creates hand-drawn wobble without frame-to-frame flicker.
        guard let second = path.copy() as? NSBezierPath else { return }
        let bounds = path.bounds
        var transform = AffineTransform(translationByX: bounds.midX + 0.85, byY: bounds.midY - 0.65)
        transform.scale(x: 1.012, y: 0.984)
        transform.translate(x: -bounds.midX, y: -bounds.midY)
        second.transform(using: transform)
        second.lineWidth = max(0.65, width * 0.39)
        pencil.withAlphaComponent(0.51).setStroke(); second.stroke()
    }

    private static func mirror(offsetY: CGFloat = 0, _ draw: () -> Void) {
        NSGraphicsContext.saveGraphicsState()
        let t = NSAffineTransform(); t.translateX(by: 240, yBy: offsetY); t.scaleX(by: -1, yBy: 1); t.concat()
        draw(); NSGraphicsContext.restoreGraphicsState()
    }
}
