import AppKit

/// A small palette, closed pencil shapes and silhouette measurements. No image pixels reach the renderer.
final class GeneratedPetDesign {
    struct Tone {
        let r: CGFloat, g: CGFloat, b: CGFloat
        var lightness: CGFloat { 0.30*r + 0.59*g + 0.11*b }
        func gap(_ other: Tone) -> CGFloat {
            let dr = r-other.r, dg = g-other.g, db = b-other.b
            return 0.30*dr*dr + 0.53*dg*dg + 0.17*db*db
        }
        var ink: NSColor {
            NSColor(srgbRed: 0.917*r + 0.06, green: 0.908*g + 0.054, blue: 0.90*b + 0.063, alpha: 1)
        }
        static func mean(_ items: [Tone]) -> Tone {
            let n = CGFloat(items.count)
            return Tone(r: items.reduce(0) { $0+$1.r } / n,
                        g: items.reduce(0) { $0+$1.g } / n,
                        b: items.reduce(0) { $0+$1.b } / n)
        }
    }

    struct Ears {
        let height: CGFloat, tilt: CGFloat, pointed: Bool
    }

    struct Patch {
        let color: NSColor
        let shape: NSBezierPath  // In the unit square, top-left origin
    }

    let fur, leftEar, rightEar, muzzle, leftPaw, rightPaw, tail: NSColor
    let iris: NSColor?
    let foreheadWidth, jawWidth, faceHeight: CGFloat
    let ears: [Ears]
    let patches: [Patch]

    private static let cache: NSMapTable<NSImage, GeneratedPetDesign> = .weakToStrongObjects()
    static func forImage(_ image: NSImage) -> GeneratedPetDesign? {
        if let value = cache.object(forKey: image) { return value }
        guard let value = GeneratedPetDesign(image: image) else { return nil }
        cache.setObject(value, forKey: image)
        return value
    }

    private struct Raster {
        static let width = 75, height = 60
        let pixels: [UInt8]

        init?(_ input: NSImage) {
            var rect = CGRect(origin: .zero, size: input.size)
            guard let source = input.cgImage(forProposedRect: &rect, context: nil, hints: nil),
                  let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let canvas = CGContext(data: nil, width: Self.width, height: Self.height,
                                         bitsPerComponent: 8, bytesPerRow: Self.width * 4, space: space,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
                  let data = canvas.data else { return nil }
            canvas.interpolationQuality = .high
            canvas.draw(source, in: CGRect(x: 0, y: 0, width: Self.width, height: Self.height))
            pixels = Array(UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self),
                                               count: Self.width * Self.height * 4))
        }

        func color(_ x: Int, _ y: Int) -> Tone? {
            let index = 4 * (y * Self.width + x)
            let alpha = CGFloat(pixels[index+3])
            guard alpha > 115 else { return nil }
            return Tone(r: CGFloat(pixels[index])/alpha, g: CGFloat(pixels[index+1])/alpha,
                        b: CGFloat(pixels[index+2])/alpha)
        }

