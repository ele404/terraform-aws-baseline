# modules/ec2-ssm - una istanza EC2 che si amministra con Systems Manager (SSM),
# senza chiavi SSH e senza porta 22 aperta.
#
# Protezioni predefinite:
#   * nessun IP pubblico; sta in una subnet privata
#   * IMDSv2 obbligatorio (http_tokens = required): blocca il furto delle
#     credenziali del ruolo tramite SSRF, la causa di molte fughe su EC2
#   * disco radice cifrato
#   * security group senza regole in ingresso (SSM non ne ha bisogno)
#   * ruolo IAM con la sola policy gestita da AWS per SSM

terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

locals {
  tags = merge(var.tags, { Module = "ec2-ssm" })
}

# AMI Amazon Linux 2023 piu' recente, se non ne passi una esplicita.
data "aws_ami" "al2023" {
  count       = var.ami_id == null ? 1 : 0
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }
  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
}

# Ruolo che l'istanza assume, con la policy gestita per l'agente SSM.
resource "aws_iam_role" "this" {
  name = "${var.name}-ssm"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
  tags = local.tags
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.this.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "this" {
  name = "${var.name}-ssm"
  role = aws_iam_role.this.name
}

# Security group senza regole in ingresso. SSM lavora via connessioni in uscita
# dall'agente, quindi non serve aprire nulla. In uscita: solo HTTPS, che basta sia
# all'agente SSM sia agli aggiornamenti dei pacchetti di Amazon Linux.
resource "aws_security_group" "this" {
  name        = "${var.name}-ssm"
  description = "No inbound; SSM uses outbound only"
  vpc_id      = var.vpc_id
  tags        = merge(local.tags, { Name = "${var.name}-ssm" })

  # Verso internet perche' gli endpoint pubblici di SSM sono li'. Per chiudere anche
  # questo servono i VPC endpoint (ssm, ssmmessages, ec2messages): circa 7 USD al mese
  # l'uno, troppo per un account di studio. Scelta documentata nel README.
  #tfsec:ignore:aws-ec2-no-public-egress-sgr
  egress {
    description = "HTTPS only: SSM endpoints and package updates"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_instance" "this" {
  #checkov:skip=CKV_AWS_126:detailed monitoring is paid (about 2 USD per instance per month); basic monitoring is on
  #checkov:skip=CKV_AWS_135:t3 instances are EBS-optimized by default; forcing it breaks t2.micro (free tier)
  ami                    = var.ami_id == null ? data.aws_ami.al2023[0].id : var.ami_id
  instance_type          = var.instance_type
  subnet_id              = var.subnet_id
  vpc_security_group_ids = [aws_security_group.this.id]
  iam_instance_profile   = aws_iam_instance_profile.this.name

  # Nessun IP pubblico: raggiungibile solo dalla VPC e amministrata via SSM.
  associate_public_ip_address = false

  # IMDSv2 obbligatorio: i token sono richiesti, l'accesso ai metadati via IMDSv1 e' negato.
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    encrypted   = true
    volume_size = var.root_volume_size
    volume_type = "gp3"
  }

  tags = merge(local.tags, { Name = var.name })
}
