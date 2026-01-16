# Citrix Troubleshooting Script

Clear-Host

# Auto-elevation attempt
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

# Function to display colored output and add to HTML report
function Write-ColorOutput($Message, $Color = "White") {
    Write-Host $Message -ForegroundColor $Color
}

# Initialize HTML report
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
        .success { color: #28a745; }
        .warning { color: #ffc107; }
        .error { color: #dc3545; }
        ul, ol { margin-top: 5px; }
        table { border-collapse: collapse; width: 100%; margin-bottom: 20px; }
        th, td { border: 1px solid #ddd; padding: 8px; text-align: left; }
        th { background-color: #f2f2f2; }
        pre { white-space: pre-wrap; word-wrap: break-word; background-color: #f8f8f8; padding: 10px; border: 1px solid #ddd; }
    </style>
</head>
<body>
<h1>Citrix Network Report</h1>
"@

# Function to add content to HTML report
function Add-ToHtmlReport($Content) {
    $script:htmlReport += $Content
}

# Get current UTC date and time
$utcDateTime = (Get-Date).ToUniversalTime()
$reportFileName = $utcDateTime.ToString("yyyy-MM-dd_HH-mm") + "_$env:USERNAME" + "_CitrixNetReport.html"
$reportPath = [System.IO.Path]::Combine([Environment]::GetFolderPath("MyDocuments"), $reportFileName)


# Get system information
$currentUser = $env:USERNAME
$computerName = $env:COMPUTERNAME
$ipAddress = (Get-NetIPAddress | Where-Object {$_.AddressFamily -eq "IPv4" -and $_.PrefixOrigin -eq "Dhcp"}).IPAddress
$os = Get-WmiObject -class Win32_OperatingSystem
$osVersion = "$($os.Caption) (Build $($os.BuildNumber))"

# Get Citrix Workspace App version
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

# Get ipconfig /all results
$ipconfigAll = ipconfig /all | Out-String

# Get route print results
$routePrint = route print | Out-String

# Get Get-NetRoute results
$netRoutes = Get-NetRoute -AddressFamily IPv4 | 
    Sort-Object -Property ifMetric, RouteMetric |
    Format-Table -Property DestinationPrefix, NextHop, RouteMetric, ifMetric, InterfaceAlias -AutoSize | 
    Out-String

# Display system information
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

# Network Adapter Information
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

    # Add to HTML report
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

# Function to perform and report on a ping test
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

# Network Connection Check
Write-ColorOutput "`nStep 1: Checking Network Connection" "Cyan"
Add-ToHtmlReport "<h2>Network Connection Check</h2>"
Test-Ping "8.8.8.8" "Google DNS"
$defaultGateway = (Get-NetRoute -DestinationPrefix 0.0.0.0/0 | Select-Object -First 1).NextHop
Test-Ping $defaultGateway "Default Gateway"

# Network Resources Access Test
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

# Function to test DNS port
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

# DNS Servers Check
Write-ColorOutput "`nPinging DNS Servers and Testing Port 53" "Cyan"
Add-ToHtmlReport "<h3>DNS Servers</h3>"
$dnsServers = Get-DnsClientServerAddress -AddressFamily IPv4 | Select-Object -ExpandProperty ServerAddresses -Unique
foreach ($dnsServer in $dnsServers) {
    Test-Ping $dnsServer "DNS Server"
    Test-DnsPort $dnsServer
}

# Function to test HTML connectivity and response time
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

            # If we have a WebException, we can get more details about the HTTP response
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

# Citrix StoreFront Check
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

# Perform nslookup
Write-ColorOutput "`nPerforming nslookup for $citrixServer" "Cyan"
Add-ToHtmlReport "<h3>nslookup for $citrixServer</h3>"
$nslookupResult = nslookup $citrixServer 2>$null | Out-String
Write-ColorOutput $nslookupResult
Add-ToHtmlReport "<pre>$nslookupResult</pre>"

Test-Ping $citrixServer "Citrix Server"

# HTML Connectivity Test for Citrix StoreFront
Write-ColorOutput "`nTesting HTML Connectivity to Citrix StoreFront" "Cyan"
Add-ToHtmlReport "<h3>HTML Connectivity Test for Citrix StoreFront</h3>"
Test-HTMLConnectivity "https://$citrixServer"

# Route Trace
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

# Check for global.g.nssvc.net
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

# Perform nslookup for global.g.nssvc.net
Write-ColorOutput "`nPerforming nslookup for $nssvcServer" "Cyan"
Add-ToHtmlReport "<h3>nslookup for $nssvcServer</h3>"
$nslookupResult = nslookup $nssvcServer 2>$null | Out-String
Write-ColorOutput $nslookupResult
Add-ToHtmlReport "<pre>$nslookupResult</pre>"

Test-Ping $nssvcServer "global.g.nssvc.net Server"

# HTML Connectivity Test for global.g.nssvc.net
Write-ColorOutput "`nTesting HTML Connectivity to global.g.nssvc.net" "Cyan"
Add-ToHtmlReport "<h3>HTML Connectivity Test for global.g.nssvc.net</h3>"
Test-HTMLConnectivity "https://$nssvcServer"

# Route Trace for global.g.nssvc.net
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

# Check Proxy Settings and Trace Route to Proxy
Write-ColorOutput "`nStep 5: Checking Proxy Settings" "Cyan"
Add-ToHtmlReport "<h2>Proxy Settings</h2>"

$proxyServer = (Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings').ProxyServer
$proxyEnable = (Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings').ProxyEnable

if ($proxyEnable -eq 1 -and $proxyServer) {
    Write-ColorOutput "Proxy is enabled" "Yellow"
    Write-ColorOutput "Proxy Server: $proxyServer"
    Add-ToHtmlReport "<p class='warning'>Proxy is enabled</p>"
    Add-ToHtmlReport "<p>Proxy Server: $proxyServer</p>"

    # Extract proxy address (remove port if present)
    $proxyAddress = $proxyServer -replace ':\d+$', ''

    # Trace Route to Proxy Server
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

# Check Network Event Logs
function Check-NetworkEventLogs {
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

            # Add to HTML report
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

# Function to get RSoP
function Get-RSoPInfo {
    Write-ColorOutput "`nStep 7: Retrieving Policy Information" "Cyan"
    Add-ToHtmlReport "<h2>Policy Information</h2>"

    try {
        # Check if the Group Policy module is available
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

            # Extract the body content from the RSoP HTML
            $bodyContent = $rsopContent -replace "(?s).*<body[^>]*>(.*)</body>.*", '$1'

            # Display summary in PowerShell console
            Write-ColorOutput "RSoP Summary:" "Yellow"
            $summary = $bodyContent -replace "(?s).*<h1[^>]*>(.*?)</h1>.*", '$1'
            Write-ColorOutput $summary

            # Add RSoP content to the HTML report
            Add-ToHtmlReport $bodyContent

            Write-ColorOutput "Full RSoP report generated successfully." "Green"
            Add-ToHtmlReport "<p class='success'>Full RSoP report generated successfully.</p>"
        } else {
            Write-ColorOutput "Group Policy module not available. Retrieving basic policy information." "Yellow"
            Add-ToHtmlReport "<p class='warning'>Group Policy module not available. Retrieving basic policy information.</p>"

            # Retrieve and display basic policy information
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
        # Clean up temporary file
        if (Test-Path "$env:TEMP\RSoP.html") {
            Remove-Item "$env:TEMP\RSoP.html" -Force
        }
    }
}

# Function to list the processes using executables in the Citrix ICA Client folder 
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

# Main execution
Check-NetworkEventLogs
Get-RSoPInfo
Get-CitrixProcesses

# Check CWA log
Write-ColorOutput "`nStep 9: Checking Citrix Client log" "Cyan"
Add-ToHtmlReport "<h2>Citrix Client log</h2>"

# Define the path to the ErrorLog.xml file using environment variables
$logPath = Join-Path $env:LOCALAPPDATA "Citrix\Receiver\ErrorLog.xml"

# Load and parse the XML file with UTF-8 encoding
[xml]$xmlContent = Get-Content -Path $logPath -Encoding UTF8

# Process each Error element and output the information
$logEntries = $xmlContent.Errors.Error | ForEach-Object {
    [PSCustomObject]@{
        Id = $_.Id
        TimeStamp = $_.TimeStamp
        Text = $_.Text
        Code = $_.Code
    }
} | Sort-Object {[int]$_.Id} -Descending

# Display in console
$logEntries | Format-Table -AutoSize

# Add to HTML report
Add-ToHtmlReport "<table><tr><th>ID</th><th>Timestamp</th><th>Text</th><th>Code</th></tr>"
foreach ($entry in $logEntries) {
    Add-ToHtmlReport @"
<tr>
    <td>$($entry.Id)</td>
    <td>$($entry.TimeStamp)</td>
    <td>$($entry.Text)</td>
    <td>$($entry.Code)</td>
</tr>
"@
}
Add-ToHtmlReport "</table>"

# Finalize HTML report
Add-ToHtmlReport "</body></html>"

# Save HTML report
$htmlReport | Out-File -FilePath $reportPath -Encoding UTF8

# Ask about Citrix Workspace Application reset
$resetChoice = Read-Host "Do you want to perform Citrix Workspace Application reset? (Y/N)"
if ($resetChoice -eq "Y" -or $resetChoice -eq "y") {
    $cleanUpPath = "C:\Program Files (x86)\Citrix\ICA Client\SelfServicePlugin\CleanUp.exe"
    if (Test-Path $cleanUpPath) {
        Write-ColorOutput "Performing Citrix Workspace Application reset..." "Yellow"
        Add-ToHtmlReport "<p class='warning'>Performing Citrix Workspace Application reset...</p>"
        
        try {
            $process = Start-Process -FilePath $cleanUpPath -ArgumentList "-cleanUser" -PassThru -NoNewWindow
            
            # Wait for the process to exit or timeout after 5 minutes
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
                
                # Attempt to stop the process if it's still running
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

Write-ColorOutput "`nCitrix Troubleshooting Script Completed" "Cyan"
Write-ColorOutput "HTML report saved to: $reportPath" "Green"
