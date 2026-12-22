# Esempio completo: usa tutti i moduli insieme per un piccolo ambiente di lab sicuro.
#
# Prima di applicare:
#   1. copia terraform.tfvars.example in terraform.tfvars e compila i valori
#   2. terraform init
#   3. terraform plan        (leggi che cosa verrebbe creato)
#   4. terraform apply
#   5. terraform destroy     (quando hai finito, per non pagare NAT e istanza)

terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.region
}

locals {
  tags = {
    Project     = var.project
    Environment = "lab"
    ManagedBy   = "terraform"
  }
}

module "network" {
  source             = "../../modules/network"
  name               = var.project
  cidr_block         = "10.20.0.0/16"
  az_count           = 2
  single_nat_gateway = true # un solo NAT: piu' economico, adatto al lab
  tags               = local.tags
}

module "iam_baseline" {
  source                  = "../../modules/iam-baseline"
  minimum_password_length = 14
  create_mfa_group        = true
}

# Block Public Access a livello di ACCOUNT: vale per tutti i bucket, anche quelli
# creati in futuro a mano o da altri strumenti. Il modulo secure-bucket lo imposta sul
# singolo bucket; questo chiude il resto. aws-security-audit lo controlla (s3control).
resource "aws_s3_account_public_access_block" "this" {
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

module "logs_bucket" {
  source        = "../../modules/secure-bucket"
  bucket_name   = "${var.project}-logs-${var.bucket_suffix}"
  versioning    = true
  force_destroy = true # lab: permette terraform destroy anche con oggetti dentro
  tags          = local.tags
}

module "app_server" {
  source        = "../../modules/ec2-ssm"
  name          = "${var.project}-app"
  vpc_id        = module.network.vpc_id
  subnet_id     = module.network.private_subnet_ids[0] # subnet privata: niente IP pubblico
  instance_type = "t3.micro"
  tags          = local.tags
}

module "budget" {
  source                     = "../../modules/budget-alert"
  name                       = "${var.project}-budget"
  monthly_limit              = var.monthly_budget
  emails                     = var.budget_emails
  forecast_threshold_percent = 80
  actual_threshold_percent   = 100
}
