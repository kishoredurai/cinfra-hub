# tofu

OpenTofu configuration for a VPC (public + private subnets, internet gateway, optional
NAT gateway(s), optional S3 gateway endpoint) and an EKS cluster with a
managed node group, plus four add-ons built on top of it: EKS Pod Identity,
the EBS CSI driver, the AWS Load Balancer Controller, and Metrics Server.

```
tofu/
├── live/                 # root modules you run `tofu` in — one folder per cloud
│   ├── aws/
│   │   ├── scripts/      # create-state-bucket.sh — AWS CLI, creates the S3 state bucket
│   │   ├── main/         # root module — VPC / EKS / EC2 toggles, owns the backend
│   │   ├── tfvars/       # per stack: <name>.tfvars (input variables)
│   │   └── backend/      # per stack: <name>.hcl (where that stack's state lives)
│   ├── gcp/
│   │   ├── scripts/      # create-state-bucket.sh — gcloud, creates the GCS state bucket
│   │   ├── main/         # root module — network + public VM (local state)
│   │   ├── tfvars/       # gemini.tfvars
│   │   └── backend/      # gemini.hcl (for moving state to GCS later)
│   ├── azure/            # (empty) Azure root modules go here
│   └── oci/
│       ├── scripts/      # create-state-bucket.sh — OCI CLI, creates the state bucket
│       ├── main/         # root module — network + Always Free VM (local state)
│       ├── tfvars/       # per stack: <name>.tfvars
│       └── backend/      # per stack: <name>.hcl (for moving state to Object Storage later)
└── modules/              # reusable modules — one folder per cloud provider
    ├── aws/
    │   ├── vpc/           # VPC, subnets, IGW, NAT gateway(s), S3 gateway endpoint
    │   └── eks/           # EKS cluster + managed node groups
    │       └── addons/
    │           ├── eks-pod-identity/             # eks-pod-identity-agent EKS addon
    │           ├── ebs-csi-driver/                # aws-ebs-csi-driver EKS addon
    │           ├── aws-load-balancer-controller/  # AWS Load Balancer Controller (Helm)
    │           └── metrics-server/                # Metrics Server (Helm)
    ├── gcp/
    │   ├── network/          # custom-mode VPC + one regional subnet
    │   ├── compute-instance/ # VM + static public IP + firewall + dedicated service account
    │   └── storage-bucket/   # private versioned GCS bucket + retention + bucket IAM
    ├── azure/             # (empty) Azure modules go here
    └── oci/
        ├── network/          # VCN + internet gateway + public subnet + locked-down security list
        └── compute-instance/ # Always Free VM (A1.Flex or E2.1.Micro) with a public IP
```

Each cloud gets its **own root modules** under `live/<cloud>/` rather than
one shared root that calls every provider. Each cloud's root has its own
state backend (S3 / GCS / Azure Blob / OCI Object Storage), its own
credentials, and its own plan, so working on one cloud never needs
credentials for the others and a `plan`/`apply` can't touch another cloud.
Roots call modules from `modules/<cloud>/` the same way `live/aws/main/`
calls `../../../modules/aws/vpc` and `../../../modules/aws/eks`.

Everything below up to "GCP: public VM" / "OCI: Always Free VM" describes the AWS stack (`live/aws/`).

- `live/aws/scripts/create-state-bucket.sh` — one-time AWS CLI script that
  creates the S3 bucket used to store remote state for `main/` (private,
  versioned). It's a CLI script rather than OpenTofu because the bucket has
  to exist before anything can use it as a backend.
- `live/aws/main/` — the root module: `versions.tf`/`provider.tf`/`backend.tf`
  (setup), `variables.tf` (every input, declarations only — no values),
  `vpc.tf`/`eks.tf` (the actual module calls), `outputs.tf`. Calls
  `modules/aws/vpc` and `modules/aws/eks` and wires the VPC's outputs into the EKS
  module's inputs. State is stored in S3, and locking uses OpenTofu's
  native S3 lockfile (`use_lockfile = true`, OpenTofu >= 1.10) — no
  DynamoDB table required.
