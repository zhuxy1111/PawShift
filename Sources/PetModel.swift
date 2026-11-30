import Foundation

enum Species: String, Codable {
    case cat, dog
}

struct PetID: RawRepresentable, Hashable, Codable, CaseIterable {
    let rawValue: String
    static let whiteCat = PetID("whiteCat")
    static let brownCat = PetID("brownCat")
    static let blackCat = PetID("blackCat")
    static let golden = PetID("golden")
    static let samoyed = PetID("samoyed")
    static let collie = PetID("collie")
    static let allCases = [whiteCat, brownCat, blackCat, golden, samoyed, collie]

    private init(_ raw: String) { rawValue = raw }

    init?(rawValue: String) {
        let parts = rawValue.split(separator: "-", maxSplits: 1)
        if !Self.allCases.contains(where: { $0.rawValue == rawValue }) {
            guard parts.count == 2, Species(rawValue: String(parts[0])) != nil,
                  let uuid = UUID(uuidString: String(parts[1])), uuid.uuidString.lowercased() == parts[1]
            else { return nil }
        }
        self.rawValue = rawValue
    }

    init(customSpecies species: Species, uuid: UUID = UUID()) {
        rawValue = species.rawValue + "-" + uuid.uuidString.lowercased()
    }

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        let raw = try value.decode(String.self)
        guard let id = PetID(rawValue: raw) else {
            throw DecodingError.dataCorruptedError(in: value, debugDescription: "Invalid pet ID")
        }
        self = id
    }
    func encode(to encoder: Encoder) throws {
        var value = encoder.singleValueContainer()
        try value.encode(rawValue)
    }

    var isCustom: Bool { rawValue.contains("-") }
    var species: Species {
        switch self {
        case .whiteCat, .brownCat, .blackCat: return .cat
        default: return rawValue.hasPrefix("cat-") ? .cat : .dog
        }
    }
    var artworkID: String {
        isCustom ? (species == .cat ? Self.whiteCat.rawValue : Self.golden.rawValue) : rawValue
    }

    var name: String {
        switch self {
        case .whiteCat: return "Mochi"
        case .brownCat: return "Cocoa"
        case .blackCat: return "Sesame"
        case .golden: return "Sunny"
        case .samoyed: return "Snowball"
        case .collie: return "Oreo"
        default: return species == .cat ? "Custom cat" : "Custom dog"
        }
    }

    var subtitle: String {
        switch self {
        case .whiteCat: return "White cat"
        case .brownCat: return "Brown cat"
        case .blackCat: return "Black cat"
        case .golden: return "Golden retriever"
        case .samoyed: return "Samoyed"
        case .collie: return "Border collie"
        default: return species == .cat ? "Custom cat" : "Custom dog"
        }
    }
}

struct Transition: Codable, Equatable {
    enum Kind: String, Codable {
        case sameSpecies, crossSpecies
    }

    let from: PetID
    let to: PetID
    let startedAt: Date
    let kind: Kind
    private(set) var injuryApplied = false

    var duration: TimeInterval { 5 }
    var impactOffset: TimeInterval { 2 }
    var impactAt: Date { startedAt.addingTimeInterval(impactOffset) }
    var catID: PetID? { kind == .crossSpecies ? (from.species == .cat ? from : to) : nil }
    var dogID: PetID? { kind == .crossSpecies ? (from.species == .dog ? from : to) : nil }

    func elapsed(at date: Date) -> TimeInterval {
        max(0, date.timeIntervalSince(startedAt))
    }

    func progress(at date: Date) -> Double {
        min(1, elapsed(at: date) / duration)
    }

    mutating func markInjuryApplied() {
        injuryApplied = true
    }
}

enum SwitchResult {
    case started(Transition)
    case busy
    case recovering(TimeInterval)
    case alreadyActive
}

/// Wall-clock deadlines survive app restarts and time spent asleep or closed.
/// All mutations belong on the application's main thread.
/// With a stateURL, the portable file is the only source of state. Keep its drive
/// connected while the app runs so mutations can be written atomically.
final class PetStore {
    static let recoveryDuration: TimeInterval = 3 * 60 * 60
    static let careReduction: TimeInterval = 5 * 60
    static let maximumAffinity = 100
    static let affinityPerPat = 5
    static let storageKey = "PawShift.state.v1"

