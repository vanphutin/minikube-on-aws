provider "aws" {
  region = var.aws_region
}

# S3 Bucket for Kubeconfig transfer
resource "aws_s3_bucket" "kubeconfig" {
  bucket_prefix = "minikube-kubeconfig-"
  force_destroy = true
  tags          = var.tags
}

# Block public access to the bucket for security
resource "aws_s3_bucket_public_access_block" "kubeconfig" {
  bucket = aws_s3_bucket.kubeconfig.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Networking Module
module "networking" {
  source   = "./modules/networking"
  tags     = var.tags
}

# Load Balancer Module
module "load_balancer" {
  source            = "./modules/load_balancer"
  vpc_id            = module.networking.vpc_id
  public_subnet_ids = module.networking.public_subnet_ids
  tags              = var.tags
}

# Compute Module
module "compute" {
  source                = "./modules/compute"
  vpc_id                = module.networking.vpc_id
  subnet_id             = module.networking.public_subnet_1_id
  s3_bucket_name        = aws_s3_bucket.kubeconfig.id
  alb_security_group_id = module.load_balancer.alb_security_group_id
  aws_region            = var.aws_region
  tags                  = var.tags
}

# Attach EC2 to ALB Target Group at NodePort 30080
resource "aws_lb_target_group_attachment" "minikube" {
  target_group_arn = module.load_balancer.target_group_arn
  target_id        = module.compute.instance_id
  port             = 30080
}

# Wait for Minikube boot and kubeconfig upload, then download it locally.
# The app (nginx on NodePort 30080) is deployed by user_data.sh on the EC2 instance.
# The kubeconfig is fetched here only for optional local kubectl access post-apply.
resource "null_resource" "wait_and_fetch_kubeconfig" {
  depends_on = [module.compute]

  provisioner "local-exec" {
    interpreter = ["powershell", "-ExecutionPolicy", "Bypass", "-Command"]
    command     = <<EOF
$bucket = "${aws_s3_bucket.kubeconfig.id}"
$region = "${var.aws_region}"
$i = 0
while ($i -lt 60) {
    $result = aws s3 ls "s3://$bucket/kubeconfig" 2>&1
    if ($LASTEXITCODE -eq 0) {
        Write-Host "Kubeconfig found in S3! Downloading..."
        aws s3 cp "s3://$bucket/kubeconfig" "./kubeconfig.yaml" --region $region
        Write-Host "Done. kubectl is ready to use with --kubeconfig=./kubeconfig.yaml"
        exit 0
    }
    Write-Host "Waiting for kubeconfig... attempt $i / 60"
    Start-Sleep -Seconds 10
    $i++
}
Write-Host "ERROR: kubeconfig not found after 10 minutes"
exit 1
EOF
  }
}
