#!/usr/bin/env bash
# Plain shell tests, no dependencies: stubs stand in for launchctl, systemctl, ollama, curl and galt-kernel. `bash tests/run.sh`.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SC="$ROOT/ollama-sidecar"
PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); }
bad()  { FAIL=$((FAIL+1)); echo "FAIL: $CUR: $*"; }
eq()   { [ "$1" = "$2" ] && ok || bad "expected [$2] got [$1]"; }
has()  { case "$1" in *"$2"*) ok ;; *) bad "missing [$2] in [$1]" ;; esac; }
hasnt(){ case "$1" in *"$2"*) bad "unexpected [$2] in [$1]" ;; *) ok ;; esac; }
t() { CUR="$1"; }

mkhost() { # a throwaway HOME with stubs
  H="$(mktemp -d)"
  stub() { printf '#!/bin/sh\n%s\n' "$2" > "$H/$1"; chmod +x "$H/$1"; }
  stub launchctl 'echo "$@" >> "'$H'/launchctl.log"'
  stub systemctl 'echo "$@" >> "'$H'/systemctl.log"'
  stub ollama 'echo "OLLAMA_HOST=$OLLAMA_HOST $@" >> "'$H'/ollama.log"; [ "$1" = list ] && echo "gpt-oss:20b  abc  14 GB  now"; exit 0'
  stub curl 'echo "$@" >> "'$H'/curl.log"; case "$*" in *api/tags*) echo "{\"models\":[{\"name\":\"gpt-oss:20b\",\"model\":\"gpt-oss:20b\"}]}" ;; *) exit 0 ;; esac'
  stub kernel 'if [ "$1" = doctor ]; then echo "{\"ok\":true}"; elif [ "$1" = connect ] && [ "$2" = --help ]; then exit 0; else echo "$@" >> "'$H'/kernel.log"; fi'
  # a kernel whose `connect` would prompt: it reports whether stdin was closed (/dev/null) or left open (a terminal or a pipe)
  stub kernel-tty 'if [ -t 0 ] || [ -p /dev/stdin ]; then s=OPEN; else s=CLOSED; fi; echo "$s $*" >> "'$H'/kernel-tty.log"; exit 0'
  stub kernel-old 'if [ "$1" = connect ]; then exit 2; fi; echo "{\"ok\":true}"'
}
sc() { SIDECAR_TTY=0 HOME="$H" OLLAMA_BIN="$H/ollama" LAUNCHCTL="$H/launchctl" SYSTEMCTL="$H/systemctl" CURL="$H/curl" OLLAMA_WAIT_TRIES=2 SIDECAR_FREE_GB="${FREE:-100}" "$SC" "$@" </dev/null 2>&1; }

t recommend; mkhost
has "$(sc recommend --ram-gb 24)" "gpt-oss:20b (context 32768, evidence: measured)"
out="$(sc recommend --ram-gb 16)"; has "$out" "qwen3:8b"; has "$out" "evidence: estimate"; has "$out" "scored on a 24 GB machine"
has "$(sc recommend --ram-gb 4)" "no model"
has "$(sc recommend --ram-gb 64)" "gpt-oss:20b"

t record; mkhost
eq "$(sc record gpt-oss:20b)" '{ "provider": "openai-chat", "endpoint": "http://127.0.0.1:11434/v1", "name": "gpt-oss:20b", "options": { "context": 32768 } }'
has "$(sc record x:1b --context 4096)" '"context": 4096'

t macos-install; mkhost
export SIDECAR_OS=Darwin
out="$(sc install --dry-run)"; has "$out" "[dry-run]"; [ ! -e "$H/Library/LaunchAgents/com.ai-layer.ollama.plist" ] && ok || bad "dry run wrote a plist"
out="$(sc install)"; P="$H/Library/LaunchAgents/com.ai-layer.ollama.plist"
[ -f "$P" ] && ok || bad "no plist"
plist="$(cat "$P")"; has "$plist" "<string>$H/ollama</string>"; has "$plist" "127.0.0.1:11434"; has "$plist" "OLLAMA_CONTEXT_LENGTH"; has "$plist" "<string>32768</string>"; has "$plist" "$H/ai-layer/models"
hasnt "$plist" "__"
has "$(cat "$H/launchctl.log")" "bootstrap"
hasnt "$(cat "$H/ollama.log" 2>/dev/null)" "pull"
sc install >/dev/null; eq "$(ls "$H/ai-layer/backup" 2>/dev/null | wc -l | tr -d ' ')" "0"   # same plist twice: no backup
has "$(sc uninstall)" "removed"; [ ! -e "$P" ] && ok || bad "plist still there"

t linux-install; mkhost
export SIDECAR_OS=Linux
out="$(sc install)"; U="$H/.config/systemd/user/ollama.service"
[ -f "$U" ] && ok || bad "no unit"
unit="$(cat "$U")"; has "$unit" "ExecStart=$H/ollama serve"; has "$unit" "OLLAMA_HOST=127.0.0.1:11434"; has "$unit" "OLLAMA_CONTEXT_LENGTH=32768"; has "$unit" "OLLAMA_MAX_LOADED_MODELS=1"
hasnt "$unit" "nvidia"; hasnt "$unit" "__"
has "$(cat "$H/systemctl.log")" "--user enable --now ollama.service"
has "$out" "enable-linger"
hasnt "$(cat "$H/curl.log" 2>/dev/null)" "install.sh"

