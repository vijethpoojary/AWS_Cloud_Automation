$access_key          = ""
$secret_key          = ""
$region              = "us-east-1"    
Set-AWSCredential -AccessKey $access_key -SecretKey $secret_key
Set-DefaultAWSRegion -Region $region
Import-Module AWS.Tools.EC2

#Launch, GetInstances, UpdateInstanceState
$Operation = "Launch"

#What state instances should be listed
$state ="running" # pending | running | shutting-down | terminated | stopping |  stopped 

#Give the this info for start ,stop or terminate the instances
$instance_Id = "i-0e224b4cf0d604f7c"
$UpdateState = "Terminate"    


# EC2 Details
$ami_id              = "ami-0341d95f75f311023"      
$instance_type       = "t2.micro"                     
$key_name            = "Private-instancekeypair"       
$instance_name       = "PS1 Instance"                   
$noOfInstances       = 1      

#Select VPC And Subnet
$vpc                 = "vpc-052f09fe925f0256b"                              # Leave empty for default VPC, or specify VPC ID (e.g., "vpc-12345678")
$subnet              = "subnet-0b703d5621305b62e"                              # Leave empty for default subnet, or specify Subnet ID (e.g., "subnet-12345678")

# Auto-assign public IP
$autoAssignPublicIp  = $false                           # Set to $true to enable, $false to disable



