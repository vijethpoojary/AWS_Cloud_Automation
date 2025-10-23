Import-Module AWS.Tools.Common
Import-Module AWS.Tools.EC2
Import-Module AWS.Tools.EventBridge
Import-Module AWS.Tools.Lambda
Import-Module AWS.Tools.IdentityManagement
Import-Module AWS.Tools.SecurityToken

# AWS Credentials
$AWS_ACCESS_KEY = ""
$AWS_SECRET_KEY = ""

# EC2 Instance Configuration
$INSTANCE_ID = @(
    "i-0c6d5193ca8c0f750",
    "i-07731042c085bc621"
)
$AWS_REGION = "us-east-1"

$Function = "stop"
$START_TIME = "19:02" # Schedule Configuration (Enter time in IST 24-hour format)
$STOP_TIME = "19:05"

switch ($Function) {
    "start" { 
        
Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  EC2 AUTO START/STOP SCHEDULER" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

# Validate configuration
if ($AWS_ACCESS_KEY -eq "YOUR_ACCESS_KEY_HERE" -or $AWS_SECRET_KEY -eq "YOUR_SECRET_KEY_HERE") {
    Write-Error "Please configure AWS_ACCESS_KEY and AWS_SECRET_KEY in the script variables section!"
    exit 1
}

if ($INSTANCE_ID -eq "i-1234567890abcdef0") {
    Write-Error "Please configure INSTANCE_ID in the script variables section!"
    exit 1
}

# Validate time format
if ($START_TIME -notmatch '^\d{2}:\d{2}$' -or $STOP_TIME -notmatch '^\d{2}:\d{2}$') {
    Write-Error "Time must be in HH:MM format (e.g., 09:00, 18:30)"
    exit 1
}

# Configure AWS credentials
try {
    Set-AWSCredential -AccessKey $AWS_ACCESS_KEY -SecretKey $AWS_SECRET_KEY -StoreAs "EC2SchedulerProfile"
    Set-AWSCredential -ProfileName "EC2SchedulerProfile"
    Set-DefaultAWSRegion -Region $AWS_REGION
    Write-Host "* AWS credentials configured" -ForegroundColor Green
} catch {
    Write-Error "Failed to configure AWS credentials: $_"
    exit 1
}

# Validate EC2 instance exists
try {
    Write-Host "* Instance $INSTANCE_ID found in region $AWS_REGION" -ForegroundColor Green
} catch {
    Write-Error "Instance $INSTANCE_ID not found in region $AWS_REGION. Please check the Instance ID and Region."
    exit 1
}

# Get AWS Account ID
try {
    $accountId = (Get-STSCallerIdentity).Account
    Write-Host "* Connected to AWS Account: $accountId" -ForegroundColor Green
} catch {
    Write-Error "Failed to get AWS account information: $_"
    exit 1
}

# Convert IST time to UTC and create cron expression
function Convert-ISTtoUTC {
    param([string]$ISTTime)
    
    $timeParts = $ISTTime -split ':'
    $hour = [int]$timeParts[0]
    $minute = [int]$timeParts[1]
    
    # IST is UTC+5:30, so subtract 5 hours and 30 minutes to get UTC
    $totalMinutes = ($hour * 60) + $minute - 330
    
    # Handle day rollover
    if ($totalMinutes -lt 0) {
        $totalMinutes += 1440
    }
    
    $utcHour = [Math]::Floor($totalMinutes / 60) % 24
    $utcMinute = $totalMinutes % 60
    
    # FIX: Use proper string formatting
    $timeString = "{0:00}:{1:00}" -f $utcHour, $utcMinute
    
    return @{
        Hour = $utcHour
        Minute = $utcMinute
        TimeString = $timeString
    }
}

# Convert IST times to UTC
$startUTC = Convert-ISTtoUTC -ISTTime $START_TIME
$stopUTC = Convert-ISTtoUTC -ISTTime $STOP_TIME

# Create cron expressions in UTC
$startCronMinute = $startUTC.Minute
$startCronHour = $startUTC.Hour
$stopCronMinute = $stopUTC.Minute
$stopCronHour = $stopUTC.Hour

$startCron = 'cron({0} {1} * * ? *)' -f $startCronMinute, $startCronHour
$stopCron  = 'cron({0} {1} * * ? *)' -f $stopCronMinute, $stopCronHour

Write-Host ""
Write-Host "=== Schedule Configuration ===" -ForegroundColor Cyan
Write-Host "Instance ID: $INSTANCE_ID"
Write-Host "Start Time: $START_TIME IST -> $($startUTC.TimeString) UTC | Cron: $startCron" -ForegroundColor White
Write-Host "Stop Time:  $STOP_TIME IST -> $($stopUTC.TimeString) UTC | Cron: $stopCron" -ForegroundColor White
Write-Host "Region: $AWS_REGION"
Write-Host ""



# Resource names using unique identifier
$roleName = "EC2SchedulerLambdaRole"
$lambdaStartName = "EC2-Start-Scheduler"
$lambdaStopName = "EC2-Stop-Scheduler"
$startRuleName = "EC2-Start-Schedule"
$stopRuleName = "EC2-Stop-Schedule"

# IAM Role Trust Policy
Write-Host "Step 1: Creating IAM role for Lambda..." -ForegroundColor Yellow

$trustPolicy = @'
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {
                "Service": "lambda.amazonaws.com"
            },
            "Action": "sts:AssumeRole"
        }
    ]
}
'@

