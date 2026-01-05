#!/bin/bash
set -euo pipefail

#######################################################################
# etcd Restore Script
# Restores etcd from a snapshot for disaster recovery
#######################################################################

# Configuration
SNAPSHOT_FILE="${1:-}"
ETCD_DATA_DIR="${ETCD_DATA_DIR:-/var/lib/etcd}"
ETCD_NAME="${ETCD_NAME:-default}"
INITIAL_CLUSTER="${INITIAL_CLUSTER:-default=https://127.0.0.1:2380}"
INITIAL_ADVERTISE_PEER_URLS="${INITIAL_ADVERTISE_PEER_URLS:-https://127.0.0.1:2380}"
SKIP_HASH_CHECK="${SKIP_HASH_CHECK:-false}"

echo "╔═══════════════════════════════════════════════════════════════╗"
echo "║                    etcd Restore Script                         ║"
echo "╚═══════════════════════════════════════════════════════════════╝"

# Show usage
usage() {
    echo ""
    echo "Usage: $0 <snapshot-file>"
    echo ""
    echo "Example:"
    echo "  $0 /var/backups/etcd/etcd-snapshot-20240101_120000.db.gz"
    echo ""
    echo "Environment variables:"
    echo "  ETCD_DATA_DIR               - etcd data directory (default: /var/lib/etcd)"
    echo "  ETCD_NAME                   - etcd member name (default: default)"
    echo "  INITIAL_CLUSTER             - Initial cluster config"
    echo "  INITIAL_ADVERTISE_PEER_URLS - Peer advertise URLs"
    echo "  SKIP_HASH_CHECK             - Skip hash verification (default: false)"
    echo ""
    exit 1
}

# Check arguments
if [[ -z "${SNAPSHOT_FILE}" ]]; then
    echo "❌ Error: Snapshot file not specified"
    usage
fi

# Check prerequisites
check_prerequisites() {
    echo "▶ Checking prerequisites..."
    
    if ! command -v etcdctl &> /dev/null; then
        echo "❌ etcdctl is not installed"
        exit 1
    fi
    
    if [[ ! -f "${SNAPSHOT_FILE}" ]]; then
        echo "❌ Snapshot file not found: ${SNAPSHOT_FILE}"
        exit 1
    fi
    
    echo "✅ Prerequisites check passed"
}

# Decompress if needed
decompress_snapshot() {
    if [[ "${SNAPSHOT_FILE}" == *.gz ]]; then
        echo "▶ Decompressing snapshot..."
        DECOMPRESSED_FILE="${SNAPSHOT_FILE%.gz}"
        gunzip -c "${SNAPSHOT_FILE}" > "${DECOMPRESSED_FILE}"
        SNAPSHOT_FILE="${DECOMPRESSED_FILE}"
        echo "✅ Snapshot decompressed"
    fi
}

# Verify snapshot
verify_snapshot() {
    echo "▶ Verifying snapshot integrity..."
    
    ETCDCTL_API=3 etcdctl snapshot status "${SNAPSHOT_FILE}" \
        --write-out=table
    
    echo "✅ Snapshot verified"
}

# Stop etcd
stop_etcd() {
    echo "▶ Stopping etcd service..."
    
    # Stop static pod by moving manifest
    if [[ -f /etc/kubernetes/manifests/etcd.yaml ]]; then
        mv /etc/kubernetes/manifests/etcd.yaml /tmp/etcd.yaml.bak
        echo "  Moved etcd manifest to /tmp/etcd.yaml.bak"
    fi
    
    # Wait for etcd to stop
    sleep 10
    
    # Alternatively, stop systemd service
    # systemctl stop etcd || true
    
    echo "✅ etcd stopped"
}

