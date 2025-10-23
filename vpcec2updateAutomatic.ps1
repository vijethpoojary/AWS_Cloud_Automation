Set-DefaultAWSRegion -Region us-east-1

# Instance type
$instance_type  = "t3.micro"
# Map specific OS names to AWS pricing API operatingSystem values
$operating_system = "AmazonLinux2023"        # SEE LIST BELOW FOR AVAILABLE OPTIONS
# AVAILABLE OPERATING SYSTEMS:
# ===========================
# Windows2022, Windows2019, Windows2016
# AmazonLinux2023, AmazonLinux2
# Ubuntu24, Ubuntu22, Ubuntu20, Ubuntu18
# RHEL9, RHEL8, RHEL7
# Debian12, Debian11, Debian10
# SUSE15, CentOS9, Rocky9, Fedora39, Oracle9, Kali
# ===========================
$osPricingMap = @{
    "Windows2022" = "Windows"
    "Windows2019" = "Windows"
    "Windows2016" = "Windows"
    "AmazonLinux2023" = "Linux"
    "AmazonLinux2" = "Linux"
    "Ubuntu24" = "Linux"
    "Ubuntu22" = "Linux"
    "Ubuntu20" = "Linux"
    "Ubuntu18" = "Linux"
    "RHEL9" = "RHEL"
    "RHEL8" = "RHEL"
    "RHEL7" = "RHEL"
    "Debian12" = "Linux"
    "Debian11" = "Linux"
    "Debian10" = "Linux"
    "SUSE15" = "SUSE"
    "CentOS9" = "Linux"
    "Rocky9" = "Linux"
    "Fedora39" = "Linux"
    "Oracle9" = "Linux"
    "Kali" = "Linux"
}

# Convert the selected OS to AWS pricing OS value
$selectedOS = $operating_system   # your input OS
$operatingSystem = $osPricingMap[$selectedOS]
# Mapping human-readable location to AWS region code
$locationToRegion = @{
    "US East (N. Virginia)"       = "us-east-1"
    "US East (Ohio)"              = "us-east-2"
    "US West (N. California)"     = "us-west-1"
    "US West (Oregon)"            = "us-west-2"
    "Africa (Cape Town)"          = "af-south-1"
    "Asia Pacific (Hong Kong)"    = "ap-east-1"
    "Asia Pacific (Hyderabad)"   = "ap-south-2"
    "Asia Pacific (Jakarta)"      = "ap-southeast-3"
    "Asia Pacific (Malaysia)"     = "ap-southeast-5"
    "Asia Pacific (Melbourne)"    = "ap-southeast-4"
    "Asia Pacific (Mumbai)"       = "ap-south-1"
    "Asia Pacific (New Zealand)"  = "ap-southeast-6"
    "Asia Pacific (Osaka)"        = "ap-northeast-3"
    "Asia Pacific (Seoul)"        = "ap-northeast-2"
    "Asia Pacific (Singapore)"    = "ap-southeast-1"
    "Asia Pacific (Sydney)"       = "ap-southeast-2"
    "Asia Pacific (Taipei)"       = "ap-east-2"
    "Asia Pacific (Thailand)"     = "ap-southeast-7"
    "Asia Pacific (Tokyo)"        = "ap-northeast-1"
    "Canada (Central)"            = "ca-central-1"
    "Canada West (Calgary)"       = "ca-west-1"
    "Europe (Frankfurt)"          = "eu-central-1"
    "Europe (Ireland)"            = "eu-west-1"
    "Europe (London)"             = "eu-west-2"
    "Europe (Milan)"              = "eu-south-1"
    "Europe (Paris)"              = "eu-west-3"
    "Europe (Spain)"              = "eu-south-2"
    "Europe (Stockholm)"          = "eu-north-1"
    "Europe (Zurich)"             = "eu-central-2"
    "Israel (Tel Aviv)"           = "il-central-1"
    "Mexico (Central)"            = "mx-central-1"
    "Middle East (Bahrain)"       = "me-south-1"
    "Middle East (UAE)"           = "me-central-1"
    "South America (São Paulo)"   = "sa-east-1"
}

# Filters for EC2 pricing
$filters = @(
    @{ Field = "productFamily"; Type = "TERM_MATCH"; Value = "Compute Instance" },
    @{ Field = "instanceType";  Type = "TERM_MATCH"; Value = $instance_type  },
    @{ Field = "capacitystatus"; Type = "TERM_MATCH"; Value = "Used" },
    @{ Field = "operatingSystem"; Type = "TERM_MATCH"; Value = $operatingSystem }

)

# Get EC2 products
$products = Get-PLSProduct -ServiceCode "AmazonEC2" -Filter $filters

$regionPrices = @()

