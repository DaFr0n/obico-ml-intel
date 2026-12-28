#!/bin/bash
# Checks a built image before it is published. usage: test.sh IMAGE
set -euo pipefail
IMAGE="$1"; NET=ml-test; WORK="$(mktemp -d)"; chmod 755 "$WORK"
# A photo of a failed print, from an illustration in Obico's own documentation.
PHOTO=https://raw.githubusercontent.com/TheSpaghettiDetective/obico-server/3c9c9d331dce33638d64bd024de84fb7119f0a1d/docs/img/readme-failure-detected.png
trap 'docker rm -f t-ml t-web >/dev/null 2>&1 || true; docker network rm $NET >/dev/null 2>&1 || true' EXIT
ok() { echo "[PASS] $*"; }
die() { echo "[FAIL] $*"; docker logs t-ml 2>&1 | tail -60 || true; exit 1; }
curl -fsSL "$PHOTO" -o "$WORK/full.png"
# Only this part of the illustration is the photo. The model scores it about 0.45, and
# counts anything above 0.08.
docker run --rm --user 0 -v "$WORK:/w" --entrypoint python3 "$IMAGE" -c '
import cv2
assert cv2.imwrite("/w/failed.png", cv2.imread("/w/full.png")[238:394, 521:721])'

docker network create "$NET" >/dev/null
docker run -d --name t-web --network "$NET" -v "$WORK:/www:ro" python:3-alpine \
    python3 -m http.server 80 --directory /www >/dev/null
# The same command as in the README, with a token as Obico sends it. OpenVINO must be
# selected by the image itself; only the device is changed, as there is no Intel GPU here.
docker run -d --name t-ml --network "$NET" -p 3335:3335 -e ML_API_TOKEN=test \
    -e ML_API_OPENVINO_DEVICE=CPU \
    --entrypoint gunicorn "$IMAGE" --bind 0.0.0.0:3335 --workers 1 --timeout 120 wsgi >/dev/null
for _ in $(seq 40); do
    [ "$(curl -fsS http://localhost:3335/hc/ 2>/dev/null)" = ok ] && break
    sleep 3
done
[ "$(curl -fsS http://localhost:3335/hc/)" = ok ] || die "the API did not start"
ok "the API starts"
docker logs t-ml 2>&1 | grep -q "execution providers: \['OpenVINOExecutionProvider'" || die "OpenVINO is not active"
ok "OpenVINO is active"

RESULT="$(curl -fsS -H 'Authorization: Bearer test' 'http://localhost:3335/p/?img=http://t-web/failed.png')" || die "detection failed"
jq -e '.detections | length > 0' <<<"$RESULT" >/dev/null || die "nothing found in a photo of a failed print: $RESULT"
ok "finds the failure in a photo of a failed print ($(jq '.detections | length' <<<"$RESULT") detections)"
