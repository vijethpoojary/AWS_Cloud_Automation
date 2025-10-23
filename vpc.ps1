$VPC_Name = "MyVPCYar"
$VPC_CIDR = "10.0.0.0/16"
$Tenancy = "default"  # Options: default, dedicated
$Region = "us-east-1"
$Number_of_AZs = 2
$Public_Subnets = 2
$Private_Subnets = 2

# DNS Settings
$Enable_DNS_Hostnames = $true   
$Enable_DNS_Resolution = $true  

# Public IP Settings
$Auto_Assign_Public_IP = $true  


$access_key = ""
$secret_key = ""
Import-Module AWS.Tools.Common
Import-Module AWS.Tools.EC2
Set-AWSCredential -AccessKey $access_key -SecretKey $secret_key
Set-DefaultAWSRegion -Region $Region


Write-Host "===========================================" -ForegroundColor Cyan
Write-Host "Creating VPC Infrastructure" -ForegroundColor Cyan
Write-Host "===========================================" -ForegroundColor Cyan


# Create VPC
Write-Host "`n[1/7] Creating VPC..." -ForegroundColor Yellow
$vpc = New-EC2Vpc -CidrBlock $VPC_CIDR -InstanceTenancy $Tenancy
$vpcId = $vpc.VpcId
Write-Host "VPC Created: $vpcId" -ForegroundColor Green

# Tag the VPC
New-EC2Tag -Resource $vpcId -Tag @{Key="Name"; Value=$VPC_Name}
Write-Host "VPC Tagged as: $VPC_Name" -ForegroundColor Green

# Configure DNS settings
if ($Enable_DNS_Hostnames) {
    Edit-EC2VpcAttribute -VpcId $vpcId -EnableDnsHostnames $true
    Write-Host "DNS Hostnames Enabled" -ForegroundColor Green
}
else {
    Edit-EC2VpcAttribute -VpcId $vpcId -EnableDnsHostnames $false
    Write-Host "DNS Hostnames Disabled" -ForegroundColor Gray
}

if ($Enable_DNS_Resolution) {
    Edit-EC2VpcAttribute -VpcId $vpcId -EnableDnsSupport $true
    Write-Host "DNS Resolution Enabled" -ForegroundColor Green
}
else {
    Edit-EC2VpcAttribute -VpcId $vpcId -EnableDnsSupport $false
    Write-Host "DNS Resolution Disabled" -ForegroundColor Gray
}


#Get Availability Zones

Write-Host "`n[2/7] Getting Availability Zones..." -ForegroundColor Yellow
$availabilityZones = (Get-EC2AvailabilityZone -Region $Region | Where-Object { $_.State -eq 'available' } | Select-Object -First $Number_of_AZs).ZoneName
Write-Host "Using AZs: $($availabilityZones -join ', ')" -ForegroundColor Green


#Create Internet Gateway

Write-Host "`n[3/7] Creating Internet Gateway..." -ForegroundColor Yellow
$igw = New-EC2InternetGateway
$igwId = $igw.InternetGatewayId
New-EC2Tag -Resource $igwId -Tag @{Key="Name"; Value="$VPC_Name-IGW"}
Write-Host "Internet Gateway Created: $igwId" -ForegroundColor Green

# Attach IGW to VPC
Add-EC2InternetGateway -InternetGatewayId $igwId -VpcId $vpcId
Write-Host "Internet Gateway Attached to VPC" -ForegroundColor Green


#Create Public Subnets

Write-Host "`n[4/7] Creating Public Subnets..." -ForegroundColor Yellow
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
    
    # Configure auto-assign public IP based on variable
    if ($Auto_Assign_Public_IP) {
        Edit-EC2SubnetAttribute -SubnetId $subnetId -MapPublicIpOnLaunch $true
        Write-Host "  Public Subnet $($i+1): $subnetId ($cidr) in $az [Auto-assign Public IP: ON]" -ForegroundColor Green
    }
    else {
        Edit-EC2SubnetAttribute -SubnetId $subnetId -MapPublicIpOnLaunch $false
        Write-Host "  Public Subnet $($i+1): $subnetId ($cidr) in $az [Auto-assign Public IP: OFF]" -ForegroundColor Green
    }
}


