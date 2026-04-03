# Compte rendu — Projet KubeQuest (T-CLO-902)

> Document de synthèse destiné à l'équipe. Les concepts Kubernetes et Helm sont expliqués simplement au fil du document.

---

## 1. Le projet en 2 minutes

### Objectif

Le projet KubeQuest consiste à construire une **infrastructure cloud complète** de A à Z :

1. Créer des serveurs sur AWS (cloud Amazon)
2. Installer un cluster Kubernetes sur ces serveurs
3. Déployer des outils de supervision, logs, sécurité et authentification
4. Déployer une application web (Laravel + MySQL) sur ce cluster

**Analogie globale :** C'est comme construire un mini-datacenter dans le cloud, avec toute la plomberie (réseau, monitoring, sécurité) et une application qui tourne dessus.

### Ce qui a été accompli

| Etape | Statut |
|---|---|
| Provisionnement des VMs (Terraform + AWS) | Fait |
| Installation du cluster Kubernetes (kubeadm) | Fait |
| Déploiement des outils infra (nginx, dashboard, Prometheus, Loki, OPA, Dex) | Fait |
| Helm chart pour l'application Laravel + MySQL | Fait |
| Documentation complète | Fait |
| Configuration kubectl local | A faire |
| Best practices avancées (backup, autoscaling) | A faire |
| Scripts de démo | A faire |

---

## 2. L'infrastructure cloud — Terraform + AWS

### C'est quoi Terraform ?

Terraform est un outil qui permet de **créer des serveurs et des ressources cloud en écrivant du code**. Au lieu de cliquer dans la console AWS, on décrit ce qu'on veut dans des fichiers `.tf`, et Terraform s'occupe de le créer (ou de le détruire).

```
terraform apply   →  crée les VMs
terraform destroy →  supprime tout
```

**Avantage :** tout est versionné dans Git, reproductible, et documenté.

### Ce qui a été provisionné

4 machines virtuelles (VMs) EC2 sur AWS, région `eu-west-1` (Irlande) :

| Nom | Type | RAM | Rôle |
|---|---|---|---|
| **kube-1** | t3.small | 2 GB | Nœud maître Kubernetes (cerveau du cluster) |
| **kube-2** | m7i-flex.large | 8 GB | Nœud worker (fait tourner les applis) |
| **ingress** | t3.micro | 1 GB | Réservé pour un futur load balancer externe |
| **monitoring** | t3.micro | 1 GB | Réservé pour monitoring externe (stockage 30 GB) |

> kube-2 a été upgradé de t3.small (2 GB) à m7i-flex.large (8 GB) car les outils de monitoring saturaient la mémoire.

### Réseau et sécurité

Un groupe de sécurité AWS (`kubequest-sg`) contrôle les ports ouverts :

| Port | Usage |
|---|---|
| 22 | SSH (accès admin aux VMs) |
| 80 / 443 | HTTP/HTTPS (accès aux dashboards et applis) |
| 6443 | API Kubernetes (kubectl à distance) |
| 30000–32767 | Plage NodePort (accès services K8s) |
| Tout (interne) | Communication libre entre les 4 VMs |

### Point de vigilance : IPs changeantes

AWS réattribue une nouvelle IP publique à chaque redémarrage des VMs. Pour retrouver les IPs actuelles :

```bash
aws ec2 describe-instances --region eu-west-1 \
  --filters "Name=tag:Project,Values=kubequest" \
  --query "Reservations[*].Instances[*].{Name:Tags[?Key=='Name']|[0].Value,IP:PublicIpAddress}" \
  --output table
```

---

## 3. Le cluster Kubernetes

### C'est quoi Kubernetes ?

**Kubernetes (K8s)** est un système qui gère automatiquement des applications conteneurisées (Docker). Il joue le rôle de **chef d'orchestre** :