    private struct SavedState: Codable {
        var currentID: PetID
        var recoveryDates: [PetID: Date]
        var transition: Transition?
        var autoReturn: Bool
        var pendingAutoReturnID: PetID?
        var affinityPoints: [String: Int]?
        var wornAccessories: [String: String]?
    }

    private let defaults: UserDefaults
    private let stateURL: URL?
    private let isAvailable: (PetID) -> Bool
    private var automaticReturn = false
    private var pendingAutoReturnID: PetID?
    private var affinityPoints: [String: Int] = [:]
    private var wornAccessories: [String: String] = [:]
    private(set) var currentID: PetID = .whiteCat
    private(set) var recoveryDates: [PetID: Date] = [:]
    private(set) var transition: Transition?
    private(set) var persistenceError: String?
    private(set) var rosterNotice: String?

    var autoReturn: Bool {
        get { automaticReturn }
        set {
            guard automaticReturn != newValue else { return }
            automaticReturn = newValue
            // If enabled partway through a rest, return the most recently hurt cat.
            pendingAutoReturnID = newValue
                ? recoveryDates.filter { isAvailable($0.key) }.max(by: { $0.value < $1.value })?.key : nil
            save()
        }
    }

    init(defaults: UserDefaults = .standard, now: Date = Date(), stateURL: URL? = nil,
         isAvailable: @escaping (PetID) -> Bool = { _ in true }) {
        self.defaults = defaults
        self.stateURL = stateURL
        self.isAvailable = isAvailable
        let data: Data?
        if let stateURL {
            do {
                data = try Data(contentsOf: stateURL)
            } catch {
                data = nil
                let failure = error as NSError
                // A new portable installation has no data file yet.
                if failure.domain != NSCocoaErrorDomain || failure.code != NSFileReadNoSuchFileError {
                    persistenceError = "Portable pet data could not be read. Keep the drive connected and accessible."
                }
            }
        } else {
            data = defaults.data(forKey: Self.storageKey)
        }
        if let data {
            do {
                let saved = try JSONDecoder().decode(SavedState.self, from: data)
                currentID = saved.currentID
                recoveryDates = saved.recoveryDates.filter { $0.key.species == .cat }
                transition = saved.transition
                automaticReturn = saved.autoReturn
                pendingAutoReturnID = saved.pendingAutoReturnID
                affinityPoints = (saved.affinityPoints ?? [:]).mapValues { min(Self.maximumAffinity, max(0, $0)) }
                wornAccessories = saved.wornAccessories ?? [:]
            } catch {
                if stateURL != nil {
                    persistenceError = "Portable pet data is invalid. Starting with the default pet."
                }
            }
        }
        // A copied or damaged drive can have state for a pet whose artwork is missing.
        // End that handover before replaying it, keeping earned points and clothing.
        var adjustedRoster = false
        if let handover = transition, !isAvailable(handover.from) || !isAvailable(handover.to) {
            currentID = isAvailable(handover.to) ? handover.to : handover.from
            transition = nil
            adjustedRoster = true
        }
        if !isAvailable(currentID) {
            currentID = .whiteCat
            adjustedRoster = true
        }
        if let returning = pendingAutoReturnID, !isAvailable(returning) {
            pendingAutoReturnID = nil
            adjustedRoster = true
        }
        if adjustedRoster { rosterNotice = "A saved companion could not be found. Check its folder in Data/CustomPets." }
        // Missed impacts use their original time, so offline time counts towards healing.
        if advance(now: now) || adjustedRoster { save() }
    }

    func remainingRecovery(for id: PetID, now: Date = Date()) -> TimeInterval {
        guard let deadline = recoveryDates[id] else { return 0 }
        return max(0, deadline.timeIntervalSince(now))
    }

    func affinity(for id: PetID) -> Int { affinityPoints[id.rawValue] ?? 0 }

    func accessory(for id: PetID) -> PetAccessory {
        guard affinity(for: id) == Self.maximumAffinity, let value = wornAccessories[id.rawValue]
        else { return .none }
        return PetAccessory(rawValue: value) ?? .none
    }

