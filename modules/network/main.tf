# modules/network - una VPC con subnet pubbliche e private su piu' zone di disponibilita'.
#
# Le subnet private non hanno rotta diretta verso internet: escono attraverso un
# NAT gateway, cosi' le istanze possono scaricare aggiornamenti ma non sono
# raggiungibili dall'esterno. Il NAT gateway ha un costo orario: con
# single_nat_gateway = true se ne usa uno solo per tutta la VPC (piu' economico,
# meno resiliente), adatto a un lab.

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
  # Un nome coerente su tutte le risorse, e i tag comuni.
  name = var.name
  azs  = slice(data.aws_availability_zones.available.names, 0, var.az_count)
  tags = merge(var.tags, { Module = "network" })
}

data "aws_availability_zones" "available" {
  #checkov:skip=CKV_AWS_394:only the first az_count zones are used (slice in locals), so a new zone does not change the result
  state = "available"
  # Solo le zone "normali" della regione: esclude Local Zone e Wavelength (se attivate
  # sull'account), dove NAT gateway e molti tipi di istanza non esistono.
  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

# Niente VPC Flow Logs di default: su un account di studio costano (ingestione in
# CloudWatch) piu' di quanto servano. In produzione vanno attivati; vedi il README.
#tfsec:ignore:aws-ec2-require-vpc-flow-logs-for-all-vpcs
resource "aws_vpc" "this" {
  #checkov:skip=CKV2_AWS_11:flow logs off on a study account for cost, documented in the README
  cidr_block           = var.cidr_block
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = merge(local.tags, { Name = local.name })
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
  tags   = merge(local.tags, { Name = local.name })
}

# Subnet pubbliche: una per zona di disponibilita'.
resource "aws_subnet" "public" {
  count                   = var.az_count
  vpc_id                  = aws_vpc.this.id
  cidr_block              = cidrsubnet(var.cidr_block, 4, count.index)
  availability_zone       = local.azs[count.index]
  map_public_ip_on_launch = false # niente IP pubblico automatico: lo si decide per istanza
  tags                    = merge(local.tags, { Name = "${local.name}-public-${count.index + 1}", Tier = "public" })
}

# Subnet private: una per zona di disponibilita', spostate piu' avanti nello spazio di indirizzi.
resource "aws_subnet" "private" {
  count             = var.az_count
  vpc_id            = aws_vpc.this.id
  cidr_block        = cidrsubnet(var.cidr_block, 4, count.index + var.az_count)
  availability_zone = local.azs[count.index]
  tags              = merge(local.tags, { Name = "${local.name}-private-${count.index + 1}", Tier = "private" })
}

# Tabella di routing pubblica: rotta predefinita verso l'internet gateway.
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id
  tags   = merge(local.tags, { Name = "${local.name}-public" })
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this.id
}

resource "aws_route_table_association" "public" {
  count          = var.az_count
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# NAT gateway (uno solo se single_nat_gateway, altrimenti uno per zona).
resource "aws_eip" "nat" {
  count  = var.single_nat_gateway ? 1 : var.az_count
  domain = "vpc"
  tags   = merge(local.tags, { Name = "${local.name}-nat-${count.index + 1}" })
}

resource "aws_nat_gateway" "this" {
  count         = var.single_nat_gateway ? 1 : var.az_count
  allocation_id = aws_eip.nat[count.index].id
  subnet_id     = aws_subnet.public[count.index].id
  tags          = merge(local.tags, { Name = "${local.name}-nat-${count.index + 1}" })
  depends_on    = [aws_internet_gateway.this]
}

# Tabelle di routing private: rotta predefinita verso il NAT gateway.
resource "aws_route_table" "private" {
  count  = var.az_count
  vpc_id = aws_vpc.this.id
  tags   = merge(local.tags, { Name = "${local.name}-private-${count.index + 1}" })
}

resource "aws_route" "private_nat" {
  count                  = var.az_count
  route_table_id         = aws_route_table.private[count.index].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = var.single_nat_gateway ? aws_nat_gateway.this[0].id : aws_nat_gateway.this[count.index].id
}

resource "aws_route_table_association" "private" {
  count          = var.az_count
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private[count.index].id
}

# Il security group "default" che AWS crea con ogni VPC permette il traffico fra i suoi
# membri e tutto in uscita. Lo prendiamo in gestione SENZA regole: una risorsa finita
# per sbaglio nel gruppo di default non ottiene nulla (controllo CIS sul default SG).
resource "aws_default_security_group" "this" {
  vpc_id = aws_vpc.this.id
  tags   = merge(local.tags, { Name = "${local.name}-default-no-rules" })
}