        func sample(x: CGFloat, y: CGFloat, radius: Int, mask: [Bool]?) -> Tone? {
            let cx = min(Self.width-1,max(0,Int(x))), cy = min(Self.height-1,max(0,Int(y)))
            var values = [Tone]()
            for j in max(0,cy-radius)...min(Self.height-1,cy+radius) {
                for i in max(0,cx-radius)...min(Self.width-1,cx+radius) {
                    if mask?[j*Self.width+i] == false { continue }
                    if let tone = color(i,j) { values.append(tone) }
                }
            }
            guard !values.isEmpty else { return nil }
            // Median brightness from the local neighborhood suppresses whiskers and single-pixel glare.
            values.sort { $0.lightness < $1.lightness }
            let trim = values.count / 4
            return Tone.mean(Array(values[trim..<(values.count - trim)]))
        }
    }

    private struct Subject {
        let mask: [Bool]?, box: CGRect
        let foreheadWidth, jawWidth, faceHeight: CGFloat
        let ears: [Ears]
        static let fallback = Subject(mask:nil, box:CGRect(x:10,y:8,width:55,height:46),
            foreheadWidth:1, jawWidth:1, faceHeight:1,
            ears:[Ears(height:1,tilt:0,pointed:false),Ears(height:1,tilt:0,pointed:false)])
    }

    private static func subject(_ raster: Raster) -> Subject {
        let w = Raster.width, h = Raster.height
        let corners = [(2,2),(w-3,2),(2,h-3),(w-3,h-3)].compactMap {
            raster.sample(x: CGFloat($0.0), y: CGFloat($0.1), radius: 2, mask: nil)
        }
        // Diverse corner colors give unreliable edges; use the central face region instead.
        if corners.count > 1 {
            let center = Tone.mean(corners)
            if corners.map({ $0.gap(center) }).max()! > 0.08 { return .fallback }
        }
        var foreground = [Bool](repeating: false, count: w*h)
        for y in 0..<h { for x in 0..<w {
            if let t = raster.color(x,y) {
                foreground[y*w+x] = corners.allSatisfy { $0.gap(t) > 0.017 }
            }
        }}
        var best = [Int](), bestScore = 0
        var seen = [Bool](repeating: false, count:w*h)
        for start in foreground.indices where foreground[start] && !seen[start] {
            var queue = [start], i = 0, central = 0
            seen[start] = true
            while i < queue.count {
                let pos = queue[i], x = pos % w, y = pos / w
                i += 1
                if abs(x - w/2) <= w/5 && abs(y-h/2) <= h/5 { central += 1 }
                for (dx,dy) in [(-1,0),(1,0),(0,-1),(0,1)] {
                    let nx = x+dx, ny = y+dy
                    guard nx>=0,nx<w,ny>=0,ny<h else { continue }
                    let next = ny*w+nx
                    if foreground[next] && !seen[next] { seen[next] = true; queue.append(next) }
                }
            }
            let score = central * 8 + min(80,queue.count)
            if score > bestScore { bestScore = score; best = queue }
        }
        guard best.count > w*h/8, best.count < w*h*9/10, bestScore > 1100 else { return .fallback }
        var mask = [Bool](repeating:false, count:w*h)
        var minX = w, maxX = 0, minY = h, maxY = 0
        for pos in best {
            mask[pos] = true
            minX = min(minX,pos%w); maxX = max(maxX,pos%w)
            minY = min(minY,pos/w); maxY = max(maxY,pos/w)
        }
        let box = CGRect(x:minX,y:minY,width:maxX-minX+1,height:maxY-minY+1)
        guard box.width >= 24, box.height >= 22 else { return .fallback }
        func span(at f: CGFloat) -> CGFloat {
            let y = min(maxY, minY+Int(box.height*f))
            let xs = (minX...maxX).filter { mask[y*w+$0] }
            return CGFloat((xs.last ?? maxX)-(xs.first ?? minX)+1)/box.width
        }
        func upperEdge(_ lower: CGFloat,_ upper: CGFloat) -> CGPoint {
            let first = minX+Int(lower*(box.width-1)), last = minX+Int(upper*(box.width-1))
            for y in minY...maxY {
                let xs = (first...last).filter { mask[y*w+$0] }
                if !xs.isEmpty { return CGPoint(x: CGFloat(xs.reduce(0,+))/CGFloat(xs.count), y: CGFloat(y)) }
            }
            return CGPoint(x: box.midX, y: box.midY)
        }
        let crown = upperEdge(0.43,0.57)
        let tips = [upperEdge(0.04,0.34),upperEdge(0.66,0.96)]
        let ears = tips.enumerated().map { i,tip -> Ears in
            let rise = (crown.y-tip.y)/box.height
            let spread = abs(tip.x-box.midX)/box.width
            let angle = (spread-0.32)*67 + max(-0.2,min(0.25,rise))*22
            return Ears(height:bounded(1.00+rise*1.4,0.72,1.34),tilt:(i==0 ? -angle:angle),pointed:rise>0.055)
        }
        let brow = (span(at:0.32)+span(at:0.43))/2
        let chin = (span(at:0.72)+span(at:0.84))/2
        return Subject(mask:mask,box:box,
                       foreheadWidth:bounded(0.77+0.27*brow,0.88,1.08),
                       jawWidth:bounded(0.62+0.47*chin,0.76,1.11),
                       faceHeight:bounded(0.77+0.27*box.height/box.width,0.88,1.15),ears:ears)
    }

    private static func bounded(_ a: CGFloat,_ lower: CGFloat,_ upper: CGFloat) -> CGFloat {
        min(upper,max(lower,a))
    }

    private static let columns = 8, rows = 7

    private init?(image: NSImage) {
        guard let raster = Raster(image) else { return nil }
        let subject = Self.subject(raster)
        ears = subject.ears; jawWidth = subject.jawWidth; faceHeight = subject.faceHeight
        foreheadWidth = subject.foreheadWidth
        let box = subject.box, mask = subject.mask
        let c = Self.columns, r = Self.rows
        let fallback = raster.sample(x:box.midX,y:box.midY,radius:6,mask:mask)
            ?? Tone(r:0.62,g:0.53,b:0.45)
        func sample(_ x:CGFloat,_ y:CGFloat) -> Tone {
            let sx=box.minX+x*box.width, sy=box.minY+y*box.height
            if let tone=raster.sample(x:sx,y:sy,radius:2,mask:mask) { return tone }
            return raster.sample(x:(sx+box.midX)/2,y:(sy+box.midY)/2,radius:2,mask:mask) ?? fallback
        }
        var samples = [Tone]()
        for j in 0..<r { for i in 0..<c {
            // The lower central oval captures muzzle, eye patches and blaze, avoiding ears and background.
            let y = (CGFloat(j)+0.5)/CGFloat(r), x = (CGFloat(i)+0.5)/CGFloat(c)-0.5
            let span = 0.83 - 0.18*pow(abs(2*y-1),2)
            samples.append(sample(0.5+x*span,0.21+0.68*y))
        }}
        var centers = [Tone.mean(samples)]
        for _ in 0..<4 {
            // Seed each additional cluster using a real color with nearby support.
            let candidate = samples.max { a,b in
                func score(_ t:Tone) -> CGFloat {
                    let dist = centers.map { $0.gap(t) }.min()!
                    let neighbors = samples.filter { $0.gap(t)<0.012 }.count
                    return dist * CGFloat(min(6,neighbors))
                }
                return score(a)<score(b)
            }!
            if centers.contains(where:{ $0.gap(candidate)<0.011 }) { break }
            centers.append(candidate)
            for _ in 0..<4 {
                let clusters = Dictionary(grouping:samples) { Self.nearest($0,centers) }
                centers = centers.indices.map { clusters[$0].map(Tone.mean) ?? centers[$0] }
            }
        }
        let labels = samples.map { Self.nearest($0,centers) }
        let counts = labels.reduce(into:Array(repeating:0,count:centers.count)) { $0[$1] += 1 }
        let base = counts.indices.max { counts[$0]<counts[$1] }!
        fur = centers[base].ink
        func detail(_ x:CGFloat,_ y:CGFloat) -> NSColor { sample(x,y).ink }
        leftEar=detail(0.23,0.20); rightEar=detail(0.77,0.20); muzzle=detail(0.49,0.77)
        leftPaw=detail(0.30,0.79); rightPaw=detail(0.705,0.79)
        tail=detail(0.76,0.54)
        var eyeColors = [Tone]()
        for x: CGFloat in [0.28,0.32,0.36,0.64,0.68,0.72] {
            for y: CGFloat in [0.38,0.43,0.48] {
                let t = sample(x,y)
                if t.lightness > 0.16 && t.lightness < 0.78 && t.g > t.b*1.18 && t.g > t.r*0.91 {
                    eyeColors.append(t)
                }
            }
        }
        iris = eyeColors.isEmpty ? nil : Tone.mean(eyeColors).ink
        var motifs = Self.patchContours(labels:labels,centers:centers,base:base)
        // Retain local tabby strokes too narrow to become a full patch. Contrast with both
        // neighbors distinguishes small markings from a broad lighting gradient.
        func fine(_ x:CGFloat,_ y:CGFloat) -> Tone {
            raster.sample(x:box.minX+x*box.width,y:box.minY+y*box.height,radius:1,mask:mask) ?? sample(x,y)
        }
        typealias Ridge = (x:CGFloat,y:CGFloat,strength:CGFloat,vertical:Bool)
        var ridges = [Ridge]()
        for vertical in [true,false] {
            let xs: [CGFloat] = vertical ? (0...16).map { 0.21+0.035*CGFloat($0) } : [0.18,0.23,0.77,0.82]
            let ys: [CGFloat] = vertical ? [0.18,0.23,0.28,0.33] : [0.54,0.59,0.64,0.69,0.74]
            for x in xs { for y in ys {
                let mid=fine(x,y), delta:CGFloat=0.045
                let a=fine(x-(vertical ? delta:0),y-(vertical ? 0:delta))
                let b=fine(x+(vertical ? delta:0),y+(vertical ? 0:delta))
                let contrast=(a.lightness+b.lightness)/2-mid.lightness
                if contrast>0.045 && min(a.lightness,b.lightness)>mid.lightness+0.015 {
                    ridges.append((x,y,contrast,vertical))
                }
            }}
        }
        var kept = [Ridge]()
        for ridge in ridges.sorted(by:{ $0.strength>$1.strength }) {
            let (x,y,contrast,vertical)=ridge
            if kept.contains(where:{ abs($0.x-x)<(vertical ? 0.095:0.14) && abs($0.y-y)<(vertical ? 0.20:0.09) }) { continue }
            if kept.filter({$0.vertical==vertical}).count >= (vertical ? 5:4) { continue }
            kept.append(ridge)
            // Search a little farther down the fur for the same dark ridge, retaining its slant.
            let offsets:[CGFloat] = [-0.06,-0.03,0,0.03,0.06]
            let track=offsets.min { fine(x+$0,y+0.075).lightness < fine(x+$1,y+0.075).lightness } ?? 0
            let nx=0.5+(x-0.5)/0.82, ny=vertical ? max(-0.02,(y-0.22)*0.5) : (y-0.21)/0.68
            let dx=vertical ? track*0.92+(0.5-nx)*0.12 : (0.5-nx)*0.31
            let dy=vertical ? min(0.16,0.08+contrast*0.26) : -0.042
            let line=NSBezierPath()
            line.move(to:CGPoint(x:nx,y:ny))
            line.curve(to:CGPoint(x:nx+dx,y:ny+dy),
                       controlPoint1:CGPoint(x:nx+(vertical ? 0.024:0.06*dx),y:ny+0.24*dy),
                       controlPoint2:CGPoint(x:nx+0.69*dx+(vertical ? 0.014:0),y:ny+0.83*dy+0.013))
            line.curve(to:CGPoint(x:nx,y:ny),
                       controlPoint1:CGPoint(x:nx+0.48*dx-0.013,y:ny+0.92*dy-0.011),
                       controlPoint2:CGPoint(x:nx-0.01,y:ny+0.22*dy-0.009))
            line.close()
            let mark = fine(x,y).ink
            let softened = mark.blended(withFraction:0.13,of:centers[base].ink) ?? mark
            motifs.append(Patch(color:softened,shape:line))
        }
        patches = motifs
    }

    private static func nearest(_ tone:Tone,_ palette:[Tone]) -> Int {
        palette.indices.min { palette[$0].gap(tone)<palette[$1].gap(tone) }!
    }

    /// Trace the boundaries between coat colors, then round grid corners into connected ink shapes.
    private static func patchContours(labels:[Int],centers:[Tone],base:Int) -> [Patch] {
        let w=columns, h=rows, stride=w+1
        var result=[Patch]()
        for shade in centers.indices where shade != base {
            let path=NSBezierPath(); path.windingRule = .evenOdd
            var edges=[Int:[Int]]()
            func edge(_ from:Int,_ to:Int) { edges[from,default:[]].append(to) }
            for y in 0..<h { for x in 0..<w where labels[y*w+x]==shade {
                let p=y*stride+x
                if y==0 || labels[(y-1)*w+x] != shade { edge(p,p+1) }
                if x==w-1 || labels[y*w+x+1] != shade { edge(p+1,p+1+stride) }
                if y==h-1 || labels[(y+1)*w+x] != shade { edge(p+1+stride,p+stride) }
                if x==0 || labels[y*w+x-1] != shade { edge(p+stride,p) }
            }}
            while let first=edges.keys.min() {
                var ring=[CGPoint](), pos=first
                repeat {
                    let gx=CGFloat(pos%stride), gy=CGFloat(pos/stride)
                    // Keep the outer boundary pinned. An irregular sampling lattice produces
                    // the same curved boundary for two adjoining patches, with no grid seams.
                    let x = (gx + (gx==0 || gx==CGFloat(w) ? 0 : 0.23*sin(gy*1.21 + gx*0.71)))/CGFloat(w)
                    let y = (gy + (gy==0 || gy==CGFloat(h) ? 0 : 0.25*cos(gx*1.17 - gy*0.88)))/CGFloat(h)
                    let point=CGPoint(x:x,y:y)
                    ring.append(point)
                    guard let next=edges[pos]?.popLast() else { break }
                    if edges[pos]?.isEmpty == true { edges.removeValue(forKey:pos) }
                    pos=next
                } while pos != first
                guard ring.count>=4 else { continue }
                // Relax the traced line across multiple sample cells. Pin the face edge so a
                // forehead blaze or cheek patch still reaches the outline after smoothing.
                if ring.count > 6 {
                    for _ in 0..<5 {
                        let old = ring
                        for i in ring.indices {
                            let prior = old[(i+old.count-1)%old.count], here = old[i], next = old[(i+1)%old.count]
                            let x = here.x==0 || here.x==1 ? here.x : 0.5*here.x+0.25*(prior.x+next.x)
                            let y = here.y==0 || here.y==1 ? here.y : 0.5*here.y+0.25*(prior.y+next.y)
                            ring[i] = CGPoint(x:x,y:y)
                        }
                    }
                }
                func midway(_ a:CGPoint,_ b:CGPoint)->CGPoint {
                    CGPoint(x:(a.x+b.x)/2,y:(a.y+b.y)/2)
                }
                path.move(to:midway(ring.last!,ring[0]))
                for i in ring.indices {
                    let corner=ring[i], next=midway(corner,ring[(i+1)%ring.count])
                    path.curve(to:next,controlPoint1:corner,controlPoint2:corner)
                }
                path.close()
            }
            result.append(Patch(color:centers[shade].ink,shape:path))
        }
        return result
    }
}
