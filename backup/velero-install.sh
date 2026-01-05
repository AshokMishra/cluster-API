#!/bin/bash
set -euo pipefail

#######################################################################
# Velero Installation Script
# Installs Velero for Kubernetes backup and disaster recovery
#######################################################################

VELERO_VERSION="${VELERO_VERSION:-v1.12.2}"
NAMESPACE="${VELERO_NAMESPACE:-velero}"
PROVIDER="${VELERO_PROVIDER:-aws}"  # aws, azure, gcp

echo "╔═══════════════════════════════════════════════════════════════╗"
echo "║              Installing Velero for Backup & DR                 ║"
echo "╚═══════════════════════════════════════════════════════════════╝"

# Check prerequisites
check_prerequisites() {
    echo "▶ Checking prerequisites..."
    
    if ! command -v kubectl &> /dev/null; then
        echo "❌ kubectl is not installed"
        exit 1
    fi
    
    echo "✅ Prerequisites check passed"
}

# Install Velero CLI
install_velero_cli() {
    echo "▶ Installing Velero CLI..."
    
    if command -v velero &> /dev/null; then
        echo "✅ Velero CLI already installed"
        velero version --client-only
        return
    fi
    
    OS=$(uname -s | tr '[:upper:]' '[:lower:]')
    ARCH=$(uname -m)
    
    case "$ARCH" in
        x86_64) ARCH="amd64" ;;
        aarch64|arm64) ARCH="arm64" ;;
    esac
    
    VELERO_URL="https://github.com/vmware-tanzu/velero/releases/download/${VELERO_VERSION}/velero-${VELERO_VERSION}-${OS}-${ARCH}.tar.gz"
    
    curl -L "${VELERO_URL}" -o /tmp/velero.tar.gz
    tar -xzf /tmp/velero.tar.gz -C /tmp
    sudo mv /tmp/velero-${VELERO_VERSION}-${OS}-${ARCH}/velero /usr/local/bin/
    rm -rf /tmp/velero*
    
    echo "✅ Velero CLI installed"
}

# Create namespace
create_namespace() {
    echo "▶ Creating Velero namespace..."
    
    kubectl create namespace "${NAMESPACE}" --dry-run=client -o yaml | kubectl apply -f -
    
    echo "✅ Namespace created"
}

# Show installation instructions
show_install_instructions() {
    echo ""
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║              Velero Installation Instructions                  ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
    echo ""
    
    case "${PROVIDER}" in
        aws)
            echo "For AWS S3:"
            echo ""
            echo "1. Create credentials file (credentials-velero):"
            echo "   [default]"
            echo "   aws_access_key_id=<AWS_ACCESS_KEY_ID>"
            echo "   aws_secret_access_key=<AWS_SECRET_ACCESS_KEY>"
            echo ""
            echo "2. Install Velero:"
            echo "   velero install \\"
            echo "     --provider aws \\"
            echo "     --plugins velero/velero-plugin-for-aws:v1.8.2 \\"
            echo "     --bucket <BUCKET_NAME> \\"
            echo "     --backup-location-config region=<AWS_REGION> \\"
            echo "     --snapshot-location-config region=<AWS_REGION> \\"
            echo "     --secret-file ./credentials-velero"
            ;;
        azure)
            echo "For Azure Blob Storage:"
            echo ""
            echo "1. Create credentials file:"
            echo "   AZURE_SUBSCRIPTION_ID=<...>"
            echo "   AZURE_TENANT_ID=<...>"
            echo "   AZURE_CLIENT_ID=<...>"
            echo "   AZURE_CLIENT_SECRET=<...>"
            echo "   AZURE_RESOURCE_GROUP=<...>"
            echo "   AZURE_CLOUD_NAME=AzurePublicCloud"
            echo ""
            echo "2. Install Velero:"
            echo "   velero install \\"
            echo "     --provider azure \\"
            echo "     --plugins velero/velero-plugin-for-microsoft-azure:v1.8.2 \\"
            echo "     --bucket <CONTAINER_NAME> \\"
            echo "     --secret-file ./credentials-velero \\"
            echo "     --backup-location-config resourceGroup=<STORAGE_RESOURCE_GROUP>,storageAccount=<STORAGE_ACCOUNT>"
            ;;
        gcp)
            echo "For Google Cloud Storage:"
            echo ""
            echo "1. Create service account key JSON file"
            echo ""
            echo "2. Install Velero:"
            echo "   velero install \\"
            echo "     --provider gcp \\"
            echo "     --plugins velero/velero-plugin-for-gcp:v1.8.2 \\"
            echo "     --bucket <BUCKET_NAME> \\"
            echo "     --secret-file ./credentials-velero"
            ;;
    esac
    echo ""
}

# Show usage examples
show_usage_examples() {
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║                    Velero Usage Examples                       ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
    echo ""
    echo "Create backup:"
    echo "  velero backup create ha-cluster-backup --include-cluster-resources"
    echo ""
    echo "Create backup with specific namespaces:"
    echo "  velero backup create ns-backup --include-namespaces default,kube-system"
    echo ""
    echo "Create scheduled backup (daily at midnight):"
    echo "  velero schedule create daily-backup --schedule=\"0 0 * * *\""
    echo ""
    echo "List backups:"
    echo "  velero backup get"
    echo ""
    echo "Describe backup:"
    echo "  velero backup describe ha-cluster-backup"
    echo ""
    echo "Restore from backup:"
    echo "  velero restore create --from-backup ha-cluster-backup"
    echo ""
    echo "Restore specific namespaces:"
    echo "  velero restore create --from-backup ha-cluster-backup --include-namespaces default"
    echo ""
    echo "Delete backup:"
    echo "  velero backup delete ha-cluster-backup"
    echo ""
}

# Main execution
main() {
    check_prerequisites
    install_velero_cli
    create_namespace
    show_install_instructions
    show_usage_examples
}

main "$@"

