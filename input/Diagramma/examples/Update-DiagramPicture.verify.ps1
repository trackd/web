if ((Get-Item -LiteralPath ./flow.svg -ErrorAction Stop).Length -eq 0 -or
    (Update-DiagramPicture -Path ./page.md -Check -ErrorAction Stop)) {
    throw 'The generated order flow is empty or out of date.'
}