- `live/aws/tfvars/<name>.tfvars` + `live/aws/backend/<name>.hcl` — one
  pair per stack you want to stand up. The tfvars file holds its input
  variables (`project_name`, CIDRs, node group sizing, toggles, ...). The
  backend file says where *that stack's* state lives: the same shared
  bucket, but a **unique `key`** (`clusters/<name>/terraform.tfstate`), so
  every stack's state is fully separate, not just namespaced within a
  shared one. `main/` has no values of its own baked in; every stack is
  `main/` + this pair of files. See "Running multiple clusters" below.
- `modules/aws/vpc/` — standalone VPC module (usable outside this repo).
- `modules/aws/eks/` — standalone EKS module (usable outside this repo): creates
  the cluster + node groups, and owns four add-ons as nested submodules
  under `modules/aws/eks/addons/`, each gated by its own `enable_*` toggle.
  - `modules/aws/eks/addons/eks-pod-identity/` — installs the
    `eks-pod-identity-agent` EKS addon. This is the credential-delivery
    mechanism the other two IAM-needing add-ons below depend on; leave it
    enabled unless neither of them is.
  - `modules/aws/eks/addons/ebs-csi-driver/` — installs the `aws-ebs-csi-driver`
    EKS addon, with IAM permissions granted via EKS Pod Identity.
  - `modules/aws/eks/addons/aws-load-balancer-controller/` — installs the AWS
    Load Balancer Controller via its Helm chart, also via EKS Pod Identity.
  - `modules/aws/eks/addons/metrics-server/` — installs Metrics Server via its
    Helm chart (no AWS API calls, no IAM/Pod Identity needed).

Versions pinned as of 2026-08-24 (verify current values before applying to
prod — OpenTofu and EKS both ship new releases regularly):
- OpenTofu >= 1.13.0 (latest stable: 1.13.10)
- AWS provider ~> 6.57, kubernetes provider ~> 2.38, helm provider ~> 3.0
- `terraform-aws-modules/vpc/aws` ~> 6.6
- `terraform-aws-modules/eks/aws` ~> 21.0
- `terraform-aws-modules/eks-pod-identity/aws` ~> 1.0
- EKS cluster version default: 1.36 (newest generally available)

## Usage

### 1. Create the state bucket (once per account/environment)

```bash
cd live/aws/scripts
./create-state-bucket.sh                      # defaults: kishore-state in us-east-1
# or override: ./create-state-bucket.sh <your-bucket-name> <region>
```

Safe to re-run; an existing bucket is left in place. It prints the
`bucket`/`region` values for the `backend/*.hcl` files.

### 2. Point main/ at a cluster's state

Every cluster has its own `backend/<name>.hcl` (bucket +
unique `key`) — `backend/vault-cluster.hcl` and
`backend/prod.hcl` already default to `bucket = "kishore-state"`
in `us-east-1`; edit them if you used a different name/region in step 1.

```bash
cd ../main
tofu init -backend-config=../backend/vault-cluster.hcl
```

### 3. Plan/apply that cluster

```bash
tofu plan  -var-file=../tfvars/vault-cluster.tfvars
tofu apply -var-file=../tfvars/vault-cluster.tfvars
```

### 4. Connect kubectl

```bash
$(tofu output -raw configure_kubectl)
```

## Running multiple clusters

`main/` carries no cluster-specific values, and no cluster-specific
backend target either — every cluster is just "`main/` + a
`tfvars/<name>.tfvars` file + a `backend/<name>.hcl` file". Each
cluster's `backend/<name>.hcl` points at the same shared state bucket but a
**unique `key`** (`clusters/<name>/terraform.tfstate`), so each cluster's
state is a fully separate S3 object — not just a namespaced path inside a
shared one. That means switching which cluster you're operating on means
re-pointing the backend, via `-reconfigure`:

