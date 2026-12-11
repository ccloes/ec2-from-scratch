# Example welcome message to send each student

Copy, fill in the `<...>` parts, and send it **privately** (DM or email), with that student's
`admin/out/<name>.env` file attached. Never post the attachment in a shared channel.

---

**Subject: EC2 from Scratch: your lab keys**

Hi `<name>`,

Thanks for joining the EC2 mentoring session on `<date>`. By the end you'll SSH into a Linux server and
Remote Desktop into a Windows server that you built yourself in AWS, using Terraform, CloudFormation and CDK.

**Before the session (15 minutes, from a bare laptop)**

1. Get the code: `git clone <repo-url>` (or download the ZIP from the repo page), then `cd ec2-from-scratch`.
2. Install the tools: `make prereqs`  (Windows users: set up WSL2 first, steps are in the README).
3. Install an RDP client: Windows App on Mac, built-in Remote Desktop Connection on Windows, Remmina on Linux.

**Your credentials (attached: `<name>.env`)**

- Save the attachment somewhere outside the repo (e.g. Downloads), then run:
  `make setup FROM=~/Downloads/<name>.env`
  This creates your private `.env` in the repo, locks it down (chmod 600) and confirms git will ignore it.
- Then run `make check`. You should see "Tools OK, credentials OK".
- Treat the file like a password: don't forward it, paste it in chat, or commit it. After setup you can delete the download.
- Your name in the lab is **`<name>`**: everything you build is named `ec2lab-<name>-...` and tagged with it.
- The keys only work in **`<region>`**, can only create small EC2 resources tagged with your name, and **stop working at `<expiry date/time>`**.

**During the session**

Follow the README quests. Do one method at a time; each ends with `make verify-<tf|cfn|cdk>`.
The finish line is `make ssh-tf` (Linux shell) and `make rdp-tf` (Windows password).

**Afterwards (important)**

Run `make destroy-all` to remove everything you built. I will also sweep the account on `<date>`,
but please clean up your own: it takes one command.

Questions? `<your Slack channel / email>`

`<your name>`
