#!/bin/bash
set -euo pipefail

#######################################################################
# Worker Nodes Upgrade Script
# Performs a rolling upgrade of worker nodes via MachineDeployment
#######################################################################

NEW_VERSION="${1:-}"
CLUSTER_NAME="${CLUSTER_NAME:-ha-cluster}"
MACHINE_DEPLOYMENT="${MACHINE_DEPLOYMENT:-ha-cluster-workers}"

echo "╔═══════════════════════════════════════════════════════════════╗"
echo "║              Worker Nodes Upgrade Script                       ║"
echo "╚═══════════════════════════════════════════════════════════════╝"

# Show usage
usage() {
    echo ""
    echo "Usage: $0 <new-kubernetes-version>"
    echo ""
    echo "Example:"
    echo "  $0 v1.30.0"
    echo ""
    echo "This script performs a zero-downtime rolling upgrade of worker"
    echo "nodes by updating the MachineDeployment resource."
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
    
    if ! kubectl get machinedeployment "${MACHINE_DEPLOYMENT}" &> /dev/null; then
        echo "❌ MachineDeployment '${MACHINE_DEPLOYMENT}' not found"
        exit 1
    fi
    
    echo "✅ Prerequisites check passed"
}

# Show current state
show_current_state() {
    echo ""
    echo "▶ Current worker nodes state:"
    
    CURRENT_VERSION=$(kubectl get machinedeployment "${MACHINE_DEPLOYMENT}" \
        -o jsonpath='{.spec.template.spec.version}')
    REPLICAS=$(kubectl get machinedeployment "${MACHINE_DEPLOYMENT}" \
        -o jsonpath='{.spec.replicas}')
    READY_REPLICAS=$(kubectl get machinedeployment "${MACHINE_DEPLOYMENT}" \
        -o jsonpath='{.status.readyReplicas}')
    UPDATED_REPLICAS=$(kubectl get machinedeployment "${MACHINE_DEPLOYMENT}" \
        -o jsonpath='{.status.updatedReplicas}')
    
    echo "  Cluster:           ${CLUSTER_NAME}"
    echo "  MachineDeployment: ${MACHINE_DEPLOYMENT}"
    echo "  Current Version:   ${CURRENT_VERSION}"
    echo "  Target Version:    ${NEW_VERSION}"
    echo "  Replicas:          ${READY_REPLICAS}/${REPLICAS} ready"
    echo "  Updated:           ${UPDATED_REPLICAS} at current version"
    echo ""
    
    echo "Worker machines:"
    kubectl get machines -l cluster.x-k8s.io/deployment-name="${MACHINE_DEPLOYMENT}" -o wide
    echo ""
    
    # Confirm upgrade
    if [[ "${CURRENT_VERSION}" == "${NEW_VERSION}" ]]; then
        echo "⚠️  Workers are already at version ${NEW_VERSION}"
        exit 0
    fi
    
    echo "⚠️  This will perform a rolling upgrade of all worker nodes."
    echo "   Strategy: maxUnavailable=0, maxSurge=1"
    echo "   Each node will be drained before replacement."
    echo ""
    read -p "Continue with upgrade? (yes/no): " confirm
    if [[ "${confirm}" != "yes" ]]; then
        echo "Upgrade cancelled."
        exit 0
    fi
}

# Verify workloads can tolerate disruption
verify_workloads() {
    echo ""
    echo "▶ Verifying workload disruption tolerance..."
    
    WORKLOAD_KUBECONFIG="./ha-cluster.kubeconfig"
    
    if [[ -f "${WORKLOAD_KUBECONFIG}" ]]; then
        echo "Checking PodDisruptionBudgets:"
        KUBECONFIG="${WORKLOAD_KUBECONFIG}" kubectl get pdb --all-namespaces 2>/dev/null || echo "  No PDBs found"
        echo ""
        
        echo "Deployments with single replica (risk of downtime):"
        KUBECONFIG="${WORKLOAD_KUBECONFIG}" kubectl get deployments --all-namespaces \
            -o json 2>/dev/null | \
            jq -r '.items[] | select(.spec.replicas == 1) | "\(.metadata.namespace)/\(.metadata.name)"' || true
        echo ""
    else
        echo "  ⚠️  Workload cluster kubeconfig not found"
    fi
}

# Perform the upgrade
perform_upgrade() {
    echo "▶ Starting worker nodes upgrade to ${NEW_VERSION}..."
    
    # Patch the MachineDeployment
    kubectl patch machinedeployment "${MACHINE_DEPLOYMENT}" \
        --type=merge \
        -p "{\"spec\":{\"template\":{\"spec\":{\"version\":\"${NEW_VERSION}\"}}}}"
    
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
        STATUS=$(kubectl get machinedeployment "${MACHINE_DEPLOYMENT}" -o json)
        
        REPLICAS=$(echo "${STATUS}" | jq -r '.spec.replicas')
        READY=$(echo "${STATUS}" | jq -r '.status.readyReplicas // 0')
        UPDATED=$(echo "${STATUS}" | jq -r '.status.updatedReplicas // 0')
        AVAILABLE=$(echo "${STATUS}" | jq -r '.status.availableReplicas // 0')
        
        echo "[$(date +%H:%M:%S)] Replicas: ${READY}/${REPLICAS} ready, ${UPDATED} updated, ${AVAILABLE} available"
        
        # List machines with their versions
        echo "Machines:"
        kubectl get machines -l cluster.x-k8s.io/deployment-name="${MACHINE_DEPLOYMENT}" \
            --no-headers \
            -o custom-columns='NAME:.metadata.name,VERSION:.spec.version,PHASE:.status.phase,AGE:.metadata.creationTimestamp' \
            2>/dev/null | head -10 || true
        
        # Check if upgrade is complete
        if [[ "${READY}" == "${REPLICAS}" ]] && [[ "${UPDATED}" == "${REPLICAS}" ]] && [[ "${AVAILABLE}" == "${REPLICAS}" ]]; then
            echo ""
            echo "✅ Upgrade complete!"
            break
        fi
        
        echo ""
        sleep 30
    done
}

# Verify workload health after upgrade
verify_workloads_health() {
    echo ""
    echo "▶ Verifying workload health after upgrade..."
    
    WORKLOAD_KUBECONFIG="./ha-cluster.kubeconfig"
    
    if [[ -f "${WORKLOAD_KUBECONFIG}" ]]; then
        echo "Node status:"
        KUBECONFIG="${WORKLOAD_KUBECONFIG}" kubectl get nodes -o wide
        echo ""
        
        echo "Pod status (non-Running pods):"
        KUBECONFIG="${WORKLOAD_KUBECONFIG}" kubectl get pods --all-namespaces \
            --field-selector=status.phase!=Running,status.phase!=Succeeded 2>/dev/null || echo "  All pods are healthy"
        echo ""
    fi
}

# Main execution
main() {
    check_prerequisites
    show_current_state
    verify_workloads
    perform_upgrade
    monitor_upgrade
    verify_workloads_health
    
    echo ""
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║          Worker Nodes Upgrade Complete! 🎉                     ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
    echo ""
    echo "Summary:"
    kubectl get machinedeployment "${MACHINE_DEPLOYMENT}"
    echo ""
    echo "Next steps:"
    echo "  1. Verify all workloads are running correctly"
    echo "  2. Check application health endpoints"
    echo "  3. Review monitoring dashboards for any anomalies"
    echo ""
}

main "$@"