- Il décide sur quelle machine faire tourner chaque conteneur
- Il redémarre automatiquement les applis qui plantent
- Il répartit le trafic entre les instances
- Il gère le stockage, les secrets, les configurations

**Analogie :** Kubernetes, c'est comme un manager d'hôtel. Il assigne les chambres (serveurs) aux clients (applis), gère les demandes, et réorganise si une chambre est hors service.

### Architecture du cluster

```
kube-1 (Control Plane)              kube-2 (Worker)
├── API Server (cerveau)       ←→   ├── kubelet (agent local)
├── etcd (base de données)          ├── containerd (runtime)
├── Controller Manager              └── Pods (conteneurs applis)
└── Scheduler (placement pods)
```

- **Control plane (kube-1) :** prend toutes les décisions
- **Worker (kube-2) :** exécute vraiment les applis

### Installation

Cluster créé avec `kubeadm` (outil officiel Kubernetes) :

1. Installation de `kubelet`, `kubeadm`, `kubectl` v1.29 sur les 2 VMs
2. `kubeadm init` sur kube-1 pour initialiser le cluster
3. Installation de **Calico** comme plugin réseau (CNI) — gère la communication entre pods
4. `kubeadm join` sur kube-2 pour rejoindre le cluster

**Etat actuel :**
```
NAME     STATUS   ROLES           VERSION
kube-1   Ready    control-plane   v1.29.15
kube-2   Ready    <none>          v1.29.15
```

---

## 4. Les outils déployés — GitOps, Helm, Kustomize

### C'est quoi GitOps ?

**GitOps** = Git est la seule source de vérité. Tous les déploiements sont décrits dans des fichiers versionnés dans Git. On n'applique jamais de commandes manuelles en production.

**Avantage :** si quelque chose casse, on revient à la version Git précédente.

### C'est quoi Helm ?

**Helm** est le gestionnaire de paquets de Kubernetes. Analogie : `brew` sur Mac, `apt` sur Ubuntu.

- Au lieu d'écrire 10 fichiers YAML à la main pour déployer une appli, on utilise un **Helm chart** (un paquet préconfiguré)
- On peut personnaliser via un fichier `values.yaml`

```bash
helm install prometheus prometheus-community/kube-prometheus-stack \
  -f components/monitoring/values.yaml
```

### C'est quoi Kustomize ?

**Kustomize** permet de personnaliser des fichiers YAML Kubernetes sans les dupliquer. On référence des manifestes officiels upstream, et on y applique des patches.

```bash
kubectl apply -k components/nginx-ingress/
```

### Les namespaces

En Kubernetes, un **namespace** est un espace de noms isolé (comme des dossiers). Chaque outil a le sien pour éviter les conflits.

---

### Outil 1 — nginx-ingress (namespace: `ingress-nginx`)

**Rôle :** C'est le **portier** du cluster. Il reçoit tout le trafic HTTP/HTTPS externe et le redirige vers le bon service interne en fonction du nom de domaine.

```
Navigateur → nginx-ingress → grafana.local → pod Grafana
                           → app.x.x.x.x.nip.io → pod Laravel
```

- Déployé via Kustomize (référence le manifest officiel nginx-ingress v1.10.1)
- Type NodePort : accessible sur les ports 30080 (HTTP) et 30443 (HTTPS)

---

### Outil 2 — Kubernetes Dashboard (namespace: `kubernetes-dashboard`)

**Rôle :** Interface web pour **visualiser l'état du cluster** (pods, services, logs, etc.) sans taper de commandes kubectl.

- Déployé via Kustomize (manifest officiel v2.7.0)
- Un compte admin (`admin-user`) avec droits `cluster-admin` a été créé pour la démo

---

### Outil 3 — Prometheus + Grafana + AlertManager (namespace: `monitoring`)

**Rôle :**
- **Prometheus** : collecte en permanence des métriques (CPU, RAM, requêtes/sec...)
- **Grafana** : affiche ces métriques sous forme de **beaux graphiques**
- **AlertManager** : envoie des alertes si quelque chose dépasse un seuil

