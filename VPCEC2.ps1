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
$Region = "us-east-1"
$Number_of_AZs = 2
$Public_Subnets = 2
$Private_Subnets = 2

# DNS Settings
$Enable_DNS_Hostnames = $true   
$Enable_DNS_Resolution = $true  

# Public IP Settings
$Auto_Assign_Public_IP = $true  

# ============================================
# EC2 CONFIGURATION VARIABLES
# ============================================
$instance_name = "Aurora"
$instance_type = "t2.micro"
$ami_id = "ami-0341d95f75f311023"  # Amazon Linux 2 (update for your region)
$key_name = "Private-instancekeypair"  # Must exist in AWS
$noOfInstances = 1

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
$access_key          = ""
$secret_key          = ""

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
        -KeyName $key_name `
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