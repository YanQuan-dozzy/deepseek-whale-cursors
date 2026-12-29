# SPDX-License-Identifier: GPL-3.0-only
# Windows PowerShell 5.1 / current user only.
param(
    [Parameter(Mandatory=$true)][ValidateSet('Motion','Static','Resize','Restore','Check')][string]$Action,
    [ValidateRange(32,128)][int]$Size
)
$ErrorActionPreference = 'Stop'
$roles = @('Arrow','Help','AppStarting','Wait','Crosshair','IBeam','NWPen','No','SizeNS','SizeWE','SizeNWSE','SizeNESW','SizeAll','UpArrow','Hand','Pin','Person')
$animated = @('Arrow','Hand','Wait','AppStarting')
$themes = @('DeepSeek - Whale Closeup (Motion)','DeepSeek - Whale Closeup (Static)')
$dir = Join-Path $env:LOCALAPPDATA 'DeepSeek-WhaleCloseup'
$backup = Join-Path $dir 'before.xml'
$sizeBackup = Join-Path $dir 'before-size.xml'
$accessPath = 'SOFTWARE\Microsoft\Accessibility'
$keyPath = 'Control Panel\Cursors'
$names = @('','Scheme Source') + $roles + $themes
$sourceNames = @($roles | ForEach-Object { $_ + '.cur' }) + @($animated | ForEach-Object { $_ + '.ani' })