    func setAccessory(_ accessory: PetAccessory, for id: PetID) {
        guard affinity(for: id) == Self.maximumAffinity, self.accessory(for: id) != accessory else { return }
        wornAccessories[id.rawValue] = accessory.rawValue
        save()
    }

    @discardableResult
    func requestSwitch(to id: PetID, now: Date = Date()) -> SwitchResult {
        var changed = advance(now: now)
        defer { if changed { save() } }
        guard transition == nil else { return .busy }
        // A resting cat can return immediately; its bandage stays until its deadline.
        guard id != currentID else { return .alreadyActive }
        let next = Transition(from: currentID, to: id, startedAt: now,
                              kind: currentID.species == id.species ? .sameSpecies : .crossSpecies)
        transition = next
        changed = true
        return .started(next)
    }

    /// A user pat earns affinity and can shorten an existing injury. The return
    /// value reports healing only, so a healthy pet never shows recovery feedback.
    @discardableResult
    func pat(_ id: PetID, now: Date = Date(), canShortenRecovery: Bool = true) -> Bool {
        var changed = advance(now: now)
        defer { if changed { save() } }
        if affinity(for: id) < Self.maximumAffinity {
            affinityPoints[id.rawValue] = min(Self.maximumAffinity, affinity(for: id) + Self.affinityPerPat)
            changed = true
        }
        guard canShortenRecovery, let deadline = recoveryDates[id], deadline > now else { return false }
        let reduced = deadline.addingTimeInterval(-Self.careReduction)
        if reduced <= now { recoveryDates.removeValue(forKey: id) }
        else { recoveryDates[id] = reduced }
        changed = true
        _ = returnIfReady(now: now)
        return true
    }

    /// Returns true only when model state changed; animation frames do not write storage.
    @discardableResult
    func update(now: Date = Date()) -> Bool {
        let changed = advance(now: now)
        if changed { save() }
        return changed
    }

    /// Process overdue events without saving, so one public operation writes once.
    private func advance(now: Date) -> Bool {
        var changed = false
        if var active = transition {
            let elapsed = active.elapsed(at: now)
            if active.kind == .crossSpecies, !active.injuryApplied,
               elapsed >= active.impactOffset, let cat = active.catID, let dog = active.dogID {
                if let deadline = recoveryDates[cat], deadline > active.impactAt {
                    recoveryDates[cat] = deadline.addingTimeInterval(-Self.careReduction)
                } else {
                    recoveryDates[cat] = active.impactAt.addingTimeInterval(Self.recoveryDuration)
                }
                currentID = dog
                if automaticReturn { pendingAutoReturnID = cat }
                active.markInjuryApplied()
                transition = active
                changed = true
            }
            if elapsed >= active.duration {
                currentID = active.to
                transition = nil
                changed = true
            }
        }

        let expired = recoveryDates.filter { $0.value <= now }.map(\.key)
        for id in expired {
            recoveryDates.removeValue(forKey: id)
            changed = true
        }

        if returnIfReady(now: now) { changed = true }
        return changed
    }

    private func returnIfReady(now: Date) -> Bool {
        if automaticReturn, transition == nil, let returning = pendingAutoReturnID,
           remainingRecovery(for: returning, now: now) == 0 {
            // This is a recovery return, not another requested species switch.
            currentID = returning
            pendingAutoReturnID = nil
            return true
        }
        return false
    }

    private func save() {
        let state = SavedState(currentID: currentID, recoveryDates: recoveryDates,
                               transition: transition, autoReturn: automaticReturn,
                               pendingAutoReturnID: pendingAutoReturnID,
                               affinityPoints: affinityPoints, wornAccessories: wornAccessories)
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(state)
            if let stateURL {
                try FileManager.default.createDirectory(at: stateURL.deletingLastPathComponent(),
                                                        withIntermediateDirectories: true)
                try data.write(to: stateURL, options: .atomic)
            } else {
                defaults.set(data, forKey: Self.storageKey)
            }
            persistenceError = nil
        } catch {
            persistenceError = stateURL == nil
                ? "Pet data could not be saved. Changes will remain available only for this session."
                : "Portable pet data could not be saved. Keep the drive connected and writable. Changes remain available for this session."
        }
    }
}
