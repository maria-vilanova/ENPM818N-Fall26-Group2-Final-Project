# ENPM818N Team E-Commerce Infrastructure

This project manages the team's AWS e-commerce environment with Terraform. The main project uses shared Terraform state in S3. The separate bootstrap project provisions that state bucket.

This guide covers Phases 1–4: core infrastructure and autoscaling, TLS and WAF security, CDN and performance, and centralized monitoring. It reflects the project archive, Phase 4 plan configuration, and subsequent team-reported monitoring and deployment changes. Use the shared state and a reviewed plan to establish current deployment status.

## Project structure and file responsibilities

Terraform loads all top-level `.tf` files as one root module; filenames organize responsibilities rather than execution order. The bootstrap directory is a separate root module and is not loaded by the main project.

| File | Responsibility |
| --- | --- |
| [versions.tf](./versions.tf) | Requires Terraform >= 1.10.0 and < 2.0.0, AWS provider ~> 6.0, and time provider ~> 0.11. |
| [providers.tf](./providers.tf) | Selects the AWS region from inputs and adds the project tag. Does not hardcode a developer profile. |
| [backend.tf](./backend.tf) | Declares the main project's partially configured S3 backend. |
| [backend-prod.hcl](./backend-prod.hcl) | Supplies the shared bucket, state key, backend region, encryption, and S3 lock-file settings at initialization. |
| [variables.tf](./variables.tf) | Declares region, networking, instance, database, ASG capacity, scaling thresholds, and the required pinned `base_ami_id` input. |
| [terraform.tfvars](./terraform.tfvars) | Automatically loaded team settings, including `us-east-1`, instance sizes, ASG capacity, database username `app_admin`, pinned base AMI ID, and optional dashboard metric identifiers. |
| [locals.tf](./locals.tf) | Defines the common resource name prefix, `enpm818n`. |
| [networking.tf](./networking.tf) | Discovers Availability Zones and creates the VPC, subnets, internet gateway, route tables, and associations. |
| [security-groups.tf](./security-groups.tf) | Defines ALB, application, and database security groups and their traffic rules. |
| [iam.tf](./iam.tf) | Creates the EC2 role and instance profile and attaches Systems Manager and Secrets Manager policies. |
| [database.tf](./database.tf) | Creates private Multi-AZ RDS MySQL, its subnet group, and the customer-managed KMS key and alias. Enables RDS-managed master credentials. |
| [ami-builder.tf](./ami-builder.tf) | Looks up the pinned Canonical Ubuntu 24.04 AMI by ID and creates the EC2 builder with templated installation user data. Ignores changes to public IP association and replaces the builder when user data changes. |
| [scripts/ami-setup.sh](./scripts/ami-setup.sh) | Installs Apache, PHP, MySQL client, AWS CLI, and stress-ng; fetches the pinned application commit; retrieves the RDS secret; writes database configuration; initializes the schema; creates the health endpoint and completion marker. Keep Unix LF line endings. |
| [custom-ami.tf](./custom-ami.tf) | Adds a 240-second wait and captures a custom AMI from the builder. The wait does not check script completion. |
| [launch-template.tf](./launch-template.tf) | Defines application instance settings using the custom AMI, EC2 profile, security group, public IPs, and IMDSv2. Detailed monitoring was subsequently enabled for one-minute CPU metrics; verify the change is committed. |
| [autoscaling.tf](./autoscaling.tf) | Creates the ASG, one-minute ASG group metrics, two step scale-out policies, and one combined-condition scale-in policy. Uses the latest launch template version. |
| [alb.tf](./alb.tf) | Creates the internet-facing ALB, HTTP-to-HTTPS redirect, HTTPS listener using an existing issued ACM certificate, and HTTP application target group. |
| [monitoring.tf](./monitoring.tf) | Creates high-CPU, high-request-count, and combined-low metric alarms that trigger scaling. |
| [waf.tf](./waf.tf) | Creates the regional WAF web ACL, ALB association, CloudWatch log group and logging configuration; includes managed common and SQL injection rules and IP rate limiting. |
| [phase3-cdn.tf](./phase3-cdn.tf) | Creates the CloudFront distribution, private static asset bucket, public-access block, objects, origin access control, bucket policy and public-catalog cache policy. Defines CDN outputs. |
| [phase3-assets/](./phase3-assets/) | Contains the CSS and JavaScript files uploaded to the static asset bucket. |
| [phase3-monitoring.tf](./phase3-monitoring.tf) | Enables additional CloudFront metrics; creates latency and error alarms, SNS topic and email subscription. |
| [phase4-monitoring.tf](./phase4-monitoring.tf) | Creates the centralized CloudWatch dashboard, optional CloudFront/WAF widgets and `dashboard_url` output. |
| [outputs.tf](./outputs.tf) | Exposes networking IDs, AMI and launch template IDs, application URLs, ASG, alarm, IAM, database, and secret identifiers. `secret_arn` is a Secrets Manager secret ARN, not a password. |
| [.terraform.lock.hcl](./.terraform.lock.hcl) | Records selected main-project provider versions and checksums. Share this file with the team. |
| [.gitignore](./.gitignore) | Excludes local Terraform downloads, state, `*.tfplan` plans, and common credential files. |
| [terraform-bootstrap/main.tf](./terraform-bootstrap/main.tf) | Independently provisions and protects the shared state bucket; uses AWS provider ~> 5.0 and local state by default. |
| [terraform-bootstrap/.terraform.lock.hcl](./terraform-bootstrap/.terraform.lock.hcl) | Records bootstrap-specific provider selections independently from the main project. |
| [README-Ramsey.md](./README-Ramsey.md) | Historical individual EC2 implementation/testing notes. Some database integration and deployment instructions describe an earlier configuration; use this README for the current team workflow. |
| [terraform-outputs.txt](./terraform-outputs.txt) | Saved main-project output snapshot; may be stale. Use `terraform output` after backend initialization for current state outputs. |
| [shared-state-bucket-output.txt](./shared-state-bucket-output.txt) | Saved bootstrap output snapshot; not the backend configuration or Terraform state itself. |

