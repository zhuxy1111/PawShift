# PawShift 1.2.0 for Windows

[Download the Windows ZIP](https://github.com/zhuxy1111/PawShift/releases/latest/download/PawShift-Windows.zip) or [visit the download page](https://pawshift-pet-downloads.zhuxy.chatgpt.site/). If you enjoy the pets, [give PawShift a Star on GitHub](https://github.com/zhuxy1111/PawShift).

Double-click `Start-Windows.bat` in this folder (or the package's top-level Windows launcher). The complete package must stay together: this folder expects its sibling `Data` folder and the included `Assets` subfolder. First launch compiles the included C# source in memory using Windows PowerShell; no package downloads, administrator access, or installation are required.

This edition targets Windows 10/11 with Windows PowerShell 5.1 and .NET Framework. Keep the drive connected while PawShift is running. Quit from the pet's right-click menu, the pet house, or the notification-area icon before safely ejecting the drive. `Stop-Windows.bat` requests a graceful exit; allow the pet to disappear before ejecting.

- Choose one of six pets in the pet house. Closing the house keeps the desktop pet running.
- Drag the pet's body to move it. Click an eye to make it smile with its eyes closed. Double-click the body or click its name to open the house.
- Same-species switches have a paw-bump handoff. Cross-species switches show the dog swatting the cat, followed by a bandage. The pet you selected always takes over; a selected cat returns after its brief retreat.
- Wounded cats remain selectable. A first swat starts three hours of recovery. Each single pat on the injured cat’s body or eyes, or another dog swat while injured, removes five minutes from the remaining time. All five marks and three bandages disappear at zero. Closing the app does not pause recovery.
- Typing makes the pet tap its own keyboard. Polling observes key-down state only; it never reads or saves typed characters. Very short keystrokes between polls or input on Windows' secure desktop may not be observed.
- A second launch from the same folder opens the existing pet house. The stop launcher affects only the copy in this folder.

## Customize your companion

Select a pet and let its handoff finish. In the pet house, choose **Choose photo...** and pick a front-facing JPEG or PNG of your cat or dog. A centered face with a little space around it works best. PawShift crops the image to fit the doodled head and keeps the animated eyes, keyboard paws, and injury marks. **Remove photo** restores the original drawing. Both commands apply to the pet currently on duty.

Each single pat on a pet’s body or eyes adds **5 affinity**, whether the pet is healthy or injured. Every pet starts at zero and keeps its own score. At **100 affinity** (20 pats), **Bow** and **Necktie** become available in the **Accessory** menu. Pick one to wear it, or pick **None** to take it off. Keyboard taps and dog swats leave affinity unchanged. Further accessories are planned.

The app saves a local 600 × 480 PNG copy in `Data/Portraits/<petID>.png`. The original photo stays where you selected it. Copies of PawShift sharing the same portable `Data` folder on Mac and Windows can use the same portraits.

Windows settings, injury deadlines, affinity scores and accessory choices are stored in `Data/windows-state.json`. The Windows version keeps these settings when moved to another Windows PC. Mac keeps separate scores and equipped accessories. Existing 1.1.0 saves start with zero affinity and retain their selections and healing timers.

The launchers use `-NoProfile -STA` and do not bypass execution policy. If an organization's application-control policy blocks PowerShell or in-memory compilation, the app cannot run under that policy without the organization's approval.

The C# source compiled against .NET Framework 4.8 references on macOS. Model checks cover older saves, per-pet scores, unlocks, accessory choices, and healing during handoffs. The Windows desktop interface still needs a test on a Windows device.

Implementation references: [Windows PowerShell Add-Type](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/add-type?view=powershell-5.1) and [GetAsyncKeyState](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-getasynckeystate).
