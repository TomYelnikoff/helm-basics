# Helm Basics: Hands-on Session (minikube + Docker)

**Goal:** package the app from the Kubernetes session as a Helm chart, then install, configure, upgrade, roll back and share it.
**Time:** about 2–2.5 hours
**Prereq:** the Kubernetes basics session (Deployment, Service, ConfigMap and so on)
**Helm version:** Helm 4. Charts also work on Helm 3; the only difference here is one flag name, noted in step 4.

## Why Helm?

- **Plain YAML:** copy and paste per environment, nothing tracks what's installed, and rollback is manual
- **Helm:** a package manager for Kubernetes
  - **Chart** is a package: templates plus default values
  - **Values** are your configuration per install or environment
  - **Release** is one installed copy of a chart, with versioned history
  - **Repository** is where charts are shared (https or OCI)

## Files

```
helm-basics/
├── web-chart/                 # our app chart
│   ├── Chart.yaml             # name, versions, dependencies
│   ├── values.yaml            # defaults
│   ├── values-dev.yaml        # dev overrides
│   ├── values-prod.yaml       # prod overrides
│   ├── .helmignore
│   └── templates/
│       ├── _helpers.tpl       # reusable snippets (names, labels)
│       ├── configmap.yaml
│       ├── secret.yaml        # uses "required"
│       ├── deployment.yaml    # checksum rollout, range, with/toYaml
│       ├── service.yaml
│       ├── ingress.yaml       # only if ingress.enabled
│       ├── hpa.yaml           # only if autoscaling.enabled
│       ├── seed-job.yaml      # post-install/upgrade HOOK
│       ├── NOTES.txt          # message printed after install
│       └── tests/test-connection.yaml   # helm test
└── redis/                     # small local chart used as a SUBCHART
    ├── Chart.yaml
    ├── values.yaml
    └── templates/ (service.yaml, statefulset.yaml)
```

---

## Step 0: Setup

```bash
# Install Helm (pick one)
brew install helm                     # macOS
winget install Helm.Helm              # Windows
curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-4 | bash   # Linux

helm version

minikube start --driver=docker --cpus=2 --memory=4096
minikube addons enable ingress
minikube addons enable metrics-server
```

- Helm has **no server side**. It uses your kubeconfig, the same as `kubectl`.
- Release history is stored as **Secrets** in the release's namespace

---

## Step 1: Use someone else's chart

```bash
helm repo add podinfo https://stefanprodan.github.io/podinfo
helm repo update
helm search repo podinfo
helm show chart podinfo/podinfo
helm show values podinfo/podinfo | less      # everything you can configure
```

**Install it:**
```bash
helm install demo podinfo/podinfo -n helm-demo --create-namespace \
  --set replicaCount=2 --set ui.message="Hi class"
helm list -n helm-demo
kubectl get all -n helm-demo
kubectl port-forward -n helm-demo svc/demo-podinfo 9898:9898   # http://localhost:9898
```

**Upgrade, history, rollback:**
```bash
helm upgrade demo podinfo/podinfo -n helm-demo --reuse-values --set ui.color="#34577c"
helm history demo -n helm-demo
helm rollback demo 1 -n helm-demo
helm history demo -n helm-demo       # rollback = a NEW revision (3)
kubectl get secrets -n helm-demo     # sh.helm.release.v1.demo.v1, v2, v3
helm uninstall demo -n helm-demo
```

**Key points:**
- `install` → `upgrade` → `rollback` → `uninstall` is the release lifecycle
- `--set` is fine for quick changes; use values files for anything real
- Public charts can be found on **Artifact Hub** (artifacthub.io)

---

## Step 2: Chart anatomy

**Compare with the official scaffold:**
```bash
helm create scratch && tree scratch     # what Helm generates
rm -rf scratch
```

**Our chart:**
```bash
cd helm-basics
cat web-chart/Chart.yaml
cat web-chart/values.yaml
helm dependency update web-chart       # pulls ./redis into web-chart/charts/ (explained in step 7)
helm lint web-chart                    # catches mistakes early
```

- `version` is the **chart** version; `appVersion` is the **app** version
- Everything in `templates/` is rendered, **except** files starting with `_`
- `values.yaml` = defaults with comments, which makes it the chart's documentation

---

## Step 3: Templates and values

