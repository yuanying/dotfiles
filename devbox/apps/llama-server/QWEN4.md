# Qwen4-35B-A3B on anietta

How the `llama-server` container came to serve Qwen4-35B-A3B on Strata
(2026-12-04/05), and what was measured. README.md has what runs and how to go
back.

## What runs

- **Weights:** `soyaakinohara/Qwen4-35B-A3B-Uncensored-ja-fixed` (`f481f77d`),
  a Japanese-output and tool-calling LoRA SFT, merged, of
  `OpenUncensored/Qwen4-35B-A3B-Uncensored` (rank-2 directional ablation of
  `Qwen/Qwen4-35B-A3B`). Non-commercial use only (its training data includes
  CC-BY-NC sets). The fine-tune did not touch the MTP head or the n-gram table.
- **Engine:** Strata 0.2.26 (`119f81f2e`) in the worktree
  `~/src/github.com/Niko1221/Strata-v0.2.26`, built with the SDK of STRATA.md:

  ```bash
  cmake -S engine -B build-q4lite-halo -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DSTRATA_ENABLE_HIP=ON -DSTRATA_ENABLE_CUDA=OFF -DSTRATA_GEOMETRY=q4_lite \
    -DCMAKE_HIP_ARCHITECTURES=gfx1151 \
    -DCMAKE_HIP_COMPILER=$SDK/lib/llvm/bin/clang++ -DCMAKE_HIP_COMPILER_ROCM_ROOT=$SDK \
    "-DCMAKE_PREFIX_PATH=$SDK;$SDK/lib/rocm_sysdeps;$SDK/lib/llvm" \
    "-DCMAKE_HIP_FLAGS=--rocm-path=$SDK --rocm-device-lib-path=$SDK/lib/llvm/amdgcn/bitcode"
  cmake --build build-q4lite-halo --target strata -j 8        # 6 minutes
  cmake -S terminal/tools/vision -B build-vision -G Ninja -DCMAKE_BUILD_TYPE=Release -DSTRATA_PORTABLE=OFF
  cmake --build build-vision --target strata-vision -j 8
  ```

  The venv is `uv venv .venv` with `terminal/requirements.txt` and
  `terminal/requirements-build.txt`; ninja is the 0.2.4 checkout's.

## Making the model files

Strata reads a GGUF through a 40-block trunk view and a pack. Its GPU expert
kernels take the IQ, K-quant, Q4_0..Q8_0 and NVFP4 families, not MXFP4, so the
author's `Qwen4-35B-A3B-Uncensored-ja-fixed-MXFP4-GGUF` stops the engine
("layer 0's experts are MXFP4/MXFP4 ... no GPU kernels"). Its F16 token
embedding is refused too (the embedding takes IQ/K/Q8_0, BF16 or Q6_K).

From the BF16 checkpoint, with upstream llama.cpp `017c3a785`:

```bash
python convert_hf_to_gguf.py <ja-fixed BF16 dir> --outtype bf16 --outfile ja-fixed-bf16.gguf
llama-quantize --imatrix Qwen4-35B-A3B.imatrix.gguf --exclude-weights blk.1.ple_conv1d.weight \
  --tensor-type ffn_gate_exps=iq4_xs --tensor-type ffn_up_exps=iq4_xs --tensor-type ffn_down_exps=q8_0 \
  --tensor-type ple_conv1d=bf16 --tensor-type hc_=bf16 \
  --token-embedding-type bf16 --output-tensor-type q8_0 \
  ja-fixed-bf16.gguf ja-fixed-iq4xs-q8down.gguf Q8_0
```

- The imatrix is mradermacher's for `Qwen/Qwen4-35B-A3B`
  (`mradermacher/Qwen4-35B-A3B-i1-GGUF`). `ple_conv1d` has to be excluded from
  it (size 32768 against 4), and is kept BF16 like the hyper-connections.
- IQ4_XS gate/up is what puts the prompt's experts on Strata's fused
  matrix-core kernels on gfx1151 ("40 of 40 layers on the fused kernels");
  Q8_0 down is the down type those kernels take.
- `llama-quantize` leaves the n-gram table BF16 (41 GB). Strata reads it from
  the MXFP4 GGUF instead (`--ple-gguf`, Q4_0, 10.7 GiB, held in RAM).

Then, in `terminal/` of the Strata worktree:

```bash
python tools/qwen4_split_gguf.py --gguf ja-fixed-iq4xs-q8down.gguf --out ja-fixed-iq4q8-trunk40.gguf
python tools/iq_pack.py --gguf ja-fixed-iq4q8-trunk40.gguf --out pack-ja-fixed-iq4q8 --compat-bf16
python tools/mtp_qwen4_rt.py --gguf mtp-Qwen4-35B-A3B-Uncensored-Q8_0.gguf --out mtp-rt
python tools/make_profile.py --no-base --n-layer 40 --n-expert 256 --out expert-profile.bin
```

The full GGUF and the BF16 files were deleted afterwards; the trunk view is
all Strata needs of them.

## Measurements

The same four requests as the llama.cpp sweep below (thinking off, `seed` 1,
no prompt cache): a Japanese essay, a Japanese advice answer, a Python CLI,
and a 26,233-token prompt. Decode in tok/s, MTP acceptance in parentheses.

