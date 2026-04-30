variable "aws_region" {
  description = "Région AWS"
  type        = string
  default     = "eu-west-1"
}

variable "public_key" {
  description = "Contenu de la clé publique SSH (cat ~/.ssh/id_ed25519.pub)"
  type        = string
  default     = ""
}

variable "instance_type_kube" {
  description = "Type d'instance pour le control plane (kube-1)"
  type        = string
  default     = "t3.medium" # 2 vCPU, 4 GB RAM — stable pour kubeadm + ArgoCD
}

variable "instance_type_kube2" {
  description = "Type d'instance pour le worker node kube-2"
  type        = string
  default     = "t3.medium" # 2 vCPU, 4 GB RAM — worker général équilibré
}

variable "instance_type_small" {
  description = "Type d'instance pour ingress et monitoring"
  type        = string
  default     = "t3.small" # 2 vCPU, 2 GB RAM — suffisant pour nginx + prometheus léger
}
