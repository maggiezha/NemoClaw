<!--
  SPDX-FileCopyrightText: Copyright (c) 2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
  SPDX-License-Identifier: Apache-2.0
-->

# Mixed OpenClaw and Hermes results

One GPU-utilization 6d run on 23 December 2026 on NVIDIA DGX B200 `dgx-19` (eight allocatable GPUs, `NEMOCLAW_TARGET_NODE=dgx-19`).
Previous pairing sandboxes and unused GPU Helm releases were uninstalled first.
Helm releases `nemoclaw-gpu-ollama` and `nemoclaw-gpu-vllm` shared namespace `nemoclaw-gpu`.

README default 2 OpenClaw sandboxes and 6 Hermes sandboxes in `nemoclaw-v1-gpu-autoscaling-mixed`. `HPA_SHARED_GPU_CEILING=1` so each HPA ceiling is 8 on a shared 8-GPU node.

[`client.sh`](scripts/client.sh) `gpu_utilization` with `GPU_NAMESPACE=nemoclaw-gpu`.
[`get-hpa.sh`](scripts/get-hpa.sh) `-n nemoclaw-gpu` polled the same window.

| | OpenClaw + Ollama | Hermes + vLLM |
| --- | --- | --- |
| Model | `llama3.2:3b` | `nvidia/NVIDIA-Nemotron-3-Nano-4B-FP8` |
| GPUs per pod | 1 | 1 |
| HPA `spec.maxReplicas` | 8 | 8 |
| HPA metric | `gpu_utilization_percent`, target 40% | `gpu_utilization_percent`, target 40% |
| Client | `INFLIGHT=4 MAX_TOKENS=2048`, 2 users | `INFLIGHT=2 MAX_TOKENS=2048`, 6 users |
| Peak `currentReplicas` | 7 | 8 |
| Peak Ready replicas | 5 | 5 |
| First poll to that peak `currentReplicas` | about 336 s | about 648 s |
| Peak `currentReplicas` back to 1 | about 1449 s | about 890 s |
| Successful chats / errors | 491 / 0 | 1050 / 13200 |
| Estimated reply tokens | 182957 | 179545 |
| Client `reached_target` (8 Ready) | False | True |

The node has one pool of eight GPUs. Each runtime HPA ceiling is 8. Extra pods stay Pending when the node is full.
HPA `REPLICAS` is replica count, not GPU count. Reply tokens are estimated from reply length (about 4 characters per token).

Raw logs stay out of git under `e2e-results/fresh-6d/`.

## Idle `get-hpa.sh`

Before load.

```text
HPA — scaling on GPU utilization (current / target). LATENCY and TOK/S are display-only.
NAME                     HPA          GPU UTIL   LATENCY  TOK/S    MINPODS  MAXPODS  REPLICAS   AGE
hermes-vllm              0%/40%       0%         ?        ?        1        8        1          2m
openclaw-ollama          0%/40%       0%         ?        ?        1        8        1          3m

Pods
NAME                     READY   STATUS      GPU UTIL   LATENCY  TOK/S    AGE
hermes-vllm-7p8m5        2/2     Running     0%         ?        ?        2m
openclaw-ollama-qtwz6    2/2     Running     0%         ?        ?        3m

GPUs
GPU    NODE         UTIL     NAME
GPU 0  dgx-19       0%       hermes-vllm-7p8m5
GPU 3  dgx-19       0%       openclaw-ollama-qtwz6

NAME                              READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/hermes-vllm       1/1     1            1           2m45s
deployment.apps/openclaw-ollama   1/1     1            1           3m26s

NAME                                                  REFERENCE                    TARGETS   MINPODS   MAXPODS   REPLICAS   AGE
horizontalpodautoscaler.autoscaling/hermes-vllm       Deployment/hermes-vllm       0/40      1         8         1          2m45s
horizontalpodautoscaler.autoscaling/openclaw-ollama   Deployment/openclaw-ollama   0/40      1         8         1          3m26s

NAME                                   READY   STATUS    RESTARTS   AGE
pod/hermes-vllm-674b689bdc-7p8m5       2/2     Running   0          2m45s
pod/openclaw-ollama-69c689df68-qtwz6   2/2     Running   0          3m26s
```

## Peak `get-hpa.sh`

