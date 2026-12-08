Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# ============================================================
# Auto-Type - Pure PowerShell / SendKeys
# ============================================================

# Windows API declared in memory with Reflection.Emit. Unlike Add-Type with C# code,
# this needs no compiler and writes no temp files, so it also works inside a ps2exe .exe.
$asmBuilder = [System.Reflection.Emit.AssemblyBuilder]::DefineDynamicAssembly(
    (New-Object System.Reflection.AssemblyName("AutoTypeDyn")),
    [System.Reflection.Emit.AssemblyBuilderAccess]::Run)
$typeBuilder = $asmBuilder.DefineDynamicModule("AutoTypeDyn").DefineType(
    "NativeApi", "Public,Class,Sealed,Abstract")

function Add-NativeMethod {
    param([string]$Dll, [string]$Name, [type]$Return, [type[]]$Params)
    $mb = $typeBuilder.DefinePInvokeMethod(
        $Name, $Dll, "Public,Static,PinvokeImpl",
        [System.Reflection.CallingConventions]::Standard,
        $Return, $Params,
        [System.Runtime.InteropServices.CallingConvention]::Winapi,
        [System.Runtime.InteropServices.CharSet]::Auto)
    $mb.SetImplementationFlags($mb.GetMethodImplementationFlags() -bor [System.Reflection.MethodImplAttributes]::PreserveSig)
}

Add-NativeMethod "user32.dll" "GetWindow" ([IntPtr]) @([IntPtr], [uint32])
Add-NativeMethod "user32.dll" "IsWindowVisible" ([bool]) @([IntPtr])
Add-NativeMethod "user32.dll" "IsIconic" ([bool]) @([IntPtr])
Add-NativeMethod "user32.dll" "GetWindowTextLength" ([int]) @([IntPtr])
Add-NativeMethod "user32.dll" "GetWindowText" ([int]) @([IntPtr], [System.Text.StringBuilder], [int])
Add-NativeMethod "user32.dll" "GetWindowThreadProcessId" ([uint32]) @([IntPtr], [uint32].MakeByRefType())
Add-NativeMethod "user32.dll" "GetWindowLong" ([int]) @([IntPtr], [int])
Add-NativeMethod "user32.dll" "SetForegroundWindow" ([bool]) @([IntPtr])
Add-NativeMethod "user32.dll" "ShowWindow" ([bool]) @([IntPtr], [int])
Add-NativeMethod "user32.dll" "keybd_event" ([void]) @([byte], [byte], [uint32], [UIntPtr])
Add-NativeMethod "dwmapi.dll" "DwmGetWindowAttribute" ([int]) @([IntPtr], [int], [int].MakeByRefType(), [int])

$Native = $typeBuilder.CreateType()

function Invoke-ReleaseModifiers {
    # ALT, TAB, SHIFT, CTRL, LWIN
    foreach ($vk in 0x12, 0x09, 0x10, 0x11, 0x5B) {
        $Native::keybd_event([byte]$vk, [byte]0, [uint32]2, [UIntPtr]::Zero) # 2 = KEYEVENTF_KEYUP
    }
}

function Set-PreviousWindowFocus {
    param([IntPtr]$Self)

    $ownPid = [uint32]0
    [void]$Native::GetWindowThreadProcessId($Self, [ref]$ownPid)

    $h = $Native::GetWindow($Self, [uint32]2) # GW_HWNDNEXT: next window down the Z-order
    while ($h -ne [IntPtr]::Zero) {
        $cloaked = 0
        [void]$Native::DwmGetWindowAttribute($h, 14, [ref]$cloaked, 4)
        $isTool = ($Native::GetWindowLong($h, -20) -band 0x80) -ne 0 # WS_EX_TOOLWINDOW
        $winPid = [uint32]0
        [void]$Native::GetWindowThreadProcessId($h, [ref]$winPid)

        # Skip our own process windows (e.g. the console window shown by the exe)
        if ($winPid -ne $ownPid -and $Native::IsWindowVisible($h) -and $cloaked -eq 0 -and -not $isTool -and $Native::GetWindowTextLength($h) -gt 0) {
            $sb = New-Object System.Text.StringBuilder 256
            [void]$Native::GetWindowText($h, $sb, 256)
            if ($Native::IsIconic($h)) { [void]$Native::ShowWindow($h, 9) } # SW_RESTORE
            $ok = $Native::SetForegroundWindow($h)
            $script:TargetInfo = "target='$($sb.ToString())' focus=$ok"
            return $ok
        }
        $h = $Native::GetWindow($h, [uint32]2)
    }
    $script:TargetInfo = "no target window"
    return $false
}

