$userName = "Vijeth-Poojary"
$groupName = "DevOps"
$task = "listRunningServices"  # Options: createUser, createGroup, addUserToGroup, listUsers, listGroups, deleteUser, deleteGroup, attachPermissionToUser, attachPermissionToGroup, detachPermissionFromUser, detachPermissionFromGroup, listRunningServices

# New variables for console access
$enableConsoleAccess = $true  # Set to $true to enable console access, $false to disable
$consolePassword = "MySecurePassword@123"  # Password for console access (change this!)
$requirePasswordChange = $false  # Require user to change password on first login

# Permission variables
$permission = "AdministratorAccess"  # Examples: AmazonS3FullAccess, AmazonEC2FullAccess, AdministratorAccess, AmazonDynamoDBFullAccess, AWSLambdaFullAccess, CloudWatchFullAccess, etc.
$policyArn = "arn:aws:iam::aws:policy/$permission"

$access_key = ""
$secret_key = ""
$region     = "us-east-1"  

Set-AWSCredential -AccessKey $access_key -SecretKey $secret_key
Set-DefaultAWSRegion -Region $region


Import-Module AWS.Tools.IdentityManagement
Import-Module AWS.Tools.EC2
Import-Module AWS.Tools.RDS
Import-Module AWS.Tools.Lambda
Import-Module AWS.Tools.ECS

