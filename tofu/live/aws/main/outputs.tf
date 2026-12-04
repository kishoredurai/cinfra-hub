output "eks_vpc_id" {
  value = local.eks_vpc_id
}

output "eks_public_subnet_ids" {
  value = local.eks_public_subnet_ids
}

output "eks_private_subnet_ids" {
  value = local.eks_private_subnet_ids
}

output "nat_gateway_ids" {
  value = one(module.eks_vpc[*].natgw_ids)
}

output "s3_gateway_endpoint_id" {
  value = one(module.eks_vpc[*].s3_gateway_endpoint_id)
}

output "instance_vpc_id" {
  value = local.instance_vpc_id
}

output "instance_subnet_id" {
  value = local.instance_subnet_id
}

output "cluster_name" {
  value = var.create_eks ? module.eks[0].cluster_name : null
}

output "cluster_endpoint" {
  value = var.create_eks ? module.eks[0].cluster_endpoint : null
}

output "cluster_certificate_authority_data" {
  value = var.create_eks ? module.eks[0].cluster_certificate_authority_data : null
}

output "cluster_security_group_id" {
  value = var.create_eks ? module.eks[0].cluster_security_group_id : null
}

output "oidc_provider_arn" {
  value = var.create_eks ? module.eks[0].oidc_provider_arn : null
}

output "configure_kubectl" {
  description = "Run this to update your local kubeconfig."
  value       = var.create_eks ? "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.eks[0].cluster_name}" : null
}

output "eks_pod_identity_addon_arn" {
  value = var.create_eks ? module.eks[0].eks_pod_identity_addon_arn : null
}

output "metrics_server_release_status" {
  value = var.create_eks ? module.eks[0].metrics_server_release_status : null
}

output "ebs_csi_driver_role_arn" {
  value = var.create_eks ? module.eks[0].ebs_csi_driver_role_arn : null
}

output "aws_load_balancer_controller_role_arn" {
  value = var.create_eks ? module.eks[0].aws_load_balancer_controller_role_arn : null
}

output "instance_id" {
  value = var.create_instance ? module.instance[0].instance_id : null
}

output "instance_public_ip" {
  value = var.create_instance ? module.instance[0].public_ip : null
}

output "instance_private_ip" {
  value = var.create_instance ? module.instance[0].private_ip : null
}

output "instance_ssh_command" {
  description = "SSH from your machine (needs instance_ssh_public_key_path, a public IP, and port 22 in instance_ingress_ports)."
  value       = var.create_instance && var.instance_ssh_public_key_path != null ? "ssh -i ${trimsuffix(pathexpand(var.instance_ssh_public_key_path), ".pub")} ${module.instance[0].ssh_user}@${module.instance[0].public_ip}" : null
}

output "instance_ssm_command" {
  description = "Shell on the instance via SSM Session Manager (needs the session-manager-plugin)."
  value       = var.create_instance && var.instance_enable_ssm ? "aws ssm start-session --region ${var.aws_region} --target ${module.instance[0].instance_id}" : null
}
