# campusbites-infra (Terraform)

Infrastructure as code for CampusBites. Two independent Terraform root modules create the same platform in two places:

| Module | Where it runs | Cost | Used for |
|---|---|---|---|
| `./` (this folder) | one AWS EC2 server with k3s | AWS credits | the real dev and prod environments, the demo |
| `local-kind/` | Docker on your own computer (kind) | free | trying everything locally, CI end-to-end test |

Both install **Argo CD v3.5.9**, create the app namespaces with the `restricted` Pod Security level, generate the
secrets, and create the **root application** that points Argo CD at the config repo. After that, Git decides what runs.

```mermaid
flowchart LR
  TF[terraform apply] --> AWS[AWS: VPC default subnet, security group, EIP, key pair, EC2]
  AWS --> BOOT[bootstrap.sh on first boot: k3s, namespaces + PSA labels, secrets, Argo CD, root app]
  TF --> KIND[local-kind: kind cluster, Traefik, metrics-server, namespaces, secrets, Argo CD Helm chart, root app]
  BOOT --> ROOT[root Application]
  KIND --> ROOT
  ROOT -->|argocd/apps or argocd/local| CFG[(campusbites-config on GitHub)]
  CFG --> APPS[campusbites-dev, campusbites-prod, monitoring]
```

## Option A: local, free (kind)

Needs **Docker Desktop** (6 GB of memory for Docker), **Terraform 1.5+** and **kubectl**. Virtualization must be on
in the BIOS for Docker Desktop on Windows.

```powershell
cd local-kind
terraform init
terraform plan
terraform apply                       # about 5 minutes, then Argo CD needs about 5 more to deploy everything
$env:KUBECONFIG = terraform output -raw kubeconfig
kubectl -n argocd get applications    # wait until all are Synced and Healthy
terraform output                      # the addresses
```

| Address | What |
|---|---|
| http://argocd.127.0.0.1.sslip.io | Argo CD (user `admin`, password: see `terraform output password_commands`) |
| http://dev.127.0.0.1.sslip.io | dev (demo users: `student@campusbites.local` / `Student@12345`) |
| http://app.127.0.0.1.sslip.io | prod |
| http://grafana.127.0.0.1.sslip.io | Grafana (user `admin`) |

The canteen admin is `admin@campusbites.local` with the password from `terraform output -raw admin_password`.
`*.127.0.0.1.sslip.io` is a public DNS name that points back at your own computer, so no hosts-file edit is needed.

Remove everything: `terraform destroy` (or `kind delete cluster --name campusbites`, then delete `terraform.tfstate`).

The GitHub workflow `terraform.yml` runs exactly this `apply` on every pull request, waits for Argo CD, tests the
app through the ingress and destroys the cluster again.

## Option B: AWS (the project server)

**What gets created:** one EC2 server (Ubuntu 24.04, `m7i-flex.large`, 2 vCPU, 8 GB, 30 GB encrypted gp3 disk), a fixed
public IP, a security group (ports 80 and 22 only), an SSH key pair, and randomly generated database and JWT secrets.
The project server runs in **ap-southeast-2 (Sydney)**.

**Cost:** the server and its IP use AWS credits. Create it when needed and `terraform destroy` when the project is over.
Set a billing alert first: AWS console, Billing, Budgets, create a budget with an email alert.

### Steps (one person does this, from their own laptop)

**1. Tools:** Terraform 1.5 or newer, the AWS CLI. **2. Access:** an IAM user (never the root account) with an access
key, configured with `aws configure`. Never paste the keys into chat, Git or a document; delete the key at the end.

**3. SSH key**
```powershell
ssh-keygen -t ed25519 -f $HOME\.ssh\campusbites      # press Enter twice: no passphrase
```

**4. Configure**
```powershell
Copy-Item terraform.tfvars.example terraform.tfvars
notepad terraform.tfvars     # paste the contents of $HOME\.ssh\campusbites.pub, choose an admin password
```

**5. Create**
```powershell
terraform init
terraform validate
terraform plan -out tfplan
terraform apply tfplan
```
Note the `public_ip` output. The server keeps installing for about 8 more minutes.

**6. Watch the bootstrap**
```powershell
ssh -i $HOME\.ssh\campusbites ubuntu@<public_ip>
sudo tail -f /var/log/campusbites-bootstrap.log      # finished at "bootstrap finished"
kubectl get pods -A
```
Passwords are never printed. On the server:
```bash
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo   # Argo CD, user admin
kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d; echo      # Grafana, user admin
```

**7. If the IP changed** (a new server), write it into the config repo: `./scripts/configure.sh <public_ip>` there, and
merge that change through a pull request. Then open `http://argocd.<public_ip>.sslip.io`.

**Tear down:** `terraform destroy`

### Changing a running server

`user_data` and `ami` are in `ignore_changes`: editing `bootstrap.sh.tftpl` later never rebuilds the running server.
Things the bootstrap does that an older server is missing are applied once by hand. For the current server:

```bash
# Pod Security labels (added to the bootstrap in December 2026)
for env in dev prod; do
  kubectl label namespace campusbites-$env --overwrite pod-security.kubernetes.io/enforce=restricted \
    pod-security.kubernetes.io/warn=restricted pod-security.kubernetes.io/audit=restricted
done
```

## Terraform state

- `terraform.tfstate` contains the generated secrets and the admin password. It is in `.gitignore`. Never commit it,
  never paste it anywhere. Keep it on one laptop and back it up privately (for example an encrypted zip).
- Only one person runs `apply` for the AWS module. Two people with two state files would create two servers.
- For a team that shares state, move it to a remote backend with locking. Create a private, versioned, encrypted S3
  bucket, then add this file and run `terraform init -migrate-state`:

```hcl
# backend.tf
terraform {
  backend "s3" {
    bucket       = "campusbites-tfstate-<your-account-id>"
    key          = "campusbites/terraform.tfstate"
    region       = "ap-southeast-2"
    encrypt      = true
    use_lockfile = true
  }
}
```

## If apply fails

| Message | What to do |
|---|---|
| `UnauthorizedOperation ... explicit deny in a service control policy` on a *Describe* call | Set `subnet_id` and/or `ami_id` in `terraform.tfvars` so Terraform does not need to look them up |
| `Unsupported ... instance type ... not supported in your requested Availability Zone` | Set `availability_zone` (for example `ap-southeast-2a`) and apply again |
| An explicit deny on `RunInstances` or the instance type | The organization does not allow that size: choose an allowed one in `instance_type` |
| local-kind: `Cannot connect to the Docker daemon` | Start Docker Desktop. On Windows it needs virtualization enabled in the BIOS and WSL 2 |
| local-kind: `port 80 is already allocated` | Something else uses port 80 (IIS, Skype, another cluster). Stop it, or delete the other kind cluster |

## Things to know

- SSH accepts keys only. `ssh_allowed_cidrs` defaults to everyone; restrict it to your own IP if you can.
- The secrets reach the server through EC2 user data. IMDSv2 is enforced, the disk is encrypted, and only `root` and
  the `ubuntu` user exist on the server. Anyone with SSH access can read the secrets, which is acceptable for this project.
- Argo CD, the app and Grafana use plain HTTP (no certificate, no domain). HTTPS would be the next step (cert-manager).
- If the bootstrap fails halfway, fix the cause and re-run it on the server: `sudo bash /var/lib/cloud/instance/scripts/part-001`.
