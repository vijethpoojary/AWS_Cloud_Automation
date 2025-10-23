# EC2 Scheduler Main Script
# Updates Start/Stop Scripts & Schedules Tasks

$access_key = ""
$secret_key = ""
$region     = "us-east-1"  
$instanceIds  = @("i-04e392126d669e11a")  # Multiple IDs
$startTime    = "17:45"  # 24-hour format local time
$stopTime     = "17:48"
$function     = "stop"   # Options: "start" = schedule tasks, "stop" = remove tasks & stop EC2

# --- Task Names ---
$taskStartName = "StartEC2Daily"
$taskStopName  = "StopEC2Daily"

# --- Paths to manually created scripts ---
$startScriptPath = "D:\PowerShell\StartEC2.ps1"
$stopScriptPath  = "D:\PowerShell\StopEC2.ps1"

# --- Update Start Script variables ---
(Get-Content $startScriptPath) -replace '^\$access_key\s*=.*$', "`$access_key`  = '$access_key'" | Set-Content $startScriptPath
(Get-Content $startScriptPath) -replace '^\$secret_key\s*=.*$', "`$secret_key`  = '$secret_key'" | Set-Content $startScriptPath
(Get-Content $startScriptPath) -replace '^\$region\s*=.*$', "`$region`      = '$region'" | Set-Content $startScriptPath
(Get-Content $startScriptPath) -replace '^\$instanceIds\s*=.*$', "`$instanceIds` = $($instanceIds | ConvertTo-Json)" | Set-Content $startScriptPath

# --- Update Stop Script variables ---
(Get-Content $stopScriptPath) -replace '^\$access_key\s*=.*$', "`$access_key`  = '$access_key'" | Set-Content $stopScriptPath
(Get-Content $stopScriptPath) -replace '^\$secret_key\s*=.*$', "`$secret_key`  = '$secret_key'" | Set-Content $stopScriptPath
(Get-Content $stopScriptPath) -replace '^\$region\s*=.*$', "`$region`      = '$region'" | Set-Content $stopScriptPath
(Get-Content $stopScriptPath) -replace '^\$instanceIds\s*=.*$', "`$instanceIds` = $($instanceIds | ConvertTo-Json)" | Set-Content $stopScriptPath

# Schedule or Remove Tasks
if ($function -eq "start") {

    # Remove old tasks to prevent duplicates
    if (Get-ScheduledTask -TaskName $taskStartName -ErrorAction SilentlyContinue) {
        Unregister-ScheduledTask -TaskName $taskStartName -Confirm:$false
    }
    if (Get-ScheduledTask -TaskName $taskStopName -ErrorAction SilentlyContinue) {
        Unregister-ScheduledTask -TaskName $taskStopName -Confirm:$false
    }

    # Schedule Start Task
    $actionStart  = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -File `"$startScriptPath`""
    $triggerStart = New-ScheduledTaskTrigger -Daily -At $startTime
    Register-ScheduledTask -Action $actionStart -Trigger $triggerStart -TaskName $taskStartName -Description "Daily start EC2 instances"
    Write-Host "✅ Scheduled daily start at $startTime"

    # Schedule Stop Task
    $actionStop  = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -File `"$stopScriptPath`""
    $triggerStop = New-ScheduledTaskTrigger -Daily -At $stopTime
    Register-ScheduledTask -Action $actionStop -Trigger $triggerStop -TaskName $taskStopName -Description "Daily stop EC2 instances"
    Write-Host "✅ Scheduled daily stop at $stopTime"

} elseif ($function -eq "stop") {

    # Remove scheduled tasks
    if (Get-ScheduledTask -TaskName $taskStartName -ErrorAction SilentlyContinue) {
        Unregister-ScheduledTask -TaskName $taskStartName -Confirm:$false
        Write-Host "✅ Removed start task"
    }
    if (Get-ScheduledTask -TaskName $taskStopName -ErrorAction SilentlyContinue) {
        Unregister-ScheduledTask -TaskName $taskStopName -Confirm:$false
        Write-Host "✅ Removed stop task"
    }

    # Stop EC2 instances immediately
    Import-Module AWS.Tools.EC2 -ErrorAction Stop
    Set-AWSCredential -AccessKey $access_key -SecretKey $secret_key
    Set-DefaultAWSRegion -Region $region

    foreach ($id in $instanceIds) {
        try {
            Stop-EC2Instance -InstanceId $id -Force -ErrorAction Stop
            Write-Host "✅ Stopped EC2 instance $id"
        } catch {
            Write-Host "❌ Failed to stop $id : $_"
        }
    }

    Write-Host "`n🎯 All scheduled tasks removed and EC2 instances stopped permanently."

} else {
    Write-Host "❌ Invalid function. Use `start` or `stop` in the script."
}
