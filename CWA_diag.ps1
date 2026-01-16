<#
.SYNOPSIS
Citrix Network Troubleshooting and Diagnostic Script

.DESCRIPTION
Comprehensive diagnostic script for troubleshooting Citrix connectivity issues.
Performs network checks, DNS resolution, proxy detection, event log analysis,
RSoP retrieval, installed software inventory, VPN detection, and identifies
potentially interfering software. Generates both console output and HTML report.

.VERSION
2.0.0

.DATE
2025-01-16

.AUTHOR
Filip Fronczak
#>

Clear-Host

#region Auto-Elevation
# Attempts to restart the script with elevated privileges if not already running as Administrator
if (-NOT ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] "Administrator"))  
{  
    $arguments = "& '" + $myinvocation.mycommand.definition + "'"
    try {
        Start-Process powershell -Verb runAs -ArgumentList $arguments -ErrorAction Stop
        Exit
    }
    catch {
        Write-ColorOutput "Unable to elevate permissions. Continuing with limited functionality." "Yellow"
        $global:isElevated = $false
    }
}
else {
    $global:isElevated = $true
}
#endregion

#region Helper Functions
# Outputs colored text to the console
function Write-ColorOutput($Message, $Color = "White") {
    Write-Host $Message -ForegroundColor $Color
}

# Appends content to the HTML report variable
function Add-ToHtmlReport($Content) {
    $script:htmlReport += $Content
}
#endregion

