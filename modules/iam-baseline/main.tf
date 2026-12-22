# modules/iam-baseline - impostazioni IAM di base per l'account:
#   * una password policy robusta
#   * un gruppo "require-mfa" con una policy che nega quasi tutto finche'
#     l'utente non si e' autenticato con MFA
#
# Sono le due cose che aws-security-audit controlla piu' spesso: password deboli
# e utenti senza MFA.

terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

resource "aws_iam_account_password_policy" "this" {
  minimum_password_length        = var.minimum_password_length
  require_lowercase_characters   = true
  require_uppercase_characters   = true
  require_numbers                = true
  require_symbols                = true
  allow_users_to_change_password = true
  max_password_age               = var.max_password_age
  password_reuse_prevention      = var.password_reuse_prevention
}

# Gruppo i cui membri devono usare MFA. La policy nega ogni azione (tranne quelle
# che servono a configurare la propria MFA) quando la richiesta non e' autenticata
# con MFA. E' il meccanismo consigliato da AWS per imporre l'MFA.
resource "aws_iam_group" "require_mfa" {
  count = var.create_mfa_group ? 1 : 0
  name  = var.mfa_group_name
}

# Account e partizione correnti: gli ARN della policy valgono solo per questo account.
data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

locals {
  iam_arn_prefix = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}"
}

# Segue la policy di esempio ufficiale di AWS "Allows MFA-authenticated IAM users to
# manage their own MFA device" (IAM User Guide). Ogni azione e' limitata all'utente
# stesso (${aws:username}): nessuno puo' toccare la MFA o la password di un altro.
data "aws_iam_policy_document" "require_mfa" {
  # Unica azione che non accetta un ARN specifico: AWS richiede "*".
  #tfsec:ignore:aws-iam-no-policy-wildcards
  statement {
    sid       = "AllowViewAccountInfo"
    effect    = "Allow"
    actions   = ["iam:ListVirtualMFADevices", "iam:GetAccountPasswordPolicy"]
    resources = ["*"]
  }

  # Creare il proprio dispositivo MFA virtuale. Il nome e' libero (come nell'esempio
  # AWS): l'abbinamento all'utente lo fa EnableMFADevice, che e' limitato a se stessi.
  #tfsec:ignore:aws-iam-no-policy-wildcards
  statement {
    sid       = "AllowManageOwnVirtualMFADevice"
    effect    = "Allow"
    actions   = ["iam:CreateVirtualMFADevice"]
    resources = ["${local.iam_arn_prefix}:mfa/*"]
  }

  # Attivare, sincronizzare e vedere la propria MFA; cambiare la propria password.
  # DeactivateMFADevice e ChangePassword richiedono comunque una sessione con MFA,
  # perche' non sono tra le eccezioni del Deny qui sotto.
  statement {
    sid    = "AllowManageOwnUserMFAAndPassword"
    effect = "Allow"
    actions = [
      "iam:DeactivateMFADevice",
      "iam:EnableMFADevice",
      "iam:GetUser",
      "iam:GetMFADevice",
      "iam:ListMFADevices",
      "iam:ResyncMFADevice",
      "iam:ChangePassword",
    ]
    resources = ["${local.iam_arn_prefix}:user/$${aws:username}"]
  }

  # Nega tutto il resto finche' la sessione non e' autenticata con MFA. Le eccezioni
  # sono solo cio' che serve per attivare la prima MFA. Come consiglia AWS, il cambio
  # password NON e' tra le eccezioni: crea gli utenti senza "password reset required",
  # altrimenti al primo accesso restano bloccati prima di aver attivato l'MFA.
  statement {
    sid    = "DenyAllExceptListedIfNoMFA"
    effect = "Deny"
    not_actions = [
      "iam:CreateVirtualMFADevice",
      "iam:EnableMFADevice",
      "iam:GetUser",
      "iam:ListMFADevices",
      "iam:ListVirtualMFADevices",
      "iam:ResyncMFADevice",
      "sts:GetSessionToken",
    ]
    resources = ["*"]

    condition {
      test     = "BoolIfExists"
      variable = "aws:MultiFactorAuthPresent"
      values   = ["false"]
    }
  }
}

resource "aws_iam_group_policy" "require_mfa" {
  count  = var.create_mfa_group ? 1 : 0
  name   = "require-mfa"
  group  = aws_iam_group.require_mfa[0].id
  policy = data.aws_iam_policy_document.require_mfa.json
}