$form = New-Object System.Windows.Forms.Form
$form.Text = "Auto-Type"
$form.Size = New-Object System.Drawing.Size(700, 400)
$form.StartPosition = "CenterScreen"
$form.MaximizeBox = $false
$form.TopMost = $true
$form.KeyPreview = $true
$form.Add_KeyDown({
        if ($_.KeyCode -eq [System.Windows.Forms.Keys]::Escape) {
            $form.Close()
        }
    })

# Store the last window that wasn't our own form
$script:LastTargetProcess = $null

# ------------------------------------------------------------
# Send text using SendKeys
# ------------------------------------------------------------

function Send-AutoTypeText {
    param(
        [string]$Text,
        [bool]$StripIndent = $false
    )

    if ([string]::IsNullOrEmpty($Text)) { return }

    $escaped = New-Object System.Text.StringBuilder

    # Normalize line endings so each line break is a single ENTER
    $Text = $Text -replace "`r`n|`r", "`n"

    # Target editors usually auto-indent after ENTER, so drop our own leading whitespace
    if ($StripIndent) {
        $Text = ($Text -split "`n" | ForEach-Object { $_.TrimStart(" ", "`t") }) -join "`n"
    }

    foreach ($char in $Text.ToCharArray()) {

        switch ($char) {

            "`n" { [void]$escaped.Append('{ENTER}') }
            "`t" { [void]$escaped.Append('{TAB}') }

            '+' { [void]$escaped.Append('{+}') }
            '^' { [void]$escaped.Append('{^}') }
            '%' { [void]$escaped.Append('{%}') }
            '~' { [void]$escaped.Append('{~}') }
            '(' { [void]$escaped.Append('{(}') }
            ')' { [void]$escaped.Append('{)}') }
            '{' { [void]$escaped.Append('{{}') }
            '}' { [void]$escaped.Append('{}}') }
            default { [void]$escaped.Append($char) }
        
        }
    } 

    # Release any modifier that may be stuck, then focus the previous window directly
    # (synthetic ALT+TAB is unreliable and can leave ALT/TAB held down)
    Invoke-ReleaseModifiers

    if (-not (Set-PreviousWindowFocus -Self $form.Handle)) {
        return $false
    }

    # Give time for the switch before starting typing
    Start-Sleep -Milliseconds 700

    # Type the string
    [System.Windows.Forms.SendKeys]::Send($escaped.ToString())

    Invoke-ReleaseModifiers
    return $true
}

# ------------------------------------------------------------
# Title
# ------------------------------------------------------------

$title = New-Object System.Windows.Forms.Label
$title.Text = "Auto-Type"
$title.Location = New-Object System.Drawing.Point(20, 15)
$title.Size = New-Object System.Drawing.Size(630, 30)
$title.Font = New-Object System.Drawing.Font(
    "Segoe UI",
    16,
    [System.Drawing.FontStyle]::Bold
)

$form.Controls.Add($title)

$info = New-Object System.Windows.Forms.Label
$info.Text = "Enter your values below, then click TYPE."
$info.Location = New-Object System.Drawing.Point(20, 50)
$info.Size = New-Object System.Drawing.Size(630, 25)

$form.Controls.Add($info)

# ------------------------------------------------------------
# Info
# ------------------------------------------------------------

$info = New-Object System.Windows.Forms.Label
$info.Text = "Enter your value below, then click TYPE."
$info.Location = New-Object System.Drawing.Point(20, 50)
$info.Size = New-Object System.Drawing.Size(630, 25)

$form.Controls.Add($info)

# ------------------------------------------------------------
# Textbox label
# ------------------------------------------------------------

