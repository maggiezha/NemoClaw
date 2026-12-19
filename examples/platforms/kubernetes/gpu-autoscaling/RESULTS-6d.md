<!--
  SPDX-FileCopyrightText: Copyright (c) 2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
  SPDX-License-Identifier: Apache-2.0
-->

# Mixed OpenClaw and Hermes results

One GPU-utilization 6d run on 18 December 2026 on NVIDIA DGX B200 `dgx-19` (eight allocatable GPUs, `NEMOCLAW_TARGET_NODE=dgx-19`).
Helm releases `nemoclaw-gpu-ollama` and `nemoclaw-gpu-vllm` already shared namespace `nemoclaw-gpu`.
The live mixed apply in `nemoclaw-v1-gpu-autoscaling-mixed` had three OpenClaw sandboxes (`user-0000` through `user-0002`) and three Hermes sandboxes (`user-0003` through `user-0005`), so the client used `OPENCLAW_USERS=3 HERMES_USERS=3` instead of the README default 2+6.

vLLM served `nvidia/NVIDIA-Nemotron-3-Nano-4B-FP8` with `GPU_PER_POD=1` and `--tensor-parallel-size 1`.
Ollama stayed on `llama3.2:3b` with one GPU per pod.
Each HorizontalPodAutoscaler `spec.maxReplicas` was 8 (one GPU per replica, so a 1 to 8 GPU ceiling per runtime).
The node still has one pool of eight GPUs. Pods above the free count stayed Pending.

[`client.sh`](scripts/client.sh) `gpu_utilization` with `GPU_NAMESPACE=nemoclaw-gpu`, `SWITCH_HPA_METRIC=0`, and `DURATION_SEC=720`.
OpenClaw used `INFLIGHT=4 MAX_TOKENS=2048`. Hermes used `INFLIGHT=2 MAX_TOKENS=2048`.
[`get-hpa.sh`](scripts/get-hpa.sh) `-n nemoclaw-gpu` polled the same window.

| | OpenClaw + Ollama | Hermes + vLLM |
| --- | --- | --- |
| Model | `llama3.2:3b` | `nvidia/NVIDIA-Nemotron-3-Nano-4B-FP8` |
| GPUs per pod | 1 | 1 |
| HPA `spec.maxReplicas` | 8 | 8 |
| HPA metric | `gpu_utilization_percent`, target 40% | `gpu_utilization_percent`, target 40% |
| Client | `INFLIGHT=4 MAX_TOKENS=2048`, 3 users | `INFLIGHT=2 MAX_TOKENS=2048`, 3 users |
| Peak `currentReplicas` | 6 | 8 |
| Peak Ready replicas | 3 | 5 |
| First poll to that peak `currentReplicas` | about 331 s | about 379 s |
| Peak `currentReplicas` back to 1 | about 75 s | about 105 s |
| Successful chats / errors | 266 / 0 | 621 / 0 |
| Estimated reply tokens | 243,484 | 152,755 |
| Client `reached_target` (8 Ready) | false | true (`currentReplicas` reached 8; 3 of those pods were Pending) |

The eight GPUs filled at five Ready Hermes pods plus three Ready Ollama pods.
HPA still asked for more replicas (Hermes `currentReplicas` 8, Ollama 6), and the extra pods stayed Pending.
OpenClaw therefore did not keep eight Ready replicas. Hermes reported `reached_target` because HPA `currentReplicas` reached 8.
Both clients reported `scale_down_ok` after load stopped.
Times come from each client's HPA poll CSV (`hpa_3users.csv`) and are approximate.
HPA `REPLICAS` is replica count, not GPU count. Reply tokens are estimated from reply length (about 4 characters per token).

Raw logs (`client.log`, `hpa-watch.log`, `hpa-idle.txt`, `hpa-peak.txt`, per-user summaries) are under `e2e-results/mixed-6d/` and stay out of git.

## Idle `get-hpa.sh`

UTC 23:46:25, before load.

```text
NAME                     HPA          GPU UTIL   LATENCY  TOK/S    MINPODS  MAXPODS  REPLICAS   AGE
hermes-vllm              0%/40%       0%         0        0/s      1        8        1          6m
openclaw-ollama          0%/40%       0%         0        ?        1        8        1          40m

Pods
NAME                     READY   STATUS      GPU UTIL   LATENCY  TOK/S    AGE
hermes-vllm-klbvb        2/2     Running     0%         0        0/s      6m
openclaw-ollama-g86bn    2/2     Running     0%         0        ?        40m

GPUs
GPU    NODE         UTIL     NAME
GPU 0  dgx-19       0%       openclaw-ollama-g86bn
GPU 1  dgx-19       0%       hermes-vllm-klbvb
```

## Peak `get-hpa.sh`

UTC 23:52:57. Hermes `currentReplicas` 8 (five Ready, three Pending). Ollama `currentReplicas` 6 (three Ready, three Pending). Eight GPUs assigned.

