# Reproducible MLX Benchmark Methodology

Local MLX ships a permanent, deterministic benchmark harness that exercises the production `LocalChatEngine` inference path (`ChatSession.streamDetails`, wired memory budgets, KV-cache policies, and Metal memory telemetry) without mutating user conversations or downloading unapproved models.

## Requirements

- Apple Silicon Mac with macOS and Xcode installed (`Local MLX.xcodeproj` shared scheme `Local MLX`).
- One or more MLX models already installed in Local MLX (`~/Library/Application Support/Local MLX/Models`) or cached in `~/Library/Caches/huggingface/hub`, or pointed to explicitly via `LOCAL_MLX_BENCHMARK_MODEL_DIR`.
- Close heavy competing GPU/CPU workloads (Xcode builds, video encoding, parallel model runs) before recording reference numbers.

## Commands

### 1. Run Controlled Release Benchmarks (Reference)

```sh
TEST_RUNNER_LOCAL_MLX_RUN_BENCHMARKS=1 \
  xcodebuild test \
  -project "Local MLX.xcodeproj" \
  -scheme "Local MLX" \
  -destination "platform=macOS" \
  -configuration Release \
  -only-testing:"Local MLXTests/MLXBenchmarkHarnessTests"
```

### 2. Run Controlled Debug (`-Onone`) Comparison

```sh
TEST_RUNNER_LOCAL_MLX_RUN_BENCHMARKS=1 \
TEST_RUNNER_LOCAL_MLX_BENCHMARK_FILTER=discrepancy \
  xcodebuild test \
  -project "Local MLX.xcodeproj" \
  -scheme "Local MLX" \
  -destination "platform=macOS" \
  -configuration Debug \
  -only-testing:"Local MLXTests/MLXBenchmarkHarnessTests"
```

### Optional Environment Filters

- `TEST_RUNNER_LOCAL_MLX_BENCHMARK_FILTER`: `discrepancy`, `profiles`, or `all` (default).
- `TEST_RUNNER_LOCAL_MLX_BENCHMARK_TOKENS`: target output tokens for the 5-profile suite (default `512`).
- `TEST_RUNNER_LOCAL_MLX_BENCHMARK_MODEL_DIR`: explicit local directory containing `config.json`, weights, and tokenizer files.

## Output & Sandbox Notes

Because `Local MLX` runs with macOS App Sandbox enabled, the user's installed model container (`~/Library/Containers/com.theonoel.LocalMLX/`) is protected from external CLI test runners. You can run reproducible benchmarks in either of two ways:

1. **In-App Performance Dashboard** (recommended for already-installed models): Open **Performance & Telemetry** and select **Run 5-Profile Suite**, then export JSON or CSV directly.
2. **CLI Harness**: Pass `TEST_RUNNER_LOCAL_MLX_BENCHMARK_MODEL_DIR=/path/to/model` to `xcodebuild test`. Reports are written inside the container temporary directory (`FileManager.default.temporaryDirectory`) and printed to stdout as `BENCHMARK_REPORT_PATH=...`.

Every scenario separates 1 warm-up pass from 3 measured repetitions (`temperature = 0`, `seed = 42`), reporting median/min/max decode tokens/s, independent `ContinuousClock` wall-clock decode speed, prefill throughput, TTFT (first generated vs. first visible token), Metal active/cache/peak memory, thermal state, and build configuration (`Debug -Onone` vs. `Release -O`).
