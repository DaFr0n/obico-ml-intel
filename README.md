# Obico ML API — Intel OpenVINO

<p align="center">
  <img src="assets/obico-ml-intel-icon.png" alt="Obico ML API icon with a camera checking a 3D print" width="160">
</p>

An unofficial community-built Intel GPU/OpenVINO image for the Obico ML API, intended for Linux x86-64 hosts with a supported Intel graphics device.

**Image:** `ghcr.io/dafr0n/obico-ml-intel:latest`

> [!IMPORTANT]
> This is an independent community build. It is not affiliated with, endorsed by, or supported by Obico. Obico names are used only to identify compatibility.

## Features

- ONNX Runtime with the OpenVINO execution provider.
- Intel GPU selected by default using `ML_API_OPENVINO_DEVICE=GPU`.
- CPU execution provider available as a fallback provider.
- ONNX model fetched during image build and verified against the upstream SHA-256 checksum.
- AMD64 / `linux/amd64` image.

The host must provide a compatible Intel kernel graphics driver and expose `/dev/dri` to the container. GPU support depends on the exact Intel GPU, host kernel and driver combination. Seeing OpenVINO in the provider list alone does not prove inference is executing on the GPU; validate device initialisation and GPU utilisation.

## Upstream source

This image builds the ML API of the current
[Obico Server](https://github.com/TheSpaghettiDetective/obico-server) release. The code is unmodified; [`Dockerfile.defaults`](Dockerfile.defaults) only adds
default settings:

- Dockerfile: `ml_api/Dockerfile.intel`
- Build context: `ml_api/`
- Exact release and commit: [`upstream.txt`](upstream.txt), and the image's
  `io.obico.release` and `io.obico.commit` labels

Every Monday the [publishing workflow](.github/workflows/publish.yml) checks for a new
release. If the ML API has changed, it builds the image, runs [`test.sh`](test.sh), and
publishes it only if the test passes. The test runs OpenVINO on the CPU, because GitHub's
runners have no Intel GPU.

## Requirements

- Linux x86-64 / AMD64.
- Intel GPU supported by the host kernel driver and installed Intel userspace runtime.
- Host device nodes under `/dev/dri` (typically including `renderD128`).
- A running Obico server container.

## unRAID / Docker setup

These instructions assume the main Obico container is named `obico` and the ML API shares its network namespace.

### Main Obico container

Set this environment variable on the main Obico container:

```text
ML_API_HOST=http://localhost:3335
```

If the main Obico container has `ML_API_TOKEN` configured, set the **same value** in the ML API container. If token authentication is not in use, leave it unset.

### Intel ML API container

| Setting | Value |
|---|---|
| Image | `ghcr.io/dafr0n/obico-ml-intel:latest` |
| Network | Share network namespace of container `obico` |
| Device | `/dev/dri:/dev/dri` |
| `ML_API_GPU_PROVIDER` | `OpenVINOExecutionProvider` |
| `ML_API_OPENVINO_DEVICE` | `GPU` |
| `ML_API_TOKEN` | Same as main Obico container, if configured |
| Command | `gunicorn --bind 0.0.0.0:3335 --workers 1 --timeout 120 wsgi` |

Because both containers share a network namespace, do not publish a separate host port for the ML API. It listens on port 3335 inside that shared namespace.

Equivalent Docker command:

```bash
docker run -d \
  --name obico-ml-intel \
  --restart unless-stopped \
  --network container:obico \
  --device /dev/dri:/dev/dri \
  -e ML_API_GPU_PROVIDER=OpenVINOExecutionProvider \
  -e ML_API_OPENVINO_DEVICE=GPU \
  -e ML_API_TOKEN='YOUR_OBICO_ML_API_TOKEN' \
  --entrypoint gunicorn \
  ghcr.io/dafr0n/obico-ml-intel:latest \
  --bind 0.0.0.0:3335 --workers 1 --timeout 120 wsgi
```

If you do not use token authentication, omit the `ML_API_TOKEN` line. Replace the placeholder with the same token configured in Obico. Never publish the token in logs, screenshots or issue reports.

**unRAID note:** `--network container:obico` is essential for this arrangement. If you recreate the main Obico container, recreate the ML API container too.

### Verify the API

Run on the unRAID terminal:

```bash
docker exec obico curl -fsS http://127.0.0.1:3335/hc/
```

Expected response:

```text
ok
```

Inspect startup logs:

```bash
docker logs --tail 200 obico-ml-intel
```

Look for these lines:

```text
----- Trying to load weights: /model_cache/ml_api/onnx/model-weights.onnx - use_gpu = True -----
ONNX Runtime execution providers: ['OpenVINOExecutionProvider', 'CPUExecutionProvider']
Succeeded!
```

If `use_gpu = True` is followed by `Failed!` and then `use_gpu = False`, the GPU could not be
used and detection is running on the CPU instead. The health check still says `ok` in that
case. Messages about missing Darknet weights are normal; this image does not include them.

## Updating

Pull the latest published image and recreate the ML API container:

```bash
docker pull ghcr.io/dafr0n/obico-ml-intel:latest
```

The `latest` tag is built when Obico releases a new ML API, or when this repository's `main` branch is updated. Each of these builds also gets a dated tag, such as `2026.12.22-20261228`, to return to later. The workflow also publishes commit-SHA tags, version tags when a `v*` Git tag is pushed, and branch-name tags for testing.

## Build and package visibility

GitHub Actions builds the AMD64 image and publishes it to GHCR, after testing it, on a weekly schedule, on pushes to any branch (`latest` only from `main`), version tags (`v*`) and manual workflow runs. It uses the repository's built-in `GITHUB_TOKEN`; no personal access token is stored here.

GitHub may create the GHCR package as private initially. If the first image is not publicly pullable, open the package settings for `obico-ml-intel` on GitHub and change package visibility to **Public**.

## Troubleshooting

- **No `/dev/dri`:** Check that the Intel graphics device is enabled and exposed by unRAID.
- **Device permission errors:** Check host device nodes and container access to the render device.
- **OpenVINO provider missing:** Check image build and container startup logs.
- **GPU initialisation fails:** Check compatibility between the Intel GPU, host kernel driver and installed Level Zero/OpenCL runtime.
- **Health check works but detection is slow:** Health is only an API response check. Check provider/device initialisation and GPU utilisation during inference.

## Upstream projects, source and attribution

| Project | Used for | Licence |
|---|---|---|
| [Obico Server](https://github.com/TheSpaghettiDetective/obico-server) by TheSpaghettiDetective | The ML API, detection model and [`Dockerfile.intel`](https://github.com/TheSpaghettiDetective/obico-server/blob/release/ml_api/Dockerfile.intel) | AGPL-3.0 |
| [OpenVINO](https://github.com/openvinotoolkit/openvino) by Intel | Runs the model on Intel GPUs | Apache-2.0 |
| [ONNX Runtime](https://github.com/microsoft/onnxruntime) by Microsoft | Loads the model | MIT |

Upstream support for Intel GPUs was contributed by
[dalgibbard](https://github.com/dalgibbard) in
[pull request #1170](https://github.com/TheSpaghettiDetective/obico-server/pull/1170).

The image is built from **unmodified** upstream source, plus the default settings in
[`Dockerfile.defaults`](Dockerfile.defaults). [`upstream.txt`](upstream.txt)
records the exact release and commit. The Obico source and this image are licensed under the AGPL-3.0; see
[LICENSE](LICENSE). Upstream copyright notices still apply. This repository's workflow,
logo and documentation are separate project materials.

**Icon:** the Obico, Intel and OpenVINO names and logos belong to their owners. They are used
here only to show what this image is for, and do not mean that the project is official or
endorsed.
