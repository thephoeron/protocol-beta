#!/bin/bash
# Run Google's conformance suite, whose runner is the program given as the
# argument, on SBCL.  Leaves its report, and the requests it made with the
# library's answers, in the directory conformance/.  Fails if a test fails that
# t/data/conformance/failures.txt doesn't list, or if the saved requests in the
# repository are out of date.
set -uo pipefail
RUNNER=$1
export SBCL=${SBCL:-sbcl}
rm -rf conformance
mkdir conformance
# Compile everything before the runner starts to wait for answers.
t/tools/conformance-testee.sh < /dev/null
RECORD=$PWD/conformance/requests.bin "$RUNNER" --enforce_recommended --maximum_edition 2024 \
  --failure_list t/data/conformance/failures.txt \
  --record_requests conformance/names.txt --output_dir conformance \
  t/tools/conformance-testee.sh > conformance/report.txt 2>&1
RESULT=$?
cat conformance/report.txt
if ! cmp conformance/requests.bin t/data/conformance/requests.bin; then
  echo "The saved requests are out of date: copy conformance/requests.bin to t/data/conformance/."
  echo "This is that file, compressed with xz, in base64:"
  xz -9e < conformance/requests.bin | base64
  RESULT=1
fi
exit $RESULT