# Create Private Subnets

Write-Host "`n[5/7] Creating Private Subnets..." -ForegroundColor Yellow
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


#Create and Configure Public Route Table

Write-Host "`n[6/7] Creating Public Route Table..." -ForegroundColor Yellow
$publicRT = New-EC2RouteTable -VpcId $vpcId
$publicRTId = $publicRT.RouteTableId
New-EC2Tag -Resource $publicRTId -Tag @{Key="Name"; Value="$VPC_Name-Public-RT"}
Write-Host "Public Route Table Created: $publicRTId" -ForegroundColor Green

# Add route to Internet Gateway
New-EC2Route -RouteTableId $publicRTId -DestinationCidrBlock "0.0.0.0/0" -GatewayId $igwId
Write-Host "Route to Internet Gateway Added" -ForegroundColor Green

# Associate public subnets with public route table
foreach ($subnetId in $publicSubnets) {
    Register-EC2RouteTable -RouteTableId $publicRTId -SubnetId $subnetId | Out-Null
    Write-Host "  Associated $subnetId with Public Route Table" -ForegroundColor Green
}


# Create Private Route Tables (One per Private Subnet)
Write-Host "`n[7/7] Creating Private Route Tables..." -ForegroundColor Yellow
$privateRTIds = @()

for ($i = 0; $i -lt $privateSubnets.Count; $i++) {
    $privateRT = New-EC2RouteTable -VpcId $vpcId
    $privateRTId = $privateRT.RouteTableId
    $privateRTIds += $privateRTId
    
    New-EC2Tag -Resource $privateRTId -Tag @{Key="Name"; Value="$VPC_Name-Private-RT-$($i+1)"}
    Write-Host "Private Route Table $($i+1) Created: $privateRTId" -ForegroundColor Green
    
    # Associate this private subnet with its own route table
    $subnetId = $privateSubnets[$i]
    Register-EC2RouteTable -RouteTableId $privateRTId -SubnetId $subnetId | Out-Null
    Write-Host "  Associated $subnetId with Private Route Table $($i+1)" -ForegroundColor Green
}


Write-Host "`n===========================================" -ForegroundColor Cyan
Write-Host "VPC Infrastructure Created Successfully!" -ForegroundColor Cyan
Write-Host "===========================================" -ForegroundColor Cyan
Write-Host "`nSummary:" -ForegroundColor White
Write-Host "  VPC ID: $vpcId" -ForegroundColor White
Write-Host "  VPC CIDR: $VPC_CIDR" -ForegroundColor White
Write-Host "  Region: $Region" -ForegroundColor White
Write-Host "  Availability Zones: $($availabilityZones -join ', ')" -ForegroundColor White
Write-Host "  DNS Hostnames: $(if($Enable_DNS_Hostnames){'Enabled'}else{'Disabled'})" -ForegroundColor White
Write-Host "  DNS Resolution: $(if($Enable_DNS_Resolution){'Enabled'}else{'Disabled'})" -ForegroundColor White
Write-Host "  Auto-assign Public IP: $(if($Auto_Assign_Public_IP){'Enabled'}else{'Disabled'})" -ForegroundColor White
Write-Host "  Internet Gateway: $igwId" -ForegroundColor White
Write-Host "  Public Subnets ($Public_Subnets): $($publicSubnetCIDRs -join ', ')" -ForegroundColor White
Write-Host "  Private Subnets ($Private_Subnets): $($privateSubnetCIDRs -join ', ')" -ForegroundColor White
Write-Host "  Public Route Table (Shared): $publicRTId" -ForegroundColor White
Write-Host "  Private Route Tables (Separate): $($privateRTIds -join ', ')" -ForegroundColor White
Write-Host "`n===========================================" -ForegroundColor Cyan