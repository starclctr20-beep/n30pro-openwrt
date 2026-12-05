#!/bin/sh
# Runs ON the OpenWrt router (piped over ssh). Prompts for BitLocker passwords
# via /dev/tty and installs hotplug auto-unlock.
set -eu

[ "$(id -u)" = 0 ] || { echo "must run as root" >&2; exit 1; }
command -v cryptsetup >/dev/null 2>&1 || {
  echo "ERROR: cryptsetup not found. Flash a firmware built with cryptsetup." >&2
  exit 1
}
command -v block >/dev/null 2>&1 || { echo "ERROR: block-mount not installed" >&2; exit 1; }

# openssl is only in openssl-util on OpenWrt
if ! command -v openssl >/dev/null 2>&1; then
  echo "Installing openssl-util for key encryption..."
  apk update >/dev/null 2>&1 || true
  apk add openssl-util >/dev/null 2>&1 || true
fi
if ! command -v openssl >/dev/null 2>&1; then
  echo "WARNING: openssl unavailable, keys will be stored in PLAINTEXT." >&2
fi

BASE=/etc/bitlk
mkdir -p "$BASE/keys" /etc/hotplug.d/block
chmod 700 "$BASE" "$BASE/keys"

# master key used to encrypt stored BitLocker keys
if [ ! -f "$BASE/master.key" ]; then
  umask 077
  if command -v openssl >/dev/null 2>&1; then
    openssl rand -hex 32 > "$BASE/master.key"
  else
    head -c 32 /dev/urandom | hexdump -ve '1/1 "%02x"' > "$BASE/master.key"
  fi
fi
chmod 600 "$BASE/master.key"

modprobe dm-zero 2>/dev/null || true
dmzero_ok=0
dmsetup targets 2>/dev/null | grep -q '^zero ' && dmzero_ok=1
[ "$dmzero_ok" = 1 ] || echo "WARNING: dm-zero module not available; unlocking will fail until it is installed."

printf 'Add SMB share for /mnt/bitlk? [y/N]: ' > /dev/tty
read -r ans < /dev/tty || ans=n

found=0
block info 2>/dev/null | grep 'TYPE="BitLocker"' | while IFS= read -r line; do
  dev=${line%%:*}
  uuid=$(printf '%s' "$line" | sed -n 's/.*UUID="\([^"]*\)".*/\1/p')
  label=$(printf '%s' "$line" | sed -n 's/.*LABEL="\([^"]*\)".*/\1/p')
  [ -n "$uuid" ] || continue
  key="$BASE/keys/$uuid.enc"
  if [ -f "$key" ]; then
    printf 'Key exists for %s (%s). Overwrite? [y/N]: ' "$dev" "$label" > /dev/tty
    read -r ow < /dev/tty || ow=n
    case "$ow" in y|Y) ;; *) continue ;; esac
  fi

  i=0
  while [ "$i" -lt 3 ]; do
    i=$((i+1))
    printf 'BitLocker password for %s (%s): ' "$dev" "$label" > /dev/tty
    stty -echo < /dev/tty 2>/dev/null || true
    IFS= read -r pass < /dev/tty || pass=
    stty echo < /dev/tty 2>/dev/null || true
    printf '\n' > /dev/tty
    tmp=$(mktemp)
    printf '%s' "$pass" > "$tmp"
    if cryptsetup open --type bitlk --test-passphrase --key-file "$tmp" "$dev" >/dev/null 2>&1; then
      if command -v openssl >/dev/null 2>&1; then
        openssl enc -aes-256-cbc -pbkdf2 -salt -in "$tmp" -out "$key" -pass "file:$BASE/master.key" 2>/dev/null
      else
        cp "$tmp" "$key"
      fi
      chmod 600 "$key"
      rm -f "$tmp"; pass=
      echo "  OK: stored key for $uuid"
      break
    fi
    rm -f "$tmp"; pass=
    echo "  password rejected ($i/3)" > /dev/tty
  done
done

cat > /etc/hotplug.d/block/30-bitlk <<'HOTPLUG'
#!/bin/sh
[ "$ACTION" = "add" ] || exit 0
[ "$DEVTYPE" = "partition" ] || exit 0
info=$(block info "$DEVNAME" 2>/dev/null) || exit 0
case "$info" in *'TYPE="BitLocker"'*) ;; *) exit 0 ;; esac
uuid=$(printf '%s' "$info" | sed -n 's/.*UUID="\([^"]*\)".*/\1/p')
[ -n "$uuid" ] || exit 0
decrypt_key() {
  if [ -f /etc/bitlk/master.key ] && command -v openssl >/dev/null 2>&1; then
    openssl enc -d -aes-256-cbc -pbkdf2 -in "$1" -out "$2" -pass file:/etc/bitlk/master.key 2>/dev/null
  else
    cp "$1" "$2"
  fi
}

# clean up mappings whose backing device disappeared
for m in /dev/mapper/bitlk_*; do
  [ -e "$m" ] || continue
  src=$(cryptsetup status "${m##*/}" 2>/dev/null | sed -n 's/^ *device: *//p')
  [ -b "$src" ] || { cryptsetup close --deferred "${m##*/}" 2>/dev/null || dmsetup remove -f "${m##*/}" 2>/dev/null; }
done

