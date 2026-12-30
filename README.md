# 🚀 EC2 from Scratch

**Goal:** by the end of this session you can **SSH into a Linux server** and **Remote Desktop into a Windows server** that *you* built in AWS — three different ways — and then tear it all down with one command.

| Quest | Tool | You'll learn |
|---|---|---|
| 1 | **Terraform** | declarative infrastructure, plan/apply, state |
| 2 | **CloudFormation** (AWS CLI only) | what the other two tools actually produce under the hood |
| 3 | **AWS CDK** | infrastructure in a real programming language (TypeScript) |

Each quest builds the same thing: a private network, a Linux box (SSH + a tiny web page) and a Windows box (RDP).

---

## Do I really need a VPC to run an EC2 instance?

**Every instance lives in a VPC** (a virtual network). Most accounts ship with a *default* VPC, so for a one-off server you can skip creating one. We build our own because:

1. the lab credentials are fenced to resources *you* created (so you can't wreck, or use, anyone else's network), and
2. a server is only reachable if you understand the five pieces below. That's the lesson.

```mermaid
flowchart TD
    net([Internet]) --- igw["Internet Gateway<br/>the door to the internet"]
    subgraph vpc["VPC 10.x.0.0/16"]
        rt["Route table<br/>0.0.0.0/0 goes to the Internet Gateway<br/>how to reach the door"]
        subgraph subnet["Public subnet 10.x.1.0/24"]
            sg{{"Security group (firewall)<br/>ports 22, 80, 3389 from YOUR IP only"}}
            lin["Linux t3.micro<br/>SSH :22 and web :80"]
            win["Windows t3.micro<br/>RDP :3389"]
        end
    end
    igw --- rt --- sg
    sg --- lin
    sg --- win
    key["Key pair<br/>SSH login for Linux, decrypts the Windows Administrator password"] -.-> lin
    key -.-> win
    ami["AMI<br/>newest Amazon Linux 2023 and Windows Server 2022, looked up automatically"] -.-> lin
    ami -.-> win
```