foreach ($p in $products) {
    $data = $p | ConvertFrom-Json
    $attr = $data.product.attributes
    $regionName = $attr."location"

    # Map human-readable location to AWS region code
    if ($locationToRegion.ContainsKey($regionName)) {
        $regionCode = $locationToRegion[$regionName]
    } else {
        $regionCode = $regionName  # fallback to original name if not in map
    }

    # Parse pricing terms
    foreach ($term in $data.terms.OnDemand.PSObject.Properties.Value) {
        foreach ($dim in $term.priceDimensions.PSObject.Properties.Value) {
            $price = [decimal]$dim.pricePerUnit.USD
            if ($price -gt 0) {
                $regionPrices += [PSCustomObject]@{
                    Region = $regionCode
                    Price  = $price
                }
            }
        }
    }
}

if ($regionPrices.Count -gt 0) {
    $cheapest = $regionPrices | Sort-Object Price | Select-Object -First 1
    Write-Host "$($cheapest.Region) and $($cheapest.Price)" -ForegroundColor Green
} else {
    Write-Host "No pricing data found for $instance_type ." -ForegroundColor Red
}

$Region = $cheapest.Region
$architecture = "x86_64"              # x86_64 or arm64
# AWS AMI Lookup Script - Get AMI ID by OS Name
# Simple script to get AMI ID for a specific operating system

# AWS Credentials
$access_key = ""
$secret_key = ""

Set-AWSCredential -AccessKey $access_key -SecretKey $secret_key
Import-Module AWS.Tools.EC2

# ===========================
# CONFIGURATION - SET THESE
# ===========================

# ===========================
# AVAILABLE OPERATING SYSTEMS:
# ===========================
# Windows2022, Windows2019, Windows2016
# AmazonLinux2023, AmazonLinux2
# Ubuntu24, Ubuntu22, Ubuntu20, Ubuntu18
# RHEL9, RHEL8, RHEL7
# Debian12, Debian11, Debian10
# SUSE15, CentOS9, Rocky9, Fedora39, Oracle9, Kali
# ===========================

# Operating Systems Database
$osDatabase = @{
    'Windows2022' = @{Name="Windows Server 2022"; Owner="amazon"; Filter="Windows_Server-2022-English-Full-Base-*"; UseArch=$true}
    'Windows2019' = @{Name="Windows Server 2019"; Owner="amazon"; Filter="Windows_Server-2019-English-Full-Base-*"; UseArch=$true}
    'Windows2016' = @{Name="Windows Server 2016"; Owner="amazon"; Filter="Windows_Server-2016-English-Full-Base-*"; UseArch=$true}
    
    'AmazonLinux2023' = @{Name="Amazon Linux 2023"; Owner="amazon"; Filter="al2023-ami-2023*-x86_64"; ArmFilter="al2023-ami-2023*-arm64"; UseArch=$false}
    'AmazonLinux2' = @{Name="Amazon Linux 2"; Owner="amazon"; Filter="amzn2-ami-hvm-*-x86_64-gp2"; ArmFilter="amzn2-ami-hvm-*-arm64-gp2"; UseArch=$false}
    
    'Ubuntu24' = @{Name="Ubuntu 24.04 LTS"; Owner="099720109477"; Filter="ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"; ArmFilter="ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-arm64-server-*"; UseArch=$false}
    'Ubuntu22' = @{Name="Ubuntu 22.04 LTS"; Owner="099720109477"; Filter="ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"; ArmFilter="ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-arm64-server-*"; UseArch=$false}
    'Ubuntu20' = @{Name="Ubuntu 20.04 LTS"; Owner="099720109477"; Filter="ubuntu/images/hvm-ssd/ubuntu-focal-20.04-amd64-server-*"; ArmFilter="ubuntu/images/hvm-ssd/ubuntu-focal-20.04-arm64-server-*"; UseArch=$false}
    'Ubuntu18' = @{Name="Ubuntu 18.04 LTS"; Owner="099720109477"; Filter="ubuntu/images/hvm-ssd/ubuntu-bionic-18.04-amd64-server-*"; ArmFilter="ubuntu/images/hvm-ssd/ubuntu-bionic-18.04-arm64-server-*"; UseArch=$false}
    
    'RHEL9' = @{Name="Red Hat Enterprise Linux 9"; Owner="309956199498"; Filter="RHEL-9*_HVM-*-x86_64-*"; ArmFilter="RHEL-9*_HVM-*-arm64-*"; UseArch=$false}
    'RHEL8' = @{Name="Red Hat Enterprise Linux 8"; Owner="309956199498"; Filter="RHEL-8*_HVM-*-x86_64-*"; ArmFilter="RHEL-8*_HVM-*-arm64-*"; UseArch=$false}
    'RHEL7' = @{Name="Red Hat Enterprise Linux 7"; Owner="309956199498"; Filter="RHEL-7*_HVM-*-x86_64-*"; UseArch=$true}
    
    'Debian12' = @{Name="Debian 12"; Owner="136693071363"; Filter="debian-12-amd64-*"; ArmFilter="debian-12-arm64-*"; UseArch=$false}
    'Debian11' = @{Name="Debian 11"; Owner="136693071363"; Filter="debian-11-amd64-*"; ArmFilter="debian-11-arm64-*"; UseArch=$false}
    'Debian10' = @{Name="Debian 10"; Owner="136693071363"; Filter="debian-10-amd64-*"; ArmFilter="debian-10-arm64-*"; UseArch=$false}
    
    'SUSE15' = @{Name="SUSE Linux Enterprise 15"; Owner="013907871322"; Filter="suse-sles-15-*-hvm-ssd-x86_64"; UseArch=$true}
    'CentOS9' = @{Name="CentOS Stream 9"; Owner="125523088429"; Filter="CentOS Stream 9*"; UseArch=$true}
    'Rocky9' = @{Name="Rocky Linux 9"; Owner="792107900819"; Filter="Rocky-9-EC2-Base-*"; UseArch=$true}
    'Fedora39' = @{Name="Fedora 39"; Owner="125523088429"; Filter="Fedora-Cloud-Base-39-*"; UseArch=$true}
    'Oracle9' = @{Name="Oracle Linux 9"; Owner="131827586825"; Filter="OL9*-x86_64-HVM-*"; UseArch=$true}
    'Kali' = @{Name="Kali Linux"; Owner="679593333241"; Filter="kali-last-snapshot-amd64-*"; UseArch=$true}
}

