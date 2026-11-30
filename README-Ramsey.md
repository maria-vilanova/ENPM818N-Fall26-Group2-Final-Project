# ENPM818N Final Project – Phase 1: EC2 Infrastructure

## 1. Scope

My portion of Phase 1 covers the following:

- Custom VPC with public and private subnets.
- Custom Ubuntu AMI with Apache, PHP, the provided e-commerce application and `stress-ng`.
- EC2 launch template and Auto Scaling Group (ASG).
- Application Load Balancer (ALB), target group and HTTP listener.
- Initial desired capacity of 1, minimum of 1 and maximum of 3.

I deployed and tested these resources in my personal AWS account before merging them with the team configuration. RDS, metric-based scaling policies and CloudWatch alarms are separate Phase 1 components.

## 2. Infrastructure configuration

| Component | Configuration |
|---|---|
| Region | `us-east-1` |
| VPC | `10.0.0.0/16` |
| Public subnets | `10.0.1.0/24`, `10.0.2.0/24` |
| Private subnets | `10.0.3.0/24`, `10.0.4.0/24` |
| Availability Zones | Two, selected dynamically |
| OS | Ubuntu 24.04 LTS |
| Instance type | `t3.micro` |
| Root volume | 16 GiB, encrypted gp3 |
| ASG min / desired / max | 1 / 1 / 3 |
| ALB listener | HTTP, port 80 |
| Health check | `/health.php` |
| ASG health check grace period | 300 seconds |

The ALB and EC2 instances use the public subnets. The private subnets are available for RDS. The EC2 security group accepts HTTP only from the ALB security group, and the database security group accepts MySQL traffic only from the application security group. Public SSH access is not configured; instance management uses Session Manager. IMDSv2 is required.

The installation script pulls the professor's [application repository](https://github.com/khilmanoj/818N-E_Commerce_Application) at commit `f1d037cb1b8f2d6de2e7458b483a573821129be2`. It installs the application under `/var/www/html` and stores the SQL initialization file outside the web root at `/opt/enpm818n/database/ecommerce_1.sql`.

## 3. Combining our Terraform files

Keep the `.tf` files in the same Terraform root directory as the other Phase 1 resources. Merge shared provider, variable, local, output and version declarations instead of overwriting existing files or creating duplicate declarations. Keep `scripts/ami-setup.sh` in the `scripts` directory with Unix LF line endings.

These are the resource references available for integration:

| Component | Terraform reference |
|---|---|
| VPC | `aws_vpc.vpc.id` |
| Public subnets | `aws_subnet.public_subnet[*].id` |
| Private subnets | `aws_subnet.private_subnet[*].id` |
| ALB security group | `aws_security_group.alb_sg.id` |
| Application security group | `aws_security_group.app_sg.id` |
| Database security group | `aws_security_group.database_sg.id` |
| ALB ARN | `aws_lb.alb.arn` |
| ALB DNS | `aws_lb.alb.dns_name` |
| ALB metric dimension | `aws_lb.alb.arn_suffix` |
| Target group ARN | `aws_lb_target_group.alb_target_group.arn` |
| Target group metric dimension | `aws_lb_target_group.alb_target_group.arn_suffix` |
| ASG name | `aws_autoscaling_group.autoscaling_group.name` |
| ASG ARN | `aws_autoscaling_group.autoscaling_group.arn` |
| EC2 IAM role | `aws_iam_role.ec2_role.name` |
| Launch template | `aws_launch_template.launch_template.id` |

The ASG ignores subsequent changes to desired capacity so the scaling policies can manage it without Terraform resetting it to 1. Minimum and maximum capacity remain managed by Terraform.

The package includes the Terraform source, non-sensitive `terraform.tfvars`, provider lock file, installation script and `.gitignore`. Personal state, saved plans and credentials are not included.

## 4. Deployment

### Prerequisites

