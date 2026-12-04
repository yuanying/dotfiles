# Qwen4-35B-A3B on anietta

How the `llama-server` container's Qwen4-35B-A3B settings were chosen
(2026-12-04). README.md has what runs and how to go back.

## What runs

- Model: `OpenUncensored/Qwen4-35B-A3B-Uncensored`, an abliterated
  Qwen4-35B-A3B (rank-2 directional ablation; the publisher reports 1-2 of
  100 harmful prompts refused against 97-99 for the original, and MMLU kept),
  from `OpenUncensored/Qwen4-35B-A3B-Uncensored-GGUF`: the Q4_K_M (36.0 GB),
  the Q8_0 MTP head (2.0 GB) and the BF16 picture projector (0.9 GB), in
  `~/models/qwen4-35b-a3b-uncensored`. The Q8_0 (59.4 GB) is there too.
- Engine: halo-box's llama.cpp at `94ec9a3d` (the merge of its port of
  upstream's `model: qwen4`, #33626), in the worktree
  `~/src/github.com/halo-box/strix-llama.cpp-qwen4`, built in the devbox:

  ```bash
  cmake -B build-hip-rocm10 -DCMAKE_BUILD_TYPE=Release -DGGML_HIP=ON \
      -DGPU_TARGETS=gfx1151 -DGGML_HIP_GRAPHS=ON -DGGML_HIP_NO_VMM=ON \
      -DGGML_HIP_MMQ_MFMA=ON -DGGML_NATIVE=ON \
      -DCMAKE_HIP_COMPILER=/opt/rocm/lib/llvm/bin/clang++ \
      -DCMAKE_EXE_LINKER_FLAGS=-Wl,-rpath-link,/opt/rocm/llvm/lib \
      -DLLAMA_BUILD_TESTS=OFF
  cmake --build build-hip-rocm10 --target llama-server llama-bench -j 16
  ```

  An upstream llama.cpp build of `017c3a785` with the same options is in
  `~/src/github.com/ggml-org/llama.cpp-qwen4/hip-rocm10` for comparison.
  Neither the upstream nor the halo-box checkout before 2026-12-03 can load
  the model.

The MTP GGUF has its own `output.weight` and `token_embd.weight`, so it is
given as a draft model (`-md` with `--spec-type draft-mtp`). Given as a
`--shard` the load fails on a duplicated `output.weight`.

## Measurements

Each configuration ran once, through the server, on four requests with
thinking off (`seed` 1, the model card's non-thinking sampling, no prompt
cache): a Japanese essay (~600 tokens out), a Japanese advice answer (~550),
a Python CLI (900) and a 26,233-token prompt of wiki pages answered in 150
tokens. All used a 262,144 context, q8_0 KV, `-ngl 999`, `-fa on` and one
slot. Decode in tok/s, with the MTP acceptance rate in parentheses:

| Build, quant, MTP drafts, batch | Essay | Advice | Code | 26K decode | 26K prefill |
|---|---:|---:|---:|---:|---:|
| upstream Q8_0, 3 (the first setup) | 33.4 (22%) | 39.1 (32%) | 48.0 (49%) | 38.0 | 892 |
| upstream Q8_0, none | 35.9 | 35.9 | 36.0 | 32.7 | 943 |
| upstream Q8_0, 2 | 38.0 (32%) | 44.5 (47%) | 52.6 (68%) | 39.3 | 899 |
| upstream Q8_0, 1 | 40.9 (52%) | 44.8 (65%) | 50.7 (91%) | 45.5 | 900 |
| halo-box Q8_0, 2 | 35.9 (28%) | 40.4 (40%) | 52.7 (71%) | 39.7 | 1,062 |
| upstream Q4_K_M, none | 44.2 | 44.0 | 43.8 | 39.4 | 1,005 |
| upstream Q4_K_M, 2 | 41.9 (27%) | 48.8 (41%) | 60.9 (68%) | 43.4 | 947 |
| upstream Q4_K_M, 1 | 52.4 (58%) | 54.6 (68%) | 60.3 (89%) | 50.3 | 948 |
| upstream Q4_K_M, 1, `-ub 2048` | 51.1 | 54.6 | 60.2 | 49.9 | 1,104 |
| upstream Q4_K_M, 1, `-ub 4096` | 52.2 | 54.7 | 60.3 | 50.4 | 1,099 |
| halo-box Q4_K_M, 1 | 48.6 (51%) | 54.9 (71%) | 61.8 (91%) | 48.1 | 1,152 |
| **halo-box Q4_K_M, 1, `-ub 4096`** | 50.3 (51%) | 57.1 (71%) | 61.8 (91%) | 48.2 | **1,568** |

Rows without `-ub` used the default batch (2048) and ubatch (512); the
`-ub` rows set `-b 4096`. For comparison, Strata served Qwen3.8-Flash-Next at
1,244-1,380 tok/s prefill and 48-53 tok/s decode (STRATA.md).

- **One drafted token.** Japanese prose accepts few MTP drafts: with three
  the server was slower than without MTP, and one was the fastest on every
  prompt but code, where two was as fast.
- **Q4_K_M.** About 20% faster decode than Q8_0 in every configuration.
- **halo-box with a 4096 ubatch.** Each alone lifted prefill to 1,100-1,150;
  together they reached 1,568. Larger ubatches give each of the 256 experts
  more rows per matrix multiplication. Decode is the same as upstream's
  within the spread of single runs.

## Not measured

- The quality cost of Q4_K_M against Q8_0 (KLD or a side-by-side), and
  whether halo-box's output matches upstream's.
- Prompts beyond 26K tokens, two concurrent requests, pictures, tool calls.
- Repeated runs: the table is one run each, partly while builds and
  downloads ran on the host, so differences of a few percent are noise.
