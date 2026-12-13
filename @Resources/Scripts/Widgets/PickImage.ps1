# PickImage.ps1 - opens a file dialog and saves the chosen picture as the widget background
param([string]$VarFile, [string]$Rainmeter, [string]$Config)

Add-Type -AssemblyName System.Windows.Forms

$owner = New-Object System.Windows.Forms.Form -Property @{ TopMost = $true }
$dlg = New-Object System.Windows.Forms.OpenFileDialog
$dlg.Title = 'Choose a square (1:1) background image'
$dlg.Filter = 'Images (*.png;*.jpg;*.jpeg;*.bmp;*.gif)|*.png;*.jpg;*.jpeg;*.bmp;*.gif|All files (*.*)|*.*'
$dlg.InitialDirectory = [Environment]::GetFolderPath('MyPictures')

if ($dlg.ShowDialog($owner) -eq [System.Windows.Forms.DialogResult]::OK) {
    $path = $dlg.FileName
    $cmd = "[!WriteKeyValue Variables BackgroundImage `"$path`" `"$VarFile`"][!Refresh `"$Config`"]"
    Start-Process -FilePath $Rainmeter -ArgumentList $cmd
}
$owner.Dispose()
