# Concepts in 5 minutes

## The seven pieces of "an EC2 instance you can reach"

| Piece | What it is | Why you need it |
|---|---|---|
| **VPC** | your private virtual network (an IP range, e.g. `10.42.0.0/16`) | instances must live in one |
| **Subnet** | a slice of the VPC in one Availability Zone | an instance gets its IP from a subnet |
| **Internet gateway** | the VPC's door to the internet | without it nothing is reachable |
| **Route table** | traffic rules; `0.0.0.0/0 → internet gateway` makes a subnet *public* | without the route, the door is useless |
| **Security group** | a stateful firewall on the instance | we allow 22 (SSH), 80 (web), 3389 (RDP) from **your IP only** |
| **Key pair** | SSH key (Linux) / password decryptor (Windows) | how you prove who you are |
| **AMI** | the OS image (we look up the newest Amazon Linux 2023 / Windows 2022 via public SSM parameters) | what the disk starts as |

Then the **instance** itself, with a **public IP** so you can reach it.

*Do you need your own VPC?* Technically no: most accounts have a default one. In a shared training account, no: your keys are deliberately fenced to resources you created.

## Same result, three styles

| | Terraform | CloudFormation | CDK |
|---|---|---|---|
| You write | HCL (`.tf`) | YAML | TypeScript |
| Runs where | your laptop, calls AWS APIs | AWS service; CLI uploads template | your laptop synthesizes CloudFormation, then CloudFormation runs it |
| Tracks what exists | a **state file** (`terraform.tfstate`) | AWS keeps the **stack** | AWS keeps the **stack** |
| Preview | `terraform plan` | change sets | `cdk diff` / `cdk synth` |
| Multi-cloud | yes | AWS only | AWS only |
| Sweet spot | any cloud, large teams, modules | AWS-native, no extra tooling | developers who prefer loops/functions over YAML |

CDK **is** CloudFormation underneath: `make cdk-synth` shows the template it generates.

## Why this lab fences you

Namespacing (`ec2lab-<you>-…` names + `Student`/`Lab`/`Method` tags) lets many people share one account without colliding, and lets the instructor find and delete everything later even if your state files are gone. Tags are also what the IAM policy checks to decide whether an action is yours.

## Cost model in one paragraph

You pay per second for running instances (Windows includes the OS licence), per GB-month for disks, and per hour for public IPv4 addresses. NAT gateways (~$32/month), load balancers and Elastic IPs left idle are the classic surprise bills; this lab uses none of them. Stopping an instance doesn't stop disk or IP charges: only *terminating* does, which is what `make destroy-all` does.
