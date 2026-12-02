$ErrorActionPreference = "Stop"
$root = $PSScriptRoot

$failures = 0
$ErrorActionPreference = "Stop"
$root = $PSScriptRoot
$failures = 0

# Reset policies before baseline testing
kubectl delete -f "$root\manifests\30-policies\default-deny.yaml" --ignore-not-found
if ($LASTEXITCODE -ne 0) { throw "Failed to remove default-deny policy" }

kubectl delete -f "$root\manifests\30-policies\allow-client-to-web.yaml" --ignore-not-found
if ($LASTEXITCODE -ne 0) { throw "Failed to remove allow policy" }

Start-Sleep -Seconds 3

function Test-Access {
    param([string]$Client, [bool]$ShouldConnect, [string]$Phase)

    $previousPreference = $ErrorActionPreference
    $ErrorActionPreference = "Continue"

    try {
        $null = & kubectl exec "deploy/$Client" -n calico-test -- wget -qO- -T 3 http://web 2>$null
        $connected = ($LASTEXITCODE -eq 0)
    }
    finally {
        $ErrorActionPreference = $previousPreference
    }

    $pass = ($connected -eq $ShouldConnect)
    $status = if ($pass) { "PASS" } else { "FAIL" }

    Write-Host "[$status] $Phase : $Client -> web (connected=$connected, expected=$ShouldConnect)"

    if (-not $pass) { $script:failures++ }
}


Write-Host "`n== Phase 1: baseline ==" -ForegroundColor Cyan
Test-Access "client-ok" $true "baseline"
Test-Access "client-blocked" $true "baseline"

Write-Host "`n== Phase 2: default deny ==" -ForegroundColor Cyan
kubectl apply -f "$root\manifests\30-policies\default-deny.yaml"
if ($LASTEXITCODE -ne 0) { throw "Failed to apply default deny" }
Start-Sleep -Seconds 5
Test-Access "client-ok" $false "default-deny"
Test-Access "client-blocked" $false "default-deny"

Write-Host "`n== Phase 3: allow role=client ==" -ForegroundColor Cyan
kubectl apply -f "$root\manifests\30-policies\allow-client-to-web.yaml"
if ($LASTEXITCODE -ne 0) { throw "Failed to apply allow policy" }
Start-Sleep -Seconds 5
Test-Access "client-ok" $true "allow-rule"
Test-Access "client-blocked" $false "allow-rule"

if ($failures -eq 0) {
    Write-Host "ALL TESTS PASSED: Calico is enforcing NetworkPolicy." -ForegroundColor Green
    exit 0
} else {
    Write-Host "$failures test(s) FAILED." -ForegroundColor Red
    exit 1
}
