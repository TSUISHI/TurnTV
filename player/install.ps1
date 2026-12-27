param($playerId, $encodedPath, $token, $version, $digest)
$ErrorActionPreference = 'Stop'
$exe = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($encodedPath))
$root = [IO.Path]::GetDirectoryName($exe)
$work = [IO.Path]::Combine($root, '.turntv-' + $token)
$zip = [IO.Path]::Combine($work, 'update.zip')
$new = [IO.Path]::Combine($work, 'new')
$old = [IO.Path]::Combine($work, 'old')
$player = Get-Process -Id $playerId
$keepBackup = $false
$restarting = $false
[IO.Directory]::CreateDirectory($old) | Out-Null
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $client = New-Object Net.WebClient
    $client.Headers['User-Agent'] = 'TurnTVPlayer'
    $client.DownloadFile(('https://github.com/TSUISHI/TurnTV/releases/download/player-v' + $version + '/turnTVPlayer-Windows-x64.zip'), $zip)
    $client.Dispose()
    $stream = [IO.File]::OpenRead($zip)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $actual = [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-', '') }
    finally { $stream.Dispose(); $sha.Dispose() }
    if ($actual -ne $digest) { throw 'Invalid SHA256' }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $new)
    [IO.File]::Delete($zip)
    foreach ($name in 'turnTVPlayer.exe','turntv_decoder.exe','turntv.dll') {
        if (![IO.File]::Exists([IO.Path]::Combine($new, $name))) { throw 'Incomplete package' }
    }
    if ($player.HasExited) { return }
    [IO.File]::WriteAllText([IO.Path]::Combine($work, 'ready'), '')
    if (!$player.WaitForExit(30000)) { throw 'Player still running' }
    $restarting = $true
    $changes = New-Object Collections.Stack
    try {
        foreach ($file in [IO.Directory]::GetFiles($new, '*', 'AllDirectories')) {
            $relative = $file.Substring($new.Length + 1)
            $dest = [IO.Path]::Combine($root, $relative)
            if ($relative -eq 'turnTVPlayer.exe') { $dest = $exe }
            $backup = [IO.Path]::Combine($old, $relative)
            [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest)) | Out-Null
            if ([IO.File]::Exists($dest)) {
                [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($backup)) | Out-Null
                [IO.File]::Move($dest, $backup)
            }
            $changes.Push(@($dest, $backup))
            [IO.File]::Move($file, $dest)
        }
        Start-Process -FilePath $exe -WorkingDirectory $root
    } catch {
        $keepBackup = $true
        foreach ($change in $changes) {
            [IO.File]::Delete($change[0])
            if ([IO.File]::Exists($change[1])) { [IO.File]::Move($change[1], $change[0]) }
        }
        $keepBackup = $false
        Start-Process -FilePath $exe -WorkingDirectory $root
        throw
    }
} catch {
    if ($restarting) {
        Add-Type -AssemblyName System.Windows.Forms
        [Windows.Forms.MessageBox]::Show('Update failed. ' + $_.Exception.Message, 'TurnTVPlayer')
    }
    throw
} finally {
    if (!$keepBackup) { [IO.Directory]::Delete($work, $true) }
}