function Get-WhaleFile ($name) {
    $folder = if ($name.EndsWith('.ani')) { 'Motion' } else { 'Cursors' }
    return (Join-Path (Join-Path $PSScriptRoot $folder) $name)
}
function Get-WhaleState {
    $main = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($keyPath)
    $schemes = $main.OpenSubKey('Schemes')
    try {
        foreach ($name in $names) {
            $key = if ($themes -contains $name) { $schemes } else { $main }
            $kind = 'Missing'
            $value = $null
            if ($null -ne $key -and $key.GetValueNames() -contains $name) {
                $kind = $key.GetValueKind($name).ToString()
                $value = $key.GetValue($name,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            }
            [pscustomobject]@{Name=$name; Kind=$kind; Value=$value}
        }
    } finally {
        if ($null -ne $schemes) { $schemes.Close() }
        $main.Close()
    }
}
function New-WhaleState ([int]$index) {
    $paths = @()
    foreach ($role in $roles) {
        $suffix = if ($animated -contains $role) { '.ani' } else { '.cur' }
        $paths += (Join-Path $dir ($role+$suffix))
    }
    $static = @($roles | ForEach-Object { Join-Path $dir ($_+'.cur') })
    $selected = if ($index -eq 0) { $paths } else { $static }
    [pscustomobject]@{Name='';Kind='String';Value=$themes[$index]}
    [pscustomobject]@{Name='Scheme Source';Kind='DWord';Value=1}
    for ($i=0;$i -lt $roles.Count;$i++) {
        [pscustomobject]@{Name=$roles[$i];Kind='String';Value=$selected[$i]}
    }
    [pscustomobject]@{Name=$themes[0];Kind='String';Value=($paths -join ',')}
    [pscustomobject]@{Name=$themes[1];Kind='String';Value=($static -join ',')}
}
function Test-WhaleState ($items) {
    if ($items.Count -ne $names.Count) { throw 'Invalid number of cursor entries.' }
    for ($i=0;$i -lt $names.Count;$i++) {
        $item = $items[$i]
        if ($item.Name -ne $names[$i] -or $item.Kind -notin @('Missing','String','ExpandString','DWord')) {
            throw 'Unexpected cursor backup format.'
        }
    }
}
function Get-WhaleSize {
    $main = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($keyPath)
    $access = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($accessPath)
    try {
        $step = $null
        if ($null -ne $access) { $step = $access.GetValue('CursorSize',$null) }
        $kind = if ($main.GetValueNames() -contains 'CursorBaseSize') { 'DWord' } else { 'Missing' }
        [pscustomobject]@{Name='CursorBaseSize';Kind=$kind;Value=$main.GetValue('CursorBaseSize',32);Step=$step}
    } finally {
        $main.Close()
        if ($null -ne $access) { $access.Close() }
    }
}
function Set-WhaleSize ($entry) {
    if ($entry.Name -ne 'CursorBaseSize' -or $entry.Kind -notin @('Missing','DWord') -or
        [int]$entry.Value -lt 1 -or [int]$entry.Value -gt 256) { throw 'Invalid pointer size backup.' }
    $pixels = [int]$entry.Value
    $main = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($keyPath,$true)
    $access = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($accessPath)
    try {
        if ($null -eq $entry.Step) { $access.DeleteValue('CursorSize',$false) }
        else { $access.SetValue('CursorSize',[int]$entry.Step,[Microsoft.Win32.RegistryValueKind]::DWord) }
        $main.SetValue('CursorBaseSize',$pixels,[Microsoft.Win32.RegistryValueKind]::DWord)
        if (-not [WhaleSettings]::SystemParametersInfoW(0x2029,0,[IntPtr]$pixels,3)) {
            throw 'Windows could not change the cursor size.'
        }
        if ($entry.Kind -eq 'Missing') { $main.DeleteValue('CursorBaseSize',$false) }
    } finally { $access.Close(); $main.Close() }
}
function Set-WhaleState ($items) {
    Test-WhaleState $items
    $main = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($keyPath,$true)
    $schemes = $main.CreateSubKey('Schemes')
    try {
        foreach ($item in $items) {
            $key = if ($themes -contains $item.Name) { $schemes } else { $main }
            if ($item.Kind -eq 'Missing') { $key.DeleteValue($item.Name,$false) }
            else { $key.SetValue($item.Name,$item.Value,[Microsoft.Win32.RegistryValueKind]$item.Kind) }
        }
    } finally {
        $schemes.Close()
        $main.Close()
    }
}
function Update-WhalePointers {
    if (-not [WhaleSettings]::SystemParametersInfoW(0x57,0,[IntPtr]::Zero,0)) {
        throw 'Windows could not refresh the mouse pointers.'
    }
}
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class WhaleSettings {
    [DllImport("user32.dll", SetLastError = true, ExactSpelling = true)]
    public static extern bool SystemParametersInfoW(uint action, uint param, IntPtr data, uint flags);
}
'@
$before = @(Get-WhaleState)
$priorSize = Get-WhaleSize
Test-WhaleState $before
if ($Action -in @('Motion','Static','Check')) {
    foreach ($file in $sourceNames) {
        $src = Get-WhaleFile $file
        if (-not (Test-Path -LiteralPath $src -PathType Leaf)) { throw "Missing cursor file $src" }
    }
}
if ($Action -ne 'Restore' -and -not $PSBoundParameters.ContainsKey('Size')) {
    if (-not ('WhaleMaid.SizePicker' -as [type])) {
        $pickerFile = Join-Path $PSScriptRoot 'SizePicker.cs'
        Add-Type -ReferencedAssemblies System.Drawing,System.Windows.Forms -TypeDefinition ([IO.File]::ReadAllText($pickerFile))
    }
    if ($Action -ne 'Check') {
        [System.Windows.Forms.Application]::EnableVisualStyles()
        $activeTheme = $before[2].Value -in @((Join-Path $dir 'Arrow.ani'),(Join-Path $dir 'Arrow.cur'))
        $motion = $Action -eq 'Motion' -or ($Action -eq 'Resize' -and ($before[2].Value -like '*.ani' -or -not $activeTheme))
        $dialog = [WhaleMaid.SizePicker]::new($PSScriptRoot,$Action,$motion,[int]$priorSize.Value,$activeTheme)
        try {
            if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) {
                Write-Host 'Cancelled. No changes made.'
                return
            }
            $Size = $dialog.Pixels
        } finally { $dialog.Dispose() }
    }
}
if ($Action -eq 'Check') {
    $roundTrip = [System.Management.Automation.PSSerializer]::Deserialize([System.Management.Automation.PSSerializer]::Serialize($before))
    Test-WhaleState $roundTrip
    foreach ($n in @(0,1)) {
        $test = @(New-WhaleState $n)
        Test-WhaleState $test
        $aniCount = @($test | Where-Object { $_.Name -in $roles -and $_.Value -like '*.ani' }).Count
        if ($aniCount -ne @(4,0)[$n]) { throw 'Invalid scheme.' }
        if ($test[19+$n].Value -ne (($test[2..18] | ForEach-Object { $_.Value }) -join ',')) { throw 'Incorrect cursor order.' }
    }
    Write-Host 'Verified both schemes, cursor paths and backup serialization. No changes made.'
    exit 0
}
$next = $null
$nextSize = $null
if ($Action -eq 'Restore') {
    if (Test-Path -LiteralPath $backup) { $next = @(Import-Clixml -LiteralPath $backup) }
    if (Test-Path -LiteralPath $sizeBackup) { $nextSize = Import-Clixml -LiteralPath $sizeBackup }
    if ($null -eq $next -and $null -eq $nextSize) { throw 'No previous pointer backup found for this Windows account.' }
} else {
    [void][IO.Directory]::CreateDirectory($dir)
    if ($Action -ne 'Resize') {
        foreach ($file in $sourceNames) {
            Copy-Item -LiteralPath (Get-WhaleFile $file) -Destination (Join-Path $dir $file) -Force
        }
        if (-not (Test-Path -LiteralPath $backup)) {
            $before | Export-Clixml -LiteralPath $backup -NoClobber
        }
        $saved = @(Import-Clixml -LiteralPath $backup)
        Test-WhaleState $saved
        $next = @(New-WhaleState ([int]($Action -eq 'Static')))
    }
    if (-not (Test-Path -LiteralPath $sizeBackup)) {
        $priorSize | Export-Clixml -LiteralPath $sizeBackup -NoClobber
    }
    $step = 1 + [Math]::Round(($Size - 32)/16.0, [MidpointRounding]::AwayFromZero)
    $nextSize = [pscustomobject]@{Name='CursorBaseSize';Kind='DWord';Value=$Size;Step=[int]$step}
}
if ($null -ne $next) { Test-WhaleState $next }
try {
    if ($null -ne $next) { Set-WhaleState $next }
    if ($null -ne $nextSize) { Set-WhaleSize $nextSize }
    Update-WhalePointers
} catch {
    $cause = $_
    if ($null -ne $next) { Set-WhaleState $before }
    if ($null -ne $nextSize) { Set-WhaleSize $priorSize }
    Update-WhalePointers
    throw $cause
}
if ($Action -eq 'Restore') {
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
    if ($null -ne $next) { Rename-Item -LiteralPath $backup -NewName ('before-'+$stamp+'.xml') }
    if ($null -ne $nextSize) { Rename-Item -LiteralPath $sizeBackup -NewName ('before-size-'+$stamp+'.xml') }
    Write-Host 'Previous mouse pointers restored.'
} elseif ($Action -eq 'Resize') {
    Write-Host "Pointer size set to $Size px. Current scheme preserved."
} else {
    Write-Host "Applied DeepSeek - Whale Closeup ($Action) at $Size px. Previous scheme saved in $backup"
}
