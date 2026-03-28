# Prochaines étapes

## ✅ Fait
- nginx-ingress, dashboard, prometheus, loki, OPA, dex, oauth2-proxy — tous Running
- Helm chart sample-app (Laravel + MySQL) — Running avec migrations auto
- local-path-provisioner pour le stockage dynamique (PVC MySQL)
- Documentation complète dans `docs/`

---

## 1. Configurer kubectl en local

Récupérer le kubeconfig depuis kube-1 pour ne plus avoir à SSH :

```bash
scp ubuntu@108.131.209.206:/home/ubuntu/.kube/config ~/.kube/kubequest-config

# Utiliser ce kubeconfig
export KUBECONFIG=~/.kube/kubequest-config

# Vérifier
kubectl get nodes
```

## 2. Déployer nginx-ingress

```bash
kubectl apply -k components/nginx-ingress/
kubectl -n ingress-nginx get pods
```

Vérifier que le NodePort est bien exposé :
```bash
kubectl -n ingress-nginx get svc
# → doit montrer un NodePort sur 30080 (HTTP) et 30443 (HTTPS)
```

## 3. Déployer le dashboard

```bash
kubectl apply -k components/dashboard/
```

## 4. Déployer monitoring (Prometheus + Grafana)

```bash
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update

helm install prometheus prometheus-community/kube-prometheus-stack \
  -n monitoring --create-namespace \
  -f components/monitoring/values.yaml

kubectl apply -f components/monitoring/grafana-ingress.yaml
```

## 5. Déployer Loki

```bash
helm repo add grafana https://grafana.github.io/helm-charts
helm repo update

helm install loki grafana/loki-stack \
  -n logging --create-namespace \
  -f components/logging/values.yaml

kubectl apply -f components/monitoring/loki-datasource.yaml
```

## 6. Déployer OPA / Gatekeeper

```bash
# Installer Gatekeeper d'abord
kubectl apply -f https://raw.githubusercontent.com/open-policy-agent/gatekeeper/v3.14.0/deploy/gatekeeper.yaml

# Attendre que les webhooks soient prêts
kubectl -n gatekeeper-system wait --for=condition=Ready pod -l control-plane=controller-manager --timeout=90s

# Appliquer les templates et constraints
kubectl apply -k components/opa/
```

## 7. Déployer Dex + oauth2-proxy

```bash
helm repo add dex https://charts.dex.dev
helm repo update

helm install dex dex/dex \
  -n auth --create-namespace \
  -f components/auth/dex-values.yaml

# oauth2-proxy (à configurer)
kubectl apply -f components/auth/oauth2-proxy-ingress.yaml
```

## 8. GitOps repo #2 — Application

Créer un second repo pour l'application applicative :
- Helm chart de l'app
- Kustomize overlays (dev / staging / prod)
- Best practices : `resources.limits`, secrets via K8s Secrets, labels standards, PVC
