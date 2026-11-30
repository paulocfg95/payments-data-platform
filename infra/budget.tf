# Billing alert ("zero spend" template): email as soon as the monthly cost
# goes above 0.01 USD, so any unexpected cost is seen on the first cent.
resource "aws_budgets_budget" "zero_spend" {
  name             = "My Zero-Spend Budget"
  budget_type      = "COST"
  limit_amount     = "1.0"
  limit_unit       = "USD"
  time_unit        = "MONTHLY"
  billing_view_arn = "arn:aws:billing::${data.aws_caller_identity.current.account_id}:billingview/primary"

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 0.01
    threshold_type             = "ABSOLUTE_VALUE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [var.budget_email]
  }
}
