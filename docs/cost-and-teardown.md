# Cost and teardown

Running this costs money. Not much for a few hours, but a surprise if you forget it for a month. This page is the honest accounting.

## What costs money

| Resource | Roughly | Notes |
|---|---|---|
| NAT gateway | an hourly charge **plus** a charge per GB processed | The main cost. One per NAT gateway, billed whether or not traffic flows. |
| Elastic IP for the NAT | small hourly charge while allocated | |
| EC2 instance (t3.micro) | an hourly charge | Free-tier eligible on a new account for a limited amount per month. |
| EBS root volume | small monthly charge per GB | 8 GB gp3 is a few cents. |
| S3 bucket | pay for what you store and request | An empty bucket is effectively free. |
| Budget alert, IAM, VPC, subnets | free | |

I am not putting exact dollar figures here because AWS prices change and vary by region. Check the AWS pricing pages for your region, or the Cost Explorer after a day.

The point: an **idle** environment still costs money, mostly because of the NAT gateway. The hourly charges do not stop when you stop using it; they stop when you destroy it.

## Keeping the cost down

- `single_nat_gateway = true` (the example's default) uses one NAT gateway for the whole VPC instead of one per availability zone. Less resilient, much cheaper. Fine for a lab.
- The `budget-alert` module emails you when the forecast passes 80% of your limit and when actual spend passes 100%. Set a low limit (the example uses $10) so the warning comes early.
- If you only need the instance, not outbound internet from private subnets, you can skip the NAT gateway entirely (that would be a small change to the network module, noted as a future improvement).

## Teardown checklist

When you finish a session:

```
cd examples/complete
terraform destroy
```

Then confirm nothing is left:

- [ ] `terraform destroy` finished without errors.
- [ ] In the console or CLI, check that the NAT gateway is gone (this is the expensive one).
- [ ] Check there is no leftover Elastic IP (an unattached EIP has a small hourly charge).
- [ ] The S3 bucket is created with `force_destroy = true` in the example, so `destroy` removes it even with objects inside. Outside a lab, set that to false.

My [aws-cost-sentinel](https://github.com/ele404) idea (in my roadmap) is a script to find exactly these leftovers automatically. Until then, the checklist above is the manual version.

## Why a budget alert is the first thing to set up

The most common "I got a scary AWS bill" story is a resource left running after a tutorial. A budget alert does not stop the spend, but it tells you within a day instead of at the end of the month. On a learning account it is the single most useful safety net, which is why it is a module here and the example turns it on.
