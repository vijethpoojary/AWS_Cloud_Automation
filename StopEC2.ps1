
$access_key  = ''
$secret_key  = ''
$region      = 'us-east-1'
$instanceIds = "i-04e392126d669e11a"

Set-AWSCredential -AccessKey $access_key -SecretKey $secret_key
Set-DefaultAWSRegion -Region $region
Import-Module AWS.Tools.EC2 -ErrorAction Stop

foreach ($id in $instanceIds) {
    try {
        Stop-EC2Instance -InstanceId $id -Force -ErrorAction Stop
        Write-Host "✅ Stopped EC2 instance $id"
    } catch {
        Write-Host "❌ Failed to stop EC2 instance $id : $_"
    }
}
