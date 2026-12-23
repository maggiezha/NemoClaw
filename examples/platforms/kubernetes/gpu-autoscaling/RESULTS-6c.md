<!--
  SPDX-FileCopyrightText: Copyright (c) 2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
  SPDX-License-Identifier: Apache-2.0
-->

# Deep Agents + NIM results

One GPU-utilization 6c run on 23 December 2026 on NVIDIA DGX B200 `dgx-19` (eight allocatable GPUs, `NEMOCLAW_TARGET_NODE=dgx-19`).
Previous pairing sandboxes and unused GPU Helm releases were uninstalled first, so this pairing started with a free node.

Helm release `nemoclaw-gpu-nim` only. Ten Deep Agents sandboxes in `nemoclaw-v1-gpu-autoscaling-dagent`.

[`client-deepagents.sh`](scripts/client-deepagents.sh) with `INFLIGHT=3`.
[`get-hpa.sh`](scripts/get-hpa.sh) `-n nemoclaw-gpu` polled the same window.

| | Deep Agents + NIM |
| --- | --- |
| Model | `nvidia/nemotron-3-nano` |
| GPUs per pod | 1 |
| HPA `spec.maxReplicas` | 8 |
| HPA metric | `gpu_utilization_percent`, target 40% |
| Client | `INFLIGHT=3`, 10 users |
| Peak `currentReplicas` | 8 |
| Peak Ready replicas | 8 |
| First poll to that peak `currentReplicas` | about 388 s |
| Peak `currentReplicas` back to 1 | about 348 s |
| Successful chats / errors | 1171 / 1 |
| Estimated reply tokens | 1019211 |
| Client `reached_target` (8 Ready) | True |

The eight GPUs filled at eight Ready replicas of this runtime. No other GPU Helm release was installed.
HPA `REPLICAS` is replica count, not GPU count. Reply tokens are estimated from reply length (about 4 characters per token).

Raw logs stay out of git under `e2e-results/fresh-6c/`.

## Idle `get-hpa.sh`

Before load.

```text
HPA — scaling on GPU utilization (current / target). LATENCY and TOK/S are display-only.
NAME                     HPA          GPU UTIL   LATENCY  TOK/S    MINPODS  MAXPODS  REPLICAS   AGE
deepagents-nim           23%/40%      23%        ?        ?        1        8        1          4m

Pods
NAME                     READY   STATUS      GPU UTIL   LATENCY  TOK/S    AGE
deepagents-nim-b2rr5     2/2     Running     23%        ?        ?        4m

GPUs
GPU    NODE         UTIL     NAME
GPU 3  dgx-19       0%       deepagents-nim-b2rr5

NAME                             READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/deepagents-nim   1/1     1            1           4m47s

NAME                                                 REFERENCE                   TARGETS   MINPODS   MAXPODS   REPLICAS   AGE
horizontalpodautoscaler.autoscaling/deepagents-nim   Deployment/deepagents-nim   23/40     1         8         1          4m47s

NAME                                  READY   STATUS    RESTARTS   AGE
pod/deepagents-nim-76856b686f-b2rr5   2/2     Running   0          4m47s
```

## Peak `get-hpa.sh`

```text
HPA — scaling on GPU utilization (current / target). LATENCY and TOK/S are display-only.
NAME                     HPA          GPU UTIL   LATENCY  TOK/S    MINPODS  MAXPODS  REPLICAS   AGE
deepagents-nim           37.25%/40%   37.25%     4986     2121/s   1        8        8          13m

Pods
NAME                     READY   STATUS      GPU UTIL   LATENCY  TOK/S    AGE
deepagents-nim-6xmt6     2/2     Running     0%         ?        ?        7m
deepagents-nim-8m5g8     2/2     Running     0%         ?        ?        5m
deepagents-nim-b2rr5     2/2     Running     100%       4986     2121/s   13m
deepagents-nim-d5sh7     2/2     Running     99%        ?        ?        2m
deepagents-nim-m5r56     2/2     Running     0%         ?        ?        8m
deepagents-nim-rknwn     2/2     Running     0%         ?        ?        5m
deepagents-nim-rlmx2     2/2     Running     0%         ?        ?        6m
deepagents-nim-v6v8w     2/2     Running     99%        ?        ?        3m

GPUs
GPU    NODE         UTIL     NAME
GPU 0  dgx-19       0%       deepagents-nim-6xmt6
GPU 1  dgx-19       0%       deepagents-nim-rlmx2
GPU 2  dgx-19       0%       deepagents-nim-m5r56
GPU 3  dgx-19       100%     deepagents-nim-b2rr5
GPU 4  dgx-19       0%       deepagents-nim-8m5g8
GPU 5  dgx-19       0%       deepagents-nim-d5sh7
GPU 6  dgx-19       0%       deepagents-nim-rknwn
GPU 7  dgx-19       0%       deepagents-nim-v6v8w

NAME                             READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/deepagents-nim   8/8     8            8           13m

NAME                                                 REFERENCE                   TARGETS     MINPODS   MAXPODS   REPLICAS   AGE
horizontalpodautoscaler.autoscaling/deepagents-nim   Deployment/deepagents-nim   37250m/40   1         8         8          13m

NAME                                  READY   STATUS    RESTARTS   AGE
pod/deepagents-nim-76856b686f-6xmt6   2/2     Running   0          7m58s
pod/deepagents-nim-76856b686f-8m5g8   2/2     Running   0          5m42s
pod/deepagents-nim-76856b686f-b2rr5   2/2     Running   0          13m
pod/deepagents-nim-76856b686f-d5sh7   2/2     Running   0          2m57s
pod/deepagents-nim-76856b686f-m5r56   2/2     Running   0          8m13s
pod/deepagents-nim-76856b686f-rknwn   2/2     Running   0          5m27s
pod/deepagents-nim-76856b686f-rlmx2   2/2     Running   0          6m12s
pod/deepagents-nim-76856b686f-v6v8w   2/2     Running   0          3m12s
```

