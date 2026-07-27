# caddy — local dev recipes
# Usage: just <recipe>
# Run from ~/development/caddy/

cluster       := env("CLUSTER", "kind")
registry_port := env("REGISTRY_PORT", "5001")
namespace     := "caddy"

# Show available recipes
default:
    @just --list

# Build, push to local registry, and apply manifests
deploy:
    #!/usr/bin/env bash
    set -euo pipefail
    if ! docker ps --filter "name=kind-registry" --format "{{{{.Names}}" | grep -q "kind-registry"; then
        echo "✗ Local registry is not running. Run 'just start' from the kubernetes directory." >&2; exit 1
    fi
    echo "=> Building caddy image..."
    docker build -t localhost:{{registry_port}}/caddy:dev .
    echo "=> Pushing to local registry..."
    docker push localhost:{{registry_port}}/caddy:dev
    echo "=> Applying manifests..."
    kubectl apply -f k8s/ --context "kind-{{cluster}}"
    echo "✓ caddy deployed."

# Create/update the Secret from .env (MY_DOMAIN, TLS_EMAIL)
secret:
    #!/usr/bin/env bash
    set -euo pipefail
    if [ ! -f ".env" ]; then
        echo "✗ .env not found. Copy .env.example and fill in your values." >&2; exit 1
    fi
    kubectl create namespace "{{namespace}}" --context "kind-{{cluster}}" 2>/dev/null || true
    kubectl create secret generic caddy-env \
        -n "{{namespace}}" \
        --context "kind-{{cluster}}" \
        --from-env-file=.env \
        --dry-run=client -o yaml | kubectl apply -f -
    echo "✓ caddy secret created/updated."

# Reload Caddy config without restarting the pod
reload:
    #!/usr/bin/env bash
    set -euo pipefail
    POD=$(kubectl get pod -n "{{namespace}}" --context "kind-{{cluster}}" \
        -l app=caddy -o jsonpath='{.items[0].metadata.name}')
    if [ -z "$POD" ]; then
        echo "✗ No running caddy pod found." >&2; exit 1
    fi
    kubectl apply -f k8s/configmap.yaml --context "kind-{{cluster}}"
    kubectl exec -n "{{namespace}}" --context "kind-{{cluster}}" "$POD" -- \
        caddy reload --config /etc/caddy/Caddyfile
    echo "✓ Caddyfile reloaded."

# Restart the pod (use after config changes that must drop existing
# connections, e.g. tightening access — 'reload' keeps old connections alive
# on old routes until they close)
restart:
    kubectl rollout restart deployment/caddy \
        -n "{{namespace}}" --context "kind-{{cluster}}"
    kubectl rollout status deployment/caddy \
        -n "{{namespace}}" --context "kind-{{cluster}}"
    echo "✓ caddy restarted."

# Stream logs
logs:
    kubectl logs -n "{{namespace}}" --context "kind-{{cluster}}" \
        --all-containers --prefix --follow \
        -l app=caddy

# Port-forward to Caddy HTTP (runs in background)
forward:
    #!/usr/bin/env bash
    set -euo pipefail
    POD=$(kubectl get pod -n "{{namespace}}" --context "kind-{{cluster}}" \
        -l app=caddy -o jsonpath='{.items[0].metadata.name}')
    if [ -z "$POD" ]; then
        echo "✗ No running caddy pod found." >&2; exit 1
    fi
    kubectl port-forward -n "{{namespace}}" --context "kind-{{cluster}}" \
        "pod/$POD" 80:80 443:443 >/tmp/caddy-forward.log 2>&1 &
    echo $! > /tmp/caddy-forward.pid
    echo "✓ Port-forward running in background (PID $(cat /tmp/caddy-forward.pid))"
    echo "  HTTP:  http://localhost:80"
    echo "  HTTPS: https://localhost:443"
    echo "  Stop:  just forward-stop"
    echo "  Logs:  tail /tmp/caddy-forward.log"

# Stop the background port-forward
forward-stop:
    #!/usr/bin/env bash
    if [ ! -f /tmp/caddy-forward.pid ]; then
        echo "No port-forward PID file found — nothing to stop." >&2; exit 1
    fi
    kill "$(cat /tmp/caddy-forward.pid)" 2>/dev/null \
        && echo "✓ Port-forward stopped." \
        || echo "Process already stopped."
    rm /tmp/caddy-forward.pid

# Remove all caddy resources from the cluster
teardown:
    kubectl delete -f k8s/ --context "kind-{{cluster}}" --ignore-not-found
    echo "✓ caddy removed from cluster."
