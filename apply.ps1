$ErrorActionPreference = "Stop"
$root = $PSScriptRoot

function Invoke-Kubectl {
    param([Parameter(ValueFromRemainingArguments)][string[]]$Args)
    & kubectl @Args
    if ($LASTEXITCODE -ne 0) {
        throw "kubectl $($Args -join ' ') failed"
    }
}

if (-not (kind get clusters | Select-String -SimpleMatch "calico-test")) {
    kind create cluster --name calico-test --config "$root\kind-calico.yaml"
}

Invoke-Kubectl apply -f "$root\manifests\00-calico\calico.yaml"
Invoke-Kubectl rollout status daemonset/calico-node -n kube-system --timeout=300s
Invoke-Kubectl wait --for=condition=Ready nodes --all --timeout=300s

Invoke-Kubectl apply -f "$root\manifests\10-namespace.yaml"
Invoke-Kubectl apply -f "$root\manifests\20-workloads.yaml"
Invoke-Kubectl wait --for=condition=available deployment --all -n calico-test --timeout=180s

Write-Host "Setup complete. Run .\test.ps1 next." -ForegroundColor Green