**Analogie :** Prometheus est le capteur, Grafana est le tableau de bord, AlertManager est l'alarme.

- Déployé via Helm chart `kube-prometheus-stack`
- Inclut aussi `node-exporter` (métriques OS) et `kube-state-metrics` (métriques K8s)
- Accès Grafana : `http://grafana.local:<nodeport>` (admin: `kubequest-admin`)

---

### Outil 4 — Loki + Promtail (namespace: `logging`)

**Rôle :**
- **Promtail** : agent déployé sur chaque nœud, collecte tous les logs des pods
- **Loki** : stocke et indexe ces logs, requêtable depuis Grafana

**Analogie :** C'est comme un `grep` centralisé sur tous les conteneurs du cluster en temps réel.

- Déployé via Helm chart `loki-stack`
- Loki est enregistré comme datasource dans Grafana automatiquement

---

### Outil 5 — OPA / Gatekeeper (namespace: `gatekeeper-system`)

**Rôle :** C'est le **policier** du cluster. Il valide chaque ressource avant qu'elle soit créée, et la refuse si elle ne respecte pas les règles.

**Politiques déployées :**

1. **RequireResourceLimits** : tout conteneur doit déclarer des limites CPU et mémoire
   - Raison : sans limites, un pod peut consommer toute la RAM et faire crasher le nœud
2. **NoLatestTag** : les images Docker ne peuvent pas utiliser le tag `:latest`
   - Raison : `:latest` est imprévisible, on ne sait pas quelle version tourne vraiment

- Déployé via Kustomize (templates + constraints en Rego)

---

### Outil 6 — Dex + oauth2-proxy (namespace: `auth`)

**Rôle :** Système de **connexion unique (SSO)** pour sécuriser l'accès aux dashboards.

- **Dex** : fournisseur d'identité OIDC (comme un mini-Keycloak). Stocke les utilisateurs et émet des tokens JWT
- **oauth2-proxy** : intercepte les requêtes HTTP et force l'authentification via Dex

**Utilisateur de démo :** `admin@kubequest.local` / `kubequest`

> **Problème rencontré :** oauth2-proxy crashait car il tentait de joindre Dex via l'URL externe (impossible avec nginx en NodePort). Solution : utiliser le DNS interne `http://dex.auth.svc.cluster.local:5556`.

---

## 5. L'application — Helm chart `sample-app`

### L'application

**Type :** Laravel (PHP 8.2) + MySQL 8.0
**Fonctionnalité :** Compteur simple, accessible via API REST

```
GET /              → affiche la somme du compteur
GET /api/counter/add   → incrémente le compteur
GET /api/counter/count → retourne la valeur (JSON)
```

### C'est quoi un Helm chart ?

Un **Helm chart** est un paquet qui contient tous les fichiers Kubernetes nécessaires pour déployer une appli. On le paramètre via `values.yaml`.

```
helm/sample-app/
├── Chart.yaml          # métadonnées (nom, version)
├── values.yaml         # configuration par défaut
└── templates/          # fichiers Kubernetes templatisés
    ├── deployment.yaml     # déploiement de l'appli Laravel
    ├── service.yaml        # service interne (ClusterIP)
    ├── ingress.yaml        # règle de routage nginx
    ├── mysql.yaml          # base de données MySQL (StatefulSet)
    ├── secret.yaml         # mot de passe BDD (chiffré en base64)
    ├── secret-app.yaml     # clé APP_KEY Laravel
    └── migration-job.yaml  # migration BDD automatique au déploiement
```

### Fonctionnalités implémentées

**Haute disponibilité :**
- 2 réplicas de l'appli Laravel en permanence
- `PodAntiAffinity` : les 2 réplicas ne peuvent pas être sur le même nœud

