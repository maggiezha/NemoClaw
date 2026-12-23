<!--
  SPDX-FileCopyrightText: Copyright (c) 2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
  SPDX-License-Identifier: Apache-2.0
-->

# Hermes + vLLM results

One GPU-utilization 6b run on 23 December 2026 on NVIDIA DGX B200 `dgx-19` (eight allocatable GPUs, `NEMOCLAW_TARGET_NODE=dgx-19`).
Previous pairing sandboxes and unused GPU Helm releases were uninstalled first, so this pairing started with a free node.

Helm release `nemoclaw-gpu-vllm` only. Ten Hermes sandboxes in `nemoclaw-v1-gpu-autoscaling`. Default 1-GPU Nano chart.

[`client-hermes.sh`](scripts/client-hermes.sh) with `INFLIGHT=4 MAX_TOKENS=2048 MAX_REPLICAS_HOLD_SEC=60`.
[`get-hpa.sh`](scripts/get-hpa.sh) `-n nemoclaw-gpu` polled the same window.

| | Hermes + vLLM |
| --- | --- |
| Model | `nvidia/NVIDIA-Nemotron-3-Nano-4B-FP8` |
| GPUs per pod | 1 |
| HPA `spec.maxReplicas` | 8 |
| HPA metric | `gpu_utilization_percent`, target 40% |
| Client | `INFLIGHT=4 MAX_TOKENS=2048 MAX_REPLICAS_HOLD_SEC=60`, 10 users |
| Peak `currentReplicas` | 8 |
| Peak Ready replicas | 8 |
| First poll to that peak `currentReplicas` | about 358 s |
| Peak `currentReplicas` back to 1 | about 354 s |
| Successful chats / errors | 743 / 1854 |
| Estimated reply tokens | 118249 |
| Client `reached_target` (8 Ready) | True |

The eight GPUs filled at eight Ready replicas of this runtime. No other GPU Helm release was installed.
HPA `REPLICAS` is replica count, not GPU count. Reply tokens are estimated from reply length (about 4 characters per token).

Raw logs stay out of git under `e2e-results/fresh-6b/`.

## Idle `get-hpa.sh`

Before load.

```text
HPA — scaling on GPU utilization (current / target). LATENCY and TOK/S are display-only.
NAME                     HPA          GPU UTIL   LATENCY  TOK/S    MINPODS  MAXPODS  REPLICAS   AGE
hermes-vllm              40%/40%      40%        ?        ?        1        8        1          2m

Pods
NAME                     READY   STATUS      GPU UTIL   LATENCY  TOK/S    AGE
hermes-vllm-nb4nj        2/2     Running     40%        ?        ?        2m

GPUs
GPU    NODE         UTIL     NAME
GPU 3  dgx-19       0%       hermes-vllm-nb4nj

NAME                          READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/hermes-vllm   1/1     1            1           2m8s

NAME                                              REFERENCE                TARGETS   MINPODS   MAXPODS   REPLICAS   AGE
horizontalpodautoscaler.autoscaling/hermes-vllm   Deployment/hermes-vllm   40/40     1         8         1          2m8s

NAME                               READY   STATUS    RESTARTS   AGE
pod/hermes-vllm-674b689bdc-nb4nj   2/2     Running   0          2m8s
```

## Peak `get-hpa.sh`

```text
HPA — scaling on GPU utilization (current / target). LATENCY and TOK/S are display-only.
NAME                     HPA          GPU UTIL   LATENCY  TOK/S    MINPODS  MAXPODS  REPLICAS   AGE
hermes-vllm              43%/40%      43%        1684.57  196.14/s 1        8        8          17m

Pods
NAME                     READY   STATUS      GPU UTIL   LATENCY  TOK/S    AGE
hermes-vllm-77k8s        2/2     Running     0%         830      167/s    13m
hermes-vllm-fvnxx        2/2     Running     89%        788      234/s    14m
hermes-vllm-hlbgw        2/2     Running     97%        863      310/s    2m
hermes-vllm-hq9x7        2/2     Running     0%         711      175/s    3m
hermes-vllm-nb4nj        2/2     Running     0%         976      234/s    17m
hermes-vllm-sxkgj        2/2     Running     6%         ?        ?        1m
hermes-vllm-t4rjj        2/2     Running     98%        937      133/s    3m
hermes-vllm-wwgfm        2/2     Running     54%        6687     120/s    2m

GPUs
GPU    NODE         UTIL     NAME
GPU 0  dgx-19       0%       hermes-vllm-t4rjj
GPU 1  dgx-19       0%       hermes-vllm-77k8s
GPU 2  dgx-19       0%       hermes-vllm-fvnxx
GPU 3  dgx-19       0%       hermes-vllm-nb4nj
GPU 4  dgx-19       0%       hermes-vllm-wwgfm
GPU 5  dgx-19       97%      hermes-vllm-hlbgw
GPU 6  dgx-19       6%       hermes-vllm-sxkgj
GPU 7  dgx-19       0%       hermes-vllm-hq9x7

NAME                          READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/hermes-vllm   8/8     8            8           17m

NAME                                              REFERENCE                TARGETS   MINPODS   MAXPODS   REPLICAS   AGE
horizontalpodautoscaler.autoscaling/hermes-vllm   Deployment/hermes-vllm   43/40     1         8         8          17m

NAME                               READY   STATUS    RESTARTS   AGE
pod/hermes-vllm-674b689bdc-77k8s   2/2     Running   0          13m
pod/hermes-vllm-674b689bdc-fvnxx   2/2     Running   0          14m
pod/hermes-vllm-674b689bdc-hlbgw   2/2     Running   0          2m45s
pod/hermes-vllm-674b689bdc-hq9x7   2/2     Running   0          3m
pod/hermes-vllm-674b689bdc-nb4nj   2/2     Running   0          17m
pod/hermes-vllm-674b689bdc-sxkgj   2/2     Running   0          74s
pod/hermes-vllm-674b689bdc-t4rjj   2/2     Running   0          3m15s
pod/hermes-vllm-674b689bdc-wwgfm   2/2     Running   0          2m30s
```