# ===========================
# FUNCTION: Get AMI ID
# ===========================
function Get-AMIforOS {
    param(
        [string]$OS,
        [string]$Region,
        [string]$Arch
    )
    
    # Check if OS exists in database
    if (-not $osDatabase.ContainsKey($OS)) {
        Write-Host "`nError: Operating System '$OS' not found!" -ForegroundColor Red
        Write-Host "`nAvailable Operating Systems:" -ForegroundColor Yellow
        
        Write-Host "`nWindows:" -ForegroundColor Cyan
        $osDatabase.Keys | Where-Object {$_ -like "Windows*"} | ForEach-Object { Write-Host "  - $_" -ForegroundColor White }
        
        Write-Host "`nAmazon Linux:" -ForegroundColor Cyan
        $osDatabase.Keys | Where-Object {$_ -like "Amazon*"} | ForEach-Object { Write-Host "  - $_" -ForegroundColor White }
        
        Write-Host "`nUbuntu:" -ForegroundColor Cyan
        $osDatabase.Keys | Where-Object {$_ -like "Ubuntu*"} | ForEach-Object { Write-Host "  - $_" -ForegroundColor White }
        
        Write-Host "`nRed Hat:" -ForegroundColor Cyan
        $osDatabase.Keys | Where-Object {$_ -like "RHEL*"} | ForEach-Object { Write-Host "  - $_" -ForegroundColor White }
        
        Write-Host "`nDebian:" -ForegroundColor Cyan
        $osDatabase.Keys | Where-Object {$_ -like "Debian*"} | ForEach-Object { Write-Host "  - $_" -ForegroundColor White }
        
        Write-Host "`nOther:" -ForegroundColor Cyan
        $osDatabase.Keys | Where-Object {$_ -notlike "Windows*" -and $_ -notlike "Amazon*" -and $_ -notlike "Ubuntu*" -and $_ -notlike "RHEL*" -and $_ -notlike "Debian*"} | ForEach-Object { Write-Host "  - $_" -ForegroundColor White }
        
        return $null
    }
    
    $osInfo = $osDatabase[$OS]
    
    Write-Host "`n============================================" -ForegroundColor Yellow
    Write-Host "AMI Lookup" -ForegroundColor Cyan
    Write-Host "============================================" -ForegroundColor Yellow
    Write-Host "Operating System: $($osInfo.Name)" -ForegroundColor Green
    Write-Host "Region:           $Region" -ForegroundColor Green
    Write-Host "Architecture:     $Arch" -ForegroundColor Green
    Write-Host "============================================`n" -ForegroundColor Yellow
    
    Write-Host "Searching for latest AMI..." -ForegroundColor Cyan
    
    # Determine filter based on architecture
    $filterToUse = $osInfo.Filter
    if (-not $osInfo.UseArch -and $Arch -eq "arm64" -and $osInfo.ArmFilter) {
        $filterToUse = $osInfo.ArmFilter
    }
    
    # Build filters
    $filters = @(
        @{Name="state"; Values="available"}
        @{Name="name"; Values=$filterToUse}
    )
    
    if ($osInfo.UseArch) {
        $filters += @{Name="architecture"; Values=$Arch}
    }
    
    try {
        $ami = Get-EC2Image -Owner $osInfo.Owner -Filter $filters -Region $Region -ErrorAction Stop | 
               Sort-Object -Property CreationDate -Descending | 
               Select-Object -First 1
        
        if ($ami) {
            Write-Host "AMI Found!`n" -ForegroundColor Green
            Write-Host "--------------------------------------------" -ForegroundColor Cyan
            Write-Host "AMI ID:           $($ami.ImageId)" -ForegroundColor White -BackgroundColor DarkGreen
            Write-Host "--------------------------------------------" -ForegroundColor Cyan
            Write-Host "AMI Name:         $($ami.Name)" -ForegroundColor Gray
            Write-Host "Description:      $($ami.Description)" -ForegroundColor Gray
            Write-Host "Architecture:     $($ami.Architecture)" -ForegroundColor Gray
            Write-Host "Creation Date:    $($ami.CreationDate)" -ForegroundColor Gray
            Write-Host "Owner:            $($ami.OwnerId)" -ForegroundColor Gray
            Write-Host "State:            $($ami.State)" -ForegroundColor Gray
            Write-Host "Virtualization:   $($ami.VirtualizationType)" -ForegroundColor Gray
            Write-Host "Root Device:      $($ami.RootDeviceType)" -ForegroundColor Gray
            Write-Host "--------------------------------------------`n" -ForegroundColor Cyan
            
            # Return AMI ID
            return $ami.ImageId
        }
        else {
            Write-Host "No AMI found for $($osInfo.Name) in region $Region" -ForegroundColor Red
            return $null
        }
    }
    catch {
        Write-Host "Error searching for AMI: $_" -ForegroundColor Red
        return $null
    }
}

