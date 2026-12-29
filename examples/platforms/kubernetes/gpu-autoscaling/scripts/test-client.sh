#!/usr/bin/env bash
# SPDX-FileCopyrightText: Copyright (c) 2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
# SPDX-License-Identifier: Apache-2.0
#
# Step 6d client.sh starts OpenClaw and Hermes together. GPU utilization
# and latency use the same script.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

fail() {
  echo "ERROR: $*" >&2
  exit 1
}

[[ -x "${SCRIPT_DIR}/client.sh" ]] || fail "missing executable scripts/client.sh"

unset V1_NAMESPACE GPU_NAMESPACE MIXED_NAME MIXED_UID NEMOCLAW_TARGET_NODE GATEWAY_CONTEXT \
  OLLAMA_NAMESPACE VLLM_NAMESPACE

gpu="$(MIXED_CLIENT_DRY_RUN=1 HPA_METRIC=gpu_utilization "${SCRIPT_DIR}/client.sh")"
[[ "${gpu}" == *"openclaw"* && "${gpu}" == *"hermes"* ]] \
  || fail "GPU util dry-run must start OpenClaw and Hermes"
echo "${gpu}" | grep -q 'deepagents' && fail "6d must not start Deep Agents"
echo "${gpu}" | grep -q 'openclaw .*NAMESPACE=nemoclaw-gpu-ollama HPA_NAME=openclaw-ollama' \
  || fail "OpenClaw GPU util HPA in the Ollama release namespace"
echo "${gpu}" | grep -q 'hermes .*NAMESPACE=nemoclaw-gpu-vllm HPA_NAME=hermes-vllm' \
  || fail "Hermes GPU util HPA in the vLLM release namespace"
echo "${gpu}" | grep -q 'V1_NAMESPACE=nemoclaw-v1-gpu-autoscaling-mixed' \
  || fail "6d sandboxes use namespace nemoclaw-v1-gpu-autoscaling-mixed"
echo "${gpu}" | grep -q 'openclaw .*E2E_USERS=2' || fail "OpenClaw uses 2 users"
echo "${gpu}" | grep -q 'hermes .*E2E_USERS=6' || fail "Hermes uses 6 users"
[[ "${gpu}" == *"E2E_USER_OFFSET=0"* && "${gpu}" == *"E2E_USER_OFFSET=2"* ]] \
  || fail "6d sandbox offsets 0 and 2"
echo "${gpu}" | grep -q 'E2E_USER_OFFSET=6' && fail "6d must not use Deep Agents offset 6"
echo "${gpu}" | grep -q 'openclaw .*INFLIGHT=4' || fail "OpenClaw GPU util INFLIGHT=4"
echo "${gpu}" | grep -q 'hermes .*INFLIGHT=2' || fail "Hermes GPU util INFLIGHT=2"
echo "${gpu}" | grep -q 'hermes .*MAX_TOKENS=2048' \
  || fail "Hermes GPU util MAX_TOKENS=2048 so Super can finish before the 1024-token cap"

lat="$(MIXED_CLIENT_DRY_RUN=1 "${SCRIPT_DIR}/client.sh" latency_avg)"
[[ "${lat}" == *"openclaw"* && "${lat}" == *"hermes"* ]] \
  || fail "latency dry-run must start OpenClaw and Hermes"
echo "${lat}" | grep -q 'deepagents' && fail "latency dry-run must not start Deep Agents"
echo "${lat}" | grep -q 'INFLIGHT=' && fail "latency dry-run must omit INFLIGHT"
echo "${lat}" | grep -q 'MAX_TOKENS=' && fail "latency dry-run must omit MAX_TOKENS"

shared="$(
  GPU_NAMESPACE=nemoclaw-gpu MIXED_CLIENT_DRY_RUN=1 HPA_METRIC=gpu_utilization \
    "${SCRIPT_DIR}/client.sh"
)"
echo "${shared}" | grep -q 'openclaw .*NAMESPACE=nemoclaw-gpu HPA_NAME=openclaw-ollama' \
  || fail "GPU_NAMESPACE must place both HPAs in the shared namespace"
echo "${shared}" | grep -q 'hermes .*NAMESPACE=nemoclaw-gpu HPA_NAME=hermes-vllm' \
  || fail "GPU_NAMESPACE must place Hermes HPA in the shared namespace"

leaked="$(
  NAMESPACE=wrong HPA_NAME=wrong INFLIGHT=99 MAX_TOKENS=9 V1_AGENT_KIND=hermes \
    MIXED_CLIENT_DRY_RUN=1 HPA_METRIC=gpu_utilization "${SCRIPT_DIR}/client.sh"
)"
echo "${leaked}" | grep -q 'NAMESPACE=wrong' && fail "parent NAMESPACE must not leak into 6d clients"
echo "${leaked}" | grep -q 'INFLIGHT=99' && fail "parent INFLIGHT must not replace per-pairing GPU util flags"

echo "OK: one client.sh runs OpenClaw and Hermes for GPU util and latency"