## After scale-down `get-hpa.sh`

```text
HPA — scaling on GPU utilization (current / target). LATENCY and TOK/S are display-only.
NAME                     HPA          GPU UTIL   LATENCY  TOK/S    MINPODS  MAXPODS  REPLICAS   AGE
deepagents-nim           0%/40%       0%         0        0/s      1        8        1          17m

Pods
NAME                     READY   STATUS      GPU UTIL   LATENCY  TOK/S    AGE
deepagents-nim-b2rr5     2/2     Running     0%         0        0/s      17m
deepagents-nim-rlmx2     2/2     Running     0%         ?        ?        9m

GPUs
GPU    NODE         UTIL     NAME
GPU 0  dgx-19       0%       deepagents-nim-6xmt6
GPU 1  dgx-19       0%       deepagents-nim-rlmx2
GPU 3  dgx-19       0%       deepagents-nim-b2rr5

NAME                             READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/deepagents-nim   1/1     1            1           17m

NAME                                                 REFERENCE                   TARGETS   MINPODS   MAXPODS   REPLICAS   AGE
horizontalpodautoscaler.autoscaling/deepagents-nim   Deployment/deepagents-nim   0/40      1         8         1          17m

NAME                                  READY   STATUS        RESTARTS   AGE
pod/deepagents-nim-76856b686f-b2rr5   2/2     Running       0          17m
pod/deepagents-nim-76856b686f-rlmx2   2/2     Terminating   0          9m21s
```

## HPA poll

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
| 8 | 6 | 7 |
| 9 | 7 | 7 |
| 10 | 7 | 6 |
| 11 | 6 | 6 |
| 12 | 6 | 7 |
| 13 | 7 | 8 |
| 14 | 8 | 8 |
| 15 | 8 | 7 |
| 16 | 7 | 6 |
| 17 | 6 | 5 |
| 18 | 5 | 4 |
| 19 | 4 | 3 |
| 20 | 3 | 3 |
| 21 | 3 | 2 |
| 22 | 2 | 1 |
| 23 | 1 | 1 |

## Client table

```text
User     Sandbox      Successful chats    err  est. tokens
-------- ------------ ---------------- ------ ------------
user 0   user-0000                 118      0        98092
user 1   user-0001                 117      0       104748
user 2   user-0002                 118      0       102812
user 3   user-0003                 117      0       101706
user 4   user-0004                 117      0        99191
user 5   user-0005                 117      0        98531
user 6   user-0006                 117      0        96565
user 7   user-0007                 117      0       105782
user 8   user-0008                 117      0       113563
user 9   user-0009                 116      1        98221
-------- ------------ ---------------- ------ ------------
total                             1171      1      1019211
```

## Notes

- Same hops as the other GPU-autoscaling results: `development` profile, in-sandbox `fabric-agent-ctl invoke`, GPU chart metrics-proxy Service `/v1`.
- Prometheus, DCGM, and Envoy stayed installed. Only the previous pairing's sandboxes and unused GPU Helm releases were removed.
- Exclusive NIM. Peak Ready 8 means every GPU on `dgx-19` served this pairing.
- NIM used existing Secrets `nim-ngc-key` and `ngc-registry`.