switch ($task) {

    "createUser" {
        Write-Host "Creating IAM user: $userName ..." -ForegroundColor Cyan
        try {
            $newUser = New-IAMUser -UserName $userName
            Write-Host "IAM user '$userName' created successfully!" -ForegroundColor Green
            Write-Host "User ARN: $($newUser.Arn)"
            Write-Host "Created Date: $($newUser.CreateDate)"
            
            # Check if console access is enabled
            if ($enableConsoleAccess) {
                Write-Host "`nConfiguring AWS Management Console access ..." -ForegroundColor Cyan
                try {
                    New-IAMLoginProfile -UserName $userName -Password $consolePassword -PasswordResetRequired $requirePasswordChange | Out-Null
                    Write-Host "Login profile created successfully!" -ForegroundColor Green
                    Write-Host "User can now access AWS Management Console" -ForegroundColor Green
                    Write-Host "Password Reset Required on First Login: $requirePasswordChange" -ForegroundColor Yellow
                }
                catch {
                    Write-Host "Error creating login profile: $_" -ForegroundColor Red
                }
            }
            else {
                Write-Host "`nConsole access is disabled for this user." -ForegroundColor Yellow
                Write-Host "User has been created without AWS Management Console access." -ForegroundColor Yellow
            }
        }
        catch {
            Write-Host "Error creating user: $_" -ForegroundColor Red
        }
    }

    "createGroup" {
        Write-Host "Creating IAM group: $groupName ..." -ForegroundColor Cyan
        try {
            $newGroup = New-IAMGroup -GroupName $groupName
            Write-Host "IAM group '$groupName' created successfully!" -ForegroundColor Green
            Write-Host "Group ARN: $($newGroup.Arn)"
            Write-Host "Created Date: $($newGroup.CreateDate)"
        }
        catch {
            Write-Host "Error creating group: $_" -ForegroundColor Red
        }
    }

    "addUserToGroup" {
        Write-Host "Adding user '$userName' to group '$groupName' ..." -ForegroundColor Cyan
        try {
            Add-IAMUserToGroup -GroupName $groupName -UserName $userName
            Write-Host "User '$userName' added to group '$groupName' successfully!" -ForegroundColor Green
        }
        catch {
            Write-Host "Error adding user to group: $_" -ForegroundColor Red
        }
    }

    "listUsers" {
        Write-Host "Listing all IAM users ..." -ForegroundColor Cyan
        try {
            $users = Get-IAMUserList
            if ($users.Count -gt 0) {
                Write-Host "`nTotal users: $($users.Count)" -ForegroundColor Green
                Write-Host "============================================" -ForegroundColor Yellow
                foreach ($user in $users) {
                    Write-Host "User Name: $($user.UserName)" -ForegroundColor Magenta
                    Write-Host "User ID: $($user.UserId)"
                    Write-Host "ARN: $($user.Arn)"
                    Write-Host "Created: $($user.CreateDate)"
                    Write-Host "--------------------------------------------"
                }
            }
            else {
                Write-Host "No IAM users found." -ForegroundColor Yellow
            }
        }
        catch {
            Write-Host "Error listing users: $_" -ForegroundColor Red
        }
    }

    "listGroups" {
        Write-Host "Listing all IAM groups ..." -ForegroundColor Cyan
        try {
            $groups = Get-IAMGroupList
            if ($groups.Count -gt 0) {
                Write-Host "`nTotal groups: $($groups.Count)" -ForegroundColor Green
                Write-Host "============================================" -ForegroundColor Yellow
                foreach ($group in $groups) {
                    Write-Host "Group Name: $($group.GroupName)" -ForegroundColor Magenta
                    Write-Host "Group ID: $($group.GroupId)"
                    Write-Host "ARN: $($group.Arn)"
                    Write-Host "Created: $($group.CreateDate)"
                    Write-Host "--------------------------------------------"
                }
            }
            else {
                Write-Host "No IAM groups found." -ForegroundColor Yellow
            }
        }
        catch {
            Write-Host "Error listing groups: $_" -ForegroundColor Red
        }
    }

    "deleteUser" {
        Write-Host "Deleting IAM user '$userName' ..." -ForegroundColor Cyan
        try {
            # First remove user from all groups
            $groups = Get-IAMGroupForUser -UserName $userName
            if ($groups) {
                foreach ($group in $groups) {
                    Remove-IAMUserFromGroup -GroupName $group.GroupName -UserName $userName -Force
                    Write-Host "Removed user from group: $($group.GroupName)" -ForegroundColor Yellow
                }
            }
            
            # Delete the user
            Remove-IAMUser -UserName $userName -Force
            Write-Host "IAM user '$userName' deleted successfully!" -ForegroundColor Green
        }
        catch {
            Write-Host "Error deleting user: $_" -ForegroundColor Red
        }
    }

    "deleteGroup" {
        Write-Host "Deleting IAM group '$groupName' ..." -ForegroundColor Cyan
        try {
            # Delete the group
            Remove-IAMGroup -GroupName $groupName -Force
            Write-Host "IAM group '$groupName' deleted successfully!" -ForegroundColor Green
        }
        catch {
            Write-Host "Error deleting group: $_" -ForegroundColor Red
        }
    }

    "attachPermissionToUser" {
        Write-Host "Attaching permission '$permission' to user '$userName' ..." -ForegroundColor Cyan
        try {
            Register-IAMUserPolicy -UserName $userName -PolicyArn $policyArn
            Write-Host "Permission '$permission' attached to user '$userName' successfully!" -ForegroundColor Green
        }
        catch {
            Write-Host "Error attaching permission to user: $_" -ForegroundColor Red
        }
    }

    "attachPermissionToGroup" {
        Write-Host "Attaching permission '$permission' to group '$groupName' ..." -ForegroundColor Cyan
        try {
            Register-IAMGroupPolicy -GroupName $groupName -PolicyArn $policyArn
            Write-Host "Permission '$permission' attached to group '$groupName' successfully!" -ForegroundColor Green
        }
        catch {
            Write-Host "Error attaching permission to group: $_" -ForegroundColor Red
        }
    }



    "detachPermissionFromUser" {
        Write-Host "Detaching permission '$permission' from user '$userName' ..." -ForegroundColor Cyan
        try {
            Unregister-IAMUserPolicy -UserName $userName -PolicyArn $policyArn
            Write-Host "Permission '$permission' detached from user '$userName' successfully!" -ForegroundColor Green
        }
        catch {
            Write-Host "Error detaching permission from user: $_" -ForegroundColor Red
        }
    }

    "detachPermissionFromGroup" {
        Write-Host "Detaching permission '$permission' from group '$groupName' ..." -ForegroundColor Cyan
        try {
            Unregister-IAMGroupPolicy -GroupName $groupName -PolicyArn $policyArn
            Write-Host "Permission '$permission' detached from group '$groupName' successfully!" -ForegroundColor Green
        }
        catch {
            Write-Host "Error detaching permission from group: $_" -ForegroundColor Red
        }
    }

    "listRunningServices" {
        Write-Host "Listing all running AWS services in account ..." -ForegroundColor Cyan
        Write-Host "============================================" -ForegroundColor Yellow
        
        $totalServices = 0
        
        # List EC2 Instances
        Write-Host "`n[EC2 INSTANCES]" -ForegroundColor Magenta
        try {
            $instances = Get-EC2Instance -Filter @{Name="instance-state-name"; Values="running"}
            if ($instances.Instances.Count -gt 0) {
                Write-Host "Total EC2 Instances: $($instances.Instances.Count)" -ForegroundColor Green
                foreach ($instance in $instances.Instances) {
                    Write-Host "  Instance ID: $($instance.InstanceId)"
                    Write-Host "  Instance Type: $($instance.InstanceType)"
                    Write-Host "  State: $($instance.State.Name)"
                    Write-Host "  Launch Time: $($instance.LaunchTime)"
                    Write-Host "  Public IP: $($instance.PublicIpAddress)"
                    Write-Host "  ----"
                }
                $totalServices += $instances.Instances.Count
            }
            else {
                Write-Host "No running EC2 instances found." -ForegroundColor Yellow
            }
        }
        catch {
            Write-Host "Error listing EC2 instances: $_" -ForegroundColor Red
        }
        
        # List RDS Instances
        Write-Host "`n[RDS DATABASES]" -ForegroundColor Magenta
        try {
            $rdsInstances = Get-RDSDBInstance | Where-Object {$_.DBInstanceStatus -eq "available"}
            if ($rdsInstances.Count -gt 0) {
                Write-Host "Total RDS Instances: $($rdsInstances.Count)" -ForegroundColor Green
                foreach ($rds in $rdsInstances) {
                    Write-Host "  DB Instance ID: $($rds.DBInstanceIdentifier)"
                    Write-Host "  Engine: $($rds.Engine)"
                    Write-Host "  Status: $($rds.DBInstanceStatus)"
                    Write-Host "  Instance Class: $($rds.DBInstanceClass)"
                    Write-Host "  Create Time: $($rds.InstanceCreateTime)"
                    Write-Host "  ----"
                }
                $totalServices += $rdsInstances.Count
            }
            else {
                Write-Host "No running RDS instances found." -ForegroundColor Yellow
            }
        }
        catch {
            Write-Host "Error listing RDS instances: $_" -ForegroundColor Red
        }
        
        # List Lambda Functions
        Write-Host "`n[LAMBDA FUNCTIONS]" -ForegroundColor Magenta
        try {
            $lambdaFunctions = Get-LMFunctionList
            if ($lambdaFunctions.Functions.Count -gt 0) {
                Write-Host "Total Lambda Functions: $($lambdaFunctions.Functions.Count)" -ForegroundColor Green
                foreach ($lambda in $lambdaFunctions.Functions) {
                    Write-Host "  Function Name: $($lambda.FunctionName)"
                    Write-Host "  Runtime: $($lambda.Runtime)"
                    Write-Host "  Last Modified: $($lambda.LastModified)"
                    Write-Host "  Memory Size: $($lambda.MemorySize) MB"
                    Write-Host "  Timeout: $($lambda.Timeout)s"
                    Write-Host "  ----"
                }
                $totalServices += $lambdaFunctions.Functions.Count
            }
            else {
                Write-Host "No Lambda functions found." -ForegroundColor Yellow
            }
        }
        catch {
            Write-Host "Error listing Lambda functions: $_" -ForegroundColor Red
        }
        
        # List ECS Services
        Write-Host "`n[ECS SERVICES]" -ForegroundColor Magenta
        try {
            $ecsClusters = Get-ECSClusterList
            if ($ecsClusters.ClusterArns.Count -gt 0) {
                $totalEcsServices = 0
                foreach ($clusterArn in $ecsClusters.ClusterArns) {
                    $clusterName = $clusterArn.Split("/")[-1]
                    $services = Get-ECSServiceList -Cluster $clusterName
                    if ($services.ServiceArns.Count -gt 0) {
                        foreach ($serviceArn in $services.ServiceArns) {
                            $serviceName = $serviceArn.Split("/")[-1]
                            Write-Host "  Service: $serviceName"
                            Write-Host "  Cluster: $clusterName"
                            Write-Host "  ----"
                            $totalEcsServices++
                        }
                    }
                }
                if ($totalEcsServices -gt 0) {
                    Write-Host "Total ECS Services: $totalEcsServices" -ForegroundColor Green
                    $totalServices += $totalEcsServices
                }
                else {
                    Write-Host "No ECS services found." -ForegroundColor Yellow
                }
            }
            else {
                Write-Host "No ECS clusters found." -ForegroundColor Yellow
            }
        }
        catch {
            Write-Host "Error listing ECS services: $_" -ForegroundColor Red
        }
        
        # Summary
        Write-Host "`n============================================" -ForegroundColor Yellow
        Write-Host "SUMMARY" -ForegroundColor Cyan
        Write-Host "Total Running Services: $totalServices" -ForegroundColor Green
        Write-Host "============================================" -ForegroundColor Yellow
    }

    default {
        Write-Host "Invalid task. Please set `$task to one of the following:" -ForegroundColor Red
        Write-Host ""
        Write-Host "User Management:" -ForegroundColor Yellow
        Write-Host "  - createUser              : Create a new IAM user"
        Write-Host "  - listUsers               : List all IAM users"
        Write-Host "  - deleteUser              : Delete an IAM user"
        Write-Host ""
        Write-Host "Group Management:" -ForegroundColor Yellow
        Write-Host "  - createGroup             : Create a new IAM group"
        Write-Host "  - listGroups              : List all IAM groups"
        Write-Host "  - addUserToGroup          : Add user to a group"
        Write-Host "  - deleteGroup             : Delete an IAM group"
        Write-Host ""
        Write-Host "Permission Management:" -ForegroundColor Yellow
        Write-Host "  - attachPermissionToUser  : Attach AWS managed policy to user"
        Write-Host "  - attachPermissionToGroup : Attach AWS managed policy to group"
        Write-Host "  - listUserPermissions     : List all permissions for a user"
        Write-Host "  - listGroupPermissions    : List all permissions for a group"
        Write-Host "  - detachPermissionFromUser: Remove permission from user"
        Write-Host "  - detachPermissionFromGroup: Remove permission from group"
        Write-Host ""
        Write-Host "Service Management:" -ForegroundColor Yellow
        Write-Host "  - listRunningServices     : List all running AWS services"
    }
}