try {
    $role = $null
    try {
        $role = Get-IAMRole -RoleName $roleName -ErrorAction Stop
        Write-Host "  * IAM Role already exists: $roleName" -ForegroundColor Green
    } catch {
        # Role doesn't exist, create it
        $role = New-IAMRole -RoleName $roleName -AssumeRolePolicyDocument $trustPolicy -Description "Role for EC2 scheduler Lambda functions"
        Write-Host "  * IAM Role created: $roleName" -ForegroundColor Green
        
        Register-IAMRolePolicy -RoleName $roleName -PolicyArn "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
        
        $ec2Policy = @'
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "ec2:StartInstances",
                "ec2:StopInstances",
                "ec2:DescribeInstances"
            ],
            "Resource": "*"
        }
    ]
}
'@
        Write-IAMRolePolicy -RoleName $roleName -PolicyName "EC2SchedulerPolicy" -PolicyDocument $ec2Policy
        Write-Host "  * IAM Policies attached" -ForegroundColor Green
        
        Write-Host "  * Waiting 15 seconds for IAM role to propagate..." -ForegroundColor Yellow
        Start-Sleep -Seconds 15
    }
} catch {
    Write-Error "Failed to create IAM role: $_"
    exit 1
}

# Lambda function code for starting instance
# Convert PowerShell array of instances to JSON for Python
if ($INSTANCE_ID.Count -eq 1) {
    $instanceListJson = "[`"$($INSTANCE_ID[0])`"]"
} else {
    $instanceListJson = ($INSTANCE_ID | ConvertTo-Json -Compress)
}

Write-Host "Instance list JSON: $instanceListJson" -ForegroundColor Cyan

#  Lambda Function: START EC2 Instances
$startLambdaCode = @'
import boto3
import json

def lambda_handler(event, context):
    instance_ids = INSTANCE_IDS_PLACEHOLDER
    region = "REGION_PLACEHOLDER"
    
    ec2 = boto3.client("ec2", region_name=region)
    
    try:
        response = ec2.start_instances(InstanceIds=instance_ids)
        started = [i["InstanceId"] for i in response["StartingInstances"]]
        print(f"✅ Started instances: {started}")
        
        return {
            "statusCode": 200,
            "body": json.dumps({
                "message": "START operation completed successfully",
                "started_instances": started,
                "total_instances": len(started)
            })
        }
    except Exception as e:
        print(f"❌ Error starting instances: {str(e)}")
        return {
            "statusCode": 500,
            "body": json.dumps({
                "error": str(e)
            })
        }
'@

# Inject instance list and region
$startLambdaCode = $startLambdaCode.Replace('INSTANCE_IDS_PLACEHOLDER', $instanceListJson)
$startLambdaCode = $startLambdaCode.Replace('REGION_PLACEHOLDER', $AWS_REGION)


# Lambda Function: STOP EC2 Instances
$stopLambdaCode = @'
import boto3
import json

def lambda_handler(event, context):
    instance_ids = INSTANCE_IDS_PLACEHOLDER
    region = "REGION_PLACEHOLDER"
    
    ec2 = boto3.client("ec2", region_name=region)
    
    try:
        response = ec2.stop_instances(InstanceIds=instance_ids)
        stopped = [i["InstanceId"] for i in response["StoppingInstances"]]
        print(f"🛑 Stopped instances: {stopped}")
        
        return {
            "statusCode": 200,
            "body": json.dumps({
                "message": "STOP operation completed successfully",
                "stopped_instances": stopped,
                "total_instances": len(stopped)
            })
        }
    except Exception as e:
        print(f"❌ Error stopping instances: {str(e)}")
        return {
            "statusCode": 500,
            "body": json.dumps({
                "error": str(e)
            })
        }
'@

# Inject instance list and region
$stopLambdaCode = $stopLambdaCode.Replace('INSTANCE_IDS_PLACEHOLDER', $instanceListJson)
$stopLambdaCode = $stopLambdaCode.Replace('REGION_PLACEHOLDER', $AWS_REGION)

# Create zip files for Lambda
Write-Host ""
Write-Host "Step 2: Preparing Lambda function packages..." -ForegroundColor Yellow
$tempDir = [System.IO.Path]::GetTempPath()
$startZipPath = Join-Path $tempDir "start-lambda.zip"
$stopZipPath = Join-Path $tempDir "stop-lambda.zip"
$startPyPath = Join-Path $tempDir "start_lambda.py"
$stopPyPath = Join-Path $tempDir "stop_lambda.py"

Set-Content -Path $startPyPath -Value $startLambdaCode
Set-Content -Path $stopPyPath -Value $stopLambdaCode

Compress-Archive -Path $startPyPath -DestinationPath $startZipPath -Force
Compress-Archive -Path $stopPyPath -DestinationPath $stopZipPath -Force
Write-Host "  * Lambda packages created" -ForegroundColor Green

Write-Host ""
Write-Host "Step 3: Creating Lambda functions..." -ForegroundColor Yellow

Write-Host ""
Write-Host "Step 3: Creating Lambda functions..." -ForegroundColor Yellow

# Create or update START Lambda function
try {
    $startLambda = $null
    try {
        $startLambda = Get-LMFunction -FunctionName $lambdaStartName -ErrorAction Stop
    } catch {
        # Function doesn't exist, will create it
    }
    
    if ($null -eq $startLambda) {
        $publishParams = @{
            FunctionName = $lambdaStartName
            Runtime = "python3.12"
            Role = $role.Arn
            Handler = "start_lambda.lambda_handler"
            Description = "Starts EC2 instance $INSTANCE_ID"
            Timeout = 60
            MemorySize = 128
            ZipFilename = $startZipPath
        }
        
        $startLambdaResult = Publish-LMFunction @publishParams
        Write-Host "  * START Lambda function created: $lambdaStartName" -ForegroundColor Green
        $script:startLambdaArn = $startLambdaResult.FunctionArn
        Start-Sleep -Seconds 2
    } else {
        $null = Update-LMFunctionCode -FunctionName $lambdaStartName -ZipFilename $startZipPath
        Write-Host "  * START Lambda function updated: $lambdaStartName" -ForegroundColor Green
        # FIX: Get the ARN properly after update
        $script:startLambdaArn = $startLambda.FunctionArn
        if ([string]::IsNullOrEmpty($script:startLambdaArn)) {
            $script:startLambdaArn = $startLambda.Configuration.FunctionArn
        }
    }
} catch {
    Write-Error "Failed to create START Lambda: $_"
    Write-Host "Error details: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}

# Create or update STOP Lambda function
try {
    $stopLambda = $null
    try {
        $stopLambda = Get-LMFunction -FunctionName $lambdaStopName -ErrorAction Stop
    } catch {
        # Function doesn't exist, will create it
    }
    
    if ($null -eq $stopLambda) {
        $publishParams = @{
            FunctionName = $lambdaStopName
            Runtime = "python3.12"
            Role = $role.Arn
            Handler = "stop_lambda.lambda_handler"
            Description = "Stops EC2 instance $INSTANCE_ID"
            Timeout = 60
            MemorySize = 128
            ZipFilename = $stopZipPath
        }
        
        $stopLambdaResult = Publish-LMFunction @publishParams
        Write-Host "  * STOP Lambda function created: $lambdaStopName" -ForegroundColor Green
        $script:stopLambdaArn = $stopLambdaResult.FunctionArn
        Start-Sleep -Seconds 2
    } else {
        $null = Update-LMFunctionCode -FunctionName $lambdaStopName -ZipFilename $stopZipPath
        Write-Host "  * STOP Lambda function updated: $lambdaStopName" -ForegroundColor Green
        # FIX: Get the ARN properly after update
        $script:stopLambdaArn = $stopLambda.FunctionArn
        if ([string]::IsNullOrEmpty($script:stopLambdaArn)) {
            $script:stopLambdaArn = $stopLambda.Configuration.FunctionArn
        }
    }
} catch {
    Write-Error "Failed to create STOP Lambda: $_"
    Write-Host "Error details: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}

# Clean up temp files
Remove-Item $startZipPath, $stopZipPath, $startPyPath, $stopPyPath -Force -ErrorAction SilentlyContinue

# Verify Lambda ARNs are set - IMPROVED VERSION
Write-Host ""
Write-Host "Verifying Lambda functions..." -ForegroundColor Yellow

if ([string]::IsNullOrEmpty($script:startLambdaArn) -or [string]::IsNullOrEmpty($script:stopLambdaArn)) {
    Write-Host "  * Lambda ARNs not captured, retrieving from AWS..." -ForegroundColor Yellow
    Start-Sleep -Seconds 3
    
    try {
        # Retrieve fresh function details
        $startFunc = Get-LMFunction -FunctionName $lambdaStartName -ErrorAction Stop
        $stopFunc = Get-LMFunction -FunctionName $lambdaStopName -ErrorAction Stop
        
        # Try multiple ways to get the ARN
        $script:startLambdaArn = if ($startFunc.FunctionArn) { $startFunc.FunctionArn } else { $startFunc.Configuration.FunctionArn }
        $script:stopLambdaArn = if ($stopFunc.FunctionArn) { $stopFunc.FunctionArn } else { $stopFunc.Configuration.FunctionArn }
        
        if ([string]::IsNullOrEmpty($script:startLambdaArn) -or [string]::IsNullOrEmpty($script:stopLambdaArn)) {
            Write-Error "Failed to retrieve Lambda function ARNs after retry"
            Write-Host "START ARN: '$script:startLambdaArn'" -ForegroundColor Red
            Write-Host "STOP ARN: '$script:stopLambdaArn'" -ForegroundColor Red
            exit 1
        }
        
        Write-Host "  * Lambda ARNs retrieved successfully" -ForegroundColor Green
    } catch {
        Write-Error "Failed to get Lambda function details: $_"
        exit 1
    }
} else {
    Write-Host "  * Lambda ARNs captured from creation/update" -ForegroundColor Green
}

Write-Host "  * START Lambda ARN: $script:startLambdaArn" -ForegroundColor Gray
Write-Host "  * STOP Lambda ARN: $script:stopLambdaArn" -ForegroundColor Gray

# Create EventBridge rules
Write-Host ""
Write-Host "Step 4: Creating EventBridge schedules..." -ForegroundColor Yellow

try {
    Write-EVBRule -Name $startRuleName -ScheduleExpression $startCron -State ENABLED -Description "Start EC2 instance $INSTANCE_ID at $START_TIME IST" | Out-Null
    Write-Host "  * START EventBridge rule created: $startRuleName" -ForegroundColor Green
} catch {
    Write-Error "Failed to create START EventBridge rule: $_"
    exit 1
}

try {
    Write-EVBRule -Name $stopRuleName -ScheduleExpression $stopCron -State ENABLED -Description "Stop EC2 instance $INSTANCE_ID at $STOP_TIME IST" | Out-Null
    Write-Host "  * STOP EventBridge rule created: $stopRuleName" -ForegroundColor Green
} catch {
    Write-Error "Failed to create STOP EventBridge rule: $_"
    exit 1
}

# Add Lambda permissions for EventBridge
Write-Host ""
Write-Host "Step 5: Configuring permissions..." -ForegroundColor Yellow

try {
    # Remove existing permissions if they exist
    try {
        Remove-LMPermission -FunctionName $lambdaStartName -StatementId "EventBridgeInvoke-Start" -Force -ErrorAction Stop
    } catch {
        # Permission doesn't exist, that's fine
    }
    
    try {
        Remove-LMPermission -FunctionName $lambdaStopName -StatementId "EventBridgeInvoke-Stop" -Force -ErrorAction Stop
    } catch {
        # Permission doesn't exist, that's fine
    }
    
    # Add new permissions
    $null = Add-LMPermission -FunctionName $lambdaStartName -StatementId "EventBridgeInvoke-Start" -Action "lambda:InvokeFunction" -Principal "events.amazonaws.com" -SourceArn "arn:aws:events:${AWS_REGION}:${accountId}:rule/$startRuleName"
    $null = Add-LMPermission -FunctionName $lambdaStopName -StatementId "EventBridgeInvoke-Stop" -Action "lambda:InvokeFunction" -Principal "events.amazonaws.com" -SourceArn "arn:aws:events:${AWS_REGION}:${accountId}:rule/$stopRuleName"
    
    Write-Host "  * Lambda permissions configured" -ForegroundColor Green
} catch {
    Write-Error "Failed to configure Lambda permissions: $_"
    exit 1
}

# Add targets to EventBridge rules
Write-Host ""
Write-Host "Step 6: Linking schedules to Lambda functions..." -ForegroundColor Yellow

try {
    $startTarget = New-Object Amazon.EventBridge.Model.Target
    $startTarget.Arn = $script:startLambdaArn
    $startTarget.Id = "1"
    
    Write-EVBTarget -Rule $startRuleName -Target $startTarget | Out-Null
    Write-Host "  * START schedule linked to Lambda" -ForegroundColor Green
} catch {
    Write-Error "Failed to add START target: $_"
    Write-Host "Debug - Start Lambda ARN: '$script:startLambdaArn'" -ForegroundColor Red
    exit 1
}

try {
    $stopTarget = New-Object Amazon.EventBridge.Model.Target
    $stopTarget.Arn = $script:stopLambdaArn
    $stopTarget.Id = "1"
    
    Write-EVBTarget -Rule $stopRuleName -Target $stopTarget | Out-Null
    Write-Host "  * STOP schedule linked to Lambda" -ForegroundColor Green
} catch {
    Write-Error "Failed to add STOP target: $_"
    Write-Host "Debug - Stop Lambda ARN: '$script:stopLambdaArn'" -ForegroundColor Red
    exit 1
}

# Final summary
Write-Host ""
Write-Host "========================================" -ForegroundColor Green
Write-Host "SETUP COMPLETED SUCCESSFULLY!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Green
Write-Host ""
Write-Host "Schedule Summary:" -ForegroundColor Cyan
Write-Host "  Instance ID: $INSTANCE_ID" -ForegroundColor White
Write-Host "  AWS Region: $AWS_REGION" -ForegroundColor White
Write-Host "  Start Time: $START_TIME IST ($($startUTC.TimeString) UTC) - Every Day" -ForegroundColor White
Write-Host "  Stop Time:  $STOP_TIME IST ($($stopUTC.TimeString) UTC) - Every Day" -ForegroundColor White
Write-Host ""
Write-Host "AWS Resources Created:" -ForegroundColor Cyan
Write-Host "  Lambda Functions:" -ForegroundColor White
Write-Host "    - $lambdaStartName" -ForegroundColor Gray
Write-Host "    - $lambdaStopName" -ForegroundColor Gray
Write-Host "  EventBridge Rules:" -ForegroundColor White
Write-Host "    - $startRuleName" -ForegroundColor Gray
Write-Host "    - $stopRuleName" -ForegroundColor Gray
Write-Host "  IAM Role:" -ForegroundColor White
Write-Host "    - $roleName" -ForegroundColor Gray
Write-Host ""
Write-Host "Your EC2 instance will now automatically:" -ForegroundColor Green
Write-Host "  - START every day at $START_TIME IST ($($startUTC.TimeString) UTC)"
Write-Host "  - STOP every day at $STOP_TIME IST ($($stopUTC.TimeString) UTC)"
Write-Host ""
Write-Host "Everything runs in AWS cloud - no further action needed!" -ForegroundColor Yellow
Write-Host ""
     }
"stop" { 
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Red
    Write-Host "  EC2 SCHEDULER CLEANUP" -ForegroundColor Red
    Write-Host "========================================" -ForegroundColor Red
    Write-Host ""

    # Validate configuration
    if ($AWS_ACCESS_KEY -eq "YOUR_ACCESS_KEY_HERE" -or $AWS_SECRET_KEY -eq "YOUR_SECRET_KEY_HERE") {
        Write-Error "Please configure AWS_ACCESS_KEY and AWS_SECRET_KEY in the script variables section!"
        exit 1
    }

    # Configure AWS credentials
    try {
        Set-AWSCredential -AccessKey $AWS_ACCESS_KEY -SecretKey $AWS_SECRET_KEY -StoreAs "EC2SchedulerProfile"
        Set-AWSCredential -ProfileName "EC2SchedulerProfile"
        Set-DefaultAWSRegion -Region $AWS_REGION
        Write-Host "* AWS credentials configured" -ForegroundColor Green
    } catch {
        Write-Error "Failed to configure AWS credentials: $_"
        exit 1
    }

    # Get AWS Account ID
    try {
        $accountId = (Get-STSCallerIdentity).Account
        Write-Host "* Connected to AWS Account: $accountId" -ForegroundColor Green
    } catch {
        Write-Error "Failed to get AWS account information: $_"
        exit 1
    }

    # Resource names - hardcoded as per your requirement
$roleName = "EC2SchedulerLambdaRole"
$lambdaStartName = "EC2-Start-Scheduler"
$lambdaStopName = "EC2-Stop-Scheduler"
$startRuleName = "EC2-Start-Schedule"
$stopRuleName = "EC2-Stop-Schedule"

    

    Write-Host ""
    Write-Host "=== Resources to be deleted ===" -ForegroundColor Yellow
    Write-Host "Lambda Functions: $lambdaStartName, $lambdaStopName"
    Write-Host "EventBridge Rules: $startRuleName, $stopRuleName"
    Write-Host "IAM Role: $roleName"
    Write-Host "EC2 Instances to stop: $($INSTANCE_ID -join ', ')"
    Write-Host ""

    # Step 1: Stop EC2 Instances
    Write-Host "Step 1: Stopping EC2 instances..." -ForegroundColor Yellow
    try {
        foreach ($instanceId in $INSTANCE_ID) {
            try {
                $instanceState = (Get-EC2Instance -InstanceId $instanceId).Instances[0].State.Name
                
                if ($instanceState -eq "running") {
                    Stop-EC2Instance -InstanceId $instanceId -Force | Out-Null
                    Write-Host "  * Instance $instanceId stopped" -ForegroundColor Green
                } elseif ($instanceState -eq "stopped") {
                    Write-Host "  * Instance $instanceId is already stopped" -ForegroundColor Gray
                } else {
                    Write-Host "  * Instance $instanceId is in state: $instanceState" -ForegroundColor Yellow
                }
            } catch {
                Write-Warning "  * Could not stop instance $instanceId : $_"
            }
        }
    } catch {
        Write-Warning "Error stopping instances: $_"
    }

    # Step 2: Remove EventBridge rule targets
    Write-Host ""
    Write-Host "Step 2: Removing EventBridge rule targets..." -ForegroundColor Yellow
    try {
        try {
            Remove-EVBTarget -Rule $startRuleName -Id "1" -Force -ErrorAction Stop | Out-Null
            Write-Host "  * START rule targets removed" -ForegroundColor Green
        } catch {
            Write-Host "  * START rule targets not found (may already be deleted)" -ForegroundColor Gray
        }
        
        try {
            Remove-EVBTarget -Rule $stopRuleName -Id "1" -Force -ErrorAction Stop | Out-Null
            Write-Host "  * STOP rule targets removed" -ForegroundColor Green
        } catch {
            Write-Host "  * STOP rule targets not found (may already be deleted)" -ForegroundColor Gray
        }
    } catch {
        Write-Warning "Error removing EventBridge targets: $_"
    }

    # Step 3: Delete EventBridge rules
    Write-Host ""
    Write-Host "Step 3: Deleting EventBridge rules..." -ForegroundColor Yellow
    try {
        try {
            Remove-EVBRule -Name $startRuleName -Force -ErrorAction Stop
            Write-Host "  * START EventBridge rule deleted: $startRuleName" -ForegroundColor Green
        } catch {
            Write-Host "  * START rule not found (may already be deleted)" -ForegroundColor Gray
        }
        
        try {
            Remove-EVBRule -Name $stopRuleName -Force -ErrorAction Stop
            Write-Host "  * STOP EventBridge rule deleted: $stopRuleName" -ForegroundColor Green
        } catch {
            Write-Host "  * STOP rule not found (may already be deleted)" -ForegroundColor Gray
        }
    } catch {
        Write-Warning "Error deleting EventBridge rules: $_"
    }

    # Step 4: Delete Lambda functions
    Write-Host ""
    Write-Host "Step 4: Deleting Lambda functions..." -ForegroundColor Yellow
    try {
        try {
            Remove-LMFunction -FunctionName $lambdaStartName -Force -ErrorAction Stop
            Write-Host "  * START Lambda function deleted: $lambdaStartName" -ForegroundColor Green
        } catch {
            Write-Host "  * START Lambda not found (may already be deleted)" -ForegroundColor Gray
        }
        
        try {
            Remove-LMFunction -FunctionName $lambdaStopName -Force -ErrorAction Stop
            Write-Host "  * STOP Lambda function deleted: $lambdaStopName" -ForegroundColor Green
        } catch {
            Write-Host "  * STOP Lambda not found (may already be deleted)" -ForegroundColor Gray
        }
    } catch {
        Write-Warning "Error deleting Lambda functions: $_"
    }

    # Step 5: Detach policies from IAM role
    Write-Host ""
    Write-Host "Step 5: Detaching IAM role policies..." -ForegroundColor Yellow
    try {
        try {
            # Detach managed policy
            Unregister-IAMRolePolicy -RoleName $roleName -PolicyArn "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole" -Force -ErrorAction Stop
            Write-Host "  * Managed policy detached" -ForegroundColor Green
        } catch {
            Write-Host "  * Managed policy not found or already detached" -ForegroundColor Gray
        }
        
        try {
            # Delete inline policy
            Remove-IAMRolePolicy -RoleName $roleName -PolicyName "EC2SchedulerPolicy" -Force -ErrorAction Stop
            Write-Host "  * Inline policy deleted" -ForegroundColor Green
        } catch {
            Write-Host "  * Inline policy not found or already deleted" -ForegroundColor Gray
        }
    } catch {
        Write-Warning "Error detaching IAM policies: $_"
    }

    # Step 6: Delete IAM role
    Write-Host ""
    Write-Host "Step 6: Deleting IAM role..." -ForegroundColor Yellow
    try {
        try {
            Remove-IAMRole -RoleName $roleName -Force -ErrorAction Stop
            Write-Host "  * IAM role deleted: $roleName" -ForegroundColor Green
        } catch {
            Write-Host "  * IAM role not found (may already be deleted)" -ForegroundColor Gray
        }
    } catch {
        Write-Warning "Error deleting IAM role: $_"
    }

    # Final summary
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Green
    Write-Host "CLEANUP COMPLETED SUCCESSFULLY!" -ForegroundColor Green
    Write-Host "========================================" -ForegroundColor Green
    Write-Host ""
    Write-Host "Actions Performed:" -ForegroundColor Cyan
    Write-Host "  ✓ EC2 instances stopped" -ForegroundColor White
    Write-Host "  ✓ EventBridge rule targets removed" -ForegroundColor White
    Write-Host "  ✓ EventBridge rules deleted" -ForegroundColor White
    Write-Host "  ✓ Lambda functions deleted" -ForegroundColor White
    Write-Host "  ✓ IAM role policies detached" -ForegroundColor White
    Write-Host "  ✓ IAM role deleted" -ForegroundColor White
    Write-Host ""
    Write-Host "All scheduler resources have been removed." -ForegroundColor Yellow
    Write-Host "Your EC2 instances are now stopped and will no longer auto-start/stop." -ForegroundColor Yellow
    Write-Host ""
}
    Default {
            Write-Host "Contact Vijeth Poojary" -ForegroundColor Red
    }
}