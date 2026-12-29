#!/usr/bin/env bash
# SPDX-FileCopyrightText: Copyright (c) 2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
# SPDX-License-Identifier: Apache-2.0
#
# Renderer contract for step 6d: 2 OpenClaw sandboxes and 6 Hermes sandboxes,
# each pointed at its own GPU chart Service from install-two-runtimes.sh.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

unset MIXED_NAME MIXED_UID NEMOCLAW_TARGET_NODE V1_NAMESPACE GATEWAY_CONTEXT \
  OPENCLAW_IMAGE_REF HERMES_IMAGE_REF GPU_NAMESPACE
rendered="$("${SCRIPT_DIR}/render-mixed-sandboxes.sh")"

python3 -c '
import re
import sys
import yaml

raw = sys.stdin.read()
if "inference.local" in raw:
    raise SystemExit("6d still uses inference.local")
if "compatible-endpoint" in raw:
    raise SystemExit("6d still uses compatible-endpoint")
doc = yaml.safe_load(raw)
spec = doc["spec"]
gateway = spec["gateway"]
if "kubernetes" in gateway or "endpoint" in gateway or "runtime" in gateway:
    raise SystemExit("6d gateway is not NVIDIA v1 target.kubernetes")
namespace = gateway["target"]["kubernetes"]["namespace"]
if namespace != "nemoclaw-v1-gpu-autoscaling-mixed":
    raise SystemExit(f"namespace {namespace}")
if "gpu-nim" in spec["inferenceProviders"]:
    raise SystemExit("6d still attaches NIM")
providers = spec["inferenceProviders"]
if set(providers) != {"gpu-ollama", "gpu-vllm"}:
    raise SystemExit(f"providers {sorted(providers)}")
ollama = providers["gpu-ollama"]["endpoint"]
vllm = providers["gpu-vllm"]["endpoint"]
if ollama != "http://nemoclaw-gpu-ollama-metrics-proxy.nemoclaw-gpu-ollama.svc.cluster.local:8081/v1":
    raise SystemExit(f"ollama endpoint {ollama}")
if vllm != "http://nemoclaw-gpu-vllm-metrics-proxy.nemoclaw-gpu-vllm.svc.cluster.local:8081/v1":
    raise SystemExit(f"vllm endpoint {vllm}")
if providers["gpu-ollama"]["credential"]["env"] != "GPU_OLLAMA_API_KEY":
    raise SystemExit("ollama credential env")
if providers["gpu-vllm"]["credential"]["env"] != "GPU_VLLM_API_KEY":
    raise SystemExit("vllm credential env")
for name, provider in providers.items():
    if provider.get("api") != "openai-completions":
        raise SystemExit(f"{name} api {provider.get('api')}")
    if not provider["endpoint"].rstrip("/").endswith("/v1"):
        raise SystemExit(f"{name} endpoint is not /v1")
sandboxes = spec["sandboxes"]
if list(sandboxes) != [f"user-{i:04d}" for i in range(8)]:
    raise SystemExit(f"sandbox names {list(sandboxes)}")
for name in ("user-0000", "user-0001"):
    sandbox = sandboxes[name]
    if sandbox["harness"]["kind"] != "nvidia.fabric.openclaw":
        raise SystemExit(f"{name} harness")
    if sandbox["image"]["metadata"]["env"] != "NEMOCLAW_OPENCLAW_IMAGE_METADATA":
        raise SystemExit(f"{name} metadata")
    if sandbox["agent"].get("inferenceRef") != "openclaw":
        raise SystemExit(f"{name} inferenceRef")
    if "inference" in sandbox["agent"]:
        raise SystemExit(f"{name} still uses inline inference")
    if spec["inferences"]["openclaw"]["routes"][0]["providerRef"] != "gpu-ollama":
        raise SystemExit(f"{name} provider")
    if spec["inferences"]["openclaw"]["routes"][0]["overrides"]["model"] != "llama3.2:3b":
        raise SystemExit(f"{name} model")
