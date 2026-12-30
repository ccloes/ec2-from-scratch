# Connecting with AWS Systems Manager Session Manager (no open ports)

Instead of opening ports 22 and 3389 to your IP, you can reach both instances **through AWS**. Your CLI talks to
the Session Manager service; an agent on the instance (preinstalled on Amazon Linux 2023 and Windows Server 2022)
holds the other end. No inbound firewall rule, no public reachability needed.

| What | Command | Notes |
|---|---|---|
| Shell on Linux | `make ssm-tf` | no SSH key, no port 22 |
| Real SSH on Linux, tunnelled | `make ssh-ssm-tf` | uses your key; `scp`/port forwards work too |
| RDP to Windows, tunnelled | `make rdp-ssm-tf` | prints the password, then forwards RDP to **localhost:33389**; keep the terminal open and point your RDP client at `localhost:33389` |

(`-tf` can be `-cfn` or `-cdk`.) The classic `ssh-<m>` / `rdp-<m>` commands keep working.

## One-time setup

**Instructor** (once per account):

```bash
cd admin
make ssm-role        # creates role ec2lab-ssm-role + instance profile ec2lab-ssm-profile (AmazonSSMManagedInstanceCore only)
make policy          # publishes BOTH shared student policies (the 2nd one carries the SSM permissions)
make update-students # make sure every existing student has both policies attached
```

**Student:** the dev container already has the Session Manager plugin, and VS Code forwards port 33389 from it to your own
computer, so `localhost:33389` works in your RDP client. (If VS Code's **Ports** tab shows another local port, use that one.)
Without the dev container, `make prereqs` installs the Session Manager plugin for the AWS CLI (macOS: Homebrew cask; Ubuntu/WSL and
Fedora: official package). Then `make <m>-up` as usual: the instances launch wearing the lab instance profile.
Give them 2-5 minutes after boot to appear as *Online*; `make verify-<m>` checks this and prints a warning (not a
failure) if they haven't registered yet. To launch without it: `make tf-up SSM_PROFILE=`.

## What the student keys may do (policy `ec2lab-student-ssm-policy`)

| Allowed | Limited to |
|---|---|
| `ssm:StartSession` | instances tagged `Student=<you>` (tag comes from the IAM user), and only the documents `SSM-SessionManagerRunShell`, `AWS-StartSSHSession`, `AWS-StartPortForwardingSession` (local forward only: no hopping to other hosts) |
| `ssm:TerminateSession`, `ResumeSession` | their own sessions (`session/${aws:username}-*`) |
| `ssm:DescribeInstanceInformation`, `GetConnectionStatus`, `DescribeSessions` | the lab region |
| `iam:PassRole` | exactly `ec2lab-ssm-role`, only to `ec2.amazonaws.com`; they can attach it, never create or edit roles |
| `iam:GetInstanceProfile` | exactly `ec2lab-ssm-profile` |

The same hard-expiry Deny as the main policy is included, so SSM access ends with the session too.

## Updating all students after a policy change

The policies are shared managed policies, so **`make policy` already updates every student instantly**. To also reconcile
the users themselves (tags, attached policies, stray extras) use:

```bash
cd admin
make update-students                 # republish policies, fix Student/Lab tags, re-attach both policies, report extras
make update-students STRICT=--strict # also detach unknown policies and delete inline policies
make update-students EXPIRES_HOURS=48 # extend everyone's expiry while you're at it
```
It prints one row per student and exits non-zero if something needs attention (e.g. a user in a group, which you
must remove by hand).

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| `SessionManagerPlugin is not found` / "plugin is not installed" | `make prereqs`, or install it from the AWS docs |
| `TargetNotConnected` | instance not registered yet (wait 2-5 min), no instance profile (instructor skipped `make ssm-role`, or `SSM_PROFILE=` was empty), or it can't reach the internet |
| `AccessDeniedException ... ssm:StartSession` | instance isn't tagged with your name, wrong region, session expired, or the 2nd policy isn't attached (`make update-students`) |
| `iam:PassRole` denied at `*-up` | the 2nd policy isn't attached, or the role name differs from `ec2lab-ssm-role` |
| `InvalidParameterValue: Value (ec2lab-ssm-profile) for parameter iamInstanceProfile.name is invalid` | the instructor hasn't run `make ssm-role` |
| RDP client can't connect to `localhost:33389` | the `make rdp-ssm-<m>` terminal was closed; port in use (`LOCAL_RDP_PORT=33390 make rdp-ssm-tf`) |

Like the rest of the policy, these permissions were written from AWS's documented model and have not been run against a live
account by the author: include `make ssm-tf`, `ssh-ssm-tf` and `rdp-ssm-tf` in your dry run.
