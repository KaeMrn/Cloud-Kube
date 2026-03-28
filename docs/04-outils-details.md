# Détail des outils déployés

## nginx-ingress

**Quoi :** Ingress Controller — le "reverse proxy" du cluster.
**Pourquoi :** Sans ingress controller, impossible de router le trafic HTTP externe vers les services K8s.
Il lit les ressources `Ingress` du cluster et configure nginx en conséquence.

**Comment :**
Manifest officiel "baremetal" (NodePort) car on n'a pas de load balancer cloud AWS.
Le trafic arrive sur le port NodePort (ex: 30080), nginx route vers le bon service.

**Namespace :** `ingress-nginx`

---

## kubernetes-dashboard

**Quoi :** Interface web pour visualiser et gérer le cluster.
**Pourquoi :** Plus pratique que `kubectl` pour voir l'état du cluster visuellement.

**Comment :**
- Manifest officiel v2.7.0 via Kustomize
- `admin-user.yaml` crée un `ServiceAccount` avec les droits `cluster-admin`
- Accès via `kubectl proxy` ou via ingress nginx

**Namespace :** `kubernetes-dashboard`

---

## kube-prometheus-stack

**Quoi :** Suite monitoring complète (Prometheus + Grafana + AlertManager).
**Pourquoi :** Métriques du cluster (CPU, RAM, pods, nodes) + alertes + dashboards.

**Comment :**
Chart Helm `prometheus-community/kube-prometheus-stack`.
`components/monitoring/values.yaml` configure :
- Grafana avec ingress nginx sur `grafana.local`
- Prometheus sur `prometheus.local`
- AlertManager sur `alertmanager.local`
- Mot de passe admin Grafana : `kubequest-admin`

**Namespace :** `monitoring`

---

## Loki

**Quoi :** Système d'agrégation de logs (comme ELK mais plus léger).
**Pourquoi :** Centralise les logs de tous les pods, consultables dans Grafana.

**Comment :**
Chart Helm `grafana/loki-stack`.
`components/monitoring/loki-datasource.yaml` ajoute Loki comme datasource dans Grafana
pour pouvoir interroger les logs directement depuis Grafana.

**Namespace :** `logging`

---

## OPA / Gatekeeper

**Quoi :** Policy engine — valide les ressources Kubernetes avant création (webhook).
**Pourquoi :** Empêche de déployer des pods mal configurés (sans limits, avec tag `latest`...).

**Comment :**
Deux concepts :
1. **ConstraintTemplate** (`templates/`) — définit une règle en langage Rego
2. **Constraint** (`constraints/`) — active la règle et définit le scope

Règles configurées :
- `RequireResourceLimits` → tout container doit avoir `resources.limits.cpu` et `resources.limits.memory`
- `NoLatestTag` → interdit d'utiliser l'image tag `:latest` (non reproductible)

**Namespace :** `gatekeeper-system`

---

## Dex + oauth2-proxy

**Quoi :** Authentification centralisée OIDC pour accéder aux dashboards.
**Pourquoi :** Protéger Grafana, Dashboard etc. derrière un login unique (SSO).

**Comment :**
- **Dex** = fournisseur d'identité OIDC (OpenID Connect). Configure un user statique `admin@kubequest.local`
- **oauth2-proxy** = proxy qui intercepte les requêtes et demande l'auth via Dex

URL configurées (via nip.io = DNS gratuit qui résout vers l'IP) :
- Dex : `http://dex.108.129.168.254.nip.io`
- Callback oauth : `http://auth.108.129.168.254.nip.io/oauth2/callback`

**Namespace :** `auth`
