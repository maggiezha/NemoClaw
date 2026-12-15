<!--
  SPDX-FileCopyrightText: Copyright (c) 2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
  SPDX-License-Identifier: Apache-2.0
-->

# Agent Scaling: NemoClaw Kubernetes autoscaling on multi-GPUs

| Catalog field | Value |
| --- | --- |
| Description | One Fabric sandbox per end user, with GPU inference scaled by Kubernetes HPA. |
| Industry | Cloud Services |
| Requirements | Kubernetes 1.25+ · Helm 3 or 4 · NVIDIA GPU Operator and DCGM · Metrics Server · Docker Buildx · OpenShell CLI matching [`versions.json`](../../versions.json) · a NemoClaw bundle built from this checkout · experimental |
| NemoClaw | this checkout (`nemoclaw.nvidia.com/v1alpha1`) |
| Harness | OpenClaw, Hermes, or Deep Agents |
| OpenShell | the version in [`versions.json`](../../versions.json) |

This example runs one Fabric sandbox per end user and scales GPU inference from 1 to N pods. The default chart uses one GPU per replica. Nemotron Super and Ultra use more than one GPU per replica; refer to [7. Large models across GPUs](#7-large-models-across-gpus). OpenClaw uses Ollama, Hermes uses vLLM, and Deep Agents uses NIM. `nemoclaw apply` creates the sandboxes. Steps 6a, 6b, and 6c each use that pairing's namespace. Step 6d uses namespace `nemoclaw-v1-gpu-autoscaling-mixed` and runs OpenClaw with Hermes on two GPU runtimes. The Helm chart in this directory serves inference. Steps 6a, 6b, and 6c install that pairing's runtime in namespace `nemoclaw-gpu`. Step 6d installs Ollama and vLLM in namespaces `nemoclaw-gpu-ollama` and `nemoclaw-gpu-vllm`.

The GPU Deployment, HPA, and pods are named by pairing: `openclaw-ollama`, `hermes-vllm`, or `deepagents-nim`. Steps 6a, 6b, 6c, and 6d each attach that pairing's GPU chart Service as `spec.inferenceProviders` (`api: openai-completions`), the same in-cluster model-server shape as [NVIDIA NemoClaw v1 GPU autoscaling](https://github.com/NVIDIA/NemoClaw/tree/v1/examples/platforms/kubernetes/gpu-autoscaling). Sandboxes call `/v1/models` and `/v1/chat/completions` on:

```text
http://<release>-metrics-proxy.<gpu-namespace>.svc.cluster.local:8081/v1
```

For 6a, 6b, and 6c, `<gpu-namespace>` is `nemoclaw-gpu`. For 6d, it is the Helm release name. With Envoy enabled, use that release's Envoy Service on port 80, as the NVIDIA v1 example does. The chart API key stays in Secret `<release>-metrics-proxy-inference-api` and reaches apply as `GPU_OLLAMA_API_KEY`, `GPU_VLLM_API_KEY`, or `GPU_NIM_API_KEY`. Do not print that key, do not commit it, and do not bake it into the sandbox image.

`./scripts/install-runtimes.sh` installs Helm releases `nemoclaw-gpu-ollama`, `nemoclaw-gpu-vllm`, and `nemoclaw-gpu-nim` in `nemoclaw-gpu` for steps 6a, 6b, and 6c. `./scripts/install-two-runtimes.sh` installs Ollama and vLLM in namespaces of the same names for step 6d. Do not keep a Helm release named `nemoclaw-gpu` in `nemoclaw-gpu`; those Deployment names collide.

Kubernetes HPA scales the inference pods on a Pods `AverageValue` metric. GPU utilization targets 40%. LLM latency targets 3000 ms. `./scripts/set-hpa-metric.sh` switches the metric without changing the runtime or the sandboxes.

v1 has no release download and no published Fabric agent images ([#12638](https://github.com/NVIDIA/NemoClaw/issues/12638)). Build the CLI bundle and the agent images from this checkout. NemoClaw does not place NIM ([#12649](https://github.com/NVIDIA/NemoClaw/issues/12649)); this chart does, with `INFERENCE_RUNTIME=nim`.

## Deployment architecture

One end user, one sandbox, one agent. `nemoclaw apply` installs a managed OpenShell gateway (`spec.gateway.target.kubernetes`) and starts `fabric-agent-ctl serve` in each sandbox. These files set `authentication.profile: development`. Only NemoClaw can mint those tokens.

A load test sends each prompt with `kubectl exec` into `fabric-agent-ctl invoke`. That skips gateway auth. The operator command is `./scripts/invoke.sh`, which runs `openshell sandbox exec`. `development` gives the OpenShell CLI no token, so `invoke.sh` waits until you switch the file to `oidc` and register the gateway.

Inference is the GPU chart Service `/v1` above. Each sandbox reaches `/v1/models` and `/v1/chat/completions` through its attached `inferenceProviders` entry. Envoy, when installed, load-balances with LeastRequest. Each GPU pod is 2/2 Ready when healthy: the inference runtime (`ollama`, `vllm`, or `nim`) and `metrics-proxy` (auth, `/v1`, health, `/metrics`).

LLM latency is chat-completions duration on that GPU pod, averaged over completed samples from the last 30 seconds. In-flight chats do not count. After 15 seconds with no completed sample the gauge publishes 0 so HPA can scale down. That 0 is not 0 ms of latency.

## Prerequisites

You need an existing Kubernetes cluster. This example does not install Kubernetes, the GPU Operator, or a local k3s. `kubectl get nodes` must succeed with a kubeconfig you control. Set `KUBECONFIG` and `NEMOCLAW_CLUSTER_KUBECONFIG` to that file when `~/.kube/config` is missing or does not reach the API.

Confirm the following before you build or apply. Cluster setup belongs to the platform operator; NemoClaw does not check it.

| Requirement | What to confirm |
| --- | --- |
| Client access | A kubeconfig and an exact context. NemoClaw never selects a context for you. |
| Agent Sandbox | CRD `sandboxes.agents.x-k8s.io` and a controller in `agent-sandbox-system`. Without the API, the OpenShell chart's preflight stops the gateway install. See [Deploy to Kubernetes](../../docs/build-deploy/kubernetes.md#prerequisites). |
| GPU nodes | Allocatable `nvidia.com/gpu`, NVIDIA GPU Operator, and a DCGM exporter. |
| Metrics Server | Present so HPA can read resource metrics. |
| Helm | Helm 3 or 4 on the client that runs `./scripts/install-runtimes.sh`. `nemoclaw apply` uses the bundled Helm provider and does not need a host Helm CLI. |
| Default StorageClass | Present. The managed gateway's SQLite volume uses it. |
| Gateway volume | A **local block-backed** class or volume, not NFS. OpenShell SQLite uses WAL and stalls on NFS (including some `local-path` provisioners that write under shared NFS). Apply then fails with `observation transport failed`. |
| Image build host | Native Linux matching the sandbox nodes, Docker Engine with Buildx, and a containerd image store. Check with `docker buildx version` and `docker info --format '{{json .DriverStatus}}'` for `io.containerd.snapshotter.v1`. |

List node architectures and pick the matching bundle and image platforms (`linux_amd64` / `linux/amd64`, or `linux_arm64` / `linux/arm64`):

```bash
kubectl get nodes -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.status.nodeInfo.architecture}{"\t"}GPUs={.status.allocatable.nvidia\.com/gpu}{"\n"}{end}'
```

Copy [`local.env.example`](local.env.example) to `local.env` (gitignored) and set at least:

- `DCGM_NAMESPACE` to the DCGM exporter namespace (`gpu-operator` for the Helm GPU Operator, `gpu-operator-resources` for the microk8s GPU addon).
- `NEMOCLAW_TARGET_NODE` to one node's Kubernetes hostname when you must keep GPU pods on a single node of a shared cluster. Leave it unset to let the scheduler place them.
- `USE_EXISTING_PROMETHEUS=1` plus `MONITORING_NS` and `PROM_RELEASE` when the cluster already has Prometheus. Do not install a second stack.
- `ENABLE_ENVOY_LB=0` to skip Envoy and use the metrics-proxy ClusterIP Service only.

## Quick start

Set `NEMOCLAW_ROOT` to this checkout. Stay in `examples/kubernetes-gpu-autoscaling` for every `./scripts/...` command after the build steps.

```bash
export NEMOCLAW_ROOT="$(git rev-parse --show-toplevel)"
export NEMOCLAW_CLUSTER_KUBECONFIG="${KUBECONFIG:-$HOME/.kube/config}"
# Match the sandbox nodes: linux_amd64 / linux/amd64, or linux_arm64 / linux/arm64
export BUNDLE_PLATFORM=linux_amd64
export IMAGE_PLATFORM=linux/amd64
```

### 1. Checkout

```bash
cd "$NEMOCLAW_ROOT"
```

Work from this revision. There is no published image or installer to pull.

### 2. Confirm GPUs, DCGM, and Agent Sandbox

```bash
kubectl get pods -n "${DCGM_NAMESPACE:-gpu-operator}" -l app=nvidia-dcgm-exporter
kubectl get crd sandboxes.agents.x-k8s.io
kubectl get --raw /apis/agents.x-k8s.io/v1alpha1 >/dev/null
```

### 3. Build the NemoClaw bundle

`rust-toolchain.toml` selects Rust 1.99.1. `cargo ci tools` installs protobuf 36.2 under `.tools/protoc-36.2`. See [Build local artifacts](../../docs/build-deploy/build.md).

```bash
cd "$NEMOCLAW_ROOT"
. "${HOME}/.cargo/env"
rustc --version
cargo ci tools
.tools/protoc-36.2/bin/protoc --version
cargo run -p nemoclaw-build -- bundle --platform "$BUNDLE_PLATFORM"
export PATH="$NEMOCLAW_ROOT/dist/${BUNDLE_PLATFORM}/bin:$PATH"
nemoclaw --help
```

`rustc --version` must print `rustc 1.99.1`. `protoc --version` must print `libprotoc 36.2`. Help must list `plan`, `apply`, `export`, and `destroy`. Keep this bundle unchanged while a deployment uses it.

`nemoclaw apply` does not need a host `openshell` binary. Install the OpenShell CLI at the version in [`versions.json`](../../versions.json) only if you will run `./scripts/invoke.sh` or `openshell` yourself. Do not install the OpenShell `.deb` package; that installer starts a local user gateway.

### 4. Build Fabric agent images

v1 does not publish `nc-fabric` images. `cargo images build` needs Docker Buildx on a host whose architecture matches the sandbox nodes. See [Prepare agent images](../../docs/build-deploy/kubernetes.md#prepare-agent-images) and [Build agent images](../../docs/build-deploy/build.md#build-agent-images).

Steps 6a, 6b, and 6d need OpenClaw (`openclaw-ollama.yaml`) and Hermes (`hermes-vllm.yaml`). Step 6c also needs Deep Agents (`deepagents-nim.yaml`).

```bash
cd "$NEMOCLAW_ROOT"
docker buildx version
mkdir -p examples/kubernetes-gpu-autoscaling/.local
for agent in openclaw hermes deepagents; do
  cargo images build --platform "$IMAGE_PLATFORM" "$agent"
  docker image inspect "nc-fabric:${agent}" --format '{{index .RepoDigests 0}}'
  cargo images export-metadata "nc-fabric:${agent}" \
    --output "examples/kubernetes-gpu-autoscaling/.local/${agent}.metadata.json"
done
```

The inspect command prints an index digest. Export it as `OPENCLAW_IMAGE_REF`, `HERMES_IMAGE_REF`, or `DEEPAGENTS_IMAGE_REF` before rendering, or put it in the pairing YAML `image.ref`. Export metadata to a new file; the bundle is checked against that digest. Do not commit `*.metadata.json` or `.local/`.

A local Docker image is not visible to kubelet. Either push the index to a registry the nodes can pull, or import it into **each** node's kubelet containerd store (`ctr -n k8s.io images import`). After a local import, tag the digest reference kubelet uses, not only the `:hermes` / `:openclaw` / `:deepagents` name:

```bash
# On each node that will run sandboxes. Use the node's containerd address.
ctr --address /run/containerd/containerd.sock -n k8s.io images import image.tar
ctr --address /run/containerd/containerd.sock -n k8s.io images tag \
  docker.io/library/nc-fabric:hermes \
  docker.io/library/nc-fabric@sha256:DIGEST
```

Without that digest tag, `imagePullPolicy: IfNotPresent` still tries Docker Hub and the sandbox init container stays in `ErrImagePull`. When images live on only some nodes, pin the sandboxes in [Apply one pairing](#6-apply-one-pairing) or [Apply the mixed sandboxes](#6d-apply-the-mixed-sandboxes).

### 5. Install GPU inference

The installers do not create sandboxes. Run the matching installer before `nemoclaw apply`. `ENABLE_ENVOY_LB=0` skips Envoy; sandboxes use each release's metrics-proxy ClusterIP Service.

For 6a, 6b, or 6c, `./scripts/install-runtimes.sh` installs Ollama, vLLM, and NIM in namespace `nemoclaw-gpu`. NIM needs NGC Secrets in that namespace first. Copy `secrets.env.example` to `secrets.env` and paste `NGC_API_KEY`. Do not commit `secrets.env`. To skip NIM, install only that pairing with `INFERENCE_RUNTIME` and `RELEASE` on `./scripts/install-hpa.sh`.

```bash
cd "$NEMOCLAW_ROOT/examples/kubernetes-gpu-autoscaling"
DCGM_NAMESPACE=gpu-operator ENABLE_ENVOY_LB=0 ./scripts/install-runtimes.sh
kubectl get deploy,hpa,pods -n nemoclaw-gpu
```

That command prints Deployments and HPAs `hermes-vllm`, `openclaw-ollama`, and `deepagents-nim`. The Services stay `nemoclaw-gpu-vllm-metrics-proxy`, `nemoclaw-gpu-ollama-metrics-proxy`, and `nemoclaw-gpu-nim-metrics-proxy`. Do not keep Helm release `nemoclaw-gpu` in that namespace; those Deployment names collide.

For 6d, install Ollama and vLLM in separate namespaces:

```bash
cd "$NEMOCLAW_ROOT/examples/kubernetes-gpu-autoscaling"
DCGM_NAMESPACE=gpu-operator ENABLE_ENVOY_LB=0 ./scripts/install-two-runtimes.sh
kubectl get deploy,hpa,pods -n nemoclaw-gpu-vllm
kubectl get deploy,hpa,pods -n nemoclaw-gpu-ollama
```

That command prints Deployment and HPA `hermes-vllm` in `nemoclaw-gpu-vllm` and `openclaw-ollama` in `nemoclaw-gpu-ollama`. Each HPA ceiling is 8. Two idle replicas occupy two GPUs. A pod that does not fit stays Pending. A quiet runtime holds only the replicas it is still running. Scale-down removes one of those replicas every 10 seconds after a 60 second wait.

If the charts already share namespace `nemoclaw-gpu`, set `GPU_NAMESPACE=nemoclaw-gpu` when you render and load 6d.

Each GPU pod is 2/2 Ready when the runtime has the model and the metrics proxy answers.

Idle replicas still hold GPUs. Steps 6a, 6b, and 6c apply only that pairing's sandboxes. Step 6d applies OpenClaw and Hermes together.

### 6. Apply one pairing

`nemoclaw apply` starts the agents. It creates the OpenShell gateway and one Fabric sandbox per user. Each sandbox runs `fabric-agent-ctl serve` and that pairing's harness. Apply leaves the GPU chart unchanged. Keep the `--state-dir`; destroy needs it.

A sandbox is ready when its `user-NNNN` pod is `1/1 Running`. When those pods are already Running, skip apply.

[`render-sandboxes.sh`](scripts/render-sandboxes.sh) prints a wider file from the pairing YAML. It does not apply. It points the provider at that pairing's ClusterIP Service in `nemoclaw-gpu`. Put the real image digest and a new `metadata.uid` in that file before apply. `.local/` is gitignored. Do not commit it.

| Step | File | Harness | Chart runtime | State directory | Namespace | Users |
| --- | --- | --- | --- | --- | --- | --- |
| [6a OpenClaw + Ollama](#6a-openclaw-with-ollama) | [`openclaw-ollama.yaml`](openclaw-ollama.yaml) | `nvidia.fabric.openclaw` | `ollama` | `.local/gpu-autoscaling-openclaw` | `nemoclaw-v1-gpu-autoscaling-openclaw` | `E2E_USERS=5` |
| [6b Hermes + vLLM](#6b-hermes-with-vllm) | [`hermes-vllm.yaml`](hermes-vllm.yaml) | `nvidia.fabric.hermes` | `vllm` | `.local/gpu-autoscaling` | `nemoclaw-v1-gpu-autoscaling` | `E2E_USERS=10` |
| [6c Deep Agents + NIM](#6c-deep-agents-with-nim) | [`deepagents-nim.yaml`](deepagents-nim.yaml) | `nvidia.fabric.langchain.deepagents` | `nim` | `.local/gpu-autoscaling-deepagents` | `nemoclaw-v1-gpu-autoscaling-dagent` | `E2E_USERS=10` |
| [6d mixed](#6d-apply-the-mixed-sandboxes) | rendered `.local/openclaw-hermes.yaml` | OpenClaw and Hermes | `ollama` and `vllm`, one release each | `.local/gpu-autoscaling-mixed` | `nemoclaw-v1-gpu-autoscaling-mixed` | 2 OpenClaw, 6 Hermes |

Shared apply settings for 6a, 6b, and 6c:

```bash
cd "$NEMOCLAW_ROOT/examples/kubernetes-gpu-autoscaling"
export PATH="$NEMOCLAW_ROOT/dist/${BUNDLE_PLATFORM}/bin:$PATH"
export NEMOCLAW_CLUSTER_KUBECONFIG="${KUBECONFIG:-$HOME/.kube/config}"
```

After the `user-NNNN` pods are Ready, start that pairing's client under [Load tests](#load-tests).

#### 6a. OpenClaw with Ollama

Five end users, one OpenClaw sandbox each, Ollama `llama3.2:3b` on the GPUs. HPA scales `openclaw-ollama` from 1 to 8. Provider `gpu-ollama` is the Ollama metrics-proxy Service `/v1`; sandboxes call `/v1/models` and `/v1/chat/completions` with `GPU_OLLAMA_API_KEY` from the chart Secret.

```bash
export NEMOCLAW_AGENT_IMAGE_METADATA="${PWD}/.local/openclaw.metadata.json"
export OPENCLAW_IMAGE_REF="$(docker image inspect nc-fabric:openclaw --format '{{index .RepoDigests 0}}')"
export GPU_OLLAMA_API_KEY="$(kubectl -n nemoclaw-gpu get secret nemoclaw-gpu-ollama-metrics-proxy-inference-api -o jsonpath='{.data.api-key}' | base64 -d)"
E2E_USERS=5 ./scripts/render-sandboxes.sh openclaw-ollama > .local/openclaw-ollama-5.yaml
# Put OPENCLAW_IMAGE_REF into image.ref, or edit the rendered file, then:
nemoclaw apply --non-interactive --bundle "$NEMOCLAW_ROOT/dist/${BUNDLE_PLATFORM}" \
  --state-dir .local/gpu-autoscaling-openclaw .local/openclaw-ollama-5.yaml
kubectl get pods -n nemoclaw-v1-gpu-autoscaling-openclaw
```

`render-sandboxes.sh` does not substitute `image.ref`. Copy the digest into the rendered YAML before apply.

#### 6b. Hermes with vLLM

Ten end users, one Hermes sandbox each, vLLM on the GPUs. The default chart uses one GPU per replica. For Super 120B BF16 (two GPUs per replica, HPA max 4) or Ultra 550B NVFP4 (four GPUs per replica, HPA max 2), install the overlay in [7. Large models across GPUs](#7-large-models-across-gpus) before or after this apply. Provider `gpu-vllm` is the vLLM metrics-proxy Service `/v1`; sandboxes call `/v1/models` and `/v1/chat/completions` with `GPU_VLLM_API_KEY` from the chart Secret. Public vLLM does not need NGC Secrets.

```bash
export NEMOCLAW_AGENT_IMAGE_METADATA="${PWD}/.local/hermes.metadata.json"
export HERMES_IMAGE_REF="$(docker image inspect nc-fabric:hermes --format '{{index .RepoDigests 0}}')"
export GPU_VLLM_API_KEY="$(kubectl -n nemoclaw-gpu get secret nemoclaw-gpu-vllm-metrics-proxy-inference-api -o jsonpath='{.data.api-key}' | base64 -d)"
E2E_USERS=10 ./scripts/render-sandboxes.sh hermes-vllm > .local/hermes-vllm-10.yaml
nemoclaw apply --non-interactive --bundle "$NEMOCLAW_ROOT/dist/${BUNDLE_PLATFORM}" \
  --state-dir .local/gpu-autoscaling .local/hermes-vllm-10.yaml
kubectl get pods -n nemoclaw-v1-gpu-autoscaling
```

#### 6c. Deep Agents with NIM

Ten end users, one Deep Agents sandbox each, NIM `nvidia/nemotron-3-nano` on the GPUs. HPA scales `deepagents-nim` from 1 to 8. Provider `gpu-nim` is the NIM metrics-proxy Service `/v1`; sandboxes call `/v1/models` and `/v1/chat/completions` with `GPU_NIM_API_KEY` from the chart Secret. NIM needs the NGC Secrets from step 5.

```bash
export NEMOCLAW_AGENT_IMAGE_METADATA="${PWD}/.local/deepagents.metadata.json"
export DEEPAGENTS_IMAGE_REF="$(docker image inspect nc-fabric:deepagents --format '{{index .RepoDigests 0}}')"
export GPU_NIM_API_KEY="$(kubectl -n nemoclaw-gpu get secret nemoclaw-gpu-nim-metrics-proxy-inference-api -o jsonpath='{.data.api-key}' | base64 -d)"
E2E_USERS=10 ./scripts/render-sandboxes.sh deepagents-nim > .local/deepagents-nim-10.yaml
nemoclaw apply --non-interactive --bundle "$NEMOCLAW_ROOT/dist/${BUNDLE_PLATFORM}" \
  --state-dir .local/gpu-autoscaling-deepagents .local/deepagents-nim-10.yaml
kubectl get pods -n nemoclaw-v1-gpu-autoscaling-dagent
```

Apply refuses to take over a namespace that already exists. OpenClaw, Hermes, and Deep Agents use separate namespaces, so 6a, 6b, and 6c can stay up beside each other. They cannot share a namespace with step 6d.

### 6d. Apply the mixed sandboxes

One NemoClaw deployment: 2 OpenClaw sandboxes and 6 Hermes sandboxes in namespace `nemoclaw-v1-gpu-autoscaling-mixed`. [`render-mixed-sandboxes.sh`](scripts/render-mixed-sandboxes.sh) reads [`openclaw-ollama.yaml`](openclaw-ollama.yaml) and [`hermes-vllm.yaml`](hermes-vllm.yaml), and attaches each pairing's ClusterIP Service `/v1` (`gpu-ollama`, `gpu-vllm`). Sandboxes call `/v1/models` and `/v1/chat/completions`. Apply leaves the GPU chart unchanged. Keep the `--state-dir`; destroy needs it.

The renderer copies harness settings from the pairing files, writes inference Service DNS in namespaces `nemoclaw-gpu-ollama` and `nemoclaw-gpu-vllm`, and sets `gateway.target.kubernetes.namespace` to `nemoclaw-v1-gpu-autoscaling-mixed`. The default `metadata.name` is `gpu-autoscaling-openclaw-hermes` (at most 40 characters). It sets `gateway.target.kubernetes.context` from `GATEWAY_CONTEXT` or `kubectl config current-context`. Put each image digest in `OPENCLAW_IMAGE_REF` and `HERMES_IMAGE_REF`, or in the pairing files. NemoClaw rejects YAML anchors, aliases, and merge keys.

When the charts already share namespace `nemoclaw-gpu`, set `GPU_NAMESPACE=nemoclaw-gpu` before you render, and read `GPU_OLLAMA_API_KEY` and `GPU_VLLM_API_KEY` from that namespace. When the images are only on some nodes, set `NEMOCLAW_TARGET_NODE` to that node's Kubernetes hostname. The renderer then pins every sandbox and sets `allow_driver_config` with `image_pull_policy: if_not_present` on the gateway.

```bash
cd "$NEMOCLAW_ROOT/examples/kubernetes-gpu-autoscaling"
export PATH="$NEMOCLAW_ROOT/dist/${BUNDLE_PLATFORM}/bin:$PATH"
export NEMOCLAW_CLUSTER_KUBECONFIG="${KUBECONFIG:-$HOME/.kube/config}"
export NEMOCLAW_OPENCLAW_IMAGE_METADATA="${PWD}/.local/openclaw.metadata.json"
export NEMOCLAW_HERMES_IMAGE_METADATA="${PWD}/.local/hermes.metadata.json"
export OPENCLAW_IMAGE_REF="$(docker image inspect nc-fabric:openclaw --format '{{index .RepoDigests 0}}')"
export HERMES_IMAGE_REF="$(docker image inspect nc-fabric:hermes --format '{{index .RepoDigests 0}}')"
export GPU_OLLAMA_API_KEY="$(kubectl -n nemoclaw-gpu-ollama get secret nemoclaw-gpu-ollama-metrics-proxy-inference-api -o jsonpath='{.data.api-key}' | base64 -d)"
export GPU_VLLM_API_KEY="$(kubectl -n nemoclaw-gpu-vllm get secret nemoclaw-gpu-vllm-metrics-proxy-inference-api -o jsonpath='{.data.api-key}' | base64 -d)"
./scripts/render-mixed-sandboxes.sh > .local/openclaw-hermes.yaml
nemoclaw apply --non-interactive --bundle "$NEMOCLAW_ROOT/dist/${BUNDLE_PLATFORM}" \
  --state-dir .local/gpu-autoscaling-mixed .local/openclaw-hermes.yaml
kubectl get pods -n nemoclaw-v1-gpu-autoscaling-mixed
```

`user-0000` and `user-0001` are OpenClaw. `user-0002` through `user-0007` are Hermes. Ready means each pod is `1/1 Running` in `nemoclaw-v1-gpu-autoscaling-mixed`. Skip apply when those pods are already Running there. To update an existing mixed deployment, set `MIXED_UID` (and `MIXED_NAME` if the applied name differs) to the live `metadata` values and keep the same `--state-dir`. Apply cannot move a deployment to another namespace; destroy it, then apply again with the same `--state-dir` and `MIXED_UID`.

Apply writes `terraform.tfstate` in that `--state-dir`, or in a `state/` subdirectory of it. Load clients and `invoke.sh` accept either path. Apply refuses to take over a namespace that already exists, including `nemoclaw-gpu`.

If apply fails with `observation transport failed` while the gateway pod is not Ready, keep the state directory, wait until the gateway StatefulSet pod is `1/1 Ready`, then run the same `nemoclaw apply` again. Do not change `metadata.uid` or `--state-dir`.

After the `user-NNNN` pods are Ready, start the client under [Load tests](#load-tests).

After apply, a gateway prompt is:

```bash
NEMOCLAW_V1_STATE_DIR=.local/gpu-autoscaling-mixed ./scripts/invoke.sh
```

`development` gives that command no operator token. To use it, set `gateway.target.kubernetes.authentication.profile` to `oidc`, fill `openshell.gateway.oidc`, and set `token.env`. Export a bearer token, apply again with the same state directory, port-forward the gateway, and run `openshell gateway add`. Those `oidc` steps have not been run on a cluster. Until an issuer exists, keep `development` for apply. The load clients below do not need that token.

## Load tests

The cluster serves inference and prints the HPA. A client only sends chats. The same client flags work from any host with kubectl and the apply state directory. The client does not set `maxReplicas` and does not print the HPA.

Leave this watch running. It prints every GPU-chart HPA, pod, and GPU index in one terminal. Rows use the pairing names (`hermes-vllm`, `openclaw-ollama`, and `deepagents-nim` when NIM is installed). GPU UTIL, LATENCY, and TOK/S are always shown. Only `gpu_utilization` or `latency_avg` is the HPA scale signal; TOK/S is display-only. When a runtime omits `usage.completion_tokens`, TOK/S estimates from reply length / 4.

```bash
cd "$NEMOCLAW_ROOT/examples/kubernetes-gpu-autoscaling"
./scripts/get-hpa.sh -w
```

`INFLIGHT` is the concurrent chats per user. `MAX_TOKENS` is the maximum reply length. GPU utilization sets both flags on the client. Latency omits them (`INFLIGHT=1` and `MAX_TOKENS=2048` in the code). The HPA `maxReplicas` is the GPU ceiling. The client reads it and stops new chats there. The sandbox pods from apply must be Ready before the client starts. Set `NEMOCLAW_V1_STATE_DIR` to the apply `--state-dir` from that deployment. The client finds `terraform.tfstate` there or in `state/`. Switch one release with `NAMESPACE=<gpu-namespace> RELEASE=<release> ./scripts/set-hpa-metric.sh gpu_utilization|latency_avg`. For 6a, 6b, and 6c, that namespace is `nemoclaw-gpu`. For 6d, it is the Helm release name.

#### 6a OpenClaw client

[`client-openclaw.sh`](scripts/client-openclaw.sh) defaults to the 6a state directory and namespace. GPU utilization uses `INFLIGHT=4 MAX_TOKENS=2048`. Latency omits those flags.

```bash
cd "$NEMOCLAW_ROOT/examples/kubernetes-gpu-autoscaling"
NAMESPACE=nemoclaw-gpu RELEASE=nemoclaw-gpu-ollama ./scripts/set-hpa-metric.sh gpu_utilization
INFLIGHT=4 MAX_TOKENS=2048 E2E_USERS=5 ./scripts/client-openclaw.sh
```

```bash
NAMESPACE=nemoclaw-gpu RELEASE=nemoclaw-gpu-ollama ./scripts/set-hpa-metric.sh latency_avg
E2E_USERS=5 ./scripts/client-openclaw.sh
```

#### 6b Hermes client

[`client-hermes.sh`](scripts/client-hermes.sh) defaults to the 6b state directory and namespace. GPU utilization uses `INFLIGHT=4 MAX_TOKENS=2048` and holds max replicas for 60 seconds. For Super (HPA max 4) or Ultra (HPA max 2), use the client in [7. Large models across GPUs](#7-large-models-across-gpus).

```bash
NAMESPACE=nemoclaw-gpu RELEASE=nemoclaw-gpu-vllm ./scripts/set-hpa-metric.sh gpu_utilization
INFLIGHT=4 MAX_TOKENS=2048 E2E_USERS=10 MAX_REPLICAS_HOLD_SEC=60 ./scripts/client-hermes.sh
```

```bash
NAMESPACE=nemoclaw-gpu RELEASE=nemoclaw-gpu-vllm ./scripts/set-hpa-metric.sh latency_avg
E2E_USERS=10 ./scripts/client-hermes.sh
```

#### 6c Deep Agents client

[`client-deepagents.sh`](scripts/client-deepagents.sh) defaults to the 6c state directory and namespace. GPU utilization uses `INFLIGHT=3`. Deep Agents has no remote HTTP client; run this next to the apply state.

```bash
NAMESPACE=nemoclaw-gpu RELEASE=nemoclaw-gpu-nim ./scripts/set-hpa-metric.sh gpu_utilization
INFLIGHT=3 E2E_USERS=10 ./scripts/client-deepagents.sh
```

```bash
NAMESPACE=nemoclaw-gpu RELEASE=nemoclaw-gpu-nim ./scripts/set-hpa-metric.sh latency_avg
E2E_USERS=10 ./scripts/client-deepagents.sh
```

#### 6d mixed client

After the mixed sandbox pods are Ready, run [`client.sh`](scripts/client.sh) with `gpu_utilization` or `latency_avg`. That command switches both pairings to the named metric, then starts OpenClaw and Hermes together. Do not leave one release on GPU utilization and another on latency.

GPU utilization:

```bash
cd "$NEMOCLAW_ROOT/examples/kubernetes-gpu-autoscaling"
export NEMOCLAW_V1_STATE_DIR=.local/gpu-autoscaling-mixed
export V1_NAMESPACE=nemoclaw-v1-gpu-autoscaling-mixed
./scripts/client.sh gpu_utilization
```

That starts OpenClaw with `INFLIGHT=4 MAX_TOKENS=2048`, 2 users, and offset 0, and Hermes with `INFLIGHT=2 MAX_TOKENS=2048`, 6 users, and offset 2. Lines are prefixed `[openclaw]` or `[hermes]`.

Latency. The same client omits `INFLIGHT` and `MAX_TOKENS`:

```bash
cd "$NEMOCLAW_ROOT/examples/kubernetes-gpu-autoscaling"
export NEMOCLAW_V1_STATE_DIR=.local/gpu-autoscaling-mixed
export V1_NAMESPACE=nemoclaw-v1-gpu-autoscaling-mixed
./scripts/client.sh latency_avg
```

`./scripts/client.sh` with no argument starts both pairings when every HPA already uses the same metric.

The Fabric clients run next to the apply state and use `kubectl exec`. They do not serve the v0 Hermes HTTP port, so a host without that state cannot send chats to `:8642`.

Set `E2E_OUTPUT_DIR` to keep each run's logs apart. The chart `maxReplicas` is 8. Recorded single-pairing runs in [`RESULTS-6b.md`](RESULTS-6b.md) and [`RESULTS-6c.md`](RESULTS-6c.md) peaked at 7 because another workload held one GPU.

## 7. Large models across GPUs

Use this section when one vLLM replica needs more than one GPU. Complete [5. Install GPU inference](#5-install-gpu-inference) and [6b. Hermes with vLLM](#6b-hermes-with-vllm) first so the Hermes sandboxes exist. Then replace the live `nemoclaw-gpu-vllm` release with one overlay. Command-line `MAX_REPLICAS` and `HPA_VALUES` win over `local.env`. Keep `NEMOCLAW_TARGET_NODE` in `local.env` when GPU pods must stay on one node.

A *replica* is one vLLM pod. *Tensor parallel size* (TP) is how many GPUs that one pod uses to hold a single copy of the model. HPA `maxReplicas` is the number of those pods, not the GPU count. Total GPUs at the HPA ceiling is `GPU_PER_POD × MAX_REPLICAS`. One 8-GPU node holds Super or Ultra, not both.

| Layout | Super 120B BF16 | Ultra 550B NVFP4 |
| --- | --- | --- |
| Model | `nvidia/NVIDIA-Nemotron-3-Super-120B-A12B-BF16` | `nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B-NVFP4` |
| Overlay | [`values-vllm-nemotron-3-super-bf16.yaml`](values-vllm-nemotron-3-super-bf16.yaml) | [`values-vllm-nemotron-3-ultra-nvfp4.yaml`](values-vllm-nemotron-3-ultra-nvfp4.yaml) |
| `VLLM_TENSOR_PARALLEL_SIZE` (TP) | `2` | `4` |
| `GPU_PER_POD` | `2` (must equal TP) | `4` (must equal TP) |
| `MAX_REPLICAS` (HPA pods) | `4` | `2` |
| GPUs when HPA is at max | 2 × 4 = 8 | 4 × 2 = 8 |
| `--enable-expert-parallel` | No | Yes |
| Client `INFLIGHT` | `4` (40 concurrent chats) | `8` (80 concurrent chats) |

These install flags select the layout:

| Flag | What it sets |
| --- | --- |
| `VLLM_TENSOR_PARALLEL_SIZE` | vLLM `--tensor-parallel-size`. GPUs that share one model copy inside one pod. |
| `GPU_PER_POD` | `nvidia.com/gpu` request on that pod. Must equal TP, or `install-hpa.sh` treats `maxGpus` as a replica count and the HPA ceiling is wrong. |
| `MAX_REPLICAS` | HPA ceiling in **pods**. Watch `REPLICAS` as replica count, not GPU count. |
| `ENABLE_ENVOY_LB` | `1` installs Envoy LeastRequest so a new **Ready** replica receives chats. An unready replica gets no traffic. |
| `ROLLOUT_TIMEOUT` | Seconds `install-hpa.sh` waits for the first Hugging Face download and startup. `14400` covers a multi-hour pull. |
| `INFLIGHT` | Concurrent chats per sandbox. After HPA splits traffic, raise this so each Ready replica stays above the 40% GPU-util target. Ultra uses `8` because `4` was not enough for two replicas. |
| `MAX_REPLICAS_HOLD_SEC` | Seconds to keep sending after every max replica is Ready. |
| `DURATION_SEC` | Send ceiling if Ready replicas never reach `MAX_REPLICAS`. The second Ultra replica can take many minutes to compile before it is Ready. |

### Scaling Across GPUs

[`scale-across-gpus.sh`](scripts/scale-across-gpus.sh) only prints a layout. It does not create or start HPA. After you `eval` the exports and run `install-hpa.sh`, those numbers land on the live objects: each vLLM pod requests `GPU_PER_POD` GPUs, and the HorizontalPodAutoscaler `spec.maxReplicas` is `MAX_REPLICAS`. HPA then scales replica count from 1 to that ceiling on GPU utilization or latency. It does not recompute tensor parallel size.

Inputs are what you know. Outputs are what `install-hpa.sh` writes into the chart.

| Input | Flag | What it is |
| --- | --- | --- |
| Checkpoint size | `--model-size-gb` | Weight size in GB. Super BF16 is 247. |
| Memory of one GPU | `--gpu-memory-gb` or `--gpu-type` | GB per GPU. `--gpu-type b200` is 192. |
| GPUs on the node | `--node-gpus` | Available GPU count. An 8-GPU DGX B200 is 8. |
| Named model | `--model super` or `--model ultra` | Fills checkpoint size, overlay, and NVIDIA's published GPU count when that is larger than the ceiling. |

```text
Minimum GPUs per model = ceiling(checkpoint size ÷ GPU memory)
Maximum replicas = floor(available GPUs ÷ GPUs per pod)
```

| Output | Super 2-GPU example | Ultra 4-GPU example | Where `install-hpa.sh` puts it |
| --- | --- | --- | --- |
| `GPU_PER_POD` | 2 | 4 | Pod `nvidia.com/gpu` request. Fixed for the release. |
| `VLLM_TENSOR_PARALLEL_SIZE` | 2 | 4 | vLLM `--tensor-parallel-size`. Must equal `GPU_PER_POD`. Fixed for the release. |
| `MAX_REPLICAS` | 4 | 2 | HPA `spec.maxReplicas`. HPA scales **pod** count up to this number. |
| `MAX_GPUS` | 8 | 8 | Chart `autoscaling.maxGpus` (the node GPU count). |

The Super 120B BF16 run on an 8-GPU NVIDIA DGX B200 used a 247 GB checkpoint and 192 GB per GPU: ceiling(247 ÷ 192) = 2, so TP=2, then floor(8 ÷ 2) = 4 replicas. That ceiling is a lower bound for the weights. Cache, a 90% GPU memory budget, and runtime overhead need extra memory, and the runtime must support the chosen parallelism.

Named Super and Ultra keep NVIDIA's published GPU count when it is larger than that ceiling (Ultra NVFP4 is four B200 GPUs, not two).

To print Super or Ultra exports for an 8-GPU B200 node, run:

```bash
eval "$(./scripts/scale-across-gpus.sh --model super --gpu-type b200 --node-gpus 8)"
eval "$(./scripts/scale-across-gpus.sh --model ultra --gpu-type b200 --node-gpus 8)"
```

To plan from sizes instead of a named model:

```bash
./scripts/scale-across-gpus.sh --model-size-gb 247 --gpu-memory-gb 192 --node-gpus 8
```

`eval` sets the outputs in this shell. `install-hpa.sh` then copies `MAX_REPLICAS` onto HPA and `GPU_PER_POD` onto each pod. The Super and Ultra procedures below still pass those flags so a copy-paste install matches the recorded layout.

Set `KUBECONFIG` to a kubeconfig that can list `nemoclaw-gpu/hermes-vllm`. If kubectl has no current context, the client reports that the GPU Deployment is missing. Set `NEMOCLAW_V1_STATE_DIR` to the 6b apply `--state-dir`. The commands below use `.local/gpu-autoscaling`, the same path as step 6b.

Run this once in the shell that will install and send chats:

```bash
export NEMOCLAW_ROOT="$(git rev-parse --show-toplevel)"
export KUBECONFIG="${KUBECONFIG:-$HOME/.kube/config}"
cd "$NEMOCLAW_ROOT/examples/kubernetes-gpu-autoscaling"
```

Leave this watch in another terminal:

```bash
export KUBECONFIG="${KUBECONFIG:-$HOME/.kube/config}"
cd "$NEMOCLAW_ROOT/examples/kubernetes-gpu-autoscaling"
./scripts/get-hpa.sh -w
```

The client keeps sending until the HPA `maxReplicas` count is Ready, then holds that load for 60 seconds. HPA `REPLICAS` is replica count, not GPU count. Confirm the layout after install:

```bash
kubectl get deploy,hpa hermes-vllm -n nemoclaw-gpu
```

### Super 120B BF16 (2 GPUs per replica, 4 replicas)

NVIDIA's card documents that BF16 Super on B200 fits on two GPUs. One replica splits the model with TP=2. HPA may run four of those replicas, which fills eight GPUs. Do not pass `--enable-expert-parallel`. Overlay: [`values-vllm-nemotron-3-super-bf16.yaml`](values-vllm-nemotron-3-super-bf16.yaml).

Install flags: `GPU_PER_POD=2 VLLM_TENSOR_PARALLEL_SIZE=2 MAX_REPLICAS=4`. Client flags: `INFLIGHT=4` with `MAX_REPLICAS_HOLD_SEC=60`.

To install Super and load it until 4 replicas are Ready, perform the following steps:

1. Install the overlay:

   ```bash
   cd "$NEMOCLAW_ROOT/examples/kubernetes-gpu-autoscaling"
   NAMESPACE=nemoclaw-gpu INFERENCE_RUNTIME=vllm RELEASE=nemoclaw-gpu-vllm \
     INFERENCE_MODEL=nvidia/NVIDIA-Nemotron-3-Super-120B-A12B-BF16 \
     HPA_VALUES=values-vllm-nemotron-3-super-bf16.yaml \
     GPU_PER_POD=2 VLLM_TENSOR_PARALLEL_SIZE=2 \
     MAX_REPLICAS=4 ROLLOUT_TIMEOUT=14400 ENABLE_ENVOY_LB=1 \
     ./scripts/install-hpa.sh
   ```

2. Send chats until 4 replicas are Ready. `INFLIGHT=4` is 40 concurrent chats:

   ```bash
   cd "$NEMOCLAW_ROOT/examples/kubernetes-gpu-autoscaling"
   NAMESPACE=nemoclaw-gpu RELEASE=nemoclaw-gpu-vllm \
     V1_NAMESPACE=nemoclaw-v1-gpu-autoscaling \
     NEMOCLAW_V1_STATE_DIR=.local/gpu-autoscaling \
     INFERENCE_MODEL=nvidia/NVIDIA-Nemotron-3-Super-120B-A12B-BF16 \
     INFLIGHT=4 MAX_TOKENS=2048 E2E_USERS=10 \
     MAX_REPLICAS_HOLD_SEC=60 DURATION_SEC=3600 \
     ./scripts/client-hermes.sh
   ```

The client prints that HPA wants 4 replicas while fewer are Ready, then that 4 replicas are Ready, holds 60 seconds, and waits for scale-down to 1 replica.

### Ultra 550B NVFP4 (4 GPUs per replica, 2 replicas)

NVIDIA's card documents that NVFP4 Ultra on B200 fits on four GPUs. One replica splits the model with TP=4 and `--enable-expert-parallel`. HPA may run two of those replicas, which fills eight GPUs. Ultra BF16 needs eight B200 GPUs for one replica; this overlay is NVFP4. Overlay: [`values-vllm-nemotron-3-ultra-nvfp4.yaml`](values-vllm-nemotron-3-ultra-nvfp4.yaml).

Install flags: `GPU_PER_POD=4 VLLM_TENSOR_PARALLEL_SIZE=4 MAX_REPLICAS=2`. Client flags: `INFLIGHT=8` with `MAX_REPLICAS_HOLD_SEC=60`. Until replica 2 is Ready, every chat stays on replica 1; compile and autotune can show a few tens of percent on one GPU of the new pod.

To install Ultra and load it until 2 replicas are Ready, perform the following steps:

1. Install the overlay:

   ```bash
   cd "$NEMOCLAW_ROOT/examples/kubernetes-gpu-autoscaling"
   NAMESPACE=nemoclaw-gpu INFERENCE_RUNTIME=vllm RELEASE=nemoclaw-gpu-vllm \
     INFERENCE_MODEL=nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B-NVFP4 \
     HPA_VALUES=values-vllm-nemotron-3-ultra-nvfp4.yaml \
     GPU_PER_POD=4 VLLM_TENSOR_PARALLEL_SIZE=4 \
     MAX_REPLICAS=2 ROLLOUT_TIMEOUT=14400 ENABLE_ENVOY_LB=1 \
     ./scripts/install-hpa.sh
   ```

2. Send chats until 2 replicas are Ready. `INFLIGHT=8` is 80 concurrent chats, so GPU utilization stays high after Envoy splits traffic across two replicas. `DURATION_SEC=3600` is a ceiling; the second replica can take many minutes to become Ready:

   ```bash
   cd "$NEMOCLAW_ROOT/examples/kubernetes-gpu-autoscaling"
   NAMESPACE=nemoclaw-gpu RELEASE=nemoclaw-gpu-vllm \
     V1_NAMESPACE=nemoclaw-v1-gpu-autoscaling \
     NEMOCLAW_V1_STATE_DIR=.local/gpu-autoscaling \
     INFERENCE_MODEL=nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B-NVFP4 \
     INFLIGHT=8 MAX_TOKENS=2048 E2E_USERS=10 \
     MAX_REPLICAS_HOLD_SEC=60 DURATION_SEC=3600 \
     ./scripts/client-hermes.sh
   ```

The client prints that HPA wants 2 replicas while 1 is Ready, then that 2 replicas are Ready, holds 60 seconds of load on both, and waits for scale-down to 1 replica.

## HPA-only load

`./scripts/hpa-load-test-dgx-8xh100.sh` checks that HPA can change GPU pod count from synthetic inference load in `files/load-generator.ts`. It does not create sandboxes. GPU utilization is the default. For latency:

```bash
HPA_METRIC=latency_avg HPA_TARGET_LATENCY_MS=3000 ./scripts/hpa-load-test-dgx-8xh100.sh
```

`./scripts/get-hpa.sh` and `./scripts/hpa-watch.sh` print the live metric. `./scripts/hpa-load-test-brev-4xl40s.sh` is the same check for 4× L40S.

## Uninstall

Destroy the sandboxes with the same state directory you applied (6a `.local/gpu-autoscaling-openclaw`, 6b `.local/gpu-autoscaling`, 6c `.local/gpu-autoscaling-deepagents`, 6d `.local/gpu-autoscaling-mixed`):

```bash
nemoclaw destroy --non-interactive --bundle "$NEMOCLAW_ROOT/dist/${BUNDLE_PLATFORM}" \
  --state-dir .local/gpu-autoscaling-mixed
```

`./scripts/hpa-reset.sh` restores an idle HPA without deleting the release. Remove the GPU releases when you are finished with inference. For 6a, 6b, or 6c:

```bash
helm uninstall nemoclaw-gpu-vllm nemoclaw-gpu-ollama nemoclaw-gpu-nim -n nemoclaw-gpu
```

For 6d:

```bash
helm uninstall nemoclaw-gpu-vllm -n nemoclaw-gpu-vllm
helm uninstall nemoclaw-gpu-ollama -n nemoclaw-gpu-ollama
```

If an earlier install left the same release names in `nemoclaw-gpu-vllm`, `nemoclaw-gpu-ollama`, and `nemoclaw-gpu-nim`, uninstall those leftovers after the sandboxes are Ready. `UNINSTALL_LEGACY_NAMESPACES=1 ./scripts/install-runtimes.sh` does that after the charts in `nemoclaw-gpu` come up.