```text
HPA — scaling on GPU utilization (current / target). LATENCY and TOK/S are display-only.
NAME                     HPA          GPU UTIL   LATENCY  TOK/S    MINPODS  MAXPODS  REPLICAS   AGE
hermes-vllm              5.4%/40%     5.4%       10072.67 14/s     1        8        5          6m
openclaw-ollama          33%/40%      33%        3091     179/s    1        8        3          7m

Pods
NAME                     READY   STATUS      GPU UTIL   LATENCY  TOK/S    AGE
hermes-vllm-7p8m5        2/2     Running     0%         0        0/s      6m
hermes-vllm-cqqld        2/2     Running     19%        0        0/s      2m
hermes-vllm-p44k5        2/2     Running     0%         30218    42/s     2m
hermes-vllm-rrgvf        2/2     Running     8%         ?        ?        1m
hermes-vllm-sb7qv        2/2     Running     0%         ?        ?        1m
openclaw-ollama-pjbjf    2/2     Running     1%         ?        ?        39s
openclaw-ollama-qtwz6    2/2     Running     98%        3091     179/s    7m
openclaw-ollama-szbzc    2/2     Running     0%         ?        ?        24s

GPUs
GPU    NODE         UTIL     NAME
GPU 0  dgx-19       0%       hermes-vllm-7p8m5
GPU 1  dgx-19       0%       hermes-vllm-cqqld
GPU 2  dgx-19       0%       hermes-vllm-p44k5
GPU 3  dgx-19       98%      openclaw-ollama-qtwz6
GPU 4  dgx-19       1%       openclaw-ollama-pjbjf
GPU 5  dgx-19       0%       hermes-vllm-rrgvf
GPU 6  dgx-19       0%       hermes-vllm-sb7qv
GPU 7  dgx-19       0%       openclaw-ollama-szbzc

NAME                              READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/hermes-vllm       5/5     5            5           6m29s
deployment.apps/openclaw-ollama   3/3     3            3           7m10s

NAME                                                  REFERENCE                    TARGETS    MINPODS   MAXPODS   REPLICAS   AGE
horizontalpodautoscaler.autoscaling/hermes-vllm       Deployment/hermes-vllm       5400m/40   1         8         5          6m29s
horizontalpodautoscaler.autoscaling/openclaw-ollama   Deployment/openclaw-ollama   33/40      1         8         3          7m10s

NAME                                   READY   STATUS    RESTARTS   AGE
pod/hermes-vllm-674b689bdc-7p8m5       2/2     Running   0          6m29s
pod/hermes-vllm-674b689bdc-cqqld       2/2     Running   0          2m42s
pod/hermes-vllm-674b689bdc-p44k5       2/2     Running   0          2m27s
pod/hermes-vllm-674b689bdc-rrgvf       2/2     Running   0          102s
pod/hermes-vllm-674b689bdc-sb7qv       2/2     Running   0          87s
pod/openclaw-ollama-69c689df68-pjbjf   2/2     Running   0          39s
pod/openclaw-ollama-69c689df68-qtwz6   2/2     Running   0          7m10s
pod/openclaw-ollama-69c689df68-szbzc   2/2     Running   0          24s
```

## After scale-down `get-hpa.sh`

```text
HPA — scaling on GPU utilization (current / target). LATENCY and TOK/S are display-only.
NAME                     HPA          GPU UTIL   LATENCY  TOK/S    MINPODS  MAXPODS  REPLICAS   AGE
hermes-vllm              0%/40%       0%         0        0/s      1        8        1          37m
openclaw-ollama          0%/40%       0%         0        0/s      1        8        2          38m

Pods
NAME                     READY   STATUS      GPU UTIL   LATENCY  TOK/S    AGE
hermes-vllm-cqqld        2/2     Running     0%         0        0/s      34m
openclaw-ollama-pjbjf    2/2     Running     0%         0        0/s      31m
openclaw-ollama-xflm8    2/2     Running     0%         0        0/s      1m

GPUs
GPU    NODE         UTIL     NAME
GPU 1  dgx-19       0%       hermes-vllm-cqqld
GPU 3  dgx-19       0%       openclaw-ollama-xflm8
GPU 4  dgx-19       0%       openclaw-ollama-pjbjf

NAME                              READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/hermes-vllm       1/1     1            1           37m
deployment.apps/openclaw-ollama   2/2     2            2           38m

NAME                                                  REFERENCE                    TARGETS   MINPODS   MAXPODS   REPLICAS   AGE
horizontalpodautoscaler.autoscaling/hermes-vllm       Deployment/hermes-vllm       0/40      1         8         1          37m
horizontalpodautoscaler.autoscaling/openclaw-ollama   Deployment/openclaw-ollama   0/40      1         8         2          38m

NAME                                   READY   STATUS    RESTARTS   AGE
pod/hermes-vllm-674b689bdc-cqqld       2/2     Running   0          34m
pod/openclaw-ollama-69c689df68-pjbjf   2/2     Running   0          31m
pod/openclaw-ollama-69c689df68-xflm8   2/2     Running   0          109s
```

## OpenClaw HPA poll

First poll at each `(currentReplicas, desiredReplicas)` pair, from idle through peak and back to 1.

| Step | `currentReplicas` | `desiredReplicas` |
| --- | --- | --- |
| 1 | 1 | 1 |
| 2 | 1 | 2 |
| 3 | 2 | 3 |
| 4 | 3 | 3 |
| 5 | 3 | 4 |
| 6 | 4 | 5 |
| 7 | 5 | 6 |
| 8 | 6 | 6 |
| 9 | 6 | 7 |
| 10 | 7 | 7 |
| 11 | 7 | 6 |
| 12 | 6 | 5 |
| 13 | 5 | 4 |
| 14 | 4 | 3 |
| 15 | 3 | 3 |
| 16 | 3 | 4 |
| 17 | 4 | 5 |
| 18 | 5 | 6 |
| 19 | 6 | 6 |
| 20 | 6 | 7 |
| 21 | 7 | 7 |
| 22 | 7 | 6 |
| 23 | 6 | 6 |
| 24 | 6 | 7 |
| 25 | 7 | 7 |
| 26 | 7 | 6 |
| 27 | 6 | 6 |
| 28 | 6 | 5 |
| 29 | 5 | 4 |
| 30 | 4 | 3 |
| 31 | 3 | 4 |
| 32 | 4 | 4 |
| 33 | 4 | 5 |
| 34 | 5 | 5 |
| 35 | 5 | 4 |
| 36 | 4 | 3 |
| 37 | 3 | 2 |
| 38 | 2 | 2 |
| 39 | 2 | 3 |
| 40 | 3 | 4 |
| 41 | 4 | 5 |
| 42 | 5 | 5 |
| 43 | 5 | 4 |
| 44 | 4 | 3 |
| 45 | 3 | 2 |
| 46 | 2 | 2 |
| 47 | 2 | 1 |
| 48 | 1 | 1 |
| 49 | 1 | 2 |

## Hermes HPA poll

First poll at each `(currentReplicas, desiredReplicas)` pair, from idle through peak and back to 1.

| Step | `currentReplicas` | `desiredReplicas` |
| --- | --- | --- |
| 1 | 1 | 1 |
| 2 | 1 | 2 |
| 3 | 2 | 3 |
| 4 | 3 | 3 |
| 5 | 3 | 4 |
| 6 | 4 | 5 |
| 7 | 5 | 5 |
| 8 | 5 | 4 |
| 9 | 4 | 3 |
| 10 | 3 | 2 |
| 11 | 2 | 3 |
| 12 | 3 | 4 |
| 13 | 4 | 5 |
| 14 | 5 | 5 |
| 15 | 5 | 6 |
| 16 | 6 | 6 |
| 17 | 6 | 5 |
| 18 | 5 | 5 |
| 19 | 5 | 6 |
| 20 | 6 | 7 |
| 21 | 7 | 7 |
| 22 | 7 | 8 |
| 23 | 8 | 8 |
| 24 | 8 | 7 |
| 25 | 7 | 6 |
| 26 | 6 | 5 |
| 27 | 5 | 4 |
| 28 | 4 | 3 |
| 29 | 3 | 3 |
| 30 | 3 | 4 |
| 31 | 4 | 5 |
| 32 | 5 | 5 |
| 33 | 5 | 6 |
| 34 | 6 | 6 |
| 35 | 6 | 5 |
| 36 | 5 | 4 |
| 37 | 4 | 3 |
| 38 | 3 | 2 |
| 39 | 2 | 1 |
| 40 | 1 | 1 |

## OpenClaw client table

```text
User     Sandbox      Successful chats    err  est. tokens
-------- ------------ ---------------- ------ ------------
user 0   user-0000                 303      0        59446
user 1   user-0001                 188      0       123511
-------- ------------ ---------------- ------ ------------
total                              491      0       182957
```

## Hermes client table

```text
User     Sandbox      Successful chats    err  est. tokens
-------- ------------ ---------------- ------ ------------
user 2   user-0002                  35   2709         5460
user 3   user-0003                  69   2575         9466
user 4   user-0004                  40   2864         6567
user 5   user-0005                  71   2616        10742
user 6   user-0006                 189   1859        29348
user 7   user-0007                 646    577       117962
-------- ------------ ---------------- ------ ------------
total                             1050  13200       179545
```

## Notes

- Same hops as the other GPU-autoscaling results: `development` profile, in-sandbox `fabric-agent-ctl invoke`, GPU chart metrics-proxy Service `/v1`.
- Prometheus, DCGM, and Envoy stayed installed. Only the previous pairing's sandboxes and unused GPU Helm releases were removed.
- Shared 8 GPUs. Both HPAs may ask for 8 replicas; Ready pods cannot exceed the node.
- Hermes sandboxes returned `session_recovery_required` under sustained load; those rows show errors in the Hermes client table.
