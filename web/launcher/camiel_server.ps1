# camiel_server.ps1
# Serves the Camiel Web build in this folder on this computer only and opens it
# in the default browser. Browsers refuse to load index.wasm and index.pck from a
# file:// page, so the game needs this small local web server. Uses only Windows
# PowerShell (HttpListener on localhost needs no administrator rights).
# Keep the window open while playing; close it to stop. Progress is stored per
# address, so the server always prefers the same port.
param([int]$Port = 8060, [switch]$NoBrowser)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not (Test-Path (Join-Path $root "index.pck"))) {
	Write-Host "index.pck ontbreekt. Zet dit bestand in de map met index.html van de Web-export."
	Read-Host "Druk op Enter om te sluiten"
	exit 1
}

$types = @{
	".html" = "text/html; charset=utf-8"; ".js" = "application/javascript"
	".wasm" = "application/wasm"; ".pck" = "application/octet-stream"
	".json" = "application/json"; ".png" = "image/png"; ".svg" = "image/svg+xml"
	".ico" = "image/x-icon"; ".css" = "text/css"; ".txt" = "text/plain"
}

$listener = $null
foreach ($candidate in $Port..($Port + 9)) {
	$attempt = [System.Net.HttpListener]::new()
	$attempt.Prefixes.Add("http://localhost:$candidate/")
	try {
		$attempt.Start()
		$listener = $attempt
		$Port = $candidate
		break
	} catch {
		$attempt.Close()
	}
}
if ($null -eq $listener) {
	Write-Host "Geen vrije poort gevonden tussen $Port en $($Port + 9)."
	Read-Host "Druk op Enter om te sluiten"
	exit 1
}

$address = "http://localhost:$Port/index.html"
Write-Host "Camiel speelt op $address"
Write-Host "Laat dit venster open tijdens het spelen. Sluit het om te stoppen."
if (-not $NoBrowser) { Start-Process $address }

$rootFull = [System.IO.Path]::GetFullPath($root)
while ($listener.IsListening) {
	try {
		$context = $listener.GetContext()
	} catch {
		break
	}
	$response = $context.Response
	try {
		$relative = [System.Uri]::UnescapeDataString($context.Request.Url.AbsolutePath.TrimStart("/"))
		if ($relative -eq "") { $relative = "index.html" }
		$path = [System.IO.Path]::GetFullPath((Join-Path $rootFull $relative))
		# Only files inside this folder; nothing above it.
		if (-not $path.StartsWith($rootFull, [System.StringComparison]::OrdinalIgnoreCase) -or
				-not (Test-Path -LiteralPath $path -PathType Leaf)) {
			$response.StatusCode = 404
		} else {
			$extension = [System.IO.Path]::GetExtension($path).ToLowerInvariant()
			$response.ContentType = if ($types.ContainsKey($extension)) { $types[$extension] } else { "application/octet-stream" }
			$response.Headers.Add("Cache-Control", "no-store")
			$stream = [System.IO.File]::OpenRead($path)
			try {
				$response.ContentLength64 = $stream.Length
				$stream.CopyTo($response.OutputStream)
			} finally {
				$stream.Dispose()
			}
		}
	} catch {
		# A browser that cancels a download (reload, closed tab) is no error.
	} finally {
		try { $response.Close() } catch {}
	}
}
