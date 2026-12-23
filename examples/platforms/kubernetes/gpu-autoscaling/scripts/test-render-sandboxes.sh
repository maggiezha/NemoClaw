#!/usr/bin/env bash
# SPDX-FileCopyrightText: Copyright (c) 2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
# SPDX-License-Identifier: Apache-2.0
#
# Renderer contract for steps 6a/6b/6c: expand one pairing, attach the GPU
# chart Service /v1 with NVIDIA v1 gateway.target.kubernetes and inferenceRef.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

fail() {
  echo "ERROR: $*" >&2
  exit 1
}

check_pairing() {
  local pairing="${1:?pairing}"
  local users="${2:?users}"
  local service="${3:?service}"
  local cred="${4:?cred}"
  local kind="${5:?kind}"
  local rendered
  rendered="$("${SCRIPT_DIR}/render-sandboxes.sh" "${pairing}" "${users}")"
  PAIRING="${pairing}" USERS="${users}" SERVICE="${service}" CRED="${cred}" KIND="${kind}" \
    RENDERED="${rendered}" python3 - <<'PY'
import os
import yaml

pairing = os.environ["PAIRING"]
users = os.environ["USERS"]
service = os.environ["SERVICE"]
cred = os.environ["CRED"]
kind = os.environ["KIND"]
raw = os.environ["RENDERED"]
if "inference.local" in raw:
    raise SystemExit(f"{pairing} still uses inference.local")
if "compatible-endpoint" in raw:
    raise SystemExit(f"{pairing} still uses compatible-endpoint")
doc = yaml.safe_load(raw)
gateway = doc["spec"]["gateway"]
if "kubernetes" in gateway or "endpoint" in gateway or "runtime" in gateway:
    raise SystemExit(f"{pairing} gateway is not NVIDIA v1 target.kubernetes")
if "namespace" not in gateway["target"]["kubernetes"]:
    raise SystemExit(f"{pairing} missing gateway.target.kubernetes.namespace")
want_url = f"http://{service}.nemoclaw-gpu.svc.cluster.local:8081/v1"
providers = doc["spec"]["inferenceProviders"]
if len(providers) != 1:
    raise SystemExit(f"{pairing}: providers {list(providers)}")
provider_name, provider = next(iter(providers.items()))
got = provider["endpoint"]
if got != want_url:
    raise SystemExit(f"{pairing} endpoint {got}")
if not got.rstrip("/").endswith("/v1"):
    raise SystemExit(f"{pairing} endpoint is not /v1")
if provider.get("api") != "openai-completions":
    raise SystemExit(f"{pairing} api {provider.get('api')}")
got_cred = provider["credential"]["env"]
if got_cred != cred:
    raise SystemExit(f"{pairing} credential {got_cred}")
inferences = doc["spec"]["inferences"]
if "chat" not in inferences:
    raise SystemExit(f"{pairing} missing inferences.chat")
if inferences["chat"]["routes"][0]["providerRef"] != provider_name:
    raise SystemExit(f"{pairing} inferences.chat providerRef")
sandboxes = doc["spec"]["sandboxes"]
names = [f"user-{i:04d}" for i in range(int(users))]
if list(sandboxes) != names:
    raise SystemExit(f"{pairing} sandbox names {list(sandboxes)}")
for name in names:
    harness = sandboxes[name]["harness"]
    if harness["kind"] != kind:
        raise SystemExit(f"{pairing} {name} harness")
    if "execution" in harness:
        raise SystemExit(f"{pairing} {name} uses pre-v1 harness.execution")
    if harness.get("runtime", {}).get("timeout_seconds") != 300:
        raise SystemExit(f"{pairing} {name} harness.runtime")
    agent = sandboxes[name]["agent"]
    if "inference" in agent:
        raise SystemExit(f"{pairing} {name} still uses inline inference")
    if agent.get("inferenceRef") != "chat":
        raise SystemExit(f"{pairing} {name} inferenceRef")
PY
}

check_pairing openclaw-ollama 5 nemoclaw-gpu-ollama-metrics-proxy GPU_OLLAMA_API_KEY nvidia.fabric.openclaw
check_pairing hermes-vllm 10 nemoclaw-gpu-vllm-metrics-proxy GPU_VLLM_API_KEY nvidia.fabric.hermes
check_pairing deepagents-nim 10 nemoclaw-gpu-nim-metrics-proxy GPU_NIM_API_KEY nvidia.fabric.langchain.deepagents

digest="sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
ref="docker.io/library/nc-fabric@${digest}"
pinned="$(
  OPENCLAW_IMAGE_REF="${ref}" NEMOCLAW_TARGET_NODE=dgx-19 \
    "${SCRIPT_DIR}/render-sandboxes.sh" openclaw-ollama 2
)"
RENDERED="${pinned}" python3 - <<'PY'
import os
import yaml

doc = yaml.safe_load(os.environ["RENDERED"])
want = "docker.io/library/nc-fabric@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
for name, sandbox in doc["spec"]["sandboxes"].items():
    got = sandbox["image"]["ref"]
    if got != want:
        raise SystemExit(f"{name} image.ref {got}")
    host = sandbox["driverConfig"]["kubernetes"]["pod"]["node_selector"]["kubernetes.io/hostname"]
    if host != "dgx-19":
        raise SystemExit(f"{name} node_selector {host}")
drivers = doc["spec"]["gateway"]["config"]["openshell.drivers.kubernetes"]
if drivers.get("allow_driver_config") is not True:
    raise SystemExit("missing allow_driver_config")
policy = drivers.get("image_pull_policy")
if policy != "if_not_present":
    raise SystemExit(f"image_pull_policy {policy}")
PY
echo "OK: 6a/6b/6c attach each GPU chart Service /v1 with NVIDIA v1 gateway.target"
