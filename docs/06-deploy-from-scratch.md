# Déploiement complet from scratch

Ce document décrit comment reconstruire l'intégralité de l'infrastructure depuis zéro.
C'est la procédure à suivre pour la soutenance.

---

## Pré-requis (machine locale)

- AWS CLI configuré (`aws configure`)
- Terraform installé
- Helm installé
- SSH key `~/.ssh/id_ed25519`

---

## Étape 1 — Provisionner les VMs avec Terraform

```bash
cd /Users/siga/k8s-infra

terraform init
terraform apply
terraform output  # noter les IPs publiques
```

4 VMs créées : `kube-1`, `kube-2`, `ingress`, `monitoring`

---

## Étape 2 — Installer Kubernetes sur kube-1 (control plane)

```bash
ssh ubuntu@<ip-kube-1>

# Désactiver le swap
sudo swapoff -a
sudo sed -i '/ swap / s/^/#/' /etc/fstab

# Modules noyau
sudo modprobe overlay && sudo modprobe br_netfilter
cat <<EOF | sudo tee /etc/modules-load.d/k8s.conf
overlay
br_netfilter
EOF
cat <<EOF | sudo tee /etc/sysctl.d/k8s.conf
net.bridge.bridge-nf-call-iptables  = 1
net.ipv4.ip_forward                 = 1
EOF
sudo sysctl --system

# Containerd
sudo apt-get update -y && sudo apt-get install -y containerd
sudo mkdir -p /etc/containerd
containerd config default | sudo tee /etc/containerd/config.toml
sudo sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml
sudo systemctl restart containerd && sudo systemctl enable containerd

# kubeadm + kubelet + kubectl v1.29
sudo apt-get install -y apt-transport-https ca-certificates curl
curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.29/deb/Release.key | sudo gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
echo 'deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.29/deb/ /' | sudo tee /etc/apt/sources.list.d/kubernetes.list
sudo apt-get update -y
sudo apt-get install -y kubelet=1.29.* kubeadm=1.29.* kubectl=1.29.*
sudo apt-mark hold kubelet kubeadm kubectl

# Initialiser le cluster
sudo kubeadm init \
  --pod-network-cidr=192.168.0.0/16 \
  --apiserver-advertise-address=172.31.45.247  # IP interne de kube-1

# Configurer kubectl
mkdir -p ~/.kube
sudo cp /etc/kubernetes/admin.conf ~/.kube/config
sudo chown $(id -u):$(id -g) ~/.kube/config

# Installer Calico (CNI)
kubectl apply -f https://docs.projectcalico.org/v3.27/manifests/calico.yaml
```

---

## Étape 3 — Joindre kube-2 au cluster

Sur **kube-1**, générer la commande de join :
```bash
kubeadm token create --print-join-command
```

Sur **kube-2**, répéter les mêmes pré-requis (swap, containerd, kubeadm/kubelet) puis :
```bash
sudo kubeadm join 172.31.45.247:6443 --token <token> \
  --discovery-token-ca-cert-hash sha256:<hash>
```

Vérifier depuis kube-1 :
```bash
kubectl get nodes  # les deux doivent être Ready
```

---

## Étape 4 — Déployer les composants GitOps (repo #1)

```bash
# Installer Helm sur kube-1
curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash

# Ajouter les repos Helm
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo add grafana https://grafana.github.io/helm-charts
helm repo add dex https://charts.dex.dev
helm repo add oauth2-proxy https://oauth2-proxy.github.io/manifests
helm repo update

# nginx-ingress + dashboard (Kustomize)
kubectl apply -k components/nginx-ingress/
kubectl apply -k components/dashboard/

# OPA / Gatekeeper
kubectl apply -f https://raw.githubusercontent.com/open-policy-agent/gatekeeper/v3.14.0/deploy/gatekeeper.yaml
kubectl wait --for=condition=Ready pod -l control-plane=controller-manager -n gatekeeper-system --timeout=120s
kubectl apply -k components/opa/

# local-path-provisioner (stockage dynamique pour PVC)
kubectl apply -f https://raw.githubusercontent.com/rancher/local-path-provisioner/v0.0.26/deploy/local-path-storage.yaml
kubectl patch storageclass local-path -p '{"metadata": {"annotations":{"storageclass.kubernetes.io/is-default-class":"true"}}}'

# Monitoring (Prometheus + Grafana + AlertManager)
helm install prometheus prometheus-community/kube-prometheus-stack \
  -n monitoring --create-namespace \
  -f components/monitoring/values.yaml

# Logging (Loki + Promtail)
helm install loki grafana/loki-stack \
  -n logging --create-namespace \
  -f components/logging/values.yaml

# Auth (Dex + oauth2-proxy)
helm install dex dex/dex \
  -n auth --create-namespace \
  -f components/auth/dex-values.yaml

helm install oauth2-proxy oauth2-proxy/oauth2-proxy \
  -n auth \
  -f components/auth/oauth2-proxy-values.yaml

kubectl apply -f components/auth/oauth2-proxy-ingress.yaml
kubectl apply -f components/monitoring/grafana-ingress.yaml
kubectl apply -f components/monitoring/loki-datasource.yaml
```

---

## Étape 5 — Déployer l'application (repo #2)

```bash
# Déployer le chart sample-app
helm install sample-app helm/sample-app/ \
  -n sample-app --create-namespace

# Vérifier que tout tourne
kubectl get pods -n sample-app
# Attendre : mysql Running, migrate Completed, app Running (x2)

# Tester l'app
KUBE2_IP=$(aws ec2 describe-instances --region eu-west-1 \
  --instance-ids i-0ad49517f07f32edb \
  --query "Reservations[0].Instances[0].PublicIpAddress" --output text)

NODEPORT=$(kubectl get svc -n ingress-nginx ingress-nginx-controller \
  -o jsonpath='{.spec.ports[?(@.name=="http")].nodePort}')

curl -H "Host: app.$KUBE2_IP.nip.io" http://$KUBE2_IP:$NODEPORT/api/counter/count
# → {"value":0}
```

---

## Vérification finale

```bash
# Tous les pods Running / Completed
kubectl get pods -A

# Toutes les releases Helm déployées
helm list -A

# PVC MySQL bound
kubectl get pvc -A

# Ingress configurés
kubectl get ingress -A
```

---

## Points d'attention pour la soutenance

- Les IPs publiques **changent à chaque redémarrage** → mettre à jour les configs auth si besoin
- Le **token kubeadm join** expire après 24h → en regénérer un si on refait le cluster le jour J
- L'image Docker `exesiga12221/sample-app:1.0.1` doit être buildée en **linux/amd64** (pas arm64)
- nginx-ingress tourne en **NodePort** (pas LoadBalancer) → accès via `<ip>:<nodeport>`
