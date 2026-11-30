@echo off
setlocal
for %%I in ("%~dp0..") do set "PAWSHIFT_ROOT=%%~fI"
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -WindowStyle Hidden -Command "$ErrorActionPreference='Stop'; try { $data=[IO.Path]::Combine($env:PAWSHIFT_ROOT,'Data'); [IO.Directory]::CreateDirectory($data) | Out-Null; [IO.File]::WriteAllText([IO.Path]::Combine($data,'stop-windows.signal'),[Guid]::NewGuid().ToString()) } catch { Add-Type -AssemblyName System.Windows.Forms; [System.Windows.Forms.MessageBox]::Show('Could not send the stop signal. Quit PawShift using its tray icon.','PawShift') | Out-Null; exit 1 }"
endlocal