t no-ollama; mkhost
export SIDECAR_OS=Linux
out="$(HOME="$H" OLLAMA_BIN="$H/missing" PATH="/usr/bin:/bin" SIDECAR_FREE_GB=100 CURL="$H/curl" "$SC" install --dry-run </dev/null 2>&1)"; has "$out" "ollama not found"
hasnt "$(cat "$H/curl.log" 2>/dev/null)" "install.sh"
out="$(HOME="$H" OLLAMA_BIN="$H/missing" PATH="/usr/bin:/bin" SIDECAR_FREE_GB=100 CURL="$H/curl" "$SC" install --dry-run --install-ollama </dev/null 2>&1)"; has "$out" "https://ollama.com/install.sh"; has "$out" "[dry-run]"
export SIDECAR_OS=Darwin
out="$(HOME="$H" OLLAMA_BIN="$H/missing" PATH="/usr/bin:/bin" SIDECAR_FREE_GB=100 CURL="$H/curl" "$SC" install --dry-run --install-ollama </dev/null 2>&1)"; has "$out" "brew install ollama"

t pull; mkhost
export SIDECAR_OS=Linux
out="$(sc install --pull gpt-oss:20b)"
has "$(cat "$H/ollama.log")" "OLLAMA_HOST=127.0.0.1:11434 pull gpt-oss:20b"
has "$out" '"name": "gpt-oss:20b"'
out="$(FREE=20 sc install --pull gpt-oss:20b)"; has "$out" "refusing to pull gpt-oss:20b: 20 GB free, need 24 GB"
mkhost; out="$(FREE=20 sc install --pull some:unknown)"; has "$out" "need 30 GB"
mkhost; sc install >/dev/null; hasnt "$(cat "$H/ollama.log" 2>/dev/null)" "pull"   # no model named, no tty: nothing downloaded
mkhost; sc install --yes >/dev/null; hasnt "$(cat "$H/ollama.log" 2>/dev/null)" "pull"   # --yes alone never downloads

t connect; mkhost
export SIDECAR_OS=Linux
GALT_KERNEL_BIN="$H/kernel" sc install --pull gpt-oss:20b --connect >/dev/null
has "$(cat "$H/kernel.log")" "connect --wire openai-chat --endpoint http://127.0.0.1:11434/v1 --name gpt-oss:20b --option context=32768"
out="$(GALT_KERNEL_BIN="$H/kernel-old" sc install --pull gpt-oss:20b --connect)"; has "$out" "no 'connect' verb"
out="$(GALT_KERNEL_BIN="$H/nokernel" sc install --pull gpt-oss:20b --connect)"; has "$out" "not on PATH"
has "$(sc install --connect)" "--connect needs a model"

t connect-never-waits; mkhost
export SIDECAR_OS=Linux
( sleep 4 ) | SIDECAR_TTY=0 HOME="$H" OLLAMA_BIN="$H/ollama" SYSTEMCTL="$H/systemctl" CURL="$H/curl" OLLAMA_WAIT_TRIES=2 SIDECAR_FREE_GB=100 GALT_KERNEL_BIN="$H/kernel-tty" "$SC" install --pull gpt-oss:20b --connect >/dev/null 2>&1
log="$(cat "$H/kernel-tty.log")"
eq "$(printf '%s\n' "$log" | grep -c '^CLOSED')" 2   # the probe and the real call both ran with stdin closed
eq "$(printf '%s\n' "$log" | grep -c '^OPEN')" 0
has "$log" "connect --wire openai-chat"

t validation; mkhost
export SIDECAR_OS=Linux
has "$(sc install --context $'1024\nExecStart=/bin/evil')" "--context must be a whole number"
has "$(sc install --context 12)" "--context must be a whole number"
has "$(sc install --pull 'x; rm -rf ~')" "not a model name"
has "$(sc record 'a#b')" "not a model name"
has "$(sc record gpt-oss:20b --context abc)" "--context must be a whole number"
has "$(sc install --ollama "$H/o#llama")" "not accepted"
[ ! -e "$H/.config/systemd/user/ollama.service" ] && ok || bad "a refused install wrote a unit"

t health; mkhost
export SIDECAR_OS=Linux
j="$(GALT_KERNEL_BIN="$H/kernel" sc health --model gpt-oss:20b --json)"
has "$j" '"reachable": true'; has "$j" '"model_present": true'; has "$j" '"kernel_doctor": {"ok":true}'
has "$(GALT_KERNEL_BIN="$H/kernel" sc health --model nope:1b --json)" '"model_present": false'
mkhost; sc install >/dev/null
has "$(sc health --json)" '"context_length_set": true'
cat > "$H/curl" <<'X'
#!/bin/sh
exit 7
X
j="$(GALT_KERNEL_BIN="$H/none" sc health --json)"; has "$j" '"reachable": false'; has "$j" '"kernel_doctor": null'
sc health >/dev/null; eq "$?" 0
SIDECAR_TTY=0 HOME="$H" CURL="$H/curl" "$SC" health --strict >/dev/null 2>&1 </dev/null; eq "$?" 1

t table; 
for ram in 8 12 16 24; do has "$("$SC" recommend --ram-gb $ram 2>&1)" "evidence:"; done
grep -q '"evidence": "measured"' "$ROOT/models-by-ram.json" && ok || bad "no measured row"
eq "$(grep -c '"evidence": "measured"' "$ROOT/models-by-ram.json")" 1

echo "passed $PASS, failed $FAIL"
[ "$FAIL" = 0 ]
