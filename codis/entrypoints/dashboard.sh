#!/bin/sh
set -e

/codis/bin/codis-dashboard --ncpu=2 --config=/codis/dashboard.toml --log=/tmp/dashboard.log
