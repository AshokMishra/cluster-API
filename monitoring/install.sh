#!/bin/bash
set -euo pipefail

#######################################################################
# Monitoring Stack Installation Script
# Installs Prometheus + Grafana using kube-prometheus-stack
#######################################################################

NAMESPACE="${MONITORING_NAMESPACE:-monitoring}"
RELEASE_NAME="${PROMETHEUS_RELEASE:-prometheus}"

echo "╔═══════════════════════════════════════════════════════════════╗"
echo "║          Installing Monitoring Stack (Prometheus + Grafana)    ║"
echo "╚═══════════════════════════════════════════════════════════════╝"

# Check prerequisites
check_prerequisites() {
    echo "▶ Checking prerequisites..."
    
    if ! command -v helm &> /dev/null; then
        echo "❌ Helm is not installed. Installing..."
        curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
    fi
    
    if ! command -v kubectl &> /dev/null; then
        echo "❌ kubectl is not installed"
        exit 1
    fi
    
    echo "✅ Prerequisites check passed"
}

# Add Helm repositories
add_repos() {
    echo "▶ Adding Helm repositories..."
    helm repo add prometheus-community https://prometheus-community.github.io/helm-charts || true
    helm repo add grafana https://grafana.github.io/helm-charts || true
    helm repo update
    echo "✅ Repositories added"
}

# Create namespace
create_namespace() {
    echo "▶ Creating namespace: ${NAMESPACE}..."
    kubectl apply -f namespace.yaml
    echo "✅ Namespace created"
}

# Install kube-prometheus-stack
install_prometheus_stack() {
    echo "▶ Installing kube-prometheus-stack..."
    
    helm upgrade --install "${RELEASE_NAME}" prometheus-community/kube-prometheus-stack \
        --namespace "${NAMESPACE}" \
        --values prometheus/values.yaml \
        --set grafana.adminPassword="$(openssl rand -base64 12)" \
        --wait \
        --timeout 10m
    
    echo "✅ Prometheus stack installed"
}

# Wait for components to be ready
wait_for_ready() {
    echo "▶ Waiting for monitoring components to be ready..."
    
    # Wait for Prometheus
    kubectl rollout status statefulset/"${RELEASE_NAME}"-prometheus-prometheus \
        -n "${NAMESPACE}" --timeout=300s 2>/dev/null || true
    
    # Wait for Alertmanager
    kubectl rollout status statefulset/"${RELEASE_NAME}"-prometheus-alertmanager \
        -n "${NAMESPACE}" --timeout=300s 2>/dev/null || true
    
    # Wait for Grafana
    kubectl rollout status deployment/"${RELEASE_NAME}"-grafana \
        -n "${NAMESPACE}" --timeout=300s 2>/dev/null || true
    
    echo "✅ All components are ready"
}

# Get Grafana credentials
get_credentials() {
    echo ""
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║                    Grafana Credentials                         ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
    echo ""
    
    GRAFANA_USER=$(kubectl get secret "${RELEASE_NAME}"-grafana \
        -n "${NAMESPACE}" -o jsonpath="{.data.admin-user}" | base64 -d)
    GRAFANA_PASSWORD=$(kubectl get secret "${RELEASE_NAME}"-grafana \
        -n "${NAMESPACE}" -o jsonpath="{.data.admin-password}" | base64 -d)
    
    echo "Username: ${GRAFANA_USER}"
    echo "Password: ${GRAFANA_PASSWORD}"
    echo ""
}

# Show status and access info
show_status() {
    echo ""
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║                    Monitoring Status                           ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
    echo ""
    
    echo "Pods:"
    kubectl get pods -n "${NAMESPACE}"
    echo ""
    
    echo "Services:"
    kubectl get svc -n "${NAMESPACE}"
    echo ""
    
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║                    Access Dashboards                           ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
    echo ""
    echo "Grafana:"
    echo "  kubectl port-forward svc/${RELEASE_NAME}-grafana 3000:80 -n ${NAMESPACE}"
    echo "  Open: http://localhost:3000"
    echo ""
    echo "Prometheus:"
    echo "  kubectl port-forward svc/${RELEASE_NAME}-prometheus-prometheus 9090:9090 -n ${NAMESPACE}"
    echo "  Open: http://localhost:9090"
    echo ""
    echo "Alertmanager:"
    echo "  kubectl port-forward svc/${RELEASE_NAME}-prometheus-alertmanager 9093:9093 -n ${NAMESPACE}"
    echo "  Open: http://localhost:9093"
    echo ""
}

# Main execution
main() {
    check_prerequisites
    add_repos
    create_namespace
    install_prometheus_stack
    wait_for_ready
    get_credentials
    show_status
}

main "$@"

