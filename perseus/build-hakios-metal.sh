#!/bin/bash
set -euo pipefail
export IOS_REPO=/opt/mix/src
export XNUDEPS=/opt/mix/xnu-12377-hakios-deps
export THEOS=/opt/mix/sdks
export DARWIN_SDK=/opt/mix/sdks/iPhoneOS16.5.sdk
export SDKROOT=/opt/mix/sdks/MacOSX15.5.sdk
export OBJ=/opt/mix/ios27/obj
bash /opt/mix/src/darwin/userland/metal.sh
