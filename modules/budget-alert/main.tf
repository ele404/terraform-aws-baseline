# modules/budget-alert - un avviso di spesa. Manda un'email quando la spesa prevista
# o effettiva del mese supera una soglia. In un lab e' la rete di sicurezza che evita
# bollette a sorpresa (un NAT gateway o una istanza dimenticata costano ogni ora).

terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

resource "aws_budgets_budget" "this" {
  name         = var.name
  budget_type  = "COST"
  limit_amount = var.monthly_limit
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  # Avviso quando la spesa PREVISTA per il mese supera la soglia (preavviso).
  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = var.forecast_threshold_percent
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = var.emails
  }

  # Avviso quando la spesa EFFETTIVA supera la soglia (ormai ci sei).
  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = var.actual_threshold_percent
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = var.emails
  }
}
