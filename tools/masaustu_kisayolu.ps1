# Masaüstüne "İMÜ ÜBYS" kısayolu ekler (UBYS_Baslat.bat'ı uygulama simgesiyle açar).
$root = Split-Path -Parent $PSScriptRoot
$desktop = [Environment]::GetFolderPath('Desktop')
$shell = New-Object -ComObject WScript.Shell
$link = $shell.CreateShortcut((Join-Path $desktop 'İMÜ ÜBYS.lnk'))
$link.TargetPath = Join-Path $root 'UBYS_Baslat.bat'
$link.WorkingDirectory = $root
$link.IconLocation = (Join-Path $root 'windows\runner\resources\app_icon.ico') + ',0'
$link.WindowStyle = 7  # komut penceresi küçültülmüş açılır
$link.Description = 'İMÜ ÜBYS (ders projesi)'
$link.Save()
Write-Host 'Masaüstüne "İMÜ ÜBYS" kısayolu eklendi.'
