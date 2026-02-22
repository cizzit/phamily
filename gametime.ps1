param(
    [int]$DurationMinutes = 60,
    [int]$WarnPrimaryMinutes = 10,
    [int]$WarnFinalMinutes = 2
)

$ErrorActionPreference = 'Stop'

# --- edit text below for messages --- #
$toastApplicationTitle = "LGC.Systems"
$toastTitle = "Game Timer"
$toastStartMessage = "Set for $DurationMinutes minutes."
$toastWarnPrimaryMessage = "$WarnPrimaryMinutes minutes to go."
$toastWarnFinalMessage = "$WarnFinalMinutes minute(s) to go. Start closing your game now."

# --- do not edit below this line --- #

# Helpers
function New-Shortcut {
    param (
        [Parameter(Mandatory = $true)]
        $ShortcutLocation,
        [Parameter(Mandatory = $true)]
        $ShortcutName,
        [Parameter(Mandatory = $true)]
        $IconPath,
        $TargetPath,
        $WindowStyle,
        $Arguments
    )

    $ShortCutPath = $ShortcutLocation + "\\" + $ShortcutName + ".lnk"
    $WScriptShell = New-Object -ComObject WScript.Shell
    $Shortcut = $WScriptShell.CreateShortcut($ShortCutPath)
    $Shortcut.TargetPath = $TargetPath
    $shortcut.Arguments = $arguments
    $shortcut.IconLocation = $IconPath
    $shortcut.WindowStyle = $WindowStyle
    $Shortcut.Save()
}

$base = Join-Path $env:APPDATA "LGC"

# test folder exists
if (-not(Test-Path $base)) {
    New-Item -ItemType Directory -Path $base -Force | Out-Null
    $destinationFile = Join-Path -Path $base -ChildPath "connor.run.ps1"
    Copy-Item -Path $PSCommandPath -Destination $destinationFile -Force

    # create desktop shortcut
    $args = @{
        ShortcutLocation = "$env:USERPROFILE\Desktop"
        ShortcutName     = $toastTitle
        TargetPath       = "C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe" 
        Arguments        = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"%APPDATA%\LGC\gametime.ps1`" -duration $($DurationMinutes) -warnpri $($WarnPrimaryMinutes) -warnf $($WarnFinalMinutes)"
        IconPath         = "%SystemRoot%\System32\SHELL32.dll, 25"
        WindowStyle      = 7
    }
    New-Shortcut @args

    Write-Output "Installation complete. The icon is on the desktop.`n`nNote that clicking the icon when it has already been run will AUTOMATICALLY shutdown the machine"
    Write-Output "`n`nTo change values, right click on the shortcut and select PROPERTIES. Under Target, change the numbers for 'duration', 'warnpri' and 'warnf'."
    Write-Output "`nNote: this is not required as the default values will apply (duration: $($DurationMinutes), first warning: $($WarnPrimaryMinutes), last warning: $($WarnFinalMinutes))"
    Write-Output "`n`nPress any key to close."
    Read-Host
    exit 0
}

$lock = Join-Path $base 'active.lock'
$myPID = $PID
Set-Content -Path $lock -Value $myPID -Encoding ASCII

function Show-Toast([string]$title, [string]$msg) {
    $appID = 'LGC ShutdownTimer'
    $regPath = "HKCU:\Software\Classes\AppUserModelID\$appID"
    If (-not(Test-Path $regpath)) {
        New-Item -Path $regPath -Force | Out-Null
        New-ItemProperty -Path $regPath -Name 'DisplayName' -Value $toastApplicationTitle -PropertyType String -Force | Out-Null
        New-ItemProperty -Path $regPath -Name 'ShowInSettings' -Value 0 -PropertyType DWord -Force | Out-Null
    }
    [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
    [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] | Out-Null

    $xml = @"
    <toast>
        <visual>
            <binding template="ToastGeneric">
                <text>$title</text>
                <text>$msg</text>
            </binding>
        </visual>
    </toast>
"@
    $doc = New-Object Windows.Data.Xml.Dom.XmlDocument
    $doc.LoadXml($xml)
    $toast = New-Object Windows.UI.Notifications.ToastNotification $doc
    [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($appID).Show($toast)
}

Show-Toast $toastTitle $toastStartMessage

$seconds = $DurationMinutes * 60
$start = Get-Date
$end = $start.AddMinutes($DurationMinutes)

# guard = warnings must be < duration
if ($WarnPrimaryMinutes -ge $DurationMinutes) { $WarnPrimaryMinutes = [Math]::Max(0, $DurationMinutes-1)}
if ($WarnFinalMinutes -ge $DurationMinutes) { $WarnFinalMinutes = [Math]::Max(0, $DurationMinutes-1)}

$Warn1At = $end.AddMinutes(-$WarnPrimaryMinutes)
$Warn2At = $end.AddMinutes(-$WarnFinalMinutes)

$Warn1Sent = $false
$Warn2Sent = $false

while($true) {
    # if lock is gone or overwritten, die
    if (-not(Test-Path $lock)) { break }
    # if lock has different PID, this has been run twice, die
    $lockPID = Get-Content $lock -ErrorAction SilentlyContinue
    if ($lockPID -ne "$myPID") { break }

    $now = Get-Date
    if (-not $warn1Sent -and $now -ge $warn1At) {
        Show-Toast $toastTitle $toastWarnPrimaryMessage
        $Warn1Sent = $true
    }
    if (-not $warn2Sent -and $now -ge $Warn2At) {
        Show-Toast $toastTitle $toastWarnFinalMessage
        $Warn2Sent = $true
    }
    # timer expired, die
    if ($now -ge $end) { break }
    Start-Sleep -Seconds 3
}
Remove-Item $lock -Force -ErrorAction SilentlyContinue
Start-Process "$env:WINDIR\System32\shutdown.exe" -ArgumentList '/s /t 0 /f' -WindowStyle Hidden | Out-Null