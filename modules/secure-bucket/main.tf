# modules/secure-bucket - un bucket S3 con le protezioni predefinite che S3 non mette da solo:
#   * Block Public Access (tutti e quattro gli interruttori)
#   * cifratura a riposo (SSE-S3, o KMS se passi una chiave)
#   * versioning
#   * una bucket policy che rifiuta le richieste non in HTTPS
#
# E' il contrario del bucket pubblico per sbaglio che aws-security-audit segnala.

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
  tags = merge(var.tags, { Module = "secure-bucket" })
}

# Server access logging non attivo: richiede un secondo bucket dedicato ai log.
# Per un bucket di lab basta CloudTrail; in produzione va attivato (vedi il README).
#tfsec:ignore:aws-s3-enable-bucket-logging
resource "aws_s3_bucket" "this" {
  #checkov:skip=CKV_AWS_18:access logging needs a second bucket; CloudTrail covers a lab bucket (README)
  #checkov:skip=CKV_AWS_144:cross-region replication doubles the cost; not needed for a lab (README)
  #checkov:skip=CKV2_AWS_62:event notifications are not needed by this module (README)
  bucket        = var.bucket_name
  force_destroy = var.force_destroy # true solo nei lab: permette di distruggere un bucket non vuoto
  tags          = local.tags
}

# Nessun accesso pubblico, a nessun livello.
resource "aws_s3_bucket_public_access_block" "this" {
  bucket                  = aws_s3_bucket.this.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

# Cifratura a riposo. Senza una chiave KMS usa SSE-S3 (AES256), gestita da AWS.
resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
  bucket = aws_s3_bucket.this.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = var.kms_key_arn == null ? "AES256" : "aws:kms"
      kms_master_key_id = var.kms_key_arn
    }
    bucket_key_enabled = var.kms_key_arn != null
  }
}

resource "aws_s3_bucket_versioning" "this" {
  bucket = aws_s3_bucket.this.id
  versioning_configuration {
    status = var.versioning ? "Enabled" : "Suspended"
  }
}

# Rifiuta ogni richiesta che non viaggia su HTTPS.
data "aws_iam_policy_document" "tls_only" {
  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.this.arn, "${aws_s3_bucket.this.arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "this" {
  bucket = aws_s3_bucket.this.id
  policy = data.aws_iam_policy_document.tls_only.json

  # La policy dipende dal blocco degli accessi pubblici: lo applichiamo prima,
  # cosi' non c'e' mai una finestra in cui il bucket e' senza protezione.
  depends_on = [aws_s3_bucket_public_access_block.this]
}

# Pulizia automatica: le versioni vecchie scadono e i caricamenti a meta' vengono
# cancellati. Senza questa regola il versioning tiene tutto per sempre (e si paga).
resource "aws_s3_bucket_lifecycle_configuration" "this" {
  bucket = aws_s3_bucket.this.id

  rule {
    id     = "cleanup"
    status = "Enabled"

    filter {}

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }

    dynamic "noncurrent_version_expiration" {
      for_each = var.noncurrent_version_expiration_days == null ? [] : [var.noncurrent_version_expiration_days]
      content {
        noncurrent_days = noncurrent_version_expiration.value
      }
    }
  }

  depends_on = [aws_s3_bucket_versioning.this]
}
