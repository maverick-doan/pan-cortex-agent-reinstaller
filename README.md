# Cortex Agent Reinstaller

A PowerShell script designed to cleanly uninstall and reinstall Palo Alto Networks Cortex XDR agents on Windows endpoints. I developed this for agents that are functional but stuck on outdated versions and can't be updated through the console, but there are many other potential use cases, so I publish this codes.. hopefully it helps you too.

## The Problem This Solves

There are plenty of scenarios where you need to cleanly reinstall a Cortex agent:

- **Stuck Updates**: Agents that are functional but won't update through the console
- **Corrupted Installations**: Agents with corrupted files or registry entries
- **Version Conflicts**: When upgrading from very old versions that have compatibility issues
- **Policy Changes**: After major policy or configuration changes that require a fresh install
- **Troubleshooting**: When agents are behaving erratically and you need to start clean
- **Migration**: Moving agents between different Cortex instances or environments
- **Compliance**: Meeting security requirements that mandate clean installations
- **Remote Management**: When you need to reinstall agents on remote endpoints via Intune or other MDM tools

This script gives you a reliable way to nuke and pave those agents remotely, even when the agent itself is having issues.

## What It Does

1. **Clean Uninstall**: Uses PAN's official `XdrAgentCleaner.exe` to properly remove the existing agent
2. **Process Cleanup**: Waits for and terminates all related processes (cortex, cyserver, cytool, etc.)
3. **Service Cleanup**: Ensures all Cortex services are stopped before proceeding
4. **MSI Cleanup**: Kills any lingering `msiexec` processes that might interfere
5. **Fresh Install**: Installs the new agent using MSI with silent parameters
6. **Comprehensive Logging**: Everything gets logged to `C:\Windows\Temp\cortex-agent-reinstall-via-intune.log`

## Prerequisites

- **Admin Rights**: Script must run as Administrator (it'll exit with code 2 if not)
- **Binary Files**: You need both the uninstaller and installer binaries
- **Uninstall Token**: The password/token for the uninstaller (required parameter)

## Required Files

- `XdrAgentCleaner.exe` - PAN's official agent cleaner (get this from their KB)
- Your Cortex agent installer (`.msi` file)

## Usage

### Via Intune (Recommended)

Deploy this as a PowerShell script in Intune with these parameters:

```powershell
.\cortex-agent-reinstall-via-intune.ps1 -UninstallToken "your-uninstall-token" -BinaryPath "C:\path\to\binaries" -InstallerName "CortexAgentInstaller.msi" -UninstallerName "XdrAgentCleaner.exe"
```

### Live Terminal

If you have access to the endpoint:

```powershell
# Run as Administrator
.\cortex-agent-reinstall-via-intune.ps1 -UninstallToken "your-token" -BinaryPath "C:\temp\cortex-binaries" -InstallerName "CortexAgentInstaller.msi" -UninstallerName "XdrAgentCleaner.exe"
```

## Parameters

| Parameter | Required | Description |
|-----------|----------|-------------|
| `UninstallToken` | Yes | The password/token for the uninstaller |
| `BinaryPath` | No | Path to directory containing binaries (defaults to script location) |
| `InstallerName` | No | Name of the installer MSI file |
| `UninstallerName` | No | Name of the uninstaller executable |

## Exit Codes

- `0` - Success
- `1` - General error (missing files, installation failure, etc.)
- `2` - Not running as Administrator

## Logging

All operations are logged to `C:\Windows\Temp\cortex-agent-reinstall-via-intune.log`. Check this file if something goes wrong.

## How It Works (The Technical Stuff)

1. **Validation**: Checks for admin rights and required binaries
2. **Uninstall**: Runs `XdrAgentCleaner.exe` with the provided token
3. **Process Termination**: Waits up to 3 minutes for all Cortex processes to stop
4. **Service Cleanup**: Monitors services for up to 2 minutes to ensure they're stopped
5. **MSI Cleanup**: Kills any hanging `msiexec` processes
6. **Install**: Runs the MSI installer with silent parameters (`/qn /norestart`)

## Common Issues

- **Error 1619**: This is a known MSI issue when called from scripts. The script handles this by using proper `Start-Process` parameters
- **Processes won't terminate**: The script waits up to 3 minutes, then continues anyway
- **Services still running**: Script waits up to 2 minutes, then proceeds with installation

## Intune Deployment Tips

1. **Package the binaries**: Include both the cleaner and installer in your deployment package
2. **Set execution policy**: Make sure PowerShell execution policy allows script execution
3. **Test first**: Run this on a test machine before deploying to production
4. **Monitor logs**: Check the log file on target machines for any issues

## Why This Exists

Cortex agents can get into various problematic states - corrupted installations, version conflicts, policy mismatches, or just general weirdness. Sometimes the standard uninstall process doesn't clean everything up properly, leaving behind registry entries, files, or services that interfere with a fresh installation.

This script provides a comprehensive cleanup approach that:
- Uses PAN's official cleaner tool for proper removal
- Handles process and service cleanup that standard uninstalls might miss
- Cleans up MSI-related issues that can block installations
- Provides detailed logging for troubleshooting
- Works reliably in remote deployment scenarios

It's the "nuclear option" when you need a guaranteed clean slate.

## Getting the XdrAgentCleaner

The `XdrAgentCleaner.exe` is provided by Palo Alto Networks. Check their knowledge base at `knowledgebase.paloaltonetworks.com` for the latest version and usage details.

## Disclaimer

This script performs a complete uninstall and reinstall of the Cortex agent. Make sure you have the proper uninstall token and that the endpoint can be offline for a few minutes during the process. Test in a non-production environment first.

---

*Created for those "functional but broken" agents that just won't update the normal way.*
