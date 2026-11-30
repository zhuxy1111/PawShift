# PawShift 1.3.0 for Windows

[Download the Windows ZIP](https://github.com/zhuxy1111/PawShift/releases/latest/download/PawShift-Windows.zip) or [visit the download page](https://pawshift-pet-downloads.zhuxy.chatgpt.site/). If you enjoy the pets, [give PawShift a Star on GitHub](https://github.com/zhuxy1111/PawShift).

Double-click `Start-Windows.bat` in this folder (or the package's top-level Windows launcher). The complete package must stay together: this folder expects its sibling `Data` folder and the included `Assets` subfolder. First launch compiles the included C# source in memory using Windows PowerShell; no package downloads, administrator access, or installation are required.

This edition targets Windows 10/11 with Windows PowerShell 5.1 and .NET Framework. Keep the drive connected while PawShift is running. Quit from the pet's right-click menu, the pet house, or the notification-area icon before safely ejecting the drive. `Stop-Windows.bat` requests a graceful exit; allow the pet to disappear before ejecting.

- Choose a pet in the clubhouse. Six original cats and dogs are included, and your custom pets join the same roster. Closing the house keeps the desktop pet running.
- Drag the pet's body to move it. Click an eye to make it smile with its eyes closed. Double-click the body or click its name to open the house.
- Same-species switches have a paw-bump handoff. Cross-species switches show the dog swatting the cat, followed by a bandage. The pet you selected always takes over; a selected cat returns after its brief retreat.
- Wounded cats remain selectable. A first swat starts three hours of recovery. Each single pat on the injured cat’s body or eyes, or another dog swat while injured, removes five minutes from the remaining time. All five marks and three bandages disappear at zero. Closing the app does not pause recovery.
- Typing makes the pet tap its own keyboard. Polling observes key-down state only; it never reads or saves typed characters. Very short keystrokes between polls or input on Windows' secure desktop may not be observed.
- A second launch from the same folder opens the existing pet house. The stop launcher affects only the copy in this folder.

## Customize your companion

Enter a name, select **Cat** or **Dog**, then click **Create from photo...**. Pick a centered, front-facing JPEG or PNG with both ears visible. A plain background helps the local generator measure the head and ears. It samples the face colors, reconstructs simplified coat markings, and draws an animated character with a matching body, paws and tail. The photo stays on your computer.

A new card appears alongside the six original pets. Select it to start a shift. You can create several companions, including multiple cats or dogs, and each has its own progress. Every generated pet can type along, look toward the pointer, smile, wear accessories, and take part in handovers. Generated cats can receive and recover from wounds.

Each single pat on a pet’s body or eyes adds **5 affinity**, whether the pet is healthy or injured. Every pet starts at zero and keeps its own score. At **100 affinity** (20 pats), **Bow** and **Necktie** become available in the **Accessory** menu. Pick one to wear it, or pick **None** to take it off. Keyboard taps and dog swats leave affinity unchanged. Further accessories are planned.

Each new pet has a portable folder in `Data/CustomPets` containing its name and species in `pet.json` and the normalized 600 × 480 reference image in `portrait.png`. Copies of PawShift sharing the same portable `Data` folder on Mac and Windows can open the same companions. A photo from version 1.2 creates a separate companion on upgrade, such as **Mochi Junior**, while Mochi keeps the original doodle and existing progress.

Windows settings, injury deadlines, affinity scores and accessory choices are stored in `Data/windows-state.json`. The Windows version keeps these settings when moved to another Windows PC. Mac keeps separate scores and equipped accessories. Existing 1.1.0 saves start with zero affinity and retain their selections and healing timers.

The launchers use `-NoProfile -STA` and do not bypass execution policy. If an organization's application-control policy blocks PowerShell or in-memory compilation, the app cannot run under that policy without the organization's approval.

The C# source compiled against .NET Framework 4.8 references on macOS. Model and drawing checks cover older saves, generated pets, part shapes and coat colors, expressions, keyboard poses, custom handoffs, affinity, and accessories. The Windows desktop interface still needs a test on a Windows device.

Implementation references: [Windows PowerShell Add-Type](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/add-type?view=powershell-5.1) and [GetAsyncKeyState](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-getasynckeystate).
