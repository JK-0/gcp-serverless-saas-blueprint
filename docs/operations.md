# Operations

The commands use the name `orbit` and the project `your-project-id`. Replace them with yours.

## Set the secrets

After the first apply, set each secret listed in `terraform.tfvars`. The script asks for the value without showing it:

```bash
scripts/set-secret.sh your-project-id orbit DATABASE_URL
```

To change one later, run it again, then deploy. To add a new one, add its name to `secrets` in Terraform and apply, then set the value.

## Set up deploys

1. Set `github` in `terraform.tfvars` and apply.
2. Run `terraform output github_settings`, and add the four values to your application's repository as **variables**, under **Settings → Secrets and variables → Actions**. They identify your project but don't give access to it.
3. Copy [`deploy.yml`](../examples/workflows/deploy.yml) to `.github/workflows/`, and change the `orbit` names to match yours.
4. Remove the migration step if you have no `migrate` job.
5. Push, or run **Deploy** from the Actions tab.

Your container must listen on the port in the `PORT` variable.

Keep migrations compatible with the version that is still running, because it serves traffic until the new one starts.

## Connect a domain

1. Prove that you own the domain. This opens Google Search Console:

   ```bash
   gcloud domains verify example.com
   ```

   Use the same Google account that runs Terraform. Verifying `example.com` covers its subdomains.
2. Set `domain` on the app and `connect_domains = true`, then apply.
3. Run `terraform output dns_records`, and create the records at your DNS provider. If the list is empty, run `terraform apply -refresh-only` and look again. Turn off any proxy until the certificate is issued.

The certificate usually takes under an hour, and can take up to a day.

Domain mappings are a preview feature, available in [some regions](https://cloud.google.com/run/docs/mapping-custom-domains). For a site where downtime costs money, consider a load balancer, which has a fixed monthly fee.

## Budget

1. Find your billing account: `gcloud billing accounts list`.
2. Set `billing_account` in `terraform.tfvars` and apply. You need permission to manage budgets on that account.

You get an email at 10%, 50% and 100%. The budget doesn't stop spending.

## Remote state

Local state is fine for a trial. For anything else, use a private bucket:

```bash
gcloud storage buckets create gs://your-project-id-tfstate --project your-project-id \
  --location us-central1 --uniform-bucket-level-access --public-access-prevention
gcloud storage buckets update gs://your-project-id-tfstate --versioning
```

Then copy [`backend.tf.example`](../backend.tf.example) to `backend.tf`, set the bucket, and run `terraform init -migrate-state`.

## Everyday tasks

| Task | How |
|---|---|
| Read an app's logs | `gcloud run services logs read orbit-web --region us-central1` |
| Run a job now | `gcloud run jobs execute orbit-daily-report --region us-central1 --wait` |
| Roll back | `gcloud run services update-traffic orbit-web --region us-central1 --to-revisions REVISION=100`. The registry keeps only recent images, so older versions may be gone. |
| Return to the latest version | The same command with `--to-latest` |
| Change the size or scaling | Edit `terraform.tfvars` and apply |
| Remove everything | Set `deletion_protection = false` and apply, then `terraform destroy` |

## Troubleshooting

| Problem | Likely cause |
|---|---|
| The placeholder page still shows | No deploy has succeeded yet |
| "Container failed to start and listen on the port" | The app doesn't listen on `PORT`, crashes on startup, or a secret is still `not-set-yet` |
| GitHub can't sign in | The workflow runs from another repository or branch than the one in `github` |
| The apply can't make an app public | Your organization blocks public access with a policy on allowed domains |
| The domain fails with a permission error | The domain isn't verified for the account that runs Terraform |
| An API "has not been used" right after enabling it | Wait a few minutes and apply again |
| Requests fail with 429 | Every instance is busy. Raise `max_instances` or `concurrency`. |
| The identity pool already exists after a destroy | Google keeps deleted pools for 30 days. Undelete it and import it, or change `name`. |
