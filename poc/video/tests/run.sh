#!/bin/bash
set -eu
cd "$(dirname "$0")"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export PATH="${JAVA_HOME:-${OUT:-/private/tmp/eink-m1}/jdk/Contents/Home}/bin:$PATH"
cc -std=c11 -Wall -Wextra -Werror sampling.c -o "$work/sampling"
"$work/sampling" > "$work/flags"
read -r off minor page follow < "$work/flags"
javac --release 8 -d "$work" ../Refresh.java RefreshTest.java
java -ea -cp "$work" local.notep.video.RefreshTest "$off" "$minor" "$page" "$follow"