```bash
cd live/aws/main

# stand up the vault cluster
tofu init -reconfigure -backend-config=../backend/vault-cluster.hcl
tofu apply -var-file=../tfvars/vault-cluster.tfvars

# switch to prod — this re-targets main/'s backend, it does not touch
# vault-cluster's state
tofu init -reconfigure -backend-config=../backend/prod.hcl
tofu apply -var-file=../tfvars/prod.tfvars

# switch back
tofu init -reconfigure -backend-config=../backend/vault-cluster.hcl
tofu plan -var-file=../tfvars/vault-cluster.tfvars   # confirms no drift

# add another cluster
cp ../tfvars/prod.tfvars        ../tfvars/staging.tfvars
cp ../backend/prod.hcl          ../backend/staging.hcl
# edit staging.tfvars: at minimum project_name and vpc_cidr must be unique
# edit backend/staging.hcl: key = "clusters/staging/terraform.tfstate"
tofu init -reconfigure -backend-config=../backend/staging.hcl
tofu apply -var-file=../tfvars/staging.tfvars
```

Whichever backend you last ran `tofu init -reconfigure` against is
the one `tofu plan`/`apply`/`destroy`/`output` act on. To check which
that is: `jq .backend.config live/aws/main/.terraform/terraform.tfstate` prints
the currently configured bucket/key. When in doubt, just re-run
`init -reconfigure -backend-config=...` against the cluster you mean to
target before anything destructive — it's a no-op if you're already
pointed at it.

## Choosing what a stack creates

`live/aws/main/` is the single AWS root module. Each stack is one
`tfvars/<name>.tfvars` + `backend/<name>.hcl` pair with one state, and its tfvars switch on what
it creates. **Both components are off by default:**

| Toggle | Default | Creates |
| --- | --- | --- |
| `create_eks` | `false` | EKS cluster, node groups, add-ons (`modules/aws/eks`) |
| `create_instance` | `false` | One EC2 instance + security group, key pair, SSM role (`modules/aws/ec2-instance`) |

### Network: each component picks its own

