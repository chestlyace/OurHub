#!/bin/bash
# GitHub runs this over SSH after each push to main, with the new image on standard input.
set -euo pipefail
cd "$(dirname "$0")"

sudo docker load
sudo docker compose up -d --no-build
sudo docker image prune -f
