variable "aws_region" {
  description = "Région AWS"
  type        = string
  default     = "eu-west-1"
}

variable "public_key_path" {
  description = "Chemin vers ta clé publique SSH"
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "instance_type_kube" {
  description = "Type d'instance pour les noeuds Kubernetes (control plane + worker)"
  type        = string
  default     = "t3.small" # 2 vCPU, 2 GB RAM — minimum viable pour kubeadm
}

variable "instance_type_kube2" {
  description = "Type d'instance pour le worker node kube-2"
  type        = string
  default     = "m7i-flex.large" # 2 vCPU, 8 GB RAM — free tier eligible
}

variable "instance_type_small" {
  description = "Type d'instance pour ingress et monitoring"
  type        = string
  default     = "t3.micro" # 2 vCPU, 1 GB RAM — suffisant pour nginx et monitoring léger
}
