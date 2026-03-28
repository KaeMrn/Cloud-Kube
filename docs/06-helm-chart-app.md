# Helm Chart — sample-app (Laravel)

## C'est quoi un Helm Chart ?

Helm est le **gestionnaire de paquets de Kubernetes** — l'équivalent de `apt` ou `brew` mais pour K8s.

Un **chart** = un dossier de templates YAML avec des variables. Au lieu d'écrire 10 fichiers YAML
à la main avec des valeurs en dur, Helm génère tout automatiquement à partir d'un seul `values.yaml`.

```
helm install mon-app ./helm/sample-app   → Helm génère et applique tous les YAML
helm upgrade mon-app ./helm/sample-app   → Met à jour sans downtime
helm rollback mon-app 1                  → Revient à la version précédente
```

---

## L'application : qu'est-ce que c'est ?

Une app **Laravel** (PHP 8.2) qui implémente un compteur :
- `GET /` → page web qui affiche la somme du compteur
- `GET /api/counter/add` → ajoute 1 au compteur (JSON)
- `GET /api/counter/count` → retourne la valeur actuelle (JSON)

Les données sont stockées dans **MySQL** dans une table `counters`.

Dans le docker-compose fourni, l'app et la DB tournaient dans des containers séparés.
On reproduit la même architecture mais dans Kubernetes, avec toutes les best practices.

---

## Structure du chart

```
helm/sample-app/
├── Chart.yaml              ← métadonnées + dépendance MySQL
├── values.yaml             ← valeurs par défaut (modifiables)
└── templates/
    ├── secret.yaml         ← Secret K8s pour les mots de passe DB
    ├── secret-app.yaml     ← Secret K8s pour la clé Laravel (APP_KEY)
    ├── deployment.yaml     ← les pods de l'application
    ├── service.yaml        ← expose l'app en interne au cluster
    ├── ingress.yaml        ← expose l'app vers l'extérieur (via nginx)
    └── migration-job.yaml  ← lance `php artisan migrate` automatiquement
```

---

## Fichier par fichier

### Chart.yaml — la carte d'identité du chart

Déclare le chart et sa **dépendance** sur `bitnami/mysql` :
```yaml
dependencies:
  - name: mysql
    version: "11.1.x"
    repository: https://charts.bitnami.com/bitnami
```
→ Helm installe automatiquement MySQL en même temps que l'app.
On n'a pas à gérer MySQL à la main — le chart Bitnami s'en occupe.

---

### values.yaml — les paramètres

Toutes les valeurs configurables au même endroit :
- image Docker à utiliser
- nombre de réplicas
- limites CPU/RAM
- host de l'ingress
- config MySQL

**On ne touche qu'à `values.yaml` pour changer le comportement du chart.**

---

### secret.yaml + secret-app.yaml — les secrets

**Pourquoi des Secrets K8s ?**
Ne jamais mettre les mots de passe directement dans un Deployment ou un ConfigMap —
ils seraient lisibles en clair. Les Secrets sont encodés en base64 et ont des permissions séparées.

```yaml
# Dans le Deployment, on référence le Secret :
env:
  - name: DB_PASSWORD
    valueFrom:
      secretKeyRef:
        name: sample-app-db-secret
        key: db-password
```

Deux secrets créés :
- `sample-app-db-secret` → mot de passe MySQL (`app_password`, `app_root_password`)
- `sample-app-app-secret` → clé Laravel (`APP_KEY`)

---

### deployment.yaml — le cœur de l'app

**replicas: 2** — deux pods en même temps pour la haute disponibilité.
Si un pod crashe, l'autre continue de servir les requêtes.

**initContainer `wait-for-db`** — avant de démarrer l'app, on attend que MySQL soit
accessible sur le port 3306. Sans ça, l'app démarrerait et crasherait immédiatement
car la DB n'est pas encore prête.

**Liveness + Readiness probes** :
- `livenessProbe` → K8s redémarre le pod si l'app ne répond plus sur `/`
- `readinessProbe` → K8s n'envoie du trafic au pod que quand il est vraiment prêt

**Affinité anti-pod** — empêche les 2 réplicas d'atterrir sur le même node.
Si kube-2 tombe, kube-1 a encore un pod qui tourne.

**resources** :
```yaml
resources:
  requests:
    cpu: "100m"      # le pod réserve 0.1 vCPU
    memory: "128Mi"
  limits:
    cpu: "500m"      # le pod ne peut pas dépasser 0.5 vCPU
    memory: "512Mi"
```
- `requests` = ce que K8s réserve pour ce pod lors du scheduling
- `limits` = le maximum autorisé (le pod est tué s'il dépasse la mémoire)

---

### service.yaml — le réseau interne

Le Service expose l'app **au sein du cluster** avec un nom DNS stable.
Sans Service, les pods sont inaccessibles (leurs IPs changent à chaque redémarrage).

```
ClusterIP → accessible uniquement depuis le cluster
→ l'Ingress s'y connecte par nom : sample-app-app:80
```

---

### ingress.yaml — l'accès externe

Crée une règle dans nginx-ingress pour router le trafic externe vers le Service :
```
Internet → nginx-ingress → Service → Pod(s)
http://app.<ip>.nip.io → sample-app-app:80
```

---

### migration-job.yaml — les migrations DB

Laravel a besoin que ses tables soient créées avant de démarrer.
`php artisan migrate --force` crée/met à jour les tables en DB.

Ce Job est un **Helm hook** : il se lance automatiquement **après** chaque `helm install`
ou `helm upgrade`, une fois que MySQL est prêt (via un initContainer).

```
helm install → MySQL démarre → Job migrate → App démarre
helm upgrade → Job migrate (si schema changé) → nouvelle version de l'app
```

---

## Comment déployer

```bash
# 1. Builder et pusher l'image Docker
cd directives/sample-app-master
docker build -t exesiga12221/sample-app:1.0.0 .
docker push exesiga12221/sample-app:1.0.0

# 2. Télécharger les dépendances Helm (MySQL)
helm dependency update helm/sample-app/

# 3. Installer le chart
helm install sample-app helm/sample-app/ -n sample-app --create-namespace

# 4. Vérifier
kubectl get pods -n sample-app
kubectl get ingress -n sample-app
```

## Mettre à jour

```bash
helm upgrade sample-app helm/sample-app/ -n sample-app
```

## Rollback

```bash
helm rollback sample-app 1 -n sample-app  # revient à la revision 1
```
