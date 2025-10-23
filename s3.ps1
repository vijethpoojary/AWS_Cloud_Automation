$access_key = ""
$secret_key = ""
$region     = "us-east-1"  

Set-AWSCredential -AccessKey $access_key -SecretKey $secret_key
Set-DefaultAWSRegion -Region $region
Import-Module AWS.Tools.S3


$task = "deleteBucket"                
$bucketName = "uhyhut"       
$aclType = "private"            
$filePath = "C:\Users\HP\Documents\Vijeth_Resume.pdf"
$folderPath = "C:\Users\HP\Desktop\Java"              
$keyPrefix = "main/submain"                           
$objectKey = "Vijeth_Resume.pdf"
$versioningEnabled = $false                 



switch ($task) {

    "create" {
        Write-Host "Creating bucket $bucketName with ACL: $aclType ..."
        New-S3Bucket -BucketName $bucketName -CannedACLName $aclType
        Write-Host "Bucket created!"
        
        if ($versioningEnabled) {
            Write-Host "Enabling versioning for bucket $bucketName ..."
            Write-S3BucketVersioning -BucketName $bucketName -VersioningConfig_Status Enabled
            Write-Host "Versioning enabled!" -ForegroundColor Green
        } else {
            Write-Host "Versioning is disabled for this bucket." -ForegroundColor Yellow
        }
    }

    "get" {
        Write-Host "Fetching bucket info for $bucketName ..."
        Get-S3Bucket -BucketName $bucketName
        
        # Display versioning status
        Write-Host "`nChecking versioning status ..."
        $versioningStatus = Get-S3BucketVersioning -BucketName $bucketName
        Write-Host "Versioning Status: $($versioningStatus.Status)" -ForegroundColor Cyan
    }

    "uploadFile" {
        Write-Host "Uploading file $filePath to bucket $bucketName ..."
        Write-S3Object -BucketName $bucketName -File $filePath
        Write-Host "File uploaded!"
    }

    "uploadFolder" {
        Write-Host "Uploading folder $folderPath to bucket $bucketName with key prefix $keyPrefix ..."
        Write-S3Object -BucketName $bucketName -Folder $folderPath -KeyPrefix $keyPrefix
        Write-Host "Folder uploaded!"
    }

    "deleteFile" {
        Write-Host "Deleting file $objectKey from bucket $bucketName ..."
        Remove-S3Object -BucketName $bucketName -Key $objectKey -Force
        Write-Host "File deleted!"
    }

    "deleteBucket" {
        Write-Host "Deleting all objects and the bucket $bucketName ..."
        Remove-S3Bucket -BucketName $bucketName -Force -DeleteBucketContent
        Write-Host "Bucket deleted!"
    }

    "listBuckets" {
        Write-Host "Listing all S3 buckets ..."
        $buckets = Get-S3Bucket
        if ($buckets) {
            Write-Host "`nTotal buckets: $($buckets.Count)" -ForegroundColor Green
            Write-Host "============================================" -ForegroundColor Yellow
            foreach ($bucket in $buckets) {
                Write-Host "Bucket Name: $($bucket.BucketName)" -ForegroundColor Cyan
                Write-Host "Created: $($bucket.CreationDate)"
                
                $versioningStatus = Get-S3BucketVersioning -BucketName $bucket.BucketName
                Write-Host "Versioning: $($versioningStatus.Status)" -ForegroundColor Magenta
                Write-Host "--------------------------------------------"
            }
        } else {
            Write-Host "No buckets found." -ForegroundColor Yellow
        }
    }

    "listObjects" {
        Write-Host "Listing all files and folders in bucket $bucketName ..."
        $objects = Get-S3Object -BucketName $bucketName
        if ($objects) {
            Write-Host "`nTotal objects: $($objects.Count)" -ForegroundColor Green
            Write-Host "============================================" -ForegroundColor Yellow
            foreach ($obj in $objects) {
                $size = if ($obj.Size -gt 1MB) { "{0:N2} MB" -f ($obj.Size / 1MB) } 
                        elseif ($obj.Size -gt 1KB) { "{0:N2} KB" -f ($obj.Size / 1KB) } 
                        else { "$($obj.Size) B" }
                
                Write-Host "Key: $($obj.Key)" -ForegroundColor Cyan
                Write-Host "Size: $size"
                Write-Host "Last Modified: $($obj.LastModified)"
                Write-Host "Version ID: $($obj.VersionId)" -ForegroundColor Magenta
                Write-Host "--------------------------------------------"
            }
        } else {
            Write-Host "No objects found in bucket $bucketName." -ForegroundColor Yellow
        }
    }

    default {
        Write-Host "Invalid task. Please set `$task to one of the following:" -ForegroundColor Red
        Write-Host "  - create            : Create a new bucket"
        Write-Host "  - get               : Get bucket info"
        Write-Host "  - uploadFile        : Upload a single file"
        Write-Host "  - uploadFolder      : Upload a folder"
        Write-Host "  - deleteFile        : Delete a specific file"
        Write-Host "  - deleteBucket      : Delete bucket and all contents"
        Write-Host "  - listBuckets       : List all S3 buckets"
        Write-Host "  - listObjects       : List all files/folders in a bucket"
    }
}