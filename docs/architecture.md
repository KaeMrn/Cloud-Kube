# Architecture KubeQuest

## Vue d'ensemble

```
Internet
   │
   ▼
[kube-1 / kube-2]  ← NodePort 30080/30443
   │  nginx-ingress-controller (pod)
   │
   ├── grafana.local
   ├── prometheus.local
   ├── dex.<ip>.nip.io
   └── dashboard (via kubectl proxy ou ingress)

[monitoring VM]    ← dédiée Prometheus + Loki (stockage)
[ingress VM]       ← réservée pour un futur load balancer externe
```

## VMs EC2 (t3.small, Ubuntu 22.04, eu-west-1)

| Nom        | IP publique       | IP interne     | Rôle                        |
|------------|-------------------|----------------|-----------------------------|
| kube-1     | 108.131.209.206   | 172.31.45.247  | Control plane Kubernetes    |
| kube-2     | 34.241.212.201    | 172.31.36.56   | Worker node                 |
| ingress    | 108.129.168.254   | —              | Réservée ingress/LB         |
| monitoring | 108.130.34.27     | —              | Réservée monitoring         |

## Cluster Kubernetes

- Version : v1.29.15
- Bootstrap : kubeadm
- CNI : Calico v3.27.0
- Runtime : containerd 2.2.2
- kubeconfig : `/home/ubuntu/.kube/config` sur kube-1

## Outils déployés

| Outil                  | Méthode        | Namespace            | Statut   |
|------------------------|----------------|----------------------|----------|
| nginx-ingress          | Kustomize      | ingress-nginx        | ✅ Running |
| kubernetes-dashboard   | Kustomize      | kubernetes-dashboard | ✅ Running |
| kube-prometheus-stack  | Helm           | monitoring           | ✅ Running |
| Loki                   | Helm           | logging              | ✅ Running |
| OPA / Gatekeeper       | Kustomize      | gatekeeper-system    | ✅ Running |
| Dex                    | Helm           | auth                 | ✅ Running |
| oauth2-proxy           | Helm           | auth                 | ✅ Running |
| local-path-provisioner | Manifest       | local-path-storage   | ✅ Running |
| sample-app (Laravel)   | Helm chart     | sample-app           | ✅ Running |
| MySQL                  | Helm (custom)  | sample-app           | ✅ Running |

## Accès aux services (NodePort kube-2 : 108.130.107.178)

| Service    | URL                                          |
|------------|----------------------------------------------|
| App        | http://app.108.130.107.178.nip.io:32399      |
| Grafana    | http://grafana.local:32399                   |
| Dashboard  | kubectl proxy                                |

> Les IPs changent à chaque redémarrage — voir `docs/cmd-utils.md`
