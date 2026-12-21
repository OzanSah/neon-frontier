$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath($PSScriptRoot).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
$picRoot = Join-Path $root 'pics'
$baseUrl = 'http://127.0.0.1:8765/'
$listener = [System.Net.HttpListener]::new()
$listener.Prefixes.Add($baseUrl)
try {
    $listener.Start()
} catch {
    Write-Host 'Neon Frontier server could not start. Port 8765 may already be in use.' -ForegroundColor Red
    Write-Host $_.Exception.Message
    Read-Host 'Press Enter to close'
    exit 1
}
Write-Host 'Neon Frontier is running at http://127.0.0.1:8765/' -ForegroundColor Cyan
Start-Process ($baseUrl + 'index.html')
$mime = @{
    '.html'='text/html; charset=utf-8'; '.css'='text/css; charset=utf-8'; '.js'='text/javascript; charset=utf-8'
    '.jpg'='image/jpeg'; '.jpeg'='image/jpeg'; '.png'='image/png'; '.webp'='image/webp'; '.avif'='image/avif'; '.gif'='image/gif'
    '.svg'='image/svg+xml'; '.ico'='image/x-icon'
}
try {
    while ($listener.IsListening) {
        $context = $listener.GetContext()
        $response = $context.Response
        try {
            $path = [Uri]::UnescapeDataString($context.Request.Url.AbsolutePath)
            if ($path -eq '/api/photos') {
                $extensions = @('.jpg','.jpeg','.png','.webp','.avif','.gif')
                $photos = @()
                if (Test-Path -LiteralPath $picRoot) {
                    $photos = @(Get-ChildItem -LiteralPath $picRoot -File -Recurse |
                        Where-Object { $extensions -contains $_.Extension.ToLowerInvariant() } |
                        ForEach-Object {
                            $relative = $_.FullName.Substring($root.Length).Replace([IO.Path]::DirectorySeparatorChar,'/')
                            ($relative.Split('/') | ForEach-Object { [Uri]::EscapeDataString($_) }) -join '/'
                        })
                }
                $bytes = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject ([string[]]$photos) -Compress))
                $response.ContentType = 'application/json; charset=utf-8'
                $response.Headers['Cache-Control'] = 'no-store'
                $response.ContentLength64 = $bytes.Length
                $response.OutputStream.Write($bytes,0,$bytes.Length)
            } else {
                if ($path -eq '/') { $path = '/index.html' }
                $relative = $path.TrimStart('/').Replace('/',[IO.Path]::DirectorySeparatorChar)
                $file = [IO.Path]::GetFullPath((Join-Path $root $relative))
                if (-not $file.StartsWith($root,[StringComparison]::OrdinalIgnoreCase) -or -not (Test-Path -LiteralPath $file -PathType Leaf)) {
                    $response.StatusCode = 404
                } else {
                    $bytes = [IO.File]::ReadAllBytes($file)
                    $ext = [IO.Path]::GetExtension($file).ToLowerInvariant()
                    if ($mime.ContainsKey($ext)) { $response.ContentType = $mime[$ext] } else { $response.ContentType = 'application/octet-stream' }
                    $response.ContentLength64 = $bytes.Length
                    $response.OutputStream.Write($bytes,0,$bytes.Length)
                }
            }
        } catch {
            $response.StatusCode = 500
        } finally {
            $response.Close()
        }
    }
} finally {
    $listener.Stop()
    $listener.Close()
}
