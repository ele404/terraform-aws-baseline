# terraform-aws-baseline

Terraform modules for a small, secure-by-default AWS environment: a VPC with public and private subnets, S3 buckets that cannot be public, EC2 instances with no SSH and no public IP, IAM password and MFA baselines, and a budget alert. Plus a complete example that wires them together.

These are the opposite of the misconfigurations my [aws-security-audit](https://github.com/ele404/aws-security-audit) tool looks for: the bucket here has Block Public Access on, the instance uses IMDSv2, the IAM module enforces MFA. Built after the Terraform course in my plan, to show infrastructure as code with security built in.

## Modules

| Module | What it creates | Secure defaults |
|---|---|---|
| `network` | VPC, public/private subnets across AZs, NAT gateway | Private subnets have no direct inbound from the internet; no auto public IPs |
| `secure-bucket` | An S3 bucket | Block Public Access (all four), encryption at rest, versioning, TLS-only bucket policy |
| `ec2-ssm` | An EC2 instance managed by SSM | No SSH, no public IP, IMDSv2 required, encrypted root volume, no inbound rules |
| `iam-baseline` | Account password policy and a require-MFA group | Strong password policy; a group that denies everything until MFA is used |
| `budget-alert` | A monthly cost budget | Email alerts on forecast and actual spend |

## Architecture (the example)

```mermaid
flowchart TB
  igw[Internet Gateway]
  subgraph VPC[VPC 10.20.0.0/16]
    subgraph Public[Public subnets]
      nat[NAT Gateway]
    end
    subgraph Private[Private subnets]
      ec2[EC2 app server - no public IP, SSM only]
    end
  end
  internet((Internet)) --- igw --- Public
  nat --- Private
  ec2 -. outbound via NAT .-> nat
  admin((You)) -. SSM session, no SSH .-> ec2
  s3[(Secure S3 bucket - private, encrypted)]
```

## Requirements

- Terraform 1.5 or newer
- AWS provider 5.x (pinned in each module)
- AWS credentials with permission to create these resources (for a lab, an admin or power-user role)

## Using a module

```hcl
module "logs" {
  source      = "github.com/ele404/terraform-aws-baseline//modules/secure-bucket"
  bucket_name = "my-unique-logs-bucket-123456"
}
```

Each module has its own `variables.tf` (inputs) and `outputs.tf` (what it returns). Read those for the full list.

## The complete example

[examples/complete](examples/complete) uses every module for a small lab environment.

```
cd examples/complete
cp terraform.tfvars.example terraform.tfvars   # then edit it
terraform init
terraform plan      # read what would be created
terraform apply
# ... use it ...
terraform destroy   # when done
```

## Cost and teardown

This is not free to run. The NAT gateway and the EC2 instance cost money **per hour**, whether or not you use them. Full breakdown and the teardown checklist in [docs/cost-and-teardown.md](docs/cost-and-teardown.md). Short version:

- The `budget-alert` module emails you before the bill grows.
- Run `terraform destroy` when you finish. The biggest surprise bills come from a NAT gateway left running for a month.
- `single_nat_gateway = true` (the default in the example) keeps the cost to one NAT gateway instead of one per AZ.

## Testing

What has been run, and with what:

- `fmt -check -recursive`, `init -backend=false` and `validate` on every module and on the example, with OpenTofu 1.13 and the AWS provider 5.100 (the same `~> 5.0` range the modules ask for). OpenTofu reads the same HCL as Terraform, but it is not HashiCorp's binary: the CI runs the real `terraform` on every push.
- `tflint --recursive` with the default ruleset: no findings.
- `tfsec` and `checkov`: no findings left except the ones accepted on purpose, listed below. In CI tfsec is a gate: a finding without a written exception fails the build. checkov is run by hand.

- `apply` and `destroy` of the complete example against [moto](https://github.com/getmoto/moto), an emulator of the AWS APIs: every resource was created and destroyed, the IAM policy came out with the real account ID and a literal `${aws:username}`, the instance with IMDSv2 required and no public IP. aws-security-audit run on the result reported no findings. (The budget is the exception: moto does not implement one call the provider makes after creating it.)

What has **not** been run: `terraform apply` against a real AWS account. Validation proves the configuration is well formed and uses real resource arguments; it does not prove AWS accepts every value or that the result behaves as intended. That needs a test account (see [docs/cost-and-teardown.md](docs/cost-and-teardown.md)).

To repeat the checks locally:

```
terraform fmt -check -recursive
cd modules/network && terraform init -backend=false && terraform validate
```

## Security choices worth explaining

- **IMDSv2 required** on EC2 (`http_tokens = required`): the instance metadata service is a common way role credentials leak through SSRF; requiring session tokens blocks the old, vulnerable path.
- **No SSH, SSM instead**: no port 22, no key pairs to manage or leak. You connect with `aws ssm start-session`.
- **TLS-only bucket policy**: a `Deny` on requests where `aws:SecureTransport` is false.
- **Default security group emptied**: every VPC comes with a `default` security group that allows traffic between its members; the network module takes it over with no rules, so anything put there by mistake gets nothing.
- **Old versions expire**: the bucket module deletes noncurrent object versions after 90 days (`noncurrent_version_expiration_days`) and incomplete uploads after 7. Versioning without a limit keeps every old version forever, and you pay for all of them.
- **Password policy**: 14 characters minimum in the example and the last 24 passwords cannot be reused (the CIS benchmark value).
- **Account-wide Block Public Access** in the example (`aws_s3_account_public_access_block`): the bucket module blocks public access per bucket, this covers every bucket in the account, including ones created later by hand.
- **MFA enforced by policy**, not just suggested: the group denies all actions (except setting up your own MFA) until the session is MFA-authenticated. The policy follows AWS's own example ("Allows MFA-authenticated IAM users to manage their own MFA device"): every action is scoped to the user's own ARN, and changing your password also needs MFA. Create users without "password reset required", or they cannot sign in the first time.

### Scanner findings accepted on purpose

The code is scanned with tfsec and checkov. Each finding accepted on purpose is marked in the code (`#tfsec:ignore` or `#checkov:skip`) with the reason next to it. All of them:

| Check | Where | Why it is accepted here |
|---|---|---|
| `aws-ec2-no-public-egress-sgr` | `ec2-ssm` | Outbound HTTPS to the internet is how the SSM agent reaches its public endpoints. Closing it needs three VPC interface endpoints, about 7 USD a month each: worth it in production, not on a study account. |
| `aws-ec2-require-vpc-flow-logs-for-all-vpcs`, `CKV2_AWS_11` (checkov) | `network` | Flow logs to CloudWatch cost money for ingestion. In production they should be on. |
| `aws-s3-enable-bucket-logging`, `CKV_AWS_18` (checkov) | `secure-bucket` | Server access logging needs a second, dedicated log bucket. CloudTrail covers a lab bucket; production buckets should log. |
| `CKV_AWS_126`, `CKV_AWS_135` (checkov) | `ec2-ssm` | Detailed monitoring is paid; t3 instances are EBS-optimized by default, and forcing it would break `t2.micro` (free tier). |
| `CKV_AWS_144`, `CKV2_AWS_62` (checkov) | `secure-bucket` | Cross-region replication doubles the cost; event notifications are not needed by this module. |
| `CKV_AWS_394` (checkov) | `network` | Only the first `az_count` zones are used, so a new Availability Zone does not change the result. |
| `aws-iam-no-policy-wildcards` | `iam-baseline` | `iam:ListVirtualMFADevices` and `iam:GetAccountPasswordPolicy` do not accept a resource ARN, so AWS's own example uses `*` for them; `CreateVirtualMFADevice` allows any device name in this account, as in that example. Every other action is scoped to the user's own ARN in this account. |

### Keep out of Git

State files, saved plans and `terraform.tfvars` contain real values: the `.gitignore` covers their usual names. The provider lock file is ignored too, because these are modules to copy from; in a real root configuration commit `.terraform.lock.hcl`, so everyone gets the same provider build.

## License

MIT, see [LICENSE](LICENSE).
