param(
    [Parameter(Mandatory = $true)]
    [string]$JtlPath,

    [Parameter(Mandatory = $true)]
    [string]$TestRun,

    [string]$InfluxUrl = "http://localhost:8086",

    [string]$InfluxDatabase = "jmeter",

    [double]$SlaResponseTimeMs = 2000
)

# Existing performance thresholds - preserved
$MaxAverageResponseTimeMs = 500
$MaxP95ResponseTimeMs = 1000
$MaxErrorRatePercent = 1

$InvariantCulture = [System.Globalization.CultureInfo]::InvariantCulture

Write-Host "=================================="
Write-Host " JMeter Performance Gate"
Write-Host "=================================="

# --------------------------------------------------
# 1. Validate input
# --------------------------------------------------

if (!(Test-Path -LiteralPath $JtlPath)) {
    Write-Host "ERROR: JTL file not found: $JtlPath"
    exit 2
}

if ($SlaResponseTimeMs -le 0) {
    Write-Host "ERROR: SLA response-time target must be greater than zero."
    exit 2
}

# --------------------------------------------------
# 2. Read JMeter CSV results
# --------------------------------------------------

try {
    $results = @(Import-Csv -LiteralPath $JtlPath -ErrorAction Stop)
}
catch {
    Write-Host "ERROR: Unable to read JTL file: $($_.Exception.Message)"
    exit 2
}

if ($results.Count -eq 0) {
    Write-Host "ERROR: No JMeter results found."
    exit 2
}

if ($results[0].PSObject.Properties.Name -notcontains "elapsed") {
    Write-Host "ERROR: JTL file does not contain an elapsed column."
    exit 2
}

if ($results[0].PSObject.Properties.Name -notcontains "success") {
    Write-Host "ERROR: JTL file does not contain a success column."
    exit 2
}

# --------------------------------------------------
# 3. Calculate response times
# --------------------------------------------------

$responseTimes = @()

foreach ($result in $results) {

    $elapsed = 0.0

    $valid = [double]::TryParse(
        [string]$result.elapsed,
        [System.Globalization.NumberStyles]::Float,
        $InvariantCulture,
        [ref]$elapsed
    )

    if (!$valid -or $elapsed -lt 0) {
        Write-Host "ERROR: Invalid elapsed value found in JTL."
        exit 2
    }

    $responseTimes += $elapsed
}

$responseTimes = @($responseTimes | Sort-Object)

$totalRequests = $responseTimes.Count

$averageResponseTime = (
    $responseTimes |
    Measure-Object -Average
).Average

# Nearest-rank P95
$p95Index = [Math]::Ceiling(0.95 * $totalRequests) - 1
$p95ResponseTime = $responseTimes[[int]$p95Index]

# --------------------------------------------------
# 4. Calculate failed requests and error rate
# --------------------------------------------------

$failedRequests = @(
    $results | Where-Object {
        ([string]$_.success).Trim().ToLowerInvariant() -ne "true"
    }
).Count

$errorRate = ($failedRequests / $totalRequests) * 100

# --------------------------------------------------
# 5. Calculate actual request-level SLA compliance
# --------------------------------------------------

$requestsWithinSla = @(
    $responseTimes | Where-Object {
        $_ -le $SlaResponseTimeMs
    }
).Count

$slaCompliance = (
    $requestsWithinSla / $totalRequests
) * 100

# --------------------------------------------------
# 6. Evaluate existing performance thresholds
# --------------------------------------------------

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

if ($failures.Count -gt 0) {
    $gateStatus = "FAILED"
}
else {
    $gateStatus = "PASSED"
}

# --------------------------------------------------
# 7. Display results
# --------------------------------------------------

Write-Host ""
Write-Host "Test Run             : $TestRun"
Write-Host "Total Requests       : $totalRequests"
Write-Host "Failed Requests      : $failedRequests"
Write-Host "Average Response Time: $([Math]::Round($averageResponseTime, 2)) ms"
Write-Host "P95 Response Time    : $([Math]::Round($p95ResponseTime, 2)) ms"
Write-Host "Error Rate           : $([Math]::Round($errorRate, 2)) %"
Write-Host "SLA Target           : $SlaResponseTimeMs ms"
Write-Host "Requests Within SLA  : $requestsWithinSla"
Write-Host "SLA Compliance       : $([Math]::Round($slaCompliance, 2)) %"

Write-Host ""
Write-Host "=================================="

if ($gateStatus -eq "FAILED") {
    Write-Host "PERFORMANCE GATE: FAILED"

    foreach ($failure in $failures) {
        Write-Host "FAIL: $failure"
    }
}
else {
    Write-Host "PERFORMANCE GATE: PASSED"
}

# --------------------------------------------------
# 8. Publish results to InfluxDB 1.8
# --------------------------------------------------

function Escape-InfluxTag {
    param([string]$Value)

    return $Value.Replace('\', '\\').
        Replace(',', '\,').
        Replace(' ', '\ ').
        Replace('=', '\=')
}

function Format-InfluxNumber {
    param([double]$Value)

    return $Value.ToString("0.########", $InvariantCulture)
}

try {

    $escapedTestRun = Escape-InfluxTag -Value $TestRun

    $avgValue = Format-InfluxNumber -Value $averageResponseTime
    $p95Value = Format-InfluxNumber -Value $p95ResponseTime
    $errorValue = Format-InfluxNumber -Value $errorRate
    $slaValue = Format-InfluxNumber -Value $slaCompliance

    $line = "performance_gate,testRun=$escapedTestRun " +
        "gate_status=`"$gateStatus`"," +
        "sla_compliance_pct=$slaValue," +
        "total_requests=${totalRequests}i," +
        "failed_requests=${failedRequests}i," +
        "avg_response_time_ms=$avgValue," +
        "p95_response_time_ms=$p95Value," +
        "error_rate_pct=$errorValue"

    $writeUrl = "$($InfluxUrl.TrimEnd('/'))/write?db=$([uri]::EscapeDataString($InfluxDatabase))&precision=ms"

    Invoke-RestMethod `
        -Uri $writeUrl `
        -Method Post `
        -ContentType "text/plain; charset=utf-8" `
        -Body $line `
        -ErrorAction Stop | Out-Null

    Write-Host ""
    Write-Host "InfluxDB publishing: SUCCESS"
    Write-Host "Measurement        : performance_gate"
    Write-Host "Test Run           : $TestRun"

}
catch {

    Write-Host ""
    Write-Host "ERROR: Unable to publish results to InfluxDB."
    Write-Host $_.Exception.Message

    exit 2
}

Write-Host "=================================="

# Exit 0 = performance gate passed
# Exit 1 = performance gate failed
# Exit 2 = evaluation or InfluxDB publishing error

if ($gateStatus -eq "FAILED") {
    exit 1
}

exit 0