# Create deployment package for Appwrite Function
$sourceDir = "c:\Users\hp\unibuddy\appwrite-functions\send-reset-email"
$files = @("main.js", "package.json")
$outputFile = "$sourceDir\send-reset-email-v3.tar.gz"

# Change to source directory
Set-Location $sourceDir

# Create tar.gz file
& tar -czf "send-reset-email-v3.tar.gz" main.js package.json

Write-Host "Created: send-reset-email-v3.tar.gz"
Get-ChildItem "send-reset-email*.tar.gz" | Select-Object Name, Length