- AWS CLI v2 and access to the authorized team account.
- Terraform >= 1.10 and < 2.0 (tested with 1.16.1 and AWS provider 6.74.0).
- Permissions for EC2, VPC, IAM (including PassRole), ELB, Auto Scaling, Session Manager and applicable KMS operations; service-linked role creation may also be needed.
- Internet access for the builder to download packages and the application.
- Two available standard Availability Zones.
- An agreed Terraform backend/state configuration and one designated deployment operator.

The commands below use Windows CMD and the `default` AWS profile. If using another profile, change the CLI arguments and configure Terraform to use the same credentials. Check for environment credential overrides before deploying.

```cmd
aws sts get-caller-identity --profile default
terraform init
terraform fmt -check -recursive
terraform validate
```

Confirm the account and region before applying anything. Do not run an unrestricted apply on a fresh environment until the AMI builder has finished installing the application. Terraform's dependency on the builder instance alone does not guarantee cloud-init completion.

### Stage 1 – Build the Ubuntu instance

```cmd
terraform plan -target=aws_instance.ami_builder -out=phase1-builder.tfplan
terraform show phase1-builder.tfplan
terraform apply "phase1-builder.tfplan"
```

Review the plan before applying. The targeted plan creates the builder and its dependencies. Connect to `enpm818n-ami-builder` through EC2 Session Manager.

Run the following in the Linux session:

```bash
sudo cloud-init status --wait
sudo cloud-init status --long
sudo tail -n 40 /var/log/enpm818n-ami-setup.log
sudo test -f /var/lib/enpm818n/ami-setup-complete && echo "AMI setup complete"
cat /etc/os-release
apache2 -v
systemctl is-active apache2
systemctl is-enabled apache2
php -v
php -m | grep -i mysqli
mysql --version
stress-ng --version
ls -lah /var/www/html/
php -l /var/www/html/includes/connect.php
curl -i http://localhost/health.php
sudo ls -lh /opt/enpm818n/database/ecommerce_1.sql
sudo test ! -e /etc/enpm818n/database.php && echo "No database configuration present"
```

The installation marker must exist, cloud-init must finish without errors, Apache must be active and enabled, and the health endpoint must return HTTP 200 with `OK`. Stop here if any check fails.

Once verified, prepare the builder for imaging:

```bash
sudo cloud-init clean --logs --machine-id
sudo sync
```

Stop the builder from the EC2 console and confirm its state is `stopped`. Do not restart it after cleaning cloud-init; the installation script is not designed for repeated execution on the same builder.

### Stage 2 – Create the custom AMI

Back in the Terraform directory:

```cmd
terraform plan -target=aws_ami_from_instance.custom_ami -out=phase1-ami.tfplan
terraform show phase1-ami.tfplan
terraform apply "phase1-ami.tfplan"
```

The plan must not replace the verified builder. Confirm the resulting AMI is private and available:

```cmd
aws ec2 describe-images --owners self --filters "Name=name,Values=enpm818n-webserver-ami" --region us-east-1 --profile default --query "Images[].{AMI:ImageId,Name:Name,State:State,Public:Public}" --output table
```

Leave the builder stopped. The Terraform configuration references the newly created AMI automatically; no personal-account AMI ID needs to be copied.

### Stage 3 – Deploy the remaining infrastructure

```cmd
terraform plan -out=phase1-infrastructure.tfplan
terraform show phase1-infrastructure.tfplan
terraform apply "phase1-infrastructure.tfplan"
terraform output
```

Review the full plan before applying, including any integrated team resources. It must preserve the verified builder and AMI. The remaining EC2 resources include the launch template, ALB, target group, listener and ASG, along with any dependencies not created in Stage 1.

## 5. Verification

Check the ASG capacity and instance status:

```cmd
aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names enpm818n-asg --region us-east-1 --profile default --query "AutoScalingGroups[].{Min:MinSize,Desired:DesiredCapacity,Max:MaxSize,Count:length(Instances)}" --output table
aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names enpm818n-asg --region us-east-1 --profile default --query "AutoScalingGroups[].Instances[].{Instance:InstanceId,AZ:AvailabilityZone,Health:HealthStatus,Lifecycle:LifecycleState}" --output table
```