**Render locally, without installing anything:**
```bash
helm template web web-chart                       # all manifests
helm template web web-chart -s templates/deployment.yaml   # one file
helm template web web-chart --set replicaCount=5 -s templates/deployment.yaml | grep replicas
```

**Open `templates/deployment.yaml` and `_helpers.tpl` and walk through:**

| Syntax | Meaning |
|---|---|
| `{{ .Values.x }}` | value from values.yaml / -f / --set |
| `{{ .Release.Name }}` `.Release.Namespace` `.Release.Revision` | install info |
| `{{ .Chart.Name }}` `.Chart.AppVersion` | from Chart.yaml |
| `{{ include "web-chart.fullname" . }}` | call a helper |
| `\| quote` `\| default "x"` `\| b64enc` `\| sha256sum` | pipelines + functions |
| `{{- if }} … {{- end }}` | conditional block |
| `{{- range $k, $v := .Values.extraEnv }}` | loop |
| `{{- with .Values.resources }} {{ toYaml . \| nindent 12 }}` | scope + dump a YAML block |
| `{{-` / `-}}` | trim whitespace (for clean YAML) |
| `required "msg" .Values.x` | fail if the value is missing |

**Try it:**
```bash
helm template web web-chart --set extraEnv.LOG_LEVEL=debug -s templates/deployment.yaml
helm template web web-chart --set ingress.enabled=true -s templates/ingress.yaml
helm template web web-chart --set secret.dbPassword=""     # → clear error from "required"
```

**Values precedence (lowest → highest):**
`values.yaml` → `-f file1` → `-f file2` → `--set`

---

## Step 4: Install our chart

```bash
helm install web web-chart -n helm-demo --create-namespace
helm list -n helm-demo
kubectl get all -n helm-demo
```

- Read the **NOTES** that print after install. They come from `templates/NOTES.txt`, which is templated too.
- Resource names come from the helper: release `web` + chart `web-chart` → **`web-web-chart`**

**Open it:**
```bash
kubectl port-forward -n helm-demo svc/web-web-chart 8080:80     # http://localhost:8080
```

**Inspect a release:**
```bash
helm status web -n helm-demo
helm get values web -n helm-demo          # only what YOU set
helm get values web -n helm-demo --all    # all values, defaults included
helm get manifest web -n helm-demo        # what was actually applied
```

**Upgrade and roll back:**
```bash
helm upgrade web web-chart -n helm-demo --set replicaCount=4 --set config.message="v2!"
helm history web -n helm-demo
helm rollback web 1 -n helm-demo
```

**Safe upgrades:**
```bash
helm upgrade web web-chart -n helm-demo --set config.message="test" --dry-run   # preview only
helm upgrade --install web web-chart -n helm-demo --wait --rollback-on-failure  # Helm 3: --atomic
```

- `upgrade --install` is **idempotent**: it installs if missing and upgrades if present. This is the CI/CD standard.
- `--rollback-on-failure` rolls back automatically if the upgrade fails

---

## Step 5: Auto-rollout on config change

**Problem:** if you change a ConfigMap, the Pods keep the old values until they restart.

**Fix** (already in `deployment.yaml`):
```yaml
annotations:
  checksum/config: {{ include (print $.Template.BasePath "/configmap.yaml") . | sha256sum }}
```

**Try it:**
```bash
kubectl get pods -n helm-demo -w &         # watch in the background
helm upgrade web web-chart -n helm-demo --set config.appColor=orange
# The hash changes, the Pod template changes, so a rolling update starts
kill %1
```

---

## Step 6: One chart, many environments

**Dev** (NodePort, 1 replica, Redis on):
```bash
helm install web web-chart -n helm-dev --create-namespace -f web-chart/values-dev.yaml
minikube service web-web-chart -n helm-dev --url
```

**Prod** (Ingress, HPA, Redis with a bigger disk):
```bash
helm install web web-chart -n helm-prod --create-namespace -f web-chart/values-prod.yaml
# Fails: "secret.dbPassword is required". This is on purpose.

helm install web web-chart -n helm-prod --create-namespace -f web-chart/values-prod.yaml \
  --set secret.dbPassword='S3cure!'
kubectl get ingress,hpa,pvc -n helm-prod
```

**Compare the two environments:**
```bash
diff <(helm get manifest web -n helm-dev) <(helm get manifest web -n helm-prod)
```

