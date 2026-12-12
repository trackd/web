function Protect-DocumentationIdentity {
    <#
    .SYNOPSIS
    Replaces identifying strings while retaining the module's native objects.
    .DESCRIPTION
    Edits writable display properties of returned local session/client objects.
    It does not modify Windows sessions or replace their registered format views.
    .PARAMETER InputObject
    A native session or client information object to display in documentation.
    .EXAMPLE
    Get-TerminalSession | Protect-DocumentationIdentity
    .EXAMPLE
    $session | Get-TerminalInfo | Protect-DocumentationIdentity
    .OUTPUTS
    The same native object type, with fictional identifying display strings.
    .NOTES
    Call only after retrieving any dependent information from the session.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [object]$InputObject
    )
    process {
        foreach ($property in $InputObject.PSObject.Properties) {
            if (-not $property.IsSettable) {
                continue
            }
            if ($property.Name -match '^(UserName|Domain|DomainName|ComputerName|ClientName|ClientDirectory)$') {
                $property.Value = switch ($property.Name) {
                    'UserName' { 'demo-user' }
                    'DomainName' { 'DOCS' }
                    'Domain' { 'DOCS' }
                    'ClientDirectory' { 'C:\Documentation' }
                    default { 'docs-runner' }
                }
            }
            elseif ($property.Name -match 'Address' -and $property.Value -is [string]) {
                $property.Value = '192.0.2.10'
            }
        }
        $InputObject
    }
}

