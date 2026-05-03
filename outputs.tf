output "kube1_public_ip" {
  description = "IP publique de kube-1 (control plane)"
  value       = aws_instance.kube1.public_ip
}

output "kube2_public_ip" {
  description = "IP publique de kube-2 (worker)"
  value       = aws_instance.kube2.public_ip
}

output "ingress_public_ip" {
  description = "IP publique du noeud ingress"
  value       = aws_instance.ingress.public_ip
}

output "monitoring_public_ip" {
  description = "IP publique du noeud monitoring"
  value       = aws_instance.monitoring.public_ip
}

output "kube1_instance_id" {
  description = "ID de l'instance kube-1"
  value       = aws_instance.kube1.id
}

output "kube2_instance_id" {
  description = "ID de l'instance kube-2"
  value       = aws_instance.kube2.id
}

output "ingress_instance_id" {
  description = "ID de l'instance ingress"
  value       = aws_instance.ingress.id
}

output "monitoring_instance_id" {
  description = "ID de l'instance monitoring"
  value       = aws_instance.monitoring.id
}

output "ssh_commands" {
  description = "Commandes SSH pour se connecter à chaque machine"
  value = {
    kube1      = "ssh ubuntu@${aws_instance.kube1.public_ip}"
    kube2      = "ssh ubuntu@${aws_instance.kube2.public_ip}"
    ingress    = "ssh ubuntu@${aws_instance.ingress.public_ip}"
    monitoring = "ssh ubuntu@${aws_instance.monitoring.public_ip}"
  }
}
