#!/bin/bash
# Tests for the scripts. docker, systemctl, amixer and avahi-browse are replaced by the stand-ins in
# tests/bin, and everything happens in a copy of the repository, so nothing on this machine is touched.
here=$(dirname "$(readlink -f "$0")")
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
export PATH="$here/bin:$PATH" FAKE="$work/fake"
failed=0

setup() {  # a fresh copy, as it is after an installation
  rm -rf "$work/repo" "$FAKE"; mkdir -p "$FAKE"
  cp -r "$here/.." "$work/repo"; cd "$work/repo" || exit 1
  printf 'FRIENDLY_NAME=Wohn Zimmer\nMODEL_NAME=x\nPLAYBACK_DEVICE=old\n' > Docker/.env
}
check() {  # check WHAT EXPECTED ACTUAL
  if [ "$2" == "$3" ]; then echo "ok    $1"; else
    echo "FAIL  $1"; echo "      expected: $2"; echo "      got:      $3"; failed=1; fi
}
yaml() { python3 -c 'import sys, yaml; print(eval("yaml.safe_load(open(sys.argv[1]))" + sys.argv[2]))' "$@"; }

# -- templates
setup; . ./lib.sh
DOCKER_IMAGE='me/tidal:1' render_template templates/docker-compose.yml.tpl DOCKER_IMAGE > out.yml
check "restart: \"no\" stays a string" "no" "$(yaml out.yml '["services"]["tidal-connect"]["restart"]')"
check "image name is filled in" "me/tidal:1" "$(yaml out.yml '["services"]["tidal-connect"]["image"]')"
for t in tidal tidal-volume-bridge tidal-watchdog; do
  COMPOSE="/usr/bin/docker compose" render_template templates/$t.service.tpl PWD COMPOSE > $t.service
  check "$t.service: nothing left to fill in" "" "$(grep -F '${' $t.service)"
  check "$t.service: quotes are kept" "$(grep -c "['\"]" templates/$t.service.tpl)" "$(grep -c "['\"]" $t.service)"
done
check "tidal.service starts Compose" "ExecStart=/usr/bin/docker compose up -d" "$(grep ^ExecStart= tidal.service)"

# -- settings
name='Büro & "Bad" / 50% \1 $HOME'
set_config Docker/.env FRIENDLY_NAME "$name"
check "any name can be saved" "$name" "$(get_config Docker/.env FRIENDLY_NAME)"
check "other settings stay" "old" "$(get_config Docker/.env PLAYBACK_DEVICE)"
(cd / && echo 0 | "$work/repo/select-playback-device") > /dev/null 2>&1
check "select-playback-device saves the device" "PLAYBACK_DEVICE=HiFiBerry DAC: a/b & c (hw:1,0)" \
  "$(grep ^PLAYBACK Docker/.env | cat -v)"
printf '7\n1\n' | ./select-playback-device > /dev/null 2>&1
check "a wrong number is asked again" "default" "$(get_config Docker/.env PLAYBACK_DEVICE)"

# -- installer
fn=$(sed -n '/^select_playback_device()/,/^}/p' install_hifiberry.sh)
timeout 5 bash -c "log() { :; }; $fn; select_playback_device" < /dev/null > /dev/null 2>&1
check "installer without a terminal ends with an error" "1" "$?"
if [ "$(id -u)" -ne 0 ]; then
  : > "$FAKE/log"
  ./install_hifiberry.sh > out 2>&1; check "installer wants root" "1" "$?"
  check "... before changing anything" "" "$(cat "$FAKE/log" 2>/dev/null)"
fi


printf '#!/bin/bash\necho 0\n' > "$work/id"; chmod +x "$work/id"; mkdir "$work/units"  # "root", but only here
install() { PATH="$work:$PATH" UNIT_DIR="$work/units" ./install_hifiberry.sh -b "$work/none/tidal" "$@"; }
rm Docker/.env; echo 0 | HOSTNAME=pi install > out 2>&1; check "first installation" "0" "$?"
check "... asks for the device" "HiFiBerry DAC: a/b & c (hw:1,0)" "$(get_config Docker/.env PLAYBACK_DEVICE)"
check "... takes the host's name" "pi" "$(get_config Docker/.env FRIENDLY_NAME)"
check "... writes the services" "3" "$(ls "$work/units" | wc -l)"
check "... starts them" "3" "$(grep -c '^systemctl start tidal' "$FAKE/log")"
set_config Docker/.env FRIENDLY_NAME "Wohn Zimmer"; set_config Docker/.env ALSA_MIXER PCM
install -t true < /dev/null > out 2>&1; check "installing again doesn't ask" "0" "$?"
check "... keeps the name" "Wohn Zimmer" "$(get_config Docker/.env FRIENDLY_NAME)"
check "... keeps other lines" "PCM" "$(get_config Docker/.env ALSA_MIXER)"
check "... changes what is asked for" "true" "$(get_config Docker/.env MQA_PASSTHROUGH)"