# Backup existing data
backup_existing_data() {
    echo "▶ Backing up existing etcd data..."
    
    if [[ -d "${ETCD_DATA_DIR}" ]]; then
        BACKUP_TIMESTAMP=$(date +%Y%m%d_%H%M%S)
        mv "${ETCD_DATA_DIR}" "${ETCD_DATA_DIR}.bak.${BACKUP_TIMESTAMP}"
        echo "  Moved existing data to ${ETCD_DATA_DIR}.bak.${BACKUP_TIMESTAMP}"
    fi
    
    echo "✅ Existing data backed up"
}

# Restore snapshot
restore_snapshot() {
    echo "▶ Restoring etcd from snapshot..."
    
    RESTORE_ARGS=(
        "--data-dir=${ETCD_DATA_DIR}"
        "--name=${ETCD_NAME}"
        "--initial-cluster=${INITIAL_CLUSTER}"
        "--initial-advertise-peer-urls=${INITIAL_ADVERTISE_PEER_URLS}"
    )
    
    if [[ "${SKIP_HASH_CHECK}" == "true" ]]; then
        RESTORE_ARGS+=("--skip-hash-check")
    fi
    
    ETCDCTL_API=3 etcdctl snapshot restore "${SNAPSHOT_FILE}" "${RESTORE_ARGS[@]}"
    
    echo "✅ Snapshot restored"
}

# Fix permissions
fix_permissions() {
    echo "▶ Fixing data directory permissions..."
    
    chown -R etcd:etcd "${ETCD_DATA_DIR}" 2>/dev/null || true
    chmod 700 "${ETCD_DATA_DIR}"
    
    echo "✅ Permissions fixed"
}

# Start etcd
start_etcd() {
    echo "▶ Starting etcd service..."
    
    # Restore static pod manifest
    if [[ -f /tmp/etcd.yaml.bak ]]; then
        mv /tmp/etcd.yaml.bak /etc/kubernetes/manifests/etcd.yaml
        echo "  Restored etcd manifest"
    fi
    
    # Wait for etcd to start
    echo "  Waiting for etcd to start..."
    sleep 30
    
    # Alternatively, start systemd service
    # systemctl start etcd
    
    echo "✅ etcd started"
}

# Verify restoration
verify_restoration() {
    echo "▶ Verifying etcd restoration..."
    
    # Wait for etcd to be fully ready
    for i in {1..30}; do
        if ETCDCTL_API=3 etcdctl endpoint health \
            --endpoints=https://127.0.0.1:2379 \
            --cacert=/etc/kubernetes/pki/etcd/ca.crt \
            --cert=/etc/kubernetes/pki/etcd/server.crt \
            --key=/etc/kubernetes/pki/etcd/server.key 2>/dev/null; then
            echo "✅ etcd is healthy"
            return 0
        fi
        echo "  Waiting for etcd... (${i}/30)"
        sleep 5
    done
    
    echo "⚠️  etcd health check timed out. Please verify manually."
}

# Show summary
show_summary() {
    echo ""
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║                    Restore Complete                            ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
    echo ""
    echo "Snapshot:     ${SNAPSHOT_FILE}"
    echo "Data Dir:     ${ETCD_DATA_DIR}"
    echo "Restore Time: $(date)"
    echo ""
    echo "Next steps:"
    echo "  1. Verify Kubernetes API server is responding"
    echo "  2. Check all pods are running: kubectl get pods -A"
    echo "  3. Verify cluster nodes: kubectl get nodes"
    echo ""
}

# Main execution
main() {
    check_prerequisites
    decompress_snapshot
    verify_snapshot
    
    echo ""
    echo "⚠️  WARNING: This will restore etcd from a snapshot."
    echo "   All data after the snapshot will be LOST."
    echo ""
    read -p "Continue? (yes/no): " confirm
    if [[ "${confirm}" != "yes" ]]; then
        echo "Restore cancelled."
        exit 0
    fi
    
    stop_etcd
    backup_existing_data
    restore_snapshot
    fix_permissions
    start_etcd
    verify_restoration
    show_summary
}

main "$@"