| Component | Option | Network used |
| --- | --- | --- |
| EKS | `eks_create_vpc = true` (default) | New VPC with public + private subnets, NAT (`vpc_cidr`, `availability_zones`, `*_subnet_cidrs`, `enable_nat_gateway`, ...) |
| | `eks_create_vpc = false` + `eks_vpc_name` | Existing VPC found by its Name tag; private subnets for nodes, public for the control plane, picked by subnet Name tag |
| | `eks_create_vpc = false` + `eks_existing_vpc_id` | Existing VPC by ID, with `eks_existing_private_subnet_ids` / `eks_existing_public_subnet_ids` |
| Instance | `instance_use_eks_vpc = true` | This stack's EKS VPC, first public subnet (needs `create_eks = true`) |
| | `instance_create_vpc = true` (default) | New public-only VPC with no NAT gateway, so no hourly NAT cost (`instance_vpc_cidr`, `instance_availability_zones`, `instance_public_subnet_cidrs`) |
| | `instance_create_vpc = false` + `instance_vpc_name` | Existing VPC found by Name tag (e.g. another stack's `vault-vpc`), first public subnet |
| | `instance_create_vpc = false` + `instance_existing_vpc_id` | Existing VPC by ID, with `instance_subnet_id` |

`instance_subnet_id` overrides the instance's subnet in any mode. For
public access the subnet must route `0.0.0.0/0` to an internet gateway.

Name lookups match the VPC's `Name` tag, then pick subnets whose `Name` tag
matches `existing_public_subnet_name_patterns` (default `["*public*"]`) and
`existing_private_subnet_name_patterns` (default `["*private*"]`). That's
how `modules/aws/vpc` names subnets, so any VPC this repo created works as
is. For VPCs named differently, set the patterns, e.g.
`["*-pub-*"]` / `["*-pri-*"]`.

Every misconfiguration fails at `plan` with a clear error rather than
partway through an apply. That covers a missing VPC name or ID, an ID
without subnets, no matching subnets, a VPC name that doesn't exist,
`instance_use_eks_vpc` without EKS, and a subnet outside the given VPC.

Examples:
- **EKS cluster in its own VPC:** `vault-cluster.tfvars`, `prod.tfvars`, `training.tfvars`.
- **Instance only, in its own VPC:** `ec2-dev.tfvars`.
- **Cluster plus a jump box in the cluster's VPC:** a cluster's tfvars with
  `create_instance = true` and `instance_use_eks_vpc = true`.
- **Instance in another stack's VPC:** `ec2-dev.tfvars` with
  `instance_create_vpc = false` and `instance_vpc_name = "vault-vpc"`.

The instance gets the latest Amazon Linux 2023 or Ubuntu 24.04 AMI
(`instance_os`; arm64 automatically on Graviton types). A newer AMI being
published doesn't replace a running instance. It has IMDSv2 only and an
encrypted gp3 root volume. Only `instance_allowed_source_ranges` can reach
`instance_ingress_ports`. Connect with `tofu output -raw instance_ssh_command`
or, without opening any port, `tofu output -raw instance_ssm_command`.

```bash
cd live/aws/main

# instance-only stack
tofu init -reconfigure -backend-config=../backend/ec2-dev.hcl
tofu apply -var-file=../tfvars/ec2-dev.tfvars
$(tofu output -raw instance_ssh_command)

# same stack, but put the instance in the vault cluster's VPC
tofu apply -var-file=../tfvars/ec2-dev.tfvars \
  -var="instance_create_vpc=false" -var="instance_vpc_name=vault-vpc"

# a cluster in a VPC this repo didn't create
tofu init -reconfigure -backend-config=../backend/vault-cluster.hcl
tofu apply -var-file=../tfvars/vault-cluster.tfvars \
  -var="eks_create_vpc=false" \
  -var="eks_existing_vpc_id=vpc-0123456789abcdef0" \
  -var='eks_existing_private_subnet_ids=["subnet-aaa","subnet-bbb","subnet-ccc"]' \
  -var='eks_existing_public_subnet_ids=["subnet-ddd","subnet-eee","subnet-fff"]'
```

Turning a toggle off on an existing stack **destroys** what it created,
for example `create_instance = false` after the instance exists. So does
switching a component's network, which moves it to a new VPC. Check the
plan before applying.

## Toggles worth knowing about

- `cluster_name` — the EKS cluster's name; null means
  `"<project_name>-cluster"`. Set it explicitly in each cluster's tfvars.
  **Changing it on an existing cluster destroys and recreates the cluster.**
- `cluster_endpoint_public_access_cidrs` — who can reach the EKS API's
  public endpoint (kubectl/helm/tofu). Defaults to `0.0.0.0/0`; the
  tfvars restrict it to `103.184.107.79/32`. Keep
  `cluster_endpoint_private_access = true` so nodes can still reach the API.
- `enable_nat_gateway` — turn off entirely for a fully private/air-gapped
  design (nothing in private subnets gets outbound internet).
- `single_nat_gateway` vs `one_nat_gateway_per_az` — cost (1 NAT) vs
  resilience (1 NAT per AZ). Ignored if `enable_nat_gateway = false`.
- `enable_s3_gateway_endpoint` — routes S3 traffic (ECR pulls, app data)
  over the AWS backbone instead of through the NAT gateway; free, no
  reason to disable it unless you have a conflicting endpoint already.
- `eks_managed_node_groups` — map, so you can define multiple node groups
  (e.g. a spot pool and an on-demand pool) by adding more keys.
- `enable_ebs_csi_driver` / `enable_aws_load_balancer_controller` /
  `enable_metrics_server` — turn any add-on off if you don't need it (e.g.
  no EBS-backed PVCs, or you're running your own ingress).
- `enable_eks_pod_identity` — only turn this off if you've also disabled
  both `enable_ebs_csi_driver` and `enable_aws_load_balancer_controller`;
  otherwise those add-ons' pods have no way to get IAM credentials.
- `create_eks` / `create_instance`, and each one's network
  (`eks_create_vpc` / `eks_vpc_name`, `instance_create_vpc` /
  `instance_vpc_name` / `instance_use_eks_vpc`). See
  "Choosing what a stack creates" above.

## Destroy order

```bash
cd live/aws/main
tofu init -reconfigure -backend-config=../backend/vault-cluster.hcl   # pick the cluster
tofu destroy -var-file=../tfvars/vault-cluster.tfvars
```

The state bucket isn't managed by OpenTofu. To tear it down too (only
after every cluster is destroyed — this deletes all their state), empty it
in the S3 console (which removes old versions as well) and then delete it.
`aws s3 rb --force` alone won't work on a versioned bucket.