for index in range(2, 8):
    name = f"user-{index:04d}"
    sandbox = sandboxes[name]
    if sandbox["harness"]["kind"] != "nvidia.fabric.hermes":
        raise SystemExit(f"{name} harness")
    if sandbox["image"]["metadata"]["env"] != "NEMOCLAW_HERMES_IMAGE_METADATA":
        raise SystemExit(f"{name} metadata")
    if sandbox["agent"].get("inferenceRef") != "hermes":
        raise SystemExit(f"{name} inferenceRef")
    if spec["inferences"]["hermes"]["routes"][0]["providerRef"] != "gpu-vllm":
        raise SystemExit(f"{name} provider")
    if spec["inferences"]["hermes"]["routes"][0]["overrides"]["model"] != "nvidia/NVIDIA-Nemotron-3-Nano-4B-FP8":
        raise SystemExit(f"{name} model")
if "driverConfig" in sandboxes["user-0000"]:
    raise SystemExit("default render pins a node")
name = doc["metadata"]["name"]
if name != "gpu-autoscaling-openclaw-hermes":
    raise SystemExit("default mixed name " + name)
if not re.fullmatch(r"[a-z][a-z0-9-]{0,39}", name):
    raise SystemExit("metadata.name fails schema pattern: " + name)
' <<<"${rendered}"

pinned="$(
  MIXED_NAME=gpu-autoscaling-openclaw-hermes \
    MIXED_UID=a1f3a3ed-2539-4922-be43-d0695248fb91 \
    NEMOCLAW_TARGET_NODE=gpu-node \
    "${SCRIPT_DIR}/render-mixed-sandboxes.sh"
)"
python3 -c '
import sys
import yaml

doc = yaml.safe_load(sys.stdin.read())
if doc["metadata"]["name"] != "gpu-autoscaling-openclaw-hermes":
    raise SystemExit("override mixed name")
if doc["metadata"]["uid"] != "a1f3a3ed-2539-4922-be43-d0695248fb91":
    raise SystemExit("override mixed uid")
selector = (
    doc["spec"]["sandboxes"]["user-0007"]["driverConfig"]["kubernetes"]["pod"]["node_selector"]
)
if selector != {"kubernetes.io/hostname": "gpu-node"}:
    raise SystemExit(f"node selector {selector}")
cfg = doc["spec"]["gateway"]["config"]["openshell.drivers.kubernetes"]
if cfg.get("allow_driver_config") is not True:
    raise SystemExit(f"allow_driver_config {cfg}")
if cfg.get("image_pull_policy") != "if_not_present":
    raise SystemExit(f"image_pull_policy {cfg}")
' <<<"${pinned}"

adapted="$(
  GATEWAY_CONTEXT=kubernetes-admin@kubernetes \
  OPENCLAW_IMAGE_REF='docker.io/library/nc-fabric@sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb' \
  HERMES_IMAGE_REF='docker.io/library/nc-fabric@sha256:cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc' \
    "${SCRIPT_DIR}/render-mixed-sandboxes.sh"
)"
python3 -c '
import sys
import yaml

doc = yaml.safe_load(sys.stdin.read())
ctx = doc["spec"]["gateway"]["target"]["kubernetes"]["context"]
if ctx != "kubernetes-admin@kubernetes":
    raise SystemExit(f"context {ctx}")
refs = {
    name: doc["spec"]["sandboxes"][name]["image"]["ref"]
    for name in ("user-0000", "user-0002")
}
if not refs["user-0000"].endswith("bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"):
    raise SystemExit("openclaw ref " + refs["user-0000"])
if not refs["user-0002"].endswith("cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"):
    raise SystemExit("hermes ref " + refs["user-0002"])
' <<<"${adapted}"

shared="$(
  GPU_NAMESPACE=nemoclaw-gpu "${SCRIPT_DIR}/render-mixed-sandboxes.sh"
)"
python3 -c '
import sys
import yaml

doc = yaml.safe_load(sys.stdin.read())
ollama = doc["spec"]["inferenceProviders"]["gpu-ollama"]["endpoint"]
vllm = doc["spec"]["inferenceProviders"]["gpu-vllm"]["endpoint"]
if ollama != "http://nemoclaw-gpu-ollama-metrics-proxy.nemoclaw-gpu.svc.cluster.local:8081/v1":
    raise SystemExit(f"shared ollama endpoint {ollama}")
if vllm != "http://nemoclaw-gpu-vllm-metrics-proxy.nemoclaw-gpu.svc.cluster.local:8081/v1":
    raise SystemExit(f"shared vllm endpoint {vllm}")
' <<<"${shared}"

echo "OK: 6d attaches 2 OpenClaw and 6 Hermes to two GPU chart Services /v1"
