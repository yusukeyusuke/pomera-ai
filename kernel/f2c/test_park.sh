#!/bin/bash
set -eu
cd "$(dirname "$0")"
root=$PWD/../../.kernel-build
export PATH=$root/tools/usr/bin:$PATH
export LD_LIBRARY_PATH=$root/armtest/usr/lib/x86_64-linux-gnu:$root/tools/usr/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
export PYTHONPATH=$root/armtest/usr/lib/python3/dist-packages${PYTHONPATH:+:$PYTHONPATH}
python3 test_park.py
