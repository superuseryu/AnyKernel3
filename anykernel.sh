# AnyKernel3 Ramdisk Mod Script
# osm0sis @ xda-developers

properties() { '
kernel.string=Seiran Kernel by superuseryu
do.devicecheck=1
do.modules=0
do.systemless=1
do.cleanup=1
do.cleanuponabort=0
device.name1=sapphire
device.name2=sapphiren
supported.versions=
supported.patchlevels=
supported.vendorpatchlevels=
'; }

boot_attributes() {
  [ -d "$RAMDISK" ] || return 0
  set_perm_recursive 0 0 755 644 $RAMDISK/*
  set_perm_recursive 0 0 750 750 $RAMDISK/init* $RAMDISK/sbin
}

BLOCK=boot
IS_SLOT_DEVICE=auto
RAMDISK_COMPRESSION=auto
PATCH_VBMETA_FLAG=auto

# Verify zip signature first. update-binary greps this file for the core
# script name, so no comment here may repeat it.
sv_pr() { echo "ui_print $1" >> /proc/self/fd/$OUTFD; echo "ui_print" >> /proc/self/fd/$OUTFD; }
chmod 755 seiran-verify/verify 2>/dev/null
SV_OUT=$(sh seiran-verify/verify-zip.sh "$AKHOME" "./tools/mkbootfs" 2>&1); SV_RC=$?
echo "$SV_OUT" | while IFS= read -r l; do sv_pr "$l"; done
[ $SV_RC = 0 ] || { sv_pr "Verification failed. Download the official release again."; exit 1; }

. tools/ak3-core.sh

flush_keys() { sleep 0.15; }

# Select among bundled Image.oss.* variants, or keep a single Image as-is.
select_image() {
  imgs=""
  for f in "$AKHOME/Image.oss.noksu" "$AKHOME/Image.oss.ksu" "$AKHOME/Image.oss.sksu"; do
    [ -f "$f" ] && imgs="$imgs ${f#$AKHOME/}"
  done
  imgs="${imgs# }"

  if [ -z "$imgs" ]; then
    [ -f "$AKHOME/Image" ] && return 0
    ui_print " " "ERROR: No kernel image found." " "
    exit 1
  fi

  set -- $imgs
  if [ "$#" -eq 1 ]; then
    mv -f "$AKHOME/$1" "$AKHOME/Image"
    ui_print "  Selected $1"
    return 0
  fi

  idx=1
  count="$#"
  print_menu() {
    ui_print " " "  Select Variant (VOL+ Next, VOL- Confirm):" " "
    i=1
    for f in "$@"; do
      case "$f" in
        Image.oss.noksu) label="NoKSU (Vanilla)" ;;
        Image.oss.ksu)   label="KSU-Next + SUSFS" ;;
        Image.oss.sksu)  label="SukiSU-Ultra + SUSFS" ;;
        *)               label="$f" ;;
      esac
      if [ "$i" -eq "$idx" ]; then
        ui_print "  > $label"
      else
        ui_print "    $label"
      fi
      i=$((i + 1))
    done
  }

  print_menu "$@"
  flush_keys
  while true; do
    case "$(getevent -qlc 1 2>/dev/null)" in
      *KEY_VOLUMEUP*DOWN*)
        idx=$(( idx % count + 1 ))
        print_menu "$@"
        flush_keys
        ;;
      *KEY_VOLUMEDOWN*DOWN*)
        flush_keys
        break
        ;;
    esac
  done

  i=1
  for f in "$@"; do
    if [ "$i" -eq "$idx" ]; then
      mv -f "$AKHOME/$f" "$AKHOME/Image"
      ui_print "  >> $f"
    else
      rm -f "$AKHOME/$f"
    fi
    i=$((i + 1))
  done
}

select_image

# Report the kernel version baked into the selected image.
version_line=$(strings "$AKHOME/Image" 2>/dev/null | grep -m1 '^Linux version [0-9]')
[ -n "$version_line" ] && ui_print "  $version_line"

split_boot
# boot on this device carries no ramdisk (RAMDISK_SZ=0), so only unpack and
# repack one when it is really there.
if [ -f "$SPLITIMG/ramdisk.cpio" ] || ls "$SPLITIMG"/ramdisk.cpio.* >/dev/null 2>&1; then
  unpack_ramdisk
  repack_ramdisk
fi
flash_boot
