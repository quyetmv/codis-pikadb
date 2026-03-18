#!/bin/sh
set -e

/codis/bin/codis-proxy --ncpu=2 --config=/codis/proxy.toml --log=/tmp/proxy.log