Initially, there should be one healthy, InService instance with min/desired/max capacity of 1/1/3. Confirm that it uses the custom AMI, has an encrypted root volume and can be accessed through Session Manager. Repeat the software and application checks from Stage 1 (not the cloud-init cleanup commands).

Check the ALB and target group in the AWS console, or retrieve the target group ARN and health URL:

```cmd
terraform output -raw target_group_arn
terraform output -raw health_check_url
```

Use the returned ARN and URL in the following commands, replacing the placeholders:

```cmd
aws elbv2 describe-target-health --target-group-arn TARGET_GROUP_ARN --region us-east-1 --profile default --output table
curl.exe -i --max-time 15 HEALTH_CHECK_URL
```

The target should be healthy and the health endpoint should return HTTP 200 with `OK`.

For a manual scaling test, coordinate with the team before enabling or interfering with any metric-based policies:

```cmd
aws autoscaling set-desired-capacity --auto-scaling-group-name enpm818n-asg --desired-capacity 3 --region us-east-1 --profile default
```

Confirm three healthy InService instances across both Availability Zones and three healthy ALB targets. Return to baseline:

```cmd
aws autoscaling set-desired-capacity --auto-scaling-group-name enpm818n-asg --desired-capacity 1 --region us-east-1 --profile default
```

Confirm one healthy remaining instance and target, and retest the health URL. This is a manual capacity test, not a test of metric-triggered scaling.

## 6. Testing completed

The following checks passed in my personal AWS account:

- Terraform formatting, validation and infrastructure deployment.
- VPC, four subnets and custom private AMI creation.
- Ubuntu, Apache, PHP, mysqli, MySQL client and `stress-ng` verification on an ASG-generated instance.
- Custom AMI association, encrypted EBS storage and IMDSv2 verification.
- Session Manager access and EC2 IAM role authentication.
- ALB target health and external HTTP connectivity.
- Manual scale-out from 1 to 3 instances across two AZs, followed by scale-in to 1 and successful post-scaling connectivity.
- Final Terraform plan with no changes and exit code 0.

One instance temporarily failed ALB health checks during scale-out and recovered without manual intervention. The exact cause was not established.

## 7. Remaining integration and cleanup

RDS should use the private subnets and the existing database security group (TCP 3306 from the application security group). The SQL initialization file is `/opt/enpm818n/database/ecommerce_1.sql`.

The application expects `/etc/enpm818n/database.php` to return a PHP associative array with the keys `host`, `username`, `password`, `database` and `port`. The intended ownership is `root:www-data` with permissions `0640`. We need to agree on a secure runtime configuration method that works for every new ASG instance. Do not put real database credentials in the AMI, Terraform source or user data.

The storefront currently returns HTTP 503 until database configuration is supplied. The `/health.php` endpoint verifies Apache/PHP availability, not database connectivity. Full storefront functionality, MySQL TLS and certificate verification, writable upload directories and PHP session handling across instances still need to be reviewed during integration. The current listener uses HTTP; HTTPS is a separate integration task. The existing SSM managed IAM policy also grants Parameter Store read access, so secret permissions need review if that service is used.

The staged deployment instructions are based on the tested individual deployment, but the exact targeted sequence and combined team configuration have not yet been tested in a fresh shared account. The base AMI lookup selects the latest matching Ubuntu image; review future plans for unexpected builder or AMI replacements.

For authorized cleanup of an isolated test environment only:

```cmd
terraform plan -destroy -out=cleanup.tfplan
terraform show cleanup.tfplan
terraform apply "cleanup.tfplan"
```

Verify that the project EC2 instances, ASG, ALB, launch template, custom AMI, associated snapshots, volumes and networking resources are removed. Do not run this against the shared deployment without team approval, and do not delete Terraform state before cleanup is complete.