```text
NAME                     HPA          GPU UTIL   LATENCY  TOK/S    MINPODS  MAXPODS  REPLICAS   AGE
hermes-vllm              77%/40%      77%        1431.6   143.6/s  1        8        8          12m
openclaw-ollama          79.67%/40%   80.67%     5576.67  ?        1        8        6          47m

Pods
NAME                     READY   STATUS      GPU UTIL   LATENCY  TOK/S    AGE
hermes-vllm-6wn4q        ?       Pending     <unknown>  ?        ?        33s
hermes-vllm-clrbc        ?       Pending     <unknown>  ?        ?        18s
hermes-vllm-fjgs9        2/2     Running     90%        1631     281/s    3m
hermes-vllm-klbvb        2/2     Running     98%        1135     79/s     12m
hermes-vllm-sgk8p        2/2     Running     98%        1472     132/s    5m
hermes-vllm-vpvdq        2/2     Running     99%        1168     143/s    5m
hermes-vllm-wbdwk        ?       Pending     <unknown>  ?        ?        49s
hermes-vllm-wph5h        2/2     Running     0%         1752     83/s     4m
openclaw-ollama-2fcdq    2/2     Running     79%        8019     ?        3m
openclaw-ollama-g86bn    2/2     Running     80%        4466     ?        47m
openclaw-ollama-p5kzv    ?       Pending     <unknown>  ?        ?        1m
openclaw-ollama-qzwnf    2/2     Running     83%        4245     ?        5m
openclaw-ollama-tqvd2    ?       Pending     <unknown>  ?        ?        3m
openclaw-ollama-wwwbl    ?       Pending     <unknown>  ?        ?        1m

GPUs
GPU    NODE         UTIL     NAME
GPU 0  dgx-19       0%       openclaw-ollama-g86bn
GPU 1  dgx-19       0%       hermes-vllm-klbvb
GPU 2  dgx-19       0%       hermes-vllm-sgk8p
GPU 3  dgx-19       0%       hermes-vllm-vpvdq
GPU 4  dgx-19       0%       openclaw-ollama-2fcdq
GPU 5  dgx-19       83%      openclaw-ollama-qzwnf
GPU 6  dgx-19       78%      hermes-vllm-fjgs9
GPU 7  dgx-19       0%       hermes-vllm-wph5h
```

DCGM GPU UTIL on this poll lagged some Running pods. The HPA `GPU UTIL` column is the scale signal.

## Hermes HPA poll

UTC timestamps from `e2e-results/mixed-6d/hermes/hpa_3users.csv`. Rows are the first poll at each `(currentReplicas, desiredReplicas)` pair.

| Time (UTC) | `currentReplicas` | `desiredReplicas` |
| --- | --- | --- |
| 23:46:37 | 1 | 1 |
| 23:47:10 | 1 | 2 |
| 23:47:25 | 2 | 3 |
| 23:47:41 | 3 | 3 |
| 23:48:09 | 3 | 4 |
| 23:48:25 | 4 | 4 |
| 23:49:11 | 4 | 5 |
| 23:49:24 | 5 | 5 |
| 23:52:10 | 5 | 6 |
| 23:52:25 | 6 | 7 |
| 23:52:41 | 7 | 8 |
| 23:52:56 | 8 | 8 |
| 00:00:14 | 8 | 7 |
| 00:00:29 | 7 | 6 |
| 00:00:44 | 6 | 5 |
| 00:00:59 | 5 | 4 |
| 00:01:14 | 4 | 3 |
| 00:01:29 | 3 | 2 |
| 00:01:44 | 2 | 1 |
| 00:01:59 | 1 | 1 |

## OpenClaw HPA poll

UTC timestamps from `e2e-results/mixed-6d/openclaw/hpa_3users.csv`.

| Time (UTC) | `currentReplicas` | `desiredReplicas` |
| --- | --- | --- |
| 23:46:35 | 1 | 1 |
| 23:47:34 | 1 | 2 |
| 23:47:49 | 2 | 2 |
| 23:49:35 | 2 | 3 |
| 23:49:51 | 3 | 4 |
| 23:50:04 | 4 | 4 |
| 23:51:35 | 4 | 5 |
| 23:51:50 | 5 | 6 |
| 23:52:05 | 6 | 6 |
| 23:57:22 | 6 | 5 |
| 23:57:36 | 5 | 5 |
| 23:58:07 | 5 | 6 |
| 23:58:23 | 6 | 6 |
| 00:00:30 | 6 | 5 |
| 00:00:45 | 5 | 4 |
| 00:01:00 | 4 | 3 |
| 00:01:15 | 3 | 2 |
| 00:01:30 | 2 | 1 |
| 00:01:45 | 1 | 1 |

## Client tables

OpenClaw (`client.sh` lines prefixed `[openclaw]`):

```text
User     Sandbox      Successful chats    err  est. tokens
-------- ------------ ---------------- ------ ------------
user 0   sandbox 0                  99      0        75538
user 1   sandbox 1                  79      0        93634
user 2   sandbox 2                  88      0        74312
-------- ------------ ---------------- ------ ------------
total                              266      0       243484
```

Hermes (`[hermes]`):

```text
User     Sandbox      Successful chats    err  est. tokens
-------- ------------ ---------------- ------ ------------
user 3   sandbox 3                 179      0        47231
user 4   sandbox 4                 217      0        48651
user 5   sandbox 5                 225      0        56873
-------- ------------ ---------------- ------ ------------
total                              621      0       152755
```

## Notes

- Same hops as [`RESULTS-6b.md`](RESULTS-6b.md): `development` profile, in-sandbox `fabric-agent-ctl invoke`, GPU chart metrics-proxy Service `/v1`.
- The client skipped rewriting OpenClaw `openclaw.json` when `tools.deny` was already `["*"]`, so the Gateway token stayed valid.
- Hermes `model.default` was `nvidia/NVIDIA-Nemotron-3-Nano-4B-FP8`.
- Section 7 Super and Ultra overlays (2 or 4 GPUs per replica) are in [`RESULTS-7.md`](RESULTS-7.md). This 6d run used the 1-GPU Nano chart, not those overlays.
