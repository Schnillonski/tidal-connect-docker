#!/bin/bash

APP=/app/ifi-tidal-release

# (tmux needs a UTF-8 locale; the two programs run without one, as they always have)
echo "Starting Speaker Application in Background (TMUX)"
/usr/bin/tmux new-session -d -s speaker_controller_application "env -u LC_CTYPE $APP/bin/speaker_controller_application"

echo "Starting TIDAL Connect.."
echo "Configuration:"
echo "  FRIENDLY_NAME: ${FRIENDLY_NAME}"
echo "  MODEL_NAME: ${MODEL_NAME}"
echo "  PLAYBACK_DEVICE: ${PLAYBACK_DEVICE}"
echo "  MQA_PASSTHROUGH: ${MQA_PASSTHROUGH}"
echo "  MQA_CODEC: ${MQA_CODEC}"
echo ""

env -u LC_CTYPE $APP/bin/tidal_connect_application \
   --tc-certificate-path "$APP/id_certificate/IfiAudio_ZenStream.dat" \
   -f "${FRIENDLY_NAME:-HiFiBerry}" \
   --codec-mpegh true \
   --codec-mqa "${MQA_CODEC:-false}" \
   --model-name "${MODEL_NAME:-HiFiBerry}" \
   --disable-app-security false \
   --disable-web-security false \
   --enable-mqa-passthrough "${MQA_PASSTHROUGH:-false}" \
   --playback-device "${PLAYBACK_DEVICE:-default}" \
   --log-level "${LOG_LEVEL:-3}" \
   --enable-websocket-log "0" &
PID=$!

# Pass "docker stop" on. Without this the program is killed after the timeout and can't sign off
# from mDNS, and its old name then collides with the next start.
trap 'kill -TERM $PID 2>/dev/null' TERM INT
wait $PID; STATUS=$?
while kill -0 $PID 2>/dev/null; do wait $PID; STATUS=$?; done

echo "TIDAL Connect Container Stopped.."
exit $STATUS
