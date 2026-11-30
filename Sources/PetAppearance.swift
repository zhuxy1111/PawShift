import AppKit
import ImageIO
import UniformTypeIdentifiers

enum PetAccessory: String, Codable, CaseIterable {
    case none, bow, tie
}

/// A normalized local copy travels with the portable installation. The source is never moved.
final class PetPortraitLibrary {
    private let directory: URL
    private var images: [PetID: NSImage] = [:]
    private var checked = Set<PetID>()

    init(directory: URL) { self.directory = directory }

    static func defaultDirectory() -> URL {
        let files = FileManager.default
        let folder = Bundle.main.bundleURL.deletingLastPathComponent()
        if files.fileExists(atPath: folder.appendingPathComponent(".pawshift-portable").path) {
            return folder.appendingPathComponent("Data/Portraits", isDirectory: true)
        }
        return files.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PawShift/Portraits", isDirectory: true)
    }

    private func file(for pet: PetID) -> URL {
        directory.appendingPathComponent(pet.rawValue + ".png")
    }

    func image(for pet: PetID) -> NSImage? {
        if checked.insert(pet).inserted { images[pet] = NSImage(contentsOf: file(for: pet)) }
        return images[pet]
    }

    enum PhotoError: LocalizedError {
        case unreadable, conversion
        var errorDescription: String? {
            switch self {
            case .unreadable: return "This photo could not be opened. Try a JPEG, PNG, or HEIC image."
            case .conversion: return "This photo could not be prepared for the pet."
            }
        }
    }

    @discardableResult
    func importPhoto(from source: URL, for pet: PetID) throws -> NSImage {
        let image = try Self.normalizePhoto(from: source, to: file(for: pet))
        images[pet] = image
        checked.insert(pet)
        return image
    }

    @discardableResult
    static func normalizePhoto(from source: URL, to destination: URL) throws -> NSImage {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1024
        ]
        guard let input = CGImageSourceCreateWithURL(source as CFURL, nil),
              let thumb = CGImageSourceCreateThumbnailAtIndex(input, 0, options as CFDictionary)
        else { throw PhotoError.unreadable }

        let width = 600, height = 480
        guard let rgb = CGColorSpace(name: CGColorSpace.sRGB),
              let canvas = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                     bytesPerRow: 0, space: rgb,
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw PhotoError.conversion }
        let scale = max(CGFloat(width) / CGFloat(thumb.width), CGFloat(height) / CGFloat(thumb.height))
        let size = CGSize(width: CGFloat(thumb.width) * scale, height: CGFloat(thumb.height) * scale)
        let target = CGRect(x: (CGFloat(width) - size.width) / 2, y: (CGFloat(height) - size.height) / 2,
                            width: size.width, height: size.height)
        canvas.interpolationQuality = .high
        canvas.draw(thumb, in: target)
        let data = NSMutableData()
        guard let cropped = canvas.makeImage(),
              let output = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else { throw PhotoError.conversion }
        CGImageDestinationAddImage(output, cropped, nil)
        guard CGImageDestinationFinalize(output) else { throw PhotoError.conversion }
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try (data as Data).write(to: destination, options: .atomic)
        return NSImage(cgImage: cropped, size: NSSize(width: width, height: height))
    }

    func removePhoto(for pet: PetID) throws {
        do { try FileManager.default.removeItem(at: file(for: pet)) }
        catch let error as CocoaError where error.code == .fileNoSuchFile { }
        images.removeValue(forKey: pet)
        checked.insert(pet)
    }
}
