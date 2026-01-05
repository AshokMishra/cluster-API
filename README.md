# Highly Available Kubernetes Cluster with Cluster API (CAPI)

This repository contains all manifests and scripts to deploy a production-ready, highly available Kubernetes cluster using Cluster API with GitOps workflow.

## 🏗️ Architecture Overview

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                           MANAGEMENT CLUSTER                                 │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐        │
│  │ Core CAPI   │  │ Bootstrap   │  │ ControlPlane│  │Infrastructure│        │
│  │ Controller  │  │ Provider    │  │ Provider    │  │ Provider     │        │
│  └─────────────┘  └─────────────┘  └─────────────┘  └─────────────┘        │
│                                                                              │
│  ┌─────────────────────────────────────────────────────────────────────┐   │
│  │                           ArgoCD                                      │   │
│  │  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐                   │   │
│  │  │ Cluster App │  │ Workloads   │  │ Addons App  │                   │   │
│  │  └─────────────┘  └─────────────┘  └─────────────┘                   │   │
│  └─────────────────────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────────────────────┘
                                    │
                                    ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                           WORKLOAD CLUSTER (HA)                              │
│                                                                              │
│  ┌──────────────────────────────────────────────────────────────────────┐  │
│  │                        LOAD BALANCER                                   │  │
│  └──────────────────────────────────────────────────────────────────────┘  │
│                    │              │              │                          │
│                    ▼              ▼              ▼                          │
│  ┌─────────────────────────────────────────────────────────────────────┐   │
│  │                    CONTROL PLANE (3 Replicas)                         │   │
│  │  ┌───────────┐    ┌───────────┐    ┌───────────┐                     │   │
│  │  │ Master-0  │    │ Master-1  │    │ Master-2  │                     │   │
│  │  │ etcd      │◄──►│ etcd      │◄──►│ etcd      │                     │   │
│  │  │ API Server│    │ API Server│    │ API Server│                     │   │
│  │  └───────────┘    └───────────┘    └───────────┘                     │   │
│  └─────────────────────────────────────────────────────────────────────┘   │
│                                                                              │
│  ┌─────────────────────────────────────────────────────────────────────┐   │
│  │                    WORKER NODES (3+ Replicas)                         │   │
│  │  ┌───────────┐    ┌───────────┐    ┌───────────┐                     │   │
│  │  │ Worker-0  │    │ Worker-1  │    │ Worker-2  │                     │   │
│  │  │ Calico    │    │ Calico    │    │ Calico    │                     │   │
│  │  │ Traefik   │    │ Traefik   │    │ Traefik   │                     │   │
│  │  └───────────┘    └───────────┘    └───────────┘                     │   │
│  └─────────────────────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────────────────────┘
```

## 📁 Directory Structure

```
.
├── README.md
├── management-cluster/
│   ├── setup-kind.sh              # Create kind management cluster
│   ├── install-clusterctl.sh      # Install clusterctl CLI
│   └── init-capi.sh               # Initialize CAPI providers
├── cluster/
│   ├── cluster.yaml               # Main Cluster resource
│   ├── docker-cluster.yaml        # Infrastructure (Docker) config
│   ├── controlplane.yaml          # HA Control Plane (3 replicas)
│   ├── machinedeployment.yaml     # Worker nodes with rolling updates
│   └── kustomization.yaml         # Kustomize overlay
├── networking/
│   ├── calico/
│   │   └── calico.yaml            # Calico CNI manifest
│   └── traefik/
│       ├── namespace.yaml
│       └── values.yaml            # Traefik Helm values
├── gitops/
│   ├── argocd/
│   │   ├── install.yaml           # ArgoCD installation
│   │   └── namespace.yaml
│   ├── applications/
│   │   ├── cluster-app.yaml       # ArgoCD app for cluster
│   │   ├── networking-app.yaml    # ArgoCD app for networking
│   │   ├── ingress-app.yaml       # ArgoCD app for Traefik
│   │   └── workloads-app.yaml     # ArgoCD app for workloads
│   └── appprojects/
│       └── infrastructure.yaml    # ArgoCD project
├── monitoring/
│   ├── prometheus/
│   │   └── values.yaml
│   └── grafana/
│       └── values.yaml
├── backup/
│   ├── etcd-backup.sh             # etcd snapshot script
│   └── velero-install.sh          # Velero setup
├── workloads/
│   └── sample-app/
│       ├── deployment.yaml
│       ├── service.yaml
│       └── ingress.yaml
└── scripts/
    ├── deploy-cluster.sh          # Full deployment script
    ├── upgrade-controlplane.sh    # Control plane upgrade
    └── upgrade-workers.sh         # Worker nodes upgrade
