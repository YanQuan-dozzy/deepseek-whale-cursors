# SPDX-License-Identifier: GPL-3.0-only
# Exercise the installer with a memory-only registry substitute, no desktop refresh.
param([switch]$Closeup, [string]$Theme)
$ErrorActionPreference = 'Stop'
$themeName = if ($Closeup) { 'DeepSeek-WhaleCloseup' } else { 'DeepSeek-WhaleMaid' }
$catalog = Get-Content -Encoding UTF8 -Raw -LiteralPath (Join-Path $PSScriptRoot '..\themes.json') | ConvertFrom-Json
if ($Theme) {
    if ($Closeup -or $Theme -cnotin $catalog.PSObject.Properties.Name) { throw 'Use a theme name from themes.json or -Closeup.' }
    $themeName = $Theme
    $Closeup = $themeName -eq 'DeepSeek-WhaleCloseup'
}
$root = (Resolve-Path -LiteralPath (Join-Path (Split-Path $PSScriptRoot -Parent) $themeName)).Path
$work = Join-Path $PSScriptRoot ('cache\test-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$code=Get-Content -Raw -LiteralPath (Join-Path $root 'Theme.ps1')
$code=$code.Replace('[Microsoft.Win32.Registry]::CurrentUser','[SandboxHive]::CurrentUser')
$code=$code.Replace('$env:LOCALAPPDATA','$env:WHALE_TEST_ROOT')
$code=$code.Replace('$PSScriptRoot','$env:WHALE_TEST_PACKAGE')
$begin=$code.IndexOf('if (-not (''WhaleSettings'' -as [type])) {')
$end=$code.IndexOf('$before = @(Get-WhaleState)')
if ($begin -lt 0 -or $end -le $begin) { throw 'Unable to isolate test' }
$code=$code.Remove($begin,$end-$begin)
if ($code -match 'user32|HKCU|Microsoft.Win32.Registry\]|LOCALAPPDATA|Set-ItemProperty|reg.exe') {throw 'Unsandboxed test!'}
$exercise=@'
        $dialog.ShowInTaskbar=$false
        $dialog.StartPosition='Manual'
        $dialog.Opacity=0
        $dialog.Location=[System.Drawing.Point]::new(-2800,-1300)
        $dialog.Add_Shown({
            try {
                $expected = if ($activeTheme) { $priorSize.Value } else { 48 }
                if ($dialog.Pixels -ne $expected) { throw 'Incorrect initial selection.' }
                $options = @($dialog.Controls | Where-Object {$_.Text -match '^[0-9]+$' -and $_ -is [System.Windows.Forms.Button]})
                if ($options.Count -ne 8) {throw 'Eight presets expected'}
                foreach($b in $options) {
                    $b.PerformClick()
                    if ($dialog.Pixels -ne [int]$b.Text) {throw 'Size button failed'}
                }
                $inputBox = $dialog.Controls | Where-Object { $_ -is [System.Windows.Forms.NumericUpDown] }
                $inputBox.Value = $testPixels
                $preview = $dialog.Controls | Where-Object { $_.GetType().Name -eq 'SamplePanel' }
                $switch = $dialog.Controls | Where-Object { $_ -is [System.Windows.Forms.Button] -and $_.Width -eq 112 }
                $switch.PerformClick()
                if (-not $preview.Dark -or $dialog.Pixels -ne $testPixels) {throw 'Custom size or background failed'}
                $dialog.Refresh()
                if ($openEditor) { $dialog.Controls.Find('Edit',$true)[0].PerformClick() }
                elseif ($testOK) { $dialog.AcceptButton.PerformClick() }
                else { $dialog.CancelButton.PerformClick() }
            } catch {
                $dialog.Tag = $_.Exception.Message
                $dialog.Close()
            }
        })
'@
$code = $code.Replace('if ($dialog.ShowDialog()',($exercise + [Environment]::NewLine + 'if ($dialog.ShowDialog()'))
$code = $code.Replace('$dialog.Dispose()', '$dialog.Dispose(); if ($dialog.Tag) { throw $dialog.Tag }')
$exerciseEdit=@'
        $editor.ShowInTaskbar=$false
        $editor.StartPosition='Manual'
        $editor.Location=[System.Drawing.Point]::new(-2800,-1300)
        $editor.Opacity=0
        $editor.Add_Shown({
            try {
                $ui=$editor.Controls
                if ($ui['Roles'].Items.Count -ne 17 -or $ui['Apply'].Enabled) {throw 'Invalid initial editor state'}
                $ui['Roles'].SelectedIndex=14
                $ui['Style'].SelectedIndex=2
                $ui['Pixels'].Value=36
                $ui['Roles'].SelectedIndex=5
                $ui['Pixels'].Value=24
                $ui['Roles'].SelectedIndex=14
                if ($ui['Style'].SelectedIndex -ne 2 -or $ui['Pixels'].Value -ne 36) {throw 'Lost pending edits'}
                $ui['Undo'].PerformClick()
                if ($model.ChangedCount -ne 1 -or $model.Items[14].Dirty -or $model.Items[5].Pixels -ne 24) {throw 'Undo affected another role'}
                $ui['Roles'].SelectedIndex=0
                $ui['Background'].PerformClick()
                $editor.Refresh()
                if ($testOK) { $ui['Apply'].PerformClick() }
                else { $editor.CancelButton.PerformClick() }
            } catch {
                $editor.Tag = $_.Exception.Message
                $editor.Close()
            }
        })
'@
$code = $code.Replace('if ($editor.ShowDialog()',($exerciseEdit + [Environment]::NewLine + 'if ($editor.ShowDialog()'))
$code = $code.Replace('$editor.Dispose()', '$editor.Dispose(); if ($editor.Tag) { throw $editor.Tag }')
$env:WHALE_TEST_ROOT=$work
$env:WHALE_TEST_PACKAGE=$root
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using Microsoft.Win32;
public sealed class SandboxHive {
    public static readonly SandboxHive CurrentUser = new SandboxHive();
    private Dictionary<string, SandboxHive> children = new Dictionary<string, SandboxHive>();
    private Dictionary<string, object> values = new Dictionary<string, object>();
    private Dictionary<string, RegistryValueKind> kinds = new Dictionary<string, RegistryValueKind>();
    public void Close() {}
    public SandboxHive CreateSubKey(string name) {
        if (!children.ContainsKey(name)) children[name] = new SandboxHive();
        return children[name];
    }
    public SandboxHive OpenSubKey(string name) {return children.ContainsKey(name) ? children[name] : null;}
    public SandboxHive OpenSubKey(string name, bool write) {return OpenSubKey(name);}
    public string[] GetValueNames() {var keys=new string[values.Count];values.Keys.CopyTo(keys,0);return keys;}
    public RegistryValueKind GetValueKind(string name) {return kinds[name];}
    public object GetValue(string name, object fallback, RegistryValueOptions options) {return values[name];}
    public object GetValue(string name, object fallback) {return values.ContainsKey(name) ? values[name] : fallback;}
    public object GetValue(string name) {return values.ContainsKey(name) ? values[name] : null;}
    public void SetValue(string name, object value, RegistryValueKind kind) {values[name]=value;kinds[name]=kind;}
    public void DeleteValue(string name, bool emit) {values.Remove(name);kinds.Remove(name);}
}
public static class WhaleSettings {
    public static bool FailOnce = false;
    public static bool SystemParametersInfoW(uint a, uint b, IntPtr c, uint d) {
        if(a==0x2029) return c.ToInt32()>=1 && c.ToInt32()<=256 && d==3;
        if(FailOnce){FailOnce=false;return false;}
        return a == 0x57;
    }
}
'@
$original = [SandboxHive]::CurrentUser.CreateSubKey('Control Panel\Cursors')
$original.SetValue('','Test User','String')
$original.SetValue('Scheme Source',2,'DWord')
$original.SetValue('Arrow','%SystemRoot%\Cursors\Example.cur','ExpandString')
$original.SetValue('IBeam','','String')
$original.SetValue('CursorBaseSize',40,'DWord')
$access = [SandboxHive]::CurrentUser.CreateSubKey('SOFTWARE\Microsoft\Accessibility')
$run = [scriptblock]::Create($code)
$backup = Join-Path (Join-Path $work $themeName) 'before.xml'
$sizeBackup = Join-Path (Join-Path $work $themeName) 'before-size.xml'
& $run Motion -Size 48
if ($original.GetValue('Arrow') -notlike '*Arrow.ani') {throw 'Motion scheme is not active'}
if ($original.GetValue('CursorBaseSize') -ne 48 -or $access.GetValue('CursorSize') -ne 2) {throw 'Size was not set'}
$text = Get-Content -Raw -LiteralPath $backup
$sizeText = Get-Content -Raw -LiteralPath $sizeBackup
foreach ($n in @(32,40,48,56,64,80,96,128,51)) {
    & $run Resize -Size $n
    if ($original.GetValue('CursorBaseSize') -ne $n -or $original.GetValue('Arrow') -notlike '*Arrow.ani') {throw 'Resize changed the scheme'}
}
& $run Static -Size 64
if ($original.GetValue('Arrow') -notlike '*Arrow.cur') {throw 'Static scheme is not active'}
if ($text -ne (Get-Content -Raw -LiteralPath $backup)) {throw 'Backup overwritten'}
if ($sizeText -ne (Get-Content -Raw -LiteralPath $sizeBackup)) {throw 'Size backup overwritten'}
[WhaleSettings]::FailOnce = $true
try { & $run Motion -Size 96; throw 'Expected a simulated error' } catch {
    if ($_.Exception.Message -notlike '*could not refresh*'){throw}
}
if ($original.GetValue('Arrow') -notlike '*Arrow.cur' -or $original.GetValue('CursorBaseSize') -ne 64) {throw 'Rollback error'}
& $run Restore
if ($original.GetValue('Arrow') -ne '%SystemRoot%\Cursors\Example.cur' -or $original.GetValueKind('Arrow') -ne 'ExpandString') {throw 'ExpandString restore error'}
if ($original.GetValue('') -ne 'Test User' -or $original.GetValue('Scheme Source') -ne 2) {throw 'Previous scheme lost'}
if ($original.GetValueNames().Count -ne 5 -or $original.GetValue('CursorBaseSize') -ne 40) {throw 'Unexpected settings changed'}
if ($original.OpenSubKey('Schemes').GetValueNames().Count -ne 0) {throw 'Scheme names were not removed'}
if (Test-Path -LiteralPath $backup) {throw 'Old backup was not archived'}
if ((Test-Path -LiteralPath $sizeBackup) -or $null -ne $access.GetValue('CursorSize')) {throw 'Size was not restored'}
$original.DeleteValue('CursorBaseSize',$false)
$access.SetValue('CursorSize',1,'DWord')
& $run Resize -Size 60
& $run Restore
if ($null -ne $original.GetValue('CursorBaseSize') -or $access.GetValue('CursorSize') -ne 1) {throw 'Size-only restore error'}
Write-Host 'Simulated install, all sizes, switch, rollback, full restore and size-only restore passed.'
$original.SetValue('CursorBaseSize',32,'DWord')
$testOK=$false
$testPixels=55
& $run Motion
if ((Test-Path -LiteralPath $backup) -or (Test-Path -LiteralPath $sizeBackup) -or $original.GetValue('CursorBaseSize') -ne 32) {throw 'Cancellation wrote settings'}
$testOK=$true
& $run Motion
if ($original.GetValue('CursorBaseSize') -ne 55 -or $original.GetValue('Arrow') -notlike '*Arrow.ani') {throw 'Picker installation failed'}
$testPixels=48
& $run Resize
if ($original.GetValue('CursorBaseSize') -ne 48 -or $original.GetValue('Arrow') -notlike '*Arrow.ani') {throw 'Picker resize failed'}
$testPixels=60
& $run Static
if ($original.GetValue('CursorBaseSize') -ne 60 -or $original.GetValue('Arrow') -notlike '*Arrow.cur') {throw 'Static picker failed'}
& $run Restore
if ($original.GetValue('CursorBaseSize') -ne 32 -or $original.GetValue('Arrow') -ne '%SystemRoot%\Cursors\Example.cur') {throw 'Picker restore error'}
Write-Host 'Windows Forms cancel / preset / custom / background / apply / resize / restore tests passed.'
if ($Closeup) {
    $firstRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\DeepSeek-WhaleMaid')).Path
    $first = Get-Content -Raw -LiteralPath (Join-Path $firstRoot 'Theme.ps1')
    $first = $first.Replace('[Microsoft.Win32.Registry]::CurrentUser','[SandboxHive]::CurrentUser').Replace('$env:LOCALAPPDATA','$env:WHALE_TEST_ROOT').Replace('$PSScriptRoot','$env:WHALE_TEST_FULL')
    $begin = $first.IndexOf('if (-not (''WhaleSettings'' -as [type])) {')
    $end = $first.IndexOf('$before = @(Get-WhaleState)')
    if ($begin -lt 0 -or $end -le $begin) {throw 'Cannot isolate full-body test'}
    $first = $first.Remove($begin,$end-$begin)
    if ($first -match 'user32|HKCU|Microsoft.Win32.Registry\]|LOCALAPPDATA|Set-ItemProperty|reg.exe') {throw 'Unsandboxed test!'}
    $env:WHALE_TEST_FULL = $firstRoot
    $runFull=[scriptblock]::Create($first)
    & $runFull Motion -Size 64
    $firstPath=$original.GetValue('Arrow')
    $firstData=Get-Content -Raw -LiteralPath (Join-Path $work 'DeepSeek-WhaleMaid\before.xml')
    & $run Motion -Size 48
    if ($original.GetValue('Arrow') -eq $firstPath -or $original.OpenSubKey('Schemes').GetValueNames().Count -ne 4) {throw 'The two themes collided'}
    if ($firstData -ne (Get-Content -Raw -LiteralPath (Join-Path $work 'DeepSeek-WhaleMaid\before.xml'))) {throw 'Original backup changed'}
    & $run Static -Size 56
    & $run Restore
    if ($original.GetValue('Arrow') -ne $firstPath -or $original.GetValue('CursorBaseSize') -ne 64 -or $original.OpenSubKey('Schemes').GetValueNames().Count -ne 2) {throw 'Could not restore first theme'}
    & $runFull Restore
    if ($original.GetValue('CursorBaseSize') -ne 32 -or $original.GetValue('') -ne 'Test User') {throw 'Original state lost'}
    Write-Host 'Two themes coexist. Closeup to full-body to original restore passed.'
}
$ids = @('Arrow','Help','AppStarting','Wait','Crosshair','IBeam','NWPen','No','SizeNS','SizeWE','SizeNWSE','SizeNESW','SizeAll','UpArrow','Hand','Pin','Person')
function Read-EditorState {
    [string[]]$paths = @($ids | ForEach-Object { [string]$original.GetValue($_) })
    [WhaleTools.PointerSet]::new($root,$themeName,$work,$ids,$paths,$original.GetValue('CursorBaseSize'))
}
function Get-RolePaths { $ids | ForEach-Object { [string]$original.GetValue($_) } }
$testOK=$false
& $run Edit
if ((Test-Path -LiteralPath $backup) -or (Test-Path -LiteralPath $sizeBackup)) {throw 'Editor cancellation wrote settings'}
& $run Motion -Size 48
$baseline = @(Get-RolePaths)
# Each generation of the editor can discover a different set of sibling themes.
$gallery = $catalog.$themeName.gallery
$expected = @($catalog.PSObject.Properties | Where-Object {
    if ($gallery -eq 'AI-Gijinka-Vol2') { $_.Value.gallery }
    else { $_.Value.gallery -eq $gallery }
} | ForEach-Object { $_.Name })
$editorState = Read-EditorState
$options = @($editorState.Items[0].Options | Where-Object { $_.Family -ne 'System' -and $_.Path -like '*.ani' })
$discovered = @($options | ForEach-Object { Split-Path -Leaf (Split-Path -Parent (Split-Path -Parent $_.Path)) })
if (Compare-Object $expected $discovered) { throw "Incorrect theme list for $themeName" }
Write-Host "Editor found $($discovered.Count) themes for $themeName."
$legacy = @(Import-Clixml -LiteralPath $backup)[0..20]
$legacy | Export-Clixml -LiteralPath $backup
$text = Get-Content -Raw -LiteralPath $backup
& $run Edit -Role Hand -Style Static
if ($original.GetValue('Hand') -notlike '*48-48.cur') {throw 'Style-only edit lost the size'}
for ($i=0; $i -lt 17; $i++) {
    if ($i -ne 14 -and $original.GetValue($ids[$i]) -cne $baseline[$i]) {throw 'Style edit touched a different role'}
}
$openEditor=$true
$testOK=$true
& $run Resize
$openEditor=$false
if ($original.GetValue('IBeam') -notlike '*24-48.cur' -or $original.GetValue('Hand') -notlike '*48-48.cur') {throw 'Resize shortcut or editor failed'}
& $run Edit -Role Arrow -Size 64
$view=Read-EditorState
for ($i=0; $i -lt 17; $i++) {
    $expected=if ($i -eq 0) {64} elseif ($i -eq 5) {24} else {48}
    if ($view.Items[$i].Pixels -ne $expected) {throw "Incorrect independent size for $($ids[$i])"}
}
if ($original.GetValue('Arrow') -notlike '*64-64.ani' -or $original.GetValue('Hand') -notlike '*48-64.cur') {throw 'Size-only edit changed style'}
# Check the actual 48 px pixels and hotspot in the 64 px file, not just its name.
$hand=[IO.File]::ReadAllBytes($original.GetValue('Hand'))
$srcHand=[IO.File]::ReadAllBytes((Join-Path $root 'Cursors\Hand.cur'))
$entry=6+16*2
$offset=[BitConverter]::ToInt32($srcHand,$entry+12)+40
if ($hand[6] -ne 64 -or $hand[7] -ne 64 -or $srcHand[$entry] -ne 48 -or
    [BitConverter]::ToUInt32($hand,10) -ne [BitConverter]::ToUInt32($srcHand,$entry+4)) {throw 'Cursor hotspot or canvas changed'}
$expectedPlane=[byte[]]::new(64*64*4)
for ($i=0;$i -lt 48;$i++) {
    [Array]::Copy($srcHand,$offset+$i*48*4,$expectedPlane,(16+$i)*64*4,48*4)
}
if ([Convert]::ToBase64String($expectedPlane) -cne [Convert]::ToBase64String($hand,62,$expectedPlane.Length)) {throw 'Incorrect pixels or transparent padding'}
$customName=$original.GetValue('')
if ($customName -notlike '* (Custom)' -or $original.OpenSubKey('Schemes').GetValue($customName) -cne ((Get-RolePaths) -join ',')) {throw 'Invalid custom scheme'}
$other=if ($Closeup) {'DeepSeek-WhaleMaid'} else {'DeepSeek-WhaleCloseup'}
$file=Join-Path (Split-Path $root -Parent) "$other\Motion\Wait.ani"
& $run Edit -Role Wait -CursorFile $file -Size 40
$view=Read-EditorState
if ($view.Items[3].Pixels -ne 40 -or (Get-FileHash $view.Items[3].Initial.Path).Hash -ne (Get-FileHash $file).Hash) {throw 'File import lost the original'}
$ani=[IO.File]::ReadAllBytes($original.GetValue('Wait'))
$sourceAni=[IO.File]::ReadAllBytes($file)
$ratesEnd=64+[BitConverter]::ToInt32($sourceAni,60)
if ([Convert]::ToBase64String($ani,8,$ratesEnd-8) -cne [Convert]::ToBase64String($sourceAni,8,$ratesEnd-8)) {throw 'Animation timing changed'}
$snapshot = (Get-RolePaths) -join ','
try { & $run Edit -Role IBeam -Style Motion; throw 'Unsupported motion accepted' } catch {
    if ($_.Exception.InnerException -isnot [ArgumentException]) {throw}
}
[WhaleSettings]::FailOnce=$true
try { & $run Edit -Role Arrow -Size 80; throw 'Expected refresh error' } catch {
    if ($_.Exception.Message -notlike '*could not refresh*') {throw}
}
if (((Get-RolePaths) -join ',') -cne $snapshot -or $original.GetValue('CursorBaseSize') -ne 64) {throw 'Mixed scheme rollback failed'}
& $run Resize -Size 56
$view=Read-EditorState
if (@($view.Items | Where-Object {$_.Pixels -ne 56}).Count -or $original.GetValue('Wait') -notlike '*56-56.ani') {throw 'Uniform resize lost a style or size'}
if ($text -cne (Get-Content -Raw -LiteralPath $backup)) {throw 'Legacy backup overwritten'}
& $run Restore
if ($original.GetValue('CursorBaseSize') -ne 32 -or $original.GetValue('') -ne 'Test User' -or $original.OpenSubKey('Schemes').GetValueNames().Count) {throw 'Legacy restore failed'}
Write-Host 'Independent styles, sizes, GUI, undo, import, rollback, uniform resize and legacy restore passed.'
$testRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot 'cache'))
$target = (Resolve-Path -LiteralPath $work).Path
if ((Split-Path -Parent $target) -eq $testRoot -and (Split-Path -Leaf $target) -match '^test-[a-f0-9]{32}$') {
    Remove-Item -LiteralPath $target -Recurse -Force
}
