locals {
  cluster_name = coalesce(var.cluster_name, "${var.project_name}-cluster")

  # EKS network — created, given as IDs, or looked up by name (network.tf).
  eks_vpc_id = !var.create_eks ? null : (
    var.eks_create_vpc ? module.eks_vpc[0].vpc_id :
    var.eks_existing_vpc_id != null ? var.eks_existing_vpc_id :
    data.aws_vpc.eks[0].id
  )
  eks_private_subnet_ids = !var.create_eks ? [] : (
    var.eks_create_vpc ? module.eks_vpc[0].private_subnets :
    var.eks_existing_vpc_id != null ? var.eks_existing_private_subnet_ids :
    sort(data.aws_subnets.eks_private[0].ids)
  )
  eks_public_subnet_ids = !var.create_eks ? [] : (
    var.eks_create_vpc ? module.eks_vpc[0].public_subnets :
    var.eks_existing_vpc_id != null ? var.eks_existing_public_subnet_ids :
    sort(data.aws_subnets.eks_public[0].ids)
  )

  # Instance network — this stack's EKS VPC, its own VPC, given as IDs,
  # or looked up by name (network.tf).
  instance_vpc_id = !var.create_instance ? null : (
    var.instance_use_eks_vpc ? local.eks_vpc_id :
    var.instance_create_vpc ? module.instance_vpc[0].vpc_id :
    var.instance_existing_vpc_id != null ? var.instance_existing_vpc_id :
    data.aws_vpc.instance[0].id
  )
  instance_subnet_id = !var.create_instance ? null : (
    var.instance_subnet_id != null ? var.instance_subnet_id :
    var.instance_use_eks_vpc ? local.eks_public_subnet_ids[0] :
    var.instance_create_vpc ? module.instance_vpc[0].public_subnets[0] :
    sort(data.aws_subnets.instance_public[0].ids)[0]
  )

  tags = merge(var.tags, {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "terraform"
  })
}