Local `.terraform/` directories and state files, if present, are generated working data rather than source files to distribute.

## Infrastructure inventory

The main configuration declares the following resources. Counts below describe configuration, not a live AWS inventory.

| Area | Resources and current settings |
| --- | --- |
| Network | One VPC (`10.0.0.0/16`), one internet gateway, two public subnets (`10.0.1.0/24`, `10.0.2.0/24`), two private subnets (`10.0.3.0/24`, `10.0.4.0/24`), two route tables, and four subnet associations across two available AZs. Private subnets have no configured internet route or NAT gateway. |
| Network access | Three security groups and six standalone rules: public HTTP and HTTPS to ALB, ALB HTTP egress to app, app HTTP ingress from ALB, unrestricted app egress, and MySQL TCP 3306 ingress from app to database. No SSH ingress is configured. |
| Build/image | One managed EC2 AMI builder, an encrypted 16 GiB gp3 builder root volume, one custom AMI and its backing snapshot(s), plus one Terraform time-wait resource. The builder remains managed after imaging; Terraform does not automatically remove it. |
| Application compute | One launch template and one ASG across public subnets. Configured min/initial desired/max capacity is 1/1/3 with `t3.micro` instances. ASG instances and volumes are created by Auto Scaling; current capacity may differ due to scaling. |
| Load balancing | One public application load balancer, one HTTP port-80 redirect listener, one HTTPS port-443 listener using an existing ACM certificate, and one HTTP instance target group with `/health.php` checks. |
| Scaling and monitoring | Three scaling policies and three CloudWatch metric alarms. Defaults: CPU scale-out at 70%, request scale-out at 200 requests per target; step bounds 15 CPU percentage points and 100 requests. Scale-in requires both CPU < 25% and requests < 50 for three evaluation periods. |
| Web security | Regional WAF web ACL `enpm818n-waf`, ALB association, logging configuration and CloudWatch log group `aws-waf-logs-enpm818n` (7-day retention). Managed common and SQL injection rules; configured rate limit of 2,000 requests per source IP over 300 seconds. |
| CDN and static content | One CloudFront distribution with HTTPS storefront origin and private S3 origin, one static bucket, public-access block, three static objects, origin access control and bucket policy. A separate public-catalog cache policy is declared but is not attached to a behavior in the reviewed configuration. |
| CDN monitoring | Additional CloudFront metrics subscription, two CloudWatch alarms, one SNS topic and one email subscription (confirmation required). |
| Dashboard | One CloudWatch dashboard `enpm818n-dashboard`, with core EC2/ASG, ALB and RDS widgets plus optional CloudFront and WAF widgets. |
| Database | One nonpublic, Multi-AZ MySQL 8.0 RDS instance (`db.t3.micro`, 20 GiB gp3), one DB subnet group, and an RDS-managed Secrets Manager master credential secret. The secret is managed through RDS, not a separate Terraform secret resource. |
| Encryption | One rotating customer-managed KMS key and one alias, used for RDS storage and its managed secret. |
| EC2 identity | One EC2 IAM role, one instance profile, and two attachments: `AmazonSSMManagedInstanceCore` and `SecretsManagerReadWrite`. These serve instances; they are separate from developers' dedicated IAM roles. |

