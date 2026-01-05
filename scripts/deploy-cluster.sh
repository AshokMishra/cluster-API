#!/bin/bash
set -euo pipefail

#######################################################################
# Full Cluster Deployment Script
# Deploys the complete HA Kubernetes cluster with all components
#######################################################################

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "${SCRIPT_DIR}")"

echo "╔═══════════════════════════════════════════════════════════════╗"
echo "║       Deploying HA Kubernetes Cluster with Cluster API        ║"
echo "╚═══════════════════════════════════════════════════════════════╝"
echo ""
echo "Project Directory: ${PROJECT_DIR}"
echo ""

# Change to project directory
cd "${PROJECT_DIR}"

# Step tracking
STEP=0
total_steps=8

next_step() {
    STEP=$((STEP + 1))
    echo ""
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "  Step ${STEP}/${total_steps}: $1"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo ""
}

# Step 1: Setup Management Cluster
next_step "Setting up management cluster"
bash management-cluster/setup-kind.sh

# Step 2: Install clusterctl
next_step "Installing clusterctl CLI"
bash management-cluster/install-clusterctl.sh

# Step 3: Initialize CAPI
next_step "Initializing Cluster API"
bash management-cluster/init-capi.sh

# Step 4: Deploy HA Cluster
next_step "Deploying HA workload cluster"
echo "Applying cluster manifests..."
kubectl apply -k cluster/

echo "Waiting for cluster to be provisioned..."
kubectl wait --for=condition=Ready cluster/ha-cluster --timeout=600s

echo "Cluster status:"
kubectl get cluster,machines,machinedeployment

# Step 5: Get workload cluster kubeconfig
next_step "Configuring workload cluster access"
echo "Retrieving workload cluster kubeconfig..."
clusterctl get kubeconfig ha-cluster > "${PROJECT_DIR}/ha-cluster.kubeconfig"
chmod 600 "${PROJECT_DIR}/ha-cluster.kubeconfig"

export KUBECONFIG="${PROJECT_DIR}/ha-cluster.kubeconfig"
echo "Kubeconfig saved to: ${PROJECT_DIR}/ha-cluster.kubeconfig"

echo "Waiting for workload cluster nodes to be ready..."
for i in {1..60}; do
    if kubectl get nodes 2>/dev/null | grep -q "Ready"; then
        break
    fi
    echo "  Waiting for nodes... (${i}/60)"
    sleep 10
done

kubectl get nodes

# Step 6: Install Calico CNI
next_step "Installing Calico CNI"
echo "Applying Calico manifests..."
kubectl apply -f networking/calico/calico.yaml

echo "Waiting for Calico to be ready..."
kubectl rollout status daemonset/calico-node -n kube-system --timeout=300s || true

echo "Calico pods:"
kubectl get pods -n kube-system -l k8s-app=calico-node

# Step 7: Install Traefik Ingress
next_step "Installing Traefik Ingress Controller"
cd networking/traefik
bash install.sh
cd "${PROJECT_DIR}"

# Step 8: Install ArgoCD (on management cluster)
next_step "Setting up ArgoCD for GitOps"
export KUBECONFIG=~/.kube/config  # Switch back to management cluster
cd gitops/argocd
bash install.sh
cd "${PROJECT_DIR}"

echo ""
echo "╔═══════════════════════════════════════════════════════════════╗"
echo "║               Deployment Complete! 🎉                          ║"
echo "╚═══════════════════════════════════════════════════════════════╝"
echo ""
echo "Summary:"
echo "  ✅ Management cluster: Ready"
echo "  ✅ Cluster API: Initialized"
echo "  ✅ HA Cluster: Provisioned"
echo "  ✅ Calico CNI: Installed"
echo "  ✅ Traefik Ingress: Installed"
echo "  ✅ ArgoCD: Installed"
echo ""
echo "Kubeconfig files:"
echo "  Management cluster: ~/.kube/config"
echo "  Workload cluster:   ${PROJECT_DIR}/ha-cluster.kubeconfig"
echo ""
echo "Next steps:"
echo "  1. Configure ArgoCD applications: kubectl apply -f gitops/applications/"
echo "  2. Install monitoring: bash monitoring/install.sh"
echo "  3. Configure backups: bash backup/velero-install.sh"
echo ""
echo "Access ArgoCD:"
echo "  kubectl port-forward svc/argocd-server -n argocd 8080:443"
echo "  Open: https://localhost:8080"
echo ""

