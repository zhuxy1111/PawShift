@echo off
setlocal
for %%I in ("%~dp0..") do set "PAWSHIFT_ROOT=%%~fI"
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -STA -WindowStyle Hidden -Command "$ErrorActionPreference='Stop'; try { $root=$env:PAWSHIFT_ROOT; Add-Type -AssemblyName System.Windows.Forms,System.Drawing,System.Web.Extensions; $source=[IO.File]::ReadAllText([IO.Path]::Combine($root,'Windows\PawShift.cs')); $refs=@([System.Windows.Forms.Form].Assembly.Location,[System.Drawing.Bitmap].Assembly.Location,[System.Web.Script.Serialization.JavaScriptSerializer].Assembly.Location,[System.ComponentModel.Component].Assembly.Location); Add-Type -TypeDefinition $source -ReferencedAssemblies $refs; [PawShift.Program]::Run($root) } catch { Add-Type -AssemblyName System.Windows.Forms; [System.Windows.Forms.MessageBox]::Show(('PawShift could not start: '+$_.Exception.Message),'PawShift') | Out-Null; exit 1 }"
endlocal
