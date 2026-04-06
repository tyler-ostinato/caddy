# caddy

Caddy reverse proxy deployed to a local Kubernetes (kind) cluster. Handles TLS termination via Let's Encrypt and routes subdomains to in-cluster services.

## Prerequisites

- [kind](https://kind.sigs.k8s.io/) cluster running with a local registry (`kind-registry` on port `5001`)
- `kubectl` configured with a `kind-<cluster>` context
- Ports `80` and `443` forwarded from your router to this machine
- DNS A records pointing each subdomain to your public IP

## Setup

1. Copy `.env.example` to `.env` and fill in your values:
   ```
   MY_DOMAIN=example.com
   TLS_EMAIL=you@example.com
   ```

2. Create the secret:
   ```bash
   just secret
   ```

3. Deploy:
   ```bash
   just deploy
   ```

## Recipes

| Command | Description |
|---|---|
| `just deploy` | Build image, push to local registry, apply manifests |
| `just secret` | Create/update the `caddy-env` secret from `.env` |
| `just reload` | Reload Caddyfile without restarting the pod |
| `just logs` | Stream Caddy logs |
| `just forward` | Port-forward 80/443 to the Caddy pod (background) |
| `just forward-stop` | Stop the background port-forward |
| `just teardown` | Remove all Caddy resources from the cluster |

## Adding a new service

Uncomment or add a block in [k8s/configmap.yaml](k8s/configmap.yaml):

```
myapp.{$MY_DOMAIN} {
  reverse_proxy myapp.myapp.svc.cluster.local:<PORT>
}
```

Then run `just reload` to apply without a pod restart.