Traffic can reach the HTTPS ALB directly or through CloudFront. CloudFront serves the three configured static asset paths from private S3 using origin access control; other requests go to the HTTPS storefront origin with caching disabled. The regional WAF protects the ALB, not the S3 origin or CloudFront distribution directly. The ALB forwards HTTP to application EC2 instances, which access private RDS. Instance administration uses Systems Manager Session Manager. The health endpoint checks Apache/PHP availability; it does not prove database connectivity or storefront correctness.

## Bootstrap and shared state

[terraform-bootstrap/main.tf](./terraform-bootstrap/main.tf) provisions:

- S3 bucket `enpm818n-group2-shared-terraform-state`.
- Bucket versioning for state recovery.
- Default AES256 server-side encryption.
- All four S3 public-access blocking settings.
- Terraform `prevent_destroy` on the bucket.
- Bucket ID, ARN, and domain outputs.

The main project's backend uses:

| Setting | Value |
| --- | --- |
| Bucket | `enpm818n-group2-shared-terraform-state` |
| State key | `enpm818n-final/shared/terraform.tfstate` |
| Backend region | `us-east-1` |
| Encryption | Enabled |
| Locking | S3 lock file (`use_lockfile = true`); no DynamoDB table is configured |

Bootstrap solves the dependency that a backend bucket must exist before the main project can use it. The team has already created the bucket and migrated the main state. New developers connect to that existing state; they do not recreate the bucket or repeat migration.

Bootstrap has no remote backend block, so its own state is local by default. The bootstrap owner must preserve that state and its backups securely, separately from the application's S3 state. A fresh bootstrap initialization does not recover ownership of an existing bucket. Only the designated backend maintainer should change this sub-project using its established state.

Bucket protection does not itself grant team access. Each developer role needs appropriate backend access, including bucket listing, state-object reads/writes, and reads/writes/deletes for the `.tflock` object beside the state key. Application resource permissions, IAM PassRole, and relevant KMS permissions are also required. Coordinate missing permissions with the account administrator.

## Development workflow (PowerShell)

Run these commands from the main project directory, which contains [backend.tf](./backend.tf). Prerequisites are AWS CLI v2, Terraform >= 1.10.0 and < 2.0.0, and a locally configured AWS profile for your dedicated role in the shared project account. Obtain the account ID and expected role ARN from the team before proceeding. No credentials belong in the repository.

### 1. Select your project profile and verify identity

Replace the example profile name with your own configured profile:

```powershell
$env:AWS_PROFILE = "your-project-profile"
$env:AWS_REGION = "us-east-1"
$env:AWS_DEFAULT_REGION = "us-east-1"
```

