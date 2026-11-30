# PawShift 1.3.0

Six scruffy little desktop companions, drawn in code. English interface, handwritten lettering, a lavender clubhouse, and transparent native desktop windows for macOS and Windows.

Working hard (or hardly working)? Either way, your desk buddy is here.

[Download PawShift for Mac or Windows](https://pawshift-pet-downloads.zhuxy.chatgpt.site/). Choose your platform, extract the ZIP, then open the START file for your computer. Both editions include six starter pets and a local photo-to-doodle creator. If you enjoy the project, [give PawShift a Star on GitHub](https://github.com/zhuxy1111/PawShift).

## Start from your drive

1. Open your extracted **PawShift-Mac** or **PawShift-Windows** folder, or the **PawShift** folder on the portable drive.
2. On **Mac**, double-click **START (Mac).command** or **PawShift.app**. On **Windows**, double-click **START (Windows).bat**. No package manager or internet connection is needed. Windows uses its built-in PowerShell and .NET Framework to compile the included C# source in memory at launch; allow a few seconds on first launch.
3. Pick a pet in the clubhouse. Closing the clubhouse keeps your companion running. Click the paw in the menu bar to reopen it.

Use **STOP (Mac).command** or **STOP (Windows).bat** to end the app. These stop this portable copy, rather than terminating unrelated applications. The clubhouse and tray/menu-bar icon also have a **Quit** action.

The Mac build is universal: **Intel and Apple Silicon Macs running macOS 14 or later** choose their own architecture automatically. The Windows launcher targets **Windows 10/11 with built-in Windows PowerShell 5.1 and .NET Framework 4.8**; it compiles for the installed runtime automatically. It does not change PowerShell execution policy. A managed work computer may restrict PowerShell or runtime compilation.

macOS and Windows use different double-click file formats, so each has its own clearly named START and STOP file. There is no single double-click binary that runs natively on both operating systems.

Keep the entire folder together. Mac saves pet state in `Data/state.json` using the `.pawshift-portable` marker; Windows saves in `Data/windows-state.json`. State follows the drive between computers of the same OS. **Mac and Windows keep separate selections, healing timers, affinity and outfits. Both editions read the same portable custom-pet library.** Mac window position, scale, and permissions remain specific to each Mac. Windows settings live with its state file. Quit PawShift before ejecting the drive.

## Meet the crew

| Name | Companion |
| --- | --- |
| Mochi | White cat |
| Cocoa | Brown cat |
| Sesame | Black cat |
| Sunny | Yellow golden retriever |
| Snowball | White Samoyed |
| Oreo | Black-and-white border collie |

## Create a pet from a photo

1. Open the clubhouse and find the photo creator. Choose **Cat** or **Dog**, give your companion a name, and pick a front-facing JPG or PNG. A centered face, visible ears, and a simple background help the generator pick out the outline.
2. PawShift samples the coat colors and the placement of light and dark patches, then draws a new character with its own head and ear silhouette. The doodle uses those colors on its body, paws and tail. It follows the cursor, closes its eyes, types and takes part in handovers. The generator runs on your device.
3. Select your new pet’s card to bring it on duty. You can create multiple pets alongside the original six. Each starts with its own affinity and, for a cat, its own recovery timer.

### Earn a bow or necktie

Each single pat on a pet’s eyes or body adds **5 affinity**. At **100 affinity** (20 pats), both the bow and necktie unlock for that pet. Wear one at a time or take it off. A pat on an injured cat also shortens recovery by five minutes. More accessories are planned.

Portable copies share custom pet names and photo inputs through `Data/CustomPets/`. Mac and Windows store affinity, accessories and healing separately. To upgrade, quit PawShift and copy your existing `Data` folder into the newly extracted folder before starting. On upgrade from 1.2, an existing face photo gets its own pet card while the starter regains its original drawing. Your source photo stays on your computer.

## Little rituals

- **Same species:** the next pet walks over, they high-five, and the previous one leaves. A handover lasts five seconds; repeated selections wait until it finishes.
- **Cat meets dog:** the dog bops the cat. The cat gets a cartoon scratch and bandage, then retreats. Your selected pet always ends up on duty. When switching from dog to cat, the cat returns with its bandage after retreating.
- **Recovery:** a healthy cat begins a three-hour recovery on the first dog bop. Injured cats can still be selected. There are five red marks on the head: three covered with bandages and two visible. Each single pat on the injured cat’s body or eyes, or another dog bop while injured, takes five minutes off the time left. At zero the cat heals immediately. Same-species handovers preserve the deadline. Recovery continues while the app is closed or the computer sleeps, and healing never forces a pet switch.
- **Typing:** your companion taps its little keyboard along with you. `Try a tap` previews the motion without permission.
- **Eyes:** pupils follow the pointer. Tap either eye for a happy squint and hearts.
- **Move:** drag the body. Double-click the body or click its name tag to open the clubhouse. Right-click for a quick pet menu. Clear margins let pointer clicks through.

## Enable typing in other apps

Choose **Enable** beside **Type together**, then allow **PawShift** in **System Settings → Privacy & Security → Accessibility**. This is a per-Mac system permission, so a new Mac needs its own approval. The app checks for permission changes automatically. If macOS still withholds events after permission is granted, quit and reopen PawShift.

Only the occurrence of a key-down event triggers the animation. The code does not access event characters, record typed text, or transmit data. macOS may withhold events during secure text entry. Pointer tracking and petting work without this permission. See [Apple’s event-monitor documentation](https://developer.apple.com/documentation/appkit/nsevent/addglobalmonitorforevents(matching:handler:)). Windows observes key pressed/released states through its native API; very brief taps can be missed between polls. It does not read text.

This local build is ad-hoc signed, rather than distributed through the App Store or notarized with a Developer ID. Another Mac’s security policy may require its owner to approve the app before first use.

## Build and check

Building from source requires Xcode or Apple Command Line Tools with Swift. Running the already-built app does not.

```sh
./build.sh
./test.sh
open PawShift.app
```

Render the actual character artwork without taking a desktop screenshot:

```sh
./PawShift.app/Contents/MacOS/PawShift --render-preview preview.png
```

## Source map

- `Sources/PetModel.swift` — selection, handovers, recovery deadlines, affinity, equipped accessories and portable JSON persistence.
- `Sources/PetAppearance.swift` — normalizes front-facing photo input.
- `Sources/GeneratedPetDesign.swift` — extracts a coat palette, marking shapes, cheek proportions and ear outlines for the animated renderer.
- `Sources/CustomPetLibrary.swift` — creates the shared portable character folders and loads the custom roster.
- `Sources/PetRenderer.swift` — vector doodles, expressions, tails, tapping paws and wounds.
- `Sources/PetCanvas.swift` — arrivals, high-fives, bops, exits, mouse tracking and dragging.
- `Sources/App.swift` — transparent window, event monitoring, menu bar and app lifecycle.
- `Sources/Controls.swift` — English clubhouse UI and handwritten typography.
- `Sources/PreviewExport.swift` — preview sheet and application icon exports.
- `Tests/main.swift` — deterministic state, persistence and recovery checks using simulated time.
- `Windows/PawShift.cs` — native WinForms app, cursor eyes, global typing, portable state and per-pixel transparent window.
- `Windows/Assets` — sprites exported directly from the same doodle artwork as the Mac app.

## Validation

Mac: universal build completed; 172 checks passed for handovers, healing, affinity, the custom roster and migration of older saves; the English clubhouse, both cross-species switch directions and the STOP command were exercised on this Mac. Full global typing still needs the user's Accessibility permission.

Windows: the C# source compiled against .NET Framework 4.8 references and passed 76 model, drawing and migration checks under Mono. **This Mac has no Windows execution environment; the Windows app has not been runtime-tested here.** If Windows blocks launch or shows an error, preserve the error text so the cause can be diagnosed.

Recovery uses the computer’s wall clock. Deliberately changing that clock changes the apparent remaining recovery time. The model tests cover the three-hour boundary using simulated dates; they do not require leaving the app open for three hours.
