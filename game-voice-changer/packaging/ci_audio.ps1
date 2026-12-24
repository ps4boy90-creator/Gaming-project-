# Gives a GitHub Windows machine two virtual sound cables, so the live path can be tested for real:
# one stands in for the player's microphone, the other is the one games listen to.
$ErrorActionPreference = "Stop"
Start-Service audiosrv
Get-Service audiosrv, AudioEndpointBuilder | Format-Table Name, Status

function Trust-Signers($folder) {
    # A build machine has nobody to click "Install" on the driver prompt.
    foreach ($file in Get-ChildItem $folder -Recurse -Include *.cat, *.sys, *.exe) {
        $signature = Get-AuthenticodeSignature $file.FullName
        if ($signature.Status -eq "Valid") {
            $store = New-Object Security.Cryptography.X509Certificates.X509Store("TrustedPublisher", "LocalMachine")
            $store.Open("ReadWrite"); $store.Add($signature.SignerCertificate); $store.Close()
        }
    }
}

$work = Join-Path $env:RUNNER_TEMP "cables"
New-Item -ItemType Directory -Force $work | Out-Null
Invoke-WebRequest "https://download.vb-audio.com/Download_CABLE/VBCABLE_Driver_Pack46.zip" -OutFile "$work\cable.zip"
Expand-Archive "$work\cable.zip" "$work\cable" -Force
Trust-Signers "$work\cable"
Invoke-WebRequest "https://download.vb-audio.com/Download_CABLE/HiFiCableAsioBridgeSetup_v1007.zip" -OutFile "$work\hifi.zip"
Expand-Archive "$work\hifi.zip" "$work\hifi" -Force
Trust-Signers "$work\hifi"

# The game-side cable goes through the app's own installer code.
python -c "from gvc import windows; windows.install_cable(silent=True)"
if ($LASTEXITCODE) { throw "the app could not install VB-CABLE" }
$hifi = Start-Process "$work\hifi\HiFiCableAsioBridgeSetup.exe" -ArgumentList "-i", "-h" -PassThru
if (-not $hifi.WaitForExit(60000)) { $hifi.Kill(); Write-Host "Hi-Fi Cable setup did not finish by itself" }

for ($i = 0; $i -lt 30; $i++) {
    $names = (Get-PnpDevice -Class AudioEndpoint -Status OK -ErrorAction SilentlyContinue).FriendlyName
    if ($names -match "^CABLE Input" -and $names -match "^Hi-Fi") { break }
    Start-Sleep 2
}
Write-Host "Sound devices:"; $names
python -c "import sounddevice as sd; print(sd.query_devices())"
