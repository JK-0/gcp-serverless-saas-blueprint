# Architecture

## Who owns what

Terraform and the deploy pipeline both change the apps, so each setting has one owner:

| Setting | Owner |
|---|---|
| Size, scaling, domains, plain settings, permissions | Terraform |
| Image | Deploy pipeline |
| Secret values | You, through `scripts/set-secret.sh` |

Terraform ignores image changes, so an apply doesn't roll back a deploy. On the first apply, each app and job gets a placeholder image, and each secret the placeholder value `not-set-yet`.

## Secrets

Real values exist only in Secret Manager. They aren't in Terraform, its state, GitHub or the image.

- Each app and job has its own service account, which can read only the secrets listed for it.
- Cloud Run reads secrets when an instance starts, always using the latest version. Deploy again to apply a new value everywhere.
- Keep version 1, the placeholder. If someone destroys it, the next apply creates it again as the **latest** version, and your apps would read the placeholder.

## Deploy identity

GitHub Actions exchanges a short-lived token for Google Cloud access. The identity pool refuses tokens from any other repository or branch, so forks can't sign in.

| The deploy account can | It can't |
|---|---|
| Push images | Read secret values directly |
| Update any Cloud Run service and run any job in the project | Make a service public |
| Read metrics | Grant roles |

It can deploy code that runs as your apps, and that code can read the apps' secrets. So anyone who can push to the deploy branch effectively has them too. Protect that branch, and give the product its own Google Cloud project.

## Scaling and cost

- **`min_instances = 0`** means nothing runs when nobody is using the app. The first request then waits for a container to start. Extra CPU during startup shortens the wait.
- **CPU is available only during requests.** Work left running after a response is sent may pause or never finish. Use a job for it.
- **`max_instances = 3`** limits the bill during a traffic spike or attack. Beyond it, requests queue, then fail.
- **`concurrency = 80`** lets one instance serve many requests, which is what makes the allowance last. Lower it if your app runs out of memory or handles one request at a time.

Store files outside the container. Its disk is in memory, counts towards the memory limit, and disappears with the instance.

Count your database connections too: each instance opens its own pool. Use your provider's connection pooler.

## Jobs

One image can serve every app and job, with `args` selecting the command.

| Job | How it starts |
|---|---|
| With `cron` | Cloud Scheduler calls the Cloud Run API, as an account that may only start these jobs |
| Without `cron` | You or the pipeline start it. The example deploy runs migrations this way. |

Jobs have a separate free allowance from apps. Cloud Scheduler includes three free schedules per billing account.

## Watching the allowance

A budget reports cost, which stays near zero until the allowance is gone. `scripts/usage.py` reads the live metrics instead, so it shows how close you are.

- The billing month starts at midnight US Pacific time, and the script uses the same start.
- It counts every Cloud Run service in the projects you name. Name every project on the billing account.
- The figures come from monitoring, not billing, so expect small differences.
- GitHub can delay scheduled workflows, and disables them in public repositories after 60 days without activity.

## What it doesn't cover

- **Database backups.** Use your database provider's, and test a restore.
- **Several regions.** Everything runs in one.
- **Private networking.** Apps reach external services over the internet, with TLS.
- **Several environments.** Use a second project and state file for staging. It shares the free allowance if it's on the same billing account.
