import Cocoa
import SwiftUI

private func pawFont(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
    .custom(weight == .semibold || weight == .bold ? "ChalkboardSE-Bold" : "ChalkboardSE-Regular", size: size)
}

private let ink = Color(red: 0.278, green: 0.224, blue: 0.310)
private let moss = Color(red: 0.533, green: 0.439, blue: 0.612)
private let paper = Color(red: 0.949, green: 0.929, blue: 0.980)

struct CompanionControls: View {
    @ObservedObject var controller: PetController
    @State private var stylePet: PetID?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("PAWSHIFT  /  DESKTOP COMPANIONS").font(pawFont(size: 10, weight: .bold, design: .monospaced)).tracking(2).foregroundStyle(moss)
                        Text("Small paws. Big company.").font(pawFont(size: 30, weight: .semibold, design: .rounded)).foregroundStyle(ink)
                        Text("Six scruffy little friends. One cozy desk.").font(pawFont(size: 13)).foregroundStyle(ink.opacity(0.6))
                    }
                    Spacer()
                    Image(systemName: "pawprint.fill").font(pawFont(size: 29)).rotationEffect(.degrees(-15)).foregroundStyle(moss).padding(15).background(moss.opacity(0.09), in: Circle())
                }

                HStack(spacing: 8) {
                    Circle().fill(controller.isHidden ? Color.gray : moss).frame(width: 7, height: 7)
                    Text(controller.isHidden ? "Companion is hidden" : "On duty: \(controller.activePet.name)").font(pawFont(size: 12, weight: .medium))
                    Spacer()
                    Text("Drag to move · Tap eyes to pet").font(pawFont(size: 11)).foregroundStyle(ink.opacity(0.55))
                }.padding(.horizontal, 14).padding(.vertical, 12).background(.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    ForEach(PetID.allCases, id: \.rawValue) { pet in petCard(pet) }
                }

                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: controller.store.transition == nil ? "leaf" : "sparkles").foregroundStyle(moss)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(controller.notice).font(pawFont(size: 12, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                        Text("A first dog bop starts 3 hours of healing. Each pat on the injured cat or another dog bop takes 5 minutes off. At zero, the bandages come off. Healing cats can still join you.").font(pawFont(size: 10)).foregroundStyle(ink.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }.padding(14).frame(maxWidth: .infinity, alignment: .leading).background(moss.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))

                styleControls(for: stylePet ?? controller.activePet)

                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Type together").font(pawFont(size: 13, weight: .semibold))
                            Text(controller.keyboardTrusted ? "Ready to follow typing in any app" : "Accessibility permission enables global typing").font(pawFont(size: 11)).foregroundStyle(ink.opacity(0.55))
                        }
                        Spacer()
                        Button("Try a tap") { controller.tap() }.buttonStyle(.bordered)
                        if !controller.keyboardTrusted {
                            Button("Enable") { controller.requestKeyboardPermission() }.buttonStyle(.bordered)
                        }
                        Toggle("Follow typing", isOn: Binding(get: { controller.keyboardEnabled }, set: { controller.setKeyboardEnabled($0) })).labelsHidden().toggleStyle(.switch).tint(moss)
                    }
                    HStack(spacing: 12) {
                        Text("Pet size").font(pawFont(size: 12))
                        Slider(value: $controller.scale, in: 0.65...1.4, onEditingChanged: { _ in controller.applyScale() }).tint(moss)
                            .onChange(of: controller.scale) { controller.applyScale() }
                        Text("\(Int(controller.scale * 100))%").font(pawFont(size: 11, design: .monospaced)).frame(width: 36)
                        Button("Reset position") { controller.resetPosition() }.buttonStyle(.bordered)
                    }
                }.padding(16).background(.white.opacity(0.65), in: RoundedRectangle(cornerRadius: 14))

                HStack {
                    Text("Keystrokes trigger motion. Typed text is never read or saved.\nClose this window to keep your little friend on the desktop.").font(pawFont(size: 10)).foregroundStyle(ink.opacity(0.48)).lineSpacing(3)
                    Spacer()
                    Button(controller.isHidden ? "Show pet" : "Hide pet") { controller.toggleHidden() }.buttonStyle(.plain).font(pawFont(size: 11)).foregroundStyle(moss)
                    Text("·").foregroundStyle(ink.opacity(0.3))
                    Button("Quit") { NSApp.terminate(nil) }.buttonStyle(.plain).font(pawFont(size: 11)).foregroundStyle(ink.opacity(0.55))
                }
            }.padding(28)
        }
        .background(paper).foregroundStyle(ink).frame(minWidth: 640, minHeight: 720)
        .environment(\.colorScheme, .light)
        .alert("Pet appearance", isPresented: Binding(
            get: { controller.appearanceError != nil },
            set: { if !$0 { controller.appearanceError = nil } }
        )) {
            Button("OK") { controller.appearanceError = nil }
        } message: { Text(controller.appearanceError ?? "") }
    }

    private func styleControls(for pet: PetID) -> some View {
        let affinity = controller.store.affinity(for: pet)
        let maximum = PetStore.maximumAffinity
        let hasPhoto = controller.portraits.image(for: pet) != nil
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Pet appearance").font(pawFont(size: 16, weight: .semibold))
                Spacer()
                Picker("Pet", selection: Binding(get: { pet }, set: { stylePet = $0 })) {
                    ForEach(PetID.allCases, id: \.self) { Text($0.name).tag($0) }
                }.fixedSize()
            }
            ProgressView(value: Double(affinity), total: Double(maximum)) {
                Text("Affinity · \(affinity) / \(maximum)").font(pawFont(size: 12))
            }.tint(moss)
            Text(affinity == maximum ? "Bow and necktie unlocked for \(pet.name)." : "Pat \(pet.name)’s eyes or body for +5 affinity. At 100, a bow and necktie unlock.")
                .font(pawFont(size: 11)).foregroundStyle(ink.opacity(0.7))
            Picker("Accessory", selection: Binding(get: { controller.store.accessory(for: pet) },
                                                  set: { controller.equip($0, for: pet) })) {
                Text("None").tag(PetAccessory.none)
                Text("Bow").tag(PetAccessory.bow)
                Text("Necktie").tag(PetAccessory.tie)
            }.pickerStyle(.segmented).disabled(affinity < maximum)
            HStack {
                Text(hasPhoto ? "Face: your photo" : "Face: original doodle").font(pawFont(size: 12))
                Spacer()
                Button(hasPhoto ? "Change photo…" : "Choose face photo…") { controller.choosePhoto(for: pet) }
                if hasPhoto { Button("Remove photo") { controller.removePhoto(for: pet) } }
            }
        }.padding(16).background(.white.opacity(0.65), in: RoundedRectangle(cornerRadius: 14))
    }

    private func petCard(_ pet: PetID) -> some View {
        let active = controller.activePet == pet
        let recovery = controller.store.remainingRecovery(for: pet, now: Date())
        return Button { controller.select(pet) } label: {
            VStack(spacing: 0) {
                HStack {
                    Text(pet.species == .cat ? "CAT" : "DOG").font(pawFont(size: 9, weight: .semibold, design: .monospaced)).tracking(1.5)
                    Spacer()
                    if active { Text("ON DUTY").font(pawFont(size: 9, weight: .semibold)).padding(.horizontal, 7).padding(.vertical, 3).background(moss.opacity(0.13), in: Capsule()) }
                    else { Image(systemName: "arrow.up.right").font(pawFont(size: 10)) }
                }.foregroundStyle(moss).padding(.horizontal, 12).padding(.top, 12)
                PetPreview(appearance: PetAppearance(rawValue: pet.rawValue)!, injured: recovery > 0,
                           portrait: controller.portraits.image(for: pet), accessory: controller.store.accessory(for: pet))
                    .frame(height: 115).padding(.top, 1).accessibilityHidden(true)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(pet.name).font(pawFont(size: 15, weight: .semibold))
                    Text(pet.subtitle).font(pawFont(size: 10)).foregroundStyle(ink.opacity(0.5))
                }
                Text(recovery > 0 ? "Healing · \(PetController.countdown(recovery))" : (active ? "Your desk buddy ♡" : "Pick me for the next shift"))
                    .font(pawFont(size: 10, design: recovery > 0 ? .monospaced : .default))
                    .foregroundStyle(recovery > 0 ? Color(red: 0.64, green: 0.42, blue: 0.30) : ink.opacity(0.42)).padding(.top, 4).padding(.bottom, 13)
            }
            .frame(maxWidth: .infinity)
            .background(active ? Color.white : Color.white.opacity(0.46), in: RoundedRectangle(cornerRadius: 17))
            .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(active ? moss.opacity(0.65) : ink.opacity(0.08), lineWidth: active ? 1.5 : 1))
        }.buttonStyle(.plain)
            .disabled(controller.store.transition != nil)
            .accessibilityLabel("\(pet.name), \(pet.subtitle)\(recovery > 0 ? ", healing and available" : "")")
    }
}

struct PetPreview: NSViewRepresentable {
    var appearance: PetAppearance
    var injured: Bool
    var portrait: NSImage?
    var accessory: PetAccessory
    func makeNSView(context: Context) -> PreviewView { PreviewView() }
    func updateNSView(_ nsView: PreviewView, context: Context) {
        nsView.petAppearance = appearance
        nsView.injured = injured
        nsView.portrait = portrait
        nsView.accessory = accessory
        nsView.needsDisplay = true
    }
}
final class PreviewView: NSView {
    var petAppearance: PetAppearance = .whiteCat
    var injured = false
    var portrait: NSImage?
    var accessory: PetAccessory = .none
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        var pose = PetPose(); pose.typing = -1; pose.injured = injured
        let w = bounds.height * 240 / 250
        PetRenderer.draw(petAppearance, in: CGRect(x: (bounds.width - w) / 2, y: 0, width: w, height: bounds.height),
                         pose: pose, portrait: portrait, accessory: accessory)
    }
}