Check that stale `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, or `AWS_SESSION_TOKEN` environment variables from another account are not overriding profile selection. In a shell intended to use profile-based authentication, clear those overrides before continuing if present:

```powershell
Remove-Item Env:AWS_ACCESS_KEY_ID, Env:AWS_SECRET_ACCESS_KEY, Env:AWS_SESSION_TOKEN -ErrorAction SilentlyContinue
```

If your profile uses IAM Identity Center (SSO), authenticate with:

```powershell
aws sso login --profile $env:AWS_PROFILE
```

For other profile types, use the team's configured authentication method. Then verify the effective identity:

```powershell
aws configure list
aws sts get-caller-identity
```

Confirm `Account` and the role in `Arn` match the shared account and your dedicated project role. Stop if they do not. The provider and S3 backend both use the AWS credential chain independently; selecting the profile in this shell makes it available to both. The provider region comes from [terraform.tfvars](./terraform.tfvars); environment region values do not override that explicit Terraform setting.

### 2. Initialize against the existing backend

```powershell
terraform init -backend-config="backend-prod.hcl"
terraform workspace show
terraform state list
```

Use the team's shared `default` workspace. Do not create a workspace per developer: workspaces select different state, while this team is collaborating on one deployment. If a different workspace is selected, coordinate and select the existing `default` workspace before planning.

Confirm initialization identifies the S3 backend and the state list contains the expected existing resources. An unexpectedly empty state or a plan to create the whole environment is a reason to stop and check the backend, key, account, and workspace.

If this checkout caches an old backend configuration, and you have confirmed the existing S3 backend is the intended source of truth, reconnect with:

```powershell
terraform init -reconfigure -backend-config="backend-prod.hcl"
```

Do not use `-migrate-state` for normal onboarding, accept a state-copy prompt blindly, or copy a teammate's `.terraform/` directory or local state into your checkout. Backend migration is already complete. Keep the committed provider lock file; use `init -upgrade` only for a deliberate, reviewed provider upgrade.

### 3. Coordinate and edit

Start from the latest team source revision and agree who will apply to the shared environment. Make changes in the main root module, preserving shared declarations rather than adding duplicate providers or resources. Review [terraform.tfvars](./terraform.tfvars) because changes there affect the shared deployment. This file is loaded automatically; no `-var-file` argument is needed for it. Ensure required `base_ami_id` and `phase3_alert_email` inputs are supplied (the latter may be supplied locally through `TF_VAR_phase3_alert_email`).

### 4. Format and validate

```powershell
terraform fmt -recursive
terraform fmt -check -recursive
terraform validate
```

Proceed only after each command succeeds. Formatting recursively includes bootstrap files; review the resulting diff. Main-root validation checks the main module, not bootstrap. If bootstrap changes are explicitly in scope, initialize and validate it separately using its established state and maintainer workflow. Validation checks configuration consistency; planning checks it against AWS and state.

### 5. Create and review a saved plan

```powershell
terraform plan -lock-timeout=5m -out="team-change.tfplan"
terraform show "team-change.tfplan"
```

Review all additions, updates, replacements, and deletions with the team. Confirm the expected account, resource names, and scope. Pay particular attention to RDS, KMS key policies, networking, and builder/AMI replacement. An unexpected diff should be explained before applying; the base AMI is now pinned to avoid unintended replacements when Canonical publishes a new image. Changes to the pinned ID or builder user data can still trigger replacement.

Use the `.tfplan` extension so the existing ignore rule excludes saved plans. Plans and state can contain sensitive values; keep them local and do not attach them to source reviews or commit them.

### 6. Apply the reviewed plan

After the team has reviewed the plan and agreed on the deployment window:

```powershell
terraform apply -lock-timeout=5m "team-change.tfplan"
terraform output
```

Applying the saved file executes that reviewed plan without another interactive approval prompt. Recreate and review the plan if the source, inputs, or shared state change before application. Stop on failures and inspect the error before retrying.

Only one teammate should apply at a time. S3 locking protects individual state operations; it does not reserve the environment between plan review and apply. Keep locking enabled and do not force-unlock unless the team has confirmed the original operation is no longer running.

### 7. Verify and share the result

```powershell
terraform output -raw application_url
$healthUrl = terraform output -raw health_check_url
curl.exe --fail --show-error $healthUrl
terraform plan -lock-timeout=5m
```

Check the storefront as well as health, ALB target health, ASG instances, and relevant CloudWatch alarms. Explain any remaining plan changes. ASG desired capacity is intentionally ignored by Terraform after creation so scaling policies can manage it; editing only `asg_desired_capacity` will not reset an existing group's capacity.

Share the source/documentation changes and deployment outcome through the team's normal review process. Commit provider lock changes when intentional. Do not commit state, plans, credentials, or generated local provider downloads. Avoid routine `-target`, `destroy`, or manual state manipulation on the shared deployment.

## Phase 2–4 configuration and verification

| Input or prerequisite | Purpose |
| --- | --- |
| `base_ami_id` | Required approved Ubuntu 24.04 AMI ID in the deployment region. |
| `phase3_alert_email` | Required SNS email subscription endpoint; confirm the subscription after creation. |
| `cloudfront_distribution_id` | Optional dashboard input; empty omits CloudFront widgets. |
| `waf_web_acl_name` | Optional dashboard input; empty omits WAF widgets. |
| `enpm818n.us.ci` | Existing DNS name and issued regional ACM certificate; Terraform looks up the certificate rather than provisioning it. |

After a teardown/redeploy, update external DNS to the new ALB if necessary and verify the certificate remains issued. Update the optional dashboard identifiers if the distribution or ACL changes. Direct Terraform resource references for these optional widgets would avoid stale identifiers, but are not implemented in the reviewed Phase 4 configuration.

### HTTPS, WAF and CDN

```powershell
curl.exe -I http://enpm818n.us.ci/health.php
curl.exe --fail --show-error https://enpm818n.us.ci/health.php
$cdn = terraform output -raw phase3_cloudfront_url
curl.exe -I "$cdn/assets/css/main.css"
curl.exe --fail --show-error "$cdn/health.php"
```

Expect HTTP 301 redirection, successful HTTPS health checks and successful CDN asset responses. Repeat asset requests and inspect `X-Cache` and `Age` headers for caching evidence. Check the storefront and its session-dependent functions through the CDN. Inspect WAF allowed/blocked metrics and logs. CloudFront origin latency alarm uses p50 > 500 ms and the 5xx error alarm uses > 1%, both over five-minute periods; only the error alarm is configured to notify SNS. Additional CloudFront metrics may incur charges.

### Autoscaling tests

Start with one healthy ASG instance and confirm one-minute EC2 CPU datapoints. ASG group metrics alone do not enable detailed EC2 monitoring. Existing instances require manual detailed monitoring or replacement after a launch template change.

From Session Manager on an ASG webserver (not the builder):

```bash
cd /tmp
stress-ng --cpu 0 --cpu-load 100 --timeout 300s --metrics-brief
```

For request-based testing, use a controlled HTTP rate against the direct ALB-backed application URL, not the CDN. With `hey` installed:

```bash
hey -z 4m -c 1 -q 4 https://enpm818n.us.ci/health.php
```

| Condition | Expected action |
| --- | --- |
| Average CPU >= 70% and < 85% | Add one instance |
| Average CPU >= 85% | Add two instances |
| Requests per target/min >= 200 and < 300 | Add one instance |
| Requests per target/min >= 300 | Add two instances |
| CPU < 25% AND requests per target/min < 50 | Remove one instance |

Scale-out alarms evaluate two one-minute periods; scale-in evaluates three. Scale-out warmup is 180 seconds; scale-in cooldown is 300 seconds. Capacity stays within 1–3 instances. Keep request rates below the WAF limit, stop artificial load after testing and allow the group to return to one healthy instance. Light periodic health requests can help keep ALB metric datapoints available during scale-in. Capture alarm graphs, ASG activity history and target health. The team reported successful CPU and request scale-out and combined scale-in tests.

### CloudWatch dashboard

Use `terraform output -raw dashboard_url` to open the dashboard. Verify alarm status, average ASG CPU, desired/in-service capacity, ALB requests, 5xx errors, average/p90 response time, target health, RDS CPU/connections/IOPS/latency, and optional CDN/WAF metrics. Dashboard annotations are visual thresholds, not additional alarms. Check widget identifiers if metrics are missing.

The existing console-created dashboard was imported into shared state and the team reported successful deployment. Do not repeat the import if it is already managed. For adoption of an existing unmanaged dashboard only, back up its JSON, then run:

```powershell
terraform import aws_cloudwatch_dashboard.phase4 enpm818n-dashboard
terraform plan -out="phase-4-updated.tfplan"
terraform apply "phase-4-updated.tfplan"
```

Review the new plan before applying. Import changes state, so previously saved plans must be regenerated. Dashboard updates replace widget configuration, not historical metric data. Avoid editing the managed dashboard directly in the console unless the change is also reflected in Terraform.


