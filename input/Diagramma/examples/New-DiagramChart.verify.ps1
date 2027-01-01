if ((Get-Item -LiteralPath ./sales.svg -ErrorAction Stop).Length -eq 0) {
    throw 'The sales chart is empty.'
}
