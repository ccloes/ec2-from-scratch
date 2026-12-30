# Instructor guide

Everything here runs from `admin/` with **your own admin credentials** (`cd admin && make help`). Students never see this folder's tooling.

## First time: create your admin `.env`

```bash
cd admin && make setup     # copies admin/.env.sample to admin/.env (git-ignored, chmod 600): AWS profile, region, expiry
```
Use an AWS profile or SSO login for your own access rather than pasting long-lived admin keys into the file. The student hand-outs in `admin/out/` are secrets too (also git-ignored). `make setup` refuses to continue if `admin/.env` is not ignored or is tracked by git.

## Before class (≈10 minutes, but start the quota request a day early)

```bash
export AWS_DEFAULT_REGION=us-west-2          # the region students will use (or set it in admin/.env)
cd admin
make quota N=12                              # what 12 students need vs. what the account allows
make quota N=12 REQUEST=--request            # ask AWS for the increases
make policy EXPIRES_HOURS=24                 # create the ONE shared student policy
make student STUDENTS="alice bob carol"      # one IAM user + API key each → admin/out/<name>.env
```

Send each student their `admin/out/<name>.env` over a private channel (DM, not a shared channel). They run `make setup FROM=<that file>` (or save it as `.env` themselves).

See [`examples/`](../examples): `alice.env.sample` shows exactly what the hand-out file looks like (fake AWS-documentation keys), and `student-welcome-message.md` is a ready-to-edit message to send with it.

**Dry run first.** Create a student called `test`, put its `.env` in a clone of this repo, and run `make tf-up verify-tf`, `make cfn-up verify-cfn`, `make cdk-up verify-cdk`, `make destroy-all`. The IAM policy was written against AWS's documented permission model but **has not been run against a live account by the author**; this 20-minute dry run is how you find out if your account's SCPs/permission boundaries add surprises. If a call is denied, the error names the action; add it to `admin/student-policy.json` and `make policy`.

### The dev container

`.devcontainer/devcontainer.json` starts the `lab` service from `compose.yaml` as the user `student`, with the repo at `/workspace`, and then runs `scripts/verify-env.sh`. Ask students to open it **before** class: the first build downloads several hundred megabytes, which is slow for a whole room on one Wi-Fi.

Student keys stay in the git-ignored `.env` (and `.keys/`) in the student's own copy of the repo. They survive a rebuild of the container and are never part of the image. Without VS Code: `docker compose up -d --build && docker compose exec lab bash` (then `localhost:33389` is not forwarded, so use `make rdp-<m>`).

The container can't see the AWS profiles on your own computer (`~/.aws`), so run the `admin/` commands outside it.

### Account limits that will bite (the defaults are small)

| Limit | Default | Why it matters |
|---|---|---|
| VPCs per region | 5 (default VPC counts) | each method = 1 VPC per student |
| Internet gateways per region | 5 | same |
| Running standard vCPUs | can be as low as 5 | each method = 2 instances × 2 vCPU = 4 vCPU |

`make quota` prints the numbers and the math. vCPU increases can take hours: ask early. Alternatively split the class across two regions (`REGION=us-east-1 make student …`).

## How the fence works (what the API keys can and cannot do)

One managed policy, `ec2lab-student-policy`, shared by every student. Each IAM user carries a tag `Student=<name>` and the policy compares against `${aws:PrincipalTag/Student}`, so no per-student policies are needed.

| Rule | Effect |
|---|---|
| Create VPC/subnet/IGW/route table/SG/key pair/instance **only if tagged** `Student=<you>` + `Lab=ec2-lab` | everything students build is findable by you |
| Modify/delete/terminate **only resources already tagged with their name** | can't touch each other's or your resources, including the default VPC |
| Subnet/SG/key pair for `RunInstances` must be theirs | can't launch into someone else's network |
| `RunInstances` instance types limited to `INSTANCE_TYPES` (t3.micro, t3.small, t3a.micro, t2.micro, t4g.micro, t4g.small) | no expensive instances |
| CloudFormation stacks only if named `ec2lab-<name>-*` and tagged | CFN/CDK can't be used as an escape hatch (it runs with their keys) |
| No IAM, NAT, EIP, VPC endpoints, EBS volumes/snapshots, S3, Lambda, spot, etc. | nothing else to leave running or to escalate with |
| Region locked to the lab region | one place to audit |
| **Hard expiry**: explicit Deny on everything after `EXPIRES_HOURS` | forgotten keys die on their own; `make policy EXPIRES_HOURS=48` extends everyone |

Deliberate trade-offs: students can read (not change) other students' resources and stacks (`Describe*`/`Get*`); they can launch any AMI (not only Amazon's) because an `ec2:Owner` condition is easy to get subtly wrong and instance types already cap the cost; Windows password retrieval works because `ec2:GetPasswordData` falls under `ec2:Get*`.

CDK works **without `cdk bootstrap`** (which needs IAM + S3 powers) because the app uses `CliCredentialsStackSynthesizer`. The CDK instances use the L1 `CfnInstance` because the L2 `Instance` always creates an IAM role.

## During class

```bash
make audit                          # what's tagged Lab=ec2-lab, who owns it, what's running
make students                       # lab IAM users
```

## After class — tear everything down centrally

```bash
make teardown STUDENT=alice         # one student: kill keys, sweep resources, delete IAM user
make teardown-all                   # everyone (asks for 'yes'); sweeps tagged orphans too
make nuke                           # teardown-all + deletes the shared policy → account back to pre-lab
make audit                          # should show nothing
```

`sweep.sh` finds resources by the `Lab=ec2-lab` / `Student=<name>` tags (it does not need anyone's Terraform state), deletes CloudFormation/CDK stacks first, then instances, key pairs, volumes, and each VPC's contents in dependency order, and finally cross-checks with the Resource Groups Tagging API. Use `bash sweep.sh --all --dry-run` to preview.

Belt and braces: set an **AWS Budget alert** (e.g. $10) on the account, and put a calendar reminder to run `make audit` the day after class.

## Choosing a different region, instance types or expiry

Set them in `admin/.env` (or on the command line):

```bash
REGION=us-east-1 EXPIRES_HOURS=8 INSTANCE_TYPES=t3.micro make policy
REGION=us-east-1 make student STUDENT=dave
```
The `.env` handed to the student carries the region; the repo needs no edits.

## Troubleshooting the fence

* *Student gets `UnauthorizedOperation` on something legitimate:* read the denied action in the error; check it is in `ChangeAndDeleteOwnResourcesOnly` / the create statements; add and `make policy`.
* *Resource built but not tagged?* The policy forces tags at creation, so it can't exist untagged; if you find one, it came from outside the lab.
* *Org SCPs deny `ec2:RunInstances`/tagging:* check with your cloud governance team before class.