- Values files hold **only the differences** from the defaults
- `if .Values.x.enabled` turns whole resources on or off (Ingress, HPA, the Redis subchart)
- Keep secrets out of git: use `--set` from CI, or tools like sealed-secrets or external-secrets

---

## Step 7: Dependencies (subcharts)

**In `Chart.yaml`:**
```yaml
dependencies:
  - name: redis
    version: 0.1.0
    repository: "file://../redis"
    condition: redis.enabled
```

```bash
helm dependency list web-chart
ls web-chart/charts/              # redis-0.1.0.tgz (packaged by "dependency update")
cat web-chart/Chart.lock          # pinned versions, like package-lock.json
```

- The parent sets subchart values under the **subchart's name**: `redis.persistence.size: 2Gi` in values-prod
- `condition` means the subchart is installed only when `redis.enabled=true`
- A real repository would be `repository: https://...` or `oci://...`
- After editing the subchart, run `helm dependency update` again

```bash
kubectl get pvc -n helm-prod      # 2Gi, set from the PARENT values
```

---

## Step 8: Hooks + tests

**Hook:** `seed-job.yaml` runs **after** install or upgrade (when Redis is on):
```yaml
"helm.sh/hook": post-install,post-upgrade
"helm.sh/hook-delete-policy": before-hook-creation
```

```bash
kubectl logs -n helm-dev job/web-web-chart-seed
kubectl exec -n helm-dev web-redis-0 -- redis-cli GET deploy_count     # 1

helm upgrade web web-chart -n helm-dev -f web-chart/values-dev.yaml --set config.message="again"
kubectl exec -n helm-dev web-redis-0 -- redis-cli GET deploy_count     # 2
kubectl exec -n helm-dev web-redis-0 -- redis-cli GET deployed_revision
```

- Other hooks: `pre-install`, `pre-upgrade` (for example DB migrations), `pre-delete`, `post-delete`, `pre-rollback`
- `hook-weight` sets the order when you have several hooks

**Test:**
```bash
helm test web -n helm-dev
kubectl logs -n helm-dev web-web-chart-test
```

---

## Step 9: Package and share

```bash
helm package web-chart                     # → web-chart-0.1.0.tgz
mkdir -p myrepo && mv web-chart-0.1.0.tgz myrepo/
helm repo index myrepo                     # → index.yaml (the repo catalog)

# Serve it (in a separate terminal)
python3 -m http.server 8000 --directory myrepo

helm repo add local http://localhost:8000
helm search repo local
helm install from-repo local/web-chart -n helm-demo
```

**OCI registries** (Docker Hub, GHCR, ECR, ACR), the modern way:
```bash
helm registry login ghcr.io
helm push web-chart-0.1.0.tgz oci://ghcr.io/<user>/charts
helm install web oci://ghcr.io/<user>/charts/web-chart --version 0.1.0
```

- **Bump `version` in Chart.yaml** for every release of the chart

---

## Wrap-up: cheat sheet

| Command | What it does |
|---|---|
| `helm repo add / update / search` | find charts |
| `helm show values <chart>` | see what you can configure |
| `helm template` / `lint` | render and check locally |
| `helm upgrade --install -f vals.yaml` | deploy (idempotent) |
| `helm list / status / history` | inspect releases |
| `helm get values / manifest` | what is deployed |
| `helm rollback <rel> <rev>` | go back |
| `helm dependency update` | fetch subcharts |
| `helm package` / `push` | share |
| `helm uninstall` | remove |

## Exercises

1. Add `podAnnotations` to values.yaml and render them in the Deployment with `with` + `toYaml`
2. Add a `pre-upgrade` hook Job that prints "migrating DB…"
3. Make `image.tag` change in values-prod, upgrade, then roll back
4. Set `nameOverride: app`. How do the resource names change?
5. Bump the chart to `0.2.0`, package it, add it to `myrepo`, run `helm repo update` and upgrade `from-repo`

## Cleanup

```bash
helm uninstall web -n helm-demo; helm uninstall from-repo -n helm-demo
helm uninstall web -n helm-dev;  helm uninstall web -n helm-prod
kubectl delete ns helm-demo helm-dev helm-prod     # also removes the PVCs
helm repo remove podinfo local
minikube stop
```

## Next session ideas

- Helmfile (many releases, declaratively)
- Argo CD / Flux (GitOps with Helm)
- Library charts
- Chart testing (ct) in CI
