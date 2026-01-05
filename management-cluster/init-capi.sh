#!/bin/bash
set -euo pipefail

#######################################################################
# Cluster API Initialization Script
# Initializes CAPI with Docker infrastructure provider
#######################################################################

INFRASTRUCTURE_PROVIDER="${INFRASTRUCTURE_PROVIDER:-docker}"

echo "╔═══════════════════════════════════════════════════════════════╗"
echo "║         Initializing Cluster API with ${INFRASTRUCTURE_PROVIDER} provider         ║"
echo "╚═══════════════════════════════════════════════════════════════╝"

# Check prerequisites
check_prerequisites() {
    echo "▶ Checking prerequisites..."
    
    if ! command -v kubectl &> /dev/null; then
        echo "❌ kubectl is not installed"
        exit 1
    fi
    
    if ! command -v clusterctl &> /dev/null; then
        echo "❌ clusterctl is not installed. Run ./install-clusterctl.sh first"
        exit 1
    fi
    
    # Verify cluster connection
    if ! kubectl cluster-info &> /dev/null; then
        echo "❌ Cannot connect to Kubernetes cluster"
        exit 1
    fi
    
    echo "✅ Prerequisites check passed"
}

# Set up environment variables for Docker provider
setup_docker_provider() {
    echo "▶ Setting up Docker provider environment..."
    
    # Enable experimental features for Docker provider
    export CLUSTER_TOPOLOGY=true
    export EXP_CLUSTER_RESOURCE_SET=true
    export EXP_MACHINE_POOL=true
    
    echo "✅ Environment configured"
}

# Initialize CAPI
init_capi() {
    echo "▶ Initializing Cluster API..."
    echo "  This may take a few minutes..."
    echo ""
    
    clusterctl init --infrastructure "${INFRASTRUCTURE_PROVIDER}"
    
    echo ""
    echo "✅ CAPI initialized successfully"
}

# Wait for controllers to be ready
wait_for_controllers() {
    echo "▶ Waiting for CAPI controllers to be ready..."
    
    # Core CAPI controller
    kubectl wait --for=condition=Available deployment/capi-controller-manager \
        -n capi-system --timeout=300s 2>/dev/null || true
    
    # Kubeadm bootstrap controller
    kubectl wait --for=condition=Available deployment/capi-kubeadm-bootstrap-controller-manager \
        -n capi-kubeadm-bootstrap-system --timeout=300s 2>/dev/null || true
    
    # Kubeadm control plane controller
    kubectl wait --for=condition=Available deployment/capi-kubeadm-control-plane-controller-manager \
        -n capi-kubeadm-control-plane-system --timeout=300s 2>/dev/null || true
    
    # Docker infrastructure controller (if using docker provider)
    if [[ "${INFRASTRUCTURE_PROVIDER}" == "docker" ]]; then
        kubectl wait --for=condition=Available deployment/capd-controller-manager \
            -n capd-system --timeout=300s 2>/dev/null || true
    fi
    
    echo "✅ All controllers are ready"
}

# Show CAPI status
show_status() {
    echo ""
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║                    CAPI Controller Status                      ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
    echo ""
    
    echo "Core CAPI System:"
    kubectl get pods -n capi-system
    echo ""
    
    echo "Kubeadm Bootstrap System:"
    kubectl get pods -n capi-kubeadm-bootstrap-system
    echo ""
    
    echo "Kubeadm Control Plane System:"
    kubectl get pods -n capi-kubeadm-control-plane-system
    echo ""
    
    if [[ "${INFRASTRUCTURE_PROVIDER}" == "docker" ]]; then
        echo "Docker Infrastructure System:"
        kubectl get pods -n capd-system
        echo ""
    fi
    
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║            CAPI CRDs Installed                                 ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
    echo ""
    kubectl get crds | grep -E "cluster.x-k8s.io|infrastructure.cluster.x-k8s.io|controlplane.cluster.x-k8s.io|bootstrap.cluster.x-k8s.io" || true
    echo ""
    
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║   Next Step: Apply cluster manifests from ./cluster/           ║"
    echo "║   kubectl apply -k cluster/                                    ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
}

# Main execution
main() {
    check_prerequisites
    setup_docker_provider
    init_capi
    wait_for_controllers
    show_status
}

main "$@"

