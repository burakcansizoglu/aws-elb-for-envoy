# ELB for Envoy · A green check on the wrong route

A private Terraform lab for one question. Does a successful response prove that an internal client reached the preview version of an API?

[Read the Nextrazen walkthrough](https://www.nextrazen.com/blog/aws-elastic-load-balancing-for-envoy) · [AWS setup](https://docs.aws.amazon.com/elasticloadbalancing/latest/elbproxy/setting-up.html) · [Envoy route matching](https://www.envoyproxy.io/docs/envoy/latest/configuration/http/http_conn_man/route_matching)

![Private VPC with a Lambda probe, an ELB for Envoy proxy across two zones and two handlers on one test instance](architecture.png)

## Test design

The intentionally wrong configuration points *both* clusters to port 8080. Send each of the following five times before and after restoring the preview port. Check status and body together.

| Input | Intended result | Before the fix | After the fix |
| --- | --- | --- | --- |
| GET /quote | 200 stable | 200 stable | 200 stable |
| GET /quote with x-lab-cohort set to preview | 200 preview | 200 stable | 200 preview |
| GET /unmapped | 404 unknown, generated at the proxy | 404 unknown | 404 unknown |

A successful **before** test means the negative control reproduced the misroute. It is not approval for rollout. A successful **after** test means all 15 assertions matched. These are sequential, synthetic functional checks. No traffic is sampled during rollout. Do not infer availability, capacity or high-percentile latency.

## Local first

Use Bash, sed, Docker Engine and Docker Compose. Review the image pins and refresh them before reusing this lab. Use a fresh checkout.

```bash
bash local.sh
python3 report.py local
```

Open `.private/report-local.html`. The rehearsal uses upstream Envoy 1.40.2 in a private Compose network with no published ports. The Envoy container shares a network namespace with the test servers, so the template uses loopback. A separate client runs the same Python checks as the Lambda function. One or more readiness requests precede each measured set. The script brings the project down on exit. Docker may keep cached images. It does not configure AWS.

## Deploy in a disposable AWS account

**Charges apply.** The configuration is fixed to Ireland. Budget for an internal ELB for Envoy proxy and LCUs, a t4g.nano Amazon Linux 2023 backend, its encrypted root volume, Lambda, CloudWatch Logs and any applicable transfer charges. Review [pricing](https://aws.amazon.com/elasticloadbalancing/pricing/) and quotas. Wait for AWS resource deletion before leaving the lab.

Use Terraform 1.10 or later, Bash on Linux or WSL, jq, OpenSSL, Python 3 and a current AWS CLI v2 with `aws elb-proxy`. Use a short-lived sandbox session and approve the account separately. You need permission to manage the dedicated VPC, security groups, EC2 instance, Lambda networking, logs and IAM roles, read the public SSM AMI parameter and provision the proxy via CloudFormation. Restrict `iam:PassRole` to the two lab roles and service principals. The first ELB use in an account can automatically create a [service-linked role](https://docs.aws.amazon.com/elasticloadbalancing/latest/userguide/elb-service-linked-roles.html). Record the baseline. Do not remove any pre-existing or shared role.

```bash
export AWS_REGION=eu-west-1
aws sts get-caller-identity
read -r -p "Approved sandbox account number: " TF_VAR_account_id
export TF_VAR_account_id
aws elb-proxy list-proxy-versions --type envoy
aws iam get-role --role-name AWSServiceRoleForElasticLoadBalancing --query Role.RoleName
```

If IAM reports NoSuchEntity, record that result. Other errors need investigation. Confirm version 1.40 appears before continuing. Use a new folder for each lab. Keep `lab.auto.tfvars`, state and `.private/` protected and in place until teardown. Never upload plans or state.

```bash
terraform init
python3 package_probe.py
terraform validate
bash plan.sh before
less .private/before.plan
terraform apply .private/before.tfplan
bash sample.sh
```

The pinned provider creates the VPC, roles, log groups, security rules, instance, probe and a stack. Inside the Terraform-managed stack, [AWS::ElasticLoadBalancingProxy::Proxy](https://docs.aws.amazon.com/AWSCloudFormation/latest/TemplateReference/aws-resource-elasticloadbalancingproxy-proxy.html) receives the base64-encoded bootstrap. All resources share one plan and destroy lifecycle. Provisioning can take several minutes.

The first sample checks for active status, internal IPv4 addressing and a configuration SHA-256 equal to the exact Terraform bootstrap. Then it calls the private probe and checks all 15 observations. Inspect `.private/before.proxy.json`, `.private/aws-before.json` and the probe log group on an unexpected response. If the function fails, inspect the Lambda error first. The signed AWS API invocation is distinct from HTTP traffic within the VPC.

## Correct one destination

```bash
bash plan.sh after
less .private/after.plan
terraform apply .private/after.tfplan
bash sample.sh
python3 report.py aws
```

Review the plan for an in-place stack update. If the generated DNS output is unknown at plan time, Terraform may also plan to reconcile the Lambda environment. The probe code is the same. Wait for completion, then inspect `.private/report-aws.html`. Keep at least 60 seconds between successive proxy updates for draining. Do not edit the proxy through another control plane.

## Clean up even when a test fails

```bash
bash plan.sh destroy
less .private/destroy.plan
terraform apply .private/destroy.tfplan
terraform state list
```

Keep your session alive. Lambda network-interface deletion can take time. Inspect the VPC and CloudFormation stack events before retrying a failed destroy. Refresh the destroy plan after a partial run. Verify empty state, no matching proxy, active stack, VPC, instance, volume, function, roles or log groups. Compare service-linked roles with the initial baseline and use your account owner's lifecycle process for any new account-level role. Never delete a shared role just because this lab has ended.

## Boundaries

- The HTTP listener is internal. There is no internet gateway, NAT, public IPv4 address, SSH key, instance role or public Lambda function URL. The security groups only allow the probe to reach the proxy and the proxy to reach ports 8080 and 8081 on the backend.
- Both test servers use Python's development HTTP server on one instance. This is intentionally a single point of failure. Production needs independently healthy targets and service discovery. The static private IP is a teaching convenience.
- The header is a synthetic routing hint. It carries no authority. Use authenticated, trusted routing metadata and TLS in a real deployment.
- The deny statement with `lambda:SourceFunctionArn` restricts the function code's use of EC2 networking privileges while allowing the Lambda service to manage its interfaces.
- Process logs differ from request logs. The client prints only allowlisted response values and timing. For real deployments, configure an appropriate network logger with a redaction and retention policy.

Released under the MIT license. The pinned upstream containers retain their own licenses.
