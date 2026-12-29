# SPDX-License-Identifier: GPL-3.0-only
# Exercise the installer with a memory-only registry substitute, no desktop refresh.
param([switch]$Closeup)
$ErrorActionPreference = 'Stop'
$themeName = if ($Closeup) { 'DeepSeek-WhaleCloseup' } else { 'DeepSeek-WhaleMaid' }
$root = (Resolve-Path -LiteralPath (Join-Path (Split-Path $PSScriptRoot -Parent) $themeName)).Path
$work = Join-Path $PSScriptRoot ('cache\test-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$code=Get-Content -Raw -LiteralPath (Join-Path $root 'Theme.ps1')
$code=$code.Replace('[Microsoft.Win32.Registry]::CurrentUser','[SandboxHive]::CurrentUser')
$code=$code.Replace('$env:LOCALAPPDATA','$env:WHALE_TEST_ROOT')
$code=$code.Replace('$PSScriptRoot','$env:WHALE_TEST_PACKAGE')
$begin=$code.IndexOf('Add-Type -TypeDefinition')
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
                if ($testOK) { $dialog.AcceptButton.PerformClick() }
                else { $dialog.CancelButton.PerformClick() }
            } catch {
                $dialog.Tag = $_.Exception.Message
                $dialog.Close()
            }
        })
'@
$code = $code.Replace('if ($dialog.ShowDialog()',($exercise + [Environment]::NewLine + 'if ($dialog.ShowDialog()'))
$code = $code.Replace('$dialog.Dispose()', '$dialog.Dispose(); if ($dialog.Tag) { throw $dialog.Tag }')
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
    $begin = $first.IndexOf('Add-Type -TypeDefinition')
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
$testRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot 'cache'))
$target = (Resolve-Path -LiteralPath $work).Path
if ((Split-Path -Parent $target) -eq $testRoot -and (Split-Path -Leaf $target) -match '^test-[a-f0-9]{32}$') {
    Remove-Item -LiteralPath $target -Recurse -Force
}