# ===========================
# MAIN EXECUTION
# ===========================

$ami_id = Get-AMIforOS -OS $operating_system -Region $Region -Arch $architecture

if ($ami_id) {
    Write-Host " Success! Use this in your scripts:" -ForegroundColor Yellow
    Write-Host "`$ami_id = `"$ami_id`"" -ForegroundColor Green -BackgroundColor Black
    Write-Host ""
    
    # Set the variable for use in the same script
    Write-Host "Variable `$ami_id is now set and ready to use!" -ForegroundColor Green
}
else {
    Write-Host "`nFailed to retrieve AMI ID" -ForegroundColor Red
    Write-Host "Please check your OS name, region, and architecture settings.`n" -ForegroundColor Yellow
}



# ============================================
# AWS VPC and EC2 Combined Creation Script
# Creates VPC and launches EC2 simultaneously
# ============================================

# ============================================
# VPC CONFIGURATION VARIABLES
# ============================================
$VPC_Name = "Aurora"
$VPC_CIDR = "10.0.0.0/16"
$Tenancy = "default"  # Options: default, dedicated
$Number_of_AZs = 2
$Public_Subnets = 2
$Private_Subnets = 2

# DNS Settings
$Enable_DNS_Hostnames = $true   
$Enable_DNS_Resolution = $true  

# Public IP Settings
$Auto_Assign_Public_IP = $false

# ============================================
# EC2 CONFIGURATION VARIABLES
# ============================================
$instance_name = "Aurora"
$noOfInstances = 1
$key_pair_base = "Private-instancekeypairThrishul"    # Base name without region
$key_pair = "$key_pair_base-$Region"          # Automatically append region
$pem_file_path = "D:\AWS\Keys"                # Base directory

# Subnet Selection for EC2
$DeployEC2InSubnet = "Private"  # Options: "Public" or "Private"

# EC2 Public IP Configuration
$EC2_Auto_Assign_Public_IP = $false  # Auto-assign public IP to EC2 instance

# Security Group Configuration
$sg_name = "Aurora"
$InboundRules = @("SSH", "HTTP", "HTTPS")  # Allowed inbound ports
$destination = "Anywhere"  # Options: "MyIP", "Anywhere", "Custom"
$customCIDR = "0.0.0.0/0"  # Used if $destination = "Custom"

# ============================================
# AWS CREDENTIALS
# ============================================

# ============================================
# PORT MAPPING FOR SECURITY RULES
# ============================================
$portMapping = @{
    "SSH"   = 22
    "HTTP"  = 80
    "HTTPS" = 443
    "RDP"   = 3389
    "MySQL" = 3306
    "PostgreSQL" = 5432
}

# ============================================
# SETUP AWS CREDENTIALS AND REGION
# ============================================
Import-Module AWS.Tools.Common
Import-Module AWS.Tools.EC2
Set-AWSCredential -AccessKey $access_key -SecretKey $secret_key
Set-DefaultAWSRegion -Region $Region

Write-Host "===========================================" -ForegroundColor Cyan
Write-Host "Creating VPC and EC2 Infrastructure" -ForegroundColor Cyan
Write-Host "===========================================" -ForegroundColor Cyan

# ============================================
# STEP 1: CREATE VPC
# ============================================
Write-Host "`n[1/8] Creating VPC..." -ForegroundColor Yellow
$vpc = New-EC2Vpc -CidrBlock $VPC_CIDR -InstanceTenancy $Tenancy
$vpcId = $vpc.VpcId
Write-Host "VPC Created: $vpcId" -ForegroundColor Green

New-EC2Tag -Resource $vpcId -Tag @{Key="Name"; Value=$VPC_Name}
Write-Host "VPC Tagged as: $VPC_Name" -ForegroundColor Green

# Configure DNS settings
if ($Enable_DNS_Hostnames) {
    Edit-EC2VpcAttribute -VpcId $vpcId -EnableDnsHostnames $true
    Write-Host "DNS Hostnames Enabled" -ForegroundColor Green
}

