# campusbites-infra (Terraform for AWS)

Creates one server on AWS, installs Kubernetes (k3s) and Argo CD on it, creates the secrets, and points Argo CD at the
config repo. After that, Git does the rest.

**What gets created:** one EC2 server (Ubuntu 24.04, `m7i-flex.large`, 8 GB RAM), a fixed public IP, a firewall rule
(ports 80 and 22), an SSH key pair, and randomly generated database and login secrets.

**Cost:** the server and its public IP use your AWS credits. Create it when you need it and run `terraform destroy`
when the project is over. Do not leave it running for weeks.

## Steps (one person does this, from their own laptop)

**1. Install the tools:** Terraform (1.5 or newer) and the AWS CLI.

**2. Give Terraform access to your account.** Do not use the root account.
- AWS console, IAM, Users, create a user named `terraform`, attach the `AdministratorAccess` policy.
- Open the user, Security credentials, Create access key, choose "Command Line Interface".
- Run `aws configure` and paste the key and secret. Use the region you plan to deploy in.
- **Never paste these keys into chat, Git or a document.** Delete the key when the project is finished.

**3. Create an SSH key**
```bash
ssh-keygen -t ed25519 -f ~/.ssh/campusbites -N ""
```

**4. About checking the server size.** On some accounts AWS blocks the "describe" commands (you get *UnauthorizedOperation ... explicit deny in a service control policy*). That is a rule set by the AWS organization your account belongs to, not a mistake of yours. Skip the check: `terraform apply` itself is the real test, and this Terraform never needs those commands.

**5. Configure**
```bash
cp terraform.tfvars.example terraform.tfvars
# edit it: paste the contents of ~/.ssh/campusbites.pub and choose an admin password
# (the config repo URL is already set to https://github.com/ShahHunain/campusbites-config.git)
```

**6. Create everything**
```bash
terraform init
terraform plan
terraform apply
```
When it finishes, note the `public_ip` output. The server keeps installing for about 8 more minutes.

**7. Watch the bootstrap**
```bash
ssh -i ~/.ssh/campusbites ubuntu@<public_ip>
sudo tail -f /var/log/campusbites-bootstrap.log      # finished when you see "bootstrap finished"
kubectl get pods -A                                   # all pods should reach Running
```
The log ends with the Argo CD admin password (username `admin`).

**8. Tell the config repo your server address** (on any laptop with the config repo cloned):
```bash
./scripts/configure.sh <public_ip>
git add -A && git commit -m "Configure server address" && git push
```

Then open `http://argocd.<public_ip>.sslip.io`. Addresses ending in `sslip.io` are a free service that simply points
the name back at the IP in it, so we need no domain.

## Set a billing alert first
AWS console, Billing, Budgets, create a budget with an email alert, so you notice before credits run out.

## Tear down
```bash
terraform destroy
```

## If apply fails

| Message | What to do |
|---|---|
| `UnauthorizedOperation ... explicit deny in a service control policy` on a *Describe* call | Set `subnet_id` and/or `ami_id` in `terraform.tfvars` (the console shows both: EC2, Launch instance, pick Ubuntu 24.04 and a default subnet) so Terraform does not need to look them up |
| `Unsupported ... instance type ... not supported in your requested Availability Zone` | Set `availability_zone` (for example `ap-south-1a`) and apply again |
| An explicit deny on `RunInstances` or the instance type | The organization does not allow that size. Send the exact message, and we will choose an allowed one |

## Things to know
- `terraform.tfstate` contains the generated secrets. Keep it on one laptop, never commit it, and back it up privately.
- SSH accepts keys only (no passwords). `ssh_allowed_cidrs` defaults to everyone; restrict it to your IPs if you can.
- If the bootstrap fails halfway, fix the cause and re-run it on the server: `sudo bash /var/lib/cloud/instance/scripts/part-001`.
- Argo CD and the app use plain HTTP (no certificate). Adding HTTPS is possible later but is not part of the first version.
