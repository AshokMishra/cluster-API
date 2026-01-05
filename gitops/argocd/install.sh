#!/bin/bash
set -euo pipefail

#######################################################################
# ArgoCD Installation Script
# Installs ArgoCD in the management cluster
#######################################################################

NAMESPACE="${ARGOCD_NAMESPACE:-argocd}"
ARGOCD_VERSION="${ARGOCD_VERSION:-stable}"

echo "╔═══════════════════════════════════════════════════════════════╗"
echo "║              Installing ArgoCD for GitOps                      ║"
echo "╚═══════════════════════════════════════════════════════════════╝"

# Check prerequisites
check_prerequisites() {
    echo "▶ Checking prerequisites..."
    
    if ! command -v kubectl &> /dev/null; then
        echo "❌ kubectl is not installed"
        exit 1
    fi
    
    if ! kubectl cluster-info &> /dev/null; then
        echo "❌ Cannot connect to Kubernetes cluster"
        exit 1
    fi
    
    echo "✅ Prerequisites check passed"
}

# Create namespace
create_namespace() {
    echo "▶ Creating ArgoCD namespace..."
    kubectl apply -f namespace.yaml
    echo "✅ Namespace created"
}

# Install ArgoCD
install_argocd() {
    echo "▶ Installing ArgoCD (${ARGOCD_VERSION})..."
    
    kubectl apply -n "${NAMESPACE}" \
        -f "https://raw.githubusercontent.com/argoproj/argo-cd/${ARGOCD_VERSION}/manifests/install.yaml"
    
    echo "✅ ArgoCD installed"
}

# Apply custom configuration
apply_config() {
    echo "▶ Applying custom ArgoCD configuration..."
    kubectl apply -f install.yaml
    echo "✅ Configuration applied"
}

# Wait for ArgoCD to be ready
wait_for_argocd() {
    echo "▶ Waiting for ArgoCD to be ready..."
    
    kubectl wait --for=condition=available deployment/argocd-server \
        -n "${NAMESPACE}" --timeout=300s
    
    kubectl wait --for=condition=available deployment/argocd-repo-server \
        -n "${NAMESPACE}" --timeout=300s
    
    kubectl wait --for=condition=available deployment/argocd-redis \
        -n "${NAMESPACE}" --timeout=300s
    
    kubectl wait --for=condition=available deployment/argocd-dex-server \
        -n "${NAMESPACE}" --timeout=300s || true
    
    echo "✅ ArgoCD is ready"
}

# Get initial admin password
get_admin_password() {
    echo "▶ Retrieving admin password..."
    
    # Wait for secret to be created
    sleep 5
    
    ADMIN_PASSWORD=$(kubectl -n "${NAMESPACE}" get secret argocd-initial-admin-secret \
        -o jsonpath="{.data.password}" 2>/dev/null | base64 -d) || ADMIN_PASSWORD="(secret not found)"
    
    echo ""
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║                    ArgoCD Credentials                          ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
    echo ""
    echo "Username: admin"
    echo "Password: ${ADMIN_PASSWORD}"
    echo ""
    echo "⚠️  Please change this password after first login!"
    echo ""
}

# Install ArgoCD CLI
install_cli() {
    echo "▶ Installing ArgoCD CLI..."
    
    if command -v argocd &> /dev/null; then
        echo "✅ ArgoCD CLI already installed"
        return
    fi
    
    OS=$(uname -s | tr '[:upper:]' '[:lower:]')
    ARCH=$(uname -m)
    
    case "$ARCH" in
        x86_64) ARCH="amd64" ;;
        aarch64|arm64) ARCH="arm64" ;;
    esac
    
    curl -sSL -o argocd-"${OS}"-"${ARCH}" \
        "https://github.com/argoproj/argo-cd/releases/latest/download/argocd-${OS}-${ARCH}"
    
    chmod +x argocd-"${OS}"-"${ARCH}"
    sudo mv argocd-"${OS}"-"${ARCH}" /usr/local/bin/argocd
    
    echo "✅ ArgoCD CLI installed"
}

# Show status and access instructions
show_status() {
    echo ""
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║                    ArgoCD Status                               ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
    echo ""
    
    echo "Pods:"
    kubectl get pods -n "${NAMESPACE}"
    echo ""
    
    echo "Services:"
    kubectl get svc -n "${NAMESPACE}"
    echo ""
    
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║                    Access ArgoCD UI                            ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
    echo ""
    echo "Option 1 - Port Forward:"
    echo "  kubectl port-forward svc/argocd-server -n ${NAMESPACE} 8080:443"
    echo "  Then open: https://localhost:8080"
    echo ""
    echo "Option 2 - Ingress (if Traefik is installed):"
    echo "  Apply the ArgoCD ingress manifest"
    echo ""
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║  Next: Apply ArgoCD Applications from ./applications/          ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
}

# Main execution
main() {
    check_prerequisites
    create_namespace
    install_argocd
    apply_config
    wait_for_argocd
    get_admin_password
    install_cli
    show_status
}

main "$@"

