#!/usr/bin/env bash
# SPDX-FileCopyrightText: Copyright (c) 2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
# SPDX-License-Identifier: Apache-2.0
#
# 6b Super 120B completed about 54 chats at INFLIGHT=2 with a 180s hold.
# GPU-util Hermes doubles that concurrency to 4 and holds max replicas 60s.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=agent-common.sh
source "${SCRIPT_DIR}/agent-common.sh"

fail() {
  echo "ERROR: $*" >&2
  exit 1
}

unset INFLIGHT || true
HPA_METRIC=gpu_utilization agent_common_export_demo_workload hermes
[[ "${INFLIGHT}" == "4" ]] \
  || fail "Hermes GPU util default INFLIGHT must be 4; got ${INFLIGHT}"

unset INFLIGHT || true
INFLIGHT=2
HPA_METRIC=gpu_utilization agent_common_export_demo_workload hermes
[[ "${INFLIGHT}" == "2" ]] \
  || fail "explicit INFLIGHT=2 must win; got ${INFLIGHT}"

unset INFLIGHT || true
HPA_METRIC=gpu_utilization agent_common_export_demo_workload openclaw
[[ "${INFLIGHT}" == "4" ]] \
  || fail "OpenClaw GPU util default stays 4; got ${INFLIGHT}"

unset MAX_REPLICAS_HOLD_SEC || true
got="$(HPA_METRIC=gpu_utilization agent_common_resolve_max_replicas_hold_sec hermes)"
[[ "${got}" == "60" ]] \
  || fail "Hermes GPU util default MAX_REPLICAS_HOLD_SEC must be 60; got ${got}"

got="$(HPA_METRIC=gpu_utilization MAX_REPLICAS_HOLD_SEC=180 agent_common_resolve_max_replicas_hold_sec hermes)"
[[ "${got}" == "180" ]] \
  || fail "explicit MAX_REPLICAS_HOLD_SEC=180 must win; got ${got}"

got="$(HPA_METRIC=gpu_utilization MAX_REPLICAS_HOLD_SEC=0 agent_common_resolve_max_replicas_hold_sec hermes)"
[[ "${got}" == "0" ]] \
  || fail "explicit MAX_REPLICAS_HOLD_SEC=0 must win; got ${got}"

got="$(HPA_METRIC=gpu_utilization agent_common_resolve_max_replicas_hold_sec openclaw)"
[[ "${got}" == "0" ]] \
  || fail "OpenClaw GPU util hold default stays 0; got ${got}"

echo "OK: Hermes GPU util default INFLIGHT is 4 and hold is 60s"
