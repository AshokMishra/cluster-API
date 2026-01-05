#!/bin/bash
set -euo pipefail

#######################################################################
# etcd Backup Script
# Creates snapshots of etcd data for disaster recovery
#######################################################################

# Configuration
BACKUP_DIR="${BACKUP_DIR:-/var/backups/etcd}"
BACKUP_RETENTION_DAYS="${BACKUP_RETENTION_DAYS:-7}"
ETCD_ENDPOINTS="${ETCD_ENDPOINTS:-https://127.0.0.1:2379}"
ETCD_CACERT="${ETCD_CACERT:-/etc/kubernetes/pki/etcd/ca.crt}"
ETCD_CERT="${ETCD_CERT:-/etc/kubernetes/pki/etcd/server.crt}"
ETCD_KEY="${ETCD_KEY:-/etc/kubernetes/pki/etcd/server.key}"

# Generate backup filename with timestamp
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_FILE="${BACKUP_DIR}/etcd-snapshot-${TIMESTAMP}.db"

echo "╔═══════════════════════════════════════════════════════════════╗"
echo "║                    etcd Backup Script                          ║"
echo "╚═══════════════════════════════════════════════════════════════╝"

# Check prerequisites
check_prerequisites() {
    echo "▶ Checking prerequisites..."
    
    if ! command -v etcdctl &> /dev/null; then
        echo "❌ etcdctl is not installed"
        echo "  Install with: apt-get install etcd-client"
        exit 1
    fi
    
    # Check certificates exist
    for cert in "${ETCD_CACERT}" "${ETCD_CERT}" "${ETCD_KEY}"; do
        if [[ ! -f "${cert}" ]]; then
            echo "❌ Certificate not found: ${cert}"
            exit 1
        fi
    done
    
    echo "✅ Prerequisites check passed"
}

# Create backup directory
create_backup_dir() {
    echo "▶ Creating backup directory: ${BACKUP_DIR}..."
    mkdir -p "${BACKUP_DIR}"
    chmod 700 "${BACKUP_DIR}"
    echo "✅ Backup directory ready"
}

# Check etcd health
check_etcd_health() {
    echo "▶ Checking etcd cluster health..."
    
    ETCDCTL_API=3 etcdctl endpoint health \
        --endpoints="${ETCD_ENDPOINTS}" \
        --cacert="${ETCD_CACERT}" \
        --cert="${ETCD_CERT}" \
        --key="${ETCD_KEY}"
    
    echo "✅ etcd cluster is healthy"
}

# Create snapshot
create_snapshot() {
    echo "▶ Creating etcd snapshot: ${BACKUP_FILE}..."
    
    ETCDCTL_API=3 etcdctl snapshot save "${BACKUP_FILE}" \
        --endpoints="${ETCD_ENDPOINTS}" \
        --cacert="${ETCD_CACERT}" \
        --cert="${ETCD_CERT}" \
        --key="${ETCD_KEY}"
    
    # Verify snapshot
    echo "▶ Verifying snapshot..."
    ETCDCTL_API=3 etcdctl snapshot status "${BACKUP_FILE}" \
        --write-out=table
    
    # Get file size
    BACKUP_SIZE=$(du -h "${BACKUP_FILE}" | cut -f1)
    
    echo "✅ Snapshot created successfully"
    echo "   File: ${BACKUP_FILE}"
    echo "   Size: ${BACKUP_SIZE}"
}

# Compress snapshot
compress_snapshot() {
    echo "▶ Compressing snapshot..."
    
    gzip "${BACKUP_FILE}"
    BACKUP_FILE="${BACKUP_FILE}.gz"
    
    COMPRESSED_SIZE=$(du -h "${BACKUP_FILE}" | cut -f1)
    
    echo "✅ Snapshot compressed: ${COMPRESSED_SIZE}"
}

# Cleanup old backups
cleanup_old_backups() {
    echo "▶ Cleaning up backups older than ${BACKUP_RETENTION_DAYS} days..."
    
    find "${BACKUP_DIR}" -name "etcd-snapshot-*.db*" -type f -mtime +${BACKUP_RETENTION_DAYS} -delete
    
    echo "✅ Old backups cleaned up"
}

# Upload to remote storage (optional)
upload_to_remote() {
    # Uncomment and configure for S3 upload
    # echo "▶ Uploading to S3..."
    # aws s3 cp "${BACKUP_FILE}" "s3://your-bucket/etcd-backups/"
    # echo "✅ Uploaded to S3"
    
    # Or for Google Cloud Storage
    # gsutil cp "${BACKUP_FILE}" "gs://your-bucket/etcd-backups/"
    
    echo "ℹ️  Remote upload not configured"
}

# Show summary
show_summary() {
    echo ""
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║                    Backup Summary                              ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
    echo ""
    echo "Backup Location: ${BACKUP_FILE}"
    echo "Backup Time:     $(date)"
    echo ""
    echo "Existing backups:"
    ls -lh "${BACKUP_DIR}"/etcd-snapshot-*.db* 2>/dev/null || echo "  No backups found"
    echo ""
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║  To restore: See backup/etcd-restore.sh                       ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
}

# Main execution
main() {
    check_prerequisites
    create_backup_dir
    check_etcd_health
    create_snapshot
    compress_snapshot
    cleanup_old_backups
    upload_to_remote
    show_summary
}

main "$@"

