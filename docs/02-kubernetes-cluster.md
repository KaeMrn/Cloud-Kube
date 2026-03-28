# Étape 2 — Installation du cluster Kubernetes

## Ce qu'on a fait

Installé Kubernetes v1.29 avec kubeadm sur kube-1 (control plane) et kube-2 (worker).

## Pourquoi kubeadm

C'est l'outil officiel Kubernetes pour bootstrapper un cluster "from scratch".
Alternatives : k3s (plus léger), kind (local/CI), EKS (managed AWS) — on a choisi kubeadm
pour avoir un vrai cluster "production-like".

## Étapes effectuées sur chaque VM

### Sur kube-1 ET kube-2

```bash
# Désactiver le swap (Kubernetes l'exige)
swapoff -a
sed -i '/ swap / s/^/#/' /etc/fstab

# Charger les modules noyau nécessaires
modprobe overlay
modprobe br_netfilter

# Paramètres réseau pour que les pods communiquent
sysctl net.bridge.bridge-nf-call-iptables=1
sysctl net.ipv4.ip_forward=1

# Installer containerd (runtime de containers)
apt install containerd
# → configurer avec SystemdCgroup = true (important pour kubeadm)

# Installer kubeadm, kubelet, kubectl (version 1.29)
apt install kubeadm=1.29.* kubelet=1.29.* kubectl=1.29.*
apt-mark hold kubeadm kubelet kubectl  # bloquer les mises à jour auto
```

### Sur kube-1 seulement (initialisation du control plane)

```bash
kubeadm init \
  --pod-network-cidr=192.168.0.0/16 \   # plage IP pour les pods (requis par Calico)
  --apiserver-advertise-address=172.31.45.247  # IP interne de kube-1

# Copier le kubeconfig
mkdir -p ~/.kube
cp /etc/kubernetes/admin.conf ~/.kube/config

# Installer Calico (CNI — réseau entre pods)
kubectl apply -f https://docs.projectcalico.org/v3.27/manifests/calico.yaml
```

### Sur kube-2 (join)

```bash
# La commande exacte est donnée par `kubeadm init` à la fin
kubeadm join 172.31.45.247:6443 \
  --token <token> \
  --discovery-token-ca-cert-hash sha256:<hash>
```

## Résultat

```
NAME     STATUS   ROLES           AGE   VERSION
kube-1   Ready    control-plane   ...   v1.29.15
kube-2   Ready    <none>          ...   v1.29.15
```

## Pourquoi Calico comme CNI

Kubernetes ne gère pas lui-même le réseau entre pods : il faut un CNI (Container Network Interface).
Calico est le plus utilisé en production, compatible avec kubeadm, et supporte les Network Policies.

## Pourquoi containerd et pas Docker

Docker a été déprécié comme runtime Kubernetes depuis la v1.24.
containerd est le runtime bas niveau qu'utilisait Docker en interne — c'est maintenant le standard.
