<#
.DESCRIPTION
    Script to set OSDCOMPUTERNAME variable based on device manufacturer and serial number
.EXAMPLE
    PowerShell.exe -ExecutionPolicy ByPass -File Set-OsdComputerName.ps1
.NOTES
    Author(s):  Scott Carter
    Modified:   08/22/2025
    Version:    1.01
#>

# Define constants for chassis types
$DesktopChassisTypes = @('3','4','5','6','7','13','15','16','35','36')
$LaptopChassisTypes  = @('8','9','10','11','12','14','18','21')
$ServerChassisTypes  = @('23','28')
$TabletChassisTypes  = @('30','31','32')

# Initialize variables hashtable
$TsVars = @{}

function Get-ChassisInfo {
    $VirtualHosts = @{
        'Virtual Machine'         = 'Hyper-V'
        'VMware Virtual Platform' = 'VMware'
        'VMware7,1'               = 'VMware'
        'VMware20,1'              = 'VMware'
        'VirtualBox'              = 'VirtualBox'
        'Xen'                     = 'Xen'
        'AHV'                     = 'Nutanix'
        'QWEMU'                   = 'ProxMox'
    }

    $ComputerSystem = Get-CimInstance -ClassName 'Win32_ComputerSystem'
    $IsVM = $VirtualHosts.ContainsKey($ComputerSystem.Model)

    $TsVars['IsVM'] = [string]$IsVM

    if (-not $IsVM) {
        $ChassisInfo = Get-CimInstance -ClassName 'Win32_SystemEnclosure'

        foreach ($Type in $ChassisInfo.ChassisTypes) {
            $TypeString = $Type.ToString()

            $TsVars['IsDesktop'] = [string]$DesktopChassisTypes.Contains($TypeString)
            $TsVars['IsLaptop']  = [string]$LaptopChassisTypes.Contains($TypeString)
            $TsVars['IsServer']  = [string]$ServerChassisTypes.Contains($TypeString)
            $TsVars['IsTablet']  = [string]$TabletChassisTypes.Contains($TypeString)
        }
    }
}

function Get-NetworkInfo {
    # Get MAC addresses of connected NICs
    $Nic = Get-CimInstance -ClassName 'Win32_NetworkAdapter' -Filter 'NetConnectionStatus = 2'
    $TsVars['MacAddress'] = ($Nic.MACAddress -join ',')
}

function Set-OsdComputerName {
    # Set name prefix based on type
    $NamePrefix = switch ($TsVars) {
        { $_['IsDesktop'] -eq 'True' } { 'DT'; break }
        { $_['IsLaptop']  -eq 'True' } { 'LT'; break }
        { $_['IsVM']      -eq 'True' } { 'VM'; break }
        Default { 'PC' }
    }

    # Remove non-hex characters from MAC address (case-insensitive)
    $NameSuffix = ($TsVars['MacAddress'] -replace '[^0-9A-Fa-f]', '')

    $TsVars['OSDCOMPUTERNAME'] = "$NamePrefix-$NameSuffix"
}

try {
    $TsEnv = New-Object -ComObject Microsoft.SMS.TSEnvironment -ErrorAction Stop
    $InTs = $true
} catch {
    $InTs = $false
}

if ($InTs) {
    $TsVars['IsDesktop']   = $TsEnv.Value('IsDesktop')
    $TsVars['IsLaptop']    = $TsEnv.Value('IsLaptop')
    $TsVars['IsVM']        = $TsEnv.Value('IsVM')
    $TsVars['MacAddress']  = $TsEnv.Value('MacAddress')
} else {
    Get-ChassisInfo
    Get-NetworkInfo
}

Set-OsdComputerName

if ($InTs) {
    Write-Output $TsVars['OSDCOMPUTERNAME']
} else {
    $TsVars.Keys | Sort-Object | ForEach-Object {
        Write-Host "$_ = $($TsVars[$_])" -BackgroundColor 'Blue' -ForegroundColor 'Black'
    }
}