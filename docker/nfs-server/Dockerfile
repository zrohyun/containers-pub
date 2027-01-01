# NFSv4-only server on the host kernel nfsd, with its own nftables allowlist table.
# Run: privileged, network_mode host, /etc/exports bind-mounted, NFS_ALLOW="ip ...".
FROM alpine:3.21
RUN apk add --no-cache nfs-utils nftables tini bash
COPY entrypoint.sh /entrypoint.sh
RUN chmod 0755 /entrypoint.sh
HEALTHCHECK --interval=30s --timeout=5s CMD test "$(cat /proc/fs/nfsd/threads)" -gt 0 && nft list table inet homelab_nfs >/dev/null
ENTRYPOINT ["/sbin/tini", "--", "/entrypoint.sh"]
