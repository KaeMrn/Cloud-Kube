# Étape 1 — Provisionning Terraform

## Ce qu'on a fait

Créé 4 VMs EC2 sur AWS avec Terraform (`main.tf`, `variable.tf`, `outputs.tf`, `provider.tf`).

## Pourquoi Terraform

Infrastructure as Code : on peut détruire et recréer les 4 VMs en une commande.
Le `terraform.tfstate` garde la correspondance entre le code et les ressources AWS réelles.

## Ce qui est créé

### Security Group (`kubequest-sg`)
Un seul security group partagé entre les 4 VMs, avec les ports ouverts :

| Port(s)       | Protocole | Pourquoi                                      |
|---------------|-----------|-----------------------------------------------|
| 22            | TCP       | SSH depuis ta machine                         |
| 80 / 443      | TCP       | HTTP/HTTPS pour les ingress et dashboards     |
| 6443          | TCP       | API Server Kubernetes (kubectl à distance)    |
| 30000–32767   | TCP       | NodePort : services exposés hors du cluster   |
| all (self)    | all       | Trafic libre entre les 4 VMs (réseau interne) |

### Instances EC2

- **kube-1** (t3.small, 20 GB) — control plane K8s
- **kube-2** (t3.small, 20 GB) — worker node
- **ingress** (t3.small, 15 GB) — dédiée nginx / load balancer
- **monitoring** (t3.small, 30 GB) — dédiée Prometheus + Loki (plus de disque car stockage de métriques)

### Clé SSH
La clé publique locale (`~/.ssh/id_ed25519.pub`) est uploadée sur AWS.
Accès : `ssh ubuntu@<ip-publique>`

## Commandes utilisées

```bash
terraform init      # télécharge le provider AWS
terraform plan      # prévisualise ce qui sera créé
terraform apply     # crée les ressources sur AWS
terraform output    # affiche les IPs publiques
```

## Fichiers importants

- `main.tf` — ressources AWS (EC2, security group, clé SSH)
- `variable.tf` — variables (type d'instance, région, chemin de la clé)
- `outputs.tf` — affiche les IPs après `apply`
- `provider.tf` — configure le provider AWS (région eu-west-1)
- `terraform.tfstate` — état courant (**ne pas supprimer, ne pas commiter si sensible**)