if ($Enable_DNS_Resolution) {
    Edit-EC2VpcAttribute -VpcId $vpcId -EnableDnsSupport $true
    Write-Host "DNS Resolution Enabled" -ForegroundColor Green
}

# ============================================
# STEP 2: GET AVAILABILITY ZONES
# ============================================
Write-Host "`n[2/8] Getting Availability Zones..." -ForegroundColor Yellow
$availabilityZones = (Get-EC2AvailabilityZone -Region $Region | Where-Object { $_.State -eq 'available' } | Select-Object -First $Number_of_AZs).ZoneName
Write-Host "Using AZs: $($availabilityZones -join ', ')" -ForegroundColor Green

# ============================================
# STEP 3: CREATE INTERNET GATEWAY
# ============================================
Write-Host "`n[3/8] Creating Internet Gateway..." -ForegroundColor Yellow
$igw = New-EC2InternetGateway
$igwId = $igw.InternetGatewayId
New-EC2Tag -Resource $igwId -Tag @{Key="Name"; Value="$VPC_Name-IGW"}
Add-EC2InternetGateway -InternetGatewayId $igwId -VpcId $vpcId
Write-Host "Internet Gateway Created and Attached: $igwId" -ForegroundColor Green

# ============================================
# STEP 4: CREATE PUBLIC SUBNETS
# ============================================
Write-Host "`n[4/8] Creating Public Subnets..." -ForegroundColor Yellow
$publicSubnets = @()
$publicSubnetCIDRs = @()

for ($i = 0; $i -lt $Public_Subnets; $i++) {
    $azIndex = $i % $availabilityZones.Count
    $az = $availabilityZones[$azIndex]
    $cidr = "10.0.$i.0/24"
    $publicSubnetCIDRs += $cidr
    
    $subnet = New-EC2Subnet -VpcId $vpcId -CidrBlock $cidr -AvailabilityZone $az
    $subnetId = $subnet.SubnetId
    $publicSubnets += $subnetId
    
    New-EC2Tag -Resource $subnetId -Tag @{Key="Name"; Value="$VPC_Name-Public-Subnet-$($i+1)"}
    
    if ($Auto_Assign_Public_IP) {
        Edit-EC2SubnetAttribute -SubnetId $subnetId -MapPublicIpOnLaunch $true
        Write-Host "  Public Subnet $($i+1): $subnetId ($cidr) in $az [Auto-assign Public IP: ON]" -ForegroundColor Green
    }
}

# ============================================
# STEP 5: CREATE PRIVATE SUBNETS
# ============================================
Write-Host "`n[5/8] Creating Private Subnets..." -ForegroundColor Yellow
$privateSubnets = @()
$privateSubnetCIDRs = @()
$startIndex = $Public_Subnets + 10

for ($i = 0; $i -lt $Private_Subnets; $i++) {
    $azIndex = $i % $availabilityZones.Count
    $az = $availabilityZones[$azIndex]
    $cidr = "10.0.$($startIndex + $i).0/24"
    $privateSubnetCIDRs += $cidr
    
    $subnet = New-EC2Subnet -VpcId $vpcId -CidrBlock $cidr -AvailabilityZone $az
    $subnetId = $subnet.SubnetId
    $privateSubnets += $subnetId
    
    New-EC2Tag -Resource $subnetId -Tag @{Key="Name"; Value="$VPC_Name-Private-Subnet-$($i+1)"}
    Write-Host "  Private Subnet $($i+1): $subnetId ($cidr) in $az" -ForegroundColor Green
}

# ============================================
# STEP 6: CREATE ROUTE TABLES
# ============================================
Write-Host "`n[6/8] Creating Route Tables..." -ForegroundColor Yellow

# Public Route Table
$publicRT = New-EC2RouteTable -VpcId $vpcId
$publicRTId = $publicRT.RouteTableId
New-EC2Tag -Resource $publicRTId -Tag @{Key="Name"; Value="$VPC_Name-Public-RT"}
New-EC2Route -RouteTableId $publicRTId -DestinationCidrBlock "0.0.0.0/0" -GatewayId $igwId
Write-Host "Public Route Table Created: $publicRTId" -ForegroundColor Green

foreach ($subnetId in $publicSubnets) {
    Register-EC2RouteTable -RouteTableId $publicRTId -SubnetId $subnetId | Out-Null
}

# Private Route Tables
$privateRTIds = @()
for ($i = 0; $i -lt $privateSubnets.Count; $i++) {
    $privateRT = New-EC2RouteTable -VpcId $vpcId
    $privateRTId = $privateRT.RouteTableId
    $privateRTIds += $privateRTId
    
    New-EC2Tag -Resource $privateRTId -Tag @{Key="Name"; Value="$VPC_Name-Private-RT-$($i+1)"}
    $subnetId = $privateSubnets[$i]
    Register-EC2RouteTable -RouteTableId $privateRTId -SubnetId $subnetId | Out-Null
    Write-Host "Private Route Table $($i+1) Created: $privateRTId" -ForegroundColor Green
}

