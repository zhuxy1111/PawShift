import AppKit

/// Each custom companion is a portable folder shared by the Mac and Windows editions.
final class CustomPetLibrary {
    struct Record: Codable {
        let id: PetID
        let name: String
        let species: Species
    }

    private let directory: URL
    private let files = FileManager.default
    private var names: [PetID: String] = [:]
    private var images: [PetID: NSImage] = [:]
    private(set) var loadError: String?

    var pets: [PetID] {
        names.keys.sorted {
            let order = name(for: $0).localizedStandardCompare(name(for: $1))
            return order == .orderedSame ? $0.rawValue < $1.rawValue : order == .orderedAscending
        }
    }
    func name(for id: PetID) -> String { names[id] ?? id.name }
    func image(for id: PetID) -> NSImage? { images[id] }

    init(dataDirectory: URL) {
        directory = dataDirectory.appendingPathComponent("CustomPets", isDirectory: true)
        if files.fileExists(atPath: directory.path) {
            do {
                let folders = try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil,
                                                          options: .skipsHiddenFiles)
                for folder in folders {
                    guard let id = PetID(rawValue: folder.lastPathComponent), id.isCustom else { continue }
                    do {
                        let data = try Data(contentsOf: folder.appendingPathComponent("pet.json"))
                        let record = try JSONDecoder().decode(Record.self, from: data)
                        guard record.id == id, record.species == id.species,
                              !record.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                              let image = NSImage(contentsOf: folder.appendingPathComponent("portrait.png"))
                        else { throw LibraryError.invalidRecord }
                        names[id] = record.name
                        images[id] = image
                    } catch { loadError = "A custom pet could not be opened. Check its portrait.png and pet.json files." }
                }
            } catch { loadError = "Custom pets could not be read. Check that the drive is connected." }
        }
        // Deterministic IDs let both platforms migrate a v1.2 photo just once.
        let legacy = dataDirectory.appendingPathComponent("Portraits", isDirectory: true)
        for (index, original) in PetID.allCases.enumerated() {
            let oldPhoto = legacy.appendingPathComponent(original.rawValue + ".png")
            guard files.fileExists(atPath: oldPhoto.path) else { continue }
            let serial = String(format: "00000000-0000-4000-8000-%012d", index + 1)
            let id = PetID(customSpecies: original.species, uuid: UUID(uuidString: serial)!)
            guard names[id] == nil else { continue }
            do { try write(id: id, name: original.name + " Junior", source: oldPhoto) }
            catch { loadError = "An earlier pet photo could not be converted. Its original file is still available." }
        }
    }

    enum LibraryError: LocalizedError {
        case emptyName, invalidRecord
        var errorDescription: String? {
            switch self {
            case .emptyName: return "Enter a name for your pet."
            case .invalidRecord: return "The saved pet could not be read."
            }
        }
    }

    func create(name: String, species: Species, source: URL) throws -> PetID {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw LibraryError.emptyName }
        let id = PetID(customSpecies: species)
        try write(id: id, name: trimmed, source: source)
        return id
    }

    private func write(id: PetID, name: String, source: URL) throws {
        let stage = directory.appendingPathComponent(".creating-" + UUID().uuidString, isDirectory: true)
        let destination = directory.appendingPathComponent(id.rawValue, isDirectory: true)
        try files.createDirectory(at: stage, withIntermediateDirectories: true)
        defer { if files.fileExists(atPath: stage.path) { try? files.removeItem(at: stage) } }
        let image = try PetPortraitLibrary.normalizePhoto(from: source, to: stage.appendingPathComponent("portrait.png"))
        let record = Record(id: id, name: name, species: id.species)
        try JSONEncoder().encode(record).write(to: stage.appendingPathComponent("pet.json"), options: .atomic)
        try files.moveItem(at: stage, to: destination)
        images[id] = image
        names[id] = name
    }
}