## After scale-down `get-hpa.sh`

```text
HPA — scaling on GPU utilization (current / target). LATENCY and TOK/S are display-only.
NAME                     HPA          GPU UTIL   LATENCY  TOK/S    MINPODS  MAXPODS  REPLICAS   AGE
hermes-vllm              0%/40%       0%         0        0/s      1        8        1          22m

Pods
NAME                     READY   STATUS      GPU UTIL   LATENCY  TOK/S    AGE
hermes-vllm-77k8s        2/2     Running     0%         0        0/s      18m
hermes-vllm-nb4nj        2/2     Running     0%         0        0/s      22m

GPUs
GPU    NODE         UTIL     NAME
GPU 1  dgx-19       0%       hermes-vllm-77k8s
GPU 2  dgx-19       0%       hermes-vllm-fvnxx
GPU 3  dgx-19       0%       hermes-vllm-nb4nj

NAME                          READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/hermes-vllm   1/1     1            1           22m

NAME                                              REFERENCE                TARGETS   MINPODS   MAXPODS   REPLICAS   AGE
horizontalpodautoscaler.autoscaling/hermes-vllm   Deployment/hermes-vllm   0/40      1         8         1          22m

NAME                               READY   STATUS        RESTARTS   AGE
pod/hermes-vllm-674b689bdc-77k8s   2/2     Terminating   0          18m
pod/hermes-vllm-674b689bdc-nb4nj   2/2     Running       0          22m
```

## HPA poll

First poll at each `(currentReplicas, desiredReplicas)` pair, from idle through peak and back to 1.

| Step | `currentReplicas` | `desiredReplicas` |
| --- | --- | --- |
| 1 | 1 | 1 |
| 2 | 2 | 3 |
| 3 | 4 | 3 |
| 4 | 3 | 3 |
| 5 | 3 | 4 |
| 6 | 4 | 5 |
| 7 | 5 | 6 |
| 8 | 6 | 7 |
| 9 | 7 | 7 |
| 10 | 7 | 8 |
| 11 | 8 | 8 |
| 12 | 8 | 7 |
| 13 | 7 | 6 |
| 14 | 6 | 5 |
| 15 | 5 | 4 |
| 16 | 4 | 3 |
| 17 | 3 | 2 |
| 18 | 2 | 1 |
| 19 | 1 | 1 |

## Client table

```text
User     Sandbox      Successful chats    err  est. tokens
-------- ------------ ---------------- ------ ------------
user 0   user-0000                 115      0        17244
user 1   user-0001                 102      0        16209
user 2   user-0002                  98      0        16800
user 3   user-0003                   9    829         1318
user 4   user-0004                  17    539         2711
user 5   user-0005                  63      3         9117
user 6   user-0006                  66      0        10396
user 7   user-0007                 100      0        16516
user 8   user-0008                 131      0        21282
user 9   user-0009                  42    483         6656
-------- ------------ ---------------- ------ ------------
total                              743   1854       118249
```

## Notes

- Same hops as the other GPU-autoscaling results: `development` profile, in-sandbox `fabric-agent-ctl invoke`, GPU chart metrics-proxy Service `/v1`.
- Prometheus, DCGM, and Envoy stayed installed. Only the previous pairing's sandboxes and unused GPU Helm releases were removed.
- Exclusive vLLM. Peak Ready 8 means every GPU on `dgx-19` served this pairing.
- Some Hermes sandboxes returned `session_recovery_required` under sustained load; those rows show errors in the client table.
