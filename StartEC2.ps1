
$access_key  = ''
$secret_key  = ''
$region      = 'us-east-1'
$instanceIds = "i-04e392126d669e11a"

Set-AWSCredential -AccessKey $access_key -SecretKey $secret_key
Set-DefaultAWSRegion -Region $region
Import-Module AWS.Tools.EC2 -ErrorAction Stop

foreach ($id in $instanceIds) {
    try {
        Start-EC2Instance -InstanceId $id -ErrorAction Stop
        Write-Host "✅ Started EC2 instance $id"
    } catch {
        Write-Host "❌ Failed to start EC2 instance $id : $_"
    }
}
