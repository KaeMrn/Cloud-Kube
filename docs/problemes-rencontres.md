# Problèmes rencontrés et résolutions

## 1. IPs publiques qui changent à chaque redémarrage des VMs

**Problème :** Les EC2 n'ont pas d'Elastic IP — à chaque `stop/start`, les IPs publiques changent.
Tous les configs qui référencent une IP (dex, oauth2-proxy, ingress) deviennent invalides.

**Résolution :** Toujours récupérer les IPs actuelles avant de travailler :
```bash
aws ec2 describe-instances --region eu-west-1 \
  --filters "Name=tag:Project,Values=kubequest" \
  --query "Reservations[*].Instances[*].{Name:Tags[?Key=='Name']|[0].Value,IP:PublicIpAddress}" \
  --output table
```
À terme : assigner des Elastic IPs dans Terraform pour fixer les IPs.

---

## 2. kube-2 saturé en mémoire (t3.small = 2GB)

**Problème :** kube-2 atteignait 95% de RAM avec tous les pods workload dessus.
nginx-ingress restait `Pending` faute de ressources.

**Résolution :** Upgrade de kube-2 vers `m7i-flex.large` (8GB, free tier eligible).
Impossible de changer le type à chaud avec Terraform sur un compte Free Tier
(`FreeTierRestrictionError`) — il a fallu détruire et recréer la VM, puis re-joindre
au cluster avec un nouveau token kubeadm.

---

## 3. Token kubeadm expiré

**Problème :** Après recréation de kube-2, l'ancien token `kubeadm join` était expiré (durée de vie 24h).

**Résolution :** Générer un nouveau token depuis kube-1 :
```bash
ssh ubuntu@<ip-kube-1> "kubeadm token create --print-join-command"
```

---

## 4. oauth2-proxy en CrashLoopBackOff après redémarrage des VMs

**Problème :** oauth2-proxy tentait de joindre Dex via l'URL externe
(`http://dex.<ip>.nip.io`) mais nginx-ingress tourne en NodePort — rien n'écoute sur le port 80
de l'IP publique. Résultat : `connection refused` au démarrage.

**Résolution :** Configurer oauth2-proxy pour joindre Dex **en interne** via le service K8s :
```
oidc_issuer_url = "http://dex.auth.svc.cluster.local:5556"
insecure_oidc_skip_issuer_verification = true
```
Le flag `insecure_oidc_skip_issuer_verification` est nécessaire car l'issuer dans les tokens
Dex utilise l'URL externe, mais la découverte se fait en interne.

---

## 5. OPA bloquait le local-path-provisioner

**Problème :** En installant `local-path-provisioner` (Rancher) pour le stockage dynamique,
OPA/Gatekeeper bloquait le pod car il n'avait pas de `resources.limits` définis.
Ensuite, OPA bloquait aussi le pod helper du provisioner car il utilisait `busybox` sans tag
(= équivalent `:latest`).

**Résolution :** Ajouter `local-path-storage` aux `excludedNamespaces` des deux contraintes OPA :
```bash
kubectl patch RequireResourceLimits require-resource-limits --type=merge \
  -p '{"spec":{"match":{"excludedNamespaces":[...,"local-path-storage"]}}}'
kubectl patch NoLatestTag no-latest-tag --type=merge \
  -p '{"spec":{"match":{"excludedNamespaces":[...,"local-path-storage"]}}}'
```

---

## 6. Chart bitnami/mysql — image introuvable sur Docker Hub

**Problème :** Bitnami a migré ses images Docker hors de Docker Hub fin 2023.
Le chart `bitnami/mysql v11.1.x` tentait de puller `bitnami/mysql:8.4.3-debian-12-r0`
qui n'existe plus sur `docker.io` → `ImagePullBackOff`.

**Résolution :** Remplacer la dépendance bitnami par un template MySQL maison
utilisant l'image officielle `mysql:8.0` (toujours disponible sur Docker Hub).
Avantage : contrôle total, pas de dépendance externe instable.

---

## 7. Conflit lors des helm install/uninstall

**Problème :** Après `helm uninstall`, certaines ressources (StatefulSet, Service MySQL)
persistaient car le namespace n'était pas supprimé. Les `helm install` suivants échouaient
avec `already exists`.

**Résolution :** Supprimer le namespace entier pour repartir proprement :
```bash
kubectl delete namespace sample-app --wait=true
helm install sample-app ./helm/sample-app -n sample-app --create-namespace
```

---

## 8. Image Docker en arm64 au lieu de amd64

**Problème :** Le Mac M2 (architecture ARM) buildait une image `arm64`.
Les EC2 AWS tournent en `x86_64` (amd64) → `exec format error` au démarrage des pods.

**Résolution :** Builder l'image directement depuis **kube-1** (EC2 x86_64) en y installant Docker :
```bash
# Installer Docker sur kube-1
curl -fsSL https://get.docker.com | sh

# Builder et pusher depuis kube-1 (architecture native x86_64)
docker build -t exesiga12221/sample-app:1.0.1 /tmp/sample-app-src/
docker push exesiga12221/sample-app:1.0.1
```
Alternative future : utiliser `docker buildx build --platform linux/amd64` en local.

---

## 9. Cache d'image sur les nodes (image arm64 mise en cache)

**Problème :** Après avoir pushé la bonne image en `1.0.0`, les pods utilisaient encore
l'ancienne image arm64 en cache sur les nodes (`imagePullPolicy: IfNotPresent`).

**Résolution :** Pousser sous un nouveau tag (`1.0.1`) pour forcer le re-pull :
```bash
docker tag exesiga12221/sample-app:1.0.0 exesiga12221/sample-app:1.0.1
docker push exesiga12221/sample-app:1.0.1
```
Mettre à jour `values.yaml` et faire `helm upgrade`.

---

## Problèmes connus non résolus

- Les ingress `auth` (dex, oauth2-proxy) et `grafana` ont encore l'ancienne IP
  (`108.129.168.254`) dans leur Host — à mettre à jour si on a besoin d'y accéder
  par URL. Fonctionne quand même car le routing nginx est basé sur le Host header,
  mais les URLs sont incorrectes.
