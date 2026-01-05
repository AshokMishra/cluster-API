#!/bin/bash
set -euo pipefail

#######################################################################
# Control Plane Upgrade Script
# Performs a rolling upgrade of the control plane nodes
#######################################################################

NEW_VERSION="${1:-}"
CLUSTER_NAME="${CLUSTER_NAME:-ha-cluster}"
CONTROL_PLANE_NAME="${CONTROL_PLANE_NAME:-ha-cluster-control-plane}"

echo "╔═══════════════════════════════════════════════════════════════╗"
echo "║              Control Plane Upgrade Script                      ║"
echo "╚═══════════════════════════════════════════════════════════════╝"

# Show usage
usage() {
    echo ""
    echo "Usage: $0 <new-kubernetes-version>"
    echo ""
    echo "Example:"
    echo "  $0 v1.30.0"
    echo ""
    echo "This script performs a zero-downtime rolling upgrade of the"
    echo "control plane nodes by updating the KubeadmControlPlane resource."
    echo ""
    exit 1
}

# Validate arguments
if [[ -z "${NEW_VERSION}" ]]; then
    echo "❌ Error: Kubernetes version not specified"
    usage
fi

# Validate version format
if [[ ! "${NEW_VERSION}" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "❌ Error: Invalid version format. Expected: v1.xx.x"
    exit 1
fi

# Check prerequisites
check_prerequisites() {
    echo "▶ Checking prerequisites..."
    
    if ! command -v kubectl &> /dev/null; then
        echo "❌ kubectl is not installed"
        exit 1
    fi
    
    if ! kubectl get kubeadmcontrolplane "${CONTROL_PLANE_NAME}" &> /dev/null; then
        echo "❌ KubeadmControlPlane '${CONTROL_PLANE_NAME}' not found"
        exit 1
    fi
    
    echo "✅ Prerequisites check passed"
}

# Show current state
show_current_state() {
    echo ""
    echo "▶ Current control plane state:"
    
    CURRENT_VERSION=$(kubectl get kubeadmcontrolplane "${CONTROL_PLANE_NAME}" \
        -o jsonpath='{.spec.version}')
    REPLICAS=$(kubectl get kubeadmcontrolplane "${CONTROL_PLANE_NAME}" \
        -o jsonpath='{.spec.replicas}')
    READY_REPLICAS=$(kubectl get kubeadmcontrolplane "${CONTROL_PLANE_NAME}" \
        -o jsonpath='{.status.readyReplicas}')
    
    echo "  Cluster:        ${CLUSTER_NAME}"
    echo "  Control Plane:  ${CONTROL_PLANE_NAME}"
    echo "  Current Version: ${CURRENT_VERSION}"
    echo "  Target Version:  ${NEW_VERSION}"
    echo "  Replicas:        ${READY_REPLICAS}/${REPLICAS} ready"
    echo ""
    
    echo "Control plane machines:"
    kubectl get machines -l cluster.x-k8s.io/control-plane=true -o wide
    echo ""
    
    # Confirm upgrade
    if [[ "${CURRENT_VERSION}" == "${NEW_VERSION}" ]]; then
        echo "⚠️  Cluster is already at version ${NEW_VERSION}"
        exit 0
    fi
    
    echo "⚠️  This will perform a rolling upgrade of all control plane nodes."
    echo "   The upgrade will proceed one node at a time to ensure availability."
    echo ""
    read -p "Continue with upgrade? (yes/no): " confirm
    if [[ "${confirm}" != "yes" ]]; then
        echo "Upgrade cancelled."
        exit 0
    fi
}

# Create pre-upgrade backup
create_backup() {
    echo ""
    echo "▶ Creating pre-upgrade backup..."
    
    # etcd backup (if running on control plane node)
    # This is a placeholder - actual backup depends on cluster access
    echo "  ⚠️  Ensure etcd backup is taken before proceeding"
    echo "  Run: bash backup/etcd-backup.sh on a control plane node"
    echo ""
}

# Perform the upgrade
perform_upgrade() {
    echo "▶ Starting control plane upgrade to ${NEW_VERSION}..."
    
    # Patch the KubeadmControlPlane
    kubectl patch kubeadmcontrolplane "${CONTROL_PLANE_NAME}" \
        --type=merge \
        -p "{\"spec\":{\"version\":\"${NEW_VERSION}\"}}"
    
    echo "✅ Upgrade initiated"
}

# Monitor upgrade progress
monitor_upgrade() {
    echo ""
    echo "▶ Monitoring upgrade progress..."
    echo "  Press Ctrl+C to stop monitoring (upgrade will continue)"
    echo ""
    
    while true; do
        # Get current status
        STATUS=$(kubectl get kubeadmcontrolplane "${CONTROL_PLANE_NAME}" -o json)
        
        REPLICAS=$(echo "${STATUS}" | jq -r '.spec.replicas')
        READY=$(echo "${STATUS}" | jq -r '.status.readyReplicas // 0')
        UPDATED=$(echo "${STATUS}" | jq -r '.status.updatedReplicas // 0')
        VERSION=$(echo "${STATUS}" | jq -r '.spec.version')
        
        echo "[$(date +%H:%M:%S)] Replicas: ${READY}/${REPLICAS} ready, ${UPDATED} updated to ${VERSION}"
        
        # List machines with their versions
        kubectl get machines -l cluster.x-k8s.io/control-plane=true \
            --no-headers \
            -o custom-columns='NAME:.metadata.name,VERSION:.spec.version,PHASE:.status.phase,READY:.status.conditions[?(@.type=="Ready")].status' \
            2>/dev/null || true
        
        # Check if upgrade is complete
        if [[ "${READY}" == "${REPLICAS}" ]] && [[ "${UPDATED}" == "${REPLICAS}" ]]; then
            echo ""
            echo "✅ Upgrade complete!"
            break
        fi
        
        echo ""
        sleep 30
    done
}

# Verify upgrade
verify_upgrade() {
    echo ""
    echo "▶ Verifying upgrade..."
    
    # Check control plane status
    echo "Control plane status:"
    kubectl get kubeadmcontrolplane "${CONTROL_PLANE_NAME}"
    echo ""
    
    # Check machine status
    echo "Machine status:"
    kubectl get machines -l cluster.x-k8s.io/control-plane=true
    echo ""
    
    # Check node versions in workload cluster
    echo "Verifying node versions in workload cluster..."
    WORKLOAD_KUBECONFIG="./ha-cluster.kubeconfig"
    if [[ -f "${WORKLOAD_KUBECONFIG}" ]]; then
        KUBECONFIG="${WORKLOAD_KUBECONFIG}" kubectl get nodes -o wide
    else
        echo "  ⚠️  Workload cluster kubeconfig not found"
        echo "  Run: clusterctl get kubeconfig ${CLUSTER_NAME} > ${WORKLOAD_KUBECONFIG}"
    fi
    
    echo ""
    echo "✅ Control plane upgrade verification complete"
}

# Main execution
main() {
    check_prerequisites
    show_current_state
    create_backup
    perform_upgrade
    monitor_upgrade
    verify_upgrade
    
    echo ""
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║          Control Plane Upgrade Complete! 🎉                    ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
    echo ""
    echo "Next steps:"
    echo "  1. Verify API server is responding"
    echo "  2. Check all pods are running in kube-system namespace"
    echo "  3. Run worker node upgrade: ./upgrade-workers.sh ${NEW_VERSION}"
    echo ""
}

main "$@"

