output "budget_name" {
  description = "The budget name."
  value       = aws_budgets_budget.this.name
}