switch ($Operation) {


      # Function to get VPC ID
"Launch"  { 
    function Get-VpcId {
    param(
        [string]$VpcInput
    )
    
    if ([string]::IsNullOrWhiteSpace($VpcInput)) {
        Write-Host "No VPC specified. Retrieving default VPC..." -ForegroundColor Cyan
        try {
            $defaultVpc = Get-EC2Vpc -Filter @{Name="isDefault"; Values="true"}
            if ($defaultVpc) {
                Write-Host "Using default VPC: $($defaultVpc.VpcId)" -ForegroundColor Green
                return $defaultVpc.VpcId
            }
            else {
                Write-Host "No default VPC found. Please specify a VPC ID." -ForegroundColor Red
                return $null
            }
        }
        catch {
            Write-Host "Error retrieving default VPC: $_" -ForegroundColor Red
            return $null
        }
    }
    else {
        Write-Host "Using specified VPC: $VpcInput" -ForegroundColor Green
        return $VpcInput
    }
}

# Function to get Subnet ID
function Get-SubnetId {
    param(
        [string]$SubnetInput,
        [string]$VpcId
    )
    
    if ([string]::IsNullOrWhiteSpace($SubnetInput)) {
        Write-Host "No Subnet specified. Retrieving default subnet in VPC $VpcId..." -ForegroundColor Cyan
        try {
            $defaultSubnet = Get-EC2Subnet -Filter @{Name="vpc-id"; Values=$VpcId}, @{Name="default-for-az"; Values="true"} | Select-Object -First 1
            if ($defaultSubnet) {
                Write-Host "Using default subnet: $($defaultSubnet.SubnetId) in AZ: $($defaultSubnet.AvailabilityZone)" -ForegroundColor Green
                return $defaultSubnet.SubnetId
            }
            else {
                Write-Host "No default subnet found. Retrieving first available subnet in VPC..." -ForegroundColor Yellow
                $availableSubnet = Get-EC2Subnet -Filter @{Name="vpc-id"; Values=$VpcId} | Select-Object -First 1
                if ($availableSubnet) {
                    Write-Host "Using available subnet: $($availableSubnet.SubnetId) in AZ: $($availableSubnet.AvailabilityZone)" -ForegroundColor Green
                    return $availableSubnet.SubnetId
                }
                else {
                    Write-Host "No subnets found in VPC $VpcId" -ForegroundColor Red
                    return $null
                }
            }
        }
        catch {
            Write-Host "Error retrieving subnet: $_" -ForegroundColor Red
            return $null
        }
    }
    else {
        Write-Host "Using specified Subnet: $SubnetInput" -ForegroundColor Green
        return $SubnetInput
    }
}

# Get VPC and Subnet IDs
$selectedVpcId = Get-VpcId -VpcInput $vpc
if (-not $selectedVpcId) {
    Write-Host "Failed to determine VPC. Aborting instance launch." -ForegroundColor Red
    exit
}

$selectedSubnetId = Get-SubnetId -SubnetInput $subnet -VpcId $selectedVpcId
if (-not $selectedSubnetId) {
    Write-Host "Failed to determine Subnet. Aborting instance launch." -ForegroundColor Red
    exit
}

# Create tag for instance name
$tag = New-Object Amazon.EC2.Model.Tag
$tag.Key = "Name"
$tag.Value = $instance_name
$tagSpec = New-Object Amazon.EC2.Model.TagSpecification
$tagSpec.ResourceType = "instance"
$tagSpec.Tags = New-Object 'System.Collections.Generic.List[Amazon.EC2.Model.Tag]'
$tagSpec.Tags.Add($tag)

# Create network interface specification with public IP setting
$networkInterface = New-Object Amazon.EC2.Model.InstanceNetworkInterfaceSpecification
$networkInterface.DeviceIndex = 0
$networkInterface.SubnetId = $selectedSubnetId
$networkInterface.AssociatePublicIpAddress = $autoAssignPublicIp

Write-Host "`n============================================" -ForegroundColor Yellow
Write-Host "Launching EC2 Instances" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Yellow
Write-Host "Number of Instances: $noOfInstances" -ForegroundColor Green
Write-Host "Instance Type: $instance_type" -ForegroundColor Green
Write-Host "AMI ID: $ami_id" -ForegroundColor Green
Write-Host "Region: $region" -ForegroundColor Green
Write-Host "VPC: $selectedVpcId" -ForegroundColor Green
Write-Host "Subnet: $selectedSubnetId" -ForegroundColor Green
Write-Host "Key Pair: $key_name" -ForegroundColor Green
Write-Host "Auto-assign Public IP: $autoAssignPublicIp" -ForegroundColor Green
Write-Host "============================================`n" -ForegroundColor Yellow

try {
    $instances = New-EC2Instance `
        -ImageId $ami_id `
        -InstanceType $instance_type `
        -MinCount $noOfInstances `
        -MaxCount $noOfInstances `
        -KeyName $key_name `
        -NetworkInterface $networkInterface `
        -TagSpecification $tagSpec

    Write-Host "Successfully triggered creation of $noOfInstances instance(s)!" -ForegroundColor Green
    Write-Host "`nInstance Details:" -ForegroundColor Cyan
    
    foreach ($instance in $instances.Instances) {
        Write-Host "  Instance ID: $($instance.InstanceId)"
        Write-Host "  State: $($instance.State.Name)"
        Write-Host "  Instance Type: $($instance.InstanceType)"
        Write-Host "  Launch Time: $($instance.LaunchTime)"
        Write-Host "  VPC ID: $($instance.VpcId)"
        Write-Host "  Subnet ID: $($instance.SubnetId)"
        Write-Host "  ----"
    }
}
catch {
    Write-Host "Error launching instances: $_" -ForegroundColor Red
}
}


"GetInstances" {
(Get-EC2Instance -Filter @{Name="instance-state-name";Values=$state}).Instances

$Instances = (Get-EC2Instance -Filter @{Name="instance-state-name";Values=$state}).Instances

$InstanceCount = $Instances.Count

Write-Host "$state instances $InstanceCount"
}

"UpdateInstanceState" {

    switch ($UpdateState.ToLower()) {
    "start"     { Start-EC2Instance -InstanceId $instance_Id; Write-Host "Instance started: $instance_Id" }
    "stop"      { Stop-EC2Instance -InstanceId $instance_Id; Write-Host "Instance stopped: $instance_Id" }
    "terminate" { Remove-EC2Instance -InstanceId $instance_Id -Confirm:$false; Write-Host "Instance terminated: $instance_Id" }
    default     { Write-Host "Invalid state. Use: Start, Stop, or Terminate." }
}

}

}