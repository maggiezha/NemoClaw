<!--
  SPDX-FileCopyrightText: Copyright (c) 2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
  SPDX-License-Identifier: Apache-2.0
-->

# OpenClaw + Ollama results

One GPU-utilization 6a run on 23 December 2026 on NVIDIA DGX B200 `dgx-19` (eight allocatable GPUs, `NEMOCLAW_TARGET_NODE=dgx-19`).
Previous pairing sandboxes and unused GPU Helm releases were uninstalled first, so this pairing started with a free node.

Helm release `nemoclaw-gpu-ollama` only. Five OpenClaw sandboxes in `nemoclaw-v1-gpu-autoscaling-openclaw`.

[`client-openclaw.sh`](scripts/client-openclaw.sh) with `INFLIGHT=4 MAX_TOKENS=2048`.
[`get-hpa.sh`](scripts/get-hpa.sh) `-n nemoclaw-gpu` polled the same window.

| | OpenClaw + Ollama |
| --- | --- |
| Model | `llama3.2:3b` |
| GPUs per pod | 1 |
| HPA `spec.maxReplicas` | 8 |
| HPA metric | `gpu_utilization_percent`, target 40% |
| Client | `INFLIGHT=4 MAX_TOKENS=2048`, 5 users |
| Peak `currentReplicas` | 8 |
| Peak Ready replicas | 8 |
| First poll to that peak `currentReplicas` | about 586 s |
| Peak `currentReplicas` back to 1 | about 281 s |
| Successful chats / errors | 115 / 0 |
| Estimated reply tokens | 84169 |
| Client `reached_target` (8 Ready) | True |

The eight GPUs filled at eight Ready replicas of this runtime. No other GPU Helm release was installed.
HPA `REPLICAS` is replica count, not GPU count. Reply tokens are estimated from reply length (about 4 characters per token).

Raw logs stay out of git under `e2e-results/fresh-6a/`.

## Idle `get-hpa.sh`

Before load.

```text
HPA — scaling on GPU utilization (current / target). LATENCY and TOK/S are display-only.
NAME                     HPA          GPU UTIL   LATENCY  TOK/S    MINPODS  MAXPODS  REPLICAS   AGE
openclaw-ollama          0%/40%       0%         0        0/s      1        8        1          10m

Pods
NAME                     READY   STATUS      GPU UTIL   LATENCY  TOK/S    AGE
openclaw-ollama-kf82m    2/2     Running     0%         0        0/s      4d

GPUs
GPU    NODE         UTIL     NAME
GPU 2  dgx-19       0%       openclaw-ollama-kf82m

NAME                              READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/openclaw-ollama   1/1     1            1           40d

NAME                                                  REFERENCE                    TARGETS   MINPODS   MAXPODS   REPLICAS   AGE
horizontalpodautoscaler.autoscaling/openclaw-ollama   Deployment/openclaw-ollama   0/40      1         8         1          10m

NAME                                   READY   STATUS    RESTARTS      AGE
pod/openclaw-ollama-69c689df68-kf82m   2/2     Running   1 (44h ago)   4d11h
```

## Peak `get-hpa.sh`

```text
HPA — scaling on GPU utilization (current / target). LATENCY and TOK/S are display-only.
NAME                     HPA          GPU UTIL   LATENCY  TOK/S    MINPODS  MAXPODS  REPLICAS   AGE
openclaw-ollama          42.88%/40%   42.88%     3742.6   53.4/s   1        8        8          22m

Pods
NAME                     READY   STATUS      GPU UTIL   LATENCY  TOK/S    AGE
openclaw-ollama-c8l65    2/2     Running     0%         0        0/s      9m
openclaw-ollama-ctwlc    2/2     Running     87%        9178     73/s     4m
openclaw-ollama-f6q7x    2/2     Running     100%       6398     47/s     7m
openclaw-ollama-kf82m    2/2     Running     81%        3137     147/s    4d
openclaw-ollama-pfxhk    2/2     Running     0%         ?        ?        50s
openclaw-ollama-qjq6w    2/2     Running     0%         ?        ?        1m
openclaw-ollama-t8j47    2/2     Running     74%        0        0/s      7m
openclaw-ollama-z6n6r    2/2     Running     1%         ?        ?        35s

GPUs
GPU    NODE         UTIL     NAME
GPU 0  dgx-19       0%       openclaw-ollama-t8j47
GPU 1  dgx-19       82%      openclaw-ollama-f6q7x
GPU 2  dgx-19       81%      openclaw-ollama-kf82m
GPU 3  dgx-19       0%       openclaw-ollama-c8l65
GPU 4  dgx-19       0%       openclaw-ollama-qjq6w
GPU 5  dgx-19       87%      openclaw-ollama-ctwlc
GPU 6  dgx-19       0%       openclaw-ollama-pfxhk
GPU 7  dgx-19       1%       openclaw-ollama-z6n6r

NAME                              READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/openclaw-ollama   8/8     8            8           40d

NAME                                                  REFERENCE                    TARGETS     MINPODS   MAXPODS   REPLICAS   AGE
horizontalpodautoscaler.autoscaling/openclaw-ollama   Deployment/openclaw-ollama   42875m/40   1         8         8          22m

NAME                                   READY   STATUS    RESTARTS      AGE
pod/openclaw-ollama-69c689df68-c8l65   2/2     Running   0             9m22s
pod/openclaw-ollama-69c689df68-ctwlc   2/2     Running   0             4m51s
pod/openclaw-ollama-69c689df68-f6q7x   2/2     Running   0             7m7s
pod/openclaw-ollama-69c689df68-kf82m   2/2     Running   1 (44h ago)   4d11h
pod/openclaw-ollama-69c689df68-pfxhk   2/2     Running   0             50s
pod/openclaw-ollama-69c689df68-qjq6w   2/2     Running   0             80s
pod/openclaw-ollama-69c689df68-t8j47   2/2     Running   0             7m22s
pod/openclaw-ollama-69c689df68-z6n6r   2/2     Running   0             35s
```

## After scale-down `get-hpa.sh`

```text
HPA — scaling on GPU utilization (current / target). LATENCY and TOK/S are display-only.
NAME                     HPA          GPU UTIL   LATENCY  TOK/S    MINPODS  MAXPODS  REPLICAS   AGE
openclaw-ollama          0%/40%       0%         0        0/s      1        8        1          26m

Pods
NAME                     READY   STATUS      GPU UTIL   LATENCY  TOK/S    AGE
openclaw-ollama-kf82m    2/2     Running     0%         0        0/s      4d
openclaw-ollama-t8j47    2/2     Running     0%         0        0/s      11m

GPUs
GPU    NODE         UTIL     NAME
GPU 0  dgx-19       0%       openclaw-ollama-t8j47
GPU 2  dgx-19       0%       openclaw-ollama-kf82m
GPU 3  dgx-19       0%       openclaw-ollama-c8l65

NAME                              READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/openclaw-ollama   1/1     1            1           40d

NAME                                                  REFERENCE                    TARGETS   MINPODS   MAXPODS   REPLICAS   AGE
horizontalpodautoscaler.autoscaling/openclaw-ollama   Deployment/openclaw-ollama   0/40      1         8         1          26m

NAME                                   READY   STATUS        RESTARTS      AGE
pod/openclaw-ollama-69c689df68-kf82m   2/2     Running       1 (44h ago)   4d11h
pod/openclaw-ollama-69c689df68-t8j47   2/2     Terminating   0             11m
```

## HPA poll

First poll at each `(currentReplicas, desiredReplicas)` pair, from idle through peak and back to 1.

| Step | `currentReplicas` | `desiredReplicas` |
| --- | --- | --- |
| 1 | 1 | 1 |
| 2 | 2 | 2 |
| 3 | 3 | 3 |
| 4 | 4 | 4 |
| 5 | 6 | 6 |
| 6 | 6 | 5 |
| 7 | 5 | 5 |
| 8 | 5 | 6 |
| 9 | 6 | 6 |
| 10 | 6 | 7 |
| 11 | 7 | 8 |
| 12 | 8 | 8 |
| 13 | 8 | 7 |
| 14 | 7 | 6 |
| 15 | 6 | 5 |
| 16 | 5 | 4 |
| 17 | 4 | 3 |
| 18 | 3 | 2 |
| 19 | 2 | 1 |
| 20 | 1 | 1 |

## Client table

```text
User     Sandbox      Successful chats    err  est. tokens
-------- ------------ ---------------- ------ ------------
user 0   user-0000                  23      0        17607
user 1   user-0001                  24      0        18368
user 2   user-0002                  26      0        21871
user 3   user-0003                  23      0        18761
user 4   user-0004                  19      0         7562
-------- ------------ ---------------- ------ ------------
total                              115      0        84169
```

## Notes

- Same hops as the other GPU-autoscaling results: `development` profile, in-sandbox `fabric-agent-ctl invoke`, GPU chart metrics-proxy Service `/v1`.
- Prometheus, DCGM, and Envoy stayed installed. Only the previous pairing's sandboxes and unused GPU Helm releases were removed.
- Exclusive Ollama. Peak Ready 8 means every GPU on `dgx-19` served this pairing.
