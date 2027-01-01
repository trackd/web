if ($LASTEXITCODE -ne 0 -or 'check_diagram' -notin $replies.result.tools.name) {
    throw 'The server did not return its diagram tools.'
}
