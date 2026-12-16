# infra

OpenTofu for running this server as a claude.ai custom connector on AWS: a container image on
**Lambda behind a function URL** (HTTPS, nothing billed while idle), **ECR** for the image, and a
**GitHub OIDC deploy role** so every push to `main` deploys with no AWS key stored in GitHub.
`eu-west-1` by default. Every resource carries `project = spotify-mcp`, and the provider refuses to run
against any account but `account_id`.

Why Lambda and not ECS Express or Fargate behind a load balancer: the connector is called a few times
a day, and a load balancer alone costs more per month than this stack does in a year. Cold starts are
a second or two.

The server runs with `MCP_AUTH=spotify`: it holds no client secret and no token. claude.ai signs you in
with Spotify, keeps and refreshes the tokens, and sends the access token on each request. The function
URL is therefore open, and a caller without a Spotify token only gets a `401` pointing at Spotify.

## What is here

| File                | Contents                                                                 |
|---------------------|--------------------------------------------------------------------------|
| `versions.tf`       | OpenTofu and provider versions, S3 backend (partial), provider and tags  |
| `ecr.tf`            | Image repository (immutable tags, scan on push, keep last 10)            |
| `lambda.tf`         | Function (arm64, 512 MB), function URL (streamed), log group, permissions |
| `deploy.tf`         | GitHub OIDC provider and the deploy role (push the image, update the function) |
| `Dockerfile.lambda` | The repository's image plus the AWS Lambda Web Adapter                   |

## Setting it up

1. **State bucket.** Create one by hand in the account (versioned, public access blocked, SSE-S3), then:
   ```bash
   cd infra
   cp backend.hcl.example backend.hcl            # your bucket and region
   cp terraform.tfvars.example terraform.tfvars  # account_id, github_repository
   tofu init -backend-config=backend.hcl
   ```
   For `github_repository`, `gh api repos/OWNER/REPO/actions/oidc/customization/sub` says which subject
   form the repository's tokens use. With the default template it is plain `owner/repo`.
2. **Repository and deploy role first** (the function needs an image before it can exist):
   ```bash
   tofu apply -target=aws_ecr_repository.app -target=aws_ecr_lifecycle_policy.app \
     -target=aws_iam_role_policy.github_deploy
   ```
   If the account already has GitHub's OIDC provider, import it first (see `deploy.tf`).
3. **First image.** Set the repository variable `AWS_ROLE_ARN` to the `github_deploy_role_arn` output
   (`gh variable set AWS_ROLE_ARN --body ARN`; `AWS_REGION` too if not `eu-west-1`), enable Actions on
   the fork if GitHub asks, and run **Deploy to AWS** (`gh workflow run deploy-aws.yml`). With no function
   yet, it pushes the image and prints its tag.
4. **The function.** Put that tag in `image_tag`, then `tofu apply`. It prints `mcp_url`.
5. **The resource URL.** Set `resource_url` to `mcp_url` and `tofu apply` again. claude.ai needs the
   server's OAuth metadata to name that exact URL. `resource_url_matches` turns `true`.

From then on every push to `main` deploys, and `tofu apply` keeps whatever image was last deployed.

## Connecting claude.ai

1. In the [Spotify developer dashboard](https://developer.spotify.com/dashboard), create an app with the
   Web API and the redirect URI `https://claude.ai/api/mcp/auth_callback`. It must be owned by a Premium
   account; the Personal tier allows the owner plus a few listed users.
2. In claude.ai, Settings → Connectors → Add custom connector: the `mcp_url`, and under Advanced
   settings the app's client ID and client secret. Spotify offers no dynamic client registration, so
   Claude needs both.
3. Connect, and approve in Spotify.

## Checking it

```bash
curl -si -X POST "$(tofu output -raw mcp_url)" | grep -i www-authenticate   # 401 pointing at the metadata
curl -s "$(tofu output -raw mcp_url | sed 's#/mcp$##')/.well-known/oauth-protected-resource/mcp"
aws logs tail /aws/lambda/spotify-mcp --follow
```
