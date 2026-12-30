# SPDX-License-Identifier: GPL-3.0-only
# Windows PowerShell 5.1 / current user only.
param(
    [Parameter(Mandatory=$true)][ValidateSet('Motion','Static','Resize','Restore','Check','Edit')][string]$Action,
    [ValidateRange(16,128)][int]$Size,
    [string]$Role,
    [ValidateSet('Keep','Motion','Static','Windows','File')][string]$Style = 'Keep',
    [string]$CursorFile
)
$ErrorActionPreference = 'Stop'
if ($Action -ne 'Edit' -and ($Role -or $CursorFile -or $PSBoundParameters.ContainsKey('Style'))) {
    throw 'Use -Action Edit with -Role, -Style or -CursorFile.'
}
if ($Action -ne 'Edit' -and $PSBoundParameters.ContainsKey('Size') -and $Size -lt 32) {
    throw 'Whole-theme size must be between 32 and 128.'
}
$roles = @('Arrow','Help','AppStarting','Wait','Crosshair','IBeam','NWPen','No','SizeNS','SizeWE','SizeNWSE','SizeNESW','SizeAll','UpArrow','Hand','Pin','Person')
$animated = @('Arrow','Hand','Wait','AppStarting')
$themes = @('MiniMax - Studio Full Body (Motion)','MiniMax - Studio Full Body (Static)')
$custom = 'MiniMax - Studio Full Body (Custom)'
$family = 'MiniMax-StudioFull'
$dir = Join-Path $env:LOCALAPPDATA 'MiniMax-StudioFull'
$backup = Join-Path $dir 'before.xml'
$sizeBackup = Join-Path $dir 'before-size.xml'
$accessPath = 'SOFTWARE\Microsoft\Accessibility'
$keyPath = 'Control Panel\Cursors'
$themeKeys = $themes + $custom
$names = @('','Scheme Source') + $roles + $themeKeys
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
            $key = if ($themeKeys -contains $name) { $schemes } else { $main }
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
    $before[-1]
}
function Import-WhaleBackup {
    $entries = @(Import-Clixml -LiteralPath $backup)
    # Before the individual editor existed, backups had no Custom scheme.
    if ($entries.Count -eq $names.Count-1) {
        $entries += [pscustomobject]@{Name=$custom;Kind='Missing';Value=$null}
    }
    Test-WhaleState $entries
    $entries
}
function New-WhaleCustomState ([string[]]$paths) {
    if ($paths.Count -ne $roles.Count) {throw 'Incomplete cursor selection.'}
    $state = $before.Clone()
    $state[0] = [pscustomobject]@{Name='';Kind='String';Value=$custom}
    $state[1] = [pscustomobject]@{Name='Scheme Source';Kind='DWord';Value=1}
    for ($i=0;$i -lt $roles.Count;$i++) {
        if ($paths[$i] -cne [string]$before[$i+2].Value) {
            $state[$i+2] = [pscustomobject]@{Name=$roles[$i];Kind='String';Value=$paths[$i]}
        }
    }
    $state[-1] = [pscustomobject]@{Name=$custom;Kind='ExpandString';Value=($paths -join ',')}
    $state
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
function Set-WhaleState ($items,$previous) {
    Test-WhaleState $items
    $main = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($keyPath,$true)
    $schemes = $main.CreateSubKey('Schemes')
    try {
        for ($i=0; $i -lt $items.Count; $i++) {
            $item = $items[$i]
            if ($null -ne $previous -and $previous[$i].Kind -eq $item.Kind -and $previous[$i].Value -ceq $item.Value) {continue}
            $key = if ($themeKeys -contains $item.Name) { $schemes } else { $main }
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
if (-not ('WhaleSettings' -as [type])) {
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class WhaleSettings {
    [DllImport("user32.dll", SetLastError = true, ExactSpelling = true)]
    public static extern bool SystemParametersInfoW(uint action, uint param, IntPtr data, uint flags);
}
'@
}
$before = @(Get-WhaleState)
$priorSize = Get-WhaleSize
Test-WhaleState $before
if ($Action -in @('Motion','Static','Check')) {
    foreach ($file in $sourceNames) {
        $src = Get-WhaleFile $file
        if (-not (Test-Path -LiteralPath $src -PathType Leaf)) { throw "Missing cursor file $src" }
    }
}
if ($Action -in @('Resize','Motion','Static','Check') -and -not $PSBoundParameters.ContainsKey('Size')) {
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
            if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::Retry) {
                $Action = 'Edit'
            } elseif ($dialog.DialogResult -eq [System.Windows.Forms.DialogResult]::OK) {
                $Size = $dialog.Pixels
            } else {
                Write-Host 'Cancelled. No changes made.'
                return
            }
        } finally { $dialog.Dispose() }
    }
}
$customPaths = $null
$mixed = @($before[2..18] | Where-Object { $_.Value -like '*\AI-GijinkaCursors\Items\*' }).Count -gt 0
if ($Action -in @('Edit','Check') -or ($Action -eq 'Resize' -and $mixed)) {
    if (-not ('WhaleTools.PointerSet' -as [type])) {
        $editorFile = Join-Path $PSScriptRoot 'PointerEditor.cs'
        Add-Type -ReferencedAssemblies System.Drawing,System.Windows.Forms,System.Core -TypeDefinition ([IO.File]::ReadAllText($editorFile))
    }
    if ($Action -ne 'Check') {
        if ($priorSize.Value -lt 16 -or $priorSize.Value -gt 128) {throw 'Set the system cursor size between 16 and 128 px before editing.'}
        [string[]]$paths = @($before[2..18] | ForEach-Object { [string]$_.Value })
        $model = [WhaleTools.PointerSet]::new($PSScriptRoot,$family,$env:LOCALAPPDATA,$roles,$paths,[int]$priorSize.Value)
        if ($Action -eq 'Resize') {
            foreach ($item in $model.Items) { $item.Pixels = $Size }
        } elseif ($Role) {
            if ($Role -notin $roles) {throw "Unknown cursor role: $Role"}
            if ($CursorFile) {
                if ($Style -notin @('Keep','File')) {throw 'Use -Style File with -CursorFile.'}
                $Style = 'File'
                $CursorFile = (Resolve-Path -LiteralPath $CursorFile).Path
            }
            if ($Style -eq 'File' -and -not $CursorFile) {throw 'Provide -CursorFile for File style.'}
            $model.Select($Role,$Style,$Size,$CursorFile)
        } else {
            if ($CursorFile -or $PSBoundParameters.ContainsKey('Size') -or $PSBoundParameters.ContainsKey('Style')) {
                throw 'Specify -Role for single cursor options.'
            }
            [System.Windows.Forms.Application]::EnableVisualStyles()
            $editor = [WhaleTools.PointerEditor]::new($model,$family)
            try {
                if ($editor.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) {return}
                $customPaths = $editor.Prepared
            } finally { $editor.Dispose() }
        }
        if ($model.ChangedCount -eq 0) {return}
        if ($null -eq $customPaths) { $customPaths = $model.PrepareAll() }
        $canvas = $model.Canvas
        # A dialog may stay open while another app changes system settings.
        $current = @(Get-WhaleState)
        for ($i=0; $i -lt $before.Count; $i++) {
            if ($before[$i].Value -cne $current[$i].Value -or $before[$i].Kind -ne $current[$i].Kind) {
                throw 'The active cursor scheme changed. Reopen the editor.'
            }
        }
        if ((Get-WhaleSize).Value -ne $priorSize.Value) {throw 'Cursor size changed. Reopen the editor.'}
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
    if (Test-Path -LiteralPath $backup) { $next = @(Import-WhaleBackup) }
    if (Test-Path -LiteralPath $sizeBackup) { $nextSize = Import-Clixml -LiteralPath $sizeBackup }
    if ($null -eq $next -and $null -eq $nextSize) { throw 'No previous pointer backup found for this Windows account.' }
} else {
    [void][IO.Directory]::CreateDirectory($dir)
    if ($null -ne $customPaths) {
        $next = @(New-WhaleCustomState $customPaths)
        if (-not (Test-Path -LiteralPath $backup)) {
            $before | Export-Clixml -LiteralPath $backup -NoClobber
        }
        $null = @(Import-WhaleBackup)
    } elseif ($Action -ne 'Resize') {
        foreach ($file in $sourceNames) {
            Copy-Item -LiteralPath (Get-WhaleFile $file) -Destination (Join-Path $dir $file) -Force
        }
        if (-not (Test-Path -LiteralPath $backup)) {
            $before | Export-Clixml -LiteralPath $backup -NoClobber
        }
        $null = @(Import-WhaleBackup)
        $next = @(New-WhaleState ([int]($Action -eq 'Static')))
    }
    if (-not (Test-Path -LiteralPath $sizeBackup)) {
        $priorSize | Export-Clixml -LiteralPath $sizeBackup -NoClobber
    }
    $targetSize = if ($null -ne $customPaths) { $canvas } else { $Size }
    if ($null -eq $customPaths -or $targetSize -ne $priorSize.Value) {
        $step = 1 + [Math]::Round(($targetSize - 32)/16.0, [MidpointRounding]::AwayFromZero)
        $nextSize = [pscustomobject]@{Name='CursorBaseSize';Kind='DWord';Value=$targetSize;Step=[int]$step}
    }
}
if ($null -ne $next) { Test-WhaleState $next }
try {
    if ($null -ne $next) { Set-WhaleState $next $before }
    if ($null -ne $nextSize) { Set-WhaleSize $nextSize }
    Update-WhalePointers
} catch {
    $cause = $_
    if ($null -ne $next) { Set-WhaleState $before $next }
    if ($null -ne $nextSize) { Set-WhaleSize $priorSize }
    Update-WhalePointers
    throw $cause
}
if ($Action -eq 'Restore') {
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
    if ($null -ne $next) { Rename-Item -LiteralPath $backup -NewName ('before-'+$stamp+'.xml') }
    if ($null -ne $nextSize) { Rename-Item -LiteralPath $sizeBackup -NewName ('before-size-'+$stamp+'.xml') }
    Write-Host 'Previous mouse pointers restored.'
} elseif ($Action -eq 'Edit') {
    Write-Host "Updated $($model.ChangedCount) cursor(s). Saved scheme: $custom"
} elseif ($Action -eq 'Resize') {
    Write-Host "Pointer size set to $Size px. Current scheme preserved."
} else {
    Write-Host "Applied MiniMax - Studio Full Body ($Action) at $Size px. Previous scheme saved in $backup"
}