**Santé des pods (health probes) :**
- `livenessProbe` : K8s redémarre le pod s'il ne répond plus
- `readinessProbe` : K8s n'envoie du trafic que si le pod est prêt

**Limites de ressources :**
```
Laravel : max 500m CPU, 512 Mi RAM
MySQL   : max 500m CPU, 512 Mi RAM
```

**Init container :**
Avant de démarrer l'appli, un conteneur d'initialisation attend que MySQL soit prêt. Sans ça, Laravel démarrerait et crasherait immédiatement car la BDD n'est pas prête.

**Migration automatique (Helm hook) :**
À chaque `helm install` ou `helm upgrade`, un Job Kubernetes lance `php artisan migrate` pour mettre à jour le schéma de la BDD.

**Stockage persistant :**
MySQL utilise un `PersistentVolumeClaim` de 5 Gi. Les données survivent aux redémarrages des pods.

### Déploiement

```bash
helm install sample-app helm/sample-app/ \
  -n sample-app --create-namespace \
  --set ingress.host=app.<kube2-ip>.nip.io
```

---

## 6. Problèmes rencontrés et solutions

| Problème | Cause | Solution |
|---|---|---|
| kube-2 saturait en mémoire | t3.small = 2 GB, insuffisant pour tous les pods | Upgrade vers m7i-flex.large (8 GB RAM) |
| Image Docker refusée sur le cluster | Image buildée sur Mac M2 (arm64) incompatible avec EC2 x86 | `docker buildx build --platform linux/amd64` |
| oauth2-proxy en CrashLoop | Tentait de joindre Dex via URL externe (nginx est en NodePort) | DNS interne : `dex.auth.svc.cluster.local` |
| OPA bloquait le local-path-provisioner | Ses pods n'avaient pas de resource limits | Exclusion du namespace `local-path-storage` des politiques |
| Image MySQL introuvable | Bitnami a migré ses images hors de Docker Hub | Remplacement par l'image officielle `mysql:8.0` |

---

## 7. Ce qu'il reste à faire

- [ ] **kubectl local** : configurer kubectl sur nos machines pour piloter le cluster sans passer par SSH
- [ ] **Secrets chiffrés** : utiliser Sealed Secrets ou Vault pour ne pas stocker de mots de passe en clair dans Git
- [ ] **Backups MySQL** : CronJob K8s qui sauvegarde la BDD régulièrement
- [ ] **Autoscaling** : HorizontalPodAutoscaler pour scaler automatiquement les pods sous charge
- [ ] **Scripts de démo** : script de charge (stress test) + démonstration de rollback Helm

---

## 8. Accès et commandes utiles

### Récupérer les IPs des VMs

```bash
aws ec2 describe-instances --region eu-west-1 \
  --filters "Name=tag:Project,Values=kubequest" \
  --query "Reservations[*].Instances[*].{Name:Tags[?Key=='Name']|[0].Value,IP:PublicIpAddress}" \
  --output table
```

### Se connecter au cluster

```bash
ssh ubuntu@<ip-kube-1>
kubectl get nodes
kubectl get pods -A
```

### Démarrer / éteindre les VMs (économies)

```bash
# Démarrer
aws ec2 start-instances --region eu-west-1 \
  --instance-ids i-00ce1058bcc11b72c i-0ad49517f07f32edb i-03ab73fc1aaa84c64 i-040f073bee87b8b36

# Eteindre
aws ec2 stop-instances --region eu-west-1 \
  --instance-ids i-00ce1058bcc11b72c i-0ad49517f07f32edb i-03ab73fc1aaa84c64 i-040f073bee87b8b36
```

### Lister tous les Helm releases

```bash
helm list -A
```

### Voir l'état des pods

```bash
kubectl get pods -A          # tous les namespaces
kubectl top pods -A          # consommation CPU/RAM
kubectl logs <pod> -n <ns>   # logs d'un pod
```
