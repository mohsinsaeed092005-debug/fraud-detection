$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$wslDistro = 'Ubuntu'
$wslBootstrap = '/mnt/c/FRAUD-DETECTION/scripts/start-wsl-mlops.sh'

function Test-HttpEndpoint {
    param([Parameter(Mandatory)][string] $Uri)
    try {
        $response = Invoke-WebRequest -UseBasicParsing -Uri $Uri -TimeoutSec 4
        return ($response.StatusCode -ge 200 -and $response.StatusCode -lt 400)
    } catch {
        return $false
    }
}

function Test-ProjectMlflow {
    param([Parameter(Mandatory)][string] $Uri)
    try {
        $result = Invoke-RestMethod -Method Post -Uri "$Uri/ajax-api/2.0/mlflow/experiments/search" `
            -ContentType 'application/json' -Body '{"max_results":100}' -TimeoutSec 5
        return (@($result.experiments | Where-Object name -eq 'fraud-detection').Count -gt 0)
    } catch {
        return $false
    }
}

function Get-DockerServerVersion {
    try {
        $output = @(& docker.exe info --format '{{.ServerVersion}}' 2>&1)
        if ($LASTEXITCODE -eq 0) {
            return ($output -join '').Trim()
        }
    } catch {
        return $null
    }
    return $null
}

Write-Host 'Checking Docker Desktop...'
$dockerVersion = Get-DockerServerVersion
$dockerReady = -not [string]::IsNullOrWhiteSpace($dockerVersion)
if (-not $dockerReady) {
    $dockerDesktop = Join-Path $env:LOCALAPPDATA 'Programs\DockerDesktop\Docker Desktop.exe'
    if (-not (Test-Path $dockerDesktop)) {
        throw "Docker Desktop was not found at $dockerDesktop. Start or install Docker Desktop, then rerun this launcher."
    }
    if (-not (Get-Process -Name 'Docker Desktop' -ErrorAction SilentlyContinue)) {
        Start-Process -FilePath $dockerDesktop
    }

    $deadline = (Get-Date).AddMinutes(3)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Seconds 3
        $dockerVersion = Get-DockerServerVersion
        if (-not [string]::IsNullOrWhiteSpace($dockerVersion)) {
            $dockerReady = $true
            break
        }
    }
    if (-not $dockerReady) {
        throw 'Docker Desktop did not become ready within 3 minutes. Open Docker Desktop, wait for it to finish starting, and rerun this launcher.'
    }
}

Write-Host 'Starting the existing WSL Minikube and MLOps services...'
& wsl.exe --distribution $wslDistro --exec bash $wslBootstrap
if ($LASTEXITCODE -ne 0) {
    throw "WSL startup failed. Check the message above, then rerun this launcher."
}

$mlflowPort = 5001
$mlflowUri = "http://127.0.0.1:$mlflowPort"
Write-Host "Checking the fraud-detection MLflow store at $mlflowUri..."
if (-not (Test-ProjectMlflow $mlflowUri)) {
    if (Test-HttpEndpoint "$mlflowUri/health") {
        $mlflowPort = 5002
        $mlflowUri = "http://127.0.0.1:$mlflowPort"
    }

    $mlflowExe = Join-Path $projectRoot '.venv\Scripts\mlflow.exe'
    if (-not (Test-Path $mlflowExe)) {
        throw "MLflow was not found at $mlflowExe. Activate .venv and install requirements.txt first."
    }

    $dbPath = (Join-Path $projectRoot 'mlflow.db').Replace('\', '/')
    $stdoutPath = Join-Path $env:TEMP 'fraud-detection-mlflow.out.log'
    $stderrPath = Join-Path $env:TEMP 'fraud-detection-mlflow.err.log'
    Write-Host "Starting MLflow on port $mlflowPort..."
    Start-Process -FilePath $mlflowExe `
        -ArgumentList @('server', '--backend-store-uri', "sqlite:///$dbPath", '--host', '127.0.0.1', '--port', "$mlflowPort", '--workers', '1') `
        -WorkingDirectory $projectRoot -WindowStyle Hidden `
        -RedirectStandardOutput $stdoutPath -RedirectStandardError $stderrPath | Out-Null

    $deadline = (Get-Date).AddSeconds(60)
    Write-Host 'Waiting for MLflow to load the project experiment...'
    while ((Get-Date) -lt $deadline -and -not (Test-ProjectMlflow $mlflowUri)) {
        Start-Sleep -Seconds 2
    }
    if (-not (Test-ProjectMlflow $mlflowUri)) {
        throw "MLflow did not become ready. See $stderrPath"
    }
}
Write-Host "MLflow is ready at $mlflowUri."

$wslIpOutput = (& wsl.exe --distribution $wslDistro --exec hostname -I) -join ' '
$wslIp = ($wslIpOutput -split '\s+' | Where-Object { $_ } | Select-Object -First 1)
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($wslIp)) {
    throw 'Could not get the WSL IP address for Jenkins.'
}

$urls = @(
    'http://localhost:8000/docs',
    $mlflowUri,
    'http://localhost:9091',
    'http://localhost:3000',
    "http://${wslIp}:8080"
)

Write-Host 'Opening Fraud API, MLflow, Prometheus, Grafana, and Jenkins...'
$browser = Join-Path $env:WINDIR 'explorer.exe'
foreach ($url in $urls) {
    Write-Host "Opening $url"
    try {
        Start-Process -FilePath $browser -ArgumentList $url -WindowStyle Hidden -ErrorAction Stop | Out-Null
    } catch {
        Write-Warning "Windows did not open $url automatically. Open it manually in your browser."
    }
}

Write-Host ''
Write-Host 'All services are ready. The fraud-detection Jenkins job is available in Jenkins.'
