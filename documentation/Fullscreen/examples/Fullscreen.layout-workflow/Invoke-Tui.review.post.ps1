[CmdletBinding()]
param()
if ($result.Cancelled -or $result.Value.Name -ne 'Alex' -or -not $result.Value.Approved) {
    throw 'Approval handler did not return the edited native object.'
}
