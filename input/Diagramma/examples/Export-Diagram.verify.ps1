$pictures = @(Get-ChildItem -LiteralPath ./pictures -File -ErrorAction Stop)
$orders = Get-Item -LiteralPath ./orders.svg, ./orders.png -ErrorAction Stop
if ($pictures.Count -ne 2 -or ($pictures + $orders).Where({ $_.Length -eq 0 }).Count) {
    throw 'Expected two order images and both Markdown illustrations.'
}
