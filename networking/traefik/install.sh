#!/bin/bash
set -euo pipefail

#######################################################################
# Traefik Installation Script
# Installs Traefik ingress controller using Helm
#######################################################################

NAMESPACE="${TRAEFIK_NAMESPACE:-traefik-system}"
RELEASE_NAME="${TRAEFIK_RELEASE:-traefik}"
VALUES_FILE="${VALUES_FILE:-values.yaml}"

echo "╔═══════════════════════════════════════════════════════════════╗"
echo "║              Installing Traefik Ingress Controller             ║"
echo "╚═══════════════════════════════════════════════════════════════╝"

# Check prerequisites
check_prerequisites() {
    echo "▶ Checking prerequisites..."
    
    if ! command -v helm &> /dev/null; then
        echo "❌ Helm is not installed. Installing..."
        install_helm
    fi
    
    if ! command -v kubectl &> /dev/null; then
        echo "❌ kubectl is not installed"
        exit 1
    fi
    
    echo "✅ Prerequisites check passed"
}

# Install Helm
install_helm() {
    echo "▶ Installing Helm..."
    curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
    echo "✅ Helm installed"
}

# Add Traefik Helm repository
add_repo() {
    echo "▶ Adding Traefik Helm repository..."
    helm repo add traefik https://helm.traefik.io/traefik || true
    helm repo update
    echo "✅ Repository added"
}

# Create namespace
create_namespace() {
    echo "▶ Creating namespace: ${NAMESPACE}..."
    kubectl apply -f namespace.yaml
    echo "✅ Namespace created"
}

# Install Traefik
install_traefik() {
    echo "▶ Installing Traefik..."
    
    helm upgrade --install "${RELEASE_NAME}" traefik/traefik \
        --namespace "${NAMESPACE}" \
        --values "${VALUES_FILE}" \
        --wait \
        --timeout 5m
    
    echo "✅ Traefik installed successfully"
}

# Wait for Traefik to be ready
wait_for_traefik() {
    echo "▶ Waiting for Traefik to be ready..."
    kubectl rollout status deployment/"${RELEASE_NAME}" -n "${NAMESPACE}" --timeout=300s
    echo "✅ Traefik is ready"
}

# Show Traefik status
show_status() {
    echo ""
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║                    Traefik Status                              ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
    echo ""
    
    echo "Pods:"
    kubectl get pods -n "${NAMESPACE}" -l app.kubernetes.io/name=traefik
    echo ""
    
    echo "Services:"
    kubectl get svc -n "${NAMESPACE}"
    echo ""
    
    echo "IngressClass:"
    kubectl get ingressclass
    echo ""
    
    TRAEFIK_IP=$(kubectl get svc "${RELEASE_NAME}" -n "${NAMESPACE}" -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || echo "pending")
    echo "Load Balancer IP: ${TRAEFIK_IP}"
    echo ""
    
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║  Traefik Dashboard: kubectl port-forward -n ${NAMESPACE}      ║"
    echo "║                     svc/${RELEASE_NAME} 9000:9000              ║"
    echo "║  Then open: http://localhost:9000/dashboard/                  ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
}

# Main execution
main() {
    check_prerequisites
    add_repo
    create_namespace
    install_traefik
    wait_for_traefik
    show_status
}

main "$@"