## GCP: public VM

`live/gcp/main/` creates a VPC + subnet (`modules/gcp/network`) and one
Compute Engine VM with a static public IP (`modules/gcp/compute-instance`).
A firewall rule opens `ingress_ports` (default: just 22) **only** to
`allowed_source_ranges` — set that to your own public IP. The VM runs as a
dedicated service account with no IAM roles, not the default compute SA.

State is kept **locally** in `live/gcp/main/terraform.tfstate` (gitignored),
so no bucket is needed. Back that file up: without it OpenTofu loses track
of the VM and network. To move state to GCS later, see the comment in
`main/backend.tf` (`scripts/create-state-bucket.sh` + `backend/gemini.hcl`).

Prerequisites: a GCP project, and credentials OpenTofu can use — either
`gcloud auth application-default login`, or a service-account key via
`GOOGLE_APPLICATION_CREDENTIALS=/path/to/key.json`.

```bash
# 1. edit live/gcp/tfvars/gemini.tfvars: project_id, allowed_source_ranges
#    (curl -4 ifconfig.me → "<ip>/32"), ssh_public_key_path
cd live/gcp/main
tofu init
tofu plan  -var-file=../tfvars/gemini.tfvars
tofu apply -var-file=../tfvars/gemini.tfvars

# 2. connect from your machine
$(tofu output -raw ssh_command)
```

**Backup bucket** (`create_backup_bucket = true`): `modules/gcp/storage-bucket`
creates a private, versioned bucket (`<project_id>-<project_name>-backup`)
that deletes objects after `backup_retention_days` (30). The VM's service
account gets `objectCreator` + `objectViewer` on it, so it can add and read
backups but not delete them, with no keys (it uses the metadata server).
OpenTodo on this VM uses it.

**Apps on the VM:** OpenTodo runs on k3s on this VM. The setup steps
(OpenTofu apply → DNS → `config/k3s/install.sh` → Argo CD) are in
[`../k8s/apps/opentodo/README.md`](../k8s/apps/opentodo/README.md) (cluster: [`../config/k3s/`](../config/k3s/README.md)).

SSH access has two modes:
- `enable_os_login = false` (default) — your local public key
  (`ssh_public_key_path`) is installed for `ssh_user`; connect with plain
  `ssh`. No gcloud needed.
- `enable_os_login = true` — keys are managed by GCP and tied to your
  Google identity; connect with `gcloud compute ssh`. Needs
  `roles/compute.osAdminLogin` (or `osLogin`) on the project.

If your public IP changes (new network, VPN), update
`allowed_source_ranges` and re-`apply` — only the firewall rule changes.

Destroy:

```bash
cd live/gcp/main
tofu destroy -var-file=../tfvars/gemini.tfvars
```

## OCI: Always Free VM

`live/oci/main/` creates a VCN + public subnet (`modules/oci/network`) and
one compute instance with a public IP (`modules/oci/compute-instance`),
sized to fit OCI's [Always Free](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm)
tier:

| Resource | Always Free limit (per tenancy, home region only) |
| --- | --- |
| `VM.Standard.A1.Flex` (Arm) | 2 OCPUs + 12 GB memory total (1,500 OCPU-h / 9,000 GB-h per month) |
| `VM.Standard.E2.1.Micro` (AMD) | 2 instances, 1/8 OCPU + 1 GB each |
| Boot + block volumes | 200 GB total; boot volume min 47 GB |
| Object Storage | 20 GB, 50,000 API requests/month |

The default is one A1 instance with 1 OCPU / 6 GB / 50 GB boot, Ubuntu 24.04
(half the A1 allowance). `enforce_free_tier = true` makes `plan` fail if
this instance's shape or size goes beyond those limits. It can't see
other instances in your tenancy, so keeping the tenancy-wide total in
budget is still up to you. Things to know:
- Always Free only applies in your tenancy's **home region**.
- Oracle **reclaims idle** Always Free instances: CPU, network (and
  memory, on A1) all under 20% at the 95th percentile over 7 days.
