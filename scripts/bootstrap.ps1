
$ErrorActionPreference = "Stop"

$ClusterName = "network-lab"
$CalicoVersion = "v3.33.1"

$ConfigFile = Join-Path $PSScriptRoot "../config/kind-config.yaml"
$ConfigFile = (Resolve-Path $ConfigFile).Path

$CalicoManifest = "https://raw.githubusercontent.com/projectcalico/calico/$CalicoVersion/manifests/calico.yaml"

function Invoke-Checked {
    param([string]$Command, [string[]]$Arguments)

    & $Command @Arguments

    if ($LASTEXITCODE -ne 0) {
        throw "$Command failed with exit code $LASTEXITCODE"
    }
}

# 1. Check prerequisites
foreach ($tool in @("docker", "kind", "kubectl")) {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
        throw "Missing prerequisite: $tool"
    }
}

docker info *> $null
if ($LASTEXITCODE -ne 0) {
    throw "Docker is not running."
}

Write-Host "`n[1/4] Checking KIND cluster..."

# 2. Create cluster if it does not exist
$clusters = @(kind get clusters)

if ($clusters -notcontains $ClusterName) {
    Write-Host "Creating cluster: $ClusterName"

    Invoke-Checked "kind" @(
        "create", "cluster",
        "--name", $ClusterName,
        "--config", $ConfigFile
    )
}
else {
    Write-Host "Cluster already exists. Skipping creation."
}

# 3. Select the correct Kubernetes context
$Context = "kind-$ClusterName"

Invoke-Checked "kubectl" @(
    "config", "use-context", $Context
)

Write-Host "`n[2/4] Checking Calico installation..."

# 4. Install Calico only if missing
$calico = kubectl get daemonset calico-node `
    -n kube-system `
    --ignore-not-found `
    -o name

if ($LASTEXITCODE -ne 0) {
    throw "Unable to check Calico installation."
}

if (-not $calico) {
    Write-Host "Installing Calico $CalicoVersion..."

    Invoke-Checked "kubectl" @(
        "apply", "-f", $CalicoManifest
    )
}
else {
    Write-Host "Calico already installed. Skipping installation."
}

Write-Host "`n[3/4] Waiting for Calico..."

Invoke-Checked "kubectl" @(
    "rollout", "status",
    "daemonset/calico-node",
    "-n", "kube-system",
    "--timeout=180s"
)

Write-Host "`n[4/4] Waiting for Kubernetes nodes..."

Invoke-Checked "kubectl" @(
    "wait", "--for=condition=Ready",
    "nodes", "--all",
    "--timeout=180s"
)

Write-Host "`nInfrastructure bootstrap completed!"

kubectl get nodes -o wide
kubectl get pods -n kube-system -l k8s-app=calico-node
