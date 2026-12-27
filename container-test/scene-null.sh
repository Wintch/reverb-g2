#!/bin/bash
# scene-null.sh [seconds]: step 1b, no headset. Draws the real scene on the card into Monado's null compositor, with the
# same access as step 1. Runs inside the image from /data (see README); it reuses the functions of the image's vr.sh.
S=${1:-20}; set -- gpu; eval "$(sed '/^rc=0$/,$d' /opt/vr/vr.sh)"; rc=0
start sim XRT_COMPOSITOR_NULL=1 WMR_SLAM=0 || exit 1
say "scene for $S s"; export HELLO_XR_POSE_STATS=1; job scene "$S" "$RUN/scene.log" || { say "the scene failed:"; tail -8 "$RUN/scene.log"; rc=1; }
kill -0 "$SVC" 2>/dev/null || { say "the service died during the scene"; rc=1; }
card "$RUN/sim.log" | tee -a "$RUN/run.txt" || { say "Monado did not run on '$EXPECT_GPU'"; rc=1; }
grep -q "$EXPECT_GPU" "$RUN/scene.log" || { say "the scene did not name '$EXPECT_GPU'"; rc=1; }
grep -iE 'fps|frames' "$RUN/scene.log" | tail -2 | tee -a "$RUN/run.txt"
stop; say "finished rc=$rc, results in $RUN"; exit $rc