- A1 capacity is often short: on `Out of host capacity`, try another
  `availability_domain_number`, retry later, or use `VM.Standard.E2.1.Micro`.
- Only `allowed_source_ranges` (your IP) can reach `ingress_ports`. The
  subnet uses its own security list, not the VCN default one, which
  would allow SSH from anywhere.

### State

`live/oci/main/` currently uses the **local** backend: state is written to
`live/oci/main/terraform.tfstate` (gitignored). Back that file up, because
without it OpenTofu loses track of the VM and VCN it created. There's no
locking across machines, so run it from one place only.

### Steps

Prerequisites: an API signing key in `~/.oci/config` (`oci setup config`,
or Console → Profile → API keys → Add, then paste the generated config).

```bash
# 1. edit live/oci/tfvars/dev.tfvars: region, tenancy_ocid, compartment_id,
#    allowed_source_ranges (`curl -4 ifconfig.me` → "<ip>/32"), ssh_public_key_path
cd live/oci/main
tofu init
tofu plan  -var-file=../tfvars/dev.tfvars
tofu apply -var-file=../tfvars/dev.tfvars

# 2. connect from your machine (user: ubuntu on Ubuntu, opc on Oracle Linux)
$(tofu output -raw ssh_command)
```

### Moving state to OCI Object Storage later

`scripts/create-state-bucket.sh` and `backend/dev.hcl` are kept for
this, but aren't used right now. OpenTofu has no native OCI backend (Terraform's
`backend "oci"` doesn't exist in OpenTofu), so the remote option is the
**`s3` backend against OCI's
[Amazon S3 Compatibility API](https://docs.oracle.com/en-us/iaas/Content/Object/Tasks/s3compatibleapi.htm)**:
- endpoint: `https://<namespace>.compat.objectstorage.<region>.oci.customer-oci.com`,
  with path-style addressing and the AWS-only checks skipped. All of
  this is in `backend/dev.hcl`.
- credentials: an OCI **Customer Secret Key** (Console → Profile →
  Customer secret keys), exported as `AWS_ACCESS_KEY_ID` /
  `AWS_SECRET_ACCESS_KEY`. This is separate from the API signing key in
  `~/.oci/config` that the `oci` provider uses.
- **locking is off** (`use_lockfile = false`). S3-native locking uses
  conditional writes (`If-None-Match`), and OCI doesn't document support
  for that in its S3 Compatibility API, so it could silently not lock.
  To try it: set `use_lockfile = true`, re-init, start an `apply` and
  leave it at the prompt, then run `plan` in a second terminal. If the
  second one fails with "state lock", locking works.
- the bucket is private, versioned, and fits easily in the 20 GB free
  allowance.

```bash
# a. create the bucket with the OCI CLI (once per tenancy; safe to re-run)
cd live/oci/scripts
./create-state-bucket.sh <compartment-ocid>          # bucket name defaults to tofu-state
#   prints bucket / region / endpoint for ../backend/dev.hcl.
#   Uses OCI CLI profile "oci" with session auth by default; for an API key:
#   OCI_CLI_PROFILE=DEFAULT OCI_CLI_AUTH=api_key ./create-state-bucket.sh <compartment-ocid>

# Customer Secret Key for the s3 backend (the secret is shown only once):
oci iam customer-secret-key create --user-id <user-ocid> --display-name tofu-state

# b. in ../main/backend.tf, replace the local backend with: backend "s3" {}
#    then fill in region + endpoint in ../backend/dev.hcl
export AWS_ACCESS_KEY_ID=<customer-secret-key-access-key>
export AWS_SECRET_ACCESS_KEY=<customer-secret-key-secret>

cd ../main
tofu init -migrate-state -backend-config=../backend/dev.hcl  # copies local state up
```

Destroy:

```bash
cd live/oci/main
tofu destroy -var-file=../tfvars/dev.tfvars
```
