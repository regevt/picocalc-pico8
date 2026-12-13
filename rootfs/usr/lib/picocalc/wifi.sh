# Shared by /sbin/picocalc-wifi (connects at boot) and /sbin/picocalc-wifi-menu.
# Networks live in wifi.txt on the SD card. Any number of them, one after another:
#     ssid=Home
#     password=secret123       (leave out for an open network)
#     ssid=Phone
#     password=other456
#     country=IL               (optional, anywhere in the file)
#     upload=off               (optional: no cart upload page)

CFG=/mnt/wifi.txt
WPACONF=/run/wpa_supplicant.conf
WPALOG=/run/wpa.log

# cfg_get <key>: value of a setting that appears once (country, upload)
cfg_get() { [ -f $CFG ] && sed -n "s/^$1=//p" $CFG | head -n1 | tr -d '\r'; }

# saved_pass <ssid>: prints its password; fails if the network isn't saved.
# (The name goes through the environment because awk -v would eat backslashes.)
saved_pass() {
  [ -f $CFG ] || return 1
  WANT="$1" awk '{ sub(/\r$/, "") }
    /^ssid=/     { if (found) exit; found = (substr($0, 6) == ENVIRON["WANT"]) }
    /^password=/ { if (found) { print substr($0, 10); exit } }
    END          { exit !found }' $CFG
}

# forget_net <ssid>: drop its ssid=/password= lines, keep everything else
forget_net() {
  [ -f $CFG ] || return 0
  WANT="$1" awk '{ sub(/\r$/, "") }
    /^ssid=/ { drop = (substr($0, 6) == ENVIRON["WANT"]) }
    drop && /^(ssid|password)=/ { next }
    { print }' $CFG > $CFG.new && mv $CFG.new $CFG && sync
}

# save_net <ssid> <password>: add it, or replace its old password
save_net() {
  forget_net "$1"
  { printf 'ssid=%s\n' "$1"
    [ -n "$2" ] && printf 'password=%s\n' "$2"; } >> $CFG
  sync
}

# WPA passwords are 8-63 characters, or a raw 64-digit hex key
pass_ok() { n=$(printf '%s' "$1" | wc -c); [ $n -ge 8 ] && [ $n -le 64 ]; }

# net_block <ssid> <password>: one wpa_supplicant network. The name is written as
# hex so quotes, backslashes and non-English names need no escaping.
net_block() {
  echo "network={"
  echo "  ssid=$(printf '%s' "$1" | hexdump -v -e '1/1 "%02x"')"
  echo "  scan_ssid=1"                             # also finds hidden networks
  if [ -z "$2" ]; then
    echo "  key_mgmt=NONE"
  else
    if [ $(printf '%s' "$2" | wc -c) = 64 ]; then printf '  psk=%s\n' "$2"
    else printf '  psk="%s"\n' "$2"; fi           # read up to the LAST quote
    echo "  key_mgmt=WPA-PSK WPA-PSK-SHA256 SAE"   # WPA2, WPA2/WPA3 mixed, WPA3
    echo "  ieee80211w=1"                          # protected mgmt frames if AP supports it
  fi
  echo "}"
}

conf_header() {
  echo "ctrl_interface=/run/wpa_supplicant"
  C=$(cfg_get country | grep -E '^[A-Za-z]{2}$' | tr a-z A-Z)
  [ -z "$C" ] || echo "country=$C"
}

# saved_blocks: net_block for every saved network. A bad entry is skipped, because
# one invalid block makes wpa_supplicant refuse the whole file.
saved_blocks() {
  sed -n 's/^ssid=//p' $CFG | tr -d '\r' | while IFS= read -r s; do
    [ -n "$s" ] || continue
    p=$(saved_pass "$s")
    [ -z "$p" ] || pass_ok "$p" || continue
    net_block "$s" "$p"
  done
}

# wifi_driver: load brcmfmac (+ cfg80211, brcmutil, rfkill via modules.dep) and
# wait for wlan0. It loads its firmware from /lib/firmware/brcm/.
wifi_driver() {
  cd /lib/modules/$(uname -r)
  modprobe brcmfmac
  i=0; while [ ! -d /sys/class/net/wlan0 ] && [ $i -lt 100 ]; do usleep 100000; i=$((i+1)); done
  [ -d /sys/class/net/wlan0 ]
}