# ============================================
# STEP 7: CREATE SECURITY GROUP AND ADD RULES
# ============================================
Write-Host "`n[7/8] Creating Security Group and Rules..." -ForegroundColor Yellow
try {
    $sgResult = New-EC2SecurityGroup -GroupName $sg_name -GroupDescription "Security group for $instance_name" -VpcId $vpcId
    $sgId = $sgResult
    
    # Wait for security group to be available
    Start-Sleep -Seconds 3
    
    # Verify security group exists before tagging
    Get-EC2SecurityGroup -GroupId $sgId -ErrorAction Stop | Out-Null
    Write-Host "Security Group Created: $sgId" -ForegroundColor Green
    
    # Tag the security group
    New-EC2Tag -Resource $sgId -Tag @{Key="Name"; Value=$sg_name}
    Write-Host "Security Group Tagged: $sg_name" -ForegroundColor Green
} 
catch {
    Write-Host "Error creating security group: $_" -ForegroundColor Red
    exit
}

# Determine source CIDR
$sourceCIDR = switch ($destination) {
    "MyIP" {
        $myIP = (Invoke-WebRequest -Uri "https://checkip.amazonaws.com" -UseBasicParsing).Content.Trim()
        "$myIP/32"
    }
    "Anywhere" { "0.0.0.0/0" }
    "Custom" { $customCIDR }
}

Write-Host "Source CIDR: $sourceCIDR" -ForegroundColor Cyan

# Add inbound rules using the correct method with IpPermission object
foreach ($rule in $InboundRules) {
    if ($portMapping.ContainsKey($rule)) {
        $port = $portMapping[$rule]
        
        try {
            # Create IpPermission object
            $ipPermission = New-Object Amazon.EC2.Model.IpPermission
            $ipPermission.IpProtocol = "tcp"
            $ipPermission.FromPort = $port
            $ipPermission.ToPort = $port
            
            # Initialize Ipv4Ranges as a list
            $ipPermission.Ipv4Ranges = New-Object 'System.Collections.Generic.List[Amazon.EC2.Model.IpRange]'
            
            # Create IpRange object and add to Ipv4Ranges
            $ipRange = New-Object Amazon.EC2.Model.IpRange
            $ipRange.CidrIp = $sourceCIDR
            $ipRange.Description = "$rule access"
            
            $ipPermission.Ipv4Ranges.Add($ipRange)
            
            # Grant the permission
            Grant-EC2SecurityGroupIngress -GroupId $sgId -IpPermission $ipPermission | Out-Null
            
            Write-Host "  $rule (Port $port) rule added from $sourceCIDR" -ForegroundColor Green
        }
        catch {
            Write-Host "  Failed to add $rule rule: $_" -ForegroundColor Red
            Write-Host "  Error details: $($_.Exception.Message)" -ForegroundColor Red
        }
    }
}

# Verify security group rules were added
Write-Host "`nVerifying Security Group Rules..." -ForegroundColor Yellow
$sgDetails = Get-EC2SecurityGroup -GroupId $sgId
Write-Host "Total Inbound Rules: $($sgDetails.IpPermissions.Count)" -ForegroundColor Cyan
foreach ($perm in $sgDetails.IpPermissions) {
    Write-Host "  Protocol: $($perm.IpProtocol), Port: $($perm.FromPort)-$($perm.ToPort), Source: $($perm.Ipv4Ranges.CidrIp -join ', ')" -ForegroundColor Gray
}

# ============================================
# STEP 8: SELECT SUBNET AND LAUNCH EC2
# ============================================
Write-Host "`n[8/8] Launching EC2 Instance..." -ForegroundColor Yellow

# Select subnet based on user choice
if ($DeployEC2InSubnet -eq "Public") {
    $selectedSubnet = $publicSubnets[0]
    $subnetType = "Public"
    Write-Host "Deploying to Public Subnet: $selectedSubnet" -ForegroundColor Cyan
} 
else {
    $selectedSubnet = $privateSubnets[0]
    $subnetType = "Private"
    Write-Host "Deploying to Private Subnet: $selectedSubnet" -ForegroundColor Cyan
}

# Create network interface specification
$networkInterface = New-Object Amazon.EC2.Model.InstanceNetworkInterfaceSpecification
$networkInterface.DeviceIndex = 0
$networkInterface.SubnetId = $selectedSubnet
$networkInterface.AssociatePublicIpAddress = if ($DeployEC2InSubnet -eq "Public") { $EC2_Auto_Assign_Public_IP } else { $false }

# Create proper security group list
$sgList = New-Object 'System.Collections.Generic.List[System.String]'
$sgList.Add($sgId)
$networkInterface.Groups = $sgList

