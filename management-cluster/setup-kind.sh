#!/bin/bash
set -euo pipefail

#######################################################################
# Management Cluster Setup Script
# Creates a kind cluster configured for Cluster API
#######################################################################

CLUSTER_NAME="${CLUSTER_NAME:-capi-management}"
KIND_IMAGE="${KIND_IMAGE:-kindest/node:v1.29.0}"

echo "╔═══════════════════════════════════════════════════════════════╗"
echo "║        Setting up CAPI Management Cluster with kind           ║"
echo "╚═══════════════════════════════════════════════════════════════╝"

# Check prerequisites
check_prerequisites() {
    echo "▶ Checking prerequisites..."
    
    if ! command -v docker &> /dev/null; then
        echo "❌ Docker is not installed. Please install Docker first."
        exit 1
    fi
    
    if ! docker info &> /dev/null; then
        echo "❌ Docker daemon is not running. Please start Docker."
        exit 1
    fi
    
    if ! command -v kind &> /dev/null; then
        echo "⚠️  kind is not installed. Installing..."
        install_kind
    fi
    
    echo "✅ Prerequisites check passed"
}

# Install kind
install_kind() {
    echo "▶ Installing kind..."
    
    OS=$(uname -s | tr '[:upper:]' '[:lower:]')
    ARCH=$(uname -m)
    
    case "$ARCH" in
        x86_64) ARCH="amd64" ;;
        aarch64|arm64) ARCH="arm64" ;;
        *) echo "❌ Unsupported architecture: $ARCH"; exit 1 ;;
    esac
    
    curl -Lo ./kind "https://kind.sigs.k8s.io/dl/v0.20.0/kind-${OS}-${ARCH}"
    chmod +x ./kind
    sudo mv ./kind /usr/local/bin/kind
    
    echo "✅ kind installed successfully"
}

# Create kind configuration
create_kind_config() {
    echo "▶ Creating kind cluster configuration..."
    
    cat > /tmp/kind-config.yaml <<EOF
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: ${CLUSTER_NAME}
nodes:
  - role: control-plane
    image: ${KIND_IMAGE}
    extraMounts:
      - hostPath: /var/run/docker.sock
        containerPath: /var/run/docker.sock
    kubeadmConfigPatches:
      - |
        kind: InitConfiguration
        nodeRegistration:
          kubeletExtraArgs:
            node-labels: "ingress-ready=true"
    extraPortMappings:
      - containerPort: 80
        hostPort: 80
        protocol: TCP
      - containerPort: 443
        hostPort: 443
        protocol: TCP
      - containerPort: 30000
        hostPort: 30000
        protocol: TCP
      - containerPort: 30001
        hostPort: 30001
        protocol: TCP
networking:
  podSubnet: "10.244.0.0/16"
  serviceSubnet: "10.96.0.0/12"
EOF
    
    echo "✅ kind configuration created"
}

# Delete existing cluster if present
cleanup_existing() {
    if kind get clusters 2>/dev/null | grep -q "^${CLUSTER_NAME}$"; then
        echo "▶ Deleting existing cluster: ${CLUSTER_NAME}..."
        kind delete cluster --name "${CLUSTER_NAME}"
        echo "✅ Existing cluster deleted"
    fi
}

# Create the kind cluster
create_cluster() {
    echo "▶ Creating kind cluster: ${CLUSTER_NAME}..."
    
    kind create cluster --config /tmp/kind-config.yaml
    
    echo "✅ Kind cluster created successfully"
}

# Wait for cluster to be ready
wait_for_cluster() {
    echo "▶ Waiting for cluster to be ready..."
    
    kubectl wait --for=condition=Ready nodes --all --timeout=300s
    kubectl wait --for=condition=Available deployment/coredns -n kube-system --timeout=300s
    
    echo "✅ Cluster is ready"
}

# Display cluster info
show_cluster_info() {
    echo ""
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║                    Cluster Information                        ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
    echo ""
    echo "Cluster Name: ${CLUSTER_NAME}"
    echo "Kubeconfig:   $(kind get kubeconfig-path --name=${CLUSTER_NAME} 2>/dev/null || echo "~/.kube/config")"
    echo ""
    echo "Nodes:"
    kubectl get nodes -o wide
    echo ""
    echo "System Pods:"
    kubectl get pods -n kube-system
    echo ""
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║  Next Step: Run ./install-clusterctl.sh to install clusterctl ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
}

# Main execution
main() {
    check_prerequisites
    create_kind_config
    cleanup_existing
    create_cluster
    wait_for_cluster
    show_cluster_info
}

main "$@"

