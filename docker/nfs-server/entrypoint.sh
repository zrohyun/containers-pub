#!/bin/bash
# NFSv4-only server on the host kernel nfsd. Needs: privileged, network_mode host, nfsd module on host.
#   /etc/exports (bind-mounted)          exports, NFSv4 pseudo-root needs fsid=0
#   NFS_ALLOW="ip ip ..."                sources allowed to TCP 2049 (own nft table inet homelab_nfs)
#   NFS_THREADS=8
#   FW_EXTRA_TCP="2050"                  more TCP ports guarded by the same allowlist (e.g. rclone serve nfs)
set -euo pipefail
[[ -s /etc/exports ]] || { echo 'nfs: /etc/exports missing or empty'; exit 64; }
ALLOW=${NFS_ALLOW:?NFS_ALLOW required}
THREADS=${NFS_THREADS:-8}
TABLE=homelab_nfs

fw_up() {
  local set ports; set=$(echo "$ALLOW" | tr ' ' ','); ports=$(echo "2049 ${FW_EXTRA_TCP:-}" | xargs | tr ' ' ',')
  nft -f - <<NFT
table inet $TABLE
delete table inet $TABLE
table inet $TABLE {
  chain input {
    type filter hook input priority filter - 10; policy accept;
    iifname "lo" accept
    tcp dport { $ports } ip saddr { $set } accept
    tcp dport { $ports } drop
  }
}
NFT
}
stop() {
  echo "nfs: stopping"
  exportfs -ua || true
  rpc.nfsd 0 || true
  kill "${MOUNTD_PID:-0}" 2>/dev/null || true
  nft delete table inet $TABLE 2>/dev/null || true
  echo "nfs: stopped (exports cleared, nfsd threads 0, firewall table removed)"
  exit 0
}
trap stop TERM INT

mountpoint -q /proc/fs/nfsd || mount -t nfsd nfsd /proc/fs/nfsd
fw_up                                     # firewall before the port opens
# NFSv4 lease/grace (default 90 s): after a restart clients wait out the grace period before
# they can use files again. Short values are fine on a LAN. Only writable while nfsd is stopped.
# Writes can return EBUSY right after a previous nfsd instance stopped; never fatal.
echo "${NFS_LEASE:-15}" > /proc/fs/nfsd/nfsv4leasetime 2>/dev/null || echo "nfs: warn: leasetime not set (busy)"
echo "${NFS_GRACE:-15}" > /proc/fs/nfsd/nfsv4gracetime 2>/dev/null || echo "nfs: warn: gracetime not set (busy)"
exportfs -ra
rpc.nfsd --no-nfs-version 3 --nfs-version 4 --no-udp --port 2049 "$THREADS"
rpc.mountd --no-nfs-version 3 --nfs-version 4 --no-udp --foreground &
MOUNTD_PID=$!
# End the grace period explicitly after a short reclaim window (what nfsdcld does when it knows
# all clients reclaimed). Independent of whether gracetime could be written.
( sleep "${NFS_GRACE:-15}"; echo Y > /proc/fs/nfsd/v4_end_grace 2>/dev/null && echo "nfs: grace ended after ${NFS_GRACE:-15}s" ) &
echo "nfs: firewall guards tcp $(echo "2049 ${FW_EXTRA_TCP:-}" | xargs)"
echo "nfs: serving v4 on 2049, threads $(cat /proc/fs/nfsd/threads), lease $(cat /proc/fs/nfsd/nfsv4leasetime)s grace $(cat /proc/fs/nfsd/nfsv4gracetime)s, allow: $ALLOW"
exportfs -v
wait "$MOUNTD_PID"
