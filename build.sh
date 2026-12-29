#!/bin/sh
# Build QQ-Tuning-<version>.zip from module.prop + service.sh
set -e
cd "$(dirname "$0")"
version=$(grep '^version=' module.prop | cut -d= -f2)
zip -q -X "QQ-Tuning-${version}.zip" module.prop service.sh
echo "QQ-Tuning-${version}.zip"