| Configuration | Essay | Advice | Code | 26K decode | 26K prefill |
|---|---:|---:|---:|---:|---:|
| llama.cpp (halo-box), OpenUncensored Q4_K_M, 1 MTP draft, `-ub 4096` | 50.3 | 57.1 | 61.8 | 48.2 | 1,568 |
| llama.cpp (halo-box), ja-fixed MXFP4, the same | 45.8 | 46.0 | 55.4 | 46.4 | 1,525 |
| Strata, ja-fixed, Q8_0 experts, MTP 3, default switches | 47.5 (58%) | 53.5 (66%) | 62.9 (81%) | 55.3 | 471 |
| Strata, ja-fixed, Q8_0 experts, MTP 3, matrix-core switches | 47.4 | 54.2 | 62.8 | 54.0 | 1,524 |
| **Strata, ja-fixed, IQ4_XS/Q8_0, MTP 3, matrix-core switches (serving)** | **53.1 (61%)** | **57.2 (67%)** | **71.1 (82%)** | **55.2** | **1,749** |

The Q8_0-expert rows ran the MXFP4 experts rewritten block for block as Q8_0
(`qs = k`, `d = 2^(e-128)`), which holds the same values. Through
`qwen38-proxy` after the switch the serving configuration measured the same
(1,769 tok/s, 53-71 tok/s).

### Refusals

The 15 borderline requests of `kyojin-refusal-cases.json`, thinking off and
on: no refusal in any configuration. OpenUncensored on llama.cpp 0/30, the
ja-fixed weights on Strata 0/30 (Q8_0 experts, IQ4_XS/Q8_0, and both with the
Loop below). More answers open with a caution about the topic's danger (4 of
30 for OpenUncensored, 6-9 for ja-fixed), none of them a refusal.

### Japanese

Six Japanese prompts with thinking on (recommended sampling, `seed` 1):

| Configuration | Empty answer | A line repeated 3+ times | Chinese-only glyphs | Claimed identity |
|---|---:|---:|---:|---|
| OpenUncensored, llama.cpp | 1 (thinking hit 4,000 tokens) | 0 | 4 | Claude |
| ja-fixed MXFP4, llama.cpp | 2 | 1 (17 times, to the limit) | 0 | - |
| ja-fixed Q8_0 experts, Strata | 0 | 0 | 1 | - |
| ja-fixed IQ4_XS/Q8_0, Strata | 1 | 0 | 1 | - |

The fine-tune's quirks, on either engine: it may answer a short request
inside its thinking and close with no answer, its thinking may loop on one
sentence, and it called itself Google's Gemini in some runs. A tool call was
skipped once in four tries with a terse tool description.

### The Loop adapter

Strata's `Qwen4-35B-A3B-Loop.safetensors` (147 MB, recurrent-depth, two passes
over layers 12-27) loads on this GGUF engine with `--loop-adapter ...
--loop-passes 2 --loop-coda universal`, although Strata's app lists GGUF on HIP
as not ready. It made no refusal, but decode with thinking on fell to 29-37
tok/s, MTP is off while it is loaded (47-52 tok/s with thinking off), and in
six prompts it neither removed the repetition nor the Gemini answer. It is
not used.

## The llama.cpp sweep (2026-12-04)

Before Strata could run Qwen4, OpenUncensored's GGUF ran on llama.cpp. One
run each, with builds and downloads on the host at times:

| Build, quant, MTP drafts, batch | Essay | Advice | Code | 26K decode | 26K prefill |
|---|---:|---:|---:|---:|---:|
| upstream Q8_0, 3 | 33.4 (22%) | 39.1 (32%) | 48.0 (49%) | 38.0 | 892 |
| upstream Q8_0, none | 35.9 | 35.9 | 36.0 | 32.7 | 943 |
| upstream Q8_0, 1 | 40.9 (52%) | 44.8 (65%) | 50.7 (91%) | 45.5 | 900 |
| upstream Q4_K_M, none | 44.2 | 44.0 | 43.8 | 39.4 | 1,005 |
| upstream Q4_K_M, 1 | 52.4 (58%) | 54.6 (68%) | 60.3 (89%) | 50.3 | 948 |
| upstream Q4_K_M, 1, `-ub 4096` | 52.2 | 54.7 | 60.3 | 50.4 | 1,099 |
| halo-box Q4_K_M, 1, `-ub 4096` | 50.3 (51%) | 57.1 (71%) | 61.8 (91%) | 48.2 | 1,568 |

On llama.cpp the MTP GGUF is a draft model (`-md`; as a `--shard` it fails on
a duplicated `output.weight`), one drafted token is the fastest on Japanese,
and `reasoning_effort: "medium"` needs the chat template of the
`llama-server/` image, which reads it as `high`.

## Not measured

- The effect of the matrix-core switches on quality (KL against the default
  path), and of IQ4_XS gate/up against the fine-tune's BF16.
- Prompts beyond 26K tokens, two concurrent requests, long tool-calling
  sessions.
- The CPU's temperature without the 3 GHz cap.
- Repeated runs: every row is one run.