key="/etc/bitlk/keys/$uuid.enc"
name="bitlk_$(printf '%s' "$uuid" | tr -d '-')"
cryptsetup status "$name" >/dev/null 2>&1 && exit 0
modprobe dm-zero 2>/dev/null || true
tmp=$(mktemp)
if [ -f "$key" ]; then
  decrypt_key "$key" "$tmp" || { rm -f "$tmp"; exit 0; }
else
  matched=0
  for k in /etc/bitlk/keys/*.enc; do
    [ -f "$k" ] || continue
    decrypt_key "$k" "$tmp" || continue
    if cryptsetup open --type bitlk --test-passphrase --key-file "$tmp" "$DEVNAME" >/dev/null 2>&1; then
      cp "$k" "$key"
      matched=1
      break
    fi
  done
  [ "$matched" = 1 ] || { rm -f "$tmp"; exit 0; }
fi
cryptsetup open --type bitlk --key-file "$tmp" "$DEVNAME" "$name" || { rm -f "$tmp"; exit 0; }
rm -f "$tmp"

short=$(printf '%s' "$uuid" | cut -c1-8)
if grep -q " /mnt/bitlk " /proc/mounts; then
  mp="/mnt/bitlk-$short"
else
  mp="/mnt/bitlk"
fi
mkdir -p "$mp"
for spec in "ntfs3:rw,uid=0,gid=0,umask=000,iocharset=utf8" \
            "exfat:rw,uid=0,gid=0,umask=000" \
            "vfat:rw,uid=0,gid=0,umask=000,iocharset=utf8"; do
  t=${spec%%:*}
  o=${spec#*:}
  mount -t "$t" -o "$o" "/dev/mapper/$name" "$mp" 2>/dev/null && break
done

# extra drives get their own share, never nested inside the first drive
if [ "$mp" != "/mnt/bitlk" ] && [ -f /etc/config/samba4 ] && command -v uci >/dev/null 2>&1; then
  sec="bitlk_$short"
  users=$(uci -q get samba4.bitlk.users 2>/dev/null)
  [ -n "$users" ] || users="nas"
  uci set "samba4.$sec=sambashare"
  uci set "samba4.$sec.name=bitlk-$short"
  uci set "samba4.$sec.path=$mp"
  uci set "samba4.$sec.read_only=no"
  uci set "samba4.$sec.guest_ok=no"
  uci set "samba4.$sec.users=$users"
  uci set "samba4.$sec.force_root=1"
  uci set "samba4.$sec.browseable=yes"
  uci set "samba4.$sec.create_mask=0666"
  uci set "samba4.$sec.dir_mask=0777"
  uci commit samba4
  /etc/init.d/samba4 reload 2>/dev/null || /etc/init.d/samba4 restart 2>/dev/null || true
fi
HOTPLUG
chmod 755 /etc/hotplug.d/block/30-bitlk

cat > /etc/hotplug.d/block/31-bitlk-remove <<'HOTPLUG'
#!/bin/sh
[ "$ACTION" = "remove" ] || exit 0
for m in /dev/mapper/bitlk_*; do
  [ -e "$m" ] || continue
  n=${m##*/}
  short=${n#bitlk_}
  short=$(printf '%s' "$short" | cut -c1-8)
  grep -q "^$m /mnt/bitlk " /proc/mounts && umount -l /mnt/bitlk 2>/dev/null || true
  grep -q "^$m /mnt/bitlk-$short " /proc/mounts && umount -l "/mnt/bitlk-$short" 2>/dev/null || true
  uci -q delete "samba4.bitlk_$short" 2>/dev/null || true
  cryptsetup close --deferred "$n" 2>/dev/null || cryptsetup close "$n" 2>/dev/null
done
if [ -f /etc/config/samba4 ] && command -v uci >/dev/null 2>&1; then
  uci commit samba4 2>/dev/null || true
  /etc/init.d/samba4 reload 2>/dev/null || true
fi
HOTPLUG
chmod 755 /etc/hotplug.d/block/31-bitlk-remove

# unlock drives that are already plugged in
block info 2>/dev/null | grep 'TYPE="BitLocker"' | while IFS= read -r line; do
  dev=${line%%:*}
  ACTION=add DEVTYPE=partition DEVNAME="$dev" /etc/hotplug.d/block/30-bitlk 2>/dev/null || true
done

case "$ans" in
  y|Y)
    uci -q delete samba4.bitlk 2>/dev/null || true
    uci set samba4.bitlk=sambashare
    uci set samba4.bitlk.name='bitlk'
    uci set samba4.bitlk.path='/mnt/bitlk'
    uci set samba4.bitlk.read_only='no'
    uci set samba4.bitlk.guest_ok='yes'
    uci set samba4.bitlk.browseable='yes'
    uci set samba4.bitlk.force_root='1'
    uci set samba4.bitlk.create_mask='0666'
    uci set samba4.bitlk.dir_mask='0777'
    uci commit samba4
    /etc/init.d/samba4 restart 2>/dev/null || true
    echo "SMB share 'bitlk' -> /mnt/bitlk added"
    ;;
esac

echo
echo "Done. Keys are stored encrypted under $BASE/keys (AES-256-CBC, master key $BASE/master.key)."
echo "Note: the master key is stored on this router, so this is obfuscation, not protection against root/flash access."
