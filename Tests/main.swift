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
    check(store.recoveryDates[.whiteCat] == time(10_812), "New hit restarts that cat's three-hour timer")
    store.requestSwitch(to: .brownCat, now: time(20))
    store.update(now: time(25))
    if case .started(let value) = store.requestSwitch(to: .whiteCat, now: time(30)) {
        check(value.kind == .sameSpecies, "Injured cat can receive a friendly handoff")
    } else { check(false, "Injured cat returns via friendly handoff") }
    store.update(now: time(35))
    check(store.currentID == .whiteCat, "Injured selected cat remains on desk")
    check(store.recoveryDates[.whiteCat] == time(10_812), "Friendly handoff preserves existing injury deadline")
    store.update(now: time(10_812))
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
    check(store.recoveryDates[.brownCat] == time(10_822), "Repeated injury updates only hit cat")
    store.requestSwitch(to: .collie, now: time(30))
    check(store.transition?.kind == .sameSpecies, "Dogs greet dogs")
    store.update(now: time(35))
    check(store.currentID == .collie, "Dog handoff works")
    store.update(now: time(10_802))
    check(store.recoveryDates[.whiteCat] == nil && store.recoveryDates[.brownCat] != nil, "Recovery is independent")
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
    store.update(now: time(10_802))
    check(store.currentID == .collie, "Auto-return chooses latest injured cat")
    store.requestSwitch(to: .samoyed, now: time(10_820))
    store.update(now: time(10_822))
    check(store.transition != nil && store.currentID == .collie, "Recovery waits for ongoing handoff")
    store.update(now: time(10_825))
    check(store.currentID == .brownCat && store.recoveryDates.isEmpty, "Latest cat returns without another fight")
    let reopened = PetStore(defaults: defaults, now: time(10_826))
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

print("PASS: \(assertionCount) checks — handoffs, conflicts, injured selection, recovery, host and portable persistence")