# -- waiting for the old mDNS name to go
setup
sed -i 's/sleep [0-9]\+/sleep 0/' wait-for-mdns-clear.sh
echo '=;eth0;IPv4;Wohn\032Zimmer;_tidalconnect._tcp;local' > "$FAKE/mdns"
out=$(cd Docker && ../wait-for-mdns-clear.sh "" 2 1 2>&1)  # tidal.service runs in Docker/
check "name with a space is recognised" "2" "$(grep -c 'still registered' <<<"$out")"
echo '=;eth0;IPv4;K\195\188che\0321\.0;_tidalconnect._tcp;local' > "$FAKE/mdns"
check "umlaut and dot too" "2" "$(./wait-for-mdns-clear.sh "Küche 1.0" 2 1 2>&1 | grep -c 'still registered')"
check "another device doesn't count" "0" "$(./wait-for-mdns-clear.sh "Küche" 2 1 2>&1 | grep -c 'still registered')"
touch "$FAKE/collision"
out=$(./wait-for-mdns-clear.sh "Küche" 2 1 2>&1)
check "after a collision Avahi is restarted" "1" "$(grep -c 'restarted successfully' <<<"$out")"
rm "$FAKE/collision"

# -- watchdog
. /dev/stdin <<<"$(sed -n '/^get_container_status()/,/^}/p; /^check_for_errors()/,/^}/p' tidal-watchdog.sh)"
CHECK_INTERVAL=30; touch "$FAKE/running"
errors() { printf '%s\n' "$@" > "$FAKE/logs"; check_for_errors; }
check "normal end of a connection" "ok" "$(errors '[asio.misc:2] handle_read_frame error: End of file')"
check "real error next to it" "connection_lost" \
  "$(errors 'handle_read_frame error: asio.misc:2 (End of file)' 'handle_read_frame error: Connection reset by peer')"
check "expired token" "token_expired" "$(errors 'x invalid_grant y')"
rm "$FAKE/running"; check "stopped container" "container_down" "$(errors '')"

# -- volume
fn=$(sed -n '/^find_card()/,/^}/p; /^find_mixer()/,/^}/p; /^json_escape()/,/^}/p' volume-bridge.sh)
CONFIG_FILE=Docker/.env; . /dev/stdin <<<"$fn"
set_config Docker/.env PLAYBACK_DEVICE "HiFiBerry DAC: x (hw:1,0)"; check "card of the device" "1" "$(find_card)"
set_config Docker/.env PLAYBACK_DEVICE "default"; check "card of the default device" "0" "$(find_card)"
check "HiFiBerry DAC" "Digital" "$(find_mixer 0)"
check "USB DAC with its own name" "DragonFly" "$(find_mixer 1)"
check "digital output without a volume" "" "$(find_mixer 2)"
text='AC\DC "Live"'$'\t''é'
check "titles are valid JSON" 'AC\DC "Live"é' "$(python3 -c 'import json, sys; print(json.loads(sys.argv[1]))' "\"$(json_escape "$text")\"")"

# -- container start and stop
sed "s#^APP=.*#APP=$work/app#; s#/usr/bin/tmux#true#" Docker/entrypoint.sh > entry.sh
mkdir -p "$work/app/bin"; cat > "$work/app/bin/tidal_connect_application" <<'P'
#!/bin/bash
printf '%s\n' "$@" > "$FAKE/args"; trap 'echo signed off > "$FAKE/bye"; exit 0' TERM
while :; do sleep 0.1; done
P
chmod +x "$work/app/bin/tidal_connect_application"
FRIENDLY_NAME="Wohn Zimmer" bash entry.sh > /dev/null & pid=$!
for _ in $(seq 50); do [ -s "$FAKE/args" ] && break; sleep 0.1; done; sleep 0.3
check "name with a space is one argument" "Wohn Zimmer" "$(grep -A1 -x -- -f "$FAKE/args" | tail -1)"
kill -TERM $pid; wait $pid; check "docker stop: clean exit" "0" "$?"
check "docker stop: the program can sign off" "signed off" "$(cat "$FAKE/bye" 2>/dev/null)"

echo; [ $failed = 0 ] && echo "All tests passed" || echo "Some tests FAILED"
exit $failed
