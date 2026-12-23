param(
  [string]$PrinterName = "",
  [int]$Port = 5500
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$url = "http://127.0.0.1:$Port/"
$programFilesX86 = [Environment]::GetEnvironmentVariable("ProgramFiles(x86)")

$printers = Get-CimInstance Win32_Printer
if (-not $printers) {
  Write-Host "لم يتم العثور على طابعات مثبتة في Windows." -ForegroundColor Red
  exit 1
}

if ($PrinterName) {
  $printer = $printers | Where-Object { $_.Name -eq $PrinterName }
} else {
  $printer = $printers | Where-Object {
    $_.Name -match "thermal|thermal|pos|xp-|epson|star|xprinter|bixolon|rongta"
  } | Select-Object -First 1
}

if (-not $printer) {
  Write-Host "اختر اسم الطابعة الحرارية من القائمة:"
  $printers | Select-Object -ExpandProperty Name
  $PrinterName = Read-Host "اسم الطابعة"
  $printer = $printers | Where-Object { $_.Name -eq $PrinterName }
}

if (-not $printer) {
  Write-Host "اسم الطابعة غير صحيح." -ForegroundColor Red
  exit 1
}

try {
  $printer | Invoke-CimMethod -MethodName SetDefault | Out-Null
  Write-Host "تم تعيين الطابعة الافتراضية: $($printer.Name)"
} catch {
  Write-Host "تعذر تعيين الطابعة الافتراضية، تأكد أنها الطابعة الافتراضية يدويًا." -ForegroundColor Yellow
}

$serverArgs = "-m http.server $Port --directory $root"
$server = Start-Process -FilePath "python" -ArgumentList $serverArgs -WorkingDirectory $root -WindowStyle Hidden -PassThru
Start-Sleep -Milliseconds 900

$browsers = @(
  (Join-Path $programFilesX86 "Microsoft\Edge\Application\msedge.exe"),
  (Join-Path $env:ProgramFiles "Microsoft\Edge\Application\msedge.exe"),
  (Join-Path $env:ProgramFiles "Google\Chrome\Application\chrome.exe"),
  (Join-Path $env:LOCALAPPDATA "Google\Chrome\Application\chrome.exe")
)
$browser = $browsers | Where-Object { Test-Path $_ } | Select-Object -First 1

if (-not $browser) {
  Stop-Process -Id $server.Id -ErrorAction SilentlyContinue
  Write-Host "No Edge or Chrome browser found." -ForegroundColor Red
  exit 1
}

$browserArgs = '--kiosk-printing --disable-print-preview ' + $url
Start-Process -FilePath $browser -ArgumentList $browserArgs
