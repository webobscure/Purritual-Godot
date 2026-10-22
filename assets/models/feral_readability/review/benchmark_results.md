# D13-B2 live measurements

Apple M4, Godot 4.7.2, Forward+, Metal, LOD0. 302 samples per case. Two seconds warmup and five seconds capture. These runs were separate from movie capture and regression tests.

Frame intervals remain display-limited near 16.7 ms despite requesting disabled VSync; they do not establish uncapped capacity. GPU timestamps return zero and are unavailable. Render CPU is setup plus viewport CPU; neither is GPU skinning time. Baseline/frozen render CPU varies with scheduling, so subtracting it does not establish marginal graphics cost.

| Resolution | Count / mesh | Mode | Frame med / p95 ms | Pose + contacts med / p95 ms | Render CPU med / p95 ms | Calls | Primitives |
|---|---|---|---:|---:|---:|---:|---:|
| 1280×720 | 0 / ash | animated | 16.695 / 17.295 | 0.000 / 0.001 | 1.587 / 1.991 | 868 | 779,274 |
| 800×600 | 0 / ash | animated | 16.642 / 17.576 | 0.000 / 0.001 | 1.841 / 2.052 | 777 | 699,774 |
| 1280×720 | 30 / ash | animated | 16.671 / 16.982 | 2.454 / 2.604 | 0.867 / 1.003 | 1460 | 2,837,934 |
| 800×600 | 30 / ash | animated | 16.675 / 16.912 | 2.494 / 2.584 | 0.851 / 0.975 | 1369 | 2,758,434 |
| 1280×720 | 30 / ash | frozen | 16.673 / 17.465 | 0.024 / 0.056 | 1.119 / 2.104 | 1460 | 2,837,934 |
| 800×600 | 30 / ash | frozen | 16.644 / 17.253 | 0.025 / 0.054 | 1.114 / 2.183 | 1369 | 2,758,434 |
| 1280×720 | 60 / ash | animated | 16.706 / 17.180 | 3.511 / 3.663 | 0.881 / 1.000 | 2000 | 4,715,784 |
| 800×600 | 60 / ash | animated | 16.661 / 16.921 | 3.532 / 3.666 | 0.865 / 0.997 | 1909 | 4,636,284 |
| 1280×720 | 60 / ash | frozen | 16.639 / 17.558 | 0.024 / 0.092 | 1.350 / 1.951 | 2000 | 4,715,784 |
| 800×600 | 60 / ash | frozen | 16.676 / 17.407 | 0.028 / 0.077 | 1.300 / 1.736 | 1909 | 4,636,284 |
| 1280×720 | 8 / ash | animated | 16.683 / 17.529 | 0.860 / 1.104 | 0.847 / 1.166 | 1028 | 1,335,654 |
| 800×600 | 8 / ash | animated | 16.651 / 17.305 | 0.900 / 1.052 | 0.792 / 1.110 | 937 | 1,256,154 |
| 1280×720 | 8 / ash | frozen | 16.676 / 17.239 | 0.009 / 0.020 | 1.393 / 1.970 | 1028 | 1,335,654 |
| 800×600 | 8 / ash | frozen | 16.666 / 17.196 | 0.011 / 0.022 | 1.919 / 2.184 | 937 | 1,256,154 |
| 1280×720 | 30 / crowd | animated | 16.674 / 17.028 | 2.437 / 2.567 | 0.872 / 1.004 | 1460 | 1,821,178 |
| 800×600 | 30 / crowd | animated | 16.666 / 16.947 | 2.502 / 2.577 | 0.877 / 1.006 | 1369 | 1,741,678 |
| 1280×720 | 60 / crowd | animated | 16.675 / 16.916 | 3.462 / 3.542 | 0.920 / 1.124 | 2000 | 2,771,578 |
| 800×600 | 60 / crowd | animated | 16.674 / 17.009 | 3.492 / 3.592 | 0.889 / 1.016 | 1909 | 2,692,078 |

Counts include the unchanged arena and shadow passes. Pose + contacts is direct wall time around the actor advance loop, including AnimationPlayer and four-foot placement. Frozen controls skip that loop internally. See the JSON files for individual samples and separate render setup/viewport counters.