#region HTML Report Initialization
# Initialize HTML report with styling
$htmlReport = @"
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Citrix Network Report</title>
    <style>
        body { font-family: Arial, sans-serif; margin: 20px; line-height: 1.6; color: #333; }
        h1 { color: #0066cc; border-bottom: 2px solid #0066cc; padding-bottom: 10px; }
        h2 { color: #0066cc; margin-top: 30px; border-bottom: 1px solid #0066cc; padding-bottom: 5px; }
        h3 { color: #0066cc; margin-top: 20px; }
        .success { color: #28a745; }
        .warning { color: #ffc107; background-color: #fff3cd; padding: 2px 5px; }
        .error { color: #dc3545; }
        .info { color: #17a2b8; }
        ul, ol { margin-top: 5px; }
        table { border-collapse: collapse; width: 100%; margin-bottom: 20px; }
        th, td { border: 1px solid #ddd; padding: 8px; text-align: left; }
        th { background-color: #f2f2f2; }
        pre { white-space: pre-wrap; word-wrap: break-word; background-color: #f8f8f8; padding: 10px; border: 1px solid #ddd; }
        .software-table { font-size: 0.9em; }
        .software-table td { padding: 4px 8px; }
        .vpn-detected { background-color: #fff3cd; border-left: 4px solid #ffc107; padding: 10px; margin: 10px 0; }
        .interference-warning { background-color: #f8d7da; border-left: 4px solid #dc3545; padding: 10px; margin: 10px 0; }
    </style>
</head>
<body>
<h1>Citrix Network Report</h1>
"@
#endregion

#region Report File Setup
# Get current UTC date and time and set up report file path
$utcDateTime = (Get-Date).ToUniversalTime()
$reportFileName = $utcDateTime.ToString("yyyy-MM-dd_HH-mm") + "_$env:USERNAME" + "_CitrixNetReport.html"
$reportPath = [System.IO.Path]::Combine([Environment]::GetFolderPath("MyDocuments"), $reportFileName)
#endregion

#region System Information Collection
# Gather basic system information
$currentUser = $env:USERNAME
$computerName = $env:COMPUTERNAME
$ipAddress = (Get-NetIPAddress | Where-Object {$_.AddressFamily -eq "IPv4" -and $_.PrefixOrigin -eq "Dhcp"}).IPAddress
$os = Get-WmiObject -class Win32_OperatingSystem
$osVersion = "$($os.Caption) (Build $($os.BuildNumber))"

# Get Citrix Workspace App version from registry or WMI
try {
    $citrixApp = Get-WmiObject -Class Win32_Product | Where-Object { $_.Name -like "*Citrix Workspace*" }
    if ($citrixApp) {
        $citrixVersion = $citrixApp.Version
    } else {
        $citrixVersion = (Get-ItemProperty HKLM:\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall\* | 
            Where-Object { $_.DisplayName -like "*Citrix Workspace*" } | 
            Select-Object -First 1 DisplayVersion).DisplayVersion
    }
    
    if (-not $citrixVersion) {
        $citrixVersion = "Citrix Workspace App not found"
    }
} catch {
    $citrixVersion = "Unable to determine Citrix Workspace App version: $($_.Exception.Message)"
}

# Get network configuration details
$ipconfigAll = ipconfig /all | Out-String
$routePrint = route print | Out-String
$netRoutes = Get-NetRoute -AddressFamily IPv4 | 
    Sort-Object -Property ifMetric, RouteMetric |
    Format-Table -Property DestinationPrefix, NextHop, RouteMetric, ifMetric, InterfaceAlias -AutoSize | 
    Out-String

# Display system information in console
Write-ColorOutput "System Information:" "Cyan"
Write-ColorOutput "Date and Time: $($utcDateTime.ToString('yyyy-MM-dd HH:mm:ss UTC'))"
Write-ColorOutput "User: $currentUser"
Write-ColorOutput "Computer Name: $computerName"
Write-ColorOutput "IP Address: $ipAddress"
Write-ColorOutput "OS Version: $osVersion"
Write-ColorOutput "Citrix Workspace App Version: $citrixVersion"

Write-ColorOutput "`nipconfig /all Results:" "Cyan"
Write-ColorOutput $ipconfigAll

Write-ColorOutput "`nroute print Results:" "Cyan"
Write-ColorOutput $routePrint

Write-ColorOutput "`nGet-NetRoute Results:" "Cyan"
Write-ColorOutput $netRoutes

# Add system information to HTML report
Add-ToHtmlReport @"
<h2>System Information</h2>
<ul>
    <li><strong>Date and Time:</strong> $($utcDateTime.ToString('yyyy-MM-dd HH:mm:ss UTC'))</li>
    <li><strong>User:</strong> $currentUser</li>
    <li><strong>Computer Name:</strong> $computerName</li>
    <li><strong>IP Address:</strong> $ipAddress</li>
    <li><strong>OS Version:</strong> $osVersion</li>
    <li><strong>Citrix Workspace App Version:</strong> $citrixVersion</li>
</ul>

<h3>ipconfig /all Results:</h3>
<pre>$($ipconfigAll -replace '<', '&lt;' -replace '>', '&gt;')</pre>

<h3>route print Results:</h3>
<pre>$($routePrint -replace '<', '&lt;' -replace '>', '&gt;')</pre>

<h3>Get-NetRoute Results:</h3>
<pre>$($netRoutes -replace '<', '&lt;' -replace '>', '&gt;')</pre>
"@
#endregion

#region Network Adapter Information
# Collect and display information about active network adapters
Write-ColorOutput "`nActive Network Adapters:" "Cyan"
Add-ToHtmlReport "<h3>Active Network Adapters</h3>"
Get-NetAdapter | Where-Object { $_.Status -eq "Up" } | ForEach-Object {
    $adapter = $_
    
    Write-ColorOutput "Adapter: $($adapter.Name)" "Cyan"
    Write-ColorOutput "Interface Description: $($adapter.InterfaceDescription)"
    Write-ColorOutput "Status: $($adapter.Status)"
    Write-ColorOutput "Mac Address: $($adapter.MacAddress)"
    Write-ColorOutput "Link Speed: $($adapter.LinkSpeed)"
    
    Write-ColorOutput "`nAdvanced Properties:" "Yellow"
    $advancedProperties = $adapter | Get-NetAdapterAdvancedProperty | Select-Object Name, DisplayName, DisplayValue | Format-Table -AutoSize | Out-String
    Write-Host $advancedProperties

    Write-ColorOutput "Binding Information:" "Yellow"
    $bindingInfo = $adapter | Get-NetAdapterBinding | Select-Object Name, DisplayName, Enabled | Format-Table -AutoSize | Out-String
    Write-Host $bindingInfo

    Write-ColorOutput ("-" * 80)

    Add-ToHtmlReport @"
<h4>Adapter: $($adapter.Name)</h4>
<ul>
    <li><strong>Interface Description:</strong> $($adapter.InterfaceDescription)</li>
    <li><strong>Status:</strong> $($adapter.Status)</li>
    <li><strong>Mac Address:</strong> $($adapter.MacAddress)</li>
    <li><strong>Link Speed:</strong> $($adapter.LinkSpeed)</li>
</ul>
<h5>Advanced Properties:</h5>
<pre>$($advancedProperties)</pre>
<h5>Binding Information:</h5>
<pre>$($bindingInfo)</pre>
"@
}

Write-ColorOutput ""
#endregion

#region Network Test Functions
# Performs ICMP ping test to specified target and reports results
function Test-Ping($Target, $Description) {
    Write-ColorOutput "Pinging $Description ($Target)" "Cyan"
    $pingResults = Test-Connection -ComputerName $Target -Count 4 -ErrorAction SilentlyContinue
    if ($pingResults) {
        $averageTime = ($pingResults | Measure-Object -Property ResponseTime -Average).Average
        Write-ColorOutput "$Description ($Target) is reachable." "Green"
        Write-ColorOutput "  Average response time: $($averageTime.ToString("0.00")) ms"
        Add-ToHtmlReport "<p class='success'>$Description ($Target) is reachable.<br>Average response time: $($averageTime.ToString("0.00")) ms</p>`n"
    } else {
        Write-ColorOutput "Cannot reach $Description ($Target)." "Red"
        Write-ColorOutput "  This may indicate network connectivity issues or the target being offline."
        Add-ToHtmlReport "<p class='error'>Cannot reach $Description ($Target).<br>This may indicate network connectivity issues or the target being offline.</p>`n"
    }
}

# Tests TCP connectivity to DNS server on port 53
function Test-DnsPort($Server) {
    $result = Test-NetConnection -ComputerName $Server -Port 53 -WarningAction SilentlyContinue
    if ($result.TcpTestSucceeded) {
        Write-ColorOutput "Connection to DNS Server $Server on port 53 succeeded." "Green"
        Add-ToHtmlReport "<p class='success'>Connection to DNS Server $Server on port 53 succeeded.</p>"
    } else {
        Write-ColorOutput "Connection to DNS Server $Server on port 53 failed." "Red"
        Add-ToHtmlReport "<p class='error'>Connection to DNS Server $Server on port 53 failed.</p>"
    }
}

# Tests HTTP/HTTPS connectivity to a URL and measures response time
function Test-HTMLConnectivity($URL) {
    try {
        $startTime = Get-Date
        $response = Invoke-WebRequest -Uri $URL -UseBasicParsing -TimeoutSec 30 -ErrorAction Stop
        $endTime = Get-Date
        $responseTime = ($endTime - $startTime).TotalMilliseconds

        Write-ColorOutput "HTML connectivity test to $URL successful." "Green"
        Write-ColorOutput "  Status Code: $($response.StatusCode)"
        Write-ColorOutput "  Response Time: $($responseTime.ToString("0.00")) ms"
        Add-ToHtmlReport "<p class='success'>HTML connectivity test to $URL successful.</p>"
        Add-ToHtmlReport "<p>Status Code: $($response.StatusCode)</p>"
        Add-ToHtmlReport "<p>Response Time: $($responseTime.ToString("0.00")) ms</p>"
    } catch {
        $endTime = Get-Date
        $responseTime = ($endTime - $startTime).TotalMilliseconds

        if ($URL -eq "https://global.g.nssvc.net" -and $_.Exception.Response.StatusCode -eq 503) {
            Write-ColorOutput "HTML connectivity test to $URL successful (Expected Service Unavailable)." "Green"
            Write-ColorOutput "  Status Code: 503 (Service Unavailable)"
            Write-ColorOutput "  Response Time: $($responseTime.ToString("0.00")) ms"
            Add-ToHtmlReport "<p class='success'>HTML connectivity test to $URL successful (Expected Service Unavailable).</p>"
            Add-ToHtmlReport "<p>Status Code: 503 (Service Unavailable)</p>"
            Add-ToHtmlReport "<p>Response Time: $($responseTime.ToString("0.00")) ms</p>"
        } else {
            Write-ColorOutput "HTML connectivity test to $URL failed." "Red"
            Write-ColorOutput "  Error: $($_.Exception.Message)"
            Write-ColorOutput "  Response Time: $($responseTime.ToString("0.00")) ms"
            Add-ToHtmlReport "<p class='error'>HTML connectivity test to $URL failed.</p>"
            Add-ToHtmlReport "<p>Error: $($_.Exception.Message)</p>"
            Add-ToHtmlReport "<p>Response Time: $($responseTime.ToString("0.00")) ms</p>"

            if ($_.Exception.GetType().Name -eq "WebException") {
                $webException = $_.Exception
                if ($webException.Response) {
                    $responseStatus = [int]$webException.Response.StatusCode
                    Write-ColorOutput "  Status Code: $responseStatus"
                    Add-ToHtmlReport "<p>Status Code: $responseStatus</p>"
                }
            }
        }
    }
}
#endregion

#region Network Connectivity Checks
# Step 1: Basic network connectivity check
Write-ColorOutput "`nStep 1: Checking Network Connection" "Cyan"
Add-ToHtmlReport "<h2>Network Connection Check</h2>"
Test-Ping "8.8.8.8" "Google DNS"
$defaultGateway = (Get-NetRoute -DestinationPrefix 0.0.0.0/0 | Select-Object -First 1).NextHop
Test-Ping $defaultGateway "Default Gateway"

# Step 2: Network resources and domain membership check
Write-ColorOutput "`nStep 2: Testing Access to Network Resources" "Cyan"
Add-ToHtmlReport "<h2>Network Resources Access Test</h2>"
$isDomainJoined = (Get-WmiObject -Class Win32_ComputerSystem).PartOfDomain
if ($isDomainJoined) {
    $domain = (Get-WmiObject -Class Win32_ComputerSystem).Domain
    Write-ColorOutput "This PC is a domain member." "Green"
    Write-ColorOutput "  Domain: $domain"
    Add-ToHtmlReport "<p class='success'>This PC is a domain member.<br>Domain: $domain</p>`n"
    $domainController = (Get-ADDomainController -Discover -NextClosestSite).HostName
    Test-Ping $domainController "Domain Controller"
} else {
    Write-ColorOutput "This PC is not a domain member. Skipping Domain Controller ping." "Yellow"
    Write-ColorOutput "  Join a domain to access domain resources and services."
    Add-ToHtmlReport "<p class='warning'>This PC is not a domain member. Skipping Domain Controller ping.<br>Join a domain to access domain resources and services.</p>`n"
}

# DNS server connectivity check
Write-ColorOutput "`nPinging DNS Servers and Testing Port 53" "Cyan"
Add-ToHtmlReport "<h3>DNS Servers</h3>"
$dnsServers = Get-DnsClientServerAddress -AddressFamily IPv4 | Select-Object -ExpandProperty ServerAddresses -Unique
foreach ($dnsServer in $dnsServers) {
    Test-Ping $dnsServer "DNS Server"
    Test-DnsPort $dnsServer
}
#endregion

#region Citrix StoreFront Check
# Step 3: Citrix StoreFront resolution and connectivity
Write-ColorOutput "`nStep 3: Resolving and Checking Network Path to Citrix StoreFront" "Cyan"
Add-ToHtmlReport "<h2>Citrix StoreFront Check</h2>"
$citrixServer = "circlekvdi.cloud.com"
Write-ColorOutput "Resolving Citrix StoreFront Server ($citrixServer)" "Cyan"
Add-ToHtmlReport "<h3>Resolving Citrix StoreFront Server ($citrixServer)</h3>"
try {
    $resolvedIPs = [System.Net.Dns]::GetHostAddresses($citrixServer)
    Write-ColorOutput "Successfully resolved $citrixServer" "Green"
    Write-ColorOutput "  IP Addresses:"
    Add-ToHtmlReport "<p class='success'>Successfully resolved $citrixServer</p>`n<p>IP Addresses:</p>`n<ul>"
    foreach ($ip in $resolvedIPs) {
        Write-ColorOutput "    $($ip.IPAddressToString)"
        Add-ToHtmlReport "<li>$($ip.IPAddressToString)</li>`n"
    }
    Add-ToHtmlReport "</ul>`n"
} catch {
    Write-ColorOutput "Failed to resolve $citrixServer" "Red"
    Write-ColorOutput "  Error: $($_.Exception.Message)"
    Write-ColorOutput "  This may indicate DNS issues or an incorrect server name."
    Add-ToHtmlReport "<p class='error'>Failed to resolve $citrixServer<br>Error: $($_.Exception.Message)<br>This may indicate DNS issues or an incorrect server name.</p>`n"
}

# Perform nslookup for Citrix server
Write-ColorOutput "`nPerforming nslookup for $citrixServer" "Cyan"
Add-ToHtmlReport "<h3>nslookup for $citrixServer</h3>"
$nslookupResult = nslookup $citrixServer 2>$null | Out-String
Write-ColorOutput $nslookupResult
Add-ToHtmlReport "<pre>$nslookupResult</pre>"

Test-Ping $citrixServer "Citrix Server"

# HTML connectivity test for Citrix StoreFront
Write-ColorOutput "`nTesting HTML Connectivity to Citrix StoreFront" "Cyan"
Add-ToHtmlReport "<h3>HTML Connectivity Test for Citrix StoreFront</h3>"
Test-HTMLConnectivity "https://$citrixServer"

# Route trace to Citrix server
Write-ColorOutput "`nTracing Route to Citrix Server" "Cyan"
Write-ColorOutput "Tracing route to $citrixServer. This may take a moment..." "Yellow"
Add-ToHtmlReport "<h3>Route Trace to Citrix Server</h3>"
$traceRoute = Test-NetConnection -ComputerName $citrixServer -TraceRoute
Write-ColorOutput "Route to $citrixServer\:"
Add-ToHtmlReport "<p>Route to $citrixServer\:</p>`n<ol>"
foreach ($hop in $traceRoute.TraceRoute) {
    Write-ColorOutput "  Hop: $hop"
    Add-ToHtmlReport "<li>$hop</li>`n"
}
Add-ToHtmlReport "</ol>`n"
Write-ColorOutput "Total hops: $($traceRoute.TraceRoute.Count)"
Add-ToHtmlReport "<p>Total hops: $($traceRoute.TraceRoute.Count)</p>`n"
if ($traceRoute.PingSucceeded) {
    Write-ColorOutput "Route trace completed successfully." "Green"
    Add-ToHtmlReport "<p class='success'>Route trace completed successfully.</p>`n"
} else {
    Write-ColorOutput "Route trace completed, but final destination not reached." "Yellow"
    Write-ColorOutput "  This may indicate network issues or firewalls blocking ICMP traffic."
    Add-ToHtmlReport "<p class='warning'>Route trace completed, but final destination not reached.<br>This may indicate network issues or firewalls blocking ICMP traffic.</p>`n"
}
#endregion

#region Global NSSVC Check
# Step 4: global.g.nssvc.net resolution and connectivity
Write-ColorOutput "`nStep 4: Resolving and Checking Network Path to global.g.nssvc.net" "Cyan"
Add-ToHtmlReport "<h2>global.g.nssvc.net Check</h2>"
$nssvcServer = "global.g.nssvc.net"
Write-ColorOutput "Resolving global.g.nssvc.net Server ($nssvcServer)" "Cyan"
Add-ToHtmlReport "<h3>Resolving global.g.nssvc.net Server ($nssvcServer)</h3>"
try {
    $resolvedIPs = [System.Net.Dns]::GetHostAddresses($nssvcServer)
    Write-ColorOutput "Successfully resolved $nssvcServer" "Green"
    Write-ColorOutput "  IP Addresses:"
    Add-ToHtmlReport "<p class='success'>Successfully resolved $nssvcServer</p>`n<p>IP Addresses:</p>`n<ul>"
    foreach ($ip in $resolvedIPs) {
        Write-ColorOutput "    $($ip.IPAddressToString)"
        Add-ToHtmlReport "<li>$($ip.IPAddressToString)</li>`n"
    }
    Add-ToHtmlReport "</ul>`n"
} catch {
    Write-ColorOutput "Failed to resolve $nssvcServer" "Red"
    Write-ColorOutput "  Error: $($_.Exception.Message)"
    Write-ColorOutput "  This may indicate DNS issues or an incorrect server name."
    Add-ToHtmlReport "<p class='error'>Failed to resolve $nssvcServer<br>Error: $($_.Exception.Message)<br>This may indicate DNS issues or an incorrect server name.</p>`n"
}

# Perform nslookup for nssvc server
Write-ColorOutput "`nPerforming nslookup for $nssvcServer" "Cyan"
Add-ToHtmlReport "<h3>nslookup for $nssvcServer</h3>"
$nslookupResult = nslookup $nssvcServer 2>$null | Out-String
Write-ColorOutput $nslookupResult
Add-ToHtmlReport "<pre>$nslookupResult</pre>"

Test-Ping $nssvcServer "global.g.nssvc.net Server"

# HTML connectivity test for nssvc
Write-ColorOutput "`nTesting HTML Connectivity to global.g.nssvc.net" "Cyan"
Add-ToHtmlReport "<h3>HTML Connectivity Test for global.g.nssvc.net</h3>"
Test-HTMLConnectivity "https://$nssvcServer"

# Route trace to nssvc server
Write-ColorOutput "`nTracing Route to global.g.nssvc.net Server" "Cyan"
Write-ColorOutput "Tracing route to $nssvcServer. This may take a moment..." "Yellow"
Add-ToHtmlReport "<h3>Route Trace to global.g.nssvc.net Server</h3>"
$traceRoute = Test-NetConnection -ComputerName $nssvcServer -TraceRoute
Write-ColorOutput "Route to $nssvcServer\:"
Add-ToHtmlReport "<p>Route to $nssvcServer\:</p>`n<ol>"
foreach ($hop in $traceRoute.TraceRoute) {
    Write-ColorOutput "  Hop: $hop"
    Add-ToHtmlReport "<li>$hop</li>`n"
}
Add-ToHtmlReport "</ol>`n"
Write-ColorOutput "Total hops: $($traceRoute.TraceRoute.Count)"
Add-ToHtmlReport "<p>Total hops: $($traceRoute.TraceRoute.Count)</p>`n"
if ($traceRoute.PingSucceeded) {
    Write-ColorOutput "Route trace completed successfully." "Green"
    Add-ToHtmlReport "<p class='success'>Route trace completed successfully.</p>`n"
} else {
    Write-ColorOutput "Route trace completed, but final destination not reached." "Yellow"
    Write-ColorOutput "  This may indicate network issues or firewalls blocking ICMP traffic."
    Add-ToHtmlReport "<p class='warning'>Route trace completed, but final destination not reached.<br>This may indicate network issues or firewalls blocking ICMP traffic.</p>`n"
}
#endregion

#region Proxy Settings Check
# Step 5: Proxy configuration detection and testing
Write-ColorOutput "`nStep 5: Checking Proxy Settings" "Cyan"
Add-ToHtmlReport "<h2>Proxy Settings</h2>"

$proxyServer = (Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings').ProxyServer
$proxyEnable = (Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings').ProxyEnable

if ($proxyEnable -eq 1 -and $proxyServer) {
    Write-ColorOutput "Proxy is enabled" "Yellow"
    Write-ColorOutput "Proxy Server: $proxyServer"
    Add-ToHtmlReport "<p class='warning'>Proxy is enabled</p>"
    Add-ToHtmlReport "<p>Proxy Server: $proxyServer</p>"

    $proxyAddress = $proxyServer -replace ':\d+$', ''

    Write-ColorOutput "`nTracing Route to Proxy Server" "Cyan"
    Write-ColorOutput "Tracing route to $proxyAddress. This may take a moment..." "Yellow"
    Add-ToHtmlReport "<h3>Route Trace to Proxy Server</h3>"
    $traceRoute = Test-NetConnection -ComputerName $proxyAddress -TraceRoute
    Write-ColorOutput "Route to $proxyAddress\:"
    Add-ToHtmlReport "<p>Route to $proxyAddress\:</p>`n<ol>"
    foreach ($hop in $traceRoute.TraceRoute) {
        Write-ColorOutput "  Hop: $hop"
        Add-ToHtmlReport "<li>$hop</li>`n"
    }
    Add-ToHtmlReport "</ol>`n"
    Write-ColorOutput "Total hops: $($traceRoute.TraceRoute.Count)"
    Add-ToHtmlReport "<p>Total hops: $($traceRoute.TraceRoute.Count)</p>`n"
    if ($traceRoute.PingSucceeded) {
        Write-ColorOutput "Route trace to proxy completed successfully." "Green"
        Add-ToHtmlReport "<p class='success'>Route trace to proxy completed successfully.</p>`n"
    } else {
        Write-ColorOutput "Route trace to proxy completed, but final destination not reached." "Yellow"
        Write-ColorOutput "  This may indicate network issues or firewalls blocking ICMP traffic."
        Add-ToHtmlReport "<p class='warning'>Route trace to proxy completed, but final destination not reached.<br>This may indicate network issues or firewalls blocking ICMP traffic.</p>`n"
    }
} elseif ($proxyEnable -eq 0) {
    Write-ColorOutput "Proxy is disabled" "Green"
    Add-ToHtmlReport "<p class='success'>Proxy is disabled</p>"
} else {
    Write-ColorOutput "No proxy settings found" "Cyan"
    Add-ToHtmlReport "<p>No proxy settings found</p>"
}
#endregion

#region Network Event Logs
# Retrieves and displays network-related events from the System event log
function Get-NetworkEventLogs {
    Write-ColorOutput "`nStep 6: Checking Network Event Logs" "Cyan"
    Add-ToHtmlReport "<h2>Network Event Logs</h2>"
    $startTime = (Get-Date).AddHours(-24)
    $events = Get-WinEvent -FilterHashtable @{
        LogName = 'System'
        StartTime = $startTime
        ProviderName = @('Tcpip', 'Netlogon', 'NDIS', 'netbt')
    } -ErrorAction SilentlyContinue

    if ($events) {
        Write-ColorOutput "Network-related events in the last 24 hours:" "Yellow"
        Add-ToHtmlReport "<p>Network-related events in the last 24 hours:</p>"
        Add-ToHtmlReport "<table><tr><th>Time</th><th>Level</th><th>Source</th><th>Event ID</th><th>Message</th></tr>"
        foreach ($event in $events) {
            Write-ColorOutput "Time: $($event.TimeCreated)" "Cyan"
            Write-ColorOutput "Level: $($event.LevelDisplayName)" "Cyan"
            Write-ColorOutput "Source: $($event.ProviderName)" "Cyan"
            Write-ColorOutput "Event ID: $($event.Id)" "Cyan"
            Write-ColorOutput "Message: $($event.Message)"
            Write-ColorOutput ("-" * 50)

            Add-ToHtmlReport @"
<tr>
    <td>$($event.TimeCreated)</td>
    <td>$($event.LevelDisplayName)</td>
    <td>$($event.ProviderName)</td>
    <td>$($event.Id)</td>
    <td>$($event.Message -replace "`n", "<br>")</td>
</tr>
"@
        }
        Add-ToHtmlReport "</table>"
    } else {
        Write-ColorOutput "No network-related events found in the last 24 hours from specified sources." "Green"
        Add-ToHtmlReport "<p class='success'>No network-related events found in the last 24 hours from specified sources.</p>"
    }
}
#endregion

#region RSoP Information
# Retrieves Resultant Set of Policy information for troubleshooting GPO issues
function Get-RSoPInfo {
    Write-ColorOutput "`nStep 7: Retrieving Policy Information" "Cyan"
    Add-ToHtmlReport "<h2>Policy Information</h2>"

    try {
        if (Get-Module -ListAvailable -Name GroupPolicy) {
            Import-Module GroupPolicy
            
            if ($global:isElevated) {
                try {
                    $rsop = Get-GPResultantSetOfPolicy -ReportType Html -Path "$env:TEMP\RSoP.html" -Scope Computer -ErrorAction Stop
                    Write-ColorOutput "Successfully generated Machine RSoP." "Green"
                }
                catch {
                    Write-ColorOutput "Unable to generate Machine RSoP. Falling back to User RSoP." "Yellow"
                    $rsop = Get-GPResultantSetOfPolicy -ReportType Html -Path "$env:TEMP\RSoP.html" -Scope User -ErrorAction Stop
                }
            }
            else {
                Write-ColorOutput "Running without elevation. Generating User RSoP only." "Yellow"
                $rsop = Get-GPResultantSetOfPolicy -ReportType Html -Path "$env:TEMP\RSoP.html" -Scope User -ErrorAction Stop
            }

            $rsopContent = Get-Content "$env:TEMP\RSoP.html" -Raw
            $bodyContent = $rsopContent -replace "(?s).*<body[^>]*>(.*)</body>.*", '$1'

            Write-ColorOutput "RSoP Summary:" "Yellow"
            $summary = $bodyContent -replace "(?s).*<h1[^>]*>(.*?)</h1>.*", '$1'
            Write-ColorOutput $summary

            Add-ToHtmlReport $bodyContent

            Write-ColorOutput "Full RSoP report generated successfully." "Green"
            Add-ToHtmlReport "<p class='success'>Full RSoP report generated successfully.</p>"
        } else {
            Write-ColorOutput "Group Policy module not available. Retrieving basic policy information." "Yellow"
            Add-ToHtmlReport "<p class='warning'>Group Policy module not available. Retrieving basic policy information.</p>"

            Write-ColorOutput "Computer Policy:" "Yellow"
            Add-ToHtmlReport "<h3>Computer Policy:</h3>"
            if ($global:isElevated) {
                $computerPolicy = gpresult /scope computer /r
                $computerPolicy | ForEach-Object {
                    Write-ColorOutput $_
                    Add-ToHtmlReport "<pre>$_</pre>"
                }
            } else {
                $message = "Unable to retrieve Computer Policy. Elevated permissions required."
                Write-ColorOutput $message "Yellow"
                Add-ToHtmlReport "<p class='warning'>$message</p>"
            }

            Write-ColorOutput "`nUser Policy:" "Yellow"
            Add-ToHtmlReport "<h3>User Policy:</h3>"
            $userPolicy = gpresult /scope user /r
            $userPolicy | ForEach-Object {
                Write-ColorOutput $_
                Add-ToHtmlReport "<pre>$_</pre>"
            }
        }
    }
    catch {
        Write-ColorOutput "Failed to retrieve policy information" "Red"
        Write-ColorOutput "  Error: $($_.Exception.Message)"
        Add-ToHtmlReport "<p class='error'>Failed to retrieve policy information<br>Error: $($_.Exception.Message)</p>"
    }
    finally {
        if (Test-Path "$env:TEMP\RSoP.html") {
            Remove-Item "$env:TEMP\RSoP.html" -Force
        }
    }
}
#endregion

#region Citrix Processes
# Lists running processes from the Citrix ICA Client installation directory
function Get-CitrixProcesses {
    Write-ColorOutput "`nStep 8: Listing Citrix ICA Client Processes" "Cyan"
    Add-ToHtmlReport "<h2>Citrix ICA Client Processes</h2>"

    $citrixPath = "C:\Program Files (x86)\Citrix\ICA Client"
    if (Test-Path $citrixPath) {
        $citrixExes = Get-ChildItem -Path $citrixPath -Recurse -Include *.exe
        $citrixProcesses = Get-Process | Where-Object { $citrixExes.FullName -contains $_.Path }

        if ($citrixProcesses) {
            Write-ColorOutput "Processes using executables from $citrixPath" "Yellow"
            Add-ToHtmlReport "<p>Processes using executables from $citrixPath</p>"
            Add-ToHtmlReport "<table><tr><th>Process Name</th><th>PID</th><th>Path</th></tr>"

            foreach ($process in $citrixProcesses) {
                Write-ColorOutput "Process Name: $($process.Name)" "Cyan"
                Write-ColorOutput "PID: $($process.Id)"
                Write-ColorOutput "Path: $($process.Path)"
                Write-ColorOutput ("-" * 50)

                Add-ToHtmlReport @"
<tr>
    <td>$($process.Name)</td>
    <td>$($process.Id)</td>
    <td>$($process.Path)</td>
</tr>
"@
            }

            Add-ToHtmlReport "</table>"
        } else {
            Write-ColorOutput "No processes found using executables from $citrixPath" "Yellow"
            Add-ToHtmlReport "<p class='warning'>No processes found using executables from $citrixPath</p>"
        }
    } else {
        Write-ColorOutput "Citrix ICA Client folder not found at $citrixPath" "Red"
        Add-ToHtmlReport "<p class='error'>Citrix ICA Client folder not found at $citrixPath</p>"
    }
}
#endregion

#region Installed Software Inventory
# Retrieves complete list of installed software from registry (both 32-bit and 64-bit)
function Get-InstalledSoftware {
    Write-ColorOutput "`nStep 9: Retrieving Installed Software" "Cyan"
    Add-ToHtmlReport "<h2>Installed Software</h2>"
    
    $installedSoftware = @()
    
    # Registry paths for installed software (both 32-bit and 64-bit)
    $registryPaths = @(
        "HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*"
    )
    
    foreach ($path in $registryPaths) {
        try {
            $software = Get-ItemProperty $path -ErrorAction SilentlyContinue | 
                Where-Object { $_.DisplayName -and $_.DisplayName.Trim() -ne "" } |
                Select-Object @{N='Name';E={$_.DisplayName}}, 
                              @{N='Version';E={$_.DisplayVersion}}, 
                              @{N='Publisher';E={$_.Publisher}},
                              @{N='InstallDate';E={$_.InstallDate}},
                              @{N='InstallLocation';E={$_.InstallLocation}}
            
            if ($software) {
                $installedSoftware += $software
            }
        }
        catch {
            Write-ColorOutput "Error reading registry path '$path': $($_.Exception.Message)" "Yellow"
        }
    }
    
    # Remove duplicates and sort by name
    $installedSoftware = $installedSoftware | Sort-Object Name -Unique
    
    $softwareCount = ($installedSoftware | Measure-Object).Count
    Write-ColorOutput "Found $softwareCount installed applications" "Green"
    Add-ToHtmlReport "<p class='info'>Found $softwareCount installed applications</p>"
    
    # Display in console (abbreviated)
    Write-ColorOutput "`nInstalled Software List:" "Yellow"
    $installedSoftware | Format-Table -Property Name, Version, Publisher -AutoSize | Out-String | Write-Host
    
    # Add full list to HTML report
    Add-ToHtmlReport "<table class='software-table'><tr><th>Name</th><th>Version</th><th>Publisher</th><th>Install Date</th></tr>"
    foreach ($app in $installedSoftware) {
        $escapedName = if ($app.Name) { $app.Name -replace '<', '&lt;' -replace '>', '&gt;' } else { "" }
        $escapedVersion = if ($app.Version) { $app.Version -replace '<', '&lt;' -replace '>', '&gt;' } else { "" }
        $escapedPublisher = if ($app.Publisher) { $app.Publisher -replace '<', '&lt;' -replace '>', '&gt;' } else { "" }
        $installDate = if ($app.InstallDate) { $app.InstallDate } else { "" }
        
        Add-ToHtmlReport @"
<tr>
    <td>$escapedName</td>
    <td>$escapedVersion</td>
    <td>$escapedPublisher</td>
    <td>$installDate</td>
</tr>
"@
    }
    Add-ToHtmlReport "</table>"
    
    return $installedSoftware
}
#endregion

#region VPN Detection
# Detects VPN software, active VPN connections, and VPN-related network adapters
function Get-VPNStatus {
    Write-ColorOutput "`nStep 10: Detecting VPN Software and Connections" "Cyan"
    Add-ToHtmlReport "<h2>VPN Detection</h2>"
    
    $vpnDetected = $false
    $vpnFindings = @()
    
    # Known VPN software patterns for detection
    $vpnPatterns = @(
        # Enterprise VPN clients
        "Cisco AnyConnect*",
        "Cisco Secure Client*",
        "GlobalProtect*",
        "Palo Alto*",
        "Pulse Secure*",
        "Ivanti Secure Access*",
        "Juniper*VPN*",
        "F5*VPN*",
        "F5 Access*",
        "BIG-IP*",
        "Fortinet*",
        "FortiClient*",
        "SonicWall*",
        "NetExtender*",
        "Check Point*VPN*",
        "Endpoint Security VPN*",
        "Zscaler*",
        "Netskope*",
        "Cloudflare WARP*",
        "WireGuard*",
        "OpenVPN*",
        "Viscosity*",
        "Tunnelblick*",
        "Pritunl*",
        "Perimeter 81*",
        "Tailscale*",
        "ZeroTier*",
        
        # Consumer VPN clients
        "NordVPN*",
        "ExpressVPN*",
        "Surfshark*",
        "CyberGhost*",
        "Private Internet Access*",
        "PIA*VPN*",
        "IPVanish*",
        "ProtonVPN*",
        "Windscribe*",
        "Hotspot Shield*",
        "TunnelBear*",
        "Mullvad*",
        "HideMyAss*",
        "VyprVPN*",
        "StrongVPN*",
        "Norton*VPN*",
        "Avast*VPN*",
        "AVG*VPN*",
        "Kaspersky*VPN*",
        "Bitdefender*VPN*",
        "McAfee*VPN*"
    )
    
    #region Check installed VPN software
    Write-ColorOutput "`nChecking for installed VPN software..." "Yellow"
    Add-ToHtmlReport "<h3>Installed VPN Software</h3>"
    
    $registryPaths = @(
        "HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*"
    )
    
    $vpnSoftware = @()
    foreach ($path in $registryPaths) {
        try {
            $software = Get-ItemProperty $path -ErrorAction SilentlyContinue | 
                Where-Object { $_.DisplayName }
            
            foreach ($app in $software) {
                foreach ($pattern in $vpnPatterns) {
                    if ($app.DisplayName -like $pattern) {
                        $vpnSoftware += [PSCustomObject]@{
                            Name = $app.DisplayName
                            Version = $app.DisplayVersion
                            Publisher = $app.Publisher
                        }
                        break
                    }
                }
            }
        }
        catch {
            # Silently continue if registry path is inaccessible
        }
    }
    
    $vpnSoftware = $vpnSoftware | Sort-Object Name -Unique
    
    if ($vpnSoftware) {
        $vpnDetected = $true
        Write-ColorOutput "VPN software detected:" "Yellow"
        Add-ToHtmlReport "<div class='vpn-detected'><strong>VPN Software Detected:</strong><ul>"
        foreach ($vpn in $vpnSoftware) {
            Write-ColorOutput "  - $($vpn.Name) (Version: $($vpn.Version))" "Yellow"
            Add-ToHtmlReport "<li>$($vpn.Name) - Version: $($vpn.Version) - Publisher: $($vpn.Publisher)</li>"
            $vpnFindings += "Installed: $($vpn.Name)"
        }
        Add-ToHtmlReport "</ul></div>"
    } else {
        Write-ColorOutput "No VPN software detected in installed applications." "Green"
        Add-ToHtmlReport "<p class='success'>No VPN software detected in installed applications.</p>"
    }
    #endregion
    
    #region Check Windows built-in VPN connections
    Write-ColorOutput "`nChecking Windows built-in VPN connections..." "Yellow"
    Add-ToHtmlReport "<h3>Windows Built-in VPN Connections</h3>"
    
    try {
        $windowsVpnConnections = Get-VpnConnection -ErrorAction SilentlyContinue
        if ($windowsVpnConnections) {
            $vpnDetected = $true
            Write-ColorOutput "Windows VPN connections configured:" "Yellow"
            Add-ToHtmlReport "<div class='vpn-detected'><strong>Windows VPN Connections:</strong>"
            Add-ToHtmlReport "<table><tr><th>Name</th><th>Server</th><th>Type</th><th>Status</th></tr>"
            
            foreach ($vpn in $windowsVpnConnections) {
                $status = if ($vpn.ConnectionStatus -eq "Connected") { "Connected" } else { "Disconnected" }
                $statusColor = if ($vpn.ConnectionStatus -eq "Connected") { "Red" } else { "Green" }
                
                Write-ColorOutput "  - $($vpn.Name): $($vpn.ServerAddress) [$status]" $statusColor
                Add-ToHtmlReport "<tr><td>$($vpn.Name)</td><td>$($vpn.ServerAddress)</td><td>$($vpn.TunnelType)</td><td>$status</td></tr>"
                $vpnFindings += "Windows VPN: $($vpn.Name) [$status]"
            }
            Add-ToHtmlReport "</table></div>"
        } else {
            Write-ColorOutput "No Windows built-in VPN connections configured." "Green"
            Add-ToHtmlReport "<p class='success'>No Windows built-in VPN connections configured.</p>"
        }
    }
    catch {
        Write-ColorOutput "Unable to query Windows VPN connections: $($_.Exception.Message)" "Yellow"
        Add-ToHtmlReport "<p class='warning'>Unable to query Windows VPN connections.</p>"
    }
    #endregion
    
    #region Check for VPN network adapters
    Write-ColorOutput "`nChecking for VPN network adapters..." "Yellow"
    Add-ToHtmlReport "<h3>VPN Network Adapters</h3>"
    
    $vpnAdapterPatterns = @(
        "*VPN*",
        "*Cisco*",
        "*AnyConnect*",
        "*GlobalProtect*",
        "*Pulse*",
        "*Juniper*",
        "*Fortinet*",
        "*FortiClient*",
        "*SonicWall*",
        "*Check Point*",
        "*Zscaler*",
        "*WireGuard*",
        "*OpenVPN*",
        "*TAP-Windows*",
        "*TAP-Win32*",
        "*Wintun*",
        "*NordVPN*",
        "*ExpressVPN*",
        "*Surfshark*",
        "*ProtonVPN*",
        "*Tailscale*",
        "*ZeroTier*",
        "*Cloudflare*",
        "*WARP*"
    )
    
    $vpnAdapters = @()
    $allAdapters = Get-NetAdapter -ErrorAction SilentlyContinue
    
    foreach ($adapter in $allAdapters) {
        foreach ($pattern in $vpnAdapterPatterns) {
            if ($adapter.InterfaceDescription -like $pattern -or $adapter.Name -like $pattern) {
                $vpnAdapters += $adapter
                break
            }
        }
    }
    
    if ($vpnAdapters) {
        $vpnDetected = $true
        Write-ColorOutput "VPN network adapters detected:" "Yellow"
        Add-ToHtmlReport "<div class='vpn-detected'><strong>VPN Network Adapters:</strong>"
        Add-ToHtmlReport "<table><tr><th>Name</th><th>Description</th><th>Status</th><th>MAC Address</th></tr>"
        
        foreach ($adapter in $vpnAdapters) {
            $statusColor = if ($adapter.Status -eq "Up") { "Red" } else { "Green" }
            Write-ColorOutput "  - $($adapter.Name): $($adapter.InterfaceDescription) [$($adapter.Status)]" $statusColor
            Add-ToHtmlReport "<tr><td>$($adapter.Name)</td><td>$($adapter.InterfaceDescription)</td><td>$($adapter.Status)</td><td>$($adapter.MacAddress)</td></tr>"
            $vpnFindings += "Adapter: $($adapter.Name) [$($adapter.Status)]"
        }
        Add-ToHtmlReport "</table></div>"
    } else {
        Write-ColorOutput "No VPN network adapters detected." "Green"
        Add-ToHtmlReport "<p class='success'>No VPN network adapters detected.</p>"
    }
    #endregion
    
    #region Check for active RAS connections
    Write-ColorOutput "`nChecking for active RAS/Dial-up connections..." "Yellow"
    Add-ToHtmlReport "<h3>RAS/Dial-up Connections</h3>"
    
    try {
        $rasConnections = Get-Process -Name "rasdial" -ErrorAction SilentlyContinue
        $rasphoneConnections = rasdial 2>$null | Out-String
        
        if ($rasphoneConnections -notmatch "No connections") {
            $vpnDetected = $true
            Write-ColorOutput "Active RAS connections detected:" "Yellow"
            Write-ColorOutput $rasphoneConnections "Yellow"
            Add-ToHtmlReport "<div class='vpn-detected'><strong>Active RAS Connections:</strong><pre>$rasphoneConnections</pre></div>"
            $vpnFindings += "RAS Connection Active"
        } else {
            Write-ColorOutput "No active RAS connections." "Green"
            Add-ToHtmlReport "<p class='success'>No active RAS connections.</p>"
        }
    }
    catch {
        Write-ColorOutput "Unable to query RAS connections." "Yellow"
        Add-ToHtmlReport "<p class='warning'>Unable to query RAS connections.</p>"
    }
    #endregion
    
    #region Check VPN-related services
    Write-ColorOutput "`nChecking VPN-related services..." "Yellow"
    Add-ToHtmlReport "<h3>VPN-Related Services</h3>"
    
    $vpnServicePatterns = @(
        "*vpn*",
        "*cisco*",
        "*anyconnect*",
        "*pangp*",              # GlobalProtect
        "*PanGPS*",             # GlobalProtect
        "*pulse*",
        "*juniper*",
        "*forti*",
        "*checkpoint*",
        "*zscaler*",
        "*netskope*",
        "*wireguard*",
        "*openvpn*",
        "*nordvpn*",
        "*expressvpn*",
        "*surfshark*",
        "*protonvpn*",
        "*tailscale*",
        "*zerotier*",
        "*cloudflare*"
    )
    
    $vpnServices = @()
    foreach ($pattern in $vpnServicePatterns) {
        try {
            $services = Get-Service -DisplayName $pattern -ErrorAction SilentlyContinue
            if ($services) {
                $vpnServices += $services
            }
            
            $servicesByName = Get-Service -Name $pattern -ErrorAction SilentlyContinue
            if ($servicesByName) {
                $vpnServices += $servicesByName
            }
        }
        catch {
            # Silently continue
        }
    }
    
    $vpnServices = $vpnServices | Sort-Object Name -Unique
    
    if ($vpnServices) {
        $vpnDetected = $true
        Write-ColorOutput "VPN-related services detected:" "Yellow"
        Add-ToHtmlReport "<div class='vpn-detected'><strong>VPN-Related Services:</strong>"
        Add-ToHtmlReport "<table><tr><th>Name</th><th>Display Name</th><th>Status</th><th>Start Type</th></tr>"
        
        foreach ($service in $vpnServices) {
            $statusColor = if ($service.Status -eq "Running") { "Red" } else { "Green" }
            Write-ColorOutput "  - $($service.DisplayName): $($service.Status)" $statusColor
            Add-ToHtmlReport "<tr><td>$($service.Name)</td><td>$($service.DisplayName)</td><td>$($service.Status)</td><td>$($service.StartType)</td></tr>"
            $vpnFindings += "Service: $($service.DisplayName) [$($service.Status)]"
        }
        Add-ToHtmlReport "</table></div>"
    } else {
        Write-ColorOutput "No VPN-related services detected." "Green"
        Add-ToHtmlReport "<p class='success'>No VPN-related services detected.</p>"
    }
    #endregion
    
    #region Summary
    Write-ColorOutput "`nVPN Detection Summary:" "Cyan"
    Add-ToHtmlReport "<h3>VPN Detection Summary</h3>"
    
    if ($vpnDetected) {
        Write-ColorOutput "WARNING: VPN components detected on this system!" "Red"
        Write-ColorOutput "VPN software can interfere with Citrix connections by:" "Yellow"
        Write-ColorOutput "  - Routing traffic through VPN tunnels" "Yellow"
        Write-ColorOutput "  - Blocking split tunneling" "Yellow"
        Write-ColorOutput "  - Modifying DNS resolution" "Yellow"
        Write-ColorOutput "  - Adding firewall rules" "Yellow"
        
        Add-ToHtmlReport @"
<div class='interference-warning'>
<strong>WARNING: VPN components detected!</strong>
<p>VPN software can interfere with Citrix connections by:</p>
<ul>
    <li>Routing traffic through VPN tunnels</li>
    <li>Blocking split tunneling</li>
    <li>Modifying DNS resolution</li>
    <li>Adding firewall rules</li>
</ul>
<p><strong>Findings:</strong></p>
<ul>
"@
        foreach ($finding in $vpnFindings) {
            Add-ToHtmlReport "<li>$finding</li>"
        }
        Add-ToHtmlReport "</ul></div>"
    } else {
        Write-ColorOutput "No VPN components detected." "Green"
        Add-ToHtmlReport "<p class='success'>No VPN components detected on this system.</p>"
    }
    #endregion
    
    return $vpnDetected
}
#endregion

#region Potentially Interfering Software Detection
# Detects software that may interfere with Citrix connections
function Get-InterferingSoftware {
    param(
        [array]$InstalledSoftware
    )
    
    Write-ColorOutput "`nStep 11: Checking for Potentially Interfering Software" "Cyan"
    Add-ToHtmlReport "<h2>Potentially Interfering Software</h2>"
    
    # Categories of potentially interfering software
    $interferingPatterns = @{
        # Security software that may block or inspect traffic
        "Security/Antivirus" = @(
            "*Symantec*",
            "*Norton*",
            "*McAfee*",
            "*Kaspersky*",
            "*Bitdefender*",
            "*ESET*",
            "*Avast*",
            "*AVG*",
            "*Trend Micro*",
            "*Sophos*",
            "*Malwarebytes*",
            "*Webroot*",
            "*F-Secure*",
            "*Panda*",
            "*Comodo*",
            "*ZoneAlarm*",
            "*CrowdStrike*",
            "*Carbon Black*",
            "*SentinelOne*",
            "*Cylance*"
        )
        
        # Firewall software
        "Firewall" = @(
            "*Firewall*",
            "*GlassWire*",
            "*TinyWall*",
            "*Comodo Firewall*",
            "*ZoneAlarm*",
            "*Outpost*",
            "*NetLimiter*"
        )
        
        # Proxy and web filtering
        "Proxy/Web Filter" = @(
            "*Zscaler*",
            "*Netskope*",
            "*Websense*",
            "*Forcepoint*",
            "*Blue Coat*",
            "*Squid*",
            "*CCProxy*",
            "*Fiddler*",
            "*Charles*",
            "*Burp*"
        )
        
        # Network monitoring and packet capture
        "Network Monitor" = @(
            "*Wireshark*",
            "*Network Monitor*",
            "*Npcap*",
            "*WinPcap*",
            "*tcpdump*",
            "*NetFlow*",
            "*PRTG*",
            "*SolarWinds*"
        )
        
        # Remote access software (potential conflicts)
        "Remote Access" = @(
            "*TeamViewer*",
            "*AnyDesk*",
            "*LogMeIn*",
            "*GoToMyPC*",
            "*RemotePC*",
            "*Splashtop*",
            "*Chrome Remote*",
            "*RustDesk*",
            "*Parsec*",
            "*NoMachine*"
        )
        
        # Virtualization software
        "Virtualization" = @(
            "*VMware Workstation*",
            "*VMware Player*",
            "*VirtualBox*",
            "*Hyper-V*",
            "*Parallels*",
            "*QEMU*"
        )
        
        # DNS and network optimization
        "DNS/Network Optimization" = @(
            "*DNSCrypt*",
            "*Simple DNSCrypt*",
            "*NextDNS*",
            "*AdGuard*",
            "*Pi-hole*",
            "*Cloudflare*",
            "*Killer*Network*",
            "*cFosSpeed*",
            "*Leatrix*"
        )
        
        # Ad blockers and privacy tools
        "Privacy/Ad Blocking" = @(
            "*AdBlock*",
            "*uBlock*",
            "*AdGuard*",
            "*Ghostery*",
            "*Privacy Badger*",
            "*Disconnect*"
        )
        
        # System optimization tools
        "System Optimization" = @(
            "*CCleaner*",
            "*Advanced SystemCare*",
            "*IObit*",
            "*Auslogics*",
            "*Glary*",
            "*Wise Care*",
            "*PC Cleaner*"
        )
    }
    
    $interferingFound = @{}
    
    foreach ($category in $interferingPatterns.Keys) {
        $interferingFound[$category] = @()
        
        foreach ($pattern in $interferingPatterns[$category]) {
            $matches = $InstalledSoftware | Where-Object { $_.Name -like $pattern }
            if ($matches) {
                $interferingFound[$category] += $matches
            }
        }
        
        $interferingFound[$category] = $interferingFound[$category] | Sort-Object Name -Unique
    }
    
    $totalInterferingCount = 0
    foreach ($category in $interferingFound.Keys) {
        $totalInterferingCount += ($interferingFound[$category] | Measure-Object).Count
    }
    
    if ($totalInterferingCount -gt 0) {
        Write-ColorOutput "Potentially interfering software detected:" "Yellow"
        Add-ToHtmlReport "<div class='interference-warning'><strong>Potentially Interfering Software Detected</strong>"
        Add-ToHtmlReport "<p>The following software categories may interfere with Citrix connections:</p>"
        
        foreach ($category in $interferingFound.Keys | Sort-Object) {
            if ($interferingFound[$category].Count -gt 0) {
                Write-ColorOutput "`n  $category`:" "Yellow"
                Add-ToHtmlReport "<h4>$category</h4><ul>"
                
                foreach ($app in $interferingFound[$category]) {
                    Write-ColorOutput "    - $($app.Name) (v$($app.Version))" "Yellow"
                    Add-ToHtmlReport "<li>$($app.Name) - Version: $($app.Version)</li>"
                }
                Add-ToHtmlReport "</ul>"
            }
        }
        
        Add-ToHtmlReport @"
<h4>Recommendations:</h4>
<ul>
    <li><strong>Security Software:</strong> Check if SSL/TLS inspection is enabled and add Citrix URLs to exceptions</li>
    <li><strong>Firewalls:</strong> Ensure Citrix ports (443, 1494, 2598, 8080) are allowed</li>
    <li><strong>Proxy/Web Filters:</strong> Verify Citrix domains are whitelisted</li>
    <li><strong>VPN:</strong> Check split tunneling configuration for Citrix traffic</li>
    <li><strong>Remote Access:</strong> Ensure no port conflicts exist</li>
    <li><strong>Virtualization:</strong> Check network adapter bridging settings</li>
</ul>
</div>
"@
        
        Write-ColorOutput "`nRecommendations:" "Cyan"
        Write-ColorOutput "  - Security Software: Check SSL/TLS inspection settings" "White"
        Write-ColorOutput "  - Firewalls: Ensure Citrix ports (443, 1494, 2598, 8080) are allowed" "White"
        Write-ColorOutput "  - Proxy/Web Filters: Verify Citrix domains are whitelisted" "White"
    } else {
        Write-ColorOutput "No potentially interfering software detected." "Green"
        Add-ToHtmlReport "<p class='success'>No potentially interfering software detected.</p>"
    }
    
    #region Check for specific running processes that may interfere
    Write-ColorOutput "`nChecking for interfering processes..." "Yellow"
    Add-ToHtmlReport "<h3>Potentially Interfering Processes</h3>"
    
    $interferingProcesses = @(
        "vpnui",           # Cisco AnyConnect
        "vpnagent",        # Cisco AnyConnect
        "PanGPA",          # GlobalProtect
        "PanGPS",          # GlobalProtect
        "dsagent",         # Pulse Secure
        "pulsesvc",        # Pulse Secure
        "FortiClient",     # Fortinet
        "FortiTray",       # Fortinet
        "ZSATunnel",       # Zscaler
        "ZSAService",      # Zscaler
        "nstefsvc",        # Netskope
        "stsvc",           # Netskope
        "openvpn",         # OpenVPN
        "openvpn-gui",     # OpenVPN
        "wireguard",       # WireGuard
        "NordVPN",         # NordVPN
        "ExpressVPN",      # ExpressVPN
        "TeamViewer",      # TeamViewer
        "AnyDesk",         # AnyDesk
        "Wireshark",       # Wireshark
        "dumpcap"          # Wireshark capture
    )
    
    $runningInterfering = @()
    foreach ($procName in $interferingProcesses) {
        $proc = Get-Process -Name $procName -ErrorAction SilentlyContinue
        if ($proc) {
            $runningInterfering += $proc
        }
    }
    
    if ($runningInterfering) {
        Write-ColorOutput "Potentially interfering processes running:" "Yellow"
        Add-ToHtmlReport "<div class='vpn-detected'><strong>Running Processes:</strong>"
        Add-ToHtmlReport "<table><tr><th>Process</th><th>PID</th><th>Path</th></tr>"
        
        foreach ($proc in $runningInterfering) {
            Write-ColorOutput "  - $($proc.Name) (PID: $($proc.Id))" "Yellow"
            $procPath = if ($proc.Path) { $proc.Path } else { "N/A" }
            Add-ToHtmlReport "<tr><td>$($proc.Name)</td><td>$($proc.Id)</td><td>$procPath</td></tr>"
        }
        Add-ToHtmlReport "</table></div>"
    } else {
        Write-ColorOutput "No interfering processes currently running." "Green"
        Add-ToHtmlReport "<p class='success'>No interfering processes currently running.</p>"
    }
    #endregion
    
    return $totalInterferingCount
}
#endregion

#region Main Execution
# Execute all diagnostic functions
Get-NetworkEventLogs
Get-RSoPInfo
Get-CitrixProcesses

# Get installed software list (used by multiple functions)
$installedSoftware = Get-InstalledSoftware

# Check for VPN
$vpnDetected = Get-VPNStatus

# Check for interfering software
$interferingCount = Get-InterferingSoftware -InstalledSoftware $installedSoftware
#endregion

#region Citrix Client Log
# Parse and display Citrix Workspace App error log
Write-ColorOutput "`nStep 12: Checking Citrix Client log" "Cyan"
Add-ToHtmlReport "<h2>Citrix Client log</h2>"

$logPath = Join-Path $env:LOCALAPPDATA "Citrix\Receiver\ErrorLog.xml"

if (Test-Path $logPath) {
    try {
        [xml]$xmlContent = Get-Content -Path $logPath -Encoding UTF8

        $logEntries = $xmlContent.Errors.Error | ForEach-Object {
            [PSCustomObject]@{
                Id = $_.Id
                TimeStamp = $_.TimeStamp
                Text = $_.Text
                Code = $_.Code
            }
        } | Sort-Object {[int]$_.Id} -Descending

        $logEntries | Format-Table -AutoSize

        Add-ToHtmlReport "<table><tr><th>ID</th><th>Timestamp</th><th>Text</th><th>Code</th></tr>"
        foreach ($entry in $logEntries) {
            $escapedText = if ($entry.Text) { $entry.Text -replace '<', '&lt;' -replace '>', '&gt;' } else { "" }
            Add-ToHtmlReport @"
<tr>
    <td>$($entry.Id)</td>
    <td>$($entry.TimeStamp)</td>
    <td>$escapedText</td>
    <td>$($entry.Code)</td>
</tr>
"@
        }
        Add-ToHtmlReport "</table>"
    }
    catch {
        Write-ColorOutput "Error reading Citrix log: $($_.Exception.Message)" "Yellow"
        Add-ToHtmlReport "<p class='warning'>Error reading Citrix log: $($_.Exception.Message)</p>"
    }
} else {
    Write-ColorOutput "Citrix error log not found at: $logPath" "Yellow"
    Add-ToHtmlReport "<p class='warning'>Citrix error log not found at: $logPath</p>"
}
#endregion

#region Finalize Report
# Complete HTML report structure
Add-ToHtmlReport "</body></html>"

# Save HTML report to file
$htmlReport | Out-File -FilePath $reportPath -Encoding UTF8
#endregion

#region Citrix Workspace Reset Option
# Offer user the option to reset Citrix Workspace Application
$resetChoice = Read-Host "Do you want to perform Citrix Workspace Application reset? (Y/N)"
if ($resetChoice -eq "Y" -or $resetChoice -eq "y") {
    $cleanUpPath = "C:\Program Files (x86)\Citrix\ICA Client\SelfServicePlugin\CleanUp.exe"
    if (Test-Path $cleanUpPath) {
        Write-ColorOutput "Performing Citrix Workspace Application reset..." "Yellow"
        Add-ToHtmlReport "<p class='warning'>Performing Citrix Workspace Application reset...</p>"
        
        try {
            $process = Start-Process -FilePath $cleanUpPath -ArgumentList "-cleanUser" -PassThru -NoNewWindow
            $process | Wait-Process -Timeout 300 -ErrorAction Stop
            
            if ($process.ExitCode -eq 0) {
                Write-ColorOutput "Citrix Workspace Application reset completed successfully." "Green"
                Add-ToHtmlReport "<p class='success'>Citrix Workspace Application reset completed successfully.</p>"
            } else {
                Write-ColorOutput "Citrix Workspace Application reset completed with exit code: $($process.ExitCode)" "Yellow"
                Add-ToHtmlReport "<p class='warning'>Citrix Workspace Application reset completed with exit code: $($process.ExitCode)</p>"
            }
        } catch {
            if ($_ -match "TimeoutException") {
                Write-ColorOutput "Citrix Workspace Application reset timed out after 5 minutes." "Red"
                Add-ToHtmlReport "<p class='error'>Citrix Workspace Application reset timed out after 5 minutes.</p>"
                
                if (-not $process.HasExited) {
                    $process | Stop-Process -Force
                    Write-ColorOutput "Forcefully stopped the reset process." "Yellow"
                    Add-ToHtmlReport "<p class='warning'>Forcefully stopped the reset process.</p>"
                }
            } else {
                Write-ColorOutput "An error occurred during Citrix Workspace Application reset: $_" "Red"
                Add-ToHtmlReport "<p class='error'>An error occurred during Citrix Workspace Application reset: $_</p>"
            }
        }
    } else {
        Write-ColorOutput "CleanUp.exe not found. Unable to perform Citrix Workspace Application reset." "Red"
        Add-ToHtmlReport "<p class='error'>CleanUp.exe not found. Unable to perform Citrix Workspace Application reset.</p>"
    }
} else {
    Write-ColorOutput "Citrix Workspace Application reset was not performed." "Cyan"
    Add-ToHtmlReport "<p>Citrix Workspace Application reset was not performed.</p>"
}
#endregion

#region Script Completion
Write-ColorOutput "`nCitrix Troubleshooting Script Completed" "Cyan"
Write-ColorOutput "HTML report saved to: $reportPath" "Green"
#endregion
