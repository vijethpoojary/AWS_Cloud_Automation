Set-DefaultAWSRegion -Region us-east-1

# Instance type
# Map specific OS names to AWS pricing API operatingSystem values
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
$selectedOS = "AmazonLinux2023"   # your input OS
$operating_system = $osPricingMap[$selectedOS]
$instance_type  = "t3.micro"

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
    @{ Field = "operatingSystem"; Type = "TERM_MATCH"; Value = $operating_system }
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

