#!/usr/bin/env bash
# Structure: Cell Types – Modulo 6

set -Eeuo pipefail

hr='----------------------------------------------------------------------------------'

DOCKER="/mnt/disks/deeplearning/usr/bin/docker"

echo -e "\n$hr\nFinal Space\n$hr"
df -h

if [ -d /mnt/disks/deeplearning/usr/local/sbin ]; then

  echo -e "\n$hr\nDocker images\n$hr"
  $DOCKER image ls

  echo -e "\n$hr\nNetwork images\n$hr"
  $DOCKER network inspect bridge

fi