No NAT gateway, no load balancer, no Elastic IPs, no IAM roles: those cost money (or need powers your keys don't have). More in [`docs/CONCEPTS.md`](docs/CONCEPTS.md).

---

## Step 0 — Get ready (start from a bare machine)

### The easy way: the dev container

The repo describes its own ready-made workspace: a small Linux container with every tool the lab needs (AWS CLI v2 with the Session Manager plugin, Terraform, Node.js, jq), and a normal user called `student`. It's the same on every computer.

1. Install [Docker Desktop](https://www.docker.com/products/docker-desktop/) (on Linux, [Docker Engine](https://docs.docker.com/engine/install/) with Compose) and start it. Then install [VS Code](https://code.visualstudio.com/) with the [Dev Containers](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers) extension.
2. Clone the repo. **On Windows, do this inside WSL** (`wsl --install -d Ubuntu` in PowerShell, then use the Ubuntu terminal). In a Windows folder, file permissions don't work and ssh will refuse your key.
   ```bash
   git clone <repo-url> && cd ec2-from-scratch && code .
   ```
3. In VS Code, press `F1` and choose **Dev Containers: Reopen in Container**. The first time takes a few minutes. It ends with `🚀 Ready`.
4. Install a Remote Desktop client on **your own computer**, not in the container: **Windows App** on macOS (free, Mac App Store), the built-in **Remote Desktop Connection** (`mstsc`) on Windows, or Remmina on Linux.

Run every `make` command in this README in **a terminal in that VS Code window**.

> **Work laptop?** Docker Desktop needs a paid plan at larger companies. Docker Engine inside WSL or Linux doesn't, and neither does installing the tools yourself, below.
>
> **GitHub Codespaces** also reads these files, but the firewall then lets in the codespace, not your computer: `make verify-<m>` and `make ssh-<m>` work, while your own browser and RDP client can't reach the servers directly.

### Or install the tools yourself

You need **git** and **make** to get started; `make prereqs` installs the rest (AWS CLI v2, Terraform, Node.js, jq).

<details><summary><b>🍎 macOS</b></summary>

```bash
xcode-select --install              # gives you git + make
# Install Homebrew from https://brew.sh, then:
git clone <repo-url> && cd ec2-from-scratch
make prereqs
```
For RDP, install **Windows App** (free, Mac App Store).
</details>

<details><summary><b>🪟 Windows</b></summary>

Use WSL2 (a real Ubuntu inside Windows). In PowerShell **as Administrator**:
```powershell
wsl --install -d Ubuntu     # reboot when asked, then open "Ubuntu" from the Start menu
```
Then inside Ubuntu:
```bash
sudo apt-get update && sudo apt-get install -y git make
git clone <repo-url> && cd ec2-from-scratch
make prereqs
```
For RDP, use the built-in **Remote Desktop Connection** (`mstsc`) app in Windows (not inside WSL).
</details>

<details><summary><b>🐧 Linux (Ubuntu/Debian/Fedora/Amazon Linux)</b></summary>

```bash
sudo apt-get install -y git make     # or: sudo dnf install -y git make
git clone <repo-url> && cd ec2-from-scratch
make prereqs
```
For RDP install Remmina (`sudo apt-get install remmina`).
</details>

`<repo-url>` is the clone URL your instructor gives you.
No `git clone` access? On the repo page choose **Code → Download ZIP**, unzip, and `cd` into it.
Check either way at any time with `make verify-env`.

## Step 1 — Create your private `.env` (the right way to keep secrets)

Your instructor sends you an `.env`-style file with your AWS keys, the region and your **STUDENT** name. That name is your namespace: everything you build is called `ec2lab-<yourname>-…` and tagged with it.

```bash
make setup                          # interactive: copies .env.sample to .env and asks for your values (secret typed hidden)
# or, if you were sent a file, put it in this folder first (in VS Code, drag it onto the file list):
make setup FROM=yourname.env
make check                          # ✅ tools OK, credentials OK
```

Git ignores every `.env` file, so `yourname.env` can't be committed. Delete it once `make check` passes. The dev container can read your `.env`, but it is never copied into its image.

What `make setup` teaches (and enforces):

* real values live **only** in `.env`, never in `.env.sample` (the sample is the safe, committed template)
* `.env` is listed in `.gitignore`: setup refuses to continue if it isn't, or if git is tracking it
* the file is locked down with `chmod 600` so only you can read it
* it never prints your secret

> `make check` refuses to run if the keys aren't the lab's, so you can't accidentally build in some other AWS account.
> Never paste `.env` into Slack, tickets or screenshots. The keys stop working automatically when the session expires; if you think they leaked, tell your instructor.

## Step 2 — The quests

Pick any order. Do **one method at a time** (AWS limits how many networks the shared account can hold) and run its `-down` before the next, or just `make destroy-all` at the end.

### 🏗️ Quest 1: Terraform
```bash
make tf-plan        # read what it WOULD do (nothing is created)
make tf-up          # build it (~2 min)
make verify-tf      # 🏁 proves SSH and RDP work (retries while Windows boots, up to 10 min)
```
Read the code in [`terraform/main.tf`](terraform/main.tf): top to bottom, it's the diagram above.

### 📚 Quest 2: CloudFormation (just the AWS CLI)
```bash
make cfn-up
make verify-cfn
```
The whole thing is [`cloudformation/ec2-lab.yaml`](cloudformation/ec2-lab.yaml). It's one `aws cloudformation deploy` command. Terraform and CDK are in many ways *nicer ways to write this file*.

### 🧱 Quest 3: CDK
```bash
make cdk-synth      # turn ~100 lines of TypeScript into the CloudFormation template. No AWS changes
make cdk-up
make verify-cdk
```
Compare [`cdk/lib/ec2-lab-stack.ts`](cdk/lib/ec2-lab-stack.ts) with the YAML. One `new ec2.Vpc(...)` replaced 7 resources.

## 🏁 The finish line: get in!

```bash
make ssh-tf         # opens a shell on your Linux server (also ssh-cfn, ssh-cdk)
make rdp-tf         # prints the Windows Administrator password + writes an .rdp file
```
For RDP, open the `.rdp` file (or paste the IP into your RDP client), user **Administrator**, and the printed password. Windows needs ~5–10 minutes after launch to generate the password, so if it says "still generating", grab a coffee ☕.

Also: `make info-tf` (IPs), and visit `http://<linux-ip>` for the web page you deployed. `make quest` shows your badges 🏅.

> **Windows feels slow?** t3.micro has 1 GB RAM. Use `make tf-up WINDOWS_TYPE=t3.small` (about twice the price, still pennies).

## Step 3 — 🧹 Tear it ALL down (do not skip!)

```bash
make destroy-all
```
Destroys all three methods, your key pair and local state, then checks AWS to confirm nothing of yours is left. Run it again if it complains. If it still complains, tell your instructor — they can sweep your namespace from their side.

## Cost

Everything defaults to **free-tier-eligible `t3.micro`** with an 8 GB (Linux) / 30 GB (Windows) disk and no extras. If the account is on the AWS free tier, this is $0; on a regular account it's roughly **5¢ per hour per method** (Linux + Windows licence + two public IPv4 addresses), so a 2-hour session costs pennies. The danger is leaving things running for weeks, hence `make destroy-all`.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `AWS credentials are not working` | `.env` missing or in the wrong folder (run `make setup`); keys expired (ask your instructor) |
| `VpcLimitExceeded` / `InternetGatewayLimitExceeded` | Too many networks in the account: `make destroy-all`, tell your instructor |
| `UnauthorizedOperation` | You tried something outside the lab's fence (other region, bigger instance, another student's resource) |
| SSH `Connection timed out` | Your IP changed (VPN/Wi-Fi). Re-run `make <m>-up`: it updates the firewall with your new IP. Or set `MY_CIDR=x.x.x.x/32` |
| `Permission denied (publickey)` | Use `make ssh-tf` (it picks the right key file), user is `ec2-user` |
| "password still generating" | Wait. Windows takes 5–10 min on first boot |
| `cdk` complains about bootstrap | We deliberately don't bootstrap (it needs IAM). Make sure you're using `make cdk-up` |

## Instructors

See [`docs/INSTRUCTOR.md`](docs/INSTRUCTOR.md): create locked-down student API keys, size account limits, audit, and tear everything down centrally. Start with `cd admin && make setup`.

## Layout

```
.devcontainer/        the ready-made workspace (with compose.yaml)
.env.sample           safe template for your private .env (make setup)
Makefile              student commands (make help)
scripts/              prereq installer, readiness check, env setup, credential check, ssh/rdp/verify helpers, badges
terraform/            Quest 1
cloudformation/       Quest 2
cdk/                  Quest 3
admin/                instructor console: .env setup, student policy, key creation, sweeper, quotas
docs/                 concepts + instructor guide
```

## License

[Apache License 2.0](LICENSE)