$label = New-Object System.Windows.Forms.Label
$label.Text = "String:"
$label.Location = New-Object System.Drawing.Point(20, 90)
$label.Size = New-Object System.Drawing.Size(100, 25)

$form.Controls.Add($label)

# ------------------------------------------------------------
# Textbox
# ------------------------------------------------------------

$textBox = New-Object System.Windows.Forms.TextBox
$textBox.Location = New-Object System.Drawing.Point(20, 120)
$textBox.Size = New-Object System.Drawing.Size(645, 150)
$textBox.Multiline = $true
$textBox.ScrollBars = [System.Windows.Forms.ScrollBars]::Vertical

$form.Controls.Add($textBox)

# ------------------------------------------------------------
# Status
# ------------------------------------------------------------

$status = New-Object System.Windows.Forms.Label
$status.Text = "Ready"
$status.Location = New-Object System.Drawing.Point(20, 335)
$status.Size = New-Object System.Drawing.Size(645, 25)
$status.ForeColor = [System.Drawing.Color]::DarkGreen

$form.Controls.Add($status)

# ------------------------------------------------------------
# TYPE button
# ------------------------------------------------------------

$button = New-Object System.Windows.Forms.Button
$button.Text = "TYPE"
$button.Location = New-Object System.Drawing.Point(350, 300)
$button.Size = New-Object System.Drawing.Size(150, 30)

$button.Add_Click({

        $text = $textBox.Text

        if ([string]::IsNullOrEmpty($text)) {
            $status.Text = "Textbox is empty."
            $status.ForeColor = [System.Drawing.Color]::DarkRed
            return
        }

        try {
            $sent = Send-AutoTypeText -Text $text -StripIndent $stripCheck.Checked
        }
        catch {
            # -noConsole hides errors in the exe, so show them
            [System.Windows.Forms.MessageBox]::Show($_.Exception.ToString(), "Auto-Type error") | Out-Null
            $status.Text = "Error."
            $status.ForeColor = [System.Drawing.Color]::DarkRed
            return
        }

        if ($sent) {
            $status.Text = "Sent. $script:TargetInfo"
            $status.ForeColor = [System.Drawing.Color]::DarkGreen
        }
        else {
            $status.Text = "Failed: $script:TargetInfo"
            $status.ForeColor = [System.Drawing.Color]::DarkRed
        }
    })

$form.Controls.Add($button)

# ------------------------------------------------------------
# Cancel button
# ------------------------------------------------------------

$cancelButton = New-Object System.Windows.Forms.Button
$cancelButton.Text = "Cancel"
$cancelButton.Location = New-Object System.Drawing.Point(515, 300)
$cancelButton.Size = New-Object System.Drawing.Size(150, 30)
$cancelButton.Add_Click({
        $form.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
        $form.Close()
    })

$form.Controls.Add($cancelButton)

# ------------------------------------------------------------
# Clear button
# ------------------------------------------------------------

$clearButton = New-Object System.Windows.Forms.Button
$clearButton.Text = "Clear"
$clearButton.Location = New-Object System.Drawing.Point(185, 300)
$clearButton.Size = New-Object System.Drawing.Size(150, 30)
$clearButton.Add_Click({
        $textBox.Clear()
        $textBox.Focus()
        $status.Text = "Cleared."
        $status.ForeColor = [System.Drawing.Color]::DarkGreen
    })

$form.Controls.Add($clearButton)

# ------------------------------------------------------------
# Strip indentation option
# ------------------------------------------------------------

$stripCheck = New-Object System.Windows.Forms.CheckBox
$stripCheck.Text = "Strip leading indentation (for auto-indenting editors)"
$stripCheck.Location = New-Object System.Drawing.Point(20, 275)
$stripCheck.Size = New-Object System.Drawing.Size(400, 22)
$stripCheck.Checked = $true

$form.Controls.Add($stripCheck)




# ------------------------------------------------------------
# Start
# ------------------------------------------------------------

[void]$form.ShowDialog()



<#
% stands for ALT button;
n stands for n button;
{TAB} stands for TAB button;
{ENTER} stands for ENTER button.
#>