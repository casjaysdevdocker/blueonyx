# BlueOnyx Container Update

## Status: Complete

## Architecture

- AlmaLinux 10 base: `casjaysdev/almalinux:10`
- Multi-stage image keeps systemd runtime files and uses `/sbin/init` as PID 1
- Supports `linux/amd64`
- BlueOnyx admin panel uses HTTPS on port 81
- `/data` persists MariaDB, Valkey, user homes, web content, and DNS zones
- `/config` persists TLS and Let's Encrypt state; `/logs` persists Certbot logs

## Completed work

- [x] Updated the image definition and project setup scripts
- [x] Added persistent storage setup and ordered it before BIND chroot setup
- [x] Added startup recovery after the BlueOnyx first-run CCE constructor
- [x] Added environment configuration and a BlueOnyx health check
- [x] Updated README ports, environment variables, storage paths, and service names
- [x] Built the `linux/amd64` image successfully
- [x] Verified first boot, restart recovery, persistent data, required services, database access, Valkey, DNS, HTTP, and the admin HTTPS endpoint
- [x] Committed the completed project update

## Runtime requirements

Run with `--privileged` and mount `/sys/fs/cgroup` read-write. First boot can take
several minutes while BlueOnyx runs its initial CCE construction.
