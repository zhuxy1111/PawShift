# PawShift 1.1.0 for Windows

[Download the Windows ZIP](https://pawshift-pet-downloads.zhuxy.chatgpt.site/downloads/PawShift-Windows.zip) or [visit the download page](https://pawshift-pet-downloads.zhuxy.chatgpt.site/). If you enjoy the pets, [give PawShift a Star on GitHub](https://github.com/zhuxy1111/PawShift).

Double-click `Start-Windows.bat` in this folder (or the package's top-level Windows launcher). The complete package must stay together: this folder expects its sibling `Data` folder and the included `Assets` subfolder. First launch compiles the included C# source in memory using Windows PowerShell; no package downloads, administrator access, or installation are required.

This edition targets Windows 10/11 with Windows PowerShell 5.1 and .NET Framework. Keep the drive connected while PawShift is running. Quit from the pet's right-click menu, the pet house, or the notification-area icon before safely ejecting the drive. `Stop-Windows.bat` requests a graceful exit; allow the pet to disappear before ejecting.

- Choose one of six pets in the pet house. Closing the house keeps the desktop pet running.
- Drag the pet's body to move it. Click an eye to make it smile with its eyes closed. Double-click the body or click its name to open the house.
- Same-species switches have a paw-bump handoff. Cross-species switches show the dog swatting the cat, followed by a bandage. The pet you selected always takes over; a selected cat returns after its brief retreat.
- Wounded cats remain selectable. A first swat starts three hours of recovery. Each single pat on the injured cat’s body or eyes, or another dog swat while injured, removes five minutes from the remaining time. All five marks and three bandages disappear at zero. Closing the app does not pause recovery.
- Typing makes the pet tap its own keyboard. Polling observes key-down state only; it never reads or saves typed characters. Very short keystrokes between polls or input on Windows' secure desktop may not be observed.
- A second launch from the same folder opens the existing pet house. The stop launcher affects only the copy in this folder.

Windows settings and injury deadlines are stored in `Data/windows-state.json`, beside the app package, independently of the macOS state file. This lets the Windows version retain its settings when the folder is moved to another Windows PC; macOS and Windows do not share pet history.

The launchers use `-NoProfile -STA` and do not bypass execution policy. If an organization's application-control policy blocks PowerShell or in-memory compilation, the app cannot run under that policy without the organization's approval.

Validation: asset completeness, PNG dimensions/alpha, launcher formatting and source structure were checked on macOS. The Windows edition has not been compiled or run on a Windows machine in this environment.

Implementation references: [Windows PowerShell Add-Type](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/add-type?view=powershell-5.1) and [GetAsyncKeyState](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-getasynckeystate).
