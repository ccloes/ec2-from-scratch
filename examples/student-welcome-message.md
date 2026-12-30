# Example welcome message to send each student

Copy, fill in the `<...>` parts, and send it **privately** (DM or email), with that student's
`admin/out/<name>.env` file attached. Never post the attachment in a shared channel.

---

**Subject: EC2 from Scratch: your lab keys**

Hi `<name>`,

Thanks for joining the EC2 mentoring session on `<date>`. By the end you'll SSH into a Linux server and
Remote Desktop into a Windows server that you built yourself in AWS, using Terraform, CloudFormation and CDK.

**Before the session (20 minutes, from a bare laptop)**

1. Install Docker Desktop, VS Code and its Dev Containers extension. Links are in the README, Step 0, along with
   a way that doesn't need Docker (`make prereqs`).
2. Get the code: `git clone <repo-url>` (on Windows, inside WSL). Open the folder in VS Code and choose
   **Reopen in Container**. Wait for "Ready". The first time downloads a lot, so please don't leave it for the day.
3. Install an RDP client: Windows App on Mac, built-in Remote Desktop Connection on Windows, Remmina on Linux.

**Your credentials (attached: `<name>.env`)**

- Put the attachment in the `ec2-from-scratch` folder (git ignores it), then run in VS Code's terminal:
  `make setup FROM=<name>.env`
  This creates your private `.env` in the repo, locks it down (chmod 600) and confirms git will ignore it.
- Then run `make check`. You should see "Tools OK, credentials OK".
- Treat the file like a password: don't forward it, paste it in chat, or commit it. After setup, delete the attachment and the copy.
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
