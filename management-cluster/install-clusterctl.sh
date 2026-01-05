#!/bin/bash
set -euo pipefail

#######################################################################
# clusterctl Installation Script
# Installs the Cluster API CLI tool
#######################################################################

CLUSTERCTL_VERSION="${CLUSTERCTL_VERSION:-v1.6.1}"

echo "╔═══════════════════════════════════════════════════════════════╗"
echo "║              Installing clusterctl ${CLUSTERCTL_VERSION}                     ║"
echo "╚═══════════════════════════════════════════════════════════════╝"

# Detect OS and architecture
detect_platform() {
    OS=$(uname -s | tr '[:upper:]' '[:lower:]')
    ARCH=$(uname -m)
    
    case "$ARCH" in
        x86_64) ARCH="amd64" ;;
        aarch64|arm64) ARCH="arm64" ;;
        *) echo "❌ Unsupported architecture: $ARCH"; exit 1 ;;
    esac
    
    echo "▶ Detected platform: ${OS}/${ARCH}"
}

# Download clusterctl
download_clusterctl() {
    echo "▶ Downloading clusterctl..."
    
    DOWNLOAD_URL="https://github.com/kubernetes-sigs/cluster-api/releases/download/${CLUSTERCTL_VERSION}/clusterctl-${OS}-${ARCH}"
    
    curl -L "${DOWNLOAD_URL}" -o clusterctl
    chmod +x clusterctl
    
    echo "✅ clusterctl downloaded"
}

# Install clusterctl
install_clusterctl() {
    echo "▶ Installing clusterctl to /usr/local/bin..."
    
    if [[ -w /usr/local/bin ]]; then
        mv clusterctl /usr/local/bin/clusterctl
    else
        sudo mv clusterctl /usr/local/bin/clusterctl
    fi
    
    echo "✅ clusterctl installed"
}

# Verify installation
verify_installation() {
    echo "▶ Verifying installation..."
    
    if command -v clusterctl &> /dev/null; then
        echo "✅ clusterctl installed successfully"
        echo ""
        clusterctl version
        echo ""
    else
        echo "❌ Installation verification failed"
        exit 1
    fi
}

# Show available providers
show_providers() {
    echo ""
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║                    Available Providers                        ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
    echo ""
    echo "Infrastructure Providers:"
    echo "  - docker     : For local development and testing"
    echo "  - aws        : Amazon Web Services"
    echo "  - azure      : Microsoft Azure"
    echo "  - gcp        : Google Cloud Platform"
    echo "  - vsphere    : VMware vSphere"
    echo "  - metal3     : Bare metal (Metal³)"
    echo "  - openstack  : OpenStack"
    echo ""
    echo "Bootstrap Providers:"
    echo "  - kubeadm    : Default Kubernetes bootstrap"
    echo ""
    echo "Control Plane Providers:"
    echo "  - kubeadm    : Default Kubernetes control plane"
    echo ""
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║     Next Step: Run ./init-capi.sh to initialize CAPI          ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
}

# Main execution
main() {
    detect_platform
    download_clusterctl
    install_clusterctl
    verify_installation
    show_providers
}

main "$@"

