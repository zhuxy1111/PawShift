import Foundation

var assertionCount = 0
func check(_ condition: @autoclosure () -> Bool, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
    assertionCount += 1
    guard condition() else {
        fputs("FAIL: \(message) [\(file):\(line)]\n", stderr)
        exit(1)
    }
}

let epoch = Date(timeIntervalSince1970: 1_800_000_000)
func time(_ offset: TimeInterval) -> Date { epoch.addingTimeInterval(offset) }
var suites: [String] = []
func freshStore() -> (PetStore, UserDefaults) {
    let suite = "PawShiftTests.\(UUID().uuidString)"
    suites.append(suite)
    let defaults = UserDefaults(suiteName: suite)!
    return (PetStore(defaults: defaults, now: epoch), defaults)
}
defer {
    for suite in suites { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
}

// Same-species handoff, blocked repeated selections and exact completion boundary.
do {
    let (store, _) = freshStore()
    check(store.currentID == .whiteCat, "Default cat")
    check(PetID.allCases.count == 6, "Exactly six pets")
    check(PetID.allCases.filter { $0.species == .cat }.count == 3, "Exactly three cats")
    if case .alreadyActive = store.requestSwitch(to: .whiteCat, now: epoch) {} else { check(false, "Current pet is not a switch") }
    if case .started(let value) = store.requestSwitch(to: .brownCat, now: epoch) {
        check(value.kind == .sameSpecies, "Cats greet cats")
    } else { check(false, "Handoff starts") }
    if case .busy = store.requestSwitch(to: .blackCat, now: time(1)) {} else { check(false, "No overlapping transitions") }
    check(!store.update(now: time(4.999)), "Animation frames do not write state")
    check(store.currentID == .whiteCat, "Outgoing cat remains current until complete")
    check(store.update(now: time(5)), "Complete at exact boundary")
    check(store.currentID == .brownCat && store.transition == nil, "Incoming cat takes over")
    check(store.recoveryDates.isEmpty, "Greeting does not injure")
}

// Cat -> dog: wound happens at impact, is saved once, and heals after exactly 3h.
do {
    let (store, defaults) = freshStore()
    store.requestSwitch(to: .golden, now: epoch)
    store.update(now: time(1.999))
    check(store.recoveryDates.isEmpty, "No injury before impact")
    store.update(now: time(2))
    check(store.currentID == .golden, "Dog owns the desk at impact")
    check(store.remainingRecovery(for: .whiteCat, now: time(2)) == 10_800, "Rest lasts exactly three hours")
    let deadline = store.recoveryDates[.whiteCat]
    store.update(now: time(3))
    check(store.recoveryDates[.whiteCat] == deadline, "Repeated frames do not reset deadline")
    let reopened = PetStore(defaults: defaults, now: time(4))
    check(reopened.currentID == .golden, "Injury/current pet survive restart")
    check(reopened.transition?.injuryApplied == true, "Impact is not applied twice on restart")
    reopened.update(now: time(5))
    reopened.update(now: time(10_801.999))
    check(reopened.recoveryDates[.whiteCat] != nil, "Still recovering just before deadline")
    reopened.update(now: time(10_802))
    check(reopened.recoveryDates[.whiteCat] == nil, "Heals at exact deadline")
    check(reopened.currentID == .golden, "Default recovery leaves current dog alone")
    check(reopened.remainingRecovery(for: .whiteCat, now: time(20_000)) == 0, "No negative countdown")
}

// Injured cats can return before 3h, and keep injuries through same-species handoffs.
do {
    let (store, _) = freshStore()
    store.requestSwitch(to: .golden, now: epoch)
    store.update(now: time(5))
    if case .started(let value) = store.requestSwitch(to: .whiteCat, now: time(10)) {
        check(value.kind == .crossSpecies, "Injured cat can be selected before healing")
        check(value.catID == .whiteCat && value.dogID == .golden, "Incoming cat is the cat in conflict")
    } else { check(false, "Injury does not lock selection") }
    store.update(now: time(15))
    check(store.currentID == .whiteCat, "Dog -> cat ends with the requested cat active")
    check(store.recoveryDates[.whiteCat] == time(10_502), "A repeated hit subtracts five minutes from the existing deadline")
    store.requestSwitch(to: .brownCat, now: time(20))
    store.update(now: time(25))
    if case .started(let value) = store.requestSwitch(to: .whiteCat, now: time(30)) {
        check(value.kind == .sameSpecies, "Injured cat can receive a friendly handoff")
    } else { check(false, "Injured cat returns via friendly handoff") }
    store.update(now: time(35))
    check(store.currentID == .whiteCat, "Injured selected cat remains on desk")
    check(store.recoveryDates[.whiteCat] == time(10_502), "Friendly handoff preserves existing injury deadline")
    store.update(now: time(10_502))
    check(store.currentID == .whiteCat && store.recoveryDates[.whiteCat] == nil, "Active cat heals without disappearing")
}

// Multiple cats have independent deadlines; dogs also perform friendly handoffs.
do {
    let (store, _) = freshStore()
    store.requestSwitch(to: .golden, now: epoch)
    store.update(now: time(5))
    store.requestSwitch(to: .brownCat, now: time(10))
    store.update(now: time(15))
    check(store.currentID == .brownCat, "Incoming cat stays after its retreat")
    check(store.recoveryDates.count == 2, "Cats have independent injuries")
    store.requestSwitch(to: .samoyed, now: time(20))
    store.update(now: time(25))
    check(store.recoveryDates[.whiteCat] == time(10_802), "Other cat's deadline remains unchanged")
    check(store.recoveryDates[.brownCat] == time(10_512), "Repeated impact shortens only the hit cat deadline")
    store.requestSwitch(to: .collie, now: time(30))
    check(store.transition?.kind == .sameSpecies, "Dogs greet dogs")
    store.update(now: time(35))
    check(store.currentID == .collie, "Dog handoff works")
    store.update(now: time(10_512))
    check(store.recoveryDates[.whiteCat] != nil && store.recoveryDates[.brownCat] == nil, "Recovery is independent")
}

// Restore a transition before impact, after completion, or after entire recovery.
do {
    let (store, defaults) = freshStore()
    store.requestSwitch(to: .collie, now: epoch)
    let beforeImpact = PetStore(defaults: defaults, now: time(1))
    check(beforeImpact.recoveryDates.isEmpty && beforeImpact.transition != nil, "Pre-impact restart restores animation")
    let afterCompletion = PetStore(defaults: defaults, now: time(100))
    check(afterCompletion.currentID == .collie && afterCompletion.transition == nil, "Offline transition completes")
    check(afterCompletion.recoveryDates[.whiteCat] == time(10_802), "Offline impact uses intended event time")
    let afterHealing = PetStore(defaults: defaults, now: time(20_000))
    check(afterHealing.recoveryDates.isEmpty, "Offline time counts toward recovery")
    check(afterHealing.currentID == .collie, "Offline recovery does not replace active pet")
}
do {
    let (store, defaults) = freshStore()
    store.requestSwitch(to: .blackCat, now: epoch)
    let reopened = PetStore(defaults: defaults, now: time(100))
    check(reopened.currentID == .blackCat && reopened.transition == nil, "Same-species handoff completes after restart")
}
do {
    let (store, defaults) = freshStore()
    store.requestSwitch(to: .golden, now: epoch)
    let reopened = PetStore(defaults: defaults, now: time(20_000))
    check(reopened.currentID == .golden && reopened.recoveryDates.isEmpty, "Long pause before impact does not restart rest timer")
}
do {
    let (store, defaults) = freshStore()
    store.requestSwitch(to: .golden, now: epoch)
    store.update(now: time(5))
    store.requestSwitch(to: .blackCat, now: time(10))
    store.update(now: time(12))
    let reopened = PetStore(defaults: defaults, now: time(16))
    check(reopened.currentID == .blackCat && reopened.recoveryDates[.blackCat] != nil, "Restart during dog -> cat ends with wounded selected cat")
}

// Optional automatic-return preference is opt-in and never interrupts a handoff.
do {
    let (store, defaults) = freshStore()
    check(store.autoReturn == false, "Automatic return is off by default")
    store.autoReturn = true
    store.requestSwitch(to: .golden, now: epoch)
    store.update(now: time(5))
    store.requestSwitch(to: .brownCat, now: time(10))
    store.update(now: time(15))
    store.requestSwitch(to: .collie, now: time(20))
    store.update(now: time(25))
    store.update(now: time(10_509))
    check(store.currentID == .collie, "Auto-return chooses latest injured cat")
    store.requestSwitch(to: .samoyed, now: time(10_510))
    store.update(now: time(10_512))
    check(store.transition != nil && store.currentID == .collie, "Recovery waits for ongoing handoff")
    store.update(now: time(10_515))
    check(store.currentID == .brownCat && store.recoveryDates[.brownCat] == nil && store.recoveryDates[.whiteCat] != nil, "Latest cat returns without another fight")
    let reopened = PetStore(defaults: defaults, now: time(10_516))
    check(reopened.autoReturn && reopened.currentID == .brownCat, "Automatic-return preference and outcome persist")
}
do {
    let (store, _) = freshStore()
    store.requestSwitch(to: .golden, now: epoch)
    store.update(now: time(5))
    store.autoReturn = true
    store.autoReturn = false
    store.update(now: time(10_802))
    check(store.currentID == .golden, "Disabling automatic return cancels it")
}

// Defensive timing and corrupted local storage.
do {
    let (store, _) = freshStore()
    store.requestSwitch(to: .golden, now: epoch)
    store.update(now: time(-100))
    check(store.transition?.elapsed(at: time(-100)) == 0, "Backward clock cannot create negative animation time")
    check(store.recoveryDates.isEmpty, "Backward clock cannot trigger impact")
    store.update(now: time(5))
    check(store.remainingRecovery(for: .whiteCat, now: time(20_000)) == 0, "Countdown clamps at zero even before cleanup")
}
do {
    let (_, defaults) = freshStore()
    defaults.set(Data("not valid JSON".utf8), forKey: PetStore.storageKey)
    let store = PetStore(defaults: defaults, now: epoch)
    check(store.currentID == .whiteCat && store.recoveryDates.isEmpty, "Corrupt preferences recover safely")
}

// Portable state is independent of each Mac's UserDefaults and survives relaunch.
do {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("PawShiftTests-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appendingPathComponent("Data/state.json")
    let (hostStore, firstDefaults) = freshStore()
    hostStore.requestSwitch(to: .blackCat, now: epoch)
    hostStore.update(now: time(5))
    let hostData = firstDefaults.data(forKey: PetStore.storageKey)
    let portable = PetStore(defaults: firstDefaults, now: time(100), stateURL: file)
    check(portable.currentID == .whiteCat, "Missing portable state never falls back to host defaults")
    check(portable.persistenceError == nil, "A new portable installation has no read error")
    portable.requestSwitch(to: .golden, now: time(100))
    portable.update(now: time(105))
    check(FileManager.default.fileExists(atPath: file.path), "Portable mode creates parent directory and JSON file")
    check(portable.persistenceError == nil, "Portable save succeeds")
    check(firstDefaults.data(forKey: PetStore.storageKey) == hostData, "Portable save never overwrites host defaults")

    let (_, secondDefaults) = freshStore()
    let reopened = PetStore(defaults: secondDefaults, now: time(110), stateURL: file)
    check(reopened.currentID == .golden, "Portable current pet persists across distinct host defaults")
    check(reopened.recoveryDates[.whiteCat] == time(10_902), "Portable recovery deadline survives relaunch")
    check(reopened.remainingRecovery(for: .whiteCat, now: time(110)) == 10_792, "Portable recovery includes time away")
    check(secondDefaults.data(forKey: PetStore.storageKey) == nil, "Portable restore does not populate host defaults")
    check(reopened.pat(.whiteCat, now: time(110)), "Portable state supports a five-minute pat reduction")
    let patted = PetStore(defaults: firstDefaults, now: time(111), stateURL: file)
    check(patted.recoveryDates[.whiteCat] == time(10_602), "Pat reduction survives a portable-file reload on another host")
    reopened.update(now: time(10_902))
    let healed = PetStore(defaults: firstDefaults, now: time(10_903), stateURL: file)
    check(healed.recoveryDates.isEmpty && healed.currentID == .golden, "Healing is saved to portable JSON")

    try Data("invalid portable JSON".utf8).write(to: file)
    let corrupt = PetStore(defaults: firstDefaults, now: epoch, stateURL: file)
    check(corrupt.currentID == .whiteCat && corrupt.recoveryDates.isEmpty, "Malformed portable state uses deterministic defaults")
    check(corrupt.persistenceError != nil, "Malformed portable state reports an error")
    corrupt.requestSwitch(to: .brownCat, now: epoch)
    corrupt.update(now: time(5))
    check(corrupt.persistenceError == nil, "Successful portable save clears persistence error")
    let repaired = PetStore(defaults: secondDefaults, now: time(6), stateURL: file)
    check(repaired.currentID == .brownCat, "Portable file is usable after invalid data is replaced")
}

// A disconnected/unwritable destination reports errors without breaking interaction.
do {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("PawShiftTests-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: directory) }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let blocker = directory.appendingPathComponent("not-a-directory")
    try Data("blocking file".utf8).write(to: blocker)
    let (_, defaults) = freshStore()
    let portable = PetStore(defaults: defaults, now: epoch, stateURL: blocker.appendingPathComponent("state.json"))
    portable.requestSwitch(to: .golden, now: epoch)
    portable.update(now: time(5))
    check(portable.persistenceError != nil, "Portable write failure is visible")
    check(portable.currentID == .golden && portable.recoveryDates[.whiteCat] != nil, "Failed save preserves working memory state")
    check(defaults.data(forKey: PetStore.storageKey) == nil, "Portable failure never silently switches to host storage")
}

// Each pat on an already-wounded cat subtracts five minutes; healthy pets stay healthy.
do {
    let (store, defaults) = freshStore()
    check(!store.pat(.whiteCat, now: epoch), "Patting a healthy cat does not start an injury")
    check(!store.pat(.golden, now: epoch), "Patting a dog does not change recovery")
    store.requestSwitch(to: .golden, now: epoch)
    store.update(now: time(2))
    check(store.pat(.whiteCat, now: time(2)), "A pat on a wounded cat is counted")
    check(store.remainingRecovery(for: .whiteCat, now: time(2)) == 10_500, "One pat removes exactly five minutes")
    let reopened = PetStore(defaults: defaults, now: time(2))
    check(reopened.recoveryDates[.whiteCat] == time(10_502), "A pat reduction is persisted")
    for _ in 2...36 { check(reopened.pat(.whiteCat, now: time(2)), "Each of 36 pats counts once") }
    check(reopened.recoveryDates[.whiteCat] == nil, "Thirty-six pats completely heal a new three-hour injury")
    check(!reopened.pat(.whiteCat, now: time(2)), "Additional pats after healing report no injury reduction")
    check(reopened.remainingRecovery(for: .whiteCat, now: time(2)) == 0, "Recovery never becomes negative")
    let healed = PetStore(defaults: defaults, now: time(2))
    check(healed.recoveryDates[.whiteCat] == nil, "Healing through pats survives relaunch")
}

// Repeated dog impacts shorten the existing deadline once, including across restart.
do {
    let (store, defaults) = freshStore()
    store.requestSwitch(to: .golden, now: epoch)
    store.update(now: time(5))
    store.requestSwitch(to: .whiteCat, now: time(10))
    store.update(now: time(12))
    check(store.recoveryDates[.whiteCat] == time(10_502), "Second impact subtracts 300 seconds")
    let reopened = PetStore(defaults: defaults, now: time(12.5))
    reopened.update(now: time(13))
    check(reopened.recoveryDates[.whiteCat] == time(10_502), "Impact flag prevents repeated frame/relaunch deductions")
    reopened.update(now: time(15))
    reopened.requestSwitch(to: .collie, now: time(20))
    reopened.update(now: time(22))
    check(reopened.recoveryDates[.whiteCat] == time(10_202), "Third distinct impact subtracts another 300 seconds")
}

// A pat or repeated impact with <=5 minutes remaining heals immediately.
do {
    let (store, _) = freshStore()
    store.requestSwitch(to: .golden, now: epoch)
    store.update(now: time(5))
    check(store.pat(.whiteCat, now: time(10_700)), "A pat counts when fewer than five minutes remain")
    check(store.recoveryDates[.whiteCat] == nil, "A short remaining duration is clamped to healed")
    check(!store.pat(.whiteCat, now: time(10_800)), "No reduction after healing")
}
do {
    let (store, _) = freshStore()
    store.requestSwitch(to: .golden, now: epoch)
    store.update(now: time(5))
    store.requestSwitch(to: .whiteCat, now: time(10_500))
    store.update(now: time(10_502))
    check(store.recoveryDates[.whiteCat] == nil, "Repeated impact at exactly five minutes remaining heals immediately")
    store.update(now: time(10_505))
    store.requestSwitch(to: .collie, now: time(10_510))
    store.update(now: time(10_512))
    check(store.recoveryDates[.whiteCat] == time(21_312), "A new hit after complete healing starts a new three-hour injury")
}

// Delayed frames use impact time, not processing time, to classify an existing wound.
do {
    let (store, defaults) = freshStore()
    store.requestSwitch(to: .golden, now: epoch)
    store.update(now: time(5))
    store.requestSwitch(to: .whiteCat, now: time(10))
    let reopened = PetStore(defaults: defaults, now: time(11_000))
    check(reopened.recoveryDates[.whiteCat] == nil, "An overdue repeat impact does not create a fresh injury")
    check(reopened.currentID == .whiteCat, "Overdue switch still completes")
}
do {
    let (store, _) = freshStore()
    store.requestSwitch(to: .golden, now: epoch)
    store.update(now: time(5))
    store.requestSwitch(to: .whiteCat, now: time(10_801))
    store.update(now: time(10_803))
    check(store.recoveryDates[.whiteCat] == time(21_603), "Impact after the old deadline starts a new three-hour injury")
}

// Overdue cleanup and simultaneous impact/pat share one save, without double-counting.
final class CountingDefaults: UserDefaults {
    var stateWrites = 0
    override func set(_ value: Any?, forKey defaultName: String) {
        if defaultName == PetStore.storageKey { stateWrites += 1 }
        super.set(value, forKey: defaultName)
    }
}
do {
    let suite = "PawShiftTests.\(UUID().uuidString)"
    suites.append(suite)
    let defaults = CountingDefaults(suiteName: suite)!
    let store = PetStore(defaults: defaults, now: epoch)
    store.requestSwitch(to: .golden, now: epoch)
    let before = defaults.stateWrites
    check(store.pat(.whiteCat, now: time(2)), "An impact and a pat at the same time each apply once")
    check(store.recoveryDates[.whiteCat] == time(10_502), "Simultaneous pat subtracts from the first injury")
    check(defaults.stateWrites == before + 1, "One pat operation performs only one durable save")
    store.update(now: time(3))
    check(store.recoveryDates[.whiteCat] == time(10_502), "The next frame cannot reapply the same impact")
    check(!store.pat(.whiteCat, now: time(10_502)), "A naturally expired wound cannot be patted")
    check(store.recoveryDates[.whiteCat] == nil, "Overdue injury is cleaned up by pat")
}

// An older save with an active injury gains affinity and wardrobe defaults on first use.
do {
    let (store, defaults) = freshStore()
    store.requestSwitch(to: .collie, now: epoch)
    store.update(now: time(5))
    let before = defaults.data(forKey: PetStore.storageKey)!
    var legacy = try JSONSerialization.jsonObject(with: before) as! [String: Any]
    legacy.removeValue(forKey: "affinityPoints")
    legacy.removeValue(forKey: "wornAccessories")
    defaults.set(try JSONSerialization.data(withJSONObject: legacy), forKey: PetStore.storageKey)
    let migrated = PetStore(defaults: defaults, now: time(6))
    check(migrated.currentID == .collie && migrated.recoveryDates[.whiteCat] == time(10_802), "Older state retains pet and healing deadline")
    check(migrated.affinity(for: .whiteCat) == 0 && migrated.accessory(for: .whiteCat) == .none, "Existing pets start with zero affinity and no accessory")
    check(migrated.affinity(for: .collie) == 0, "Dog handovers earn no affinity")
    migrated.setAccessory(.bow, for: .collie)
    check(migrated.accessory(for: .collie) == .none, "Accessories start locked")
    check(!migrated.pat(.collie, now: time(6)), "Healthy pet does not claim a healing reduction")
    check(migrated.affinity(for: .collie) == 5, "One healthy pat earns five points")
    check(migrated.pat(.whiteCat, now: time(6)), "An injured cat still heals when patted")
    check(migrated.affinity(for: .whiteCat) == 5, "An injured pat earns five points")
    check(!migrated.pat(.whiteCat, now: time(6), canShortenRecovery: false), "A delayed pat never heals an injury that began after the click")
    check(migrated.affinity(for: .whiteCat) == 10, "The delayed body pat still earns affinity")
    for _ in 1..<19 { migrated.pat(.collie, now: time(6)) }
    check(migrated.affinity(for: .collie) == 95, "Nineteen pats give 95 affinity")
    migrated.setAccessory(.tie, for: .collie)
    check(migrated.accessory(for: .collie) == .none, "Accessories remain locked at 95")
    migrated.pat(.collie, now: time(6))
    check(migrated.affinity(for: .collie) == 100, "The twentieth pat unlocks the wardrobe")
    migrated.setAccessory(.bow, for: .collie)
    check(migrated.accessory(for: .collie) == .bow, "Bow can be equipped at 100")
    migrated.pat(.collie, now: time(6))
    check(migrated.affinity(for: .collie) == 100 && migrated.affinity(for: .whiteCat) == 10, "Affinity caps independently per pet")
    let reopened = PetStore(defaults: defaults, now: time(7))
    check(reopened.affinity(for: .collie) == 100 && reopened.accessory(for: .collie) == .bow, "Affinity and equipment survive relaunch")
    reopened.setAccessory(.tie, for: .collie)
    check(reopened.accessory(for: .collie) == .tie && reopened.accessory(for: .whiteCat) == .none, "Necktie can replace bow without changing the cat")
    reopened.setAccessory(.none, for: .collie)
    check(PetStore(defaults: defaults, now: time(7)).accessory(for: .collie) == .none, "Removing the accessory persists")
}

// Generated pets have portable identities and independent interactions alongside the original six.
do {
    let files = FileManager.default
    let root = files.temporaryDirectory.appendingPathComponent("PawShiftCustom-\(UUID().uuidString)", isDirectory: true)
    defer { try? files.removeItem(at: root) }
    try files.createDirectory(at: root, withIntermediateDirectories: true)
    let photo = root.appendingPathComponent("input.png")
    try Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAEklEQVR4nGOY2eGyavcZBggFADBEBy13pxQZAAAAAElFTkSuQmCC")!.write(to: photo)
    let library = CustomPetLibrary(dataDirectory: root)
    let first = try library.create(name: "  Patch  ", species: .cat, source: photo)
    let second = try library.create(name: "Patch", species: .cat, source: photo)
    let dog = try library.create(name: "余小花", species: .dog, source: photo)
    check(first != second && library.pets.count == 3, "Two cats with the same name have independent IDs")
    check(first.isCustom && first.species == .cat && dog.species == .dog, "Custom identity remembers species")
    check(PetID(rawValue: first.rawValue) == first && PetID(rawValue: "cat-../escape") == nil, "Portable IDs are canonical and safe for directory names")
    check(library.name(for: first) == "Patch" && library.image(for: first) != nil, "Pet is registered with a name and render input")
    let reloaded = CustomPetLibrary(dataDirectory: root)
    check(Set(reloaded.pets) == Set([first, second, dog]) && reloaded.name(for: dog) == "余小花", "Pet folders and Unicode names survive restart")
    let recordFile = root.appendingPathComponent("CustomPets/\(first.rawValue)/pet.json")
    let record = try JSONSerialization.jsonObject(with: Data(contentsOf: recordFile)) as! [String: String]
    check(record == ["id": first.rawValue, "name": "Patch", "species": "cat"], "Metadata matches the cross-platform schema")
    check(library.image(for: .whiteCat) == nil && library.name(for: .whiteCat) == "Mochi", "Original crew keeps its artwork and names")
    do {
        _ = try library.create(name: "Invalid", species: .dog, source: root.appendingPathComponent("missing.jpg"))
        check(false, "Invalid image must fail")
    } catch { check(library.pets.count == 3, "Failed imports leave the roster intact") }
    let folders = try files.contentsOfDirectory(atPath: root.appendingPathComponent("CustomPets").path)
    check(folders.count == 3, "Failed imports leave no partial or staged directory")
    let legacy = root.appendingPathComponent("Portraits")
    try files.createDirectory(at: legacy, withIntermediateDirectories: true)
    try files.copyItem(at: photo, to: legacy.appendingPathComponent("whiteCat.png"))
    let migrated = CustomPetLibrary(dataDirectory: root)
    let formerPhoto = PetID(rawValue: "cat-00000000-0000-4000-8000-000000000001")!
    check(migrated.pets.count == 4 && migrated.name(for: formerPhoto) == "Mochi Junior", "Legacy portrait becomes a separate named roster pet")
    check(CustomPetLibrary(dataDirectory: root).pets.count == 4, "Repeated launches do not duplicate migrated pets")
    let (store, defaults) = freshStore()
    store.requestSwitch(to: first, now: epoch)
    check(store.transition?.kind == .sameSpecies, "Original cat greets generated cat")
    store.update(now: time(5))
    store.requestSwitch(to: dog, now: time(6))
    store.update(now: time(11))
    check(store.currentID == dog && store.recoveryDates[first] == time(10_808), "Generated dog gives only generated cat an injury")
    check(store.recoveryDates[second] == nil && store.recoveryDates[.whiteCat] == nil, "Other cats remain healthy")
    for _ in 0..<20 { store.pat(first, now: time(12)) }
    store.setAccessory(.tie, for: first)
    let reopened = PetStore(defaults: defaults, now: time(14))
    check(reopened.affinity(for: first) == 100 && reopened.accessory(for: first) == .tie, "Custom pet outfit and affinity survive restart")
    check(reopened.affinity(for: second) == 0 && reopened.affinity(for: .whiteCat) == 0, "Independent affection for similarly named and stock cats")
    reopened.requestSwitch(to: first, now: time(15))
    reopened.update(now: time(20))
    check(reopened.currentID == first && reopened.recoveryDates[first] != nil, "Healing generated cat can return normally")
    let missing = PetStore(defaults: defaults, now: time(21), isAvailable: { $0 != first })
    check(missing.currentID == .whiteCat && missing.rosterNotice != nil, "An orphaned current pet is replaced with an available pet")
    check(missing.affinity(for: first) == 100 && missing.accessory(for: first) == .tie, "Missing portrait folders do not erase pet progress")
    missing.autoReturn = true
    missing.update(now: time(20_000))
    check(missing.currentID == .whiteCat, "Auto-return cannot activate a missing pet")
    let restored = PetStore(defaults: defaults, now: time(20_001))
    restored.requestSwitch(to: dog, now: time(20_002))
    let interrupted = PetStore(defaults: defaults, now: time(20_008), isAvailable: { $0 != dog })
    check(interrupted.currentID == .whiteCat && interrupted.transition == nil, "A handover to an unavailable pet is cancelled across restart")
    check(interrupted.recoveryDates[.whiteCat] == nil, "Missing dog cannot inflict an offline injury")
}

print("PASS: \(assertionCount) checks — handoffs, pats, healing, affinity, accessories and persistence")