```

## 🚀 Quick Start

### Prerequisites

- Docker installed and running
- kubectl installed
- Minimum 8GB RAM available
- Git for version control

### Step 1: Setup Management Cluster

```bash
# Create kind management cluster
./management-cluster/setup-kind.sh

# Install clusterctl
./management-cluster/install-clusterctl.sh

# Initialize CAPI with Docker provider
./management-cluster/init-capi.sh
```

### Step 2: Deploy HA Workload Cluster

```bash
# Apply all cluster manifests
kubectl apply -k cluster/

# Wait for cluster to be ready
kubectl get cluster ha-cluster -w
```

### Step 3: Get Workload Cluster Kubeconfig

```bash
clusterctl get kubeconfig ha-cluster > ha-cluster.kubeconfig
export KUBECONFIG=./ha-cluster.kubeconfig
```

### Step 4: Install Networking & Ingress

```bash
# Install Calico CNI
kubectl apply -f networking/calico/calico.yaml

# Install Traefik
helm repo add traefik https://helm.traefik.io/traefik
helm install traefik traefik/traefik -n kube-system -f networking/traefik/values.yaml
```

### Step 5: Setup GitOps with ArgoCD

```bash
# Switch back to management cluster
export KUBECONFIG=~/.kube/config

# Install ArgoCD
kubectl apply -f gitops/argocd/namespace.yaml
kubectl apply -f gitops/argocd/install.yaml

# Wait for ArgoCD to be ready
kubectl wait --for=condition=available deployment/argocd-server -n argocd --timeout=300s

# Deploy ArgoCD Applications
kubectl apply -f gitops/applications/
```

## 🔄 Zero-Downtime Upgrade Strategy

### Control Plane Upgrades

1. Update Kubernetes version in `cluster/controlplane.yaml`
2. Commit and push to Git
3. ArgoCD auto-syncs and triggers rolling upgrade
4. One control plane node upgraded at a time
5. Load balancer maintains API availability

```bash
# Monitor upgrade progress
kubectl get kubeadmcontrolplane -w
kubectl get machines -w
```

### Worker Node Upgrades

1. Update version in `cluster/machinedeployment.yaml`
2. Commit and push to Git
3. ArgoCD triggers rolling update
4. Nodes cordoned and drained one by one
5. New nodes join before old ones removed

```bash
# Monitor worker upgrade
kubectl get machinedeployment -w
kubectl get machines -w
```

## 📊 Monitoring

Access Grafana:
```bash
kubectl port-forward svc/prometheus-grafana 3000:80 -n monitoring
```

## 💾 Backup & Recovery

### etcd Backup
```bash
./backup/etcd-backup.sh
```

### Velero Backup
```bash
velero backup create ha-cluster-backup --include-cluster-resources
```

## 🔐 Security Considerations

- All secrets should be encrypted at rest
- Use network policies for pod-to-pod communication
- Enable RBAC on workload cluster
- Regularly rotate certificates
- Use private container registries

## 📝 Configuration

| Component | Configuration File | Description |
|-----------|-------------------|-------------|
| Cluster | `cluster/cluster.yaml` | Main cluster resource |
| Control Plane | `cluster/controlplane.yaml` | HA control plane config |
| Workers | `cluster/machinedeployment.yaml` | Worker node pool |
| Calico | `networking/calico/calico.yaml` | CNI configuration |
| Traefik | `networking/traefik/values.yaml` | Ingress controller |
| ArgoCD | `gitops/argocd/` | GitOps configuration |

## 🆘 Troubleshooting

### Cluster not provisioning
```bash
# Check CAPI controller logs
kubectl logs -n capi-system deployment/capi-controller-manager

# Check infrastructure provider logs
kubectl logs -n capd-system deployment/capd-controller-manager
```

### Nodes not joining
```bash
# Check machine status
kubectl get machines -o wide

# Check bootstrap data
kubectl get kubeadmconfigs
```

### Networking issues
```bash
# Verify Calico pods
kubectl get pods -n kube-system -l k8s-app=calico-node

# Check Calico status
kubectl exec -n kube-system ds/calico-node -- calico-node -felix-live
```

## 📚 References

- [Cluster API Documentation](https://cluster-api.sigs.k8s.io/)
- [Calico Documentation](https://docs.projectcalico.org/)
- [Traefik Documentation](https://doc.traefik.io/traefik/)
- [ArgoCD Documentation](https://argo-cd.readthedocs.io/)
- [Velero Documentation](https://velero.io/docs/)

