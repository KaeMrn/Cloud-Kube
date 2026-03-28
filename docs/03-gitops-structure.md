# Étape 3 — Structure GitOps et outils à déployer

## Qu'est-ce que le GitOps

Le GitOps = le Git est la source de vérité pour l'état du cluster.
Au lieu d'appliquer des commandes `kubectl apply` à la main, on met les manifests dans Git,
et un outil (ArgoCD, Flux…) les synchronise automatiquement dans le cluster.

Ce repo (`k8s-infra`) contient **la configuration déclarative** de tout ce qui tourne dans le cluster.

---

## Pourquoi il n'y a PAS de YAML nginx dans le repo

C'est la question clé. Regarde `components/nginx-ingress/kustomization.yaml` :

```yaml
resources:
  - https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.10.1/deploy/static/provider/baremetal/deploy.yaml
```

**Kustomize permet de référencer des manifests distants par URL.**

On ne copie pas les 400+ lignes du manifest officiel nginx dans notre repo — on pointe directement
vers la source officielle sur GitHub. Kustomize les télécharge au moment du `kubectl apply -k`.

C'est intentionnel : pas de duplication, toujours la version exacte qu'on a choisie.

Idem pour le dashboard :
```yaml
resources:
  - https://raw.githubusercontent.com/kubernetes/dashboard/v2.7.0/aio/deploy/recommended.yaml
  - admin-user.yaml   ← ici on ajoute notre propre fichier en plus
```

**Résumé :** "pas de YAML nginx local" = bonne pratique, pas un oubli.

---

## Structure du repo

```
k8s-infra/
├── main.tf / variable.tf / outputs.tf / provider.tf   ← Terraform (VMs AWS)
│
└── components/                  ← Manifests Kubernetes (GitOps)
    ├── kustomization.yaml       ← point d'entrée Kustomize
    │
    ├── nginx-ingress/
    │   └── kustomization.yaml   ← pointe vers manifest officiel upstream
    │
    ├── dashboard/
    │   ├── kustomization.yaml   ← manifest officiel + admin-user.yaml
    │   └── admin-user.yaml      ← ServiceAccount admin pour le dashboard
    │
    ├── monitoring/
    │   ├── values.yaml          ← config Helm pour kube-prometheus-stack
    │   ├── grafana-ingress.yaml ← ingress Grafana
    │   └── loki-datasource.yaml ← datasource Loki dans Grafana
    │
    ├── logging/
    │   └── values.yaml          ← config Helm pour Loki
    │
    ├── opa/
    │   ├── kustomization.yaml
    │   ├── templates/           ← ConstraintTemplates (règles Rego)
    │   │   ├── require-limits.yaml   ← oblige les containers à avoir CPU/memory limits
    │   │   └── no-latest-tag.yaml    ← interdit l'image tag "latest"
    │   └── constraints/         ← Constraints (active les règles)
    │       ├── require-limits-constraint.yaml
    │       └── no-latest-tag-constraint.yaml
    │
    └── auth/
        ├── dex-values.yaml          ← config Helm Dex (fournisseur OIDC)
        ├── oauth2-proxy-values.yaml ← config Helm oauth2-proxy
        └── oauth2-proxy-ingress.yaml← ingress pour le proxy d'auth
```

---

## Kustomize vs Helm — quand utiliser quoi

| Situation                          | Outil      |
|------------------------------------|------------|
| Manifests officiels K8s simples    | Kustomize  |
| Charts complexes avec beaucoup de config (Prometheus, Loki, Dex) | Helm |
| Patcher/overlayer des manifests existants | Kustomize |

Dans ce repo :
- **Kustomize** → nginx-ingress, dashboard, OPA
- **Helm** → kube-prometheus-stack, Loki, Dex, oauth2-proxy

---

## Comment déployer

### Kustomize (nginx, dashboard, OPA)
```bash
kubectl apply -k components/nginx-ingress/
kubectl apply -k components/dashboard/
kubectl apply -k components/opa/
```

### Helm (monitoring, logging, auth)
```bash
# Ajouter les repos Helm
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo add grafana https://grafana.github.io/helm-charts
helm repo add dex https://charts.dex.dev

# Installer
helm install prometheus prometheus-community/kube-prometheus-stack \
  -n monitoring --create-namespace \
  -f components/monitoring/values.yaml

helm install loki grafana/loki-stack \
  -n logging --create-namespace \
  -f components/logging/values.yaml

helm install dex dex/dex \
  -n auth --create-namespace \
  -f components/auth/dex-values.yaml
```