# Function to create or check key pair with region-specific handling
function New-EC2KeyPairAndSave {
    param(
        [string]$KeyPairName,
        [string]$SaveDirectory,
        [string]$CurrentRegion
    )

    Write-Host "`n============================================" -ForegroundColor Yellow
    Write-Host "Checking or Creating Key Pair" -ForegroundColor Cyan
    Write-Host "============================================" -ForegroundColor Yellow
    Write-Host "Region: $CurrentRegion" -ForegroundColor Cyan
    Write-Host "Key Pair Name: $KeyPairName" -ForegroundColor Cyan

    # Ensure directory exists
    if (-not (Test-Path -Path $SaveDirectory)) {
        Write-Host "Creating directory: $SaveDirectory" -ForegroundColor Yellow
        New-Item -ItemType Directory -Path $SaveDirectory -Force | Out-Null
    }

    # Create region-specific subdirectory
    $regionDirectory = Join-Path -Path $SaveDirectory -ChildPath $CurrentRegion
    if (-not (Test-Path -Path $regionDirectory)) {
        Write-Host "Creating region directory: $regionDirectory" -ForegroundColor Yellow
        New-Item -ItemType Directory -Path $regionDirectory -Force | Out-Null
    }

    # Path for the .pem file (region-specific folder)
    $pemFilePath = Join-Path -Path $regionDirectory -ChildPath "$KeyPairName.pem"

    # Check if key pair exists in THIS region
    try {
        $existingKeyPair = Get-EC2KeyPair -KeyName $KeyPairName -Region $CurrentRegion -ErrorAction Stop
        if ($existingKeyPair) {
            Write-Host " Key pair '$KeyPairName' already exists in region $CurrentRegion" -ForegroundColor Yellow
            Write-Host "  Fingerprint: $($existingKeyPair.KeyFingerprint)" -ForegroundColor Cyan
            
            # Check if .pem file exists locally
            if (Test-Path $pemFilePath) {
                Write-Host " Local .pem file found: $pemFilePath" -ForegroundColor Green
                $fileInfo = Get-Item $pemFilePath
                Write-Host "  File created: $($fileInfo.CreationTime)" -ForegroundColor Gray
            }
            else {
                Write-Host " WARNING: Local .pem file NOT found at: $pemFilePath" -ForegroundColor Red
                Write-Host "  The key pair exists in AWS but you don't have the private key file locally." -ForegroundColor Yellow
                Write-Host "  You won't be able to connect to instances using this key pair." -ForegroundColor Yellow
                Write-Host "  Solution: Delete the key pair in AWS and run this script again to create a new one." -ForegroundColor Cyan
            }
            
            Write-Host "============================================`n" -ForegroundColor Yellow
            return $KeyPairName
        }
    }
    catch {
        # Key pair doesn't exist in this region, create new one
        Write-Host "Key pair '$KeyPairName' not found in region $CurrentRegion" -ForegroundColor Cyan
        Write-Host "Creating new key pair..." -ForegroundColor Green
        
        try {
            $keyPair = New-EC2KeyPair -KeyName $KeyPairName -Region $CurrentRegion
            
            # Save private key to region-specific folder
            $keyPair.KeyMaterial | Out-File -FilePath $pemFilePath -Encoding ASCII
            
            Write-Host " Key pair '$KeyPairName' created successfully in $CurrentRegion!" -ForegroundColor Green
            Write-Host "  Fingerprint: $($keyPair.KeyFingerprint)" -ForegroundColor Cyan
            Write-Host "  Private key saved to: $pemFilePath" -ForegroundColor Green
            Write-Host "`nIMPORTANT: Keep this private key file secure!" -ForegroundColor Yellow
            Write-Host "  You CANNOT download it again from AWS." -ForegroundColor Yellow
            
            # Set file permissions (read-only)
            try {
                $acl = Get-Acl $pemFilePath
                $acl.SetAccessRuleProtection($true, $false)
                $accessRule = New-Object System.Security.AccessControl.FileSystemAccessRule(
                    [System.Security.Principal.WindowsIdentity]::GetCurrent().Name,
                    "Read",
                    "Allow"
                )
                $acl.SetAccessRule($accessRule)
                Set-Acl -Path $pemFilePath -AclObject $acl
                Write-Host "  File permissions set to read-only" -ForegroundColor Green
            }
            catch {
                Write-Host "  Warning: Could not set file permissions: $_" -ForegroundColor Yellow
            }
            
            Write-Host "============================================`n" -ForegroundColor Yellow
            return $KeyPairName
        }
        catch {
            Write-Host " Error creating key pair: $_" -ForegroundColor Red
            Write-Host "============================================`n" -ForegroundColor Yellow
            return $null
        }
    }
}

# Use the function with region parameter
$createdKeyPair = New-EC2KeyPairAndSave -KeyPairName $key_pair -SaveDirectory $pem_file_path -CurrentRegion $Region

if (-not $createdKeyPair) {
    Write-Host "Failed to create or verify key pair. Aborting instance launch." -ForegroundColor Red
    exit
}

