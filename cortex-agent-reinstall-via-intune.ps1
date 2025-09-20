param(
    [Parameter(Mandatory=$true)]
    [string]$UninstallToken,
    [string]$BinaryPath,
    [string]$InstallerName,
    [string]$UninstallerName
)

$UninstallerPath = Join-Path $BinaryPath $UninstallerName
$InstallerPath = Join-Path $BinaryPath $InstallerName
$LogPath = "C:\Windows\Temp\cortex-agent-reinstall-via-intune.log"

# -------------------------------------------------------------------------------
# Initial setup
function Write-LogFile {
    param(
        [Parameter(Mandatory=$true)]
        [string]$Message
    )

    "$(Get-Date -Format "yyyy-MM-dd HH:mm:ss") - $Message" >> $LogPath
}

if (-not (Test-Path $LogPath)) {
    New-Item -Path $LogPath -ItemType File | Out-Null
}

if (-not ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] "Administrator")) {
    Write-LogFile "ERROR: Script must be run as Administrator. Exit."
    exit 2
}

if (-not (Test-Path $BinaryPath)) {
    Write-LogFile "Binary path does not exist: $BinaryPath. Exit."
    exit 1
}

if ((-not (Test-Path $UninstallerPath)) -and (-not (Test-Path $InstallerPath))) {
    Write-LogFile "Necessary binaries for uninstallation not found: $UninstallerPath and $InstallerPath. Exit."
    exit 1
}

# Wait for processes to terminate
function Wait-ForProcessTermination {
    param(
        [string[]]$ProcessNames,
        [int]$MaxWaitSeconds = 180
    )
    
    $ElapsedTime = 0
    $WaitInterval = 3
    
    do {
        $RunningProcesses = Get-Process -ErrorAction SilentlyContinue | Where-Object { 
            $ProcessNames -contains $_.ProcessName -or 
            $ProcessNames -contains $_.Name
        }
        
        if ($RunningProcesses) {
            Write-LogFile "Waiting for processes to terminate: $($RunningProcesses.ProcessName -join ', ')"
            Start-Sleep -Seconds $WaitInterval
            $ElapsedTime += $WaitInterval
        } else {
            Write-LogFile "All target processes have terminated"
            return $true
        }
    } while ($ElapsedTime -lt $MaxWaitSeconds)
    
    Write-LogFile "WARNING: Processes still running after $MaxWaitSeconds seconds: $($RunningProcesses.ProcessName -join ', ')"
    return $false
}

# -------------------------------------------------------------------------------
# Uninstall Cortex Agent
Write-LogFile "Starting uninstallation of current Cortex Agent..."
try {
    $UninstallArgs = @(
        "--password $UninstallToken",
        "--silent"
    )

    $UninstallProcess = Start-Process -FilePath $UninstallerPath -ArgumentList $UninstallArgs -Wait -PassThru -NoNewWindow

    if ($UninstallProcess.ExitCode -ne 0) {
        Write-LogFile "Uninstallation failed with exit code: $($UninstallProcess.ExitCode). Exit."
        exit $UninstallProcess.ExitCode
    } else {
        Write-LogFile "Uninstallation successful."
    }

} catch {
    Write-LogFile "Uninstallation failed with error: $($_.Exception.Message). Exit."
    exit 1
}

# -------------------------------------------------------------------------------
# Wait for uninstaller and related processes to fully terminate
Write-LogFile "Waiting for uninstaller processes to terminate..."

$ProcessesToWait = @(
    "XdrAgentCleaner", 
    "cortex", 
    "cyserver", 
    "cytool",
    $([System.IO.Path]::GetFileNameWithoutExtension($UninstallerName))
)

$ProcessTerminated = Wait-ForProcessTermination -ProcessNames $ProcessesToWait -MaxWaitSeconds 180

if (-not $ProcessTerminated) {
    Write-LogFile "Process termination timed out. Continue anyway..."
}

# -------------------------------------------------------------------------------
# Check clean up result
Write-LogFile "Waiting 10 seconds for cleanup..."
Start-Sleep -Seconds 10
Write-LogFile "Checking for remaining Cortex services..."

$MaxWaitTime = 120  # Maximum 2 minutes
$WaitInterval = 2   # Check every 2 seconds
$ElapsedTime = 0

do {
    $CortexServices = Get-Service | Where-Object { 
        $_.Name -like "*cortex*" -or $_.DisplayName -like "*cortex*" -or $_.Name -like "*cyserver*"
    } | Where-Object { $_.Status -eq 'Running' }
    
    if ($CortexServices) {
        Write-LogFile "Found $($CortexServices.Count) running Cortex service(s): $($CortexServices.Name -join ', ')"
        Start-Sleep -Seconds $WaitInterval
        $ElapsedTime += $WaitInterval
    } else {
        Write-LogFile "All Cortex services have stopped"
        break
    }
} while ($ElapsedTime -lt $MaxWaitTime)

if ($CortexServices) {
    Write-LogFile "WARNING: Cortex services still running after $MaxWaitTime seconds: $($CortexServices.Name -join ', ')"
    Write-LogFile "Proceeding with installation anyway..."
} else {
    Write-LogFile "Cortex services cleanup completed in $ElapsedTime seconds"
}

# -------------------------------------------------------------------------------
# Additional MSI cleanup - Kill any lingering msiexec processes preventing the installation
Write-LogFile "Checking for lingering msiexec processes..."
$MsiProcesses = Get-Process -Name "msiexec" -ErrorAction SilentlyContinue
if ($MsiProcesses) {
    Write-LogFile "Found $($MsiProcesses.Count) msiexec process(es). Terminating..."
    foreach ($proc in $MsiProcesses) {
        try {
            $proc.Kill()
            $proc.WaitForExit(10000)
            Write-LogFile "Terminated msiexec process ID: $($proc.Id)"
        } catch {
            Write-LogFile "Failed to terminate msiexec process ID: $($proc.Id) - $($_.Exception.Message)"
        }
    }
    Start-Sleep -Seconds 5
}

# -------------------------------------------------------------------------------
# Install new Cortex Agent
Write-LogFile "Starting installation of new Cortex Agent..."

try {
    $InstallArgs = @(
        "/i", 
        $InstallerPath,
        "/qn",
        "/norestart"
    )
    
    Write-LogFile "Executing installer: msiexec.exe"
    Write-LogFile "Arguments: $($InstallArgs -join ' ')"
    Write-LogFile "Full installer path: $InstallerPath"
    
    # Reference: https://stackoverflow.com/questions/29369153/powershell-msiexec-x-throws-error-1619-when-call-from-script
    # msiexec issues running into error 1619 (ERROR_INSTALL_USEREXIT) when called from a script
    $ProcessParams = @{
        FilePath = "msiexec.exe"
        ArgumentList = $InstallArgs
        Wait = $true
        PassThru = $true
        NoNewWindow = $true
    }
    
    $InstallProcess = Start-Process @ProcessParams
    if ($InstallProcess.ExitCode -ne 0) {
        Write-LogFile "Installation failed with exit code: $($InstallProcess.ExitCode). Exit."
        exit $InstallProcess.ExitCode
    } else {
        Write-LogFile "Installation successful."
        Write-LogFile "Cortex Agent installation completed successfully."
        exit 0
    }
} catch {
    Write-LogFile "Installation failed with error: $($_.Exception.Message). Exit."
    exit 1
}