param(
    [int]$DurationMs = 2000,
    [int]$GapMs = 2000,
    [int]$FlashCount = 3,
    [string]$Color = 'LimeGreen',
    [double]$Opacity = 0.9
)

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

function Show-FlashOnce {
    param([int]$Ms, [string]$ColorName, [double]$Op)
    $forms = @()
    foreach ($screen in [System.Windows.Forms.Screen]::AllScreens) {
        $form = New-Object System.Windows.Forms.Form
        $form.FormBorderStyle = 'None'
        $form.StartPosition = 'Manual'
        $form.Bounds = $screen.Bounds
        $form.TopMost = $true
        $form.ShowInTaskbar = $false
        $form.BackColor = [System.Drawing.Color]::FromName($ColorName)
        $form.Opacity = $Op
        $forms += $form
    }
    foreach ($f in $forms) {
        $f.Show()
        $f.BringToFront()
        [void]$f.Activate()
    }
    $end = [DateTime]::UtcNow.AddMilliseconds($Ms)
    while ([DateTime]::UtcNow -lt $end) {
        [System.Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 30
    }
    foreach ($f in $forms) { $f.Close(); $f.Dispose() }
}

for ($i = 0; $i -lt $FlashCount; $i++) {
    Show-FlashOnce -Ms $DurationMs -ColorName $Color -Op $Opacity
    if ($i -lt $FlashCount - 1) { Start-Sleep -Milliseconds $GapMs }
}
