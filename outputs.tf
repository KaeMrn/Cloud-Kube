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

output "ssh_commands" {
  description = "Commandes SSH pour se connecter à chaque machine"
  value = {
    kube1      = "ssh ubuntu@${aws_instance.kube1.public_ip}"
    kube2      = "ssh ubuntu@${aws_instance.kube2.public_ip}"
    ingress    = "ssh ubuntu@${aws_instance.ingress.public_ip}"
    monitoring = "ssh ubuntu@${aws_instance.monitoring.public_ip}"
  }
}
