# Commandes utiles — KubeQuest

## Gestion des VMs EC2

### Allumer les 4 VMs
```bash
aws ec2 start-instances --region eu-west-1 \
  --instance-ids i-03ab73fc1aaa84c64 i-0ad49517f07f32edb i-040f073bee87b8b36 i-00ce1058bcc11b72c
```

### Éteindre les 4 VMs (faire avant de dormir !)
```bash
aws ec2 stop-instances --region eu-west-1 \
  --instance-ids i-03ab73fc1aaa84c64 i-0ad49517f07f32edb i-040f073bee87b8b36 i-00ce1058bcc11b72c
```

### Voir les IPs actuelles (changent à chaque redémarrage)
```bash
aws ec2 describe-instances --region eu-west-1 \
  --filters "Name=tag:Project,Values=kubequest" \
  --query "Reservations[*].Instances[*].{Name:Tags[?Key=='Name']|[0].Value,IP:PublicIpAddress,State:State.Name}" \
  --output table
```

### Attendre que les VMs soient prêtes puis afficher les IPs
```bash
aws ec2 wait instance-running --region eu-west-1 \
  --instance-ids i-03ab73fc1aaa84c64 i-0ad49517f07f32edb i-040f073bee87b8b36 i-00ce1058bcc11b72c && \
aws ec2 describe-instances --region eu-west-1 \
  --instance-ids i-03ab73fc1aaa84c64 i-0ad49517f07f32edb i-040f073bee87b8b36 i-00ce1058bcc11b72c \
  --query "Reservations[*].Instances[*].{Name:Tags[?Key=='Name']|[0].Value,IP:PublicIpAddress}" \
  --output table
```

## IDs des instances (fixes, ne changent pas)

| Nom        | Instance ID           | Rôle          |
|------------|-----------------------|---------------|
| kube-1     | i-00ce1058bcc11b72c   | Control plane |
| kube-2     | i-0ad49517f07f32edb   | Worker        |
| ingress    | i-03ab73fc1aaa84c64   | Ingress VM    |
| monitoring | i-040f073bee87b8b36   | Monitoring VM |

## SSH

```bash
# Toujours récupérer la nouvelle IP avant de se connecter
KUBE1=$(aws ec2 describe-instances --region eu-west-1 --instance-ids i-00ce1058bcc11b72c \
  --query "Reservations[0].Instances[0].PublicIpAddress" --output text)

ssh ubuntu@$KUBE1
```

## Vérification du cluster

### État des nodes
```bash
ssh ubuntu@<ip-kube-1> "kubectl get nodes -o wide"
```

### Check global — pods pas Running
```bash
ssh ubuntu@<ip-kube-1> "kubectl get pods -A | grep -v Running"
```

### Check complet tous les pods
```bash
ssh ubuntu@<ip-kube-1> "kubectl get pods -A"
```

### Ressources consommées par node
```bash
ssh ubuntu@<ip-kube-1> "kubectl top nodes"
```

## Déploiement

### Appliquer les composants Kustomize
```bash
kubectl apply -k components/nginx-ingress/
kubectl apply -k components/dashboard/
kubectl apply -k components/opa/
```

### Régénérer un token kubeadm join (expire après 24h)
```bash
ssh ubuntu@<ip-kube-1> "kubeadm token create --print-join-command"
```

## Helm

### Lister les releases installées
```bash
ssh ubuntu@<ip-kube-1> "helm list -A"
```

### Mettre à jour une release avec un nouveau values.yaml
```bash
# Copier le fichier sur kube-1 puis upgrader
scp components/monitoring/values.yaml ubuntu@<ip-kube-1>:/tmp/
ssh ubuntu@<ip-kube-1> "helm upgrade prometheus prometheus-community/kube-prometheus-stack -n monitoring -f /tmp/values.yaml"
```
