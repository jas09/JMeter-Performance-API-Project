
param(
    [string]$JtlPath = "Results\Smoke_Test.jtl"
)

# Performance thresholds
$MaxAverageResponseTimeMs = 500
$MaxP95ResponseTimeMs = 1000
$MaxErrorRatePercent = 0

Write-Host "=================================="
Write-Host " JMeter Performance Gate"
Write-Host "=================================="

# Verify JTL file
if (!(Test-Path $JtlPath)) {
    Write-Host "ERROR: JTL file not found: $JtlPath"
    exit 1
}

# Read JMeter CSV results
$results = @(Import-Csv -Path $JtlPath)

if ($results.Count -eq 0) {
    Write-Host "ERROR: No JMeter results found."
    exit 1
}

# Calculate response times
$responseTimes = @(
    $results |
    ForEach-Object {
        [double]::Parse(
            $_.elapsed,
            [System.Globalization.CultureInfo]::InvariantCulture
        )
    } |
    Sort-Object
)

$totalRequests = $results.Count

$averageResponseTime = (
    $responseTimes |
    Measure-Object -Average
).Average

# Nearest-rank P95 calculation
$p95Index = [Math]::Ceiling(
    0.95 * $totalRequests
) - 1

$p95ResponseTime = $responseTimes[[int]$p95Index]

# Calculate errors
$failedRequests = @(
    $results | Where-Object {
        $_.success -ne "true"
    }
).Count

$errorRate = (
    $failedRequests / $totalRequests
) * 100

# Display results
Write-Host ""
Write-Host "Total Requests       : $totalRequests"
Write-Host "Failed Requests      : $failedRequests"
Write-Host "Average Response Time: $([Math]::Round($averageResponseTime, 2)) ms"
Write-Host "P95 Response Time    : $p95ResponseTime ms"
Write-Host "Error Rate           : $([Math]::Round($errorRate, 2)) %"

# Evaluate thresholds
$failures = @()

if ($averageResponseTime -gt $MaxAverageResponseTimeMs) {
    $failures += "Average response time exceeded threshold"
}

if ($p95ResponseTime -gt $MaxP95ResponseTimeMs) {
    $failures += "P95 response time exceeded threshold"
}

if ($errorRate -gt $MaxErrorRatePercent) {
    $failures += "Error rate exceeded threshold"
}

Write-Host ""
Write-Host "=================================="

if ($failures.Count -gt 0) {

    Write-Host "PERFORMANCE GATE: FAILED"

    foreach ($failure in $failures) {
        Write-Host "FAIL: $failure"
    }

    exit 1
}
else {

    Write-Host "PERFORMANCE GATE: PASSED"
    exit 0
}
