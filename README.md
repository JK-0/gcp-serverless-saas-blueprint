# Google Cloud serverless SaaS blueprint

[![CI](https://github.com/JK-0/gcp-serverless-saas-blueprint/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/JK-0/gcp-serverless-saas-blueprint/actions/workflows/ci.yml)
[![Terraform 1.10+](https://img.shields.io/badge/Terraform-1.10%2B-844FBA?logo=terraform&logoColor=white)](versions.tf)
[![google provider 8.x](https://img.shields.io/badge/google_provider-8.x-4285F4?logo=googlecloud&logoColor=white)](versions.tf)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue)](LICENSE)

[Architecture](docs/architecture.md) · [Operations](docs/operations.md) · [Examples](examples/)

Terraform for running a small SaaS product on Google Cloud Run. Apps scale to zero, you pay only while they handle requests, and light traffic fits in the monthly free allowance. GitHub deploys without a stored key, and secrets stay in Secret Manager.

```mermaid
flowchart LR
    U["Users"] -- HTTPS --> W
    U -- HTTPS --> A
    subgraph GCP["Google Cloud project"]
        subgraph RUN["Cloud Run"]
            W["web app<br/>0 to 3 instances"]
            A["api app<br/>0 to 3 instances"]
            J["Jobs<br/>report, migration"]
        end
        S["Cloud Scheduler"] --> J
        SM["Secret Manager"] --> RUN
        AR["Artifact Registry<br/>recent images only"] --> RUN
        B["Budget"]
    end
    G["GitHub Actions"] -- "push image (OIDC)" --> AR
    G -- deploy --> RUN
    RUN --> X["External services<br/>Postgres, storage, email, payments"]
    B -- email --> O["You"]
```

I designed this architecture for a real project, where it runs in production, set up with scripts. This repository is a generalised Terraform version: all names, domains and addresses are examples. Its tests use a simulated Google Cloud, so review `terraform plan` before your first apply.

## What you get

| Area | Resources |
|---|---|
| **Apps** | Any number of Cloud Run services, public or private, each with its own service account |
| **Jobs** | Scheduled jobs, and jobs you start yourself, such as database migrations |
| **Secrets** | Secret Manager, with each app able to read only its own secrets |
| **Deploys** | GitHub access through Workload Identity Federation, limited to one repository and branch |
| **Images** | A private registry that deletes old images |
| **Cost control** | A cap on instances, a budget that warns by email, a usage report against the free allowance |
| **Domains** | Custom domains with free certificates that renew automatically |

It creates **no database**. Bring your own PostgreSQL, for example from a provider with a free serverless plan, and store its URL as a secret.

## Is it right for your project?

**It fits** products with light or uneven traffic, run by one person or a small team:

- **Early SaaS products and MVPs**: invoicing, booking, CRM and similar tools.
- **Business websites with an admin area** and occasional visitors.
- **APIs, webhooks and MCP servers** that wait for requests most of the day.
- **Internal tools and demos** that need a real domain and HTTPS.

It suits anything that runs in a container: Django, FastAPI, Rails, Node.js, Go and others.

**Choose something else** when you need:

| Need | Better fit |
|---|---|
| An instant first response after idle time | `min_instances = 1`, for about $10 a month |
| Work that continues after the response is sent | Instance-based billing, Cloud Tasks or a job |
| Long-lived WebSocket connections | A server, since an open connection is billed all the time |
| A CDN, a firewall, or low latency worldwide | A load balancer with Cloud CDN and Cloud Armor in front |
| Many services with complex networking | GKE |

## Quick start

You need Terraform 1.10 or later, the Google Cloud CLI, and a project with billing enabled where you are Owner.

```bash
gcloud auth application-default login
gcloud services enable cloudresourcemanager.googleapis.com serviceusage.googleapis.com --project your-project-id

cp examples/minimal.tfvars terraform.tfvars   # then set project_id and alert_email
terraform init
terraform plan
terraform apply
```

Open the address from `terraform output app_urls`. A placeholder page answers until you deploy your own image.

Then follow [Operations](docs/operations.md) to set secrets, deploys and your domain. [`examples/complete.tfvars`](examples/complete.tfvars) shows two apps, two jobs, domains, a budget and keyless deploys.

`terraform destroy` removes everything, unless `deletion_protection` is on.

## Cost

Each month, Google gives every billing account 180,000 vCPU-seconds, 360,000 GiB-seconds and 2 million requests on Cloud Run. **All projects on the billing account share it, and it isn't a hard limit: usage beyond it is billed.**

An instance uses the allowance only while it handles requests, and one instance can handle many at once. With the default size of 1 vCPU and 512 MiB, in `us-central1` at list prices:

| Usage | Approximate cost per month |
|---|---|
| Up to 50 busy hours, all apps together | $0 |
| One instance busy around the clock | $61 |
| One app at its limit of 3 instances, busy around the clock | $194 |

The last row is the worst case for one app, before network traffic and requests. Lower `max_instances` to reduce it.

Other things that can cost money:

- **Secrets:** six stored versions are free, then about $0.06 each per month. Every secret here keeps up to three.
- **Images:** 0.5 GB is free.
- **Network traffic:** a small amount is free, then it's billed per GB.
- **Error alerts**, if you enable them, and the external services you connect.

Check the [Cloud Run pricing page](https://cloud.google.com/run/pricing) for current prices and your region.

### Watch your usage

[`scripts/usage.py`](scripts/usage.py) shows how much of the allowance is gone. This is read-only, and works on any project with Cloud Run:

```console
$ python3 scripts/usage.py --projects your-project-id
Cloud Run usage since 2030-01-01 08:00 UTC: your-project-id
  Requests           16,300 of 2,000,000     0.8%
  vCPU-seconds       47,000 of   180,000    26.1%
  GiB-seconds        23,500 of   360,000     6.5%
```

The [example workflow](examples/workflows/usage.yml) runs it daily and fails at 80%, so GitHub emails you. It only warns. **Nothing here stops your apps automatically.**

## Layout

```
├── main.tf            APIs, image registry, service accounts
├── apps.tf            Cloud Run services and custom domains
├── jobs.tf            Jobs, schedules and read-only roles
├── secrets.tf         Secrets, and who can read each one
├── cicd.tf            GitHub deploy identity
├── monitoring.tf      Budget and optional error alerts
├── examples/          Variable files and GitHub workflows
├── scripts/           Set a secret, report usage
└── tests/             Terraform and script tests
```

Every setting is described in [variables.tf](variables.tf).

## Tests

```bash
terraform init && terraform test
python3 tests/test_usage.py
tests/test_set_secret.sh
```

They need no Google Cloud account and create nothing.

## License

[MIT](LICENSE)