# Create tag for instance
$tag = New-Object Amazon.EC2.Model.Tag
$tag.Key = "Name"
$tag.Value = $instance_name
$tagSpec = New-Object Amazon.EC2.Model.TagSpecification
$tagSpec.ResourceType = "instance"
$tagSpec.Tags = New-Object 'System.Collections.Generic.List[Amazon.EC2.Model.Tag]'
$tagSpec.Tags.Add($tag)

try {
    $instances = New-EC2Instance `
        -ImageId $ami_id `
        -InstanceType $instance_type `
        -MinCount $noOfInstances `
        -MaxCount $noOfInstances `
        -KeyName $key_pair `
        -NetworkInterface $networkInterface `
        -TagSpecification $tagSpec

    Write-Host "EC2 Instance Launched Successfully!" -ForegroundColor Green
    
    foreach ($instance in $instances.Instances) {
        Write-Host "`n  Instance ID: $($instance.InstanceId)" -ForegroundColor White
        Write-Host "  Instance Name: $instance_name" -ForegroundColor White
        Write-Host "  State: $($instance.State.Name)" -ForegroundColor White
        Write-Host "  Instance Type: $($instance.InstanceType)" -ForegroundColor White
        Write-Host "  VPC ID: $($instance.VpcId)" -ForegroundColor White
        Write-Host "  Subnet: $($instance.SubnetId) ($subnetType)" -ForegroundColor White
        
        # Wait a moment and get updated instance details with IP
        Write-Host "`n  Waiting for instance details..." -ForegroundColor Yellow
        Start-Sleep -Seconds 5
        $instanceDetails = Get-EC2Instance -InstanceId $instance.InstanceId
        $runningInstance = $instanceDetails.Instances[0]
        
        if ($runningInstance.PublicIpAddress) {
            Write-Host "  Public IP: $($runningInstance.PublicIpAddress)" -ForegroundColor Green
        }
        if ($runningInstance.PrivateIpAddress) {
            Write-Host "  Private IP: $($runningInstance.PrivateIpAddress)" -ForegroundColor White
        }
    }
}
catch {
    Write-Host "Error launching EC2 instance: $_" -ForegroundColor Red
    Write-Host "Details: $($_.Exception.Message)" -ForegroundColor Red
}

# ============================================
# FINAL SUMMARY
# ============================================
Write-Host "`n===========================================" -ForegroundColor Cyan
Write-Host "DEPLOYMENT SUMMARY" -ForegroundColor Cyan
Write-Host "===========================================" -ForegroundColor Cyan
Write-Host "`nVPC DETAILS:" -ForegroundColor Yellow
Write-Host "  VPC Name: $VPC_Name" -ForegroundColor White
Write-Host "  VPC ID: $vpcId" -ForegroundColor White
Write-Host "  VPC CIDR: $VPC_CIDR" -ForegroundColor White
Write-Host "  Region: $Region" -ForegroundColor White
Write-Host "  Tenancy: $Tenancy" -ForegroundColor White
Write-Host "  Availability Zones: $($availabilityZones -join ', ')" -ForegroundColor White
Write-Host "  DNS Hostnames: $(if($Enable_DNS_Hostnames){'Enabled'}else{'Disabled'})" -ForegroundColor White
Write-Host "  DNS Resolution: $(if($Enable_DNS_Resolution){'Enabled'}else{'Disabled'})" -ForegroundColor White
Write-Host "  Internet Gateway: $igwId" -ForegroundColor White

Write-Host "`nSUBNET DETAILS:" -ForegroundColor Yellow
Write-Host "  Public Subnets ($($publicSubnets.Count)): $($publicSubnetCIDRs -join ', ')" -ForegroundColor White
Write-Host "  Private Subnets ($($privateSubnets.Count)): $($privateSubnetCIDRs -join ', ')" -ForegroundColor White
Write-Host "  Auto-assign Public IP: $(if($Auto_Assign_Public_IP){'Enabled'}else{'Disabled'})" -ForegroundColor White

Write-Host "`nEC2 INSTANCE DETAILS:" -ForegroundColor Yellow
Write-Host "  Instance Name: $instance_name" -ForegroundColor White
Write-Host "  Instance Type: $instance_type" -ForegroundColor White
Write-Host "  AMI ID: $ami_id" -ForegroundColor White
Write-Host "  Key Pair: $key_name" -ForegroundColor White
Write-Host "  Deployed In: $subnetType Subnet ($selectedSubnet)" -ForegroundColor White
Write-Host "  Auto-assign Public IP: $(if($EC2_Auto_Assign_Public_IP){'Enabled'}else{'Disabled'})" -ForegroundColor White
Write-Host "  Security Group: $sg_name ($sgId)" -ForegroundColor White
Write-Host "  Inbound Rules: $($InboundRules -join ', ')" -ForegroundColor White
Write-Host "  Access Source: $destination ($sourceCIDR)" -ForegroundColor White

Write-Host "`n===========================================" -ForegroundColor Cyan
Write-Host "Deployment Complete!" -ForegroundColor Green
Write-Host "===========================================" -ForegroundColor Cyan